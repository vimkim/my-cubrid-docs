# CI analysis — PR #8837 (CBRD-28017) at 9316071c5f (warning report)

> **WARNING: This is a bounded warning report. The snapshot does not support a regression conclusion or a root-cause conclusion.**
> The `cubrid-ci verify` result for the head observation is `incomplete`, because the collector could not validate `test_sql` (integrity mismatch between JUnit and `summary_info`). `report_mode.py` permits `warning` only (`regression_conclusions_allowed: false`, `comparison_scope: none`). The exact merge-base baseline is `unavailable`, because the merge-base CI run is still running.

## Result

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#8837](https://github.com/CUBRID/cubrid/pull/8837) — `[CBRD-28017] Fix OOS best-page search ignoring header access errors` (draft) |
| Pinned head | `9316071c5f5542cdf93fa517376aa26d1d28f99e` |
| CI run | [46398041134](https://github.com/CUBRID/cubrid/actions/runs/46398041134) attempt 1 |
| Red checks at head | `gha-ci: test_sql_by_cci` (1 testcase failure), `github-actions: Check TC PRs` (TC merge gate) |
| Green checks at head | `gha-ci: build (debug)`, `build (release)`, `test_medium`, `test_sql`, `test_shell` (GitHub status) |
| Analysis classification | `incomplete_evidence` |
| Rerun recommendation | Not eligible for automatic rerun (see [Actions](#actions)) |
| cubrid-ci-watch request | 145 |
| Observation time | 2026-11-30T16:28:10Z (head), 2026-11-30T16:30:01Z (baseline) |

Next action: Get validated evidence for the `test_sql_by_cci` failure. Do one of these: (1) wait until merge-base run 46449876509 completes, then run `cubrid-ci collect-base` again and compare `width_bucket_numeric_err.sql`; (2) get user approval for one `/run rerun 46398041134` to see if the row-order symptom occurs again.

## Suite states (head)

| Suite | GitHub status | Collector state | Summary | Planned | Passed | Failures | Errors | Skipped |
|---|---|---|---|---|---|---|---|---|
| `test_medium` | SUCCESS | completed | validated | 975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | `collection_failed` (integrity) | absent | — | — | — | — | — |
| `test_shell` | SUCCESS | completed | validated | 3735 | 3705 | 0 | 0 | 30 |
| `test_sql_by_cci` | FAILURE | completed | validated | 17943 | 17942 | 1 | 0 | 0 |

`test_sql_by_cci` is included because the pinned head reports a `gha-ci: test_sql_by_cci` status.

## Evidence scope

- Collector: `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`; `cubrid-ci verify` available. Collect exit `4`, verify exit `3`.
- Verify assessment: `identity: established`, `observation: incomplete`, `manifest: validated`, `requested_summaries: partial`, `result_matches_observation: true`, `requested_suites_reconciled: true`.
- Evidence directory: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8837/9316071c5f5542cdf93fa517376aa26d1d28f99e/`
- Observation: `observations/20261130T162804.093848309Z-1330609-0`
- Engine build: `9316071c5f`, release (sql_by_cci) — the build provenance in each shard matches the pinned head.
- Testcase revisions: `cubrid-testcases` `fa49f5c034c6` (branch `tc/pr-8837`, "Initialize TC branch for PR #8837"); `cubrid-testcases-private-ex` `46cd9c181641` (shell).
- Binary budget: 536870912 bytes configured, 0 consumed. No binary artifacts were needed.

### Structured diagnostics

| Scope | Kind | Diagnostic |
|---|---|---|
| `test_sql` | integrity (`identity_or_integrity`) | `result identity mismatch: shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3557/0/0, JUnit 3538/0/0 passed/failed/skipped)`. The omitted cases are all `sql/_05_plcsql/_01_testspec/_05_bug_fix/...` (cbrd-27500, -27556, -27584, -27633, -27634, -27742, -27927). |

Observation: The same "JUnit omits" integrity error occurs in the local evidence store for many other PRs (8128, 8299, 8348, 8416, 8434, 8494, 8495) and for several develop commits. It is a recurring collector/CI-reporting limit, not specific to this PR. The GitHub status for `test_sql` is SUCCESS, and `summary_info` reports 0 failures. But the collector did not validate the suite. Thus this report makes no verdict claim for `test_sql`.

## Validated failure inventory

| Suite | Testcase | Shard | Result | Observed signature | Baseline | tcr verdict |
|---|---|---|---|---|---|---|
| `test_sql_by_cci` | `sql/_24_aprium_qa/_02_sql_extension/issue_4209_width_bucket/cases/width_bucket_numeric_err.sql` | 06 | failure | Row order differs in 4 SELECT statements without `ORDER BY` | `uncomparable` (baseline unavailable) | `known_job` (`sql-by-cci-every-branch-20270108`) |

Head failures: 1. Shared with base: 0. Additional on head: 0. Uncomparable: 1. Base-only: not assessed.

### Observed symptom

Expected file: `answers/width_bucket_numeric_err.answer_cci` at `fa49f5c034c6` (the file has not changed since `74e493caa`, 2017-08-10).

The table `wb_num_err` gets 20 single-row INSERTs after `set system parameters 'dont_reuse_heap_file=yes'`. In four statements that have no `ORDER BY`, the 15th inserted row is last in the output, not in insertion position:

| Statement (no ORDER BY) | Row that moved to the end |
|---|---|
| `select col6, col1, width_bucket(col6, 11111.111, 11111.131, 10000000) wb from wb_num_err;` | `11111.116 50000 2500000` |
| `select col3, col4, width_bucket(3.402823466E+40, 10000000, 80000001, 3) wb from wb_num_err;` | `30000000 12345.06789 4` |
| `select col2, width_bucket(col2, 5, null, 5) wb from wb_num_err;` | `200 null` |
| `select col2, width_bucket(col2, 200, 800, null) wb from wb_num_err;` | `200 null` |

All four rows are the same 15th inserted row (`col2=200, col3=30000000, col6=11111.116`). The row values and the `width_bucket` results agree with the answer. Only the position is different. The other statements without `ORDER BY` select only `col1`. Rows 14–20 all have `col1=50000`, so a move of row 15 is not visible in those statements.

### Observations relevant to attribution (not a conclusion)

- The PR changes only `src/storage/oos_file.cpp` (+77/−33), `src/storage/oos_file.hpp` (+3/−0), and `unit_tests/oos/test_oos_growth_sweep.cpp` (+53/−0). The change returns header-page access errors from `oos_find_best_page` instead of falling back to new-page allocation.
- `oos_find_best_page` is `static` in `oos_file.cpp`. A GitHub code search finds it only in `oos_file.cpp` and OOS unit tests. It is in the OOS record insert path.
- The `wb_num_err` rows are small fixed-width records (int, short, bigint, numeric, float, double, monetary). The testcase does not make OOS records.
- The answer depends on heap scan order without `ORDER BY`. That order is not guaranteed.
- No local engine checkout contains `9316071c5f`. Thus the full call graph at the exact head was not read.

Unknowns: Whether the same symptom occurs at merge base `7bfcaf7c8c81` or on other branches; why row 15 is placed after rows 16–20 in the heap scan.
Falsifier for "not caused by this PR": the same testcase passes on the merge-base `test_sql_by_cci` run and fails again on a rerun of this head with the same signature.

## Baseline comparison

| Item | Value |
|---|---|
| Target | `develop` at `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Exact merge base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` (equal to the target tip) |
| Discovery | `exact_commit_links` — all paginated exact-commit statuses and check runs; no repository-wide workflow scan |
| Selected run | [46449876509](https://github.com/CUBRID/cubrid/actions/runs/46449876509) |
| Baseline verdict | `unavailable` — all four suites `running` with no validated summary (collect-base exit `3`, verify exit `3`) |
| Observation | `commits/7bfcaf7c8c81.../observations/20261130T163016.258072434Z-1350459-0` |

The baseline gives no comparison. A missing baseline is not a baseline pass and is not evidence of a PR regression. Note: develop commits usually report no `test_sql_by_cci` status. This run reports a PENDING `test_sql_by_cci` status, so a baseline for that suite can become available when the run completes.

## Testcase history

- `cubrid-tcc`: `test_sql_by_cci` is not a Chronicle suite (`suite_not_collected`). History is unavailable. The CSQL `sql` history is a different execution and was not used.
- `cubrid-tcr 0.2.1` `check --ci-attempt ... --record`: verdict `known_job`, rule `sql-by-cci-every-branch-20270108` (job rule, no tracking issue, expires 2027-01-08). The rule says that the job is noisy and that each failure's symptom still needs analysis. `record: null`. `cubrid-tcr show` for this testcase: no signatures, links, rules, or notes before this analysis.
- Local `cubrid-ci` evidence store: 55 retained `test_sql_by_cci` suite bundles; none has a failure for `width_bucket_numeric_err.sql`. This is not a complete history and does not prove that the testcase is stable.
- Flakiness: not verified. No retained history shows this symptom before.

## Duplicate JIRA check

`cubrid-jira-dup candidate-find --json -k 10` (title: row order differs in unordered SELECT for `width_bucket_numeric_err.sql` in sql_by_cci) found no matching issue. The nearest candidates are unrelated: CBRD-27314 (re-baseline sql_by_cci answers, Resolved), CBRD-21590 (order by multiset instability, Closed), CBRD-28489 (parallel scan worker cleanup, Confirmed), CBRD-24636. If later evidence keeps the failure independent of the PR, it is a new-bug candidate (unordered-result answer or heap insert order in sql_by_cci).

## TC merge gate (separate from regression results)

`github-actions: Check TC PRs` (run 46397845398, job 141776318456) failed with `TC Merge Gate FAILED — TC changes are not on TC develop yet`. This is the TC merge gate for `tc/pr-8837`. It is not related to isolation and not a regression result. Finish it in the final merge handoff (`/cubrid-pr-merge 8837`).

## Actions

1. **Rerun decision (needs user approval):** The automatic-rerun guardrail is not satisfied. The verdict is `known_job`, not `known`; flaky history is not verified; the shard is not dead (`found` is not `no`); the evidence is incomplete. `/run rerun 46398041134` (suite `sql_by_cci`) is eligible as a manual choice.
2. Wait for merge-base run 46449876509 to complete, then run `cubrid-ci collect-base` again and compare `width_bucket_numeric_err.sql` from the validated baseline.
3. If the symptom occurs again on a rerun or on develop, propose a `cubrid-tcr` signature for the row-order shape. Then consider a JIRA issue (answer that depends on heap order, or heap insert placement in sql_by_cci).
4. `test_sql` collection gap: the JUnit omission recurs across PRs. Report it to the `cubrid-ci` owner as a collector/CI-reporting limit. It is not a PR action.

### cubrid-tcr writes

- `cubrid-tcr note sql/_24_aprium_qa/_02_sql_extension/issue_4209_width_bucket/cases/width_bucket_numeric_err.sql --suite sql --ref https://github.com/CUBRID/cubrid/actions/runs/46398041134` (symptom summary).
- `check --record` ran (no record was made: `record: null`).
- No signature was added: no recurrence is shown yet. No rule is proposed.

## Evidence files

- Head result/verify: `/tmp/ci-analysis-8837-req145/{status,result,verify,assessment}.json` (temporary)
- Baseline result/verify: `/tmp/ci-analysis-8837-req145/{base-result,base-verify}.json` (temporary)
- Failure: `.../runs/46398041134/attempts/1/test_sql_by_cci/failures/sql_24_aprium_qa_02_sql_extension_issue_4209_width_bucket_cases_width_bucket_num-febd7e67d3/{metadata.json,message.txt,diff.txt}`
- tcr check: `/tmp/ci-analysis-8837-req145/tcr-check.json`; jira-dup: `/tmp/ci-analysis-8837-req145/jira-dup.json`
