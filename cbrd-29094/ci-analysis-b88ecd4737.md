# CI analysis: PR #9305 at `b88ecd4737` (warning report)

**This snapshot does not support a regression or root-cause conclusion.** The `report_mode.py` gate gives `warning` (`regression_conclusions_allowed: false`). The cause is `test_sql`. GitHub reports it as SUCCESS, but the collector could not validate it (known CTP JUnit defect, CUBRIDQA-1693). Also, the exact merge base has no CI evidence. The two red suites (`test_shell`, `test_sql_by_cci`) have validated summaries. This report labels their failures only with known-issue registry matches and cross-PR history. It does not claim root causes.

## Summary

- **Scope:** PR [CUBRID/cubrid#9305](https://github.com/CUBRID/cubrid/pull/9305) (CBRD-29094), head `b88ecd4737945afbd3b23f0eeaced6abb90e851a`. gha-ci run [50017588249](https://github.com/CUBRID/cubrid/actions/runs/50017588249), attempt 1 (`issue_comment`, created 2026-12-17T09:10:25Z). Requested by cubrid-ci-watch request 286. Suites: `test_medium`, `test_sql`, `test_shell`, `test_sql_by_cci`.
- **Result:** 58 testcase failures, 0 errors. The failures are 1 in `test_shell` and 57 in `test_sql_by_cci`. `test_medium` passes (975/975). `test_sql` is SUCCESS on GitHub, but the collector did not validate it.
- **Classification:** `known_ci_issue`. No failure has a relation to the PR's changed files (allocation-error helpers, file tracker, backup, `util_cs.c`, unit tests).
  - `test_shell`: `shell/_06_issues/_26_2h/cbrd_27923/cases/cbrd_27923.sh` check 2. A `cubrid-tcr` signature (`cbrd-27923-2-double-default`), a `suspected` link to CBRD-27923, and a note record a stale answer on `develop`. The fix is TC PR [cubrid-testcases-private-ex#5871](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5871) (Draft, OPEN). There is no `known` rule. Chronicle has 186 FAIL occurrences across many PRs and 22 `develop` dispatch runs, all with the same diff line.
  - `test_sql_by_cci`: `cubrid-tcr` gives `known_job` (rule `sql-by-cci-every-branch-20270108`, expires 2027-01-08) for all 57 cases. The same 57 cases fail on PRs #9314, #9316, #8848 (all tested on the same `develop` base `3d41155f12`) and on #9311 and #9275 (base `a121b471cc`). All 57 `diff.txt` files are byte-identical to PR #9314's.
- **Rerun:** not recommended; `auto_rerun: false`. `cbrd_27923` fails deterministically, and `/run rerun` keeps the source run's TC commit, so it fails again. Neither red suite is covered by a `known` rule.
- **Next action:** merge TC PR cubrid-testcases-private-ex#5871 (the `cbrd_27923` answer fix). Then post a new `/run` (not `/run rerun`). The `test_sql_by_cci` failures are a pre-existing all-branch job issue. They need separate follow-up and are not this PR's to fix. To get a validated `test_sql` record, cubrid-testtools#793 (CUBRIDQA-1693) must merge.

## CI snapshot

Status was fetched at 2026-12-17T10:31Z. The PR is open, Draft, `REVIEW_REQUIRED`, `MERGEABLE`, and targets `develop`.

| Suite | GitHub status | Collector state | Summary | Counts (planned/passed/failed/errors/skipped) |
|---|---|---|---|---|
| test_medium | SUCCESS | completed | validated | 975 / 975 / 0 / 0 / 0 |
| test_sql | SUCCESS | `collection_failed` | absent | not validated (see diagnostics) |
| test_shell | FAILURE | completed | validated | 3950 / 3919 / 1 / 0 / 30 |
| test_sql_by_cci | FAILURE | completed | validated | 18237 / 18180 / 57 / 0 / 0 |

`gha-ci: build (debug)` and `build (release)` are SUCCESS. All statuses report run 50017588249 and are pinned to the head SHA.

## Evidence scope

- **Collector:** `cubrid-ci 0.2.0 (0ccbb00bee57, release)`. `collect` exit `4`. `verify` exit `3`. Assessment: identity `established`, observation `incomplete`, manifest `validated`, requested summaries `partial`, baseline `unavailable`. `report_mode.py`: `warning`, `comparison_scope: none`.
- **Evidence directory:** `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9305/b88ecd4737945afbd3b23f0eeaced6abb90e851a`. Observation `observations/20261217T103200.348316922Z-282921-0`.
- **Tested merge (Engine):** `95105d5264a3b883c02958bbd1041473ddc90677` = head `b88ecd4737` + base `3d41155f12ea968a2e2ff547ff21ad1d1be7dd56`.
- **Testcases:**
  - `cubrid-testcases` `tc/pr-9305` merge `da3769cc73` (head `097607a06c` + base `fdb2eccda0`), for sql, medium, and sql_by_cci.
  - `cubrid-testcases-private-ex` `tc/pr-9305` merge `02202d1ef4` (head `f802dea492` + base `918bf363ba`), for shell.
- **CTP:** `cubrid-testtools` `develop` `01c8d8f613`.
- **Acquisition ledger:** all shards retained (medium 1, shell 50, sql 10, sql_by_cci 10). Binary budget: 0 of 536870912 bytes used. No binary limits apply.

### Structured diagnostics

| Scope | Kind | Diagnostic |
|---|---|---|
| test_sql | integrity (`identity_or_integrity`) | `shard 01 JUnit omits 17 testcases that summary_info reports (summary_info 3560/0/0, JUnit 3543/0/0)`. All 17 are under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (cbrd-27500, -27556, -27584, -27633, -27634, -27927). |

This matches the documented CTP defect [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693): CTP leaves nested SQL categories out of its JUnit XML. The fix is [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793), which is still OPEN, and CTP `01c8d8f613` does not contain it. `summary_info` reports 0 failures for shard 01, but this report makes no validated `test_sql` verdict.

## Failure inventory

Head failures: 58. Baseline classification: all 58 are `uncomparable`, because the merge base has no CI evidence. Shared: 0. Additional: 0. Base-only: 0.

| Suite | Testcase | Result | Observed signature | `cubrid-tcr` | Category | PR relation | Confidence |
|---|---|---|---|---|---|---|---|
| test_shell | `shell/_06_issues/_26_2h/cbrd_27923/cases/cbrd_27923.sh` (shard 12) | failure | `cbrd_27923-2 : NOK`, `T15 DDL ... [d2] DOUBLE DEFAULT`: answer `1.0045050792914371e+10`, actual `1.0045050792914373e+10` | `no_match` (no rule); signature `cbrd-27923-2-double-default`, link CBRD-27923 `suspected`, note 697 | stale TC answer on develop | unlikely | high |
| test_sql_by_cci | 57 cases (list below) | failure | CCI output differs from the answer for multibyte, BINARY, EUC-KR, and timezone values (for example `문자열` is printed as `������`) | `known_job`, rule `sql-by-cci-every-branch-20270108` | known noisy job, every branch | unlikely | high |

`test_sql_by_cci` failures by directory (shard 06: 54, shard 03: 2, shard 08: 1):

| Count | Directory under `sql/` |
|---|---|
| 35 | `_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases` |
| 9 | `_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/` (`_01_date_format` 4, `_04_time_format` 5; ko_KR EUC-KR formats) |
| 6 | `_27_banana_qa/issue_16066_BINARY_charset/_01_Comparison_Expression/cases` |
| 1 each | `_13_issues/_15_2h` (`bug_bts_17953.sql`), `_13_issues/_16_2h` (`cbrd_20576.sql`), `_24_aprium_qa/_01_i18n/issue_9406_somefixes_n_optimizations` (`_02_string_literal_01.sql`), `_26_features_920/issue_10161_partition_collate` (`dev_hash_part_7.sql`), `_26_features_920/issue_10938_zone` (`002_euckr.sql`), `_27_banana_qa/issue_12367_comment` (`comment_on_table_column_01.sql`), `_30_banana_pie_qa/issue_20158_string_compression` (`20158_i18n.sql`) |

## Failure groups

The `warning` gate permits no root-cause conclusion. Each group below separates observations from inferences.

### Group A: `cbrd_27923.sh` check 2, DOUBLE default text in CDC DDL

**Observed.**
- The answer expects `1.0045050792914371e+10` and the CDC log has `1.0045050792914373e+10`. The other T-lines match.
- The exact TC source is established. The tested TC merge `02202d1ef4` is not in the local repository. Its parents `f802dea492` and `918bf363ba` hold the same blobs for `cbrd_27923.answer` (`d485577a`), `.sh` (`b95e1c93`), and `.c` (`0da405ac`), so the tested blob is that blob.
- The PR does not change this TC.
- Chronicle has 186 FAIL and 5 PASS occurrences. The FAIL occurrences run from 2026-12-16T04:41Z to the current run, on many PRs (for example #9283, #9282, #9278, #9297, #9292, #9288) and on 22 `develop` `workflow_dispatch` runs with no PR association.
- The retained evidence of occurrences 423692 (PR #9297), 409186 (PR #9247), and 414765 (develop dispatch run 49831921127) has the same diff line.
- PRs #9314, #9316, and #8848 were tested on the same base `3d41155f12` and fail this TC too.

**Inference.** The answer holds the d2 value from an engine without CBRD-28060 (#8525). `develop` now prints the exact value. This is the `cubrid-tcr` note 697 by vimkim. The failure is independent of this PR.

**Unknowns.**
- There is no exact merge-base CI record (`3d41155f12` has no gha-ci statuses).
- Some of the 5 PASS occurrences are on 2026-12-17 (PRs #9244 and #9247, run 49979219975/49979729229). This report did not check their tested bases or TC revisions.

**Falsifier.** A run of this TC on a `develop`-based engine without this PR that passes with the current answer `d485577a` would falsify the inference.

**Next action.** Review and merge cubrid-testcases-private-ex#5871. Then post a new `/run`. Do not use `/run rerun`.

### Group B: `test_sql_by_cci`, 57 charset and timezone output differences

**Observed.**
- `cubrid-tcr` gives `known_job` for all 57 cases. The rule's `not_covered` text says the job also fails on develop.
- The same 57-case set fails on PRs #9314, #9316, and #8848 (same base `3d41155f12`) and on #9311 and #9275 (base `a121b471cc`). No case fails only on #9305.
- All 57 `diff.txt` files are byte-identical to PR #9314 run 50012365955.

**Inference.** These failures are an existing all-branch `sql_by_cci` problem with multibyte, BINARY, and timezone output through CCI. They are independent of this PR. CBRD-28013 (Resolved) tracked 57 failures of this job on `feature/oos-merge`.

**Unknowns.**
- No exact merge-base record.
- Chronicle does not index `sql_by_cci` (`UNSUPPORTED_SUITE`).
- No open JIRA issue tracks the `develop` occurrence of this case set. The rule has no issue.

**Falsifier.** A run on another PR with the same base that does not fail one of these cases, or a symptom that differs from the identical diff bytes, would falsify the inference.

**Next action.** Do nothing for this PR. The rule expires 2027-01-08. Before then, the job owner must file a tracking issue or retire the rule.

## Baseline comparison

`cubrid-ci collect-base` resolved target `develop` `3d41155f12ea968a2e2ff547ff21ad1d1be7dd56` as the exact merge base (observed 2026-12-17T10:33:50Z). `collect-base` exited `3`. `verify` gives baseline `unavailable`: all four suites are `not_observed` on the merge base (`exact_commit_links`, no candidates). The observation directory is `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/3d41155f12ea968a2e2ff547ff21ad1d1be7dd56/observations/20261217T103604.114072400Z-369638-0`.

**There is no exact merge-base comparison.** The cross-PR comparison in this report (PRs #9314, #9316, #8848 with the same tested base `3d41155f12`) is historical context, not an exact baseline.

## Testcase history

- **`cubrid-tcc 0.3.0`:** `sync-data --run 50017588249 --suite test_shell --revisit-limit 0` returned 3950 observations and 0 sync failures (`unavailable_files: 61`). `history ... --suite test_shell` gives `SEEN_BEFORE`. The selected occurrence is 424791 (run 50017588249, shard 12, FAIL, engine `95105d5264`, `testcase_sha: null`). Earlier occurrences are listed in Group A.
- **`test_sql_by_cci`:** Chronicle does not support this suite, so there is no history. Retained `cubrid-ci` bundles of other PRs gave the comparison.
- **`cubrid-tc-health pr 9305 --no-fallback`** (cached snapshot, checked_at 2026-12-17T10:00:26Z):
  - `total_failures: 1`, `flaky: 1`, `all_pr_unrelated: true`, recommended action `FORCE_MERGE`.
  - It does not include `sql_by_cci`.
  - Its `flaky` label conflicts with the deterministic failure history (186/191 FAIL, identical diff). This report treats `cbrd_27923` as a deterministic stale answer, not as verified flaky.

## Known-issue and duplicate checks

| Check | Result |
|---|---|
| `cubrid-tcr 0.2.1 check --ci-attempt <suite> --record` | Exit `2`: `summary.json has schema_version 4; this cubrid-tcr reads 2, 3`. No batch check and no `--record` writes. |
| `cubrid-tcr check --case ... --engine 95105d5264 --tc-sha <suite tc sha> --stack-file message.txt` (fallback, 58 cases) | shell: `no_match`. sql_by_cci: 57 × `known_job` (`sql-by-cci-every-branch-20270108`). |
| `cubrid-tcr show cbrd_27923.sh --suite test_shell` | Signature `cbrd-27923-2-double-default`, link CBRD-27923 `suspected`, note 697 (refs cubrid-testcases-private-ex#5871). No rule. |
| `cubrid-jira-dup candidate-find --json` (`cbrd_27923`) | No exact duplicate. Nearest: CBRD-28882 (Resolved, DOUBLE/NUMERIC answer drift, other TCs), CBRD-28582 (December develop TC health EPIC). |
| `cubrid-jira-dup candidate-find --json` (`sql_by_cci`) | CBRD-28013 (Resolved, 57 `sql_by_cci` failures on feature/oos-merge) and CBRD-27314 (Resolved/Invalid, sql_by_cci answer re-baseline). There is no open issue for develop. |

**New-bug candidates:** none. Both groups are recorded in `cubrid-tcr` (a signature, link, note, and TC fix PR, or a job rule) and fail independently of this PR.

## TCR records

- **Writes:** none. The batch `--record` exited `2` (schema 4 not supported). The shell case already has a signature, link, and note that cover this analysis.
- **Proposed rule (not approved, dry run only):**

```text
cubrid-tcr rule add --id cbrd-27923-2-double-default-stale-answer \
  --signature cbrd-27923-2-double-default --issue CBRD-27923 \
  --not-covered "Only cbrd_27923-2 with d2 DOUBLE DEFAULT 1.0045050792914373e+10 vs answer 1.0045050792914371e+10. Other checks and other diff lines are not covered. Retire when cubrid-testcases-private-ex#5871 merges."
```

  Approval needs `--yes --approved-by <user>`. Alternatively, merge cubrid-testcases-private-ex#5871 and skip the rule.
- **Tool gap:** `cubrid-tcr` must read `cubrid-ci` summary schema v4 before batch checks can work again.

## Actions

1. **(P1)** Review and merge cubrid-testcases-private-ex#5871 (`cbrd_27923` answer). Then post a new `/run` for PR #9305. `/run rerun 50017588249` keeps TC commit `02202d1ef4` and fails `cbrd_27923` again.
2. **(P2)** Decide on the proposed `cubrid-tcr` rule for `cbrd-27923-2-double-default`.
3. **(P2)** `test_sql` stays unvalidated until cubrid-testtools#793 (CUBRIDQA-1693) merges. GitHub reports it SUCCESS.
4. **(P3, not this PR)** File a tracking issue for the all-branch `sql_by_cci` 57-case failure set before rule `sql-by-cci-every-branch-20270108` expires on 2027-01-08.
5. **(P3, tooling)** Update `cubrid-tcr` to read `cubrid-ci` summary schema v4.

## Evidence files

- Head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9305/b88ecd4737945afbd3b23f0eeaced6abb90e851a/` (run 50017588249, attempt 1).
- Status, collection, verification, baseline, `cubrid-tcr`, `cubrid-tcc`, `cubrid-tc-health`, and `cubrid-jira-dup` JSON, and the rule proposal: `~/.local/state/cubrid-pr-flow/runs/ci-analyze-9305-req286/` (disposable).
- Comparison bundles: `pr-9314/fdad85247a…/runs/50012365955`, `pr-9316/69c3d16b7d…/runs/50010844967`, `pr-8848/a02cc9a6ed…/runs/50006937153`, `pr-9311/1107f595d3…/runs/50005029645`, `pr-9275/bbc320accd…/runs/50002566468` under the same data root.
- Machine-readable summary: `~/.local/state/cubrid-pr-flow/runs/pr-9305-b88ecd4737-req-286-analysis-summary.json`.
- Earlier snapshot for head `dbb0e0042f` (merge conflict, request 278): [ci-analysis.md](ci-analysis.md).
