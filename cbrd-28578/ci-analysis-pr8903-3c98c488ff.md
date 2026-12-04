# CI analysis (warning report): CUBRID/cubrid#8903 at 3c98c488ff

> **Warning:** `cubrid-ci verify` did not validate `test_sql` (`collection_failed`, integrity error), so `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`). The exact merge-base baseline is `unavailable`. This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files.

**Result:** Two testcases fail. The PR changes only OOS file code, and neither failure points to it. Both failures also occur today on many unrelated develop PRs.

- `test_shell` (validated): `cbrd_27099.sh` fails in setup with a page-lock READ timeout. This is the flaky case that CBRD-28593 tracks (status Develop). It failed 20 times on 2026-12-03 and 19 times on 2026-12-04, on 25+ different PRs.
- `test_sql_by_cci` (validated) and `test_sql` (*raw*): `cbrd_28239.sql` gets a different `show trace` plan shape. The testcase was added to cubrid-testcases `develop` on 2026-12-04 (#4673). Since then it failed on 12 PRs. Only the engine PR #8911 passed. No JIRA issue exists yet. This is a new-bug candidate (testcase answer vs develop engine).

**Next action:** Triage `cbrd_28239.sql` (file a `[TC]` issue and fix the answer or the engine; propose a `cubrid-tcr` rule). Rerun CI after the fix lands, or after the `test_sql` evidence is validated. Automatic rerun is not recommended: the `test_sql` evidence is incomplete, and `cbrd_28239` has no rule and no flaky history (it fails almost always).

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8903](https://github.com/CUBRID/cubrid/pull/8903) draft, `[CBRD-28578] Drop stale OOS bestspace hints of a destroyed file`, head `3c98c488ff9d0776ff124a546c5ad39606ee3f46`, base `develop` |
| Changed files | `src/storage/file_manager.c`, `src/storage/oos_file.cpp`, `src/storage/oos_file.hpp`, `unit_tests/oos/test_oos_remove_file_server.cpp` |
| Run | [47301312724](https://github.com/CUBRID/cubrid/actions/runs/47301312724) attempt 1; cubrid-ci-watch request 192 |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`; `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`; collected 2026-12-04T14:47:49Z |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8903/3c98c488ff9d0776ff124a546c5ad39606ee3f46/observations/20261204T144743.546820396Z-2607364-0` |
| Testcases | `tc/pr-8903`: cubrid-testcases `c74110b114`, cubrid-testcases-private-ex `185d9e5407` (shard metadata, debug build `3c98c488ff`) |
| Baseline | merge base = target `develop` `9506a1b8e2` (observed 2026-12-04T14:48:18Z); `collect-base` exit 3, all suites `not_observed`: `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | FAILURE | validated | 3791 tests, 3760 passed, 1 failure, 0 errors, 30 skipped |
| `test_sql` | FAILURE | **collection_failed** | *raw* `failed.list`: 1 case (shard 03); shard jobs 00–09 retained; job `shard sql 03` failure |
| `test_sql_by_cci` (opt-in, PR reports it) | FAILURE | validated | 17994 tests, 17993 passed, 1 failure |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | TC gate check; separate from regression suites |

Acquisition ledger: all requested shards are `retained` (medium 1, shell 50, sql 10, sql_by_cci 10). The `test_sql` failure is in validation, not acquisition.

`test_sql` diagnostic (`identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (`cbrd-27500`, `27556`, `27584`, `27633`, `27634`, `27742`, `27927`). The retained `raw/shards/01/summary_info` reports `total:3543`. The mismatch is between the CI artifact sources, and the 19 cases have no failure record. Their verdict is unknown.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` (shard 34) | `shell/_06_issues/_26_2h/cbrd_27099/cases/cbrd_27099.sh` | failure | `NOK setup failed`; `ERROR: Your transaction ... timed out waiting on READ on page 0\|1601. You are waiting for user(s) (null) to release the page lock.` | uncomparable | known flaky (CBRD-28593) | unlikely | high |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | 3× `show trace`: answer `SCAN (temp) > HASHJOIN > BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` | uncomparable (no baseline for this suite) | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* JUnit) | same diff as the CCI row | uncomparable | new-bug candidate | unlikely | high |

Reconciliation: validated head failures 2 (shell 1, sql_by_cci 1); *raw* test_sql 1. Shared with base 0, additional on head 0, uncomparable 2 (+1 raw), base-only 0: there is no baseline.

## Analysis by cause

### A. `cbrd_27099.sh`: page-lock READ timeout in setup (known flaky)

- **Observed:** The setup ran 14 statements. The statement from line 9 fails with a READ timeout on page `0|1601`. Then the case reports `NOK setup failed` after 21 s. The testcase (`185d9e5407`) tests DBLINK 2PC commit visibility with three local databases. The script sets `remote_lock_timeout=0`.
- **Observed (history):** `cubrid-tcc 0.3.0` returns `SEEN_BEFORE`: 45 failures and 715 passes. Daily fail/pass counts: 11-26 2/75, 11-27 2/98, 11-30 2/116, 12-01 0/112, 12-02 0/105, **12-03 20/109**, **12-04 19/46**. On 12-04 the case failed on PRs 8323, 8525, 8568, 8783, 8792, 8873, 8886, 8891, 8894, 8903, 8905, 8909, 8916, 8919, 8920, 8934.
- **Observed (registry):** `cubrid-tcr` `no_match` (no rule). A link `tracks` CBRD-28593 exists (`[TC][flaky] cbrd_27099.sh: 원격 DML이 페이지 래치 대기 시간 초과로 실패해 커밋 직후 가시성 검사가 NOK가 된다`, Develop). `cubrid-tc-health pr 8903` (cached snapshot) classifies the case as `flaky`. `cubrid-jira-dup` ranks CBRD-28593 first.
- **Inference:** This is the CBRD-28593 flaky failure, and it is not caused by the PR. The PR does not touch DBLINK, 2PC, or the lock manager. The failure rate rose on 12-03, so a develop change from about 12-03 possibly made it more frequent. That is outside this PR.
- **Unknown:** The holder of the page lock (`user(s) (null)`); why the rate rose on 12-03.
- **Falsifier:** The case fails repeatedly on this head but passes on `develop` `9506a1b8e2` under the same runner load.
- **Action:** None for this PR. Follow CBRD-28593. Propose a `cubrid-tcr` known rule (below).

### B. `cbrd_28239.sql`: `show trace` plan shape differs from the answer (new-bug candidate)

- **Observed:** Cases 1–3 (`x = ANY {?}`, `x = SOME {?, ?}`, `x = ?` with `parallel(0)`) each print a hash join. The answer at `c74110b114` expects the `HASHJOIN` / `BUILD` / `PROBE` tree under a temp scan. The engine prints a hash-probe scan with an uncorrelated `HASH BUILD` subquery and a runtime filter. The result rows match; only the trace shape differs.
- **Observed (provenance):** The testcase and answer came with cubrid-testcases `2d18e802e1` (#4673, `tc/pr-8911`), merged 2026-12-04T07:13Z. Engine PR #8911 merged at 07:14Z (`9629301d02`). The merge base `9506a1b8e2` contains `9629301d02`.
- **Observed (history):** `cubrid-tcc` `test_sql` history: 15 failures and 2 passes, all on 2026-12-04. The 2 passes are the two #8911 runs (engine `ac281f1009`). Every later run fails: PRs 8323, 8688, 8731, 8741, 8836, 8891, 8894, 8903, 8935, 8936, 8937, 8938. `cubrid-tc-health` (cached snapshot) classifies the case as `untriaged_repeated` (12 PRs, 13 failures). The CCI-suite history is not collected by Chronicle.
- **Observed (registry):** `test_sql_by_cci` is `known_job` (rule `sql-by-cci-every-branch-20270108`, no issue). That rule marks the job as noisy, and each symptom still needs analysis. It does not cover `test_sql`. `cubrid-jira-dup candidate-find` found no matching issue (closest: CBRD-26719 hash-join probe, Closed; CBRD-27314 sql_by_cci rebaseline, Resolved).
- **Inference:** The answer was made on the #8911 branch engine. `develop` at and after #8911's merge plans these queries with a different hash-join form, so the answer does not match the current develop engine. The PR changes only OOS storage code, which cannot change optimizer plan output.
- **Unknown:** Which develop commit introduced the hash-probe subquery form relative to #8911's head; whether the answer or the engine is correct.
- **Falsifier:** `cbrd_28239.sql` passes on `develop` `9506a1b8e2` (or any develop-based PR without the OOS change).
- **Action:** File a `[TC]` issue under the December TC health EPIC (CBRD-28582). Ask the CBRD-28239 owner to rebaseline the answer or fix the plan. Propose a `cubrid-tcr` known rule after the issue exists. Rerun this PR's `test_sql` and `test_sql_by_cci` after the fix lands.

## Baseline comparison

`cubrid-ci collect-base` resolved target `develop` = merge base `9506a1b8e2fdfbf7a4f508e9c448e4d6702c14b9` ("[CBRD-28429] ... hash GROUP BY read a cached scan's page copy (#8868)"). It is an exact-commit link scan with no repository-wide workflow scan, and it found no CI candidates on that commit. All four suites are `not_observed`, so `baseline: unavailable`. No case is classified as `also_observed_on_base`. The cross-PR history in section A and B is context only, not a merge-base comparison.

## Testcase history

| Testcase | Query | Selected occurrence | Result |
| --- | --- | --- | --- |
| `cbrd_27099.sh` | `cubrid-tcc history ... --suite test_shell` after `sync-data --run 47301312724 --suite test_shell` | id 243355, run 47301312724 shard 34, engine `3c98c488ff`, testcases `185d9e5407` | `SEEN_BEFORE`; 45 FAIL / 715 PASS; first failure 2026-11-26 (PR 7374) |
| `cbrd_28239.sql` | `cubrid-tcc history ... --suite test_sql` after `sync-data --run 47301312724 --suite test_sql` | run 47301312724 shard 03, engine `3c98c488ff`, testcases `c74110b114` (indexed); target reported as run 47303600870 (latest) | `SEEN_BEFORE`; 15 FAIL / 2 PASS (both #8911) |

Limits: `cubrid-tcr` reports `history.status UNKNOWN` for `cbrd_27099` with a `sync_hint` gap (`--missing --since 2026-11-20T14:55:11Z --until 2026-11-25T01:56:09Z --suite shell`). That gap was not synced. Symptom matching for earlier `cbrd_27099` occurrences relies on the CBRD-28593 description and `cubrid-tc-health`, not on retained bytes of each run. `test_sql_by_cci` has no Chronicle suite.

## Registry writes (`cubrid-tcr 0.2.1`, actor `cubrid-ci-analyze`)

- `signature add shell/_06_issues/_26_2h/cbrd_27099/cases/cbrd_27099.sh --suite shell --id page-lock-read-timeout-setup --text "timed out waiting on READ on page"`. A rerun of `check --record` recorded this failure under it.
- `signature add sql/_13_issues/_26_2h/cases/cbrd_28239.sql --suite sql --id trace-hashjoin-vs-hash-probe --text "SCAN (hash_probe:"`.
- `note sql/_13_issues/_26_2h/cases/cbrd_28239.sql --suite sql` (provenance, affected PRs, symptom; ref run 47301312724).
- `cubrid-tc-health refresh --wait` completed (generated 2026-12-04T14:53:27Z).

Proposed rules (not approved, not added):

1. `cbrd_27099.sh` / shell / signature `page-lock-read-timeout-setup` → `known`, issue CBRD-28593.
2. `cbrd_28239.sql` / sql / signature `trace-hashjoin-vs-hash-probe` → `known`, after a `[TC]` issue is filed.

## Actions

1. File a `[TC]` issue for `cbrd_28239.sql` (answer vs develop plan shape) and notify the CBRD-28239 owner. This blocks every develop PR's `test_sql`.
2. After the user approves, add the two proposed `cubrid-tcr` rules.
3. Rerun CI for this PR after the `cbrd_28239` fix lands on develop and the test branch. `/run rerun 47301312724` alone will repeat the `cbrd_28239` failure.
4. Collector follow-up: the `test_sql` shard 01 JUnit/summary_info mismatch (19 PL/CSQL cases). If it recurs, record it against `cubrid-ci` or the CI artifact producer.

## Evidence files

- Head bundle: `.../pr-8903/3c98c488ff9d0776ff124a546c5ad39606ee3f46/providers/github-actions/runs/47301312724/attempts/1/{test_medium,test_shell,test_sql_by_cci}/summary.json`
- Shell failure: `test_shell/failures/shell_06_issues_26_2h_cbrd_27099_cases_cbrd_27099_sh-c4babc8f81/{message.txt,diff.txt}`
- CCI failure: `test_sql_by_cci/failures/sql_13_issues_26_2h_cases_cbrd_28239_sql-0336b20995/{message.txt,diff.txt}`
- *Raw* test_sql: `test_sql/raw/collect/failed.list`, `test_sql/raw/shards/03/linux_sql_64bit_optdebug.xml`, `test_sql/raw/github/jobs.json`
