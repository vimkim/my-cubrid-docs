# Code Review Report — CUBRID/cubrid#9651 (CBRD-29494)

**Goal:** find defects that PR #9651 introduces or exposes, and check that it fixes the server shutdown core in [CBRD-29494](https://jira.cubrid.org/browse/CBRD-29494).

**Result:** no confirmed defect, and the fix addresses the reported core. In the core kept from CI, the main thread has the exact state that the replaced code leaves behind. A real server reproduces the same assert and stack without the fix. With the fix, it shuts down normally.

## Latest head: `f1a1efd51a`

The rest of this report describes the full review at `1da5ff608f`. This section covers the one commit added since then.

| Item | Value |
| --- | --- |
| Verdict | `no-confirmed-findings` |
| Follow-up review required | `no` |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Base (also the merge base) | `a352115ccd24962720842bb8bbd7b80952689364` |
| Head | `f1a1efd51a1a21850568043ef29b8de1f5b1291d` |
| Patch SHA-256 (`git diff`, base to head) | `e397ec8bab100683daed1268d00a6ff824193f2f7b7998964b5db91c63e5056d` |
| Change since `1da5ff608f` | 2 files, +7 / -9, nothing under `src/` |
| Reviewed | 2026-12-30 |

| Change | Result |
| --- | --- |
| `unit_tests/AGENTS.md` lists `test_thread_sleep` and `test_thread_external_task` | Closes the minor note below. The row now matches the four registered tests. |
| `deadline_after_ms ()` in `test_external_task.cpp` uses `std::chrono::system_clock` instead of `clock_gettime ()` | Correct. It still gives an absolute wall-clock deadline, which is what `pthread_cond_timedwait ()` needs here. |

| Check at `f1a1efd51a` (GCC debug unless noted) | Result |
| --- | --- |
| Four `test_thread*` tests with `ctest --no-tests=error` | 4 pass |
| New test, 200 runs | 0 failures |
| New test under valgrind | 0 errors, 0 bytes lost |
| New test against `libcubrid.so` linked with the base `server_support.c` | `SIGABRT` at `thread_entry.cpp:717`, so it still catches the bug |
| `deadline_after_ms ()` compared with `clock_gettime (CLOCK_REALTIME)`, 4,000,000 calls each at `-O0` and `-O2` | 0 outside the expected range, `tv_nsec` always valid |
| `cubrid-static-check` base..head | Exit 0, 0 new findings (`src/` only) |

