# CBRD-28550 CI analysis: PR #8889, run 46879264308

## Summary

- **Result:** none of the 104 failures in `test_shell`, `test_sql` and `test_sql_by_cci` points to the PR change. The engine branch is 34 commits behind `develop`. The testcase branches `tc/pr-8889` were cut from `develop` on 2026-12-02. They hold testcases that `develop` added or updated together with engine fixes that this branch does not have.
- **Rerun:** `/run rerun 46879264308` does not apply. It reruns the same engine head, and the cases that need the missing engine fixes fail again. The `cubrid-ci-trigger` rerun table lists this case as a disqualifier: "`develop` moved ahead of the engine PR head with engine changes paired to newly merged TCs". The listed operation is: rebase the engine PR onto `develop`, sync `tc/pr-<N>`, and run `/run all`.
- **Limits:** the `test_sql` bundle did not pass the collector integrity check (shard 01 JUnit omits 19 passing PL/CSQL cases). The same omission is in the merge-base run, so it is not caused by this PR. This report reads the `test_sql` verdicts from the raw shard JUnit and `summary_info`, not from a validated summary. No regression conclusion for `test_sql` is stronger than that evidence.
- **Next action:** rebase `CBRD-28550` onto `origin/develop` (a test merge has no conflicts), force-push, sync the public `tc/pr-8889` with `develop`, then run `/run all`. The force-push and the testcase-branch push need user approval.

## CI snapshot

| Suite | State | Head counts (run 46879264308, attempt 1) | Merge-base counts (run 46679793641) |
| --- | --- | --- | --- |
| build (debug), build (release) | success | - | - |
| `test_medium` | pass | 975 / 975 passed | 975 / 975 passed |
| `test_shell` | fail | 3765 tests: 3694 passed, 37 failures, 4 errors, 30 skipped | 3748 tests: 3718 passed, 0 failed, 30 skipped |
| `test_sql` | fail (collection integrity error) | raw: 35 failures (shards 00:1, 01:6, 02:1, 03:16, 09:11) | raw: 0 failures in all shards |
| `test_sql_by_cci` | fail | 18000 tests: 17972 passed, 28 failures | no `develop` status (not run on `develop`) |

Run: https://github.com/CUBRID/cubrid/actions/runs/46879264308

## Evidence scope

