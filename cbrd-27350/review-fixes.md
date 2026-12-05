# CBRD-27350: fixes for the blocking findings of self-review attempt 1

- **Authorization:** the user's message relayed by Herdr Commander (2026-12-05): fix the 3 blocking findings (all on the TC side) of [code-review-pr8963-179ecf3/report.md](code-review-pr8963-179ecf3/report.md), push `tc/pr-8963`, request `hornetmj` only if not yet requested or approved, and for TC-only changes run `/run rerun 47334819845` (or `/run all`) through `cubrid-ci-trigger`, register `cubrid-ci-watch`, and continue the `cubrid-pr-flow` re-check. No merge, no JIRA change, no thread resolution.
- **Engine PR:** CUBRID/cubrid#8963, head `179ecf35a19b2ee9cdfc90eee8f3d83e6928879b`. Unchanged: the review found no engine defect.
- **TC PR:** CUBRID/cubrid-testcases-private-ex#5470, `tc/pr-8963` `fc37d6c55` -> `ac00b0c2324bbeae64a2ed2c18d885f77b125393` (fast-forward, 2 commits).

## Changes

| Finding | Commit | Change |
| --- | --- | --- |
| F1 `cbrd_20644` 4/15 NOK | `74893e380` `Revise testcase for cbrd_20644: check the new OOS row of spacedb -p apart from the other rows` | `analyze_result` moves the `OOS` row to `file3.txt` (as `TEMP` goes to `file2.txt`) and requires `file_count == 1`, `used_size > 0`, `total_size > 0`. The other rows keep "every value > 0". 15 verdicts kept. Also: description block, `[ "$unit" = "PAGE" ]`, `cubrid server stop $db` instead of `cubrid service stop`, cleanup of the DB directory and work files. |
| F2 command substitutions in `[ ]` | `ac00b0c23` `Revise testcase for cbrd_27350: test variables, not command substitutions, in [ ]` | Checks 4, 8-12, 14, 15 assign each substitution to a variable and test `"${var:-}"`. `check_eq` and checks 14-15 also fail on an empty actual value, so two empty values no longer pass as equal. |
| F3 TC PR evidence | PR edit | Title `[CBRD-27350] Add a TC for the OOS row of spacedb -p and revise cbrd_20644 and issue_11161_volume`; body = [tc-pr-5470-body.md](tc-pr-5470-body.md) (verified byte-equal after upload): release/debug counts, the answer-file line change and its reason, and the A/C not covered by shell TCs with reasons. PR stays Draft. |

Not amended: the pushed `Add shell testcase …` commit of `cbrd_27350`, because rewriting `tc/pr-8963` needs a force-push.

## Verification

Native focused CTP runs (`cubrid-test-shell-run` contract: contained attempt, `scenario_disk=on`, `testkit-focused.py verify`), TC head `ac00b0c23`, clean tree.

| Build | Install identity | `cbrd_20644` | `cbrd_27350` | `issue_11161_volume` |
| --- | --- | --- | --- | --- |
| release (`release_gcc`, built 2026-12-05 from `179ecf35a1`) | `11.5.0.3239-179ecf3` release | OK 15/15 | OK 15/15 | OK 7/7 |
| debug (`debug_gcc` of review worktree, `179ecf35a1`) | `11.5.0.3239-179ecf3` debug | OK 15/15 | OK 15/15 | OK 7/7 |

Each attempt: `runner_exit=0`, verify `total=1 success=1 fail=0`. Attempts are kept locally as `~/tk/27350-{r,d}{20644,27350,11161}`.

Extra checks:

- Offline replay of the revised `analyze_result` on the review's captured `spacedb -S -p` output ([evidence/replay-cbrd20644-sa.txt](code-review-pr8963-179ecf3/evidence/replay-cbrd20644-sa.txt)): the `OOS` row (`1 2.0 0.0 20.0 2.0`) is split out and is `ok`; the other 20 values are `ok`.
- `cubrid-tc-rules-check --pr 8963 --fetch` after the push: `PASS: 0 error(s), 1 warning(s)` (the usual missing `sql/rules/writing-rules.md` warning), 6 shell files skipped. Shell rules were checked by reading: `grep '\[ '` of `cbrd_27350.sh` shows no `$(…)` inside a test.
- A/C "`SHOW HEAP OOS` schema and `diagdb -d2` owner output unchanged": `cubrid-tcc` shows `shell/_40_guava/cbrd_26659/cbrd_26659_utility` PASS in run 47334819845 (shard 07, engine `179ecf35a1`, TC `fc37d6c55`). That TC compares both outputs with its answer.

