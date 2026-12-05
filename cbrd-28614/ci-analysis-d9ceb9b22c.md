# CI analysis (warning report): CUBRID/cubrid#8956 at d9ceb9b22c

> **Warning:** `cubrid-ci verify` did not validate `test_sql` (`collection_failed`, integrity error). Thus `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`, `comparison_scope: none`). The exact merge-base baseline is `unavailable`: the merge base `7c02f03bcb` (the `develop` tip) has no exact-commit CI. This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files.

**Result:** Two testcases fail. Neither failure is in code that this PR changes.

- `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` fails in `test_sql_by_cci` (validated) and in `test_sql` (*raw*). The `show trace` plan shape differs from the answer. This is the same develop-wide drift as in the earlier head `10af6e1583` ([ci-analysis.md](ci-analysis.md)). Chronicle has 85 FAIL / 2 PASS. No JIRA issue tracks it.
- `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` fails in `test_shell` (validated). Scenario S1 step 6 reports that one busy session moved to another connection worker. Chronicle has 137 FAIL / 155 PASS on many unrelated PRs. No `cubrid-tcr` rule covers S1 (rule `cbrd-28580` covers only S2). No JIRA issue tracks S1.

The PR changes only heap/OOS/locator UPDATE code and OOS unit tests. It does not touch the optimizer, hash join, trace output, or connection workers.

