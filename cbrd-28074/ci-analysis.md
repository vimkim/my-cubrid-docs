# CI analysis (warning report): CUBRID/cubrid#8967 at 6fee3dfbf6

> **Warning:** `cubrid-ci verify` did not validate `test_sql` (`collection_failed`, integrity error). Thus `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`). The exact merge-base baseline is `unavailable`: merge-base run 47364552499 is still `queued`. This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files.

**Result:** Two testcases fail. No failure points to this PR.

1. `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` fails in `test_sql_by_cci` (validated) and in `test_sql` (*raw*). The `show trace` plan shape differs from the answer. The same answer drift occurs on 38 other develop-based PRs (Chronicle: 50 FAIL / 2 PASS since 2026-12-04). No JIRA issue tracks it. It is a new-bug candidate (testcase answer vs develop engine).
2. `shell/_06_issues/_26_2h/cbrd_27099/cases/cbrd_27099.sh` fails in `test_shell` (validated): `NOK setup failed` after a page-lock `READ` timeout on page `0|1601`. This is the known flaky testcase that CBRD-28593 (`[TC][flaky]`, `Develop`) tracks. Chronicle: 52 FAIL / 738 PASS, failures on 39 PRs.

This PR changes only how a parallel heap scan accounts OOS read time in the SQL trace (`src/query/scan_manager.{c,h}`, `src/query/parallel/px_scan/px_scan_trace_handler.cpp`) and adds an OOS unit test. It does not change plan selection or locking. `test_medium` passes (validated).

