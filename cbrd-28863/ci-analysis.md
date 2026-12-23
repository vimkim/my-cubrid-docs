# CI analysis of PR #9447 at `1e57d7c5f9` (warning report)

> **This snapshot supports no regression conclusion and no root-cause conclusion.**
> The evidence set is incomplete. `test_sql` has no validated summary, and the merge base has no CI run.
> The report mode is `warning`.

Analysis date: 2026-12-23 (Asia/Seoul).

## Result

- `test_shell` is the only red suite. It has 2 failures in 4,022 cases.
- `check_option.sh`, check 62: the symptom is the same as in [CBRD-28871](https://jira.cubrid.org/browse/CBRD-28871) (Confirmed), a known flaky check.
- `bug_bts_12073.sh`, check 1: the same symptom occurs on 5 other PRs and in 1 `develop` run. The first indexed failure is from 2026-12-22. No issue tracks it, so it is a **new-bug candidate**.
- `test_medium` and `test_sql_by_cci` pass with validated evidence.
- GitHub reports `test_sql` as successful, but the collector could not validate its evidence.
- **Next action:** rebase the PR. It conflicts with `develop`, so a rerun of this head has little value. See [Actions](#actions).

## Identity

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#9447](https://github.com/CUBRID/cubrid/pull/9447), `[CBRD-28863] Keep log blocks when the vacuum buffer is full` |
| Head | `1e57d7c5f9356ba6ac728f4905bdf809d16027cb` |
| Merge base | `637375a93ca788a2aeae93dfd77fd6b49ae00e86` |
| Tested engine | `c235930e39012028dd1c51f54941924d4998605a`, a temporary merge of the head and `5d86d4e3a3b9eae79ed458eca6377064eff3c9bb` (tested base) |
| Run | [51300491507](https://github.com/CUBRID/cubrid/actions/runs/51300491507), attempt 1, `cubrid-ci-watch` request 355 |
| Shell testcases | `2b04bd73f53ddabd97b6fda2a5b9cac6de9f2ffa`, a merge of `c66ef6bce0` (`tc/pr-9447`) and `4fc0e32a8e` |
| SQL and medium testcases | `f376564fe2e6ac3a9c14480c15d060d16bceb460`, a merge of `02ae5674d6` (`tc/pr-9447`) and `bebd9d6213` |
| Test tools | `6c35bb21a7af4c588c1f6f913553e39ee1cb7ea3` (`develop`) |
| Collector | `cubrid-ci 0.2.0 (86a083ee9cb2, release)` |
| Observation | `20261223T115107.535314780Z-4156247-0`, outcome `incomplete` |

## Suite states

| Suite | CI status | Collection state | Summary | Planned | Passed | Failed | Errors | Skipped |
|---|---|---|---|---|---|---|---|---|
| `test_medium` | success | completed | validated | 975 | 975 | 0 | 0 | 0 |
| `test_shell` | failure | completed | validated | 4,022 | 3,990 | 2 | 0 | 30 |
| `test_sql` | success | collection_failed | absent | unknown | unknown | unknown | unknown | unknown |
| `test_sql_by_cci` | success | completed | validated | 18,302 | 18,302 | 0 | 0 | 0 |

`cubrid-ci collect` exited with 4 and `cubrid-ci verify` exited with 3.
`report_mode.py` returned `mode: warning`, `regression_conclusions_allowed: false` and `comparison_scope: none`.

## Acquisition ledger

| Suite | Shards | Note |
|---|---|---|
| `test_medium` | 1 retained | |
| `test_shell` | 50 retained | Shards 00 and 33 have one failure each |
| `test_sql` | 10 retained | Raw files exist, but they give no suite verdict |
| `test_sql_by_cci` | 10 retained | |

The collection used 0 of 536,870,912 bytes of the binary budget.

**Diagnostic for `test_sql` (`integrity`, `identity_or_integrity`):** shard 01 JUnit omits 18 testcases that `summary_info` reports (3,543 against 3,561).
All 18 are below `sql/_05_plcsql/_01_testspec/_05_bug_fix/`.
This has the form of the known tool defect [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693). It is not evidence of a failure in this PR.

## Validated evidence for the `test_shell` failures

| | `check_option.sh` | `bug_bts_12073.sh` |
|---|---|---|
| Full path | `shell/_39_fig_cake/cbrd_25282/check_option/cases/check_option.sh` | `shell/_08_shard/_50_cubridsus/bug_bts_12073/cases/bug_bts_12073.sh` |
| Shard and job | 00, job 158482151016 | 33, job 158482151533 |
| Failed check | 62 of 63 | 1 of 1 |
| Testcase blob | `8dfce6074d` | `798f6a4389` |
| Baseline classification | `uncomparable` (no baseline run) | `uncomparable` (no baseline run) |
| PR relation | `unknown` under this report mode | `unknown` under this report mode |
| `cubrid-tcr` verdict | `no_match` | `no_match` |

Both blobs are equal in the two parents of the tested testcase merge. The build is `optdebug`.

### `check_option.sh`, check 62

The check runs `unloaddb` and two `ALTER TABLE` statements together. In this run:

- The `ALTER` statements waited for the lock. All three processes returned 0.
- Both tables were unloaded with 1,000,000 rows, and both used 2 or more fetchers.
- Only the last condition failed: `[ ddl_tbl_d1.rc -nt dd.rc -o ddl_tbl_d2.rc -nt dd.rc ]`. It compares the modification times of the exit-code files.

The NOK text says "a hang, an error, or rows missing". The log shows none of these. CBRD-28871 describes the same sequence.

### `bug_bts_12073.sh`, check 1

The testcase sets `SHARD_PROXY_CONN_WAIT_TIMEOUT` to 10 s. It runs an INSERT, waits 11 s, and runs a second INSERT.
It then expects one `CONNECTION WAIT TIMEOUT` line in the SQL log of the CAS that ran the first INSERT.

```text
++ grep -rwc 'CONNECTION WAIT TIMEOUT' /home/CUBRID/log/broker/sql_log/shard1_1_0_5.sql.log
+ '[' 0 -eq 1 ']'
bug_bts_12073-1 : NOK
```

The Java program printed no exception, and the server error log has no `Internal Error`. The CI evidence does not include the CAS SQL log or the proxy log.

### Scope of the PR (observation)

The PR changes `src/query/vacuum.c`, `vacuum.h`, `vacuum_block_data_queue.hpp`, `src/transaction/log_append.cpp`, `error_code.h`, two message files and unit tests.
It does not change `src/broker`, `unloaddb` or the two testcases. This does not prove that the PR has no effect on timing.

## Merge-base and tested-base comparison

`cubrid-ci collect-base` exited with 3. All four suites are `not_observed` at the merge base `637375a93c`, so the baseline is `unavailable`.
A separate collection for the tested base `5d86d4e3a3` gave the same result.
Each search covered all commit statuses and check runs of the exact commit. It did not scan all workflow runs.
A missing baseline is not a baseline pass.

## History and registry context

This section is context. It does not change the report mode or the baseline classification.

| | `check_option.sh` | `bug_bts_12073.sh` |
|---|---|---|
| `cubrid-tcc 0.3.0` result | `SEEN_BEFORE` | `SEEN_BEFORE` |
| Recent run/shard results | 65 FAIL, 139 PASS since 2026-12-22 00:00 UTC (all checks) | 7 FAIL, 114 PASS since the first failure |
| Before that | Failures since 2026-10-22 | 3,371 PASS and no FAIL with a known completion time |
| Logs with the same symptom | 6 of 6 earlier logs that were read | 6 of 6 earlier failures |
| Same engine, FAIL and PASS | 16 engines in distinct runs, for example `9a78a2f60a` (PR #9330: run 51028811342 failed, 51042151800 passed) | 2 engines in distinct runs: `44d6d3d2d5` (PR #9305) and `70d2020665` (PR #9443) |
| Tracking issue | CBRD-28871 (`tracks`) | None found |

- **The `bug_bts_12073.sh` failures:** `develop` run 51095211871 (engine `f3a59a05bd`, 2026-12-22 16:09 UTC), then PRs #9305, #9418, #8688, #9341, #9443 and this PR.
- **What the start date means:** 3,371 passes and then 7 failures in one day suggest that something changed recently in the engine, the testcases or the CI environment. The evidence does not show which one.
- **`cubrid-tc-health` (cached snapshot):** after a refresh, the PR view shows `flaky: 2`, `likely_new: 0` and `all_pr_unrelated: true`. This is a statistical label, not an attribution.
- **`cubrid-jira-dup candidate-find` for `bug_bts_12073.sh`:** the index was complete and no candidate has the same symptom. A JQL search for the testcase name found only CBRD-24759 (Closed, a core dump from 2023).
- **Nearest issues, not duplicates:** CBRD-28646 (Confirmed) also misses an expected line in a CAS SQL log, but in `bug_bts_8363.sh` and since November. CBRD-29125 (Closed) changed how the shard proxy handles a CAS error on an idle connection. It was merged on 2026-12-18, 4 days before the first failure. No test connects it to this failure.
- **Index gap:** `cubrid-tcr` suggested a date-window sync from 2026-12-11 to 2026-12-23. It was not run. Chronicle has no testcase revision for the recent executions.

## Unknowns

- The `test_sql` testcase counts and verdicts, apart from the GitHub success status.
- The result of both testcases at the exact merge base and at the tested base.
- Whether the CAS in `bug_bts_12073.sh` did not time out, or timed out and did not write the line.
- The change that started the `bug_bts_12073.sh` failures.

## Actions

1. **Rebase the PR on `develop` and run CI on the new head.** GitHub reports `CONFLICTING`. A local merge with `origin/develop` (`9c63c1786c`) conflicts in `src/base/error_code.h` and in the `en_US` and `ko_KR` `cubrid.msg` files.
2. **Do not start a same-head rerun.** The rebase makes its result obsolete, and the standing CI policy sets automatic reruns to 0 per head.
3. **File an issue for `bug_bts_12073.sh`.** Keep the CAS SQL log and the proxy log of a failed run. Then compare builds from before and after 2026-12-22 to find the change. If many runs of an engine without this PR never fail, the PR relation must be examined again.
4. **Continue `check_option.sh` check 62 under CBRD-28871.** Its failure rate is now much higher than the 1.9% in that issue.
5. **Decide on the rule proposals below.**

## Registry records

- Signature `bug-bts-12073-no-conn-wait-timeout` added (text `bug_bts_12073-1 : NOK`), and this occurrence recorded with it.
- `cubrid-tcr note` added to `bug_bts_12073.sh` with the start date and the 7 runs.
- This `check_option.sh` occurrence recorded with the existing signature `check-option-62-fetchers-ddl`.
- **Proposed rule, not approved and not written:** `cbrd-28871-check-option-62`, for `check-option-62-fetchers-ddl`, issue CBRD-28871. It covers only a failure of the last `-nt` condition. It does not cover a hang, a nonzero exit code or missing rows, which print the same NOK text.
- **Rule for `bug_bts_12073.sh`:** propose one after an issue exists.

## Evidence files

Root: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/`

- Head: `pr-9447/1e57d7c5f9356ba6ac728f4905bdf809d16027cb/manifest.json` and `observations/20261223T115107.535314780Z-4156247-0/result.json`
- Failures: `providers/github-actions/runs/51300491507/attempts/1/test_shell/failures/` below the head directory
- Merge base: `commits/637375a93ca788a2aeae93dfd77fd6b49ae00e86/observations/20261223T115350.697241373Z-4185972-0/result.json`
- Tested base: `commits/5d86d4e3a3b9eae79ed458eca6377064eff3c9bb/observations/20261223T115434.112708315Z-93775-0/result.json`
- Chronicle executions for `bug_bts_12073.sh`: 483549 (this failure), 481432, 481218, 479496, 479063, 476048, 469599
- Chronicle executions for `check_option.sh`: 483516 (this failure), 483369, 483316, 483104, 482984, 481781, 479872
