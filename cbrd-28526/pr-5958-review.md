# Testcase review: CUBRID/cubrid-testcases-private-ex#5958 (`CBRD-28526`)

This review checks whether the new shell testcase `cbrd_28526` in [CUBRID/cubrid-testcases-private-ex#5958](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5958) judges correctly, reaches the bug paths it claims, and gives the same result on every run. It covers the snapshot of 2026-12-29 (Asia/Seoul).

## Result

- **Verdict:** `no-confirmed-findings` (formal review event: `APPROVE`). No P0, P1, or P2 defect.
- **Follow-up review required:** `no`.
- **With the engine fix:** 14 of 14 verdicts OK in 2 of 2 local debug runs, and the case passed in the engine PR's CI (optdebug) at this exact head.
- **Without the engine fix:** 5 OK and 9 NOK on debug. The author had not run scenario D on plain develop; this run fills that gap.
- **Main improvement (P3, `N-01`):** no verdict guards the issue's own path, a checkpoint that waits for another thread's failing write. The testcase says that path cannot be reached without a debugger. A 30-second scenario with the same shim reaches it.

## Snapshot

| Field | Value |
|---|---|
| Testcase PR | [#5958](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5958), branch `tc/pr-9342`, testcase author InChiJun |
| Base = merge base | `4ccc2e808d6c2096eccdc40a4a0e72f828a46512` |
| Head | `2e2225c0fd1337aacf1e824b27d9e8bd0ca9b4eb` |
| Comparison | `git diff 4ccc2e808d6c2096eccdc40a4a0e72f828a46512 2e2225c0fd1337aacf1e824b27d9e8bd0ca9b4eb` (2 files, +680) |
| Engine with the fix | [CUBRID/cubrid#9342](https://github.com/CUBRID/cubrid/pull/9342) at `a8f6fe54857f6403cb355fa686904ca7c223f7a6` |
| Engine without the fix | `531e34d0c71abac31ded256dacf687871d9913be` |

The review of the engine change itself is separate: [pr-9342-review.md](pr-9342-review.md). It requested changes, and this approval does not alter that.

## What was run

Each local run used a separate copy of the install and of CTP under the native shell runner, in containment. The host was heavily loaded (load average 325 to 644 on 80 CPUs), so the passing runs also test the wait limits.

| Engine (debug) | Testcase | Result |
|---|---|---|
| With the fix, `a8f6fe548` | `cbrd_28526`, 2 runs | 14/14 OK both times |
| Without the fix, `531e34d0c` | `cbrd_28526`, 1 run | 5 OK, 9 NOK |
| With the fix, but the `flush_wait_error` check removed | `cbrd_28526`, 1 run | 14/14 OK: the removal is not detected |
| With the fix | Review probe (see `N-01`), 1 run | 3/3 OK |
| Without the fix | Review probe, 1 run | NOK: assert in `pgbuf_flush_if_requested ()` |
| With the fix, but the `flush_wait_error` check removed | Review probe, 1 run | NOK: assert in `pgbuf_flush_seq_list ()` |

CI evidence: [run 51545043589](https://github.com/CUBRID/cubrid/actions/runs/51545043589) merged testcase head `2e2225c0f` and engine head `a8f6fe548`. `cbrd_28526` passed there in 24 seconds. The one shell failure in that run is another testcase, a known flaky one.

### Verdicts without the fix

| Verdict | Result | Reason in the result file |
|---|---|---|
| A1, A4, B1, B3, C4 | OK | Expected: these check the setup, recovery, or a state that the old code also reaches |
| A2, A3 | NOK | `assert` in `pgbuf_flush_seq_list ()`; the checkpoint logs -977 and never -978 |
| B2 | NOK | `assert` in `pgbuf_flush_all_helper ()` during the shutdown |
| C1, C2, C3 | NOK | `SUCCESS: The key has been changed`, although the only write failed |
| C5 | NOK | One failed write and no retry |
| D1, D2 | NOK | `D did not run`: C(a) reported success, so there was no page number to use |

D therefore proves nothing on plain develop, and C already detects that build. D does its work on an engine that reports the error of `heap_flush ()` and still treats the end of a wait as success. The author ran it on such an engine, and both D verdicts were NOK there.

## Improvements that do not block the merge (P3)

### `N-01`: the issue's own path is reachable, and nothing guards it

- **Location:** [`cbrd_28526.sh` lines 57 to 60](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2e2225c0fd1337aacf1e824b27d9e8bd0ca9b4eb/shell/_06_issues/_26_2h/cbrd_28526/cases/cbrd_28526.sh#L57-L60), "which no fault injection reaches from SQL".
- **Why it matters:** the issue is about a checkpoint that waits for another thread's write and counts its failure as a success. In A the checkpoint writes the page itself. In D the key change is the thread that waits. With the `flush_wait_error` check removed from the engine, all 14 verdicts stay OK. The PR states this gap openly; only the reason it gives is wrong.
- **How to reach it:** the vacuum master keeps the first and last vacuum data pages write-latched. A checkpoint cannot write those pages, so it asks the vacuum master to write them and waits. `hornetmj` described this path in the [review of the engine PR](https://github.com/CUBRID/cubrid/pull/9342#discussion_r5029763679).
- **Probe used here:**
  1. Keep the testcase's setup and add `vacuum_log_block_pages=4`.
  2. In the shim, fail a write only when `prctl (PR_GET_NAME)` returns `vacuum-master`.
  3. Insert 20,000 rows, update all, and delete half, with a commit after each statement. This changes the vacuum data page.
  4. Create the flag file, run `;checkpoint`, and check three things: the shim saw a failed write, -977 is followed by -978, and there is no crash dump.
- **Limit:** the probe was run on debug builds only. Its two NOK results come from asserts, so a release build may not tell the engines apart.
- **Suggestion:** add this as a scenario. Otherwise, correct the sentence and name the vacuum master path under "Not tested".

### Smaller points

| ID | Location | Point | Suggestion |
|---|---|---|---|
| `N-02` | "Not tested", lines 56 to 61 | The engine PR also fixed a second case that `lht1199` reproduced: the checkpoint writes the *old* copy successfully while the key change waits. The hold in the shim applies only to writes that then fail, so no scenario covers this case, and the list omits it. | Let the hold also apply to a write that succeeds, or list the case |
| `N-03` | Line 423 | `grep -q "'PGBUF_SUSPENDED'"` would also match an error message that repeats the query, so `waited=yes` could be wrong. Not observed; argued from the source. | Match a result row, or reject output that contains `ERROR` |
| `N-04` | Lines 268 to 271 | On release the script appends an INFO line to the `.result` file. `writing-rules.md` says to leave that file unchanged while the testcase runs, and a non-empty file also turns off CTP's check for an empty result. The line says only C tells the engines apart, but C also makes D1 and D2 NOK. | Print the line to the console only, and correct the text |
| `N-05` | Lines 324 to 378 | The description says the flushes "report the error". A and B never check that the I/O error is in the server log. | Look for error -14 after the checkpoint and the shutdown |

## Safety facts

| Fact | Evidence |
|---|---|
| The shim sees every data page write of the server | Source: with `double_write_buffer_size=0` the page flush calls `fileio_write ()`, which ends in `pwrite ()` on Linux in both debug and release. Run: the logs show `pwrite64` calls at the expected page offset. |
| Only the intended writes fail | Probe of the shim: the offset filter, the process name check, `FAIL=1`, and the hold all work; 64 parallel writers produced no lost or damaged log lines. |
| No other data page write disturbs C(a) and C(b) | Source: a checkpoint is not due, the page flush daemon has no work on a 20 MB database, and each start follows a clean stop. Run: a single offset in every run. |
| A slow machine does not change the result | Two full passes under the load given above. Every wait has a limit, and the hold in the shim ends after 120 seconds. |

## Not covered by this review

- No local release build was run. The author reports 4 of 4 passes on release; for release without the fix, this review relies on the source and the author's runs.
- The probe is not a finished testcase. It ran once on each engine.
- If the engine PR changes again, especially `pgbuf_flush_with_wal ()` or `flush_wait_error`, rerun this testcase on the new head before the merge.

## Review method and budget

Two reviewers worked independently (Opus on the shim and engine paths, Sonnet on the script and rulebook), and the coordinator ran the builds and tests. Both answered the same question on false NOK and false OK results; neither found a schedule that makes a correct engine fail. The mode was bounded with a target of about 15 minutes per reviewer, which both met. No hard limit was enforced. Measured use was about 299,000 and 335,000 tokens; the coordinator's use is unknown.

`cubrid-tc-rules-check` reported no errors and two warnings on commit titles. The bot squashes the commits under the PR title, which has the correct form. Details per path are in [pr-5958-review-coverage.md](pr-5958-review-coverage.md).
