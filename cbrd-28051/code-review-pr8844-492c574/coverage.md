# Coverage: PR #8844 attempt 7

| Scope | Owner | Paths | Verification | Result |
|---|---|---|---|---|
| F-E1 fix (ADD + INHERIT widening check and savepoint) | coordinator | `src/query/execute_schema.c` delta (L495, L1429-1446, L1477, L15454-15476) | replays fe1_recheck, a7_addinherit (A7-1..A7-5), a7_notnull_hard, a7_txn; checkdb | fixed, no finding |
| Regression of attempt-5 behavior | coordinator | whole patch (unchanged outside the delta) | a5 suite rerun on fresh DB, diff vs attempt 5; ctest oos 33/33; static check | no regression |
| Rest of engine patch | attempt 5 coverage | schema_manager.{c,h}, error codes, msg files, unit tests | attempt-5 coverage.md applies (code identical) | — |
| cubrid-testcases#4582 | TC reviewer agent + coordinator | 12 files under sql/ | cubrid-tc-rules-check; CTP 33/33 on 492c574; per-case label vs answer read | T-1, T-2, minors |
| cubrid-testcases-private-ex#5283 | TC reviewer agent | shell/_06_issues/_17_1h/cbrd_20145_1/cases/histogram.answer | engine source trace of the new request call | justified; T-1 (PR body) |

Gaps: no CCI (`run_cci`) run of the TCs locally; CI `test_sql_by_cci` was pending. No TC run on a build without the change beyond the attempt-6 replay of the F-E1 statement. Shell histogram TC not run locally.
