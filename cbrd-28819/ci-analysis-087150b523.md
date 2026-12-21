# CI analysis: PR #9222 at `087150b523` (warning report)

**This snapshot does not support a regression or root-cause conclusion.** The `test_sql` suite has no validated summary. Its collection failed, and the exact merge-base baseline is unavailable. Everything below about causes is a hypothesis for follow-up work, not a finding.

## Summary

- **Result:** gha-ci run [50745221387](https://github.com/CUBRID/cubrid/actions/runs/50745221387) (attempt 1) is red in 3 of 4 suites. `test_medium` passes (975/975).
  - `test_shell`: 1 failure (validated), `shell/_06_issues/_26_2h/cbrd_27594/cases/cbrd_27594.sh`.
  - `test_sql_by_cci`: 1 failure (validated), `sql/_13_issues/_26_2h/cases/cbrd_28792.sql`.
  - `test_sql`: CI `FAILURE`, but its collection failed, so there is no validated verdict. Raw retained shard files (not validated) show one `nok`, the same `cbrd_28792.sql`.
- **Report mode:** `warning` (`report_mode.py`: `regression_conclusions_allowed: false`, `comparison_scope: none`). Head observation `incomplete`, because `test_sql` is `collection_failed`. Baseline `unavailable`.
- **Classification for `cubrid-pr-flow`:** `incomplete_evidence`. Both validated failures have strong signs that this PR did not cause them:
  - They fail the same way on 22 to 27 unrelated PRs that ran on the same `develop` tips.
  - The PR changes only `vacuum.c`, `vacuum.h`, `vacuum_oos_retry_filter.hpp`, two lines of `heap_file.c`, and OOS unit tests.
  - No `cubrid-tcr` `known` rule, blocker, or JIRA issue covers either failure. They are listed as new-bug candidates below.
- **Rerun:** not recommended (`auto_rerun: false`). Both failures are deterministic on the current `develop` tips. They are not flaky: there is no PASS on any `develop` base after the suspected commits. A rerun merges the same base and fails the same way.
- **Next action:** do not change PR #9222 for these failures. File or route two `develop` issues (see [Actions](#actions)) to the authors of the suspected `develop` commits. When a fix lands, merge `develop` into the PR and run full CI.

## Identity and evidence scope

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#9222](https://github.com/CUBRID/cubrid/pull/9222), Draft, `CBRD-28819` → `develop` |
| Pinned head | `087150b523fdae20e4f4e6eb3f5a406f23c84588` |
| Tested Engine (merge) | `fa5c469ff993dcebcff752c6db73bf9bc5b96975` = head + `a06e9f5af550cb0b2c9dcd0d049ddb0deb0a54b5` (`develop`) |
| Merge base | `a06e9f5af550cb0b2c9dcd0d049ddb0deb0a54b5` (equals the tested base) |
| `cubrid-testcases` (medium, sql, sql_by_cci) | `221e8a6747` (merge of `tc/pr-9222` `f94681bd5a` + `d2e27f8dfd`) |
| `cubrid-testcases-private-ex` (shell) | `fe0827db5e` (merge of `tc/pr-9222` `e2b79df3ce` + `9233e79b5a`) |
| `cubrid-testtools` | `develop` `01c8d8f613` |
| Status snapshot | 2026-12-21 (`cubrid-ci status 9222`), suite statuses reported 07:06Z to 07:46Z |
| Head collection | observation `20261221T104634.976641861Z-557433-0`, collected 2026-12-21T10:46:42Z |
| Collector | `cubrid-ci 0.2.0 (0ccbb00bee57, release)`. `verify` is available |
| Evidence dir | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9222/087150b523fdae20e4f4e6eb3f5a406f23c84588` |
| Binary budget | 0 of 512 MiB consumed. No binaries are requested |

`test_sql_by_cci` was included because the pinned head reports a `gha-ci: test_sql_by_cci` status.

## Suite states

| Suite | CI state | Collection | Verified summary | Counts (tests / passed / failures / errors / skipped) |
|---|---|---|---|---|
| `test_medium` | SUCCESS | completed | validated | 975 / 975 / 0 / 0 / 0 |
| `test_shell` | FAILURE | completed | validated | 3987 / 3956 / 1 / 0 / 30 (50 shards) |
| `test_sql` | FAILURE | `collection_failed` | absent | none (unvalidated) |
| `test_sql_by_cci` | FAILURE | completed | validated | 18276 / 18275 / 1 / 0 / 0 (10 shards) |

Acquisition ledger: every requested shard of every suite is `retained`. `test_sql` raw files are retained for all 10 shards, but the collector published no summary.

### Structured diagnostics for `test_sql`

1. Observation `20261221T074809.819987358Z-3614036-0` (an earlier collection at 07:48Z) failed `test_sql` with an `integrity` error. It reported `shard 01 JUnit omits 18 testcases that summary_info reports (summary_info 3561/0/0, JUnit 3543/0/0)`. All 18 are nested `sql/_05_plcsql/_01_testspec/_05_bug_fix/...` cases. This is the known CTP JUnit gap [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) (fix in cubrid-testtools#793), a tool defect that this PR did not cause.
2. This analysis's collection (observation `20261221T104634.976641861Z-557433-0`) failed `test_sql` with `kind: integrity`: `immutable evidence already exists with different content: .../test_sql/raw/github/collect.log`. The `collect` job log retained by the first observation differs from the one fetched now. This is a collector-side retention conflict. It is not a CI verdict.

Unvalidated raw observation, for orientation only: a `summary_info` scan of the 10 retained `test_sql` shards finds one `nok`, `sql/_13_issues/_26_2h/cases/cbrd_28792.sql` (shard 03). `raw/collect/failed.list` names the same case. The run's `sql / shard sql 03` and `sql / collect` jobs concluded `failure`, and all other shards `success`. This is the same testcase that fails validated in `test_sql_by_cci`.

## Validated failure inventory

| # | Suite | Testcase | Shard | Observed signature | Baseline | `cubrid-tcr` | PR relation | Confidence |
|---|---|---|---|---|---|---|---|---|
| 1 | `test_shell` | `shell/_06_issues/_26_2h/cbrd_27594/cases/cbrd_27594.sh` | 01 | 7 of 11 sub-checks NOK. `temp scan: serial` where the answer expects `temp scan: N workers` (`PARALLEL(n)` on a materialized CTE) | `uncomparable` (no baseline) | `no_match` | unlikely | high |
| 2 | `test_sql_by_cci` | `sql/_13_issues/_26_2h/cases/cbrd_28792.sql` | 03 | `_db_trigger.action_definition` / `condition` shows the statement as written (`insert into [dba.t5] select t1.c1 from [dba.t1] semi join ...`), where the answer expects the printed form (`insert into [dba.t5] ([c1]) select [dba.t1].[c1] from [dba.t1] [dba.t1] semi join ...`) | `uncomparable` (no baseline) | `known_job` (`sql-by-cci-every-branch-20270108`) | unlikely | high |

Totals: 2 validated head failures, 0 errors. Shared with the baseline: 0. Additional on head: 0. Uncomparable: 2. Baseline-only: 0.

The `known_job` hit for #2 marks `test_sql_by_cci` as a noisy job. The rule does not explain this symptom. The same case fails in the debug `test_sql` run (raw), so this failure is not CCI-specific noise.

Testcase source: both failing testcase SHAs are tested merges that are not available locally. For each case, the blob is the same on both merge parents, so the source is exact:

- `cbrd_28792.sql` `4a19790866`, answer `cf09ef63af`, at `f94681bd5a` and `d2e27f8dfd`.
- `cbrd_27594.sh` `6eedf86aa7`, at `e2b79df3ce` and `9233e79b5a`.

Both testcases were added to `develop` on 2026-12-21:

- `cbrd_27594`: cubrid-testcases-private-ex#5895, `bbe9a2aa29`, 01:34Z.
- `cbrd_28792`: cubrid-testcases#4932, `d886b82740`, 04:00Z.

## Hypotheses for follow-up (not conclusions)

### H1: `cbrd_27594`, the materialized-CTE temp scan no longer takes `PARALLEL(n)`

- **Observed:** Chronicle history (`cubrid-tcc 0.3.0`) has 36 FAIL rows on 24 PRs, including #9222, and 13 PASS. Ordered by each run's `workflow_sha`, which is the `develop` tip when the run was dispatched:
  - The last PASS is at `a7810e0221` (06:14Z).
  - The first FAIL is at `939fdaea32` (06:50Z).
  - Every later run fails.
  - Only two `develop` commits lie between these two tips: `35539beeb5` [CBRD-28842] "Do not run an unreferenced CTE or compute the unread columns of a materialized CTE" (#9218, `src/parser/view_transform.c` only), and `939fdaea32` [CBRD-28835] (CAS size).
- **Inference:** #9218 rewrites materialized CTEs in `view_transform.c`. This rewrite probably drops or bypasses the `PARALLEL(n)` / `NO_PARALLEL_SCAN` hint path that CBRD-27594 (#8131, in `develop` since 2026-10-13) added for the CTE temp scan.
- **Unknowns:** `workflow_sha` is a proxy for the tested base, not proven tested-base provenance. No local reproduction was done.
- **Falsifier:** a run whose tested base contains `35539beeb5` passes `cbrd_27594`. Or a local build of `a7810e0221` + `35539beeb5` passes it.
- **Next action:** run the focused shell case on `develop` `35539beeb5` and on `35539beeb5^`. Then route the result to the #9218 author or CBRD-28842.

### H2: `cbrd_28792`, a semantic conflict between #8842 and #9117

- **Observed:**
  - `cbrd_28792` passed only on PR #9117's own runs (2026-12-11 to 12-18). The `develop` tips of those runs predate `5ce3e667c9`.
  - It has failed in all 37 rows on 27 PRs since the first run after #9117 merged (04:30Z, `develop` `9e39e23a05`).
  - `5ce3e667c9` [CBRD-27357] "Store the condition and action of a trigger as written" (#8842) merged at 02:34Z, before #9117 (`bb512d1662`, 04:00Z).
  - The actual output is the trigger text as written. The answer has the printed form that existed before #8842.
- **Inference:** the answer in TC #4932 was produced on an engine without #8842. #8842 now stores the trigger text as written, so the answer is stale. The fix is probably a TC answer re-baseline for `cbrd_28792` (both `.answer` and any `.answer_cci`), not an Engine change. Whether #8842's as-written text is the intended result for this case is for the CBRD-27357 and CBRD-28792 owners to confirm.
- **Unknowns:** the same proxy limit as H1. No local reproduction was done.
- **Falsifier:** `develop` `bb512d1662` with `5ce3e667c9` reverted still gives the as-written text.
- **Next action:** confirm with the CBRD-28792 and CBRD-27357 owners, then update the `cbrd_28792` answers in `cubrid-testcases` `develop`.

## Baseline comparison

`cubrid-ci collect-base` exited 3:

| Item | Value |
|---|---|
| Target | `develop` `a06e9f5af550cb0b2c9dcd0d049ddb0deb0a54b5` |
| Merge base | `a06e9f5af550cb0b2c9dcd0d049ddb0deb0a54b5` |
| Observed at | 2026-12-21T10:47:29Z |
| All 4 suites | `not_observed` |
| `verify` | `baseline: unavailable` |

The merge-base commit has no gha-ci run of its own. The tested base is the same commit, so a separate tested-base collection adds nothing. No exact comparison is possible. Every head failure is `uncomparable`.

## Testcase history

| Item | `cbrd_27594.sh` (`test_shell`) | `cbrd_28792.sql` (`test_sql`) |
|---|---|---|
| Run sync | `sync-data --run 50745221387 --suite test_shell` ok (0 new snapshots, already indexed) | `--suite test_sql` ok (0 new snapshots). `test_sql_by_cci` returns `unsupported_suite`, so there is no CCI history |
| Selected occurrence | id 452731, run 50745221387, shard 01, FAIL, Engine `fa5c469ff9` | id 452722, run 50745221387, shard 03, FAIL (debug `test_sql`), Engine `fa5c469ff9` |
| History | `SEEN_BEFORE`. 36 FAIL on 24 PRs, 13 PASS (last PASS 06:14Z) | `SEEN_BEFORE`. 37 FAIL on 27 PRs, 6 PASS (all PR #9117, last 2026-12-18) |
| Flakiness | Not flaky. FAIL is monotonic after one `develop` transition | Not flaky. FAIL is monotonic after #9117 landed |
| Limits | `testcase_sha` is null in the rows (`provenance_unresolved`). Symptom bytes from other PRs were not compared individually. `cubrid-tc-health` reports the same shape on 3 linked other-PR runs | Same as the left column |

`cubrid-tc-health pr 9222 --no-fallback` (cached snapshot, separate from exact attribution) classifies both cases as `untriaged_repeated`, `pr_unrelated: true`, with no tracking issues:

- `cbrd_27594`: 26 FAIL / 13 PASS over 22 PRs.
- `cbrd_28792`: 34 FAIL / 5 PASS over 27 PRs.

## JIRA duplicate check

`cubrid-jira-dup candidate-find --json` found no issue that reports either symptom:

- **`cbrd_27594`:** CBRD-27594 (the original feature/bug, Tested), CBRD-27597, CBRD-28390, and CBRD-28840. None reports the regression.
- **`cbrd_28792`:** CBRD-29177, CBRD-29178, CBRD-29057, and CBRD-25719 (trigger-text topics). None reports this answer mismatch.

No `cubrid-tcr` blocker covers either case.

## `cubrid-tcr` records written

`cubrid-tcr 0.2.1` cannot read summary schema v4. `check --ci-attempt` exited 2, so the checks used `check --case` with `--engine`, `--tc-sha`, and the failure text. `--record` (occurrence attachment) was not possible. Writes:

- `signature add` `cbrd27594-cte-temp-scan-serial` (shell, text `temp scan: serial`).
- `signature add` `cbrd28792-trigger-text-as-written` (sql, text of the `tr1` as-written action).
- `note` on both cases, with the history bisection and the reference to run 50745221387.
- `link --relation suspected`: `cbrd_28792` → CBRD-27357, `cbrd_27594` → CBRD-28842.
- `cubrid-tc-health refresh --wait` completed.

Proposed rules, **not added or approved**: after the issues for H1 and H2 are filed and confirmed, add a `cubrid-tcr rule add` for each case. It is a recurring, PR-unrelated failure without a covering rule. Run it without `--yes` first and get the user's approval.

## Actions

1. **(Owner: `develop`, not this PR)** File a CBRD issue for H1 (`cbrd_27594` regression, suspected #9218 / CBRD-28842). Confirm it with a focused shell run on `35539beeb5` vs its parent.
2. **(Owner: `develop` TC)** File an issue for H2 (`cbrd_28792` answer stale after #8842). Re-baseline its answers after the owners confirm the intended trigger text.
3. Then propose the `cubrid-tcr` known rules or blockers for both, so that other PRs are not blocked.
4. Collector follow-up: the `test_sql` immutable `collect.log` mismatch between two observations of the same run attempt is a `cubrid-ci` retention defect to report. `cubrid-tcr` needs summary v4 support for `--ci-attempt`.
5. PR #9222: no code change. After fixes land on `develop`, merge `develop` and run full CI.

## Evidence files

- Head result: `.../observations/20261221T104634.976641861Z-557433-0/result.json`. Earlier observation: `.../observations/20261221T074809.819987358Z-3614036-0/result.json`.
- Validated summaries: `providers/github-actions/runs/50745221387/attempts/1/{test_medium,test_shell,test_sql_by_cci}/summary.json`.
- Failure texts:
  - `test_shell/failures/shell_06_issues_26_2h_cbrd_27594_cases_cbrd_27594_sh-25ce01655d/{message,diff}.txt`
  - `test_sql_by_cci/failures/sql_13_issues_26_2h_cases_cbrd_28792_sql-fe6a63acc5/{message,diff}.txt`
- `test_sql` raw (unvalidated): `test_sql/raw/{collect/failed.list,shards/03/summary_info,github/jobs.json}`.
