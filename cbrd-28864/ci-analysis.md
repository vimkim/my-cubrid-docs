# CI analysis of PR #9442 at `205ee22842` (warning report)

> **This snapshot supports no regression conclusion and no root-cause conclusion.**
> The evidence set is incomplete. `test_sql` has no validated summary, and the merge base has no CI run.
> The report mode is `warning`.

Analysis date: 2026-12-23 (Asia/Seoul).

## Result

- `test_shell` is the only red suite. It has one failure in 4,025 cases: `_06_partition_extend.sh`, check 1.
- Only `Avg_rec_len` differs from the answer (23 against 24). [CUBRIDQA-1821](https://jira.cubrid.org/browse/CUBRIDQA-1821) (Open) tracks this flaky check. The same symptom occurs on 9 other PRs and in one `develop` run.
- The testcase of this PR, `cbrd_28864.sh`, passed in shard 14. `cbrd_28251.sh`, an existing HA testcase, passed in shard 25.
- `test_medium` and `test_sql_by_cci` pass with validated evidence.
- GitHub reports `test_sql` as successful, but the collector could not validate its evidence.
- **Next action:** `tc/pr-9442` has a newer commit that this run did not test. One `/run rerun 51303160239` can cover that commit and the failed case. See [Actions](#actions).

## Identity

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#9442](https://github.com/CUBRID/cubrid/pull/9442) (Draft), `[CBRD-28864] Remove dead applier standby check and fix TO_BE_STANDBY drain race` |
| Head | `205ee22842575d9da8709179bf232a43e7d24ddc` |
| Merge base | `683b9d6af7983b1ed502048872ed40e1436e825f` |
| Tested engine | `987fcb8d264f9f6dcf60d149306c307547e2e4c6`, a temporary merge of the head and `d3d26599d0d4af7639a828539df5a46aab2f1f14` (tested base) |
| Run | [51303160239](https://github.com/CUBRID/cubrid/actions/runs/51303160239), attempt 1, `cubrid-ci-watch` request 356 |
| Shell testcases | `455ec16b3ba7416d7356c1ba2b72610ba0873b9c`, a merge of `5aa06d59f1` (`tc/pr-9442`) and `74d2aa86f0` |
| SQL and medium testcases | `5bd63f16a15bcb29a8fa844b3fc420809862f6ec`, a merge of `3c746f9ff4` (`tc/pr-9442`) and `3381560207` |
| Test tools | `6c35bb21a7af4c588c1f6f913553e39ee1cb7ea3` (`develop`) |
| Collector | `cubrid-ci 0.2.0 (86a083ee9cb2, release)` |
| Observation | `20261223T120519.663811338Z-687675-0`, outcome `incomplete` |

## Suite states

| Suite | CI status | Collection state | Summary | Planned | Passed | Failed | Errors | Skipped |
|---|---|---|---|---|---|---|---|---|
| `test_medium` | success | completed | validated | 975 | 975 | 0 | 0 | 0 |
| `test_shell` | failure | completed | validated | 4,025 | 3,994 | 1 | 0 | 30 |
| `test_sql` | success | collection_failed | absent | unknown | unknown | unknown | unknown | unknown |
| `test_sql_by_cci` | success | completed | validated | 18,313 | 18,313 | 0 | 0 | 0 |

`cubrid-ci collect` exited with 4 and `cubrid-ci verify` exited with 3.
`report_mode.py` returned `mode: warning`, `regression_conclusions_allowed: false` and `comparison_scope: none`.

## Acquisition ledger

| Suite | Shards | Note |
|---|---|---|
| `test_medium` | 1 retained | |
| `test_shell` | 50 retained | Shard 30 has the failure |
| `test_sql` | 10 retained | Raw files exist, but they give no suite verdict |
| `test_sql_by_cci` | 10 retained | |

The collection used 0 of 536,870,912 bytes of the binary budget.

**Diagnostic for `test_sql` (`integrity`, `identity_or_integrity`):** shard 01 JUnit omits 18 testcases that `summary_info` reports (3,543 against 3,561).
All 18 are below `sql/_05_plcsql/_01_testspec/_05_bug_fix/`.
This has the form of the known tool defect [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693). It is not evidence of a failure in this PR.

## Validated evidence for the `test_shell` failure

| Item | Value |
|---|---|
| Full path | `shell/_32_features_930/issue_12506_show_heap_header/_06_partition_extend/cases/_06_partition_extend.sh` |
| Shard and job | 30, job 158490995900 |
| Build | `optdebug` |
| Testcase blobs | script `930fbfcd1f`, `answer` `50f15e40e2`, `partition_extend.sql` `428b56774c`; equal in both parents of the tested testcase merge |
| Baseline classification | `uncomparable` (no baseline run) |
| PR relation | `unknown` under this report mode |
| `cubrid-tcr` verdict | `no_match` (no approved rule) |

**Observed.** The testcase inserts 200 rows into a table with two partitions and compares `SHOW HEAP` output with a fixed answer. Two lines differ, both for partition `x1__p__p0`:

```text
73c73
<         Avg_rec_len                             : 23
---
>         Avg_rec_len                             : 24
221c221
<         Avg_rec_len                             : 23
---
>         Avg_rec_len                             : 24
```

- Line 73 is `show all heap capacity`, before `p0` is promoted. Line 221 is the last statement, after the promotion.
- `Num_recs` is 100 in both places. All other compared values are equal to the answer.
- The log shows no `Internal Error`, and the server started normally.

**Explanation in CUBRIDQA-1821 (inference, not measured).** `Avg_rec_len` is the sum of the record lengths divided by the number of records, as an integer. Vacuum removes the 8-byte insert MVCCID from a record, so the length goes from 24 to 16 bytes. If vacuum has processed only some of the 100 records, the average is between these values. The value 23 is in this range.

**Falsifier.** A run of this testcase with vacuum stopped that still gives a value other than 24, or a value outside 16 to 24, disproves this explanation.

**Scope of the PR (observation).** The PR changes `server_support.c`, `server_support.h`, `boot_sr.c` and `log_tran_table.c`: HA state checks, client register and unregister, and the client count. It does not change `heap_file.c`, `vacuum.c` or this testcase. This does not prove that the PR has no effect on timing.

## Merge-base and tested-base comparison

`cubrid-ci collect-base` exited with 3. All four suites are `not_observed` at the merge base `683b9d6af7`, so the baseline is `unavailable`.
A separate collection for the tested base `d3d26599d0` gave the same result.
Each search covered all commit statuses and check runs of the exact commit. It did not scan all workflow runs.
A missing baseline is not a baseline pass.

## History and registry context

This section is context. It does not change the report mode or the baseline classification.

- **`cubrid-tcc 0.3.0`:** `SEEN_BEFORE`. This failure is execution 484638.
- **Since 2026-12-09:** 14 FAIL and 1,415 PASS (about 1.0%). All 14 failure logs were read, and only `Avg_rec_len` differs in each one.
- **Where the 14 failures are:** PRs #8052, #8688, #8950, #8994, #9059, #9315, #9349, #9435, #9442 and #9460, and `develop` run 50504448575.
- **Same two lines:** `develop` run 50504448575 (engine `260f0ef2c6`, 2026-12-19) differs at the same two lines with the same values. The other 12 differ at line 221 only.
- **Same engine, FAIL and PASS:** engine `4037f93b3f` (PR #9349) failed in run 50999716326 and passed in run 51010277466.
- **Earlier failures are different:** the 7 indexed failures from 2026-12-02 to 2026-12-07 differ in `Next_vpid`, `Volume_id` or `Bestspace_*`. They are not counted here. Logs before 2026-12-02 were not read.
- **`cubrid-tc-health` (cached snapshot, head matched):** `flaky: 1`, `likely_new: 0`, `all_pr_unrelated: true`. This is a statistical label, not an attribution.
- **Duplicate check:** `cubrid-jira-dup candidate-find` completed on 9,308 CBRD issues and found no issue with this symptom. It does not index CUBRIDQA. A JQL text search found CUBRIDQA-1821, so this is not a new-bug candidate.
- **Index gap:** `cubrid-tcr` suggested a date-window sync from 2026-12-11 to 2026-12-23. It was not run. Chronicle has no testcase revision for this execution.

## Unknowns

- The `test_sql` testcase counts and verdicts, apart from the GitHub success status.
- The result of this testcase at the exact merge base and at the tested base.
- The vacuum progress during this run. The log does not record it.
- The CI result of `tc/pr-9442` at `d41ab67ace`.

## Actions

1. **Decide on one `/run rerun 51303160239`.** After this run started, `d41ab67ace` changed `cbrd_28864.sh` in `tc/pr-9442`. It adds a `tranlist` check to verdict 6, and no CI run at this head has tested it. The rerun selects the changed case and the failed case.
   - The engine head is the same, the change is below `cases/`, and the suite has no unrun case. The retained evidence shows no `held` fault.
   - Do not rerun only to clear the flaky failure. The standing policy sets automatic reruns for this to 0 per head.
2. **If `_06_partition_extend.sh` fails again with only `Avg_rec_len` different,** use the merge handoff for PR-unrelated failures when the PR is Open and its reviews are complete. Do not repeat the rerun.
3. **Fix the testcase under CUBRIDQA-1821.** The fix must cover both `SHOW` statements for `p0`. The issue describes only the last one.
4. **Decide on the rule proposal below.**

## Registry records

- Signature `partition-extend-avg-rec-len` added, and this occurrence recorded with it. Its text matches the 14 `Avg_rec_len` failures and none of the 7 failures with other shapes.
- `cubrid-tcr note` added to the testcase: the second differing statement, and the date from which all failures have this shape.
- **Proposed rule, not approved and not written:** `cubridqa-1821-partition-extend-avg-rec-len`, for this signature and issue CUBRIDQA-1821. It does not cover any other differing line, a value outside 16 to 24, a crash or an `Internal Error`.

## Evidence files

Root: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/`

- Head: `pr-9442/205ee22842575d9da8709179bf232a43e7d24ddc/manifest.json` and `observations/20261223T120519.663811338Z-687675-0/result.json`
- Failure: `providers/github-actions/runs/51303160239/attempts/1/test_shell/failures/` below the head directory
- Merge base: `commits/683b9d6af7983b1ed502048872ed40e1436e825f/observations/20261223T120906.397760964Z-703555-0/result.json`
- Tested base: `commits/d3d26599d0d4af7639a828539df5a46aab2f1f14/`
- Chronicle executions with the same symptom (first 12 digits of the JUnit SHA-256): 484638 `3a6f0355ea51` (this failure), 445285 `3a597d0c2b5c`, 484508 `7739981340e0`, 484593 `a87e38d0025f`, 484693 `a8d784c59bf7`, 484730 `83b1ff13278a`, 479054 `54d8796c4c89`, 462245 `d84ee5f2ba5e`, 462836 `808990709932`, 413786 `5ef2015af2fb`, 371143 `d1f1e63655a2`, 351208 `bacfc185aee8`, 321275 `2c69f413d172`, 305901 `b4a088349be6`
