# CI analysis: PR #9299 at `4978968369` (warning report)

Last modified: 2026-12-17 (Asia/Seoul).

> **Warning: incomplete evidence.** The `cubrid-ci` collector did not
> validate any suite for this head. This snapshot does not support a
> regression or root-cause conclusion. The failure inventory and history
> below come from separately labeled supplementary sources: GitHub Actions
> job logs, Chronicle (`cubrid-tcc`), `cubrid-tcr`, and `cubrid-tc-health`.
> They are context only. They do not replace a validated head bundle or a
> validated merge-base baseline.

## Result

- **Classification:** `incomplete_evidence`. `report_mode.py` returned
  `{"mode":"warning","regression_conclusions_allowed":false,"comparison_scope":"none"}`.
- **Collector state:** `cubrid-ci collect` exited `4`. All four requested
  suites are `collection_failed` with
  `malformed evidence: split.meta is missing tc_sha`. This is the open
  workflow failure `failure-tracker #101`. CUBRID/cubrid#9144
  (`b018845236`, 2026-12-15) removed `tc_sha`/`tc_branch` from
  `split.meta` and moved the testcase revisions to `plan/checkout`.
  `cubrid-ci 0.2.0` does not read that format yet.
- **Baseline:** `unavailable`. The merge base `20414a2d09` has no gha-ci
  run (`collect-base` exit `3`, all suites `not_observed`).
- **Supplementary inventory (not validated):** `test_medium`, `test_sql`,
  and both builds are green. `test_shell` has 2 NOK cases and
  `test_sql_by_cci` (optional, release build through CCI) has 57 NOK
  cases. The supplementary evidence links every one of them to a known
  issue that exists without this PR. No supplementary evidence points to
  this PR's change (`src/storage/oos_file.{cpp,hpp}`,
  `unit_tests/oos/test_oos_growth_sweep.cpp`). The PR's own shell TC
  `cbrd_27872.sh` is PASS (Chronicle, shard 13).
- **Rerun:** not recommended. `cbrd_27923-2` fails every time until
  cubrid-testcases-private-ex#5871 (Draft, open) merges, and `/run rerun`
  keeps the source run's testcase commit.
