# CUBRID/cubrid#9020 and cubrid-testcases-private-ex#5543 delta review 2 (CBRD-28199)

Goal: re-review what changed after vimkim's APPROVE of 2026-12-16 (engine `395005d5`, TC `66075a8c`), on the author's re-request.

**Result:** the engine change is still correct, and its new comment is accurate. The testcase does not work on current develop. [#9225](https://github.com/CUBRID/cubrid/pull/9225) (CBRD-28900) reached develop on 2026-12-17 10:58 KST. It makes the server and the standalone client refuse statements in a prepared transaction. The SELECT of case5 runs after `ATTACH` to the prepared branch, so it is now refused. On develop, case5 fails with the fix and without it. This is the `test_shell` failure in CI for this PR.

The fix still has an effect on develop: a `;.hist on` watch keeps counting after `ATTACH` only with the fix (24 page fetches against 0, see below). Case5 can be rewritten to check that.

## Snapshot

| | Engine | TC |
|---|---|---|
| PR | [CUBRID/cubrid#9020](https://github.com/CUBRID/cubrid/pull/9020) (author hornetmj) | [CUBRID/cubrid-testcases-private-ex#5543](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5543) |
| Base = merge base | `7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e` | `f6fa2fa96db7ed1548d62588234eafa968f853d4` |
| Head | `105e106d00170ab587949235bfc6f1e1a22bf57f` | `f412c969da8462e3ab66aea1142ce4baa18d082f` |
| Earlier reviewed head (2026-12-16) | `395005d5d942c54ac03eaf2cce1efbae6838aa35` | `66075a8cc245ee8556bf6b967be016618bda3506` |
| Delta | `105e106d00`: comment of `perfmon_tran_slot ()` | `f412c969d`: `cbrd_28199.sh` (+59/-24) |

Date: 2026-12-17. Each formal review applies to the whole PR at its head. The [first review](code-review-pr9020-9b435e8/report.md) and the [first delta review](pr-9020-delta-review.md) cover the parts that did not change.

## Verdict

| PR | Verdict | P0/P1/P2 | P3 | Follow-up review required |
|---|---|---|---|---|
| #9020 | `no-confirmed-findings` (nothing blocking) | 0 | D-3 | no |
| #5543 | `changes-required` | P2: T-1 | T-2 | yes: after case5 is rewritten |

## Answers to the three questions of this review

### 1. Is the engine delta only a comment, and are the comment and the PR description accurate?

The delta is only a comment. `git diff 395005d5d942 105e106d0017` changes 5 lines and removes 4, all in the comment block above `perfmon_tran_slot ()` ([perf_monitor.h:170-174](https://github.com/CUBRID/cubrid/blob/105e106d00170ab587949235bfc6f1e1a22bf57f/src/base/perf_monitor.h#L170-L174)). The function body is the same.

The comment matches the code: in SA mode, index 0 goes to row 0, every positive index goes to row 1, and a negative index is returned unchanged. It no longer says that SA mode has only two rows, which was D-1 of the last review. "A watch started before `ATTACH` keeps counting after it" is still true on develop, as the probe below measures.

The PR description is accurate for the PR's base `7f707af0`, but not for current develop. This is D-3:

- Purpose: "`ATTACH` 뒤 질의는 새 번호 칸에 쌓인다". On develop with #9225, a query after `ATTACH` is refused when it executes. Only its compilation, and `COMMIT` or `ROLLBACK`, run in the attached transaction.
- Verification: "case5 head OK". On develop with the fix, case5 is NOK in CI and in two local runs.

All 12 row lookups still go through `perfmon_tran_slot ()` on the CI merge `4f6c6d04`. Develop changed `boot_sr.c` and `log_tran_table.c` since the base, but not their perfmon calls.

### 2. Does the TC fail without the fix and pass with it, and is it stable?

On the PR's base it does. On current develop it does not.

| Build (debug_gcc) | Commit | Runs | case1-4, case6 | case5 |
|---|---|---|---|---|
| head | `105e106d00` | 3 | OK in all runs | **OK** in all runs |
| base, no fix | `7f707af0ce` | 3 | OK in all runs | **NOK** in all runs: fetches `0` |
| develop + fix (the CI merge) | `4f6c6d04b6` | 2 | OK in all runs | **NOK** in all runs: SELECT refused, `-1443` |
| develop, no fix | `097d4ab5ae` | 2 | OK in all runs | **NOK** in all runs: SELECT refused, `-1443` |

The `4f6c6d04b6` build is the same commit that CI tested. I rebuilt CI's merge locally with `git merge-tree` and `commit-tree`, and got the same SHA. The author's claim holds for the PR's base: NOK 1 / OK 5 without the fix, OK 6 with it, the same in every run. On the develop that CI merges with, case5 fails on both builds, so the TC fails for this PR and no longer detects removal of the fix.

Probe: a copy of the TC where case5 runs `;.hist on`, `ATTACH`, `;.clear_hist`, the SELECT, `;.dump_hist`, `;.clear_hist`, `ROLLBACK`, `;.dump_hist`. It records `Num_data_page_fetches` from both dumps:

| Build | Run 1 | Run 2 |
|---|---|---|
| develop + fix `4f6c6d04` | SELECT refused; fetches 24, then 4 after `ROLLBACK` | same: 24, 4 |
| develop, no fix `097d4ab5` | SELECT refused; fetches 0, then 0 | same: 0, 0 |

The 24 fetches come from compiling the refused SELECT: in SA mode, #9225 refuses the query in `qmgr_execute_query ()`, after it has been compiled. The 4 fetches come from the `ROLLBACK`.

### 3. Are the CI failures at the current head caused by this PR?

CI run [49955866538](https://github.com/CUBRID/cubrid/actions/runs/49955866538) tested engine `4f6c6d04` (head merged with develop `097d4ab5`) and TC `f412c969` (optdebug).

| Suite | Failing cases | Cause |
|---|---|---|
| `test_shell` | `cbrd_28199` (shard 03) | **This PR's TC**: case5 is refused with `-1443` on develop with #9225 (T-1). The CI log shows the same `ERROR` line as the local runs. |
| `test_shell` | `cbrd_27923` (shard 27) | Not this PR: cubrid-tc-health classes it as flaky. In the last 14 days it failed 143 times and passed 4 times, across 97 PRs. |
| `test_sql_by_cci` | 57 cases in shards 03, 06, 08 (i18n, euc-kr, BINARY charset, timezone) | Not this PR: six other PRs (#9191, #9307, #8899, #9303, #9278, #9294) have exactly the same 57 failures in their runs of the same day. |

`cubrid-ci collect` could not collect this run ("split.meta is missing tc_sha"). The failures above come from the result XML and `collect/failed.list` on the CI evidence server, and from `cubrid-tcc failures --run` and `cubrid-tc-health pr 9020 --head 105e106d00`.

## Findings

### T-1 (P2, #5543): case5 fails on current develop, with and without the fix

- **Where:** `cbrd_28199.sh`, case5 ([f412c969](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/f412c969da8462e3ab66aea1142ce4baa18d082f/shell/_06_issues/_26_2h/cbrd_28199/cases/cbrd_28199.sh)): `ATTACH $gtrid;` then `SELECT 'R|case5|' ...`, checked with `sa_run case5 "R|case5|2|"` and `grep -q "ERROR"`.
- **Cause:** #9225 (`097d4ab5`, develop 2026-12-17) added `ER_LOG_2PC_PREPARED_ONLY_END` (-1443): a statement in a transaction prepared for 2PC, including one attached with `ATTACH`, is refused. The SELECT returns no row, so `sa_run` reports NOK.
- **Effect:** `test_shell` fails for #9020 in every CI run on current develop. The TC fails with and without the fix, so it does not guard the fix.
- **Evidence:** CI run 49955866538, shard 03, `cbrd_28199-5 : NOK` with `ERROR: The transaction is prepared to commit and waits for its decision: only COMMIT or ROLLBACK is accepted.` I reproduced it locally: develop + fix NOK 2/2, develop NOK 2/2.
- **Suggested change:** make case5 use only statements that #9225 allows after `ATTACH`, for example:

```
;autocommit off
;.hist on
ATTACH <gtrid>;
;.clear_hist
ROLLBACK;
;.dump_hist
;.hist off
```

  Then expect rc 0, no `ERROR`, and `Num_data_page_fetches > 0`. On develop this read 4 with the fix and 0 without it. Another way is to keep the SELECT, expect the `-1443` error, and check the fetches of the dump after it (24 and 0). The header comment ("case5 ... a query", "Without the fix, case5 reads ... 0") and the PR descriptions must say the same.

The 2026-12-16 review suggested this `ATTACH` case (D-2) before #9225 was merged. The suggestion did not anticipate #9225.

### D-3 (P3, #9020): the PR description is out of date for develop

Purpose and Verification describe the behaviour of the PR's base. They should mention #9225: after `ATTACH`, a query is refused, and what still runs in the attached transaction is its compilation and `COMMIT` or `ROLLBACK`. The case5 row of the Verification table should show the result of the rewritten case5 on a build that includes #9225. This changes no code.

### T-2 (P3, #5543): XaProbe modes that are no longer used

`XaProbe.java` still has the `decide` and `find` modes. Since case6 no longer calls `XaProbe decide`, nothing uses them. They can be removed or kept; this does not affect the result.

## Earlier notes

| Note (2026-12-16) | State |
|---|---|
| D-1, comment and Purpose | Comment: resolved and accurate. Purpose: rewritten, but out of date again because of #9225 (D-3). |
| D-2, TC header and an `ATTACH` case | Header: resolved. The `ATTACH` case was added; it passed at the PR's base and fails on current develop (T-1). |

## Checks

| Check | Result | Local run record (not published) |
|---|---|---|
| Debug builds (`debug_gcc`, 12 jobs) of head, base, develop + fix, develop | All four succeed; testkit preflight `commit_match=yes` for each | `pr-9020/build-*.log`, `pr-9020/evidence/*/preflight.txt` |
| TC `f412c969` with contained `cubrid-testkit`, one slot | Table in question 2 | `pr-9020/evidence/series-summary.txt`, `summary-*.txt` |
| Probe case5, two runs per develop build | Table in question 2 | `pr-9020/evidence/summary-probe.txt`, `probe-case5.diff` |
| CI evidence of run 49955866538 | Table in question 3 | `pr-9020/evidence/ci-shard03/`, `ci-cci/compare.txt`, `tc-health-pr.json` |
| Row lookups on the CI merge | All through `perfmon_tran_slot ()` | source at `4f6c6d04` |

Not run: release or optdebug builds locally, and more than one branch in doubt. I did not run the rewritten case5 I suggest. Its fetch numbers come from the probe, which runs the same statements with a refused SELECT before them.

## Coverage and budget

| Path | What was checked | Result |
|---|---|---|
| `src/base/perf_monitor.h` | Delta, comment against code, row lookups on the CI merge | Correct; D-3 for the PR text |
| `cbrd_28199.sh` | Delta; runs on 4 builds; CI log | T-1, T-2 |
| `XaProbe.java` | Unchanged; used modes | T-2 |

The coordinator reviewed the delta alone (Claude Opus 5.5). The engine delta is a comment, and the open questions were answered by builds, runs and CI evidence. The budget was bounded, with no hard cap; per-agent usage was not measured.
