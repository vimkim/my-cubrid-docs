# CI analysis (warning report): CUBRID/cubrid#8958 at 9e26fa7f27

> **Warning:** `cubrid-ci verify` did not validate `test_sql` (`collection_failed`, integrity error). Thus `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`). The exact merge-base baseline is `unavailable`: the merge-base run 47364558117 is still `queued`/`running`. This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files.

**Result:** Two testcases fail. Both also fail on many unrelated develop-based PRs. The PR changes only `src/storage/oos_file.cpp` and one OOS unit test.

- `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` fails in `test_sql_by_cci` (validated) and in `test_sql` (*raw*). The `show trace` plan shape differs from the answer. This is the same answer drift as on 34 other PRs (43 FAIL / 2 PASS since 2026-12-04). No JIRA issue tracks it. New-bug candidate (testcase answer vs develop engine), unlikely to be related to this PR.
- `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` fails in `test_shell` (validated), at step 6. During the S1 stability window, one busy session moves from connection worker 1 to worker 4. The same S1 shape occurs on at least 8 other unrelated PRs. The testcase is intermittent (128 FAIL / 110 PASS on 74 PRs). CBRD-28580 (Resolved) covers only the S2 precondition shape; no issue covers S1. New-bug candidate (flaky testcase), unlikely to be related to this PR.

