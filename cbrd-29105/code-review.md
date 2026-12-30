# Code Review Report — CUBRID/cubrid#9526 and cubrid-testcases-private-ex#6207 (CBRD-29105)

**Question:** after this change, does a process keep working when the program of `event_handler` has ended, and does the new testcase prove it?

**Result:** yes, within the inspected scope. The hang and the crash at server stop reproduce on the base and are gone on the head, in debug and release builds. No blocking defect was found. Two small behavior issues and some testcase improvements are listed as optional.

| | Engine PR | Testcase PR |
|---|---|---|
| PR | [CUBRID/cubrid#9526](https://github.com/CUBRID/cubrid/pull/9526) | [CUBRID/cubrid-testcases-private-ex#6207](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6207) |
| Head | `03b236ad3f508c7bfb8551549c4c979a57ed62f3` | `aaae63906b985ed8da7312c90d61cfc10df71285` |
| Merge base | `44aba607c75cb55a1a2af184f5c73faf01263ac2` | `f92f70cedfca80f361a0ad32edb4c4c67c1985e4` |
| Base branch tip (GitHub) | `d38fe2ecc122d58c37c5f6bfc8f62ea86b517492` | `f92f70cedfca80f361a0ad32edb4c4c67c1985e4` |
| Files | `src/base/error_manager.c`, `src/base/error_manager.h`, `src/communication/network_sr.c` | `shell/_06_issues/_26_2h/cbrd_29105/cases/cbrd_29105.sh` |

Reviewed on 2026-12-30 (Asia/Seoul). Comparison: `git diff 44aba607c7 03b236ad3f` (patch SHA-256 `560dfdb249dcc485309ead7b0f33dcb74aa2bd213369705711f86b271c03f8c6`).

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings` for blocking defects (P0: 0, P1: 0, P2: 0). P3: 2.
- **Follow-up review required:** `no`.

## What changed, and why it is safe

| Behavior | Fact that makes it safe | Evidence |
|---|---|---|
| The broken pipe is reported after the error log mutex is released | `er_set_internal ()` unlocks at line 1725 and calls `er_event_end_broken_pipe ()` at line 1740. The pipe is detached from `er_Event_pipe` under the mutex, so one thread owns it and the nested `er_set ()` cannot reach `er_event_send ()` again | Runs with a dead handler, also with -660, -664, -665 and -666 in `event_activation_list`; 256 concurrent violations per build with handlers that end at random moments: every statement got its own error |
| The error of the caller stays the current error | The nested error goes to its own stack level, and `std::stack` over `std::deque` does not move the other levels, so the `crt_error` reference stays valid | csql printed the unique violation in every run |
| SIGPIPE is blocked for one thread instead of a process-wide handler with a jump | `write ()` raises SIGPIPE in the writing thread. A blocked signal is queued even when the process ignores it, and `sigtimedwait ()` takes it back. A SIGPIPE that was already pending is left alone | Stand-alone probe of the PR's functions: default, ignored and handled dispositions, and 200,000 broken sends next to a second thread that received all of its own signals |
| `er_event_final ()` runs before the error context goes away | `net_server_start ()` calls it before `cubthread::finalize ()`; `er_final ()` calls it before it deletes the client context | Server stop and `cubrid compactdb -S` with a live handler: "stopped" arrives. On the debug base, `compactdb -S` aborts in `get_thread_local_context ()` |
| `cub_pl` no longer keeps the pipe open | `FD_CLOEXEC` on the write end | `/proc/<pid>/fd`: the server holds the pipe and its PL process does not |

Recovery, replication and on-disk or protocol compatibility are not affected: no log record, page, replication item or message format changes.

## Checks run

The testcase ran unmodified through `cubrid-testkit` (native shell family, contained, one disposable install per attempt).

| Engine build | Testcase result |
|---|---|
| Head, debug | 5 OK / 0 NOK |
| Head, release | 5 OK / 0 NOK |
| Base, debug | NOK at setup: the server does not start with this handler |
| Base, release | 5 NOK: both csql calls and `cubrid server stop` hit the 60 s limit, no report was logged, and the stuck server blocked the start for check 5 |
| CI run [52454280677](https://github.com/CUBRID/cubrid/actions/runs/52454280677), head merged with `develop` | passed |

Separate probes on the release base, outside the testcase:

- With a live handler, `cubrid server stop` returned 0 but `cub_server` left a core dump, and the handler never got the last "stopped" message. The head stops without a core dump and sends it.
- The PL process of the base held the same pipe as the server. On the head it does not.
- The core dump of the base shows `net_server_start ()` → `er_event_final ()` → `er_set ()` → `er_log ()` → `logtb_get_current_tran_index ()`, after the thread entries are destroyed.
- The hang on the base depends on when the handler ends. If the pipe breaks while the server starts, the jump out of the signal handler leaves SIGPIPE blocked in the main thread, and all threads created later inherit that (142 of 142 threads, 3 of 3 runs). Later broken pipes are then neither reported nor fatal. The testcase still catches this case by source: check 3 expects one report, and check 5 expects a clean stop.

- Release builds used `-Wno-error=return-local-addr`, because the host GCC stops on `src/object/object_domain.c`, which neither PR changes.
- `cubrid-static-check`: no new cppcheck, clang-tidy or duplication finding.
- `git merge-tree` with `develop` (`85a78bd73a`): no conflict, although `develop` also changed `er_set_internal ()`.
- `cubrid-tc-rules-check`: 0 errors, 3 warnings (two commit titles, one `sleep` without a comment).
- CI `test_shell` failed on three other testcases (`cbrd_25894`, `cbrd_28971`, `41_loaddb_compat_pkg_routine_name`), which `cubrid-tc-health` classifies as flaky.

## Optional improvements (P3, non-blocking)

### R-1: the handler program can now start with SIGPIPE ignored

`src/base/error_manager.c:607`. The base set a SIGPIPE handler function around `popen ()`, and `exec ()` resets such a signal to its default. The head leaves the signal as the process has it, and an ignored signal stays ignored in the child.

- **Reproduction:** `bash -c "trap '' PIPE; cubrid server start pdb"` with a handler that prints its own `SigIgn`. Base: `0000000180000004`. Head: `0000000180001004`, where `0x1000` is SIGPIPE.
- **Who is affected:** processes that ignore SIGPIPE before they start the handler. By source, these are CAS (`cas_common_main.c:592`) and the processes that `cub_master` starts (`master.c:290`).
- **Effect:** a pipeline in a handler script gets write errors instead of ending quietly, and a shell script cannot undo it with `trap`.
- **Possible fix:** set SIGPIPE to its default in the child, or keep a caught handler only around `popen ()`.

### R-2: the report at server stop names the handler `"(null)"`

`src/base/error_manager.c:558`. `xboot_shutdown_server ()` frees the parameters before `net_server_start ()` calls `er_event_final ()`, so `prm_get_string_value (PRM_ID_EVENT_HANDLER)` is NULL.

- **Reproduction:** the handler ends early, no error of the list occurs, then `cubrid server stop`. The server log gets `Event handler pipe broken, "(null)"`. There is no crash.
- **Possible fix:** keep the handler name when the pipe is opened.

### Testcase

1. **No client or standalone process is covered.** csql does not start a handler of its own: its error manager starts before the parameters are loaded. `cubrid compactdb -S` does, and it covers the reordered `er_final ()`: the debug base aborts and the head ends normally.
2. **Lines 138 and 153** use `kill -9`; the rulebook asks for `xkill_pid` and `auto_restart_server=no`.
3. **Line 97** ignores the exit status of the setup csql, so a timeout there is not reported as a setup failure.
4. **Line 36** leaves `csql.err` behind.
5. **Squash message:** "reports a broken pipe to the event handler" reads as if the handler gets the report. The report goes to the error log.

## Existing limits that this PR does not change

- **The process waits for the handler without a limit.** `pclose ()` returns only when the program ends, as the PR description says. With a handler that ignores the end of its input, `cubrid server start` on the head waited 47.5 s, until the probe ended the handler. With a handler that closed its input and went on for 15 s, the statement that hit the broken pipe took 7.6 s and a second session on the same key took 5.6 s. glibc `fclose ()` on a `popen ()` stream waits in the same way.
- **A handler that is alive but does not read** can fill the pipe. `er_event ()` then blocks with the error log mutex held, and every thread that logs an error waits. This gives the same symptom as CBRD-29105 and deserves its own issue. Source argument, not run.
- **A fatal error with `inquire_on_exit` set to exit** calls `er_final ()` from `er_log ()` with the mutex held. The default is not to exit. Source argument, not run.

## Coverage and limits

| Area | Reviewer | Result |
|---|---|---|
| `error_manager.c/.h`: signals, pipe ownership, recursion, Windows branches | Systems and concurrency (Opus) | Complete, no blocking defect |
| `network_sr.c`, callers of `er_init ()` / `er_final ()`, HA processes, testcase | Lifecycle and testcase (Sonnet) | Complete, no blocking defect |
| Shared question: can a thread still hang, crash, or lose its error because of the handler? | Both, independently | Same answer: only through the existing limits above |
| Builds, testcase, runtime probes | Coordinator | Table above |

- Not run: CAS with a live database connection, HA processes, and a Windows build. These rest on source reading.
- Budget: bounded mode, 2 reviewer agents, no hard cap enforced, no retries.
- CI state and the TC Merge Gate are outside this verdict.
