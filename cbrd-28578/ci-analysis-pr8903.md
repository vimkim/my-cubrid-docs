# CI analysis (warning report): CUBRID/cubrid#8903 at 100f0d65cf

> **Warning:** `cubrid-ci verify` left `test_sql` without a validated summary (`collection_failed`), so `report_mode.py` permits only a `warning` report. The `test_sql` rows below come from raw retained JUnit and `failed.list`. The baseline was not collected.

**Result: no failure points to the PR change.** The engine head is 10 commits behind `develop` (`09a34bf50c..5fd4f3a5a0`), while `tc/pr-8903` has the latest testcase `develop` (`e8076eef`). Testcases whose engine fixes merged after the branch point fail, and one of them (`cbrd_28394`) crashes the old engine, so the later cases of `sql/_13_issues/_26_2h` in the same shard fail as a cascade. The rest are develop-wide known or flaky failures. All 28 `cbrd_26659` OOS SQL cases pass, including `cbrd_26659_oos_fk_actions.sql`.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8903](https://github.com/CUBRID/cubrid/pull/8903) draft, head `100f0d65cf28330d4c13790990d7a21136e1adad`, base `develop` (branch point `09a34bf50c`) |
| Run | [47034509086](https://github.com/CUBRID/cubrid/actions/runs/47034509086) attempt 1 (`/run all`), completed 2026-12-03T06:32Z; cubrid-ci-watch #190 `complete` / `failure` |
| Collector | `cubrid-ci collect` exit 4, `verify` exit 3, observation `incomplete`; `test_medium`, `test_shell`, `test_sql_by_cci` `validated`; `test_sql` `collection_failed` |
| Testcases | `tc/pr-8903`: cubrid-testcases `e8076eef` (= develop `1f9d16fa` + init), private-ex `51d6ce22` (= develop `45f876e8` + init) |

## Suites

| Suite | CI | Counts |
| --- | --- | --- |
| build (debug, release) | SUCCESS | - |
| `test_medium` | SUCCESS | 975/975 |
| `test_shell` | FAILURE | 3768 tests, 4 failures, 30 skipped (validated) |
| `test_sql` | FAILURE | raw `failed.list`: 16 cases (shard 03: 15, shard 09: 1) |
| `test_sql_by_cci` (optional) | FAILURE | 17965 tests, 6 failures (validated) |

## Failure inventory and attribution

Engine commits after the branch point: `f93cd9e238` CBRD-28476, `825613235c` CBRD-28394, `198cf45073` CBRD-27946, `fae8ef31c8` CBRD-28220, `f2a8d64a5f` and `81ffa01251` CBRD-28242, `860ee29c7e` CBRD-28325, `9f39f237da` CBRD-27915, `909ed2225b` APIS-1144, `5fd4f3a5a0` CBRD-27358.

| Group | Cases | Evidence | PR relation |
| --- | --- | --- | --- |
| A. Engine lag (fix not in head) | sql + cci: `cbrd_28220`, `cbrd_28242`, `cbrd_28325`, `cbrd_28019` (answer follows the CBRD-28242 fold change), `cbrd_27946`; sql: `cbrd_28394` (core); shell: `cbrd_28476` | Each fix commit is in `09a34bf50c..origin/develop`. `cubrid-tc-health`: `fix_available_rebase` (28019, 28220, 28242, 28325), `likely_new` for the others, which have no TCR record yet | unlikely (high) |
| B. Cascade after the `cbrd_28394` crash (shard 03) | `cbrd_28413`, `28426`, `28452`, `28455`, `28500`, `28532`, `28549`, `28551`, `28552`, `_014_repeat` | `cbrd_28394` records `core file found` and `-21019`; every later case in the directory fails with `-493`/`-494`/`-581` (objects that already exist or are missing), not with its own checks. Fixes for 28549/28551/28552 are in the head. | unlikely (high) |
| C. Cascade in CCI | `_023_utc_date` | `CREATE VIEW v1` returns `-494`; `v1` is the view left by `cbrd_28220` (`select null …`) | unlikely (medium) |
| D. Develop-wide known or flaky | shell `cbrd_28270` (CBRD-28580, `known_blocker`, 40 PRs), `cbrd_27494` (CBRD-28606, `untriaged_repeated`, 21 PRs), `bug_bts_5492` (CBRD-28585, `flaky`) | `cubrid-tc-health pr 8903` (generated 2026-12-03T08:11:45Z) | unlikely (high) |

OOS check: `cbrd_26659` 28 pass / 0 fail in the raw `test_sql` JUnit. The CBRD-28012 crash case passed. One pass does not prove the fix, because the crash was intermittent; the regression tests in the PR cover the path deterministically.

## Limitations

- `test_sql` is not validated; the group B cause is inferred from the error pattern, and no core stack for `cbrd_28394` was read (its fix CBRD-28394 is not in the head, so the crash is expected).
- No merge-base baseline was collected. `cubrid-tcr` records were not changed by this report.

## Next action (needs approval)

Rebase `CBRD-28578` onto `origin/develop` (`5fd4f3a5a0`), force-push `vk/CBRD-28578` (new head SHA), check `tc/pr-8903` against the TC baseline, then `/run all`. Groups A–C should go away; group D stays until CBRD-28580, CBRD-28606 and CBRD-28585 are fixed.