**Next action:** Do not rerun automatically. `cbrd_28239.sql` fails on nearly every develop-based head, so a rerun cannot make `test_sql` or `test_sql_by_cci` green. File `[TC][seems-broken]` for `cbrd_28239.sql` and `[TC][flaky]` for `cbrd_28270` S1 (both under the December CI TC health EPIC CBRD-28582). Run CI again after the `cbrd_28239` fix reaches `develop` and `tc/pr-8956`. If CI stays blocked only on these PR-unrelated failures, `/cubrid-pr-merge 8956` can evaluate the force-merge path when the PR is ready.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8956](https://github.com/CUBRID/cubrid/pull/8956) draft, `[CBRD-28614] Reuse OOS chains in partition UPDATE`, head `d9ceb9b22ce7d981e3aa6c80c24d29d045a84fb5`, base `develop` |
| Changed files | `src/storage/heap_file.c`, `src/storage/heap_oos.cpp`, `src/storage/heap_pending_record.hpp`, `src/transaction/locator_sr.c`, `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/scripts/setup_update_reuse_tables.sh`, `unit_tests/oos/test_oos_update_reuse_server.cpp` |
| Run | [47479004856](https://github.com/CUBRID/cubrid/actions/runs/47479004856) attempt 1 (event `issue_comment` `/run all`, created 2026-12-05T04:30:26Z, completed 05:35:10Z, conclusion `failure`); cubrid-ci-watch request 206 (closed, outcome `failure`) |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`; `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`, identity `established`; collected 2026-12-05T05:52:20Z |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8956/d9ceb9b22ce7d981e3aa6c80c24d29d045a84fb5/observations/20261205T055214.879440469Z-1921290-0` |
| Testcases | `tc/pr-8956`: cubrid-testcases `67fc1561a8` (medium, sql, sql_by_cci); cubrid-testcases-private-ex `793b9ca271` (shell). Both failing testcases exist locally at these revisions. |
| Builds | `d9ceb9b22c` on every shard (debug for medium, shell, sql; release for sql_by_cci) |
| Baseline | target `develop` `7c02f03bcb`, merge base `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` (observed 2026-12-05T05:52:51Z); `collect-base` exit 3, `verify` exit 3, all four suites `not_observed` (no exact-commit statuses or check runs): `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | FAILURE | validated | 3794 tests, 3763 passed, 1 failure, 0 errors, 30 skipped |
| `test_sql` | FAILURE | **collection_failed** | *raw* `collect/failed.list`: 1 case (shard 03); jobs `shard sql 03` and `sql / collect` failed; *raw* shard totals sum to 17979 of 17998 planned |
| `test_sql_by_cci` (opt-in; the PR reports it) | FAILURE | validated | 17998 tests, 17997 passed, 1 failure, 0 errors |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | TC merge gate ([run 47478861051](https://github.com/CUBRID/cubrid/actions/runs/47478861051/job/145544734049)). This is separate from the regression suites. Finalize it at the merge handoff. |

Acquisition ledger: every shard of all four suites is `retained`. The `test_sql` failure is in validation, not in acquisition. Binary budget: 0 of 512 MiB used; no binary artifacts were needed.

`test_sql` diagnostic (`integrity`, `identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (`cbrd-27500`, `27556`, `27584`, `27633`, `27634`, `27742`, `27927`). The retained `raw/shards/01/summary_info` header says `total:3543`, but the file has 3562 `ok` lines. The 10 shard totals sum to 17979; `plan/split.meta` plans 17998 (difference 19). This is the same CI result-recording problem as on earlier heads of this PR and on many other PRs. The 19 cases have no validated verdict.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` (shard 16) | `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | failure | S1 step 6 NOK: busy sessions per worker `11 10 10 10` -> `10 10 11 10` from 30 s (`cubrid-tcr` signature `cbrd28270-s1-busy-sessions-per-worker-changed`) | uncomparable (no baseline) | flaky TC candidate (untracked S1) | unlikely | high |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | 3x `show trace`: answer `SCAN (temp) > HASHJOIN > RUNTIME FILTER, BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` | uncomparable (develop has no baseline for this suite) | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* `failed.list`, `summary_info` `nok`) | same as the CCI row (`trace-hashjoin-vs-hash-probe`) | uncomparable | new-bug candidate | unlikely | high |

Reconciliation: validated head failures 2 (shell 1, sql_by_cci 1), errors 0; *raw* test_sql failures 1. Shared with base 0, additional on head 0, uncomparable 2 (+1 raw), base-only 0, because there is no baseline.

## Analysis by cause

### A. `cbrd_28239.sql`: `show trace` plan shape differs from the answer (new-bug candidate)

- **Observed:** The validated CCI diff shows three `show trace` statements. The answer expects a `HASHJOIN` with `BUILD`/`PROBE` under a temp scan. The engine prints a heap scan of `t_hv_pk` with `SCAN (hash_probe: #?)` and an uncorrelated `SUBQUERY` with `HASH BUILD`. The message names `answers/cbrd_28239.answer` as expected (no `.answer_cci`). Case blob `95b248f8` and answer blob `fea5351a` at `67fc1561a8` are the same as in the earlier analyses. `cubrid-tcr check`: `known_job` (rule `sql-by-cci-every-branch-20270108`, no tracking issue), not `known`.
- **Observed (history):** `cubrid-tcc history ... --suite test_sql`: `SEEN_BEFORE`, 87 occurrences, 85 FAIL / 2 PASS, on many PRs with different engine SHAs. This run's occurrence is id 252445 (run 47479004856, shard 03, FAIL, engine `d9ceb9b22c`, testcase `67fc1561a8`). It matches the pinned revisions. `cubrid-tcr` note 109 records failures on develop push runs too.
- **Inference:** The answer from TC PR #4673 (CBRD-28239) does not match the trace format of the current `develop` engine. This PR does not touch the optimizer, hash join, or trace output.
- **Unknown:** Whether the answer or the engine is wrong, and which commit made the difference.
- **Falsifier:** The case passes on `develop` `7c02f03bcb` with testcase `67fc1561a8`, or passes on a rerun of this head.
- **Duplicate check:** `cubrid-jira-dup candidate-find --json` found no tracking issue. Nearest candidates: CBRD-28112 (hash join reads the whole probe side), CBRD-27314 (Resolved; sql_by_cci re-baseline). Neither describes this drift.

### B. `cbrd_28270.sh` S1: busy-session distribution changed (flaky TC candidate)

- **Observed:** S1 step 6 NOK. The TC records busy sessions per worker `11 10 10 10` when it lets them run. At 30, 40, 50, and 60 s it observes `10 10 11 10`. All other 18 steps are OK, including S2. `cubrid-tcr check`: `no_match`. The run was recorded with signature `cbrd28270-s1-busy-sessions-per-worker-changed`. The testcase directory tree `52fb8161` equals TC `develop`.
- **Observed (history):** Chronicle `history ... --suite test_shell`: `SEEN_BEFORE`, 292 occurrences, 137 FAIL / 155 PASS (117 failures on `develop`-branch testcase runs). This run is id 252691 (run 47479004856, shard 16, engine `d9ceb9b22c`, testcase `793b9ca271`). Recent FAILs on unrelated PRs: #8906, #8975, #8974. Earlier S1 occurrences: PRs #8958 and #8963 (notes on the testcase).
- **Inference:** The TC's S1 assertion is timing-sensitive: one idle-to-busy session moves between workers. This PR does not change connection placement or rebalancing.
- **Unknown:** Whether the engine's rebalancing can legitimately move one session after the TC samples the baseline.
- **Falsifier:** The S1 failure reproduces deterministically on this head and never on `develop`.
- **Duplicate check:** `cubrid-jira-dup candidate-find --json`: CBRD-28580 (Resolved, S2 only), CBRD-28288 and CBRD-28270 (Resolved/Closed, engine behaviour), CBRD-28582 (December TC health EPIC). No issue tracks S1. The cached `cubrid-tc-health` snapshot labels the testcase `known_blocker` through CBRD-28580, but that rule covers only S2.

### C. `test_sql` shard 01 JUnit/summary_info mismatch (CI recording problem)

- **Observed:** See the diagnostic under [Suites](#suites). Job `shard sql 01` succeeded.
- **Inference:** The CI result writer drops 19 nested PL/CSQL `_05_bug_fix/cbrd-*/cases` cases from the JUnit file and the shard total. The PR does not touch PL/CSQL or the CI harness.
- **Falsifier:** The mismatch is absent on runs of other PRs with the same testcase revision.
- **Action:** CI infrastructure fix (outside this PR). Until then, `cubrid-ci` cannot validate `test_sql`.

## Baseline comparison

`collect-base` resolved target `develop` `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` and merge base `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` (the tip itself; observed 2026-12-05T05:52:51Z). Discovery used all paginated exact-commit statuses and check runs, without a repository-wide scan. It found no candidate run, so all four suites are `not_observed`: `baseline: unavailable`. No head failure is classified as shared or additional. `test_sql_by_cci` has no develop baseline by design.

## Testcase history scope

`cubrid-tcc 0.3.0`. `sync-data --run 47479004856 --revisit-limit 0` for `test_shell` indexed 3794 observations. For `test_sql` it indexed 0 observations (2 partial snapshots), but the run's shard 03 occurrence was already indexed. `cubrid-tcr` gives the shell sync hint `--missing --since 2026-11-21T06:14:28Z --until 2026-11-25T01:56:09Z --suite shell`; it was not run. History for `test_sql_by_cci` is not available (no Chronicle suite). History does not establish identical root causes or exempt the PR from CI requirements.

## Registry writes and proposals

Writes done (then `cubrid-tc-health refresh --wait`, completed 2026-12-05T05:55:11Z):

- `cubrid-tcr check --ci-attempt ... test_shell --record`: `cbrd_28270.sh` occurrence recorded with signature `cbrd28270-s1-busy-sessions-per-worker-changed`.
- `cubrid-tcr check --ci-attempt ... test_sql_by_cci --record`: `known_job`.
- `cubrid-tcr note` 111 on `cbrd_28270.sh` (`shell`): this S1 occurrence, revisions, history, and the `cubrid-jira-dup` miss.
- `cubrid-tcr note` 112 on `cbrd_28239.sql` (`sql`): this occurrence, revisions, the unavailable baseline, and the `cubrid-jira-dup` miss.

Proposed rules (not added; each needs user approval through `cubrid-tcr rule add` without `--yes` first, after a JIRA issue exists):

- `cbrd_28239.sql` (`test_sql`), signature `trace-hashjoin-vs-hash-probe`: `known`. Same proposal as in the earlier analyses.
- `cbrd_28270.sh` (`test_shell`), signature `cbrd28270-s1-busy-sessions-per-worker-changed`: `known` (flaky), after a `[TC][flaky]` issue for S1.

## Actions

1. File a `[TC][seems-broken]` issue for `cbrd_28239.sql` and fix the answer or the engine.
2. File a `[TC][flaky]` issue for `cbrd_28270` S1 under CBRD-28582.
3. Decide on the two proposed `cubrid-tcr` rules.
4. Run CI again after the `cbrd_28239` fix reaches `develop` and `tc/pr-8956`.
5. Fix the `test_sql` shard 01 JUnit/summary_info mismatch in CI infrastructure.
6. `Check TC PRs`: finalize the TC PR at the merge handoff.

## Evidence files

- Head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8956/d9ceb9b22ce7d981e3aa6c80c24d29d045a84fb5/providers/github-actions/runs/47479004856/attempts/1/` (`test_shell/summary.json`, `test_shell/failures/shell_40_guava_cbrd_28270_cases_cbrd_28270_sh-48a72d8e6e/`, `test_sql_by_cci/summary.json`, `test_sql_by_cci/failures/sql_13_issues_26_2h_cases_cbrd_28239_sql-0336b20995/`, `test_sql/raw/collect/failed.list`, `test_sql/raw/shards/01/summary_info`, `test_sql/raw/shards/03/summary_info`, `test_sql/raw/plan/split.meta`)
- Baseline observation: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/7c02f03bcbb62165edde8970b5f4dce16ea41f6a/observations/20261205T055403.883889801Z-1932572-0` (`collect-base` result, no candidate runs)
