# Code review: CUBRID/cubrid#9197 and its testcase PR #5771 (CBRD-28806)

Review goal: decide whether the checkpoint daemon can skip its first run after the boot without losing a checkpoint that is needed or was requested, and whether the new shell TC guards that behavior.

## Verdict

**`no-confirmed-findings`: no blocking defect (0 `P0`/`P1`/`P2`).** There are two non-blocking `P3` notes, one per PR.

- The fix works. With the first run held until after the server start, the base takes 1 checkpoint and the head takes 0.
- Every checkpoint that was requested or due in the tests still came, except in one very short window that the code comment already names (`E-1`).
- The new TC fails on the base and passes on the head. It does not notice if one of the three flag changes is removed (`T-1`).

**Follow-up review required: no.** Both notes can be handled or declined by the author.

| PR | Base | Merge base | Head |
|---|---|---|---|
| [CUBRID/cubrid#9197](https://github.com/CUBRID/cubrid/pull/9197) | `17ad4ea5c2f56165798409fb7e07d2898998f5e8` | same | `3e18819d647bd0b72c22318e2cffda4bad0edce0` |
| [CUBRID/cubrid-testcases-private-ex#5771](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5771) | `b5bed3421253bc6d47669b85708980ae5d357bf9` | same | `19814176c6e7c4757573033c6269247e2011f605` |

The engine diff is +17 lines in `src/transaction/log_manager.c`. Review date: 2026-12-16. Both heads were rechecked before publication. Coverage and commands: [pr-9197-review-coverage.md](pr-9197-review-coverage.md).

## What changed

A `cubthread` daemon runs its task once before its first wait. The checkpoint task skipped that run only while the server was still booting. If the thread was scheduled late, the first run came after the boot and took a checkpoint whatever `checkpoint_interval` and `checkpoint_every_size` said.

The PR adds one flag, `log_Checkpoint_skip_first_run`. `log_checkpoint_daemon_init ()` sets it before it creates the thread. Three places clear it: a first run during the boot, the first run after the boot, and `log_wakeup_checkpoint_daemon ()`. A first run after the boot that finds the flag still set checkpoints only if `LOG_ISCHECKPOINT_TIME ()` is true.

Base and head therefore differ in one state only: the first run comes after the boot, nobody asked for a checkpoint, and the log size does not call for one.

## Findings

### E-1 (P3, engine): a request between the first run's test and the daemon's wait is lost

- **Where:** [`log_manager.c:11109`](https://github.com/CUBRID/cubrid/blob/3e18819d647bd0b72c22318e2cffda4bad0edce0/src/transaction/log_manager.c#L11109) up to `waiter::goto_sleep ()` in `src/thread/thread_waiter.cpp`.
- **Trigger:** the first run comes after the boot and skips. Before the daemon starts to wait, `;checkpoint` or a `checkdb` repair asks for a checkpoint. The daemon is not waiting yet, so `waiter::wakeup ()` drops the wakeup, and the flag has already been used.
- **Result:** no checkpoint for that request. With both parameters at `max`, nothing retries it.
- **Reproduction:** in an instrumented build of the head that holds the daemon in this window, one `;checkpoint` gave 0 checkpoints after 5 s. A second `;checkpoint` after the daemon started to wait gave 1.
- **Compared with the base:** the base drops the same wakeup, but its first run has already started a checkpoint by then.
- **Why it does not block:** the window is a few instructions long. The same window exists after every later run, and after every first run that comes during the boot, on both base and head. The code comment says so. No data is at risk: the request is only delayed to the next trigger or the clean shutdown.
- **Suggested action:** none in this PR. A full fix needs a pending-wakeup state in `cubthread::waiter`, which all daemons share.

### T-1 (P3, testcase): the TC does not cover the flag clear in the boot branch

- **Where:** [`log_manager.c:11100`](https://github.com/CUBRID/cubrid/blob/3e18819d647bd0b72c22318e2cffda4bad0edce0/src/transaction/log_manager.c#L11100), and both cases of `cbrd_28806.sh`.
- **Problem:** both cases hold the first run until after the boot, so the branch for a first run during the boot never runs. That branch is the usual one in production. Its flag clear keeps the first interval checkpoint from being mistaken for the first run and skipped.
- **Reproduction:** with that one line disabled, the TC still reports 4 OK. With `checkpoint_interval=1min` and no hold, the first checkpoint then comes 120 s after the start command instead of 62 s.
- **Impact:** a later change could double the delay before the first interval checkpoint and no verdict of this TC would fail. The head itself is correct.
- **Suggested action:** add a case without the hold: `checkpoint_interval=1min` (the minimum), then wait for the first `Checkpoint started` with a limit that separates about 60 s from about 120 s. The PR leaves the interval case out because it takes more than a minute. The TC timeout allows that, so it is the author's choice.

### Smaller testcase notes

These come from reading the TC against the repository's shell rules. None of them can turn a wrong result into an OK.

- A failed compile or `createdb` does not end the script. Each case then waits 30 s and reports NOK. The rules ask for `write_nok`, cleanup, `finish` and `exit 1`.
- The TC does not check that the two `max` values took effect. `cbrd_21737` does this with `cubrid paramdump`.
- The PR text names `cbrd_27836` and `cbrd_27947` as precedents for the shim. Those preload glibc's `libc_malloc_debug.so.0`. The TCs that compile their own shim are `cbrd_28140_execv` and `cbrd_28399`.

## The points the review was asked to cover

Debug builds of base and head ran the same probe. The PR's shim held the first run until the test released it. Counts are `Checkpoint started` lines written after the server start.

| Case | Base | Head |
|---|---|---|
| Nothing requested or due, both parameters `max` | 1 | **0** |
| `;checkpoint` while the first run is held | 1 | 1 |
| `;checkpoint` later, after the first run | works | works |
| `checkpoint_interval=1min`, first run after the boot | at once | 60 s after the release |
| `checkpoint_interval=1min`, first run during the boot | not run | 62 s after the start command |
| Log size limit of 4 MB passed while held | 1 | 1 |
| Log size limit passed after the first run | 1 at once, 1 more from the limit | 0 at once, 2 from the limit |
| Next checkpoint marked due with gdb | 1 | 1 |
| Another checkpoint or a backup marked as running with gdb | 0 | 0 |
| `kill -9`, then restart: checkpoints after the release | 1 | **0** |
| Server stop before the first run | clean, 0 checkpoints | clean, 0 checkpoints |

**A request before the first run.** The request clears the flag and then calls `wakeup ()`. The wakeup is dropped because the thread is not waiting, but the first run sees the cleared flag and checkpoints. With that clear disabled, the request gave 0 checkpoints and case 2 of the TC reported NOK, so the line is needed and the TC guards it.

**Interval and log volume.** A skipped first run starts one full interval. The log size is tested again at each commit, so that trigger does not depend on one wakeup.

**First checkpoint after crash recovery.** Restart recovery ends with its own checkpoint. In the test it had to be deferred, and the boot completed it before the server came up (2 started, 1 finished, on base and head). The head added none after that. A second `kill -9` with no later checkpoint recovered all 44,500 rows, and `checkdb` returned 0. If the boot's retry also fails, it marks the next checkpoint as due at once, and the first run honors that mark.

**Shutdown before the first run.** The stop waits for the thread. Once released, the thread sees the stop request and leaves without running the task. The restart needed no recovery.

**HA.** In maintenance mode the server counts as restarted slightly before the boot ends. The base could take a checkpoint inside that part of the boot, and the head skips it unless one is due. This comes from reading the code only.

## Testcase result

| Build | Case 1 held | Case 1: 0 checkpoints | Case 2 held | Case 2: 1 checkpoint |
|---|---|---|---|---|
| Base `17ad4ea5c2` | OK | **NOK** (1) | OK | OK |
| Head `3e18819d64` | OK | OK | OK | OK |
| Head without the clear in the wakeup | OK | OK | OK | **NOK** |
| Head without the clear in the boot branch | OK | OK | OK | OK (`T-1`) |

This agrees with the table in PR #5771.

## Limits

- All runs used debug builds. The author reports release and ASan runs, which this review did not repeat.
- Nobody has produced a real failure of the boot's retried checkpoint. Both the author and this review set the resulting state with gdb. The path from that failure to the state was read in the source.
- The HA maintenance path was read, not run.
- The engine PR's `test_sql` and `test_sql_by_cci` checks are red. The author attributes them to failures that `develop` shares. This review did not confirm that, because the local CI index had not caught up with this head. CI is a separate merge condition.
- One old risk was seen and not tested: `looper::put_to_sleep ()` checks for a stop request before it takes the waiter's lock, so a stop in that gap could wait for a full interval. The PR does not change it.

## Budget

Bounded mode, no hard cap enforced. Two reviewers instead of the usual five, because the engine change is 17 lines around one flag: engine (Opus; about 195,000 tokens, 19 tool calls) and testcase (Sonnet; about 221,000 tokens, 58 tool calls, above its target of about 25). Both answered the question about lost checkpoints independently and reached the same answer: only the `E-1` window. Coordinator usage was not measured.
