# CI analysis (warning report): CUBRID/cubrid#8955 at 410e32dfd9

> **Warning:** `cubrid-ci verify` did not validate `test_sql` (`collection_failed`, integrity error). Thus `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`). The exact merge-base baseline is `unavailable`: the merge-base run 47364558117 is still `queued`/`running`. This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files.

**Result:** One testcase fails: `sql/_13_issues/_26_2h/cases/cbrd_28239.sql`. It fails in `test_sql_by_cci` (validated) and in `test_sql` (*raw*). The `show trace` plan shape differs from the answer. The PR changes only `src/storage/file_manager.c` and an OOS unit test. It does not touch the optimizer, hash join, or trace output. The same failure occurs on about 30 unrelated develop PRs (37 FAIL / 2 PASS, all on 2026-12-04). No JIRA issue tracks it. It stays a new-bug candidate (testcase answer vs develop engine).

**Next action:** Triage `cbrd_28239.sql`: file a `[TC][seems-broken]` issue and fix the answer or the engine. Run CI again after that fix is in `develop` and in `tc/pr-8955`. Or analyze again after the merge-base run 47364558117 completes. Do not rerun automatically: the failure has no `known` rule and no flaky history (it almost always fails), and the `test_sql` evidence is not validated.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8955](https://github.com/CUBRID/cubrid/pull/8955) draft, `[CBRD-27982] Reuse a dropped heap file only after older transactions end`, head `410e32dfd910269b720a9b11b95305ebd1307a35`, base `develop` |
| Changed files | `src/storage/file_manager.c`, `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/test_oos_real_vacuum_server.cpp` (1 commit ahead of merge base `64f49d2054`, GitHub compare) |
| Run | [47329982890](https://github.com/CUBRID/cubrid/actions/runs/47329982890) attempt 1 (from `/run all`, 2026-12-04T11:58Z); cubrid-ci-watch request 195 |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`; `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`, identity `established`; collected 2026-12-04T18:11:27Z |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8955/410e32dfd910269b720a9b11b95305ebd1307a35/observations/20261204T181121.334950711Z-178270-0` |
| Testcases | `tc/pr-8955`: cubrid-testcases `077622574b` (medium, sql, sql_by_cci), cubrid-testcases-private-ex `b7424c85ff` (shell); the failing testcase and answer exist locally at `077622574b` |
| Builds | debug `410e32dfd9` (medium, shell, sql); release `410e32dfd9` (sql_by_cci) |
| Baseline | target `develop` `a76b0c0f68`, merge base `64f49d2054` (observed 2026-12-04T18:12:18Z); `collect-base` exit 3, `verify` exit 3, all four suites `running` in run [47364558117](https://github.com/CUBRID/cubrid/actions/runs/47364558117) (`gh run view`: `queued`): `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | SUCCESS | validated | 3792 tests, 3762 passed, 0 failures, 0 errors, 30 skipped |
| `test_sql` | FAILURE | **collection_failed** | *raw* `collect/failed.list`: 1 case (shard 03); job `shard sql 03` failure, shards 00–02 and 04–09 success; `sql / collect` failure; *raw* JUnit totals 17976 of 17995 planned |
| `test_sql_by_cci` (opt-in; the PR reports it) | FAILURE | validated | 17995 tests, 17994 passed, 1 failure, 0 errors |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | TC merge gate: `TC Merge Gate FAILED — TC changes are not on TC develop yet`. This is separate from the regression suites. Finalize it at the merge handoff. |

Acquisition ledger: all 10 `test_sql` shards are `retained`. The `test_sql` failure is in validation, not in acquisition. No binary artifacts were needed.

`test_sql` diagnostic (`integrity`, `identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (`cbrd-27500`, `27556`, `27584`, `27633`, `27634`, `27742`, `27927`). The retained `raw/shards/01/summary_info` header says `total:3543`, but it has `ok` lines for these cases (for example `cbrd-27742/cases/cbrd_27742.sql:ok`). The sum of the 10 shard totals is 17976; `plan/split.meta` plans 17995 (difference 19). Job `shard sql 01` succeeded. Local `cubrid-ci` observations show the same shard 01 mismatch 65 times including this one (6, 17, 18, or 19 cases), on 12 other PRs in December alone (for example #8903, #8954). It is a CI result-recording problem, not a failure of this PR. The 19 cases have no validated verdict.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | 3× `show trace`: answer `SCAN (temp) > HASHJOIN > RUNTIME FILTER, BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` | uncomparable (develop has no baseline for this suite) | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* `failed.list` and JUnit `failures=1`) | same as the CCI row (`cubrid-tcr` signature `trace-hashjoin-vs-hash-probe`) | uncomparable | new-bug candidate | unlikely | high |

Reconciliation: validated head failures 1 (sql_by_cci 1), errors 0; *raw* test_sql failures 1. Shared with base 0, additional on head 0, uncomparable 1 (+1 raw), base-only 0, because there is no baseline.

## Analysis by cause

### A. `cbrd_28239.sql`: `show trace` plan shape differs from the answer (new-bug candidate)

- **Observed:** `test_sql_by_cci` compares with `answers/cbrd_28239.answer` (no `.answer_cci` exists at `077622574b`). Each of three `show trace` statements expects a `HASHJOIN` with `BUILD`/`PROBE` under a temp scan. The actual trace has `SCAN (hash_probe: #?)` and `SUBQUERY (uncorrelated) > HASH BUILD #?`. The testcase was added by cubrid-testcases `2d18e802e` (#4673, CBRD-28239, 2026-12-04 07:13Z, for engine PR #8911). It reads the join method of host-variable queries from the trace.
- **Observed (history):** `cubrid-tcc 0.3.0` `history ... --suite test_sql` returns `SEEN_BEFORE`, 37 FAIL / 2 PASS, all on 2026-12-04, on PRs 8323, 8731, 8741, 8894, 8688, 8891, 8937, 8938, 8935, 8936, 8903, 8836, 8893, 8927, 8940, 8928, 8939, 8575, 8944, 8943, 8945, 8946, 8948, 8947, 8796, 8913, 8954, 8955, 8956, each with a different engine SHA. This run is the shard 03 failure of run 47329982890 (engine `410e32dfd9`, testcase `077622574b`). The only 2 passes are engine PR #8911 runs 47280078480 and 47282772480, on engine `ac281f1009`.
- **Observed (ancestry):** PR #8911 merged as `9629301d02` (2026-12-04T07:14Z). GitHub compare shows `9629301d02` is 23 commits ahead of `ac281f1009`. So the passing #8911 runs tested an engine without 23 develop commits merged between 00:43Z and 06:45Z. The merge base `64f49d2054` contains `9629301d02` (6 commits ahead).
- **Observed (registry):** `cubrid-tcr check --ci-attempt` for `test_sql_by_cci`: `known_job` (rule `sql-by-cci-every-branch-20270108`, no tracking issue; its `not_covered` text does not describe this symptom). `check --case ... --suite test_sql`: `no_match`. Signature `trace-hashjoin-vs-hash-probe` and note 92 (PR #8903 analysis) already describe this drift; there are no links and no rules. `cubrid-jira-dup candidate-find --json` (index synced 2026-12-04T18:14Z, 8630 issues) found no matching issue; closest are CBRD-28112, CBRD-26719, CBRD-28636, CBRD-27598, which are about hash join behavior, not this answer. `cubrid-tc-health diagnose` (cached snapshot) classifies it as `untriaged_repeated`, `TRIAGE_AND_REGISTER`, 93.8% failure rate over 14 days, no tracking issues.
- **Inference:** The #4673 answer does not match the trace format of the current develop engine. One of the 23 develop commits missing from the #8911 test engine probably changes this plan (a semantic merge conflict). The PR does not touch the optimizer, hash join, or trace output.
- **Unknown:** Whether the answer or the engine is wrong, and which commit made the difference (not bisected).
- **Falsifier:** The case passes on `develop` `64f49d2054` with testcase `077622574b`, or passes on a rerun of this head.
- **Action:** File a `[TC][seems-broken]` JIRA issue under the December CI TC health EPIC and fix the answer or the engine (owner of cubrid-testcases #4673 / CBRD-28239). Approve or reject the proposed rule below.

### B. `test_sql` shard 01 JUnit/summary_info mismatch (CI recording problem)

- **Observed:** See the diagnostic under [Suites](#suites). The 19 cases have `ok` lines in `summary_info` and job `shard sql 01` succeeded.
- **Inference:** The CI result writer drops nested PL/CSQL `_05_bug_fix/cbrd-*/cases` cases from the JUnit file and the shard total. The PR does not touch PL/CSQL or the CI harness.
- **Falsifier:** The mismatch is absent on runs of other PRs with the same testcase revision.
- **Action:** CI infrastructure fix (outside this PR). Until then, `test_sql` cannot be validated by `cubrid-ci`, and every PR analysis stays a warning report.

## Baseline comparison

`collect-base` resolved target `develop` `a76b0c0f689b3148eb70d63901817872bfbdd3ce` and merge base `64f49d205457b91858c125c99513f1e372ef15ef` (observed 2026-12-04T18:12:18Z). Discovery used all exact-commit statuses and check runs, without a repository-wide scan. Run 47364558117 reported PENDING for all four suites (test_medium later SUCCESS). The collector observed every suite as `running`, without a validated summary. `baseline: unavailable`. No head failure is classified as shared or additional. `test_sql_by_cci` has no develop baseline by design.

## Testcase history scope

`cubrid-tcc 0.3.0`. `sync-data --run 47329982890 --suite test_sql` inserted 0 new snapshots (2 partial snapshots, 137 unavailable files, `missing_remaining` 3452). `cubrid-tcr` gives the sync hint `--missing --since 2026-11-20T18:15:31Z --until 2026-11-25T01:56:09Z --suite sql`; it was not run. The testcase was added on 2026-12-04, so that gap does not cover it. History for `test_sql_by_cci` is not available (no Chronicle suite). History does not establish identical root causes or exempt the PR from CI requirements.

## Registry writes and proposals

Writes done (then `cubrid-tc-health refresh --wait`, completed):

- `cubrid-tcr note` on `cbrd_28239.sql` (`sql`): this occurrence, the #8911 test-engine ancestry fact (passes only on `ac281f1009`, 23 develop commits behind the #8911 merge commit), and the repeated `cubrid-jira-dup` miss.
- `cubrid-tcr check --ci-attempt ... test_sql_by_cci --record`: `known_job`; no signature attached (the signature exists only for suite `sql`).

Proposed rule (not added; needs user approval through `cubrid-tcr rule add` without `--yes` first):

- `cbrd_28239.sql` (`test_sql`), signature `trace-hashjoin-vs-hash-probe`: `known` after a JIRA issue is filed. Same proposal as in the PR #8954 and #8903 analyses.

## Actions

1. File a `[TC][seems-broken]` issue for `cbrd_28239.sql` and fix the answer or the engine.
2. Decide on the proposed `cubrid-tcr` rule.
3. Run CI again after the `cbrd_28239` fix reaches `develop` and `tc/pr-8955`, or analyze again after merge-base run 47364558117 completes.
4. Fix the `test_sql` shard 01 JUnit/summary_info mismatch in CI infrastructure (repeats on many PRs).
5. `Check TC PRs`: finalize the TC PR at the merge handoff.

## Evidence files

- Head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8955/410e32dfd910269b720a9b11b95305ebd1307a35/providers/github-actions/runs/47329982890/attempts/1/` (`test_sql_by_cci/summary.json`, `test_sql_by_cci/failures/sql_13_issues_26_2h_cases_cbrd_28239_sql-0336b20995/`, `test_sql/raw/collect/failed.list`, `test_sql/raw/shards/01/summary_info`, `test_sql/raw/shards/03/linux_sql_64bit_optdebug.xml`, `test_sql/raw/plan/split.meta`)
- Baseline observation: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/64f49d205457b91858c125c99513f1e372ef15ef/observations/20261204T181329.631791449Z-194636-0`