**Next action:** Triage both testcases under the December CI TC health EPIC (CBRD-28582): file `[TC][seems-broken]` for `cbrd_28239.sql` and `[TC][flaky]` for the `cbrd_28270.sh` S1 step. Run CI again after the `cbrd_28239` fix reaches `develop` and `tc/pr-8958`, or analyze again after the merge-base run 47364558117 completes. Do not rerun automatically: `cbrd_28239` fails on almost every develop-based head, has no `known` rule, and the `test_sql` evidence is not validated.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8958](https://github.com/CUBRID/cubrid/pull/8958) draft, `[CBRD-28036] Check interrupts while waiting for OOS growth lock`, head `9e26fa7f27950b569a692274cec58ea34ac42a7f`, base `develop` |
| Changed files | `src/storage/oos_file.cpp` (+76/-16), `unit_tests/oos/test_oos_growth_sweep.cpp` (+142/-0); 1 commit ahead of merge base `64f49d2054` (GitHub compare) |
| Run | [47331733525](https://github.com/CUBRID/cubrid/actions/runs/47331733525) attempt 1 (event `issue_comment`, 2026-12-04T12:10Z, `completed`/`failure`); cubrid-ci-watch request 197 |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)` (installed in `~/.cargo/bin`, which is not on the default agent `PATH`); `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`, identity `established`; collected 2026-12-04T19:11:53Z |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8958/9e26fa7f27950b569a692274cec58ea34ac42a7f/observations/20261204T191146.591449318Z-1805650-0` |
| Testcases | `tc/pr-8958`: cubrid-testcases `62e0fb922f` (medium, sql, sql_by_cci), cubrid-testcases-private-ex `60600fb0f8` (shell); both failing testcases exist locally at those SHAs |
| Builds | debug `9e26fa7f27` (medium, shell, sql); release `9e26fa7f27` (sql_by_cci) |
| Baseline | target `develop` `a76b0c0f68`, merge base `64f49d2054` (observed 2026-12-04T19:12:33Z); `collect-base` exit 3, `verify` exit 3, all four suites `running` in run [47364558117](https://github.com/CUBRID/cubrid/actions/runs/47364558117) (`gh run view`: `queued`): `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | FAILURE | validated | 3792 tests, 3761 passed, 1 failure, 0 errors, 30 skipped |
| `test_sql` | FAILURE | **collection_failed** | *raw* `collect/failed.list`: 1 case (shard 03); job `shard sql 03` failure, shards 00–02 and 04–09 success; `sql / collect` failure; *raw* shard 03 `summary_info`: 2990 total, 1 fail |
| `test_sql_by_cci` (opt-in; the PR reports it) | FAILURE | validated | 17995 tests, 17994 passed, 1 failure, 0 errors |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | TC merge gate (run [47331541793](https://github.com/CUBRID/cubrid/actions/runs/47331541793/job/145036148884)): `TC Merge Gate FAILED — TC changes are not on TC develop yet`. This is separate from the regression suites. Finalize it at the merge handoff. |

Acquisition ledger: all shards of all four suites are `retained`. The `test_sql` failure is in validation, not in acquisition. Binary budget: 0 of 536870912 bytes consumed; no binary artifacts were needed.

`test_sql` diagnostic (`integrity`, `identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (`cbrd-27500`, `27556`, `27584`, `27633`, `27634`, `27742`, `27927`). The retained `raw/shards/01/summary_info` header says `total:3543`, but it has 3562 `ok` lines. Job `shard sql 01` succeeded. The same shard 01 mismatch occurred in the PR #8955 and #8956 analyses. It is a CI result-recording problem, not a failure of this PR. The 19 cases have no validated verdict.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | 3× `show trace`: answer `SCAN (temp) > HASHJOIN > RUNTIME FILTER, BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` (`cubrid-tcr` signature `trace-hashjoin-vs-hash-probe`) | uncomparable (develop has no baseline for this suite) | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* `failed.list`, `summary_info` `fail:1`; *raw* JUnit contains 3 `SCAN (hash_probe` lines) | same as the CCI row | uncomparable | new-bug candidate | unlikely | high |
| `test_shell` (shard 35) | `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | failure | `cbrd_28270-6 : NOK s1: busy sessions per worker changed from 11 10 10 10 ... 30 s: 10 10 10 11` (steps 1–5 and 7–19 OK); new `cubrid-tcr` signature `cbrd28270-s1-busy-sessions-per-worker-changed` | uncomparable (no baseline) | new-bug candidate (flaky testcase) | unlikely | medium-high |

Reconciliation: validated head failures 2 (shell 1, sql_by_cci 1), errors 0; *raw* test_sql failures 1. Shared with base 0, additional on head 0, uncomparable 2 (+1 raw), base-only 0, because there is no baseline.

## Analysis by cause

### A. `cbrd_28239.sql`: `show trace` plan shape differs from the answer (new-bug candidate)

- **Observed:** `test_sql_by_cci` compares with `answers/cbrd_28239.answer` (no `.answer_cci` exists at `62e0fb922f`). Each of the three `show trace` statements expects a `HASHJOIN` with `BUILD`/`PROBE` under a temp scan. The actual trace has `SCAN (hash_probe: #?)` and `SUBQUERY (uncorrelated) > HASH BUILD #?`. The testcase was added by cubrid-testcases `2d18e802e` (#4673, CBRD-28239, 2026-12-04 07:13Z, for engine PR #8911). The case and answer blobs at `62e0fb922f` (`95b248f8`, `fea5351a`) equal the local `origin/develop` ref (`8cb80a604`, fetched 2026-12-04 10:43Z), so `tc/pr-8958` carries the develop version of this testcase.
- **Observed (history):** `cubrid-tcc 0.3.0` `history ... --suite test_sql` returns `SEEN_BEFORE`, 45 occurrences: 43 FAIL / 2 PASS, all on 2026-12-04 (first failure 07:31:56Z), on 34 PRs, each with a different engine SHA. The selected occurrence is id 247150: run 47331733525, shard 03, FAIL, engine `9e26fa7f27`, testcase `62e0fb922f`, which matches the pinned revisions. The only 2 passes are engine PR #8911 runs 47280078480 and 47282772480, on engine `ac281f1009`.
- **Observed (registry):** `cubrid-tcr 0.2.1` `check --ci-attempt ... test_sql_by_cci --record`: `known_job` (rule `sql-by-cci-every-branch-20270108`, no tracking issue; its `not_covered` text does not describe this symptom). `check --job "shard sql 03" --engine 9e26fa7f27`: `no_match`. Signature `trace-hashjoin-vs-hash-probe` and notes 92, 94, and 95 already describe this drift. There are no links and no rules. `cubrid-jira-dup candidate-find --json` (index synced 2026-12-04T19:16:39Z, 8630 issues) found no matching issue. The closest are CBRD-26719, CBRD-28112, CBRD-28634, CBRD-27598, which are about hash join behavior, not this answer. `cubrid-tc-health pr 8958` (cached snapshot) classifies it as `untriaged_repeated` with no tracking issues.
- **Inference:** The #4673 answer does not match the trace format of the current develop engine. Note 94 suspects a semantic merge conflict with one of the 23 develop commits missing from the #8911 test engine `ac281f1009`. This PR changes only the OOS growth-lock wait in `oos_file.cpp`. It does not touch the optimizer, hash join, or trace output.
- **Unknown:** Whether the answer or the engine is wrong, and which commit made the difference (not bisected). No exact merge-base result exists yet.
- **Falsifier:** The case passes on `develop` `64f49d2054` with testcase `62e0fb922f`, or passes on a rerun of this head.
- **Action:** File a `[TC][seems-broken]` JIRA issue under CBRD-28582 and fix the answer or the engine (owner of cubrid-testcases #4673 / CBRD-28239). Approve or reject the proposed rule below.

### B. `cbrd_28270.sh` step 6: S1 busy-session distribution changes during the stability window (flaky testcase candidate)

- **Observed:** In S1, 41 csql sessions attach with 4 connection workers. Steps 1–5 are OK (the busy sessions attach evenly, 11 10 10 10). Step 6 is NOK: from 30 s to 60 s, the distribution is 10 10 10 11 (one busy session moved from worker 1 to worker 4). Steps 7–19 are OK, including all S2 checks (busy sessions start uneven and end even after 109 s). Run time 249.7 s. The testcase source is `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` at `60600fb0f8` (blob `1ddd9914`, equal to the local `origin/develop` ref `c63986208`).
- **Observed (history):** `cubrid-tcc 0.3.0` (run 47331733525 `test_shell` synced with `--revisit-limit 0`) returns `SEEN_BEFORE`, 238 occurrences: 128 FAIL / 110 PASS on 74 PRs, first failure 2026-12-02T15:32:37Z, last pass 2026-12-04T18:25:29Z; 17 FAILs have no PR association. The selected occurrence is id 247192: run 47331733525, shard 35, FAIL, engine `9e26fa7f27`, testcase `60600fb0f8`. In the retained JUnit of the 30 most recent other failures, 9 have this S1 step 6 shape and 21 have S2 shapes (step 10). The S1 shape occurs on unrelated PRs 8052, 8868, 8886, 8894, 8568, 8910, 8915, 8928 (for example executions 247252, 245686, 242406), each time with one session moved between workers.
- **Observed (registry):** `cubrid-tcr check --ci-attempt ... test_shell --record`: `no_match` (`no_single_match`, no candidates). The only signature was `cbrd28270-s2-precondition-never-uneven` (S2), tracked by CBRD-28580 (Resolved). `cubrid-tc-health pr 8958` (cached snapshot) lists the testcase as `known_blocker` through rule `cbrd-28580-cbrd28270-s2-never-uneven`, but that rule matches only the S2 text, not this S1 failure. `cubrid-jira-dup candidate-find --json` found no issue for the S1 shape (candidates CBRD-28580, CBRD-28582, CBRD-28270, CBRD-28288 are about S2 or the original feature).
- **Inference:** The S1 check is timing-sensitive: the connection-worker rebalancing in develop can move one busy session within the 60 s window. This PR does not change the connection workers or the network layer.
- **Unknown:** Whether the rebalance is correct engine behavior (testcase too strict) or an engine defect. No same-engine FAIL/PASS pair exists for this S1 shape.
- **Falsifier:** The S1 step 6 failure does not occur on `develop` and on other PRs with the same testcase revision, or a rerun of this head fails at step 6 again with a deterministic pattern.
- **Action:** File a `[TC][flaky]` Sub-task under CBRD-28582 for the S1 step 6 shape (owner of CBRD-28270/CBRD-28580). Approve or reject the proposed rule below.

### C. `test_sql` shard 01 JUnit/summary_info mismatch (CI recording problem)

- **Observed:** See the diagnostic under [Suites](#suites). The 19 cases have `ok` lines in `summary_info`, and job `shard sql 01` succeeded.
- **Inference:** The CI result writer drops nested PL/CSQL `_05_bug_fix/cbrd-*/cases` cases from the JUnit file and the shard total. The PR does not touch PL/CSQL or the CI harness.
- **Falsifier:** The mismatch is absent on runs of other PRs with the same testcase revision.
- **Action:** CI infrastructure fix (outside this PR). Until then, `cubrid-ci` cannot validate `test_sql`, and every PR analysis stays a warning report.

## Baseline comparison

`collect-base` resolved target `develop` `a76b0c0f689b3148eb70d63901817872bfbdd3ce` and merge base `64f49d205457b91858c125c99513f1e372ef15ef` (observed 2026-12-04T19:12:33Z). Discovery used all exact-commit statuses and check runs, without a repository-wide scan. The collector observed every suite of run 47364558117 as `running`, without a validated summary (`gh run view`: `queued`, event `workflow_dispatch`). `baseline: unavailable`. No head failure is classified as shared or additional. `test_sql_by_cci` has no develop baseline by design. Baseline observation: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/64f49d205457b91858c125c99513f1e372ef15ef/observations/20261204T191340.510059132Z-1826232-0`.

## Testcase history scope

`cubrid-tcc 0.3.0`. Run 47331733525 was synced for `test_shell` (1 snapshot, 77 observations) and `test_sql` (0 new snapshots; shard 03 was already indexed as occurrence 247150). `cubrid-tcr` gives the sync hint `--missing --since 2026-11-20T22:36:58Z --until 2026-11-25T01:56:09Z --suite shell`; it was not run. Both testcases first failed after that window (2026-12-02 and 2026-12-04), so the gap does not change the counts above. History for `test_sql_by_cci` is not available (no Chronicle suite). History does not establish identical root causes or exempt the PR from CI requirements.

## Registry writes and proposals

Writes done (actor `claude-cubrid-ci-analyze`; then `cubrid-tc-health refresh --wait`, completed, generated 2026-12-04T19:17:38Z):

- `cubrid-tcr signature add` `cbrd28270-s1-busy-sessions-per-worker-changed` on `cbrd_28270.sh` (`shell`), text `s1: busy sessions per worker changed from`. Then `check --ci-attempt ... test_shell --record`: `record.result: added`, verdict `no_match`.
- `cubrid-tcr note` on `cbrd_28270.sh` (`shell`): this occurrence, the S1 shape on other PRs, the S1/S2 split, and the missing issue.
- `cubrid-tcr note` on `cbrd_28239.sql` (`sql`): this occurrence, the changed files, the Chronicle counts, and the repeated `cubrid-jira-dup` miss.
- `cubrid-tcr check --ci-attempt ... test_sql_by_cci --record`: `known_job`; no signature attached (the signature exists only for suite `sql`).

Proposed rules (not added; each needs a JIRA issue, then user approval through `cubrid-tcr rule add` without `--yes` first):

- `cbrd_28239.sql` (`test_sql`), signature `trace-hashjoin-vs-hash-probe`: `known` after a JIRA issue is filed. Same proposal as in the PR #8903, #8954, #8955, and #8956 analyses.
- `cbrd_28270.sh` (`test_shell`), signature `cbrd28270-s1-busy-sessions-per-worker-changed`: `known` after a `[TC][flaky]` issue is filed.

## Actions

1. File a `[TC][seems-broken]` issue for `cbrd_28239.sql` and fix the answer or the engine.
2. File a `[TC][flaky]` issue for the `cbrd_28270.sh` S1 step 6 shape.
3. Decide on the two proposed `cubrid-tcr` rules.
4. Run CI again after the `cbrd_28239` fix reaches `develop` and `tc/pr-8958`, or analyze again after merge-base run 47364558117 completes.
5. Fix the `test_sql` shard 01 JUnit/summary_info mismatch in CI infrastructure (repeats on many PRs).
6. `Check TC PRs`: finalize the TC PR at the merge handoff.

## Evidence files

- Head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8958/9e26fa7f27950b569a692274cec58ea34ac42a7f/providers/github-actions/runs/47331733525/attempts/1/` (`test_shell/summary.json`, `test_shell/failures/shell_40_guava_cbrd_28270_cases_cbrd_28270_sh-48a72d8e6e/`, `test_sql_by_cci/summary.json`, `test_sql_by_cci/failures/sql_13_issues_26_2h_cases_cbrd_28239_sql-0336b20995/`, `test_sql/raw/collect/failed.list`, `test_sql/raw/shards/01/summary_info`, `test_sql/raw/shards/03/`, `test_sql/raw/plan/split.meta`)
- Head observation: `.../pr-8958/9e26fa7f27950b569a692274cec58ea34ac42a7f/observations/20261204T191146.591449318Z-1805650-0`
- Baseline observation: `.../commits/64f49d205457b91858c125c99513f1e372ef15ef/observations/20261204T191340.510059132Z-1826232-0`
- Chronicle executions: 247192 (this shell failure), 247150 (this sql failure), 247252, 245686, 242406 (S1 shape on other PRs)
