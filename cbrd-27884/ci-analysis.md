# CI analysis (warning report): CUBRID/cubrid#8369 at 1c88c9da61

> **Warning:** `cubrid-ci verify` did not validate `test_sql` (`collection_failed`, integrity error). Thus `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`). The exact merge-base baseline is `unavailable`: merge-base run 47364552499 is still `queued`. This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files.

**Result:** One testcase fails: `sql/_13_issues/_26_2h/cases/cbrd_28239.sql`. It fails in `test_sql_by_cci` (validated) and in `test_sql` (*raw*). The `show trace` plan shape differs from the answer. The same answer drift occurs on 38 other develop-based PRs (Chronicle: 49 FAIL / 2 PASS since 2026-12-04). No JIRA issue tracks it. It is a new-bug candidate (testcase answer vs develop engine). It is unlikely to be related to this PR, which changes only `src/storage/heap_file.c` (LOB copy helper). `test_medium` and `test_shell` pass (validated).

**Next action:** File a `[TC][seems-broken]` issue for `cbrd_28239.sql` under the December CI TC health EPIC (CBRD-28582), and fix the answer or the engine. Run CI again after the fix reaches `develop` and `tc/pr-8369`, or analyze again after merge-base run 47364552499 completes. Do not rerun automatically: `cbrd_28239.sql` fails on almost every develop-based head, has no `known` rule, and the `test_sql` evidence is not validated.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8369](https://github.com/CUBRID/cubrid/pull/8369) draft, `[CBRD-27884] Share one LOB copy helper in heap attribute writers`, head `1c88c9da614efc872aef03eac48c43f8a2e58639`, branch `CBRD-27881-oos-lob-copy`, base `develop` |
| Changed files | `src/storage/heap_file.c` only (`gh pr view --json files`) |
| Run | [47334694146](https://github.com/CUBRID/cubrid/actions/runs/47334694146) attempt 1; cubrid-ci-watch request 198 |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)` (in `~/.cargo/bin`, which is not on the default agent `PATH`); `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`, identity `established`; collected 2026-12-04T20:03:08Z (2026-12-05 05:03 Asia/Seoul) |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8369/1c88c9da614efc872aef03eac48c43f8a2e58639/observations/20261204T200302.744009551Z-2849499-0` |
| Testcases | `tc/pr-8369`: cubrid-testcases `e8438f308e` (medium, sql, sql_by_cci; PR #3991, draft, 0 changed files), cubrid-testcases-private-ex `f8048f1501` (shell; PR #4700, draft, 0 changed files). The failing testcase exists locally at `e8438f308e`. |
| Builds | debug `1c88c9da61` (medium, shell, sql); release `1c88c9da61` (sql_by_cci) |
| Baseline | target `develop` `a76b0c0f68` = merge base `a76b0c0f689b3148eb70d63901817872bfbdd3ce` (observed 2026-12-04T20:03:34Z); `collect-base` exit 3, `verify` exit 3, all four suites `running` in run [47364552499](https://github.com/CUBRID/cubrid/actions/runs/47364552499) (`gh run view`: `queued`, `workflow_dispatch`): `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | SUCCESS | validated | 3792 tests, 3762 passed, 0 failures, 0 errors, 30 skipped |
| `test_sql` | FAILURE | **collection_failed** | *raw* `collect/failed.list`: 1 case (shard 03); job `sql / shard sql 03` failure, other shards success; `sql / collect` failure; *raw* shard 03 `summary_info`: 2990 total, 1 fail |
| `test_sql_by_cci` (opt-in; the PR reports it) | FAILURE | validated | 17995 tests, 17994 passed, 1 failure, 0 errors |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | TC merge gate (run [47334549182](https://github.com/CUBRID/cubrid/actions/runs/47334549182/job/145046466425)). Both `tc/pr-8369` PRs are open drafts with 0 changed files. This is separate from the regression suites. Finalize it at the merge handoff (close the empty TC PRs). |

Acquisition ledger: all shards of all four suites are `retained` (medium 1, shell 50, sql 10, sql_by_cci 10). The `test_sql` failure is in validation, not in acquisition. Binary budget: 0 of 536870912 bytes consumed; no binary artifacts were needed.

`test_sql` diagnostic (`integrity`, `identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (`cbrd-27500`, `27556`, `27584`, `27633`, `27634`, `27742`, `27927`). The retained `raw/shards/01/summary_info` header says `total:3543`, but it has 3562 `ok` lines. The same shard 01 mismatch occurred in the PR #8954, #8955, #8956, and #8958 analyses. It is a CI result-recording problem, not a failure of this PR. The 19 cases have no validated verdict.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | 3× `show trace`: answer `SCAN (temp) > HASHJOIN > RUNTIME FILTER, BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` (`cubrid-tcr` signature `trace-hashjoin-vs-hash-probe`) | uncomparable (no baseline) | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* `failed.list`, `summary_info` `fail:1`; *raw* JUnit has 3 `SCAN (hash_probe` lines) | same as the CCI row | uncomparable | new-bug candidate | unlikely | high |

Reconciliation: validated head failures 1 (sql_by_cci 1), errors 0; *raw* test_sql failures 1. Shared with base 0, additional on head 0, uncomparable 1 (+1 raw), base-only 0, because there is no baseline.

## Analysis by cause

### A. `cbrd_28239.sql`: `show trace` plan shape differs from the answer (new-bug candidate)

- **Observed:** `test_sql_by_cci` compares with `answers/cbrd_28239.answer` (no `.answer_cci` exists at `e8438f308e`). Each `show trace` statement expects a `HASHJOIN` with `BUILD`/`PROBE` under a temp scan. The actual trace has `SCAN (hash_probe: #?)` and `SUBQUERY (uncorrelated) > HASH BUILD #?`. The testcase was added by cubrid-testcases `2d18e802e` (#4673, CBRD-28239, 2026-12-04 07:13Z, for engine PR #8911). The case and answer blobs at `e8438f308e` (`95b248f8`, `fea5351a`) equal the local `origin/develop` ref (`8cb80a604`). Thus `tc/pr-8369` carries the develop version of this testcase.
- **Observed (history):** `cubrid-tcc 0.3.0` `history sql/_13_issues/_26_2h/cases/cbrd_28239.sql --suite test_sql --json` returns `SEEN_BEFORE`, 51 occurrences: 49 FAIL / 2 PASS, on 39 PRs, each with a different engine SHA. The selected occurrence is id 247718: run 47334694146, shard 03, FAIL, engine `1c88c9da61`, testcase `e8438f308e`, which matches the pinned revisions. The only 2 passes are engine PR #8911 runs 47280078480 and 47282772480, on engine `ac281f1009`.
- **Observed (registry):** `cubrid-tcr 0.2.1` `check --ci-attempt ... test_sql_by_cci --record`: `known_job` (rule `sql-by-cci-every-branch-20270108`, no tracking issue; its `not_covered` text does not describe this symptom). `check --job "shard sql 03" --engine 1c88c9da61`: `no_match`. Signature `trace-hashjoin-vs-hash-probe` and earlier notes (PRs #8956 and #8958) already describe this drift. There are no links and no rules. `cubrid-jira-dup candidate-find --json` (index synced 2026-12-04T20:04:08Z, 8630 issues) found no matching issue. The closest are CBRD-28112, CBRD-28636, CBRD-26719, and CBRD-28634, which are about hash join behavior, not this answer. `cubrid-tc-health pr 8369 --no-fallback` (cached snapshot) classifies it as `untriaged_repeated`.
- **Inference:** The #4673 answer does not match the trace format of the current develop engine. This PR moves two LOB copy blocks in `heap_file.c` into one helper. It does not touch the optimizer, hash join, or trace output.
- **Unknown:** Whether the answer or the engine is wrong, and which commit made the difference (not bisected). No exact merge-base result exists yet.
- **Falsifier:** The case passes on `develop` `a76b0c0f68` with testcase `e8438f308e` (merge-base run 47364552499), or passes on a rerun of this head.
- **Action:** File a `[TC][seems-broken]` JIRA issue under CBRD-28582 and fix the answer or the engine (owner of cubrid-testcases #4673 / CBRD-28239). Approve or reject the proposed rule below.

### B. `test_sql` collection integrity (CI recording problem)

- **Observed:** See the `test_sql` diagnostic above. Job `sql / shard sql 01` succeeded.
- **Inference:** The shard 01 JUnit writer drops 19 PL/CSQL cases that `summary_info` reports as `ok`. This is independent of this PR.
- **Falsifier:** The 19 cases have a failure verdict in the shard 01 JUnit or logs.
- **Action:** Fix the shard 01 JUnit/summary_info mismatch in the CI infrastructure (it repeats on many PRs).

## Baseline comparison

`collect-base` resolved target `develop` `a76b0c0f689b3148eb70d63901817872bfbdd3ce`, which is also the merge base (observed 2026-12-04T20:03:34Z). Discovery used all exact-commit statuses and check runs, without a repository-wide scan. The collector observed every suite of run 47364552499 as `running`, without a validated summary. `baseline: unavailable`. No head failure is classified as shared or additional. `test_sql_by_cci` has no develop baseline by design. Baseline observation: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/a76b0c0f689b3148eb70d63901817872bfbdd3ce/observations/20261204T200451.642947870Z-2864557-0`.

## Testcase history scope

`cubrid-tcc 0.3.0`. Run 47334694146 shard 03 of `test_sql` was already indexed (occurrence 247718). The run sync for `test_sql_by_cci` returned `unsupported_suite`; history for that suite is not available. `cubrid-tcr` gives the sync hint `--missing --since 2026-11-20T22:36:58Z --until 2026-11-25T01:56:09Z --suite sql`; it was not run. The testcase first failed after that window (2026-12-04T07:31:56Z), so the gap does not change the counts. History does not establish identical root causes or exempt the PR from CI requirements.

## Registry writes and proposals

Writes done (then `cubrid-tc-health refresh --wait`, completed, generated 2026-12-04T20:05:20Z):

- `cubrid-tcr check --ci-attempt ... test_sql_by_cci --record`: `known_job`.
- `cubrid-tcr note` on `cbrd_28239.sql` (`sql`): this occurrence, the changed files, the Chronicle counts, the blob equality with develop, and the repeated `cubrid-jira-dup` miss. A second note corrects its statement count from 4 to 3.

Proposed rule (not added; needs a JIRA issue, then user approval through `cubrid-tcr rule add` without `--yes` first):

- `cbrd_28239.sql` (`test_sql`), signature `trace-hashjoin-vs-hash-probe`: `known` after a JIRA issue is filed. Same proposal as in the PR #8903, #8954, #8955, #8956, and #8958 analyses.

## Actions

1. File a `[TC][seems-broken]` issue for `cbrd_28239.sql` and fix the answer or the engine.
2. Decide on the proposed `cubrid-tcr` rule.
3. Run CI again after the `cbrd_28239` fix reaches `develop` and `tc/pr-8369`, or analyze again after merge-base run 47364552499 completes.
4. Fix the `test_sql` shard 01 JUnit/summary_info mismatch in CI infrastructure.
5. `Check TC PRs`: close the empty TC PRs (#3991, #4700) at the merge handoff.

## Evidence files

- Head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8369/1c88c9da614efc872aef03eac48c43f8a2e58639/providers/github-actions/runs/47334694146/attempts/1/` (`test_medium/summary.json`, `test_shell/summary.json`, `test_sql_by_cci/summary.json`, `test_sql_by_cci/failures/sql_13_issues_26_2h_cases_cbrd_28239_sql-0336b20995/`, `test_sql/raw/collect/failed.list`, `test_sql/raw/shards/01/summary_info`, `test_sql/raw/shards/03/`)
- Head observation: `.../pr-8369/1c88c9da614efc872aef03eac48c43f8a2e58639/observations/20261204T200302.744009551Z-2849499-0`
- Baseline observation: `.../commits/a76b0c0f689b3148eb70d63901817872bfbdd3ce/observations/20261204T200451.642947870Z-2864557-0`
- Chronicle execution: 247718 (this sql failure)
