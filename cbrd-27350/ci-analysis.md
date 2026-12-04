# CI analysis (warning report): CUBRID/cubrid#8963 at 179ecf35a1

> **Warning:** `cubrid-ci verify` did not validate `test_sql` (`collection_failed`, integrity error). Thus `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`). The exact merge-base baseline is `unavailable`: merge-base run 47364552499 is still `queued`. This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files. PR-relation labels below are bounded leads, not verified conclusions.

**Result:** Four testcases fail across three red suites. In `test_shell` (validated, 3 failures):

- `cbrd_20644.sh` checks `cubrid spacedb` output. It fails for the first time in its indexed history (1 FAIL / 1952 PASS). Its failing checks read the `OOS` row that this PR adds. The [self-review](code-review-pr8963-179ecf3/report.md#f1-p2-cbrd_20644-fails-on-the-pr-head-the-tc-branch-does-not-update-it) of the same head reproduced the same 4 NOK locally. This is the probable PR-caused failure. The fix belongs in `tc/pr-8963`.
- `tran_info.sh` is a tracked strict-flaky testcase (CBRD-28598, `Develop`).
- `cbrd_28270.sh` fails with its S1 signature. Its only known rule (CBRD-28580) covers S2, not S1.

In `test_sql_by_cci` (validated) and `test_sql` (*raw*), `cbrd_28239.sql` fails with the `show trace` answer drift seen on 39 other develop-based PRs. No JIRA issue tracks it. `test_medium` passes.

**Next action:** Update `shell/_06_issues/_17_1h/cbrd_20644` on `tc/pr-8963` (self-review F1), then run CI again for a new head. Do not rerun automatically. `cbrd_20644` is a probable PR-caused failure, two failures are new-bug candidates without a `known` rule, and the standing automatic-rerun cap is 0.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8963](https://github.com/CUBRID/cubrid/pull/8963) draft, `[CBRD-27350] Add a dedicated OOS category to cubrid spacedb`, head `179ecf35a19b2ee9cdfc90eee8f3d83e6928879b`, branch `CBRD-27350`, base `develop` |
| Changed files | `src/executables/util_cs.c`, `src/storage/file_manager.c`, `src/storage/storage_common.h`, `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/test_oos_spacedb.cpp` (one commit on merge base `a76b0c0f68`; `git diff --stat` in `~/gh/cb/CBRD-27350`) |
| Run | [47334819845](https://github.com/CUBRID/cubrid/actions/runs/47334819845) attempt 1; cubrid-ci-watch request 199 |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)` (in `~/.cargo/bin`, not on the default agent `PATH`); `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`, identity `established`; collected 2026-12-04T20:19:53Z (2026-12-05 05:19 Asia/Seoul) |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8963/179ecf35a19b2ee9cdfc90eee8f3d83e6928879b/observations/20261204T201946.135094289Z-3293032-0` |
| Testcases | `tc/pr-8963`: cubrid-testcases `df5252a037` (medium, sql, sql_by_cci; PR #4741, 0 changed files), cubrid-testcases-private-ex `fc37d6c55a` (shell; [PR #5470](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5470), open, changes `issue_11161_volume` answers and adds `cbrd_27350`; it does not touch `cbrd_20644`). Both SHAs exist locally. |
| Builds | debug `179ecf35a1` (medium, shell, sql); release `179ecf35a1` (sql_by_cci) |
| Baseline | target `develop` `a76b0c0f68` = merge base `a76b0c0f689b3148eb70d63901817872bfbdd3ce` (observed 2026-12-04T20:20:20Z); `collect-base` exit 3, `verify` exit 3, all four suites `running` in run [47364552499](https://github.com/CUBRID/cubrid/actions/runs/47364552499) (`gh run view`: `queued`, `workflow_dispatch`): `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | FAILURE | validated | 3793 tests, 3760 passed, 3 failures, 0 errors, 30 skipped (shards 34, 35, 39 failed) |
| `test_sql` | FAILURE | **collection_failed** | *raw* `collect/failed.list`: 1 case (shard 03); jobs `sql / shard sql 03` and `sql / collect` failed; *raw* shard 03 `summary_info`: 2990 total, 1 fail |
| `test_sql_by_cci` (opt-in; the PR reports it) | FAILURE | validated | 17995 tests, 17994 passed, 1 failure, 0 errors (shard 03) |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | TC Merge Gate: "TC changes are not on TC develop yet" (run [47334378596](https://github.com/CUBRID/cubrid/actions/runs/47334378596/job/145045876836)). TC PR #5470 is open and not merged. This gate is separate from the regression suites. Finalize it at the merge handoff. |

Acquisition ledger: all shards of all four suites are `retained` (medium 1, shell 50, sql 10, sql_by_cci 10). The `test_sql` failure is in validation, not in acquisition. Binary budget: 0 of 536870912 bytes consumed; no binary artifacts were needed.

`test_sql` diagnostic (`integrity`, `identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/`. The plan (`raw/plan/plan.tsv`) gives shard 01 3562 cases. The same shard 01 mismatch occurred in the PR #8369, #8954, #8955, #8956, and #8958 analyses. It is a CI result-recording problem, not a failure of this PR. The 19 cases have no validated verdict.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` (shard 39) | `shell/_06_issues/_17_1h/cbrd_20644/cases/cbrd_20644.sh` | failure | `cbrd_20644-2`, `-5`, `-12`, `-15` NOK; in each `file.result`, value 13 of 30 is `nok` | uncomparable (no baseline) | probable PR-caused testcase breakage (TC not updated) | direct (bounded lead) | high |
| `test_shell` (shard 34) | `shell/_35_cherry/issue_21654_server_side_loaddb/tran_info/cases/tran_info.sh` | failure | `tran_info-2 : NOK`: in round 4, `table.log` line 11 lacks the loaddb identity (`cnt1=0`) (new signature `tran-info-2-non-loaddb-row`) | uncomparable | tracked flaky (CBRD-28598) | unlikely | medium |
| `test_shell` (shard 35) | `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | failure | `cbrd_28270-6 : NOK s1: busy sessions per worker changed from 11 10 10 10 ...: 20 s: 10 11 10 10` (signature `cbrd28270-s1-busy-sessions-per-worker-changed`) | uncomparable | new-bug candidate (S1 variant; rule covers S2 only) | unlikely | medium |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | 3× `show trace`: answer `SCAN (temp) > HASHJOIN > RUNTIME FILTER, BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` (signature `trace-hashjoin-vs-hash-probe`) | uncomparable | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* `failed.list`, JUnit) | same as the CCI row | uncomparable | new-bug candidate | unlikely | high |

Reconciliation: validated head failures 4 (shell 3, sql_by_cci 1), errors 0; *raw* test_sql failures 1. Shared with base 0, additional on head 0, uncomparable 4 (+1 raw), base-only 0, because there is no baseline.

## Analysis by cause

### A. `cbrd_20644.sh` reads the new `OOS` row of `spacedb` (probable PR-caused)

- **Observed (testcase at `fc37d6c55a`):** `analyze_result` extracts `Detailed space description for files`, moves `TEMP` rows aside, strips letters, and requires every remaining value to be `> 0` (`file.result`). The TC runs `spacedb` six times: `-p`, `-s -p`, `--size-unit=PAGE -p`, `--size-unit=PAGE -s -p`, `-p -S`, and `-s -p -S`. The NOK checks `2`, `5`, `12`, and `15` are the `file.result` checks of the four default-unit calls. The two `PAGE` calls pass. Each NOK `file.result` has 30 values, and the 13th is `nok`. That is the third row (6 values per row) and its third column.
- **Observed (engine diff `a76b0c0f68..179ecf35a1`):** `file_type_strings` gains `"OOS"` between `HEAP` and `SYSTEM` (`util_cs.c:1004`). `FILE_OOS` now maps to the new `SPACEDB_OOS_FILE` instead of `SPACEDB_HEAP_FILE` (`file_manager.c:12551-12553`, `storage_common.h`). So the third file row is now `OOS`.
- **Observed (history):** `cubrid-tcc history ... --suite test_shell` returns `UNKNOWN_HISTORY` (with gap reasons), but 1953 occurrences are indexed: 1952 PASS, and 1 FAIL, which is this run (id 247974, shard 39, engine `179ecf35a1`, testcase `fc37d6c55a`). The last pass was PR #8960 at 2026-12-04T19:51Z. `cubrid-tc-health` (cached snapshot) classifies it as `likely_new`.
- **Independent evidence (not this snapshot):** The self-review of this head ([report F1](code-review-pr8963-179ecf3/report.md)) ran the TC natively on a debug build of `179ecf35a1` with testcase `fc37d6c55`. It got the same 4 NOK out of 15. In an SA replay, the OOS row's `file_table_size` is 2 pages, printed as `0.0 M`. With `--size-unit=PAGE`, the same value prints as `2`.
- **Inference:** The PR moves OOS pages out of the `HEAP` row. The new `OOS` row has a 2-page file table that prints as `0.0` in the default unit, and the TC's `> 0` rule reports it as `nok`. The engine output is correct. The testcase needs an update.
- **Unknown:** No exact merge-base verdict exists for this case yet.
- **Falsifier:** `cbrd_20644` fails on merge-base `a76b0c0f68` (run 47364552499), or fails the same way on a head where the OOS row is absent.
- **Action:** Update `cbrd_20644` on `tc/pr-8963` as self-review F1 proposes: check the OOS row separately, as the TC already does for `TEMP`, or keep the `> 0` rule only for the `PAGE` calls. Commit it as `Revise testcase for cbrd_20644: ...` and push it. Then run CI again for the new head.

### B. `tran_info.sh`: tracked strict-flaky failure

- **Observed:** Round 4 of the second check (`tran_info-2`) reads `table.log` line 11. That line does not contain `'DBA' * 'loaddb' * 'root' * '<host>' * 71590` (`cnt1=0`, `found1=false`, `write_nok`). Earlier rounds matched every row.
- **Observed (history):** Chronicle has 1966 occurrences: 22 FAIL / 1944 PASS since 2026-10-14. Earlier failures came from 13 PRs and 6 runs without a PR. `cubrid-tc-health` (cached) classifies it as `flaky` (strict: PASS and FAIL on the same commit and configuration; 0.9% failure rate in 14 days). `cubrid-tcr` links it to CBRD-28598 (`tracks`, status `Develop`): "loaddb 실행 중 트랜잭션 목록에 loaddb가 아닌 행이 섞여 판정이 실패한다". `cubrid-tcr check`: `no_match` (no rule).
- **Inference:** The symptom (a row without the loaddb identity in the transaction list during loaddb) matches CBRD-28598. The PR does not touch loaddb or the transaction list.
- **Unknown:** The row's content (the retained message has the grep, not the full `table.log`).
- **Falsifier:** The case fails repeatedly on this head with every other condition unchanged.
- **Action:** None for this PR. CBRD-28598 tracks the fix.

### C. `cbrd_28270.sh`: S1 variant outside the known rule (new-bug candidate)

- **Observed:** Step 6 of S1 is NOK. Busy sessions per worker changed from `11 10 10 10` to `10 11 10 10` at 20 s and stayed so to 60 s. All S2 steps passed. `cubrid-tcr check`: `no_match`; the occurrence is recorded under signature `cbrd28270-s1-busy-sessions-per-worker-changed` (previous occurrence: PR #8958 run 47331733525). Rule `cbrd-28580-cbrd28270-s2-never-uneven` covers only the S2 signature.
- **Observed (history):** Chronicle has 244 occurrences since 2026-12-02: 129 FAIL / 115 PASS, on many develop-based PRs. Most failures have the S2 or an unclassified signature. `cubrid-tc-health` (cached) groups the testcase as `known_blocker` from the S2 rule. That grouping does not cover this S1 symptom.
- **Inference:** The PR changes only `spacedb` output and does not touch connection workers or epoll. The S1 rebalance check is probably timing-dependent, like S2.
- **Unknown:** Whether S1 is flaky or a connection-worker defect on develop (2 S1 occurrences so far).
- **Falsifier:** S1 fails only on heads that contain this PR's change.
- **Action:** `cubrid-jira-dup` found CBRD-28580 (Resolved; S2 only) as the closest issue. A link with relation `suspected` was recorded. File a `[TC][flaky]` sub-task under CBRD-28582 if S1 recurs. Approve or reject the proposed rule below.

### D. `cbrd_28239.sql`: `show trace` answer drift (new-bug candidate)

- **Observed:** `test_sql_by_cci` compares with `answers/cbrd_28239.answer` (no `.answer_cci` exists at `df5252a037`). The case and answer blobs at `df5252a037` (`95b248f8`, `fea5351a`) equal the local `origin/develop` ref. The *raw* `test_sql` shard 03 JUnit has the same diff. The merge base `a76b0c0f68` contains engine commit `9629301d02` (#8911, CBRD-28239).
- **Observed (history):** `cubrid-tcc history ... --suite test_sql`: `SEEN_BEFORE`, 49 FAIL / 2 PASS on 39 PRs. The only passes are on engine PR #8911 heads (`ac281f1009`). There is no Chronicle history for `test_sql_by_cci` (`unsupported_suite`). `cubrid-tcr check`: `known_job` (rule `sql-by-cci-every-branch-20270108`, no issue; its `not_covered` text does not describe this symptom). `cubrid-tc-health` (cached): `untriaged_repeated`. `cubrid-jira-dup candidate-find --json`: no matching issue (closest: CBRD-26719, CBRD-28634, CBRD-28184, all about other hash join or trace work).
- **Inference:** The answer of cubrid-testcases #4673 does not match the trace format of the develop engine. This PR does not touch the optimizer, hash join, or trace output.
- **Unknown:** Whether the answer or the engine is wrong (not bisected).
- **Falsifier:** The case passes on merge base `a76b0c0f68` with testcase `df5252a037`.
- **Action:** File a `[TC][seems-broken]` issue under CBRD-28582 (owner: CBRD-28239 / cubrid-testcases #4673). This is the same open action as the PR #8369 analysis.

### E. `test_sql` collection integrity (CI recording problem)

- **Observed:** See the `test_sql` diagnostic above. Job `sql / shard sql 01` succeeded.
- **Inference:** The shard 01 JUnit writer drops 19 PL/CSQL cases that `summary_info` reports as `ok`. This is independent of this PR.
- **Falsifier:** The 19 cases have a failure verdict in the shard 01 logs.
- **Action:** Track this in `cubrid-ci` or gha-ci separately. Until then, `test_sql` evidence for every PR stays unvalidated.

## Baseline comparison

`cubrid-ci collect-base` resolved target `develop` `a76b0c0f68` and merge base `a76b0c0f689b3148eb70d63901817872bfbdd3ce` for head `179ecf35a1` (discovery: all paginated exact-commit statuses and check runs; no repository-wide scan). The only candidate run is 47364552499 (`workflow_dispatch`, `queued`). It has a `test_medium` SUCCESS status, but `verify` reports all four suites as `running` with no validated summary. The result is `baseline: unavailable`. No case can be classified as `also_observed_on_base` or `additional_on_head`.

## Testcase history

`cubrid-tcc 0.3.0`. Sync `--run 47334819845 --suite test_shell --revisit-limit 0`: 3793 observations, 50 snapshots, 3 partial. `test_sql_by_cci` sync: `unsupported_suite`. `test_sql` was not synced for this run (collection failed), so the `cbrd_28239` query uses indexed history only. Every shell `history` result has `sync_hint` `--missing --since 2026-11-20T22:36:58Z --until 2026-11-25T01:56:09Z --suite shell`. This gap was recorded, not run.

| Testcase | Result | Selected occurrence | Earlier FAIL / PASS | Notes |
| --- | --- | --- | --- | --- |
| `cbrd_20644.sh` | `UNKNOWN_HISTORY` | id 247974, run 47334819845, shard 39, engine `179ecf35a1`, testcase `fc37d6c55a` | 0 / 1952 | first failure |
| `tran_info.sh` | `SEEN_BEFORE` | id 247969, shard 34, same revisions | 21 / 1944 (since 2026-10-14) | last earlier FAIL: PR #8703 run 47009686137 |
| `cbrd_28270.sh` | `SEEN_BEFORE` | id 247970, shard 35, same revisions | 128 / 115 (since 2026-12-02) | latest earlier FAILs: PRs #8052, #8958 |
| `cbrd_28239.sql` (`test_sql`) | `SEEN_BEFORE` | current run not indexed | 49 / 2 | passes only on #8911 `ac281f1009` |

Recurrence does not prove an identical root cause or PR independence. No retained bytes of earlier occurrences were compared, except for the S1 signature match recorded by `cubrid-tcr`.

## Registry records (`cubrid-tcr 0.2.1`)

Writes made by this analysis:

- `signature add` `tran-info-2-non-loaddb-row` (`tran_info.sh`, `--text "tran_info-2 : NOK"`). Rerunning `check --ci-attempt test_shell --record` attached this occurrence to it.
- `note` on `cbrd_20644.sh` (probable PR-caused OOS-row breakage, run 47334819845).
- `note` on `cbrd_28270.sh` (S1 occurrence on PR #8963) and `link CBRD-28580 --relation suspected`.
- `note` on `cbrd_28239.sql` (occurrence on PR #8963).
- `cubrid-tc-health refresh --wait`: completed at 2026-12-04T20:25:38Z.

Proposed rules (not added; need user approval):

- `cbrd_28239.sql` (suite `sql`), signature `trace-hashjoin-vs-hash-probe`: a known-issue rule after a `[TC][seems-broken]` JIRA issue exists.
- `cbrd_28270.sh`, signature `cbrd28270-s1-busy-sessions-per-worker-changed`: a known-issue rule if a tracking issue is filed for the S1 variant.

## Actions

1. **PR (blocking):** Fix `cbrd_20644` on `tc/pr-8963` (self-review F1), push it, and let `cubrid-pr-flow` run CI on the new head.
2. **Non-PR:** File `[TC][seems-broken]` for `cbrd_28239.sql` and, if S1 recurs, `[TC][flaky]` for `cbrd_28270` S1 under CBRD-28582.
3. **Evidence:** Analyze again after merge-base run 47364552499 completes, or after the next head's run, to get a validated comparison.
4. **Merge gate:** Finalize `Check TC PRs` at `/cubrid-pr-merge 8963` after TC PR #5470 is reviewed.

Evidence files (under the observation and `providers/github-actions/runs/47334819845/attempts/1/`): `test_shell/summary.json`, `test_shell/failures/*/{message.txt,diff.txt,metadata.json}`, `test_sql_by_cci/summary.json`, `test_sql_by_cci/failures/sql_13_issues_26_2h_cases_cbrd_28239_sql-0336b20995/`, `test_sql/raw/collect/failed.list`, `test_sql/raw/shards/{01,03}/`, `test_sql/raw/plan/{plan.tsv,split.meta}`.
