# Code review: CUBRID/cubrid#9531 (CBRD-29102)

**Goal of the review:** decide whether PR [#9531](https://github.com/CUBRID/cubrid/pull/9531), "End a server without destructors after a fatal error", is correct and safe to approve.

**Result:** no defect introduced by the PR was found. In a release server under load, the PR ends the process with exit code 1. The same binary with the old `exit (1)` crashes with SIGSEGV after the destructors have run.

- **Verdict:** `no-confirmed-findings` (P0 0, P1 0, P2 0, P3 0)
- **Follow-up review required:** no. Two optional notes are listed below. Both concern code that existed before the PR.

## Snapshot

| Item | Value |
| --- | --- |
| Base = merge base | `391590645966b2aec335514c301c7fc8b7799692` |
| Head | `e86cd0457c2ebbc9e670471cf4ab0c858074ad45` |
| Comparison | `git diff 391590645966b2aec335514c301c7fc8b7799692 e86cd0457c2ebbc9e670471cf4ab0c858074ad45` (7 files, +47/-5) |
| Patch SHA-256 | `ac60813b108b6621a648461a468d21e668f12893b7d8253f25a9b1e2b03cc054` |
| Specification | [CBRD-29102](https://jira.cubrid.org/browse/CBRD-29102) and the PR description |
| Date | 2026-12-30 (Asia/Seoul) |

## What changes

A release `cub_server` that hits a fatal error now ends with `_exit (1)`, not `exit (1)`. Static destructors no longer free global objects that daemons and workers still use. The client and standalone libraries keep `exit ()`. Debug builds still call `abort ()` in `logpb_fatal_error_internal ()` and `dblink_2pc_daemon_init ()`. Separately, a thread now frees its TDE cipher contexts when it retires its thread entry.

## Runtime comparison

**Setup.** Release build (GCC 11.5, `RelWithDebInfo`) of the pinned head. A preload library made one `pwrite` on the active log fail with `EIO`. That drives the real path `logpb_write_page_to_disk ()` → `logpb_fatal_error ()`. The library also held the process for one second after the last destructor, so that the other threads had time to run. For the control, the library turned the PR's `_exit (1)` back into `exit (1)`. Both sides therefore ran the same binary. Load for each server: four clients that insert into a TDE-encrypted table and create and drop tables, and five clients that only read.

| Case | Runs | End of the server | Data after restart |
| --- | --- | --- | --- |
| PR, log write fails | 3 | exit code 1 in every run | rows = acknowledged inserts (3160, 3083, 798), no bad row |
| PR, log write fails, `inquire_on_exit=2` | 1 | exit code 1 | 3363 = 3363, no bad row |
| Control: `exit (1)`, log write fails | 3 | SIGSEGV in every run, after the destructors | 3033 = 3033, 740 = 740, 466 = 466, no bad row |
| PR, normal `cubrid server stop` under load | 1 | exit code 0 after 0.5 s | 3171 = 3171, no bad row; second stop also exit code 0 |

Other observations from these runs:

- `cub_master` noticed the end of the server and started it again in every fault case. The restart recovered the TDE table.
- The old `cub_pl` child was gone three seconds after its server ended.
- The fatal message was complete on stderr and in the error log.

**Limits.** The one-second hold makes the control crash easy to see. The PR author reports that without it both builds ended with exit code 1. An earlier round with write-only clients is not counted: its script started a server that `cub_master` had already revived, and it did not reap the stopped server. In that round too, both PR servers that reached the fault and reported a result ended with exit code 1. The time from the fault to the exit was 13 to 35 seconds in both modes. This code runs before the changed line, on a heavily loaded host, and was not investigated.

## Safety facts

Evidence levels: 2 = source location, 3 = complete path argument, 5 = seen in the running server.

| Fact | Evidence | Level |
| --- | --- | --- |
| The skipped `exit ()` work held nothing that durability needs. The only server `atexit ()` handler was already switched off by `boot_donot_shutdown_server_at_exit ()`. The page flush and `fileio_synchronize_all ()` still run before the exit. | `boot_sr.c:247,283`, `log_page_buffer.c:11690-11695,11730`; restart results above | 5 |
| HA and restart decisions do not use the exit status or exit handlers. The kernel closes the sockets in both cases. | `master.c:290`, `master_server_monitor.cpp:285`; revival seen without HA. HA failover itself was not run. | 3 (HA), 5 (revival) |
| `cub_pl` does not stay behind. It polls `getppid ()` each second. | `pl.cpp:293-326` | 5 |
| Messages are not lost for the failing thread. The error log is flushed after each message, and stderr is unbuffered. | `error_manager.c:1940-1973` | 5 |
| `tde_free_thread_cipher_ctx ()` runs on the thread that owns the pool. Both callers of `retire_context ()` retire their own entry. | `thread_daemon.cpp:241`, `thread_worker_pool_impl.hpp:1845` | 3 |
| A worker frees the contexts before the server counts it as ended. A daemon is joined, so it never had the problem. | `thread_worker_pool_impl.hpp:1767-1790,1845` | 3 |
| A TDE call after the free would still work: `clear ()` sets the slots to NULL and `init ()` allocates again. No such call was found. | `tde.c:1170-1211` | 3 |
| Freeing at retirement adds no repeated allocation, because the thread ends right after it. | same callers | 3 |
| In the server, `er_set ()` holds `er_Log_file_mutex` while `er_log ()` runs. The old `er_final (ER_ALL_FINAL)` call locked the same `std::mutex` again. Removing it for the server also removes that self-deadlock. | `error_manager.c:1234,1646,1971-1978`; exit code 1 with `inquire_on_exit=2` | 5 for the new behavior, 3 for the old |

## Optional notes (not blocking, not introduced by the PR)

1. **N1: the digest context pool still has the lifetime that the PR removes for TDE.** `crypt_Md_ctx_pool` in `src/query/crypt_opfunc.c:463` is a `thread_local` object whose destructor calls `EVP_MD_CTX_free ()`. A worker that ran `MD5`, `SHA1` or `SHA2` frees it after the server counted the thread as ended, so at a normal shutdown it can overlap the exit handler of OpenSSL. No failure was seen. The global digest cache keeps its own references, so a crash is unlikely. A matching free call in `retire_context ()` would make the two pools consistent. Neither the issue nor the PR mentions this pool.
2. **N2: `er_final ()` can still deadlock outside the server.** Standalone and client programs keep `er_final (ER_ALL_FINAL)` in the fatal branch of `er_log ()`, under the same mutex. With the hidden `inquire_on_exit=2`, the source shows a self-deadlock. This was not reproduced: the injected fault did not fire in `csql -S`. For the same reason, one remark in the PR description is not exact. With `inquire_on_exit=2` the old server blocked in `er_final ()` and never reached the exit handler.

## Coverage

| Paths | Reviewer | Checked | Result |
| --- | --- | --- | --- |
| `error_manager.c`, `error_manager.h` | Systems and concurrency; storage, recovery and HA | build variants, linkage, control flow, mutex, flushing | complete |
| `log_page_buffer.c`, exit hook in `boot_sr.c` | Storage, recovery and HA | durable state, restart, callers during recovery | complete |
| `dblink_2pc_daemon.c` | both | runs only during boot, before log initialization | complete |
| `tde.c`, `tde.h`, `thread_entry_task.cpp` | Systems and concurrency; cost by the storage reviewer | owner thread, order, use after free, allocation cost | complete |

Both reviewers answered one shared question independently: does `_exit ()` skip work that durability, HA, child processes or diagnostics need? Both answered no for the default configuration. With the hidden `stop_on_error`, the server no longer tries a clean shutdown. The PR description states this. Restart recovery covers committed data, but commits made with `async_commit` that were not yet flushed can be lost.

**Checks run**

| Check | Result |
| --- | --- |
| Release build of the head | passed after one local flag, `-Wno-error=return-local-addr`. GCC 11.5 reports that warning in `object_domain.c`, which the PR does not change. The CI release build passed without the flag. |
| `cubrid-static-check` on the two commits | 0 new cppcheck, clang-tidy or duplication findings |
| Runtime comparison above | passed |
| CI at the head | all jobs passed except `test_shell`. Its one failure, `cbrd_24644`, is classified by `cubrid-tc-health` as a known flaky testcase (7 failures in 1359 runs over 14 days). |

**Not covered:** Windows, an HA pair at runtime, coverage builds (`_exit ()` skips the coverage dump), and the OpenSSL overlap at normal shutdown, which was checked only in source.

## Review process

Two specialist agents reviewed the change (Opus for systems and concurrency, Sonnet for storage, recovery and HA). The five usual roles were combined because the diff is small and has one main invariant. The coordinator ran all builds and runtime checks. The budget was bounded by scope. No hard cap was enforced. The two agents reported about 224,000 and 223,000 tokens; coordinator usage was not measured. Neither reviewer proposed a defect introduced by the PR. The duplicate N2 reports were merged.