- **Highest-priority next action:** fix `cubrid-ci` for the
  `plan/checkout` format (failure-tracker #101), then collect this head
  again for a full report. For the shell red, merge
  cubrid-testcases-private-ex#5871 and post a new `/run`, or use the
  force-merge path.

## CI snapshot

Run [49980242877](https://github.com/CUBRID/cubrid/actions/runs/49980242877)
attempt 1. Event `issue_comment`, workflow SHA `ca98c9122e`, created
2026-12-17T05:01:21Z, completed 2026-12-17T06:31:31Z, conclusion `failure`.
The tested engine is `14d5b5ab65f838e390cef0222f6cf725aa2a497d`, a
temporary merge of the PR head with develop (Chronicle `engine_sha`).

| Suite | Status at head | Collector state | Supplementary verdict (job logs, Chronicle) |
|---|---|---|---|
| `test_medium` | SUCCESS | `collection_failed` | shard 00 success |
| `test_sql` | SUCCESS | `collection_failed` | 10/10 shards success |
| `test_shell` | FAILURE | `collection_failed` | 48/50 shards success; shard 01 and 41 failure, 1 NOK each (3945 cases) |
| `test_sql_by_cci` | FAILURE | `collection_failed` | 7/10 shards success; shard 03 (2 NOK), 06 (54 NOK), 08 (1 NOK) |

Other checks at the head: build (debug/release), Check TC PRs, code-style,
cppcheck, license, memory-monitor-check, pr-style, and Greptile are SUCCESS.

## Evidence scope

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#9299](https://github.com/CUBRID/cubrid/pull/9299), Draft, `[CBRD-27872] Bound the OOS empty-page check after a restart` |
| Pinned head | `49789683692bf12d783ee7b4d977bc3e102f51a2` |
| Merge base / develop tip at observation | `20414a2d097b48f6e5f44f6f626d7a140330d702` (equal) |
| Collection | started 2026-12-17T07:08 UTC; observation `20261217T070804.862045495Z-1482092-0`, outcome `incomplete` |
| Collector | `cubrid-ci 0.2.0 (2e30adb921cc, release)`, `verify` available |
| Evidence directory | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9299/4978968369…/` |
| Verify assessment | identity `established`, observation `incomplete`, manifest `validated`, requested summaries `none`, baseline `unavailable` |
| Testcase revisions (job log `[checkout]` lines) | cubrid-testcases `tc/pr-9299 d38461a80d` + develop `18319b3342` → `a9dd17152f`; cubrid-testcases-private-ex `tc/pr-9299 88d560a534` + develop `8a08cfed3b` → `f97d8e04a4`; cubrid-testtools `01c8d8f613` |
| Supplementary API evidence | `~/.local/state/cubrid-pr-flow/runs/ci-analyze-9299-req269/` (`action-job-pages-attempt1.json`, `api-evidence/job-*.log`, `api-evidence-compare/`) |
| History tools | `cubrid-tcc 0.3.0`, `cubrid-tcr 0.2.1`, `cubrid-tc-health` (cached), `cubrid-jira-dup` |

Limitations:

- The collector validated no suite summary. The testcase verdicts below come
  from job logs and Chronicle JUnit XML, not from a `cubrid-ci` summary.
- No baseline run exists for `20414a2d09`, so no exact merge-base
  classification is possible. Every head failure is `uncomparable`.
- The merged testcase commit `f97d8e04a4` is not in the local
  cubrid-testcases-private-ex clone. Its two parents are. The TC PR side
  (`88d560a534`, PR #5909) changes only `cbrd_27872.sh`, and the develop
  side (`8a08cfed3b`) changes neither failing testcase. The tested content
  of the two failing shell testcases is therefore inferred from `88d560a534`.
- Chronicle records `testcase_sha: null` for these runs (same format change).

## Failure inventory (supplementary, not validated)

| # | Suite | Testcase | Observed signature | Baseline | Category | PR relation | Confidence |
|---|---|---|---|---|---|---|---|
| 1 | `test_shell` (shard 41) | `shell/_06_issues/_26_2h/cbrd_27923/cases/cbrd_27923.sh` | `cbrd_27923-2 : NOK`, `diff cbrd_27923.answer cdc.log failed`; diff marks the `T15 … CREATE TABLE [dba].[t17] ([d] DOUBLE DEFA…` line | uncomparable | stale answer (TC) | unlikely | high |
| 2 | `test_shell` (shard 01) | `shell/_39_fig_cake/cbrd_25282/check_option/cases/check_option.sh` | `check_option-62 : NOK fetchers and DDL (alter) on a class not unloaded yet: a hang, an error, or rows missing`; case time 873 s | uncomparable | flaky TC | unlikely | high |
| 3-59 | `test_sql_by_cci` (shards 03, 06, 08) | 57 `sql/` cases: 41 `issue_16066_BINARY_charset`, 9 `issue_5765_timezone_support` ko_KR euckr, and 7 others (`bug_bts_17953`, `cbrd_20576`, `_02_string_literal_01`, `dev_hash_part_7`, `002_euckr`, `comment_on_table_column_01`, `20158_i18n`) | `Test Result: NOK` against `.answer`/`.answer_cci` | no baseline (develop carries no sql_by_cci status) | develop-common CCI failure set | unlikely | high |

Counts: head failures 59 (shell 2, sql_by_cci 57). Shared with baseline 0,
additional on head 0, uncomparable 59, base-only 0. `test_medium` and
`test_sql` have 0 failures.

## Cause groups

### A. Collector cannot read the current gha-ci plan format

- **Observed:** `split.meta` in every suite has `sha=14d5b5ab…` and no
  `tc_sha`. `cubrid-ci` 0.2.0 requires `tc_sha` (`src/gha_evidence.rs`,
  `parse_split_meta`). The 06:38 UTC observation for the same request had
  the same result.
- **Inference:** every gha-ci run after CUBRID/cubrid#9144 gets this error.
  PR #9287 got it on 2026-12-16 too (failure-tracker #101).
- **Falsifier:** a run created after #9144 that `cubrid-ci 0.2.0` validates.
- **Next action:** fix #101 (read `plan/checkout`, accept the temporary
  merge commit as the tested engine). Then collect this head again.

### B. `cbrd_27923-2`: answer holds a DOUBLE value from before CBRD-28060

- **Observed:** `cubrid-tcr` signature `cbrd-27923-2-double-default` and
  note 697 (2026-12-16) describe this check. The answer at `88d560a534`
  line 54 has `[d2] DOUBLE DEFAULT 1.0045050792914371e+10`. The diff marks
  that line, but the JUnit text cuts it before the differing digits.
  Chronicle has 154 FAIL and 5 PASS for this testcase. The `cubrid-tcr`
  history window (150 FAIL) spans 97 PRs and 22 develop runs from
  2026-12-16T04:41Z (after the PR #9056 merge). The five latest FAILs (PRs #9292, #8842, #7343, #9246,
  #9238, 2026-12-17) show `cbrd_27923-2 : NOK`.
- **Inference:** the testcase answer is stale. The PR does not change
  CDC or DOUBLE printing.
- **Falsifier:** a check-2 diff on a line other than the t17.d2 DOUBLE
  default. Or a pass of this testcase on develop at the same testcase
  revision without #5871.
- **Next action:** merge cubrid-testcases-private-ex#5871 (Draft, open),
  then post a new `/run`. A `/run rerun` keeps the old testcase commit and
  fails again.
- **Issue:** CBRD-27923 (Handover). `cubrid-tcr` link `suspected`.
  `cubrid-tcr check` verdict: `no_match` (no rule).

### C. `check_option-62`: intermittent unloaddb fetcher plus ALTER failure

- **Observed:** Chronicle history `SEEN_BEFORE`: 62 FAIL and 3042 PASS
  since 2026-10-22, on 45 PRs and 9 develop runs. Retained XML for PRs
  #9256, #9191, and #8844 (2026-12-17) has the same
  `check_option-62 : NOK fetchers and DDL (alter) …` text.
- **Inference:** a flaky testcase, independent of this PR.
- **Falsifier:** a fail rate on this PR's head that stays above the
  history rate over repeated runs, or another check number failing.
- **Next action:** none for this PR. CBRD-28871 (Confirmed, `[TC][flaky]`)
  tracks the testcase.
- **Issue:** CBRD-28871, `cubrid-tcr` link `tracks`. `cubrid-tcr check`
  verdict before this analysis: `no_match` (no signature, no rule).

### D. `test_sql_by_cci`: the same 57 cases fail on unrelated PRs

- **Observed:** the 57 NOK paths from shards 03/06/08 are identical to the
  57 NOK paths of PR #9031 run 49964784433 (unrelated OOS read-buffer
  change, 2026-12-17), compared by `diff` of the sorted lists. `cubrid-tcr`
  job check: `known_job`, rule `sql-by-cci-every-branch-20270108` (no
  tracking issue, expires 2027-01-08). CBRD-28013 (Resolved) records a
  develop-common sql_by_cci failure set.
- **Inference:** develop-common CCI answer differences, not this PR.
- **Falsifier:** a NOK case that is not in the comparison run's list.
- **Next action:** none for this PR. `test_sql_by_cci` is optional.
- **History:** Chronicle does not collect `test_sql_by_cci`, so no
  per-case history is available.

## Baseline comparison

`cubrid-ci collect-base` resolved target `develop` at
`20414a2d097b48f6e5f44f6f626d7a140330d702`, merge base equal, observed
2026-12-17T07:09:02Z, mode `exact_commit_links`. It found no candidate run.
`cubrid-ci verify` reports `baseline: unavailable`. No exact merge-base
comparison is possible. Group D's comparison with PR #9031 is a
cross-PR comparison, not a baseline.

## Testcase history

- **Sync:** `cubrid-tcc sync-data --run 49980242877 --suite {test_shell,test_sql,test_medium} --revisit-limit 0`
  succeeded (0 new snapshots; the run was already indexed). Chronicle lists
  2 failures for the run, both in `shell`.
- **Selected occurrences:** execution 420412 (shard 41, `cbrd_27923.sh`)
  and 420372 (shard 01, `check_option.sh`). Engine `14d5b5ab65`, testcase
  SHA `null`.
- **Gaps:** `cubrid-tcr` history status `UNKNOWN`, freshness `FRESH`,
  window shortened to 60 days. It suggests
  `cubrid-tcc sync-data --since 2026-12-03T07:34:08Z --until 2026-12-17T06:59:37Z --suite shell --revisit-limit 0`,
  which this analysis did not run.
- Recurrence and matching text do not prove the same root cause.

## Duplicate check (`cubrid-jira-dup candidate-find --json`)

| Group | Top candidates | Result |
|---|---|---|
| B `cbrd_27923-2` | CBRD-28755, CBRD-29013, CBRD-28871, CBRD-28882 (Resolved) | Tracked by CBRD-27923 and TC PR #5871. No new issue needed. |
| C `check_option-62` | CBRD-28871 (rank 1, Confirmed) | Duplicate of CBRD-28871. |
| D `test_sql_by_cci` | CBRD-28013 (rank 1, Resolved), CBRD-27314 | Covered by the `known_job` rule and the CBRD-28013 record. |

New bug candidates: none.

## `cubrid-tcr` and `cubrid-tc-health` records

Writes performed:

- `cubrid-tcr signature add shell/_39_fig_cake/cbrd_25282/check_option/cases/check_option.sh --suite shell --id check-option-62-fetchers-ddl --text "check_option-62 : NOK fetchers and DDL (alter)"`.
  The `check --ci-attempt … --record` rerun was not possible, because no
  `cubrid-ci` suite directory exists.
- `cubrid-tc-health refresh --wait` timed out after 300 s (best-effort).

Proposed rules (dry run only, not approved):

- `cbrd-28871-check-option-62-flaky`: signature
  `check-option-62-fetchers-ddl`, issue CBRD-28871, not covered: any other
  check_option check NOK, a crash or core, or check 62 with a different
  message.
- `cbrd-27923-2-double-default-stale-answer`: signature
  `cbrd-27923-2-double-default`, issue CBRD-27923, not covered: other
  cbrd_27923 checks (for example 3-5, seen on PR #9246), or a check-2 diff
  on another line.

`cubrid-tc-health pr 9299 --no-fallback --json` (cached snapshot, not
exact-commit attribution): 2 failures, both `flaky`, `all_pr_unrelated:
true`, recommended action `FORCE_MERGE`.

## Actions

1. Fix `cubrid-ci` for the `plan/checkout` format (failure-tracker #101),
   then run `cubrid-ci-analyze` again for this head.
2. Merge cubrid-testcases-private-ex#5871, then post a new `/run` (not
   `/run rerun`) to clear `cbrd_27923-2`. Or follow the force-merge plan
   when the PR is ready.
3. Decide on the two proposed `cubrid-tcr` rules.
4. Optional: run the suggested Chronicle window sync for shell history.