| Item | Value |
| --- | --- |
| PR / head | CUBRID/cubrid#8889, `d8ddca38888f8e3891d869aa145cb73ee73c2268` |
| Merge base | `95d0fdc4ccc8896717d4ef21d7399a975ab01d36` (2026-12-01 15:27 KST) |
| `develop` tip at analysis | `09a34bf50c`, 34 commits not in the head |
| Testcase revisions | public `tc/pr-8889` `36ea08d723`, private `tc/pr-8889` `e4a5cb52ec` |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab)`, collected 2026-12-02T16:30Z |
| Head verification | identity established, manifest validated, summaries partial (`test_sql` collection_failed) |
| Baseline | `partial_exact` (shell and medium validated, `test_sql` same integrity error, `test_sql_by_cci` absent on `develop`) |
| Known-issue check | `cubrid-tcr check --record`: shell 41 `no_match`; sql_by_cci 28 `known_job` (rule `sql-by-cci-every-branch-20270108`) |

## Failure inventory and causes

### Group A: testcase updated on `develop` for an engine fix the branch lacks

Observed: each testcase or its answer changed on `develop` after the merge base, in a commit paired with an engine commit in `HEAD..origin/develop`. Inference: the head engine lacks the behavior the new answer expects. PR relation: unlikely. Confidence: high. Falsifier: the same cases still fail after a rebase onto `develop`.

| Suite | Count | Paired `develop` change (testcase commit, engine ticket) |
| --- | --- | --- |
| `test_shell` | 39 | CBRD-27761 bestspace map / SHOW HEAP answers (21 cases: `issue_12506_show_heap_header/*`, `cbrd_23732`, `cbrd_24301`, `cbrd_24431`, `cbrd_24468`, `cbrd_25619`, `cbrd_26354`, `cbrd_27761`, `bug_bts_12954`, `cbrd_20145_1`, `cbrd_20145_2`, `cbrd_24409`, `file_enc_01/03/04`, `_01_load_unload_db`, `issue_11161_volume`), CBRD-28415 (`cbrd_28415`, `cbrd_25653_1`, `cbrd_24633`), CBRD-24751, 25244, 26446, 27139, 27606 (`cbrd_27215_expr_program`), 27771, 28142, 28234, 28250, 28271, 28414, 28426, 28437, 28454, 28497 |
| `test_sql` | 29 | CBRD-28470 (`CUBRIDSUS832`, `cbrd_28470`), 28189 (6 PL/CSQL OUT-argument cases), 28426 (`case_where_02`, `cbrd_28426`, `cbrd_26415`, `cbrd_28126`, `cbrd_26931` x2, `cbrd_26722_list`, `cbrd_26707`), 27606 (`cbrd_24795`, `cbrd_27606`), 27771, 28040, 28082, 28228, 28413, 28500, 28532, 28454 (x2), 28219, 28207 |
| `test_sql_by_cci` | 28 | The same 28 cases as `test_sql`, apart from `cbrd_28413` and the six Group B / C cases |

### Group B: cascade after a Group A failure in the same shard (`test_sql`, 5 cases)

Observed: in shard 03, `cbrd_28044`, `cbrd_28049`, `cbrd_28066` and `cbrd_28078` run right after `cbrd_28040`, and `cbrd_28452` right after `cbrd_28426`. Every statement of these files fails from the first one with `-581` (`ER_DB_NO_MODIFICATIONS`) or `-493`. The testcases did not change after the merge base. Their neighbours in the shard pass again from `cbrd_28104` on. Inference: the database is left unusable by the preceding Group A case (CBRD-28426 fixes a debug abort); the cascade ends when the runner recovers. PR relation: unlikely. Confidence: medium. Falsifier: these cases fail alone on the head engine.

### Group C: earlier failures on other engines, or runner environment

| Testcase | Observed | PR relation |
| --- | --- | --- |
| `shell/_06_issues/_24_1h/cbrd_25369` | "All fetch counts should be same": one of eight counts is 0. Chronicle: 13 earlier failures on 12 other engine commits | unlikely, flaky (high) |
| `sql/_14_mysql_compatibility_2/.../_001_drop_simple_tables.sql` | `trg%` trigger count 5 vs 3 and 2 vs 0. The query counts triggers of the whole shared database. Chronicle: earlier failures on `7c8c3b966a`, `8a1f93c5e9`, `98a60c1964` | unlikely, flaky (medium) |
| `shell/_37_elderberry/cbrd_23843_dblink/cbrd_23843_2` | `cubrid gateway start` failed: the gateway CAS processes could not load `libodbc.so.2`, so `gateway info` printed no `CGW_LINK_*` lines. First failure in 1647 executions | unlikely, runner environment (high) |

### Reconciliation

- `test_shell`: 39 (A) + 2 (C) = 41 failures and errors.
- `test_sql`: 29 (A) + 5 (B) + 1 (C) = 35.
- `test_sql_by_cci`: 28, all in Group A.
- No failure is in the code the PR changes (`heap_oos.cpp` OOS expansion, `locator_sr.c` fetch-area sizing). `test_medium` passes on the head.

## Baseline comparison

The merge-base CI run 46679793641 passes all shell and SQL cases, with the testcase revisions current at that time. Every head failure is therefore `additional_on_head` by the comparison rule. The testcase revisions differ between the two runs, and Groups A and B explain the difference. The `test_sql` JUnit omission of 19 PL/CSQL cases in shard 01 occurs on both runs.

## Recorded in `cubrid-tcr`

- Note on `shell/_37_elderberry/cbrd_23843_dblink/cbrd_23843_2/cases/cbrd_23843_2.sh`: runner missing `libodbc.so.2`.
- Note on `sql/_14_mysql_compatibility_2/_04_table_related/_03_drop_triggers_with_table/cases/_001_drop_simple_tables.sql`: counts triggers of the shared database.
- No signature or rule was added or proposed.

## Actions

1. Rebase `CBRD-28550` onto `origin/develop` and force-push (needs approval).
2. Bring public `tc/pr-8889` up to `develop` (needs approval for the testcase-branch push).
3. Run `/run all` on the new head.
4. Follow-up outside this PR: `_001_drop_simple_tables.sql` and `cbrd_23843_2` runner image (`libodbc.so.2`).
