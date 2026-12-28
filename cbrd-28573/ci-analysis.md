# CI analysis of PR #9454 at `c48dc6c21a` (warning report)

> **This snapshot supports no regression conclusion and no root-cause conclusion.**
> The evidence set is incomplete. `test_sql` has no validated summary, and the merge base has no CI run.
> The report mode is `warning`. A second collection at 12:04Z did not change this mode. See [Recollection](#recollection-at-1204z).

> **Later runs:** this report covers only run 51298095432. The current head `3bc5d629c8` passed every suite in run 52245653896. See [Later runs](#later-runs).

## Result

- `test_shell` is the only red suite. It has one failure in 4,022 cases: `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh`, step 6.
- The failure text matches a registered signature. [CBRD-29295](https://jira.cubrid.org/browse/CBRD-29295) (Open) tracks this failure shape as flaky.
- `test_medium` and `test_sql_by_cci` pass with validated evidence.
- GitHub reports `test_sql` as successful, but the collector could not validate its evidence.
  The raw files have an `ok` verdict for all 18,302 cases. The JUnit of shard 01 omits 18 of them because of CUBRIDQA-1693.
- The classification for `cubrid-pr-flow` stays `incomplete_evidence`.
- Do not rerun CI automatically. See [Actions](#actions).

## Identity

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#9454](https://github.com/CUBRID/cubrid/pull/9454), `[CBRD-28573] Release a held page's dealloc protection only on its BCB` |
| Head | `c48dc6c21ad0966232385f486c41487c27b8296e` |
| Target tip and merge base | `5d86d4e3a3b9eae79ed458eca6377064eff3c9bb` (the same commit) |
| Tested engine | `d893ec6e46bf99086813fd87dac0dc1dafc15dad`, a temporary merge of the head and `5d86d4e3a3` |
| Run | [51298095432](https://github.com/CUBRID/cubrid/actions/runs/51298095432), attempt 1, `cubrid-ci-watch` request 352 |
| Shell testcases | `8f7f7b7a3ab0177304d81bc7950b8bd651f7e91d`, a merge of `9aa00b8605` (`tc/pr-9454`) and `4fc0e32a8e` |
| SQL and medium testcases | `60e68569f6416a434c04823ccac904195c25ca78`, a merge of `7fdca6f7ca` (`tc/pr-9454`) and `bebd9d6213` |
| Test tools | `6c35bb21a7af4c588c1f6f913553e39ee1cb7ea3` (`develop`) |
| Collector | `cubrid-ci 0.2.0 (86a083ee9cb2, release)` |
| Observation | `20261223T112253.828148214Z-3101361-0`, outcome `incomplete` |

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

| Suite | Shards in this observation | Note |
|---|---|---|
| `test_medium` | 1 retained | |
| `test_shell` | 50 retained | Shard 39 has the failure |
| `test_sql` | none recorded | The suite failed before shard acquisition. The 11:19Z observation retained 10 raw shards |
| `test_sql_by_cci` | 10 retained | |

The collection excluded binaries. It used 0 of 536,870,912 bytes of the binary budget.

### Diagnostics for `test_sql`

Two collections of this head exist. Each reports a different integrity error.

1. **11:19Z, observation `20261223T111919.490515659Z-2927571-0` (an earlier collection, not from this analysis).**
   Shard 01 JUnit omits 18 testcases that `summary_info` reports (3,561 against 3,543).
   All 18 are below `sql/_05_plcsql/_01_testspec/_05_bug_fix/`.
   This error text has the form of the known tool defect [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693).
2. **11:22Z, this analysis.** The retained `raw/github/collect.log` differs from the log that GitHub returned.
   - The retained file has SHA-256 `e2974bdf9216…`. It is identical in all four suite directories, and its job input is `suite: medium`.
   - The live log of the `sql / collect` job (158517400672) has the input `suite: sql`.
   - Thus the earlier collection kept the log of the medium job for `test_sql`. The cause is unknown.
   - This is `failure-tracker` pattern #132. The evidence files were not changed.

If the second error is removed, the first error can still prevent a validated `test_sql` summary.
The 12:04Z collection confirmed this.

### Recollection at 12:04Z

This collection used a new, empty data directory, thus the retained `collect.log` files could not cause a conflict. CI was not run again.

| Item | Value |
|---|---|
| Observation | `20261223T120410.979788714Z-616307-0`, outcome `incomplete` |
| Exit codes | `collect` 4, `verify` 3, `collect-base` 3 |
| `report_mode.py` | `mode: warning`, `regression_conclusions_allowed: false`, `comparison_scope: none` |
| Validated suites | `test_medium`, `test_shell`, `test_sql_by_cci`, with the same counts as before |
| `test_sql` | `collection_failed`: shard 01 JUnit omits 18 testcases that `summary_info` reports (3,561 against 3,543) |
| Merge base | All four suites are still `not_observed` at `5d86d4e3a3` |

**Unvalidated raw comparison of `test_sql`.** A script compared the `summary_info` rows with the JUnit names in the 10 retained shards.

- `summary_info` has 18,302 rows, and all have the verdict `ok`. JUnit has 18,284 cases and no failure or error.
- Nine shards agree. In shard 01, JUnit omits 18 cases and adds none. All 18 are below `_05_bug_fix/` and have the verdict `ok`.
- The CI collect directory has an empty `failed.list` and the verdict `pass`.

This comparison agrees with the GitHub success status. It is not a validated summary and does not change the report mode.

**The defect is in the published files.** A new collection of this run cannot add the omitted JUnit cases.
The correction, [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793), merged at 10:55Z on 2026-12-23.
This run used test tools `6c35bb21a7`, before that merge. Only a run with the corrected test tools can show if the omission is gone.

**`failure-tracker` #132 occurred again.** All four new `collect.log` files are the medium job log (`e2974bdf9216…`). The new directory had no earlier files, so the collector wrote the incorrect log itself.

## Validated evidence for the `test_shell` failure

| Item | Value |
|---|---|
| Testcase | `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` |
| Shard and job | 39, job 158472592685, debug build |
| Failed step | 6 of 19. The other 18 steps are OK |
| Testcase source | Blob `7ed657b736`, equal in both parents of the tested testcase merge |
| Baseline classification | `uncomparable` (no baseline run) |
| PR relation | `unknown` under this report mode |

```text
cbrd_28270-6 : NOK s1: busy sessions per worker changed from 11 10 10 10 (11 10 10 10 when the TC let them run): 30 s: 10 11 10 10; 40 s: 10 11 10 10; 50 s: 10 11 10 10; 60 s: 10 11 10 10;
```

Step 6 expects that no busy session moves between connection workers when their counts differ by 1.
One session moved between the 20 s and 30 s readings.
Steps 7 to 9 are OK: every busy session ran queries, the server stayed the same process, and it stopped normally.

The PR changes `src/storage/page_buffer.c` and files in `unit_tests/oos/`. It does not change `src/connection/`.
This is an observation about scope. It does not prove that the PR has no effect on the timing of the test.

## Merge-base baseline

`cubrid-ci collect-base` exited with 3. All four suites are `not_observed` at `5d86d4e3a3`, so the baseline is `unavailable`.
The search covered all commit statuses and check runs of that exact commit. It did not scan all workflow runs.
The tested base is the same commit, so it gives no closer comparison.
A missing baseline is not a baseline pass.

## History and registry context

This section is context. It does not change the report mode or the baseline classification.

- **`cubrid-tcr 0.2.1`:** verdict `no_match`, because no rule covers this signature. The failure matches signature `cbrd28270-s1-busy-sessions-per-worker-changed`.
- **`cubrid-tcc 0.3.0`:** `SEEN_BEFORE`. The index has 374 FAIL and 1,604 PASS executions from 2026-12-02 to 2026-12-23. The FAIL count includes the older S2 failure shape. Chronicle records no testcase revision for these executions.
- **Same symptom:** retained logs of runs on PRs #7566, #9012, #9342, #9415, #9418, #9436 and #9443 show the same step 6 failure from `11 10 10 10`.
- **Same engine, different result:** engine `1c747f1c79` failed in run 51243714337 (execution 473502) and passed in run 51275285284 (execution 479193). Both runs read the same published build and planned 4,049 cases. Engines `53b68b257a` and `70d2020665` also have a FAIL, then a PASS in a rerun.
- **`cubrid-tc-health` (cached snapshot, head matched):** `flaky: 1`, `likely_new: 0`, `all_pr_unrelated: true`.
- **`cubrid-jira-dup candidate-find`:** the first candidate is CBRD-29295 (Open). The failure is not a new-bug candidate. CBRD-28580 (Resolved) covers the S2 failure and CBRD-28846 (Closed) is related.
- **Index gap:** `cubrid-tcr` suggested a date-window sync from 2026-12-11 to 2026-12-23. It was not run.

CBRD-29295 has a hypothesis: workers send statistics at different intervals, so the load difference is 2 or more for a short time. The issue says that this hypothesis is not measured.

## Unknowns

- The `test_sql` testcase counts and verdicts, apart from the GitHub success status.
- The behavior of `cbrd_28270.sh` at the exact merge base.
- The cause of the session move. Only a measurement of the statistics interval of each worker can confirm or refute the hypothesis in CBRD-29295.

## Actions

1. **Do not start a same-head rerun for this failure.** `cubrid-tc-health` reports `likely_new: 0`. In that case the user's CI policy permits no automatic rerun. A rerun also does not supply the missing baseline.
2. **Decide on the rule proposal below.** With an approved rule, `cubrid-tcr check` can return `known` for this signature.
3. **Do not collect this run again to get a full report.** The `test_sql` JUnit defect is in its published files. A validated `test_sql` summary needs a later run with cubrid-testtools#793. A comparison also needs a CI run at the merge base.
4. **Continue the testcase or engine correction in CBRD-29295.** It has no assignee.

## Registry records

- Occurrence recorded with signature `cbrd28270-s1-busy-sessions-per-worker-changed`.
- `cubrid-tcr note` added for this run.
- No new link was necessary. CBRD-29295 already has the relation `tracks`.
- The 12:04Z update made no `cubrid-tcr` write. `cubrid-tcr check` still returns `no_match`.
- **Proposed rule, not approved and not written:** `cbrd-29295-s1`, for signature `cbrd28270-s1-busy-sessions-per-worker-changed`, issue CBRD-29295. It does not cover other NOK steps, a server exit or crash, a busy session without output, or worker counts that end more than 1 apart.

## Evidence files

Root: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/`

- Head: `pr-9454/c48dc6c21ad0966232385f486c41487c27b8296e/manifest.json` and `observations/20261223T112253.828148214Z-3101361-0/result.json`
- Failure: `providers/github-actions/runs/51298095432/attempts/1/test_shell/failures/shell_40_guava_cbrd_28270_cases_cbrd_28270_sh-48a72d8e6e/` below the head directory
- Merge base: `commits/5d86d4e3a3b9eae79ed458eca6377064eff3c9bb/observations/20261223T112324.939932206Z-3117860-0/result.json`
- Chronicle execution of this failure: 483455
- 12:04Z collection: the same layout below `~/.local/share/cubrid-ci-data-recollect-pr9454/github-actions/CUBRID-cubrid/`

## Later runs

These rows come from the GitHub status of each run. They are not validated evidence and do not change the conclusions above.

| Date | Run | Head | Result |
|---|---|---|---|
| 2026-12-24 | [51496295798](https://github.com/CUBRID/cubrid/actions/runs/51496295798) | `c48dc6c21a` | `test_shell` failed with one testcase, `check_option.sh` (tracked by [CBRD-28871](https://jira.cubrid.org/browse/CBRD-28871)); all other contexts passed |
| 2026-12-28 | [52226267562](https://github.com/CUBRID/cubrid/actions/runs/52226267562) | `8e1e35a28e` (develop `418ad73eb6` merged) | all six contexts passed |
| 2026-12-28 | [52245653896](https://github.com/CUBRID/cubrid/actions/runs/52245653896) | `3bc5d629c8` (develop `eb2e743e12` merged) | all six contexts passed |
