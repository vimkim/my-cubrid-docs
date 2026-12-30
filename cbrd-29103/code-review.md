# Code Review Report — CUBRID/cubrid#9529 and testcase PR #6210 (CBRD-29103)

**Question:** do `createdb`, `cub_master` and `loaddb -S` now end cleanly on a signal, without a deadlock and without new ways to fail?

**Result:** yes for every ordinary signal timing tested. The two deadlocks of the issue are fixed, and the testcase separates the fixed engine from the unfixed one. Two low-impact regressions (P3) were reproduced. Neither blocks the merge.

- **Engine PR:** [CUBRID/cubrid#9529](https://github.com/CUBRID/cubrid/pull/9529)
  - PR base: `f180a37d4224c96b4a99c8f6447d479e453cbdc7`
  - Merge base: `44aba607c75cb55a1a2af184f5c73faf01263ac2`
  - Head: `0d3d44ece754e2b0fff5249d7a2e23d0d9ef1cd8`
- **Testcase PR:** [CUBRID/cubrid-testcases-private-ex#6210](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6210)
  - PR base: `e14fcfd33ba4416e5a7c9471c21fda2376d4e313`
  - Merge base: `f1eec024b7b202fc5f37d7fb103b0ef2f50d447a`
  - Head: `a37bf26993731d3406c6aaf8e5d39be205b5baaa`
- **Comparison:** `git diff <merge base> <head>` for each PR
- **Reviewed on:** 2026-12-30 (Asia/Seoul)

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings` for blocking severities (P0: 0, P1: 0, P2: 0). Two confirmed P3 findings are optional improvements.
- **Follow-up review required:** `no`

## Confirmed findings (non-blocking)

### CR-01 (P3): a late Ctrl-C in `createdb` stays set, and the csql initialization file is skipped with exit code 0

- **Location:** [`boot_sr.c:5669`](https://github.com/CUBRID/cubrid/blob/0d3d44ece754e2b0fff5249d7a2e23d0d9ef1cd8/src/transaction/boot_sr.c#L5669) (last check), [`boot_sr.c:1929`](https://github.com/CUBRID/cubrid/blob/0d3d44ece754e2b0fff5249d7a2e23d0d9ef1cd8/src/transaction/boot_sr.c#L1929) (old handler restored), [`file_io.c:1861`](https://github.com/CUBRID/cubrid/blob/0d3d44ece754e2b0fff5249d7a2e23d0d9ef1cd8/src/storage/file_io.c#L1861) (new check)
- **Trigger:** SIGINT arrives after the last check in `boot_create_all_volumes ()` and before the old handler is restored. This is normally milliseconds. It is longer if another process holds the `databases.txt` lock.
- **Cause:** `boot_Init_server_is_canceled` is cleared only when the handler is installed. It stays 1 for the rest of the process. With `--csql-initialization-file`, `createdb` runs `csql ()` in the same process. That restart formats the double write buffer, `fileio_initialize_pages ()` sees the stale flag, and the restart fails with `ER_INTERRUPTED`. `createdb` ignores the result of `csql ()`; that part is older than this PR.

| Build, SIGINT at `cfg_find_db_list ()` in `xboot_initialize_server ()` | Exit code | Database | Initialization SQL |
|---|---|---|---|
| Head | 0, prints `ERROR: Has been interrupted.` | Registered and complete | Not run (`Unknown class "dba.init_ran"`) |
| Head, no signal (control) | 0 | Registered and complete | Run |
| Merge base | 1, prints `Has been interrupted.` | Removed | Not applicable |
| Head, signal, no initialization file | 0 | Registered and complete | Not applicable |

- **Impact:** a script that checks the exit code takes the database as fully initialized. The PR description says that such a Ctrl-C has no effect. That holds for a plain `createdb`, as the last row shows, but not with an initialization file.
- **Severity:** P3, because the window is very short, the user pressed Ctrl-C, and an error is printed.
- **Suggested fix:** set `boot_Init_server_is_canceled = 0` where `xboot_initialize_server ()` restores the old handler.

### CR-02 (P3): SIGTERM no longer ends `cub_master` while `connect ()` to a registering peer blocks

- **Location:** [`tcp.c:1113-1120`](https://github.com/CUBRID/cubrid/blob/0d3d44ece754e2b0fff5249d7a2e23d0d9ef1cd8/src/connection/tcp.c#L1113-L1120), called from `css_accept_new_request ()` and `css_accept_old_request ()` in `master.c`
- **Trigger:** a peer gives `cub_master` the path of a UNIX socket whose backlog is full. `connect ()` then waits.
- **Cause:** the alarm interrupts `connect ()` every second, but the `EINTR` branch jumps back without calling `css_master_is_stop_requested ()`. The PR description names two waits without a limit. This is a third one.

| Build, SIGTERM while the main thread is in `unix_wait_for_peer` | Result |
|---|---|
| Head | Still running after 10 s. It ended only when the peer closed its socket |
| Merge base | Ended after 0.1 s |

- **Impact:** an operator needs SIGKILL. The wait itself is older than this PR. New is that SIGTERM does not end it.
- **Severity:** P3. A normal `cub_server` registers with a fresh listener, so the trigger needs an abnormal peer.
- **Suggested fix:** in the `EINTR` branch, stop when the registered abort callback returns true, as `css_readn ()` does.

## Unverified, non-blocking risks

- **CR-03, debug server only:** [`logtb_kill_local_clients ()`](https://github.com/CUBRID/cubrid/blob/0d3d44ece754e2b0fff5249d7a2e23d0d9ef1cd8/src/transaction/log_tran_table.c#L6563-L6567) tests `process_id > 0` and then reads `process_id` again for `kill ()`. The debug object code has both loads. If another thread resets the client in between, the call becomes `kill (0, SIGABRT)`, which signals the whole process group of the server. The old loop stopped at 0. The window is a few instructions wide in a process that is already aborting. It was not reproduced. Reading the value once into a local variable removes it.
- **Heartbeat waits:** by source, the main thread can also wait for a mutex that a heartbeat worker holds during a blocking `send ()`, or up to about 60 s for the cluster worker in `hb_job_shutdown ()`. The stop flag does not shorten these waits. They were not reproduced on a real HA pair. The second one has a limit.

## Safety facts

| Changed behavior | Fact that makes it safe | Evidence |
|---|---|---|
| `cub_master` main loop | The handler sets the flag before it writes to the pipe, and the loop checks the flag after every `select ()` | 60 signals (SIGTERM and SIGINT) spread over the first 1.2 s after start, HA off and on: 54 ended with exit code 1 and no socket file. The first 6 came before the handlers were installed and had the default effect. No hang |
| Signal handled by the server monitor thread (case 1 of the issue) | That thread only sets the flag. The main thread runs the destructor and the join | gdb delivered SIGTERM in that thread: exit code 1, no abort |
| `createdb` cancel | Every format error path keeps `ER_INTERRUPTED` and removes the volume | 24 signals spread over a whole run of about 17 s: 23 ended with the interrupt message, no regular file and no `databases.txt` entry. The last came after the old handler was restored and ended the process by default. No hang |
| Cancel after full initialization | `boot_server_all_finalize ()` can run again after the error path | gdb sent SIGINT at `logpb_checkpoint ()`, `disk_format_first_volume ()` and before the extra volumes of `--more-volume-file`: exit code 1 and nothing left |
| `loaddb -S` message in `check_commit ()` | The interrupt path leaves by `longjmp ()` in normal code after the message | Default options, `--no-logging` and `-c 5000`: the message appears once, exit code 3, and the reported row counts match the table |
| SIGABRT of a debug server | The same clients are selected as before | `strace` on both builds shows one `kill (<client>, SIGABRT)` and then the signal to the server itself |

A canceled `createdb` leaves an empty `lobfile` directory on both builds, so this is not a change of the PR.

## Testcase PR #6210

The testcase ran unmodified through native `cubrid-testkit` in a container.

| Engine build | Result |
|---|---|
| Head, debug | 4 OK / 0 NOK in 61 s |
| Merge base, debug | 1 OK / 3 NOK. `createdb` and `cub_master` did not end within the 120 s limit (gdb stopped by `timeout`, 124), and `createdb` left 6 files. Only the check of the next `createdb` passed |

- The breakpoints stop inside the code that holds the lock, so each failure on the merge base has the cause that the issue describes.
- `cubrid-tc-rules-check` reports one error for `/tmp` in line 125. It is not a defect: the script only reads the socket path there, with the same default as `css_get_master_domain_path ()`.
- No answer file changes, and no existing testcase changes.
- The CI shell suite passed at the head. The review did not confirm from CI evidence that this testcase was in that run, so its result on the optimized CI build is unconfirmed here.

## Coverage

| Paths | Reviewer | Result |
|---|---|---|
| `master.c`, `master_request.c/.h`, `master_util.c/.h`, `commdb.c` | Systems, concurrency and HA (Opus) | Complete. CR-02 |
| `boot_sr.c/.h`, `file_io.c` | Systems, storage and recovery (Sonnet) | Complete. CR-01 |
| `load_sa_loader.cpp`, `server.c`, `log_tran_table.c`, `log_common_impl.h` | Systems, storage and recovery (Sonnet) | Complete. CR-03 |
| `cbrd_29103.sh` | Systems, storage and recovery (Sonnet), coordinator runs | Complete |

Both reviewers answered the question about the late Ctrl-C independently and reached the same cause. The coordinator replayed CR-01 and CR-02 on both builds.

- **Static analysis:** `cubrid-static-check` on the pinned range reports 0 new cppcheck, clang-tidy and duplication findings.
- **CI at the head:** both builds and the medium, shell, sql and sql_by_cci suites passed at the time of the review.
- **WAL, undo/redo and vacuum:** not applicable. No log record or page format changes.
- **HA:** `cub_master` was started in HA mode on one host. No failover between two hosts was run.
- **Not checked:** the Windows build, and a local optimized build.

**Older defects seen, not caused by this PR:** `css_master_init ()` returns 0 on a setup error, and `main ()` reads 0 as success. A heartbeat child whose `execv ()` fails calls `css_master_cleanup ()`, which removes the socket file of the parent. The `loaddb -S` handler for schema, index and trigger loading still calls server code from the signal handler.

## Budget

Bounded mode, with no hard cap enforced. Two reviewers ran, with no retries. The harness reported about 267,000 and 335,000 tokens for them. The coordinator's use was not measured.