## Reviewer request

`hornetmj` was already requested on #5470 before this push and has no review. No new request was made.

## CI

- Pre-trigger: `pr-final-merge-handoff plan --pr 8963` recorded (blockers: failing suites of run 47334819845, draft PRs, approvals, squash messages). `cubrid-pr-tc-base-check --pr 8963` exit 1 (`stale`): both TC `develop`s moved after the source run started (run created 2026-12-04T12:30:09Z; private-ex `7d65698e4` 22:24 KST and `57e5665db` 23:27 KST; public `98f686e7d`, `96990c0b4`, `c0e3b6aa9`, all later). Bypass conditions held: engine and both TC PRs `MERGEABLE`, `tc/pr-8963` still on the merge-base snapshot, and none of the failing or changed TC paths changed on `develop`. `develop` was not merged into `tc/pr-8963`, because its new TCs pair with engine changes that the engine head lacks.
- Rerun eligibility: source run 47334819845 completed, tested engine `179ecf35a1` (= live head), TC changes only under `cases/`. `sql`/`sql_by_cci` rerun scope is `sql/_13_issues` (2,017 cases) on one light shard; full shards of about 3,000 cases took 5-12 min in the source run, well under 120 min.
- Trigger: `/run rerun 47334819845` at 2026-12-05T03:47:56Z, receipt https://github.com/CUBRID/cubrid/pull/8963#issuecomment-7431346267. Picked up as run [47475220588](https://github.com/CUBRID/cubrid/actions/runs/47475220588) (builds reused: `build (debug)` and `build (release)` SUCCESS; four suites pending).
- `cubrid-ci-watch` request 203 (suites shell, sql, medium, sql_by_cci).
- `cubrid-pr-flow start --pr 8963 --head 179ecf35a1… --ticket CBRD-27350 --skip-ci --skip-greptile`: self-review attempt 2 in sub-tab `w2YQ:t2`, no `/run` posted. Then `cubrid-pr-flow pr upsert --ci-request-id 203 --ci-state running` linked the run record to request 203 for the AND join.
- Expected PR-unrelated failures: `cbrd_28239.sql` (`show trace` answer drift on develop) in `test_sql`/`test_sql_by_cci`, and `cbrd_27139.sh` (CBRD-28579) if selected. `auto_rerun_max_per_head=0`.

## Result

Run [47475220588](https://github.com/CUBRID/cubrid/actions/runs/47475220588) (`/run rerun 47334819845`, engine `179ecf35a1`, `tc/pr-8963` `ac00b0c23`), completed 2026-12-05T04:04Z, watch #203 `closed (failure)`:

| Context | Result | Detail |
| --- | --- | --- |
| build (debug), build (release) | SUCCESS | reused |
| test_shell | SUCCESS | 4 cases on 1 shard (`rerun_short=0`, `tc_sha=ac00b0c23`): `cbrd_20644`, `cbrd_27350` (changed), `tran_info`, `cbrd_28270` (failed in the source run) all pass |
| test_medium | SUCCESS | carried forward |
| test_sql | FAILURE | `failed.list`: only `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` |
| test_sql_by_cci (optional) | FAILURE | `failed.list`: only `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` |

`cbrd_28239.sql` is the PR-unrelated `show trace` answer drift on `develop` ([ci-analysis.md](ci-analysis.md) section D): `cubrid-tcc` `SEEN_BEFORE`, 78 earlier failure snapshots on 65 engine commits, latest on PR #8903. This PR does not touch the optimizer or trace output.

Self-review attempt 2 ([code-review-pr8963-179ecf3-a2/report.md](code-review-pr8963-179ecf3-a2/report.md)): `no-confirmed-findings`, 0 blocking; F1-F3 resolved; P3 M1 (CUBRID Manager drops the OOS row) and M2 (no version check in the spacedb reply) remain.

`cubrid-pr-flow` record: `review_state=passed_with_minors`, `ci_state=failed`. No automatic rerun (`auto_rerun_max_per_head=0`); the PR stays Draft. `Check TC PRs` still fails until #5470 merges.
