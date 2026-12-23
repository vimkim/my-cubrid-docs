# Code review: CUBRID/cubrid#9442 (CBRD-28864) at head `0c73a2bab5`

This is the fourth review of [CUBRID/cubrid#9442](https://github.com/CUBRID/cubrid/pull/9442). It checks whether the new commit fixes the findings of the [previous report](code-review-attempt3.md), and whether it breaks anything else. It is for the PR author and the engine reviewers. Date: 2026-12-23 (Asia/Seoul).

**Result: changes required.** The new commit fixes F2 and F3, and F1 stays fixed. Two other defects are confirmed:

- **F4 (engine):** if the last client leaves a prepared 2PC transaction behind, the server stays in `TO_BE_STANDBY`. The base build reaches `standby`. A one-line fix worked in our test.
- **TC-11 (testcase):** `cbrd_28864` can fail when the engine is correct, because it stops `copylogdb` before the log copy is complete.

F4 came in with the previous commit, `b8d08a3045`. Our last report saw this case and wrongly called it older than the PR.

## Verdict and follow-up

| Field | Value |
|---|---|
| Verdict | `changes-required` |
| Confirmed findings | P0 0, P1 0, P2 2 (F4, TC-11), P3 0 |
| `blocking_count` | 2 |
| Follow-up review required | **Yes**: a delta review after the fix |
| Developer decision required | No, see below |
| Formal GitHub review | Not submitted. The PR author is the authenticated account, and GitHub does not allow a formal review of one's own PR |

**Is this a design disagreement after four rounds?** No. Each round found a different, reproducible defect, and the author fixed each one that was reported. F4 also has a clear expected result: the base build reaches `standby`, and CBRD-27649 already made the neighbouring counter ignore such transactions.

## Status of the previous findings

| ID | Status | Evidence |
|---|---|---|
| F1, server stuck in `TO_BE_STANDBY` when clients leave together | **Still fixed** | 37 one-node rounds with 2 or 16 clients, debug and release: 0 stuck |
| F2, slow `changemode -m maintenance` | **Fixed** | 16 `RO` sessions, 4 workers: 5.2 s debug, 5.1 s release (was 15.1 s). 3 sessions, 1 worker: 5.2 s |
| F3, commit stalls on an active master | **Fixed** | 0 stalls over 2 s in 6 runs, debug and release; longest gap 0.77 s (was up to 12 s) |
| TC-7, blank line 2 | **Fixed** | Read |
| TC-8, lost trace | **Fixed** | The Scenario 2 trace is in the log again |
| TC-9, verdict numbers | **Fixed** | Numbers follow the run order |
| TC-10, overlap not proven | **Addressed** | The description says the check is probabilistic |
| TC-5, commit message form | Fixed for the new commit | The two older commits would need a force-push; not blocking |
| E-2, magic numbers | **Fixed** | `CSS_HA_STATE_CHECK_WHENCE` in `server_support.h` |

## Pinned scope

| Item | Value |
|---|---|
| Head | `0c73a2bab57211b898a0cf4f331afa9b67c4e656` |
| Base and merge base | `683b9d6af7983b1ed502048872ed40e1436e825f` |
| Comparison | `git diff 683b9d6af7983b1ed502048872ed40e1436e825f 0c73a2bab57211b898a0cf4f331afa9b67c4e656`: `src/connection/server_support.c`, `src/connection/server_support.h`, `src/transaction/boot_sr.c`, +89/-93, patch SHA-256 `dbbb6c538ba9d35ec651de25b3f471a04711bfe7217d27ef67c5d88c573ed9f9` |
| Previous head | `b8d08a3045ca4be61b8c47b83975c84310ba48da` |
| Incremental diff | One commit, +29/-25 |
| Testcase | [cubrid-testcases-private-ex#6106](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6106) at `e99aa18f9c7fcf380758feebf15407057ce08981`. [cubrid-testcases#5344](https://github.com/CUBRID/cubrid-testcases/pull/5344) has no change |

## Confirmed findings

### F4 (P2): a prepared transaction left by the last client keeps the server in `TO_BE_STANDBY`

**What happens.**

1. A client prepares a 2PC transaction and disconnects. The server keeps the transaction and marks it as a *loose end* ([`isloose_end`](https://github.com/CUBRID/cubrid/blob/0c73a2bab57211b898a0cf4f331afa9b67c4e656/src/transaction/log_tran_table.c#L1413)): it has no connection any more.
2. The new check runs after the client's index is released and asks [whether any normal client is left](https://github.com/CUBRID/cubrid/blob/0c73a2bab57211b898a0cf4f331afa9b67c4e656/src/connection/server_support.c#L1584).
3. [`logtb_count_clients`](https://github.com/CUBRID/cubrid/blob/0c73a2bab57211b898a0cf4f331afa9b67c4e656/src/transaction/log_tran_table.c#L2285) still counts the loose end, so the answer is yes and the server does not move to `standby`.

After that, no client exit can end the drain, and new clients are rejected. The base build did not have this problem because it checked before the release and allowed for the leaving client itself.

**Reproduction.** One-node HA server in `maintenance`. A local `csql` runs an `INSERT` and `PREPARE TO COMMIT 7;`. Then `cubrid changemode -m standby`, and `csql` exits.

| Build | State after `csql` exits | New `csql` |
|---|---|---|
| Base `683b9d6af7`, debug | `standby` within 1 s | Accepted |
| `0b05b2fe30`, debug | `standby` within 1 s | Accepted |
| **This head, debug and release** | **`to-be-standby` after 1, 5 and 10 s** | **Rejected: "The server is changing to standby mode."** |
| This head, debug, without `PREPARE` | `standby` | Not checked |
| This head, debug, with the fix below | `standby` within 1 s | Not checked |

`cubrid changemode -f` did not end the state. One attempt with `cubrid killtran -f` did not either, but we did not study why, so do not read it as proof that `killtran` cannot help.

**Why P2.** The result is a server that rejects clients until someone intervenes, and it happens every time. It needs a 2PC transaction prepared from a local client during maintenance, which is rare. If the team considers that unsupported, P3 would be reasonable.

**Suggested fix, built and tested.** Skip loose ends in `logtb_count_clients`, as `logtb_count_not_allowed_clients_in_maintenance_mode` just below it already does:

```c
if (tdes != NULL && tdes->trid != NULL_TRANID && !tdes->isloose_end)
```

The function is called only from `server_support.c`, for this drain. With the fix, the F4 case reaches `standby`, 24 F1 rounds had 0 stuck, and the F2 case still took 5.3 s. As on the base build, a `standby` server can then hold an undecided transaction and its locks. Our earlier fix suggestions were not built before we published them; this one was.

### TC-11 (P2, testcase): `cbrd_28864` can fail when the engine is correct

**What happens.** `prepare_db_and_copylog` starts `copylogdb`, waits until `applyinfo` prints `Append LSA`, then stops `copylogdb`. `applyinfo` prints that line for any copied header, complete or not, so the wait does not wait for the copy. If the header is not yet `SYNCHRONIZED`, [`applylogdb` retries forever](https://github.com/CUBRID/cubrid/blob/0c73a2bab57211b898a0cf4f331afa9b67c4e656/src/transaction/log_applier.c#L14529), and Scenario 2 stops with `2-host applylogdb did not reach working state`.

**Reproduction.** We repeated the prepare step 25 times per run and read `HA file status` after `copylogdb` stopped:

| Build | Wait as written: incomplete copies | Wait for `SYNCHRONIZED`: incomplete copies |
|---|---|---|
| Base, debug | 18 of 25 | 0 of 25 |
| This head, debug | 28 of 50 | 0 of 25 |
| This head, release | 11 of 25 | Not run |

A full run fails less often than this loop. With the wait as written, Scenario 2 failed in 3 of 17 starts: one on the base build, one on this head (release) and one on this head with the F4 fix. The test host was busy, which probably raises the rate.

**Suggested fix, tested.** Wait for the state itself:

```sh
wait_until 60 eval "timeout 30 cubrid applyinfo -v -L '$copy_dir' '$db' 2>&1 < /dev/null | grep -qE 'HA file status +: SYNCHRONIZED'"
```

**A second, rarer cause remains.** With this fix, 3 of 4 full runs passed 7 of 7 and one still failed in the same place. There the server closed the connection of `applylogdb` while it was starting. We saw the same loss on the base build, see [Older behaviour](#older-behaviour-not-caused-by-this-pr). The testcase should therefore also survive one lost applier, for example by starting it again when it exits. We have not tested a fix for this part.

This probably also explains the one failure we could not explain in the first report: its log shows the same lost connection.

## Minor, non-blocking

- **TC-12, PR description of #6106.** The bullet for Verdicts 6 and 7 lists the `applylogdb` timeout and `ha_init_timer_in_msec`, which belong to Scenario 1. The squash message still starts with `Add testcase for`, not `Add shell testcase for`.
- **TC-6, comments.** Scenario 1 does not say that `applylogdb` exits at once there, because its configuration turns HA off.
- **F4 coverage.** No testcase covers the prepared transaction. The F4 steps are short enough to add as a verdict.

## Corrections to the previous report

- It listed the prepared-transaction case under "Not covered by the fix", as older than this PR and with no known way to reach it. Both statements were wrong for the last client: see F4.
- It said F2 needs more clients than connection workers. From the source, one client leaving on its own early in the switch could also have blocked its worker. F2 is fixed, so nothing is left to do.
- It called TC-6 fixed. One comment is still missing, see above.

## Older behaviour, not caused by this PR

**A server in `TO_BE_STANDBY` can drop `applylogdb`.** Every 2 seconds, each connection worker [closes the connections that are not in a transaction](https://github.com/CUBRID/cubrid/blob/0c73a2bab57211b898a0cf4f331afa9b67c4e656/src/connection/connection_worker.cpp#L1328), and the code does not exempt `applylogdb`. In repeated starts, the applier lost its connection in 3 of 43 on the base build, 2 of 48 on this head (debug) and 1 of 24 (release). The server stayed alive every time. That the timer closes these connections is our reading of the source; we did not trace a single close. This PR does not change that file. We suggest a separate issue.

## What was checked and is safe

| Fact | Evidence |
|---|---|
| Reading the state without the lock cannot miss the end of the drain | `css_change_ha_server_state` sets the state before it counts clients, and the count and the index release both use `TR_TABLE_CS` |
| The state can change between the read and the lock | State and count are both tested again under the lock |
| Outside `TO_BE_STANDBY`, a leaving client no longer takes `CSECT_HA_SERVER_STATE` | Source, and the F2 and F3 runs |

In `TO_BE_STANDBY`, the last client to leave can still wait for the lock on its connection worker. That wait is bounded and similar to the base build, so we do not count it as a finding.

## Checks run

| Check | Result |
|---|---|
| `cbrd_28864` at this head | 7 of 7 OK in 5 full runs: debug 4, release 1. TC-11 describes failures in other runs |
| `cbrd_28864`, new version on `0b05b2fe30`, debug | NOK on the concurrent drain, as expected |
| CI run [51294456431](https://github.com/CUBRID/cubrid/actions/runs/51294456431) | Debug build, release build and `test_medium` passed. `test_shell`, `test_sql` and `test_sql_by_cci` were still running |

`cubrid-static-check 683b9d6af7983b1ed502048872ed40e1436e825f 0c73a2bab57211b898a0cf4f331afa9b67c4e656` exited 0:

| Check | New findings |
|---|---|
| cppcheck | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code | 0 |
| Function complexity | 0 flags. `xboot_register_client` grew from 34 to 37 and `css_check_ha_server_state_for_client` from 7 to 9; no action needed |

The changed header was analyzed only through the `.c` files that include it.

`cubrid-tc-rules-check --pr 9442 --base origin/develop --fetch`:

```text
cubrid-testcases-private-ex
cubrid-tc-rules-check origin/tc/pr-9442 (e99aa18f9c) vs origin/develop (merge-base 9656dc6e3e)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped

cubrid-testcases
cubrid-tc-rules-check origin/tc/pr-9442 (3c746f9ff4) vs origin/develop (merge-base bebd9d6213)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

The checker covers format only and does not report TC-11.

## Coverage and limits

The per-path table is in [code-review-coverage-attempt4.md](code-review-coverage-attempt4.md).

- The same two reviewers checked the delta: one for the engine (Opus), one for the testcase (Sonnet). The engine reviewer found F4 and the coordinator reproduced it. The coordinator found TC-11.
- Not tested: a real multi-node cluster, a real replica, the CI pod, and a real XA transaction manager. F4 was reproduced with `csql`.
- The two-node drain probe gave only 2 usable rounds, both correct, before the server was promoted.
- Budget: bounded mode, about 30 tool calls per reviewer as a target, no hard cap.

## Conditions to finish the review

1. The F4 steps reach `standby` on debug and release builds.
2. The F1, F2 and F3 checks still pass.
3. The testcase waits for `SYNCHRONIZED`, survives one lost applier, and passes repeated runs.
