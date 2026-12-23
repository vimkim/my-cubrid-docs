# CI analysis of PR #9462 at `c3fda94993` (warning report)

> **This snapshot supports no regression conclusion and no root-cause conclusion.**
> The evidence set is incomplete. `test_sql` has no validated summary, and neither the merge base nor the tested base has a CI run.
> The report mode is `warning`.

Analysis date: 2026-12-23 (Asia/Seoul).

## Result

- `test_shell` is the only red suite. It has 3 failures in 4,026 cases.
- Each failure has the symptom of an open flaky-testcase issue, and occurs on other PRs:

| Testcase | Failed check | Issue |
|---|---|---|
| `check_option.sh` | 62 | [CBRD-28871](https://jira.cubrid.org/browse/CBRD-28871) (Confirmed) |
| `_06_partition_extend.sh` | 1 | [CUBRIDQA-1821](https://jira.cubrid.org/browse/CUBRIDQA-1821) (Open) |
| `cbrd_28270.sh` | 6 | [CBRD-29295](https://jira.cubrid.org/browse/CBRD-29295) (Open) |

- `test_medium` and `test_sql_by_cci` pass with validated evidence. The testcase of this PR, `cbrd_29071.sql`, passed in `test_sql_by_cci` shard 03.
- GitHub reports `test_sql` as successful, but the collector could not validate its evidence.
- There is no new-bug candidate.
- **Next action:** do not rerun only to clear these failures. Continue the PR review, and decide on the three rule proposals below. See [Actions](#actions).

## Identity

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#9462](https://github.com/CUBRID/cubrid/pull/9462) (Draft), `[CBRD-29071] Restore the exact LOB file name on a partial rollback` |
| Head | `c3fda94993c7006abaa45cc18dff14d7557b1ecf` |
| Merge base | `d3d26599d0d4af7639a828539df5a46aab2f1f14` |
| Tested engine | `716dc275a1e0fac828916345af3f51a0976e0a6a`, a temporary merge of the head and `9c63c1786c5d0f3a98191eaa5bf4c2f4b5d7c528` (tested base) |
| Run | [51310075767](https://github.com/CUBRID/cubrid/actions/runs/51310075767), attempt 1, `cubrid-ci-watch` request 360 |
| Shell testcases | `731306bbd435185ad42152e4ea80de1fa4684294`, a merge of `d7e3ee69b4` (`tc/pr-9462`, no changed files) and `25d65cd1c7` |
| SQL and medium testcases | `f1f1ada64336e8a267b3e1f18b2ac06e4357a04a`, a merge of `7ad6b07b32` (`tc/pr-9462`) and `3381560207` |
| Test tools | `6c35bb21a7af4c588c1f6f913553e39ee1cb7ea3` (`develop`) |
| Collector | `cubrid-ci 0.2.0 (86a083ee9cb2, release)` |
| Observation | `20261223T122511.771942919Z-1624008-0`, outcome `incomplete` |

## Suite states

| Suite | CI status | Collection state | Summary | Planned | Passed | Failed | Errors | Skipped |
|---|---|---|---|---|---|---|---|---|
| `test_medium` | success | completed | validated | 975 | 975 | 0 | 0 | 0 |
| `test_shell` | failure | completed | validated | 4,026 | 3,993 | 3 | 0 | 30 |
| `test_sql` | success | collection_failed | absent | unknown | unknown | unknown | unknown | unknown |
| `test_sql_by_cci` | success | completed | validated | 18,314 | 18,314 | 0 | 0 | 0 |

`cubrid-ci collect` exited with 4 and `cubrid-ci verify` exited with 3.
`report_mode.py` returned `mode: warning`, `regression_conclusions_allowed: false` and `comparison_scope: none`.

## Acquisition ledger

| Suite | Shards | Note |
|---|---|---|
| `test_medium` | 1 retained | |
| `test_shell` | 50 retained | Shards 00, 13 and 38 have the failures |
| `test_sql` | 10 retained | Raw files exist, but they give no suite verdict |
| `test_sql_by_cci` | 10 retained | |

The collection used 0 of 536,870,912 bytes of the binary budget.

**Diagnostic for `test_sql` (`integrity`, `identity_or_integrity`):** shard 01 JUnit omits 18 testcases that `summary_info` reports (3,543 against 3,561).
All 18 are below `sql/_05_plcsql/_01_testspec/_05_bug_fix/`.
This has the form of the known tool defect [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693). It is not evidence of a failure in this PR.

## Validated evidence for the `test_shell` failures

For all three failures:

- Baseline classification: `uncomparable` (no baseline run).
- PR relation: `unknown` under this report mode.
- `cubrid-tcr` verdict: `no_match` (no approved rule).
- The testcase directory is equal in both parents of the tested testcase merge.

### `check_option.sh`, check 62

`shell/_39_fig_cake/cbrd_25282/check_option/cases/check_option.sh`, shard 00, job 158513570691. The other 62 checks are OK.

**Observed.** Check 62 runs `unloaddb` and `ALTER TABLE` together. The trace shows that:

- `lockdb` showed the `ALTER` waiting for the schema lock.
- `unloaddb` and both `ALTER` commands returned 0, and `dd.err` was empty.
- Both tables unloaded 1,000,000 rows, each with 2 or more fetchers.
- Only the last condition failed: `[ ddl_tbl_d1.rc -nt dd.rc -o ddl_tbl_d2.rc -nt dd.rc ]`. The three files were written in the same 1-second wait.

The failure text says "a hang, an error, or rows missing". The trace shows none of these.

**Explanation in CBRD-28871 (inference, not reproduced here).** `unloaddb` releases its lock before its process ends. The `ALTER` can finish in that interval, so the file times do not prove the order.

**Falsifier.** A failure where the `ALTER` did not wait for the lock, or where rows are missing, disproves this explanation.

### `_06_partition_extend.sh`, check 1

`shell/_32_features_930/issue_12506_show_heap_header/_06_partition_extend/cases/_06_partition_extend.sh`, shard 13, job 158513571213.

**Observed.** One line of the `SHOW HEAP` output differs from the answer, at line 221: `Avg_rec_len` is 23 and the answer has 24.

**Explanation in CUBRIDQA-1821 (inference, not measured).** Vacuum removes the insert MVCCID from records. The average length then depends on how far vacuum has progressed.

**Falsifier.** A run with vacuum stopped that still gives a value other than 24 disproves this explanation.

### `cbrd_28270.sh`, check 6

`shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh`, shard 38, job 158513571584. The other 18 checks are OK.

**Observed.** The busy sessions per connection worker changed from `11 10 10 10` to `10 11 10 10` between 20 and 30 seconds, and then stayed the same. All sessions continued to run queries, and the server process did not change.

**Explanation in CBRD-29295 (hypothesis, not measured).** Workers send statistics at different intervals. The load difference can look large enough for a short time to move one session.

**Falsifier.** A failure where the workers sent statistics at equal intervals disproves this explanation.

### Scope of the PR

The PR changes the LOB file rename in `tx_lob_locator_clear ()`, adds `es_move_file ()` and `xes_posix_move_file ()`, and removes unused LOB locator helpers. The changed branch runs only on a rollback to a savepoint or of a system operation, for a transaction that has LOB locators.

- The tables of check 62 have only `INT` and `VARCHAR` columns.
- The directories of the other two testcases contain no LOB type name.
- The PR does not change heap, vacuum, connection worker or `unloaddb` code.

These facts do not replace a baseline run.

## Merge-base and tested-base comparison

`cubrid-ci collect-base` exited with 3. All four suites are `not_observed` at the merge base `d3d26599d0`, so the baseline is `unavailable`.
A separate collection for the tested base `9c63c1786c` gave the same result.
Each search covered all commit statuses and check runs of the exact commit. It did not scan all workflow runs.
A missing baseline is not a baseline pass.

The tested base has two commits after the merge base: `7b4dfe122d` (CBRD-28527, checkpoint) and `9c63c1786c` (CBRD-27763, multi-statement text). Their effect on these testcases is unknown.

## History and registry context

This section is context. It does not change the report mode or the baseline classification.

`cubrid-tcc 0.3.0` returned `SEEN_BEFORE` for all three testcases. The counts are distinct runs with an ID above 48,300,000,000 (about 2026-12-09 and later). They include this run and count every failure of the testcase, not only the same check.

| Testcase | FAIL | PASS | Other failure logs read, same symptom | Same engine with FAIL and PASS |
|---|---|---|---|---|
| `check_option.sh` | 146 | 1,122 | 8 of 8 | `35d3cc5d41` (PR #9369): FAIL 51279598945 and 51299200014, PASS 51316389763 |
| `_06_partition_extend.sh` | 15 | 1,247 | 7 of 7 | `4037f93b3f` (PR #9349): FAIL 50999716326, PASS 51010277466 |
| `cbrd_28270.sh` | 149 | 1,024 | 7 of 7 | `1c747f1c79` (PR #7566): FAIL 51243714337, PASS 51275285284 |

- **PRs of the logs read:** `check_option.sh`: #8094, #9059, #9369 (2 runs), #9443, #9447, #9457, #9460. `_06_partition_extend.sh`: #9059, #9315, #9349, #9435, #9442, #9457, #9460. `cbrd_28270.sh`: #7566, #9012, #9342, #9436, #9443, #9454, #9460.
- **Limit of the symptom check:** for `check_option.sh`, the other logs were matched by the failed check only. The last condition was read only for this run.
- **`check_option.sh` fails more often now.** An existing `cubrid-tcr` note records an increase from 1 of 105 on 2026-12-14 to 20 of 112 on 2026-12-22. The cause is unknown.
- **`cubrid-tc-health` (cached snapshot, tested engine matched):** `flaky: 3`, `likely_new: 0`, `all_pr_unrelated: true`. This is a statistical label, not an attribution.
- **Duplicate check:** `cubrid-jira-dup candidate-find` completed on 9,309 CBRD issues for each symptom. It found no other issue for the same testcase symptom. It does not index CUBRIDQA. The link to CUBRIDQA-1821 comes from `cubrid-tcr`.
- **Index gap:** `cubrid-tcr` suggested a date-window sync from 2026-12-11 to 2026-12-23. It was not run. Chronicle has no testcase revision for these three executions.

## Unknowns

- The `test_sql` testcase counts and verdicts, apart from the GitHub success status. This includes `cbrd_29071.sql` in that suite.
- The results of the three testcases at the merge base and at the tested base.
- The vacuum progress and the worker statistics intervals during this run. The logs do not record them.

## Actions

1. **Do not rerun only to clear these failures.** `/run rerun 51310075767` is technically possible: the head is the same and no case is unrun. The standing policy sets automatic reruns for flaky failures to 0 per head.
2. **Continue the PR review.** If the PR is Open and its reviews are complete, use the merge handoff for PR-unrelated failures. That handoff makes its own check.
3. **Decide on the rule proposals below.** With approved rules, later runs identify these failures without a new analysis.
4. **Fix the testcases under their issues.** For check 62, CBRD-28871 already proposes to remove the file-time condition.
5. **Get validated `test_sql` evidence** after the fix of CUBRIDQA-1693 is in the test tools.

## Registry records

- The three occurrences were recorded with the existing signatures `check-option-62-fetchers-ddl`, `partition-extend-avg-rec-len` and `cbrd28270-s1-busy-sessions-per-worker-changed`. No signature, link or note was added.
- `cubrid-tc-health refresh --wait` did not finish in 60 seconds and was stopped. The dashboard can show the new records later.
- **Proposed rules, not approved and not written:**

| Rule ID | Signature | Issue | Not covered |
|---|---|---|---|
| `cbrd-28871-check-option-62` | `check-option-62-fetchers-ddl` | CBRD-28871 | Any other failed check, a hang, missing rows, a nonzero exit code, a non-empty `dd.err`, a crash |
| `cubridqa-1821-partition-extend-avg-rec-len` | `partition-extend-avg-rec-len` | CUBRIDQA-1821 | Any other differing line, a value outside 16 to 24, a crash, an `Internal Error` |
| `cbrd-29295-cbrd28270-s1-moved` | `cbrd28270-s1-busy-sessions-per-worker-changed` | CBRD-29295 | S2 checks, a final spread above 1, a stalled session, a server restart, a crash |

The signature for check 62 matches only the failure text. That text is the same for a real hang or missing rows, so a reader must still check the trace.

## Evidence files

Root: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/`

- Head: `pr-9462/c3fda94993c7006abaa45cc18dff14d7557b1ecf/manifest.json` and `observations/20261223T122511.771942919Z-1624008-0/result.json`
- Failures: `providers/github-actions/runs/51310075767/attempts/1/test_shell/failures/` below the head directory
- Merge base: `commits/d3d26599d0d4af7639a828539df5a46aab2f1f14/observations/20261223T123042.371362941Z-1649001-0/result.json`
- Tested base: `commits/9c63c1786c5d0f3a98191eaa5bf4c2f4b5d7c528/`
- Chronicle executions of this run (first 12 digits of the JUnit SHA-256): 484988 `16bf2a370665` (`check_option.sh`), 485001 `5083d779bcb4` (`_06_partition_extend.sh`), 485026 `91b43429776c` (`cbrd_28270.sh`)
