# CI analysis of PR #9462 at `b11af8d077`

Analysis date: 2026-12-28 (Asia/Seoul).
This report replaces the analysis of the earlier head `c3fda94993`. See [Earlier snapshots](#earlier-snapshots).

## Result

- `test_shell` is the only red suite. It has 2 failures in 4,038 cases. The other three suites pass, and `cbrd_29071.sql`, the testcase of this PR, passes in `test_sql` and `test_sql_by_cci`.
- The evidence of all four suites is validated. The merge base has a validated run, so a comparison is possible.
- **No evidence shows that this PR causes either failure.** The comparison does not prove that the PR has no effect on them.

| Testcase | Merge base `6999c2b130` | Tested base `531e34d0c7` | Same PR head, earlier run | PR relation | Issue |
|---|---|---|---|---|---|
| `_06_partition_extend.sh`, check 1 | pass | **fail, same symptom** | pass | `unlikely`, high confidence | [CUBRIDQA-1821](https://jira.cubrid.org/browse/CUBRIDQA-1821) (Resolved) |
| `apis_1125.sh`, case 19 | pass | pass | pass | `unlikely`, medium confidence | [CBRD-28420](https://jira.cubrid.org/browse/CBRD-28420) (Open) |

- Both failures are `additional_on_head` against the exact merge base. That label means only that the merge-base run did not have them. It does not mean that the PR caused them.
- For `_06_partition_extend.sh`, a `develop` commit without this PR fails with the same symptom.
- For `apis_1125.sh`, no base run in this comparison fails. The conclusion depends on the history of other PRs and on the code scope.
- **Next action:** do not change the PR for these failures. See [Actions](#actions).

## Identity

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#9462](https://github.com/CUBRID/cubrid/pull/9462) (Open, not a draft), `[CBRD-29071] Restore the exact LOB file name on a partial rollback` |
| Head | `b11af8d0779ee8ac0e964d7059a3fb3476dc7c27`, a merge of `develop` into `c3fda94993` |
| Merge base | `6999c2b130b9918861aed0f12b6975954539a361` |
| Tested engine | `f9648c80bd6535a5f6b5d55585e1524290ef84e6`, a temporary merge of the head and `531e34d0c71abac31ded256dacf687871d9913be` (tested base) |
| Run | [51501202227](https://github.com/CUBRID/cubrid/actions/runs/51501202227), attempt 1, 2026-12-24 |
| Shell testcases | `630d16e6bbdfecc84f894702a0f2c0f5c1158e03`, a merge of `7f69c3a91d` (`tc/pr-9462`, no changed files) and `9dce9f8511` |
| SQL and medium testcases | `4d206c91b8c22eabe9f951b06ccbe3fab2c11006`, a merge of `a9e1f12221` (`tc/pr-9462`) and `c23b93fcbb` |
| Test tools | `df75ed59d03fbf3dfe59cd93401b011623a3f960` (`develop`) |
| Collector | `cubrid-ci 0.2.0 (86a083ee9cb2, release)` |
| Observation | `20261228T044351.851730480Z-299704-0`, outcome `complete` |
| Report mode | `full`, `comparison_scope: validated_cases_only` |

The lines that the PR adds and removes are the same at `c3fda94993` and at `b11af8d077`. Only the merged `develop` commits differ.

## Suite states

| Suite | CI status | Summary | Planned | Passed | Failed | Errors | Skipped |
|---|---|---|---|---|---|---|---|
| `test_medium` | success | validated | 975 | 975 | 0 | 0 | 0 |
| `test_shell` | failure | validated | 4,038 | 4,006 | 2 | 0 | 30 |
| `test_sql` | success | validated | 18,318 | 18,318 | 0 | 0 | 0 |
| `test_sql_by_cci` | success | validated | 18,318 | 18,318 | 0 | 0 | 0 |

The earlier report could not validate `test_sql`. That limitation does not apply to this run.

## Comparison with the merge base

### Runs compared

All four runs are validated by `cubrid-ci verify`, use the debug build recipe `-m optdebug` for the shell suite, and split the suite into 50 shards.

| Role | Engine | Run | `test_shell` result |
|---|---|---|---|
| Head under analysis | head + `531e34d0c7` | [51501202227](https://github.com/CUBRID/cubrid/actions/runs/51501202227) | 2 failures in 4,038 |
| Merge base | `6999c2b130` | [51367973003](https://github.com/CUBRID/cubrid/actions/runs/51367973003) | 0 failures in 4,028 |
| Tested base | `531e34d0c7` | [51806580088](https://github.com/CUBRID/cubrid/actions/runs/51806580088) | 4 failures in 4,038 |
| Same head, earlier run | head + `6999c2b130` | [51369896560](https://github.com/CUBRID/cubrid/actions/runs/51369896560) | 1 failure in 4,028 (another testcase) |

The merge base and the earlier run give the closest test of the PR change. Their engines differ only by this PR.

### What the comparison confirms

| Fact | `_06_partition_extend.sh` | `apis_1125.sh` |
|---|---|---|
| Result at the merge base, without the PR | pass (shard 01) | pass (shard 00) |
| Result with the PR on the merge base | pass | pass |
| Result at the tested base, without the PR | fail (shard 29). Line 221 is the only difference: `Avg_rec_len` is 23 and the answer has 24. The head fails with the same values | pass (shard 11) |
| Testcase directory in both testcase parents of the head run, and in the merge-base and tested-base runs | identical Git tree `c2011a663b` | identical Git tree `8a1bc8876d` |
| `cubrid-jdbc` revision at the head, merge base and tested base | identical, `556fcbfde3` | identical, `556fcbfde3` |
| Test tools | same revision as the merge base. The tested base has one more commit, which changes only `CUBRID_install_test/` and `README.md` | same |

From these facts:

- The PR does not make either testcase fail each time. With the PR, each testcase passed once and failed once.
- The `_06_partition_extend.sh` symptom exists on `develop` without this PR.

### What the comparison does not confirm

- **The failure rates.** Each engine has one run. One pass at the merge base does not show that a testcase is stable there. One failure at the head does not show a change of rate.
- **An effect of the PR on `apis_1125.sh` from a base run.** No base run in this comparison has this failure. This comparison alone cannot exclude the PR.
- **The effect of the nine `develop` commits after the merge base.** The failing engine contains them, and the earlier run does not. For `_06_partition_extend.sh`, the tested base shows that the PR is not necessary for the failure. It does not show which commit, if any, changes the rate.
- **The runner conditions.** The logs do not record how the runner resolves `localhost.`, or how far vacuum has progressed.
- **The engine and testcase merges as Git objects.** `f9648c80bd` and `630d16e6bb` are not pushed. Their sources were read from the merge parents.
- **A controlled repeat.** No testcase was run locally for this report, and no CI rerun was started.

### Failure reconciliation

| Class | Against the merge base | Against the tested base |
|---|---|---|
| Observed on both | 0 | 1: `_06_partition_extend.sh` |
| Additional on head | 2: `_06_partition_extend.sh`, `apis_1125.sh` | 1: `apis_1125.sh` |
| Uncomparable | 0 | 0 |
| Base only | 0 | 3: `cbrd_27950_cas.sh`, `check_option.sh`, `cbrd_28270.sh` |

`test_medium`, `test_sql` and `test_sql_by_cci` have no failures at the head, the merge base or the tested base.

## Failures

### `_06_partition_extend.sh`, check 1

`shell/_32_features_930/issue_12506_show_heap_header/_06_partition_extend/cases/_06_partition_extend.sh`, shard 18, job 159165750141.

**Observed.** One line of the `SHOW HEAP` output differs from the answer: `Avg_rec_len` is 23 and the answer has 24. The earlier head `c3fda94993` failed with the same values.

**Cause recorded in CUBRIDQA-1821 (from the issue, not measured in this run).** Vacuum removes the 8-byte insert MVCCID from records. The average becomes 23 when vacuum has processed only the first records. That depends on whether the `INSERT` crosses a vacuum log block boundary. The issue comments report a local reproduction of this dependency on the log position.

**Fix.** [cubrid-testcases-private-ex#6263](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6263) makes the testcase accept 16 to 24. It was merged on 2026-12-28 as `8444ef0bd1`, after this run. The testcases of this run do not contain it.

**Falsifier.** A value outside 16 to 24, a difference in another line, or a failure that remains with `8444ef0bd1` disproves this explanation.

### `apis_1125.sh`, case 19

`shell/_06_issues/_26_2h/apis_1125/cases/apis_1125.sh`, shard 15, job 159165749895. The other 44 cases are OK.

**Observed.** `_19_trailing_dot_host_name` connects to `localhost.` (with a trailing dot) two times. Both connections return `-21013 Cannot connect to a broker`. The second one uses `useSSL=true`, which does not verify the certificate. The cases that connect to `localhost` pass.

**Explanation in CBRD-28420 (inference, not confirmed there or here).** The runner does not always resolve `localhost.` to a loopback address. The error text has no cause exception, so the logs do not separate a name resolution error from a refused connection.

**Falsifier.** A failure where `getent ahosts localhost.` gives a loopback address on the same runner disproves this explanation. A failure of a `localhost` case at the same time also does.

### Scope of the PR

The PR changes how `tx_lob_locator_clear ()` restores a LOB file name on a partial rollback. It also adds `es_move_file ()` and `xes_posix_move_file ()`, and removes unused LOB locator helpers. The changed branch runs only for a transaction that has LOB locators.

- The directories of both testcases contain no LOB type name, `SAVEPOINT` or `ROLLBACK`.
- The PR does not change heap, vacuum, broker, CAS or JDBC code.

This is a source argument. It supports `unlikely`. It is not a runtime test.

## History and registry context

This section is context. It does not change the baseline classification.

`cubrid-tcc 0.3.0` returned `SEEN_BEFORE` for both testcases. The counts are distinct runs that completed from 2026-12-14 to 2026-12-28, include this run, and count every failure of the testcase.

| Testcase | Runs with a failure | Failing PRs | Failure logs read, same symptom | Same engine with FAIL and PASS |
|---|---|---|---|---|
| `_06_partition_extend.sh` | 288 of 1,338 | 164 | 2 of 2, both on `develop` commits | `3104417cc1` (PR #8961): FAIL 51317687299, PASS 51341363318 |
| `apis_1125.sh` | 79 of 1,312 | 56 | 8 of 8 | `1c747f1c79` (PR #7566): PASS 51243714337 and 51469916159, FAIL 51275285284 |

- **`_06_partition_extend.sh` on ancestors of the merge base:** `d3d26599d0` ([51368015369](https://github.com/CUBRID/cubrid/actions/runs/51368015369)) and `9c63c1786c` ([51368002962](https://github.com/CUBRID/cubrid/actions/runs/51368002962)) both fail with 23 against 24. These two logs come from Chronicle and were not verified with `cubrid-ci`.
- **`apis_1125.sh` logs read:** PRs #8914, #8975, #9252, #9461, #9479, #9556 and two dispatch runs (51806574351, 51967574959). In each one, only case 19 fails, with `-21013`.
- **`cubrid-tc-health` (cached snapshot, tested engine matched):** `flaky: 2`, `likely_new: 0`, `all_pr_unrelated: true`. This is a statistical label, not an attribution.
- **Duplicate check:** not run, because both failures already have a tracking issue in `cubrid-tcr`.
- **Index gap:** `cubrid-tcr` suggested a date-window sync from 2026-12-24 to 2026-12-28. It was not run. Chronicle has no testcase revision for these executions.

## Actions

1. **Do not change the PR for these failures.** No evidence connects them to the PR.
2. **Do not rerun only to clear these failures.** The standing policy sets automatic reruns for flaky failures to 0 per head. A rerun is a decision for the PR owner.
3. **`_06_partition_extend.sh`: no more work here.** A later run whose testcases include `8444ef0bd1` must not show this symptom. If it does, reopen CUBRIDQA-1821.
4. **`apis_1125.sh`: continue in CBRD-28420.** The issue proposes to log `getent ahosts localhost.` before case 19. That log would confirm or disprove the explanation.
5. **Read the log when the rule below returns `known`.** The rule cannot exclude another failed case in the same log.

## Registry records

- The two occurrences were recorded with the existing signatures `partition-extend-avg-rec-len` and `apis-1125-19-trailing-dot-host`.
- **Active rule, approved by `vimkim` on 2026-12-28 after this analysis:**

| Rule ID | Signature | Issue | Not covered |
|---|---|---|---|
| `cbrd-28420-apis-1125-19-21013` | `apis-1125-19-localhost-dot-21013` | CBRD-28420 | Any other failed case, an error other than `-21013`, a crash |

- The signature requires two texts: `_19_trailing_dot_host_name-19 : NOK` and `ERROR -21013 Cannot connect to a broker[CAS INFO-localhost.:`. It matches all 9 `apis_1125.sh` failure logs that `cubrid-ci` keeps locally.
- **Limit of the rule:** if another case fails together with case 19, the rule still returns `known`. Read the log for other `NOK` lines.
- **Retired rule:** `cbrd-28420-apis-1125-19` was active for 13 minutes on the same day. Its signature `apis-1125-19-trailing-dot-host` matched every case 19 failure, whatever the error was.
- **Side effect:** `cubrid-tcr` cannot remove the old signature, and both signatures match this failure. `check --record` then records nothing. Use `signature attach --signature apis-1125-19-localhost-dot-21013` for a new occurrence.
- The earlier report proposed rules for CUBRIDQA-1821 and CBRD-29295. Those issues are now Resolved and Closed, so this report withdraws the two proposals. The proposal for CBRD-28871 is not related to this run and stays open.

## Earlier snapshots

| Head | Run | Tested base | `test_shell` failures |
|---|---|---|---|
| `b11af8d077` | [51369896560](https://github.com/CUBRID/cubrid/actions/runs/51369896560), 2026-12-23 | `6999c2b130` | 1 in 4,028: `hide_cubrid_replay.sh`, check 1 |
| `c3fda94993` | [51310075767](https://github.com/CUBRID/cubrid/actions/runs/51310075767), 2026-12-23 | `9c63c1786c` | 3 in 4,026: `check_option.sh`, `_06_partition_extend.sh`, `cbrd_28270.sh` |

- **Run 51369896560:** the other three suites pass. `hide_cubrid_replay.sh` passes at the merge base and in run 51501202227. [CUBRIDQA-1830](https://jira.cubrid.org/browse/CUBRIDQA-1830) (Resolved) describes it as a testcase that looks for a very short process with `ps`. This report did not analyze that failure further.
- **Run 51310075767:** the full report is in the history of this file at commit [`d0069fe0`](https://github.com/vimkim/my-cubrid-docs/blob/d0069fe0/cbrd-29071/ci-analysis.md). At that time, no base run existed. `check_option.sh` and `cbrd_28270.sh` pass at `b11af8d077` in both runs, and fail at the tested base `531e34d0c7` without this PR.

## Evidence files

Root: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/`

- Head: `pr-9462/b11af8d0779ee8ac0e964d7059a3fb3476dc7c27/observations/20261228T044351.851730480Z-299704-0/result.json`
- Failures: `providers/github-actions/runs/51501202227/attempts/1/test_shell/failures/` below the head directory
- Same head, earlier run: `observations/20261223T181528.707727410Z-221600-0/result.json` below the head directory
- Merge base: `commits/6999c2b130b9918861aed0f12b6975954539a361/observations/20261228T044931.157915238Z-381639-0/result.json`, baseline `validated_exact`
- Tested base: `commits/531e34d0c71abac31ded256dacf687871d9913be/observations/20261228T044608.444041502Z-326294-0/result.json`
- Chronicle executions of this run: 496801 (`apis_1125.sh`), 496804 (`_06_partition_extend.sh`)

The first two `collect-base` attempts were stopped because their Git fetch was slow. The missing PR head commit was then copied from a local clone into the Git cache of the collector. The third attempt completed. The CI evidence itself was not changed.
