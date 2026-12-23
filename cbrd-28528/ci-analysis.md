# CI analysis of PR #9457 at `7e231bacf0` (warning report)

> **This snapshot supports no regression conclusion and no root-cause conclusion.**
> The evidence set is incomplete. `test_sql` has no validated summary, and the merge base has no CI run.
> The report mode is `warning`.

## Result

- `test_shell` is the only red suite. It has 4 failures in 4,026 cases.
- All 4 failed checks also failed on unrelated PRs. Each testcase has at least one build that both failed and passed.
- Three failures match the symptom of an open flaky issue: `check_option.sh` (CBRD-28871), `_06_partition_extend.sh` (CUBRIDQA-1821) and `cbrd_28922.sh` (CUBRIDQA-1807).
- The failed check of `cbrd_27650.sh` (S4, fault injection 700002) has **no issue**. It is a new-bug candidate, probably for the testcase.
- `test_medium` and `test_sql_by_cci` pass with validated evidence.
- GitHub reports `test_sql` as successful, but the collector could not validate its evidence.
- Do not rerun CI automatically. See [Actions](#actions).

## Identity

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#9457](https://github.com/CUBRID/cubrid/pull/9457), `[CBRD-28528] Keep the older unflushed LSA when a page flush fails` |
| Head | `7e231bacf0ef5e06233100c902aa7c6a787953a6` |
| Target tip and merge base | `5d86d4e3a3b9eae79ed458eca6377064eff3c9bb` (the same commit in the baseline observation) |
| Tested engine | `24889d112daeb29e1ded50e4484440c43828a5e7`, a temporary merge of the head and `9c63c1786c5d0f3a98191eaa5bf4c2f4b5d7c528` |
| Run | [51306852751](https://github.com/CUBRID/cubrid/actions/runs/51306852751), attempt 1, `cubrid-ci-watch` request 359 |
| Shell testcases | `09159f50f5152df4bec4b2cb289a43855dd43052`, a merge of `adf897d633` (`tc/pr-9457`) and `25d65cd1c7` |
| SQL and medium testcases | `6b95ebe5f85354764ae3bb4f60a7fcc759210f30`, a merge of `d241584e17` (`tc/pr-9457`) and `3381560207` |
| Test tools | `6c35bb21a7af4c588c1f6f913553e39ee1cb7ea3` (`develop`) |
| Collector | `cubrid-ci 0.2.0 (86a083ee9cb2, release)` |
| Observation | `20261223T122455.509690295Z-1611929-0`, outcome `incomplete` |

The tested base has three commits that the merge base does not have: `d3d26599d0` (#8688), `7b4dfe122d` (#9341, CBRD-28527, checkpoint redo start) and `9c63c1786c` (#9419).

## Suite states

| Suite | CI status | Collection state | Summary | Planned | Passed | Failed | Errors | Skipped |
|---|---|---|---|---|---|---|---|---|
| `test_medium` | success | completed | validated | 975 | 975 | 0 | 0 | 0 |
| `test_shell` | failure | completed | validated | 4,026 | 3,992 | 4 | 0 | 30 |
| `test_sql` | success | collection_failed | absent | unknown | unknown | unknown | unknown | unknown |
| `test_sql_by_cci` | success | completed | validated | 18,313 | 18,313 | 0 | 0 | 0 |

`cubrid-ci collect` exited with 4 and `cubrid-ci verify` exited with 3.
`report_mode.py` returned `mode: warning`, `regression_conclusions_allowed: false` and `comparison_scope: none`.

## Acquisition ledger

| Suite | Shards | Note |
|---|---|---|
| `test_medium` | 1 retained | |
| `test_shell` | 50 retained | Shards 00, 07, 35 and 43 have one failure each |
| `test_sql` | 10 retained | Raw files exist, but they give no suite verdict |
| `test_sql_by_cci` | 10 retained | |

The collection used 0 of 536,870,912 bytes of the binary budget.

**Diagnostic for `test_sql` (`integrity`, `identity_or_integrity`):** shard 01 JUnit omits 18 testcases that `summary_info` reports (3,543 against 3,561).
All 18 are below `sql/_05_plcsql/_01_testspec/_05_bug_fix/`.
This has the form of the known tool defect [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) (In Progress). It is not a failure in this PR's CI.

## Validated evidence for the `test_shell` failures

For all four, the baseline classification is `uncomparable` (no baseline run) and the PR relation is `unknown` under this report mode.
The merged testcase commit is not in the local repository. The source is still exact, because the testcase directory is identical in both parents of the merge.

| Testcase | Shard / job | Failed check | Tracking issue |
|---|---|---|---|
| `shell/_39_fig_cake/cbrd_25282/check_option/cases/check_option.sh` | 00 / 158504861732 | 62 of 63 | [CBRD-28871](https://jira.cubrid.org/browse/CBRD-28871) (Confirmed) |
| `shell/_32_features_930/issue_12506_show_heap_header/_06_partition_extend/cases/_06_partition_extend.sh` | 07 / 158504861608 | 1 of 1 | [CUBRIDQA-1821](https://jira.cubrid.org/browse/CUBRIDQA-1821) (Open) |
| `shell/_40_guava/cbrd_28922/cases/cbrd_28922.sh` | 35 / 158504861992 | 11 of 23 | [CUBRIDQA-1807](https://jira.cubrid.org/browse/CUBRIDQA-1807) (Open) |
| `shell/_06_issues/_26_2h/cbrd_27650/cases/cbrd_27650.sh` | 43 / 158504862155 | 28 of 41 | None for this check |

### `check_option.sh`, check 62

- **Observed:** the unload and both `ALTER` statements returned 0. All rows were unloaded, and both classes used 2 to 8 fetchers. Only the last condition failed: `ddl_tbl_d1.rc -nt dd.rc -o ddl_tbl_d2.rc -nt dd.rc`.
- **Inference (from CBRD-28871, high confidence for the symptom match):** the file-time comparison is a race. `unloaddb` releases its locks before it exits, so the DDL can write its result file first.
- **Falsifier:** a failed run where a return code is not 0, or where rows are missing.

### `_06_partition_extend.sh`, check 1

- **Observed:** only `Avg_rec_len` differs, on two lines (result 23, answer 24).
- **Inference (from CUBRIDQA-1821, high confidence for the symptom match):** the value depends on how many records vacuum has processed. The log does not record the vacuum progress.
- **Falsifier:** the same difference when vacuum did not process the table.

### `cbrd_28922.sh`, check 11

- **Observed:** after `kill -9` of the server, 15 of 16 `csql` outputs had one of the two expected lost-server messages.
- **Observed:** checks 12 to 18 ran after the restart, and all are OK. They verify the rows, the 24 indexes and `checkdb`.
- **Why this matters here:** this PR changes data that a checkpoint uses to select the redo start. This testcase does a crash recovery, and its recovery checks found no lost change. This run does not inject a write failure, so it does not test the PR's defect.
- **Inference (from CUBRIDQA-1807, medium confidence):** the error text of a session depends on what the session did at the time of the kill. The testcase deletes the session outputs, so the text of the 16th session is unknown.
- **Falsifier:** an output of that session that shows a normal end of its load.

### `cbrd_27650.sh`, check 28

- **Observed:** S4 sets fault injection 700002 (the stop of the queue timer fails) and kills session `dq` during `select sleep (6)`. The server log had no `fault injection: fail` line in 30 s.
- **Observed:** the other 40 checks are OK. S5 uses the same fault injection, and it fired there.
- **Source (`9c63c1786c`, `connection_worker.cpp`):** the injection is only reached when a worker stops a queue timer that is active. A close that must be retried uses this timer.
- **Hypothesis (low confidence):** the close of `dq` did not go through the retry path at the expected time, so no timer stop reached the injection point. This is a timing assumption of the testcase, not an engine error.
- **Falsifier:** a connection log that shows the retry of the close and a stop of the queue timer, without the injection.
- **Unknown:** the CI log has no connection-worker trace, so an engine defect is not excluded.

### Scope of the PR (observation)

The PR changes `pgbuf_set_lsa ()` in `src/storage/page_buffer.c` and unit tests. It takes the BCB mutex for the first change of a page after a flush.
It does not change `unloaddb`, vacuum, heap statistics, `csql` messages or the connection worker.
This does not prove that the PR has no effect on timing.

## Merge-base baseline

`cubrid-ci collect-base` exited with 3. All four suites are `not_observed` at `5d86d4e3a3`, so the baseline is `unavailable`.
The separate collection for the tested base `9c63c1786c` gave the same result.
The search covered the commit statuses and check runs of each exact commit. It did not scan all workflow runs.
A missing baseline is not a baseline pass.

## History and registry context

This section is context. It does not change the report mode or the baseline classification.
The source is `cubrid-tcc 0.3.0` after a sync of this run. Counts are distinct run and shard pairs in the index, and they include this run.

| Testcase | FAIL | PASS | Logs compared | Same build, different result |
|---|---|---|---|---|
| `check_option.sh` | 165 | 3,238 | The latest 14 failures, all check 62 | `eebb974a0b` with testcase `b224d90df1`: failed in 48724787017, passed in 48804667383 |
| `_06_partition_extend.sh` | 62 | 3,495 | The registry note covers 14 failures since 2026-12-09, all `Avg_rec_len` | `4037f93b3f`: failed in 50999716326, passed in 51010277466 |
| `cbrd_28922.sh` | 44 | 554 | The latest 22 failures, all check 11 only (13 to 15 sessions of 16) | `ec9bebd411`: failed in 51202777290, passed in 51211876274 |
| `cbrd_27650.sh` | 59 | 2,679 | The latest 22 failures, several different checks | `35b3124f73` with testcase `3ad796a6e6`: failed check 28 in 48934057195, passed in 48939489889 |

- **Limit:** Chronicle has no testcase revision for the `4037f93b3f` and `ec9bebd411` executions. A testcase change between those runs is not excluded.
- **`cbrd_27650.sh` with only the 700002 symptom:** 8 runs from 2026-12-05 to 2026-12-23. S4 failed in 48934057195 (#9077), 51011927486 (#9357) and this run. S5 failed in 47500665472 (#8826), 49189045078 (#9112), 49478236453 (#9193), 51285035000 (#9449) and 51297601259 (#9305).
- **`cubrid-tcr 0.2.1`:** verdict `no_match` for all four, because no approved rule covers them.
- **`cubrid-tc-health` (cached snapshot, 2026-12-23T12:35:20Z):** `flaky: 4`, `likely_new: 0`, `all_pr_unrelated: true`.
- **Index gap:** `cubrid-tcr` suggested a date-window sync from 2026-12-11 to 2026-12-23. It was not run.

### Duplicate check

- `cubrid-jira-dup candidate-find` ran for all four failures. It returned CBRD-28871 for `check_option.sh` and no match for the `cbrd_27650.sh` symptom.
- That tool does not index CUBRIDQA. A JQL text search for `cbrd_27650` returned 5 issues, and a search for `700002` returned none.
- [CBRD-28288](https://jira.cubrid.org/browse/CBRD-28288) (Resolved) is about the placement of new connections. [CUBRIDQA-1757](https://jira.cubrid.org/browse/CUBRIDQA-1757) (Open) is about S1 and fault injection 700001. Neither describes the 700002 symptom.

## Unknowns

- The `test_sql` testcase counts and verdicts, apart from the GitHub success status.
- The behavior of the four testcases at the exact merge base.
- The cause of the missing 700002 injection.

## Actions

1. **Let a person decide on a same-head rerun:** `/run rerun 51306852751`. No disqualifier was found: the head is the same, no case was left unrun, and all 50 shards used one engine build and one testcase commit. The `held` marker itself was not readable in the collect log. An automatic rerun is not justified, because one failure has no issue, no known rule applies, and the evidence is incomplete.
2. **File an issue for `cbrd_27650.sh`** S4 and S5 with the 700002 symptom, or extend CUBRIDQA-1757. Keep the connection-worker log in the failed run.
3. **Decide on the rule proposals below.**
4. **For a full report,** get the CUBRIDQA-1693 correction into the CI test tools and get a CI run at `5d86d4e3a3`. Then collect again.

## Registry records

- Signatures added: `cbrd-28922-11-sessions-lost-server` and `cbrd-27650-fi-700002-not-fired`.
- This occurrence is recorded with those two and with the existing `check-option-62-fetchers-ddl` and `partition-extend-avg-rec-len`.
- Link added: `cbrd_27650.sh` to CUBRIDQA-1757, relation `suspected`.
- Note added: `cbrd_27650.sh`, the 8 runs with the 700002 symptom.
- `cubrid-tc-health refresh --wait` did not finish in 60 s, so the dashboard update is not confirmed.
- **Proposed rules, not approved and not written:** one rule for each of these signatures and issues. Each rule must exclude other failed checks, crashes and data errors.
  - `check-option-62-fetchers-ddl` with CBRD-28871
  - `partition-extend-avg-rec-len` with CUBRIDQA-1821
  - `cbrd-28922-11-sessions-lost-server` with CUBRIDQA-1807

## Evidence files

Root: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/`

- Head: `pr-9457/7e231bacf0ef5e06233100c902aa7c6a787953a6/manifest.json` and `observations/20261223T122455.509690295Z-1611929-0/result.json`
- Failures: `providers/github-actions/runs/51306852751/attempts/1/test_shell/failures/` below the head directory
- Merge base: `commits/5d86d4e3a3b9eae79ed458eca6377064eff3c9bb/observations/20261223T123118.080614023Z-1634115-0/result.json`
- Tested base: `commits/9c63c1786c5d0f3a98191eaa5bf4c2f4b5d7c528/observations/20261223T123144.312428153Z-2014642-0/result.json`
- Chronicle executions of this run: 485038 (`check_option.sh`), 485045 (`_06_partition_extend.sh`), 485073 (`cbrd_28922.sh`), 485081 (`cbrd_27650.sh`)