**Next action:** File a `[TC][seems-broken]` issue for `cbrd_28239.sql` under the December CI TC health EPIC (CBRD-28582), and fix the answer or the engine. Do not rerun automatically: `cbrd_28239.sql` fails on almost every develop-based head and has no `known` rule. The `test_sql` evidence is not validated. The standing automatic-rerun cap is 0. Analyze again after merge-base run 47364552499 completes, or after the `cbrd_28239` fix reaches `develop` and `tc/pr-8967`.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8967](https://github.com/CUBRID/cubrid/pull/8967) draft, `[CBRD-28074] Keep parallel scan OOS time within scan time in SQL trace`, head `6fee3dfbf6f5f1e11642e4d9309a34fbde35b765`, branch `CBRD-28074`, base `develop` |
| Changed files | `src/query/parallel/px_scan/px_scan_trace_handler.cpp`, `src/query/scan_manager.{c,h}`, `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/test_oos_read_time_bound.cpp` (`gh pr view --json files`) |
| Run | [47337186920](https://github.com/CUBRID/cubrid/actions/runs/47337186920) attempt 1; cubrid-ci-watch request 201 |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)` (in `~/.cargo/bin`, which is not on the default agent `PATH`); `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`, identity `established`; collected 2026-12-04T20:50:51Z (2026-12-05 05:50 Asia/Seoul) |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8967/6fee3dfbf6f5f1e11642e4d9309a34fbde35b765/observations/20261204T205042.173526325Z-4033206-0` |
| Testcases | `tc/pr-8967`: cubrid-testcases `517e5469e8` (medium, sql, sql_by_cci; PR #4745, draft, 0 changed files), cubrid-testcases-private-ex `5900d9fc77` (shell; PR #5474, draft, 0 changed files). Both failing testcases exist locally at these revisions. |
| Builds | `6fee3dfbf6` for every shard (debug for medium, shell, sql; release for sql_by_cci) |
| Baseline | target `develop` `a76b0c0f68` = merge base `a76b0c0f689b3148eb70d63901817872bfbdd3ce` (observed 2026-12-04T20:51:05Z); `collect-base` exit 3, `verify` exit 3, all four suites `running` in run [47364552499](https://github.com/CUBRID/cubrid/actions/runs/47364552499) (`gh run view`: `queued`, `workflow_dispatch`, created 2026-12-04T15:24:53Z): `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | FAILURE | validated | 3792 tests, 3761 passed, 1 failure, 0 errors, 30 skipped |
| `test_sql` | FAILURE | **collection_failed** | *raw* `collect/failed.list`: 1 case (shard 03); *raw* `summary_info`: shard 03 2990 total / 1 fail, all other shards 0 fail |
| `test_sql_by_cci` (opt-in; the PR reports it) | FAILURE | validated | 17995 tests, 17994 passed, 1 failure, 0 errors |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | TC merge gate. Both `tc/pr-8967` PRs are open drafts with 0 changed files. This is separate from the regression suites. Finalize it at the merge handoff (close the empty TC PRs). |

Acquisition ledger: all shards of all four suites are `retained` (medium 1, shell 50, sql 10, sql_by_cci 10). The `test_sql` failure is in validation, not in acquisition. Binary budget: 0 of 536870912 bytes consumed; no binary artifacts were needed.

`test_sql` diagnostic (`integrity`, `identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (`cbrd-27500`, `27556`, `27584`, `27633`, `27634`, `27742`, `27927`). The same shard 01 mismatch occurred in the PR #8954, #8955, #8956, #8958, #8369, #8963, and #8964 analyses. It is a CI result-recording problem, not a failure of this PR. The 19 cases have no validated verdict.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | 3× `show trace`: answer `SCAN (temp) > HASHJOIN > RUNTIME FILTER, BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` (`cubrid-tcr` signature `trace-hashjoin-vs-hash-probe`) | uncomparable (no baseline) | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* `failed.list`, `summary_info` `fail:1`; JUnit has 3 `hash_probe` lines) | same as the CCI row | uncomparable | new-bug candidate | unlikely | high |
| `test_shell` (shard 30) | `shell/_06_issues/_26_2h/cbrd_27099/cases/cbrd_27099.sh` | failure | `cbrd_27099-1 : NOK setup failed`; `ERROR: Your transaction (index 1, ...) timed out waiting on READ on page 0\|1601. You are waiting for user(s) (null) to release the page lock.` (`cubrid-tcr` signature `page-lock-read-timeout-setup`) | uncomparable (no baseline) | known flaky (CBRD-28593) | unlikely | high |

Reconciliation: validated head failures 2 (shell 1, sql_by_cci 1), errors 0; *raw* test_sql failures 1. Shared with base 0, additional on head 0, uncomparable 2 (+1 raw), base-only 0, because there is no baseline.

## Analysis by cause

### A. `cbrd_28239.sql`: `show trace` plan shape differs from the answer (new-bug candidate)

- **Observed:** `test_sql_by_cci` compares with `answers/cbrd_28239.answer` (the message names it). Each of the 3 `show trace` statements expects a `HASHJOIN` with `BUILD`/`PROBE` under a temp scan. The actual trace has `SCAN (hash_probe: #?)` and `SUBQUERY (uncorrelated) > HASH BUILD #?`. The testcase was added by cubrid-testcases `2d18e802e` (#4673, CBRD-28239, 2026-12-04 07:13Z, for engine PR #8911). The case and answer blobs at `517e5469e8` (`95b248f8`, `fea5351a`) equal the local `origin/develop` ref (`8cb80a604`). The merge base `a76b0c0f68` (2026-12-04 11:51Z) already contains #8911 (merged 07:14Z).
- **Observed (history):** `cubrid-tcc 0.3.0` `history sql/_13_issues/_26_2h/cases/cbrd_28239.sql --suite sql --json` returns `SEEN_BEFORE`: 52 occurrences, 50 FAIL / 2 PASS; failures in 40 runs on 39 PRs with different engine SHAs, first 2026-12-04T07:31Z. This run is indexed: occurrence 248038, run 47337186920, shard 03, FAIL, engine `6fee3dfbf6`, testcase `517e5469e8`, which matches the pinned revisions. The only 2 passes are engine PR #8911 runs on engine `ac281f1009` (runs 47280078480, 47282772480).
- **Observed (registry):** `cubrid-tcr 0.2.1` `check --ci-attempt ... test_sql_by_cci --record`: `known_job` (rule `sql-by-cci-every-branch-20270108`, no tracking issue; its `not_covered` text does not describe this symptom). There are no links and no rules for the testcase. Signature `trace-hashjoin-vs-hash-probe` and notes from 7 earlier analyses (first on 2026-12-04, then PRs #8955, #8956, #8958, #8369, #8963, #8964) describe this drift. `cubrid-jira-dup candidate-find --json` found no matching issue. The closest candidates are CBRD-26719, CBRD-28112, CBRD-27314, CBRD-28634, CBRD-27821, CBRD-28454, CBRD-28636, and CBRD-25717, which are about hash join behavior or CCI answers in general, not this answer. `cubrid-tc-health pr 8967 --no-fallback` (cached snapshot, generated 2026-12-04T20:52:36Z) classifies it as `untriaged_repeated`, with no tracking issue.
- **Inference:** The #4673 answer does not match the trace format of the current develop engine. This PR changes only the OOS time accounting of a parallel heap scan's trace. It does not change plan selection or the hash join trace node shape.
- **Unknown:** Whether the answer or the engine is wrong, and which commit made the difference (not bisected). No exact merge-base result exists yet.
- **Falsifier:** The case passes on `develop` `a76b0c0f68` with testcase `517e5469e8` (merge-base run 47364552499), or passes on a rerun of this head.
- **Action:** File a `[TC][seems-broken]` JIRA issue under CBRD-28582 and fix the answer or the engine (owner of cubrid-testcases #4673 / CBRD-28239). Approve or reject the proposed rule below.

### B. `cbrd_27099.sh`: setup fails with a page-lock `READ` timeout (known flaky, CBRD-28593)

- **Observed:** Shard 30 `message.txt` shows `cbrd_27099-1 : NOK setup failed` after the 14th setup statement fails with `timed out waiting on READ on page 0|1601 ... (null) to release the page lock`. The testcase exists at private-ex `5900d9fc77`.
- **Observed (history):** `cubrid-tcc history ... --suite shell`: `SEEN_BEFORE`, 790 occurrences; 49 FAIL runs / 665 PASS runs, failures on 39 PRs since 2026-11-26. `cubrid-tcr check` history: 52 failures / 738 passes, 48 on `develop`. Passes on many develop-based PRs within the last 2 hours (#8950, #8957, #8369, #8960, #8963) show that the case passes intermittently on current develop.
- **Observed (registry):** `cubrid-tcr check --ci-attempt ... test_shell --record`: `no_match` (no rule), record `added` to signature `page-lock-read-timeout-setup`. The testcase has a `tracks` link to CBRD-28593 (`[TC][flaky] cbrd_27099.sh: ...`, status `Develop`). `cubrid-jira-dup candidate-find --json` ranks CBRD-28593 first. `cubrid-tc-health` (cached): `flaky`, tracking issue CBRD-28593.
- **Inference:** This is the tracked flaky failure. This PR does not change locking, page latching, or DML.
- **Unknown:** The exact cause of the page-lock wait. CBRD-28593 owns it.
- **Falsifier:** The case fails repeatedly on heads that contain this PR and passes on heads without it.
- **Action:** None for this PR. CBRD-28593 tracks the fix. No `known` rule covers it, so it still blocks an automatic rerun.

### C. `test_sql` collection integrity (CI recording problem)

- **Observed:** See the `test_sql` diagnostic above. Shard 01 `summary_info` reports 0 failures.
- **Inference:** The shard 01 JUnit writer drops 19 PL/CSQL cases that `summary_info` reports. This is independent of this PR.
- **Falsifier:** The 19 cases have a failure verdict in the shard 01 JUnit or logs.
- **Action:** Track it in the CI workflow (it blocks `cubrid-ci` validation of `test_sql` on every PR).

## Baseline comparison

Head pins: PR #8967, head `6fee3dfbf6`. Target `develop` tip `a76b0c0f68` equals the merge base. Discovery used the exact-commit statuses and check runs. Selected baseline run 47364552499 has all four suites `running` (GitHub: `queued`). Baseline: **unavailable**. No head failure is classified `also_observed_on_base` or `additional_on_head`.

## Testcase history

`cubrid-tcc 0.3.0`. `sync-data --run 47337186920 --suite shell --revisit-limit 0` (50 snapshots inserted, 1 partial, 3 unavailable files) and `--suite sql` (10 inserted, 2 partial) completed. The selected occurrences are 248015 (`cbrd_27099`, shell shard 30) and 248038 (`cbrd_28239`, sql shard 03); both match the pinned engine and testcase SHAs. `test_sql_by_cci` has no Chronicle suite, so its history is unavailable. `cubrid-tcr` gave a `sync_hint` for shell (`--missing --since 2026-11-20T22:36:58Z --until 2026-11-25T01:56:09Z`); this gap was not synced. See the history bullets in sections A and B. History does not change the report mode or establish causality.

## `cubrid-tcr` writes and proposals

- `check --record` on `test_shell`: occurrence added to signature `page-lock-read-timeout-setup` for `cbrd_27099.sh`.
- `note` on `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` (`test_sql`): PR #8967 occurrence, same drift, no JIRA match, merge base queued. A second `note` corrects its PR count (39 PRs, 40 runs).
- No signature or link was added: `cbrd_28239` already has `trace-hashjoin-vs-hash-probe`; `cbrd_27099` already has its signature and the CBRD-28593 link.
- `cubrid-tc-health refresh --wait`: completed (generated 2026-12-04T20:55:03Z).
- **Proposed rule (not approved):** a `cubrid-tcr rule add` that marks `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` (suites `sql` and `sql_by_cci`, signature `trace-hashjoin-vs-hash-probe`) as a known issue, after a tracking JIRA issue exists. The user must approve it.
- **Proposed rule (not approved):** a `cubrid-tcr rule add` that marks `shell/_06_issues/_26_2h/cbrd_27099/cases/cbrd_27099.sh` (signature `page-lock-read-timeout-setup`) as known, with issue CBRD-28593. The user must approve it.

## Actions

1. File a `[TC][seems-broken]` issue for `cbrd_28239.sql` (CBRD-28582 EPIC), then fix the answer or the engine.
2. Decide on the two proposed rules.
3. Analyze again after merge-base run 47364552499 completes. Rerun CI only with explicit approval.
4. Merge handoff: the failures are PR-unrelated (`cubrid-tc-health`: `likely_new` 0, `force_merge_eligible: true`, cached). Once reviews pass, use `/cubrid-pr-merge 8967` (force-merge path with `cubrid-tc-health` evidence). Close the empty TC PRs (#4745, #5474) at the handoff.

## Evidence files

- Head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8967/6fee3dfbf6f5f1e11642e4d9309a34fbde35b765/` (`providers/github-actions/runs/47337186920/attempts/1/{test_medium,test_shell,test_sql_by_cci}/summary.json`; `test_shell/failures/shell_06_issues_26_2h_cbrd_27099_cases_cbrd_27099_sh-c4babc8f81/`; `test_sql_by_cci/failures/sql_13_issues_26_2h_cases_cbrd_28239_sql-0336b20995/`; `test_sql/raw/collect/failed.list`, `test_sql/raw/shards/03/`)
- Baseline observation: `~/.local/share/cubrid-ci-data/` commit `a76b0c0f68` (running, no validated summary)
- Analysis scratch: `~/.local/state/cubrid-pr-flow/runs/analysis-8967-req201/`
- Machine-readable summary: `~/.local/state/cubrid-pr-flow/runs/pr-8967-6fee3dfbf6-req-201-analysis-summary.json`
