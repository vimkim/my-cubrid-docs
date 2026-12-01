# CI analysis — PR #8844 (CBRD-28051) at head `fe04a2e1a4` — WARNING REPORT

> **Warning:** The head observation is **incomplete**. `test_sql` collection failed an integrity check, so `report_mode.py` allows only a bounded warning report (`mode: warning`, `regression_conclusions_allowed: false`). This snapshot does not support a formal regression or root-cause verdict. The `test_shell` evidence below is fully validated, and the facts about it are reported as observations. The causal reading is labeled as an inference.

## Result

- **Red suite:** `test_shell` fails with 1 failure: `shell/_06_issues/_17_1h/cbrd_20145_1/cases/cbrd_20145_1.sh`, step `cbrd_20145_1-4` (histogram compare).
- **Observed:** The head histogram has one extra row, `HEAP_GET_MAXSLOTTED_RECLENGTH`, directly after `HEAP_CREATE` in the `CREATE TABLE` segment. `histogram.answer` does not have this row. The PR adds a client-to-server `heap_get_maxslotted_reclength ()` call to `check_min_record_size ()`. The exact merge base `26c69b7` passed this testcase with an identical testcase tree.
- **Inference (high confidence, PR relation `direct`):** The PR's new DDL-time network request changes the client request histogram that this test pins. This is not a known CI issue and not flaky history. 12 of the 52 earlier failures were sampled, and all of them fail at step `-1` or `-3` with no `MAXSLOTTED` row.
- **Next action:** Change the PR. Either update `histogram.answer` in `CUBRID/cubrid-testcases-private-ex` `tc/pr-8844` (TC PR #5283, currently empty) to include the new row, or cache or avoid the per-DDL server round trip in the engine. Then re-run `test_shell` on the new head. A `/run rerun` on the same head is not recommended.
- **Separate limitation:** `test_sql` (CI state `SUCCESS`) could not be validated. The same collector integrity error also occurs on the develop merge base. Shard `01` JUnit omits 19 PL/CSQL `_05_bug_fix` testcases that `summary_info` counts. This looks like a CI-harness or collector issue that is independent of the PR.
- **TC gate (separate from regression results):** `github-actions: Check TC PRs` fails with `TC Merge Gate FAILED — TC changes are not on TC develop yet`. This is the expected lifecycle gate while `cubrid-testcases` TC PR #4582 is open. It is deferred to the final merge handoff.

## Identity and scope

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#8844](https://github.com/CUBRID/cubrid/pull/8844), base `develop`, head `vimkim:CBRD-28051`, Draft |
| Pinned head | `fe04a2e1a40196a048a062b4a98bcfada99a3d64` |
| Merge base / target tip | `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` (target tip equals merge base, observed 2026-12-01T00:18:32Z) |
| Head run | [46458978180](https://github.com/CUBRID/cubrid/actions/runs/46458978180) attempt 1 |
| Base run | [46449850333](https://github.com/CUBRID/cubrid/actions/runs/46449850333) attempt 1 (builds from develop run 46414088503) |
| Requested suites | `test_medium`, `test_sql`, `test_shell`, `test_sql_by_cci` (`test_sql_by_cci` included because head reported it) |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`; `verify` and `collect-base` available |
| Head observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8844/fe04a2e1a4.../observations/20261201T001733.055739731Z-4071596-0` (collected 2026-12-01T00:17:40Z, collect exit 4, verify exit 3) |
| Base observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/26c69b7c69.../observations/20261201T002013.169629233Z-4098187-0` (collected 2026-12-01T00:20:47Z, baseline `partial_exact`) |
| Assessment | identity `established`, observation `incomplete`, manifest `validated`, requested_summaries `partial`, baseline `partial_exact` → `mode: warning`, `comparison_scope: none` |
| Testcase revisions (head) | shell `02fbbe0d3ba6` @ `tc/pr-8844` (private-ex); medium / sql_by_cci `ebe2fa565431` @ `tc/pr-8844` |
| Testcase revisions (base) | shell `6ca74aa74361` @ `develop`; medium / sql_by_cci `5d5d73558657` @ `develop` |
| Analysis date | 2026-12-01 (Asia/Seoul) |

## Suite states

| Suite | CI state | Collection | Summary | Head counts (tests / passed / failures / errors / skipped) | Base |
|---|---|---|---|---|---|
| `test_medium` | SUCCESS | completed | validated | 975 / 975 / 0 / 0 / 0 | validated, 975 pass |
| `test_shell` | **FAILURE** | completed | validated | 3735 / 3704 / **1** / 0 / 30 | validated, 3735 / 3705 / 0 / 0 / 30 |
| `test_sql` | SUCCESS | **collection_failed** | absent | — | collection_failed (same error) |
| `test_sql_by_cci` | SUCCESS | completed | validated | 17946 / 17946 / 0 / 0 / 0 | validated, 17943 pass |

Acquisition ledger: all `test_shell` shards (50) and the `test_medium` / `test_sql_by_cci` shards are `retained`. `test_sql` failed at result-identity validation. The diagnostic, verbatim in part, is `result identity mismatch: shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3557/0/0, JUnit 3538/0/0 passed/failed/skipped)`. The omitted cases are under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (`cbrd-27500`, `cbrd-27556` ×5, `cbrd-27584` ×2, `cbrd-27633` ×6, `cbrd-27634` ×2, `cbrd-27742` ×2, `cbrd-27927`). No binary-budget limitation was reported.

## Failure inventory (validated `test_shell` only)

| Suite | Testcase | Result | Observed signature | Baseline | Category | PR relation | Confidence |
|---|---|---|---|---|---|---|---|
| `test_shell` (shard 09, debug build `fe04a2e1a4`) | `shell/_06_issues/_17_1h/cbrd_20145_1/cases/cbrd_20145_1.sh` | failure | steps 1–3 OK, `cbrd_20145_1-4 : NOK`, `diff histogram.result histogram.answer failed`; extra result-only row `HEAP_GET_MAXSLOTTED_RECLENGTH` after `HEAP_CREATE` | `additional_on_head` (base shard 37 pass, identical TC tree) | answer mismatch caused by a new client request | `direct` | high (bounded by warning mode) |

Reconciliation: head failures 1 = additional_on_head 1 + also_observed_on_base 0 + uncomparable 0. base_only 0 for validated suites. `test_sql` is uncomparable on both sides.

## Evidence for the `test_shell` failure

**Observed (testcase source, `cubrid-testcases-private-ex@02fbbe0d3ba6`):**
- `cbrd_20145_1.sh` sets `communication_histogram=yes`. Scenario 2 runs `test2.sql` (`;.hist on`, `create table t1(id int)`, inserts, update, select, delete). It extracts every `Histogram of client requests` block, replaces digits with `0`, and compares the result to `histogram.answer` (step 4).
- `histogram.answer` lists `HEAP_CREATE` followed by `BTREE_FIND_UNIQUE` for the CREATE TABLE segment. It has no `HEAP_GET_MAXSLOTTED_RECLENGTH`.
- `git diff --name-only 6ca74aa7 02fbbe0d` is empty, and both commits have tree `ec2045458d37`. The tested TC tree is identical on head and base.

**Observed (engine source):**
- At head `fe04a2e1a4`, `src/object/schema_manager.c:13140` defines `check_min_record_size ()`. It calls `heap_get_maxslotted_reclength (max_record_size)` at line 13161 whenever the new fixed part is larger than the old one, which includes every CREATE TABLE. Its caller is at line 13409, in the template update path before install.
- `src/communication/network_interface_cl.c:1977` implements `heap_get_maxslotted_reclength ()` in CS mode as `net_client_request (NET_SERVER_HEAP_GET_MAXSLOTTED_RECLENGTH, ...)`. The histogram counts this request.
- At merge base `26c69b7`, the only client caller is `src/transaction/log_applier.c:9593`. So CSQL DDL did not issue this request before the PR.

**Observed (CI evidence):** `failures/shell_06_issues_17_1h_cbrd_20145_1_cases_cbrd_20145_1_sh-0d0ff4c7de/diff.txt` line 14 has `HEAP_GET_MAXSLOTTED_RECLENGTH ... <` (result only). In the same run, base shard 37 recorded `cbrd_20145_1.sh` as passed (`time=7.082`).

**Inference:** The new DDL-time request adds a histogram row. That is enough to fail step 4.

**Unknown:** The side-by-side diff also marks some `BTREE_FIND_UNIQUE` and `QM_QUERY_PREPARE` lines with `|`, where only the column padding differs. The CTP `compare_result_between_files` helper (`$init_path/init.sh`) is not available locally, so it is unknown whether its comparison is whitespace-insensitive. These padding differences can come from different digit counts after the `0`-substitution.

**Falsifier:** Add the `HEAP_GET_MAXSLOTTED_RECLENGTH` row to `histogram.answer` and keep the engine unchanged. If step 4 still fails, the padding lines are a second, independent difference. Also, if a develop-only build with the same TC tree produces the row, the inference is wrong.

**Next action:** Choose one fix and push a new head:
1. Update `histogram.answer` (and confirm the padding lines) in a non-empty private-ex `tc/pr-8844` PR (#5283 has 0 changed files). Reproduce locally with `cubrid-test-shell-run` on the PR build first.
2. Or avoid the extra round trip, for example by caching the server's max slotted record length on the client. This would keep the histogram unchanged and also saves one request per DDL.

## Testcase history (`cubrid-tcc 0.3.0`)

- Query: `cubrid-tcc history shell/_06_issues/_17_1h/cbrd_20145_1/cases/cbrd_20145_1.sh --suite test_shell --json` → `SEEN_BEFORE`, 1248 occurrences (52 FAIL, 1196 PASS).
- The current failure is indexed as execution `164062` (run 46458978180, shard 09, engine `fe04a2e1a4`, testcase `02fbbe0d3b`), which matches the pinned revisions. The one-run `sync-data --run 46458978180` attempt returned `operational_error: another Chronicle writer is active`. The run was already indexed, so the query used that index.
- All 52 earlier failures are PR runs (2026-10-14 to 2026-11-30, for example PR #8848, #8812, #8740, #8794, #8815, #8731). Retained JUnit bytes were inspected for 12 of them (executions 160554, 158999, 158724, 152859, 144389, 137658, 105040, 91416, 73497, 57777, 140221, 123333). All of them fail at step `-3` (lock compare) or `-1`. **None** fails at step `-4`, and none contains `HEAP_GET_MAXSLOTTED_RECLENGTH`.
- Flakiness assessment: The testcase is noisy at steps 1 and 3. However, the current symptom (step 4, extra request row) has no earlier occurrence. The history does not support a flaky explanation for this failure.
- Gap: `cubrid-tcr` reports `sync_hint: cubrid-tcc sync-data --missing --since 2026-11-17T02:00:02Z --until 2026-11-25T01:56:09Z --suite shell` (history status `UNKNOWN`). This was not run inline.

## Known-issue check (`cubrid-tcr 0.2.1`)

- `cubrid-tcr --json check --ci-attempt <head test_shell dir> --record` → verdict `no_match` ("no rule matched"), `record.result: no_single_match`, no candidates.
- No signature was added, because this symptom is new and not yet recurring. The earlier step 1 and step 3 shapes are a different signature, outside this PR's scope.

## JIRA duplicate check (`cubrid-jira-dup candidate-find --json`)

- `test_sql` JUnit-omission diagnostic: no matching issue. The top candidates (CBRD-28013, CBRD-27500, CBRD-27742, …) concern the cases' own engine bugs or `test_sql_by_cci` tracking, not the missing JUnit records.
- `cbrd_20145_1` histogram row: no matching issue (closest: CBRD-27108 "statistics answer updates", CBRD-25157). The failure is PR-related, so it is not a new-bug candidate.

## `cubrid-tcr` writes

- `note` added to `shell/_06_issues/_17_1h/cbrd_20145_1/cases/cbrd_20145_1.sh` (`test_shell`). It explains that step 4 pins the client request histogram and records the PR #8844 symptom. Ref: `CUBRID/cubrid#8844 run 46458978180`.
- Rules proposed: none.

## Actions (priority order)

1. **PR fix (blocking):** Make `cbrd_20145_1` step 4 pass on a new head, either with an answer update in private-ex `tc/pr-8844` or with an engine change that avoids the extra request. Then let `cubrid-pr-flow` start CI on the new head.
2. **Do not auto-rerun** run 46458978180. The failure is deterministic for this head.
3. **Collector / CI-harness follow-up (separate from the PR):** Investigate why the `test_sql` shard 01 JUnit omits 19 PL/CSQL `_05_bug_fix` cases that `summary_info` counts. This also happens on develop `26c69b7`. Until it is fixed, every `test_sql` collection stays `collection_failed`, and analyses stay in warning mode.
4. **TC gate:** The `Check TC PRs` merge gate stays red until TC PR #4582 (`cubrid-testcases`, open, review requested from hornetmj) merges. Handle it at the final merge handoff.

## Evidence files

- Head failure: `.../pr-8844/fe04a2e1a4.../providers/github-actions/runs/46458978180/attempts/1/test_shell/failures/shell_06_issues_17_1h_cbrd_20145_1_cases_cbrd_20145_1_sh-0d0ff4c7de/{message.txt,diff.txt,metadata.json}`
- Base pass: `.../commits/26c69b7c69.../providers/github-actions/runs/46449850333/attempts/1/test_shell/raw/shards/37/linux_shell_64bit_optdebug.xml`
- Working JSON (status, result, verify, base-result, base-verify, tcr-check, tcc-history, jira-dup): `~/.local/state/cubrid-pr-flow/runs/pr-8844-req164-work/`