The change removes the call that Greptile reported. The target still cannot build on Windows, for the reason given under [Rejected candidates](#rejected-candidates).

The engine code is identical to `1da5ff608f`, so the CI core analysis, the server probe and the limits below still apply. Both TC PRs still change 0 files. The coordinator checked this small change alone, without separate reviewers. `gha-ci` is not part of this verdict.

## Full review at `1da5ff608f`

| Item | Value |
| --- | --- |
| Verdict | `no-confirmed-findings` |
| Follow-up review required | `no` |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Base (also the merge base) | `a352115ccd24962720842bb8bbd7b80952689364` |
| Head | `1da5ff608feaa9f8e6bde6f51c70e9de2311df16` |
| Patch SHA-256 (`git diff`) | `eab9772e6c739288f9acf5b9674890c4ff090c38131dcb666fc4d30e36c3eb48` |
| Size | 3 files, +380 |
| Reviewed | 2026-12-30 |

**Previous head.** Review started on `3629f7fbabf609d6a7b3d1fe9498373ea050961f` and stopped, unpublished, when the PR moved. It had no blocking finding. The new head is a rebase only: `git range-diff` reports the commit as equal and the patch SHA-256 is the same. Both reviewers also read the base commits in between for effects on this path and found none.

## Root cause, checked on the CI core

`css_init ()` destroys the request worker pool. `xboot_shutdown_server ()` then aborts the remaining active transactions through `css_push_external_task ()`. On base, a NULL pool makes the main thread run `css_server_external_task::execute ()` itself, which ends by setting `m_status = TS_FREE`. The next suspension asserts.

This table shows `cubthread::Main_entry_p` in the core from [run 51806549551](https://github.com/CUBRID/cubrid/actions/runs/51806549551) (shard 47, engine `beaa5ad`), read with the binaries stored next to it:

| Field | Value in the CI core | Meaning |
| --- | --- | --- |
| `m_status` | `TS_FREE` | Fails the assert in `thread_prepare_suspension ()` |
| `tran_index` | 2 | Index of the aborted transaction, not the system index 0 |
| `conn_entry` | NULL | Cleared by the external task |
| `resume_status` | `THREAD_RESUME_NONE` | This was the thread's first suspension |
| `css_Server_request_worker_pool` | NULL | The pool was already destroyed |

`css_server_external_task::execute ()` is the only code found that can leave the main thread in `TS_FREE`. The core from the second reported run (50702627294) was not opened.

## Execution evidence

"Base" here is the merge base plus the new unit test. All builds are GCC debug on x86-64 Linux.

| Check | Base | Head |
| --- | --- | --- |
| `test_thread_external_task` | `SIGABRT`, assert at `thread_entry.cpp:717` | Pass |
| All four `test_thread*` tests with `ctest --no-tests=error` | 3 pass, the new one aborts | 4 pass |
| New test, 200 runs on a loaded host (load average over 50) | Not run | 0 failures |
| New test with `CUBRID` unset | Not run | Pass |
| New test under valgrind | Not run | 0 errors, 0 bytes lost |
| Server shutdown with one active transaction left | `SIGABRT`, same stack as the issue | Normal exit |

### Server shutdown probe

A client inserted 60,000 rows without committing. `cubrid server stop` then ran while gdb skipped `net_server_conn_down ()`, so the transaction was still active after `css_init ()`. The DWB was set to 512 KB in 2 blocks, so that the final flush had to wait. The base server is the head installation with `libcubrid.so` built from the base source.

| Main thread at | Base | Head |
| --- | --- | --- |
| `log_abort_all_active_transaction ()` | `TS_RUN`, index 0 | `TS_RUN`, index 0 |
| `log_abort_by_tdes ()` | Runs on the main thread, transaction 1 | Same |
| `vacuum_stop_master ()` | `TS_FREE`, index 1 | `TS_RUN`, index 0 |
| `log_final ()` | `TS_FREE`, index 1 | `TS_RUN`, index 0 |
| `dwb_destroy ()` | Not reached | `TS_RUN`, index 0, `THREAD_DWB_QUEUE_RESUMED` |

- Base aborted in `log_final` → `pgbuf_flush_all` → `dwb_add_page` → `dwb_wait_for_block_completion` → `thread_prepare_suspension`, as in the issue.
- On head, `THREAD_DWB_QUEUE_RESUMED` shows that the main thread did wait for a DWB block and was woken.
- After a restart, both databases held only the committed row, and `cubrid checkdb -S` exited 0.

### Static analysis

`cubrid-static-check a352115ccd24962720842bb8bbd7b80952689364 1da5ff608feaa9f8e6bde6f51c70e9de2311df16` exited 0. It analyzes files under `src/`, so the unit test is not covered.

| Check | New |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (bugprone-*) | 0 |
| Duplicated code (PMD CPD) | 0 |
| Function complexity (lizard) | 0 flagged; `css_execute_external_task_inline` is new with CCN 5, `css_push_external_task` goes from 1 to 2 |

### Linked testcase PRs

Both `tc/pr-9651` PRs ([cubrid-testcases#5589](https://github.com/CUBRID/cubrid-testcases/pull/5589), [cubrid-testcases-private-ex#6389](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6389)) change 0 files, so there is no testcase to judge against the rulebooks. `cubrid-tc-rules-check --pr 9651 --base origin/develop --fetch` printed this for each repository:

```text
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

Having no new shell testcase is reasonable: the failure needs a leftover transaction and a DWB wait at the same moment, and the unit test covers the thread state directly.

## Safety facts and effects outside the diff

| Fact | Source at head | Evidence |
| --- | --- | --- |
| The wrapper restores the four fields that the external task path changes: `m_status`, `tran_index`, `conn_entry`, `private_lru_index` | [`server_support.c#L2251-L2279`](https://github.com/CUBRID/cubrid/blob/1da5ff608feaa9f8e6bde6f51c70e9de2311df16/src/connection/server_support.c#L2251-L2279) | Level 5, server probe; level 4, unit test |
| Later shutdown steps run under the system transaction again. On base they ran under the aborted transaction's index | [`boot_sr.c#L3194-L3258`](https://github.com/CUBRID/cubrid/blob/1da5ff608feaa9f8e6bde6f51c70e9de2311df16/src/transaction/boot_sr.c#L3194-L3258) | Level 5, server probe |
| `tran_index_lock` stays balanced: the wrapper locks it and `log_abort_by_tdes ()` unlocks it | [`log_manager.c#L1864-L1878`](https://github.com/CUBRID/cubrid/blob/1da5ff608feaa9f8e6bde6f51c70e9de2311df16/src/transaction/log_manager.c#L1864-L1878) | Level 4; removing the lock makes the new test abort |
| The task is executed once and retired once, as before | [`thread_manager.cpp#L159-L181`](https://github.com/CUBRID/cubrid/blob/1da5ff608feaa9f8e6bde6f51c70e9de2311df16/src/thread/thread_manager.cpp#L159-L181) | Level 4, valgrind |
| There is one production caller, and the thread that destroys the pool is the one that tests the pointer | [`log_manager.c#L1936`](https://github.com/CUBRID/cubrid/blob/1da5ff608feaa9f8e6bde6f51c70e9de2311df16/src/transaction/log_manager.c#L1936) | Level 3, source |
| No log record type, WAL order or flush order changes. The abort runs after the log writers stop, as on base | Same path | Level 3, source; restart and `checkdb` passed |

Other fields that the abort may touch, such as `resume_status`, the error context and statistics, are not restored. Base did not restore them either, and no harmful use was found.

## Minor note (non-blocking)

- The `thread/` row in [`unit_tests/AGENTS.md`](https://github.com/CUBRID/cubrid/blob/1da5ff608feaa9f8e6bde6f51c70e9de2311df16/unit_tests/AGENTS.md) does not list `test_thread_external_task`. `test_thread_sleep` was already missing.

## Rejected candidates

- **Greptile: the test does not build with MSVC because of `clock_gettime ()`.** Not a defect of this PR. The missing Windows replacement is real, but the target cannot reach that error. The test's first include, `connection_defs.h`, pulls in `<sys/epoll.h>` through `receiver.hpp` in server mode. The server library that it links compiles `connection_worker.cpp` and `coordinator.cpp`, which use epoll with no Windows guard. `test_wakeup.cpp` in the same directory already makes the same call. This follows from the source; no Windows build was run.
- **The test would miss a lost `tran_index_lock` (runtime reviewer, RT-1).** Disproved. With the lock call removed, the test aborts in `cubthread::entry::clear_resources ()` in a debug build.

## Coverage

| Path | Reviewer | Result |
| --- | --- | --- |
| `src/connection/server_support.c` | Runtime (Opus: systems, concurrency), second reading by Durability (Sonnet: storage, recovery, HA) | Complete |
| `unit_tests/thread/test_external_task.cpp` | Runtime | Complete |
| `unit_tests/thread/CMakeLists.txt` | Runtime | Complete |

- **Shared question:** both reviewers judged independently whether the main thread's entry is safe for the rest of `xboot_shutdown_server ()` and `log_final ()`. Both answered yes, and the server probe agrees.
- **HA:** the reviewer read the log path only. No replication record or protocol changes, so no HA cluster was run.

**Limits**

- The probe forces the leftover transaction with gdb. How it is left over in CI, and why only the DBLink testcase showed it, is still unknown. The PR does not claim to change that; it makes the shutdown safe when it happens.
- No release build was run here. The release results in the PR description were not repeated.
- `gha-ci` was still pending at the time of review and is not part of this verdict.

## Budget

Bounded mode with no hard cap. Two reviewers with a target of about 30 tool calls each, plus 8 to 10 for the check after the rebase. Actual use was 40 and 45 calls, including messages to the coordinator, so both went slightly over. No retries. Coordinator usage was not measured.
