# CI analysis of PR #9461 at `51895fa33f` (warning report)

> **This snapshot supports no regression conclusion and no root-cause conclusion.**
> The evidence set is incomplete. `test_sql` has no validated summary, and the merge base has no CI run.
> The report mode is `warning`.

## Result

- `test_shell` is the only red suite. It has one failure in 4,022 cases: `hide_cubrid_replay.sh`, check 1.
- The testcase has flaky history with the same symptom on unrelated PRs. Two published builds failed and then passed in a rerun. [CUBRIDQA-1136](https://jira.cubrid.org/browse/CUBRIDQA-1136) (Open) tracks it.
- `cbrd_28802.sh`, the testcase that this PR must stabilize, passed in shard 17. One pass does not prove that the intermittent failure is gone.
- `test_medium` and `test_sql_by_cci` pass with validated evidence.
- GitHub reports `test_sql` as successful, but the collector could not validate its evidence.
- Do not rerun CI automatically. See [Actions](#actions).

## Identity

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#9461](https://github.com/CUBRID/cubrid/pull/9461), `[CBRD-29211] Clear the bytes of a heap record that no column writes` |
| Head | `51895fa33f775a6afd90a8bb3065075467810554` |
| Target tip and merge base | `5d86d4e3a3b9eae79ed458eca6377064eff3c9bb` (the same commit) |
| Tested engine | `68609af9af4de476c9c7a016014c2e0877c4490b`, a temporary merge of the head and `5d86d4e3a3` |
| Run | [51299903409](https://github.com/CUBRID/cubrid/actions/runs/51299903409), attempt 1, `cubrid-ci-watch` request 354 |
| Shell testcases | `e5f789e11d3c6639dead93c755883e9006e45201`, a merge of `df2d8febe2` (`tc/pr-9461`) and `4fc0e32a8e` |
| SQL and medium testcases | `1643fbfe2ed37db5048d091c3926b73d18d880ba`, a merge of `86afcc0915` (`tc/pr-9461`) and `bebd9d6213` |
| Test tools | `6c35bb21a7af4c588c1f6f913553e39ee1cb7ea3` (`develop`) |
| Collector | `cubrid-ci 0.2.0 (86a083ee9cb2, release)` |
| Observation | `20261223T114819.195457228Z-4061245-0`, outcome `incomplete` |

## Suite states

| Suite | CI status | Collection state | Summary | Planned | Passed | Failed | Errors | Skipped |
|---|---|---|---|---|---|---|---|---|
| `test_medium` | success | completed | validated | 975 | 975 | 0 | 0 | 0 |
| `test_shell` | failure | completed | validated | 4,022 | 3,991 | 1 | 0 | 30 |
| `test_sql` | success | collection_failed | absent | unknown | unknown | unknown | unknown | unknown |
| `test_sql_by_cci` | success | completed | validated | 18,302 | 18,302 | 0 | 0 | 0 |

`cubrid-ci collect` exited with 4 and `cubrid-ci verify` exited with 3.
`report_mode.py` returned `mode: warning`, `regression_conclusions_allowed: false` and `comparison_scope: none`.

## Acquisition ledger

| Suite | Shards | Note |
|---|---|---|
| `test_medium` | 1 retained | |
| `test_shell` | 50 retained | Shard 01 has the failure |
| `test_sql` | 10 retained | Raw files exist, but they give no suite verdict |
| `test_sql_by_cci` | 10 retained | |

The collection used 0 of 536,870,912 bytes of the binary budget.

**Diagnostic for `test_sql` (`integrity`, `identity_or_integrity`):** shard 01 JUnit omits 18 testcases that `summary_info` reports (3,543 against 3,561).
All 18 are below `sql/_05_plcsql/_01_testspec/_05_bug_fix/`.
This has the form of the known tool defect [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693). It is not a failure in this PR's CI.

## Validated evidence for the `test_shell` failure

| Item | Value |
|---|---|
| Testcase | `shell/_06_issues/_17_1h/cbrd_20759/hide_cubrid_replay/cases/hide_cubrid_replay.sh` |
| Shard and job | 01, job 158480272329, `optdebug` build |
| Failed check | 1 of 11. The other 10 checks are OK |
| Testcase source | Blob `0108901584`, equal in both parents of the tested testcase merge |
| Baseline classification | `uncomparable` (no baseline run) |
| PR relation | `unknown` under this report mode |

```text
hide_cubrid_replay-1 : NOK
diff test1.answer result.txt failed
*****                                 | test1
```

The testcase starts `cubrid_replay -p test1` and reads its arguments with `ps`. It expects `*****`, but the last sample showed the clear password.
`cubrid_replay` itself completed: 2 queries, 0 failed, 0.119669 s.

**Scope of the PR (observation).** The PR adds 8 lines to `heap_attrinfo_transform_columns_to_disk ()` in `src/storage/heap_file.c` and adds a unit test.
The password masking is in `get_args ()` in `src/broker/broker_log_replay.c`, which the PR does not change. This does not prove that the PR has no effect on timing.

**Hypothesis (inference, medium confidence).** This is a race in the testcase.

- `cubrid_replay` overwrites `-p` only when it parses its options. A comment in the testcase says the same.
- The testcase samples `ps` with a 0.05 s interval and keeps the last sample. If the only sample comes before the option parsing and the short process then exits, the clear password stays in the result.
- **Falsifier:** a `ps` sample, taken after `get_args ()` returns, that still shows the password.
- **Not measured:** the log does not record the time or number of the samples.

## Merge-base baseline

`cubrid-ci collect-base` exited with 3. All four suites are `not_observed` at `5d86d4e3a3`, so the baseline is `unavailable`.
The search covered all commit statuses and check runs of that exact commit. It did not scan all workflow runs.
The tested base is the same commit, and its separate collection gave the same result.
A missing baseline is not a baseline pass.

## History and registry context

This section is context. It does not change the report mode or the baseline classification.

- **`cubrid-tcc 0.3.0`:** `SEEN_BEFORE`. The index has 22 FAIL (including this one) and 3,642 PASS executions. Chronicle has no testcase revision for the recent executions.
- **Same symptom:** 11 other retained logs, from 2026-11-26 to 2026-12-23, show the same check 1 difference. Two more show a clear password at a different check (check 2 in run 48093271409, check 5 in run 51095211871).
- **Related, but not the same:** run 51281070028 failed check 1 with an empty result, so no `ps` sample was kept. The 6 failures in October, at checks 6, 7 and 8, also show an empty result. Run 51248134459 has no retained failure text.
- **Same build, different result:** the build of `35d3cc5d41` failed in run 51279598945 and passed in the rerun 51299200014. The build of `6c99e72873` failed in run 50513602123 and passed in the rerun 50521024860. The reruns had only 3 and 2 cases, so their load was different.
- **`cubrid-tcr 0.2.1`:** verdict `no_match`, because no rule covers this testcase.
- **`cubrid-tc-health` (cached snapshot, head matched):** `flaky: 1`, `likely_new: 0`, `all_pr_unrelated: true`.
- **`cubrid-jira-dup candidate-find`:** no open duplicate in CBRD. CBRD-20764 and CBRD-20759 (both Closed) are about the masking feature. CUBRIDQA-1136 already tracks this testcase, so the failure is not a new-bug candidate.
- **Index gap:** `cubrid-tcr` suggested a date-window sync from 2026-12-11 to 2026-12-23. It was not run.

## Unknowns

- The `test_sql` testcase counts and verdicts, apart from the GitHub success status.
- The behavior of `hide_cubrid_replay.sh` at the exact merge base.
- The time of the `ps` samples in the failed check.

## Actions

1. **Do not start a same-head rerun for this failure.** The standing CI policy sets automatic reruns to 0 per head, and `likely_new` is 0. No `/run rerun` disqualifier was found (`rerun_short=0`, `rerun_gone=0`, nothing held), so a person can still choose `/run rerun 51299903409`.
2. **Correct the testcase under CUBRIDQA-1136.** For example, do not let a sample from before the option parsing decide the result, or keep the process alive until a later sample.
3. **Decide on the rule proposal below.**
4. **For a full report,** get the CUBRIDQA-1693 correction into the CI test tools and get a CI run at `5d86d4e3a3`. Then collect again.

## Registry records

- Signature `hide-cubrid-replay-1-password-visible` added (text `hide_cubrid_replay-1 : NOK`), and this occurrence recorded with it.
- `cubrid-tcr note` added for this run.
- No new link was necessary. CUBRIDQA-1136 already has the relation `tracks`.
- **Proposed rule, not approved and not written:** `cubridqa-1136-hide-cubrid-replay-1`, for the signature above, issue CUBRIDQA-1136. It does not cover other checks, several failed checks in one run, a `cubrid_replay` error or crash, or a value other than the clear password.

## Evidence files

Root: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/`

- Head: `pr-9461/51895fa33f775a6afd90a8bb3065075467810554/manifest.json` and `observations/20261223T114819.195457228Z-4061245-0/result.json`
- Failure: `providers/github-actions/runs/51299903409/attempts/1/test_shell/failures/shell_06_issues_17_1h_cbrd_20759_hide_cubrid_replay_cases_hide_cubrid_replay_sh-28fe0a99ca/` below the head directory
- Merge base: `commits/5d86d4e3a3b9eae79ed458eca6377064eff3c9bb/observations/20261223T115201.934200149Z-4075720-0/result.json`
- Tested base: `commits/5d86d4e3a3b9eae79ed458eca6377064eff3c9bb/observations/20261223T114908.909665003Z-4075722-0/result.json`
- Chronicle executions: 483467 (this failure), 481494 and 479872 (`35d3cc5d41`), 445935 and 446269 (`6c99e72873`)
