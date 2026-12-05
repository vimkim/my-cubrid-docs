# CI analysis (warning report): CUBRID/cubrid#8955 at d18c8250ac

> **Warning:** `cubrid-ci verify` did not validate `test_sql` (`collection_failed`, integrity error on shard 01). So `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`, `comparison_scope: none`). The exact merge-base baseline is `unavailable`: merge base `7c02f03bcb` has no exact-commit gha-ci status for any suite. This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files.

**Result:** Three testcases fail. None of them has a known link to this PR.

- `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` fails in `test_sql_by_cci` (validated) and in `test_sql` (*raw*). The `show trace` plan shape differs from the answer. This is the same drift as in the analysis of the earlier head `410e32dfd9` ([ci-analysis.md](ci-analysis.md)). No JIRA issue tracks it, so it is a new-bug candidate.
- `shell/_06_issues/_15_1h/bug_bts_14565/cases/bug_bts_14565.sh` errors: `csql` dumps core in `is_label_allowed` (`sensitivity_label.cpp:1040`) during `DROP`. The same stack occurs on develop (engine `8af5558c64`) and on 16 PRs since 2026-12-03. No issue tracks it, so it is a new-bug candidate.
- `shell/_06_issues/_26_2h/cbrd_27099/cases/cbrd_27099.sh` fails with `NOK setup failed`: a READ page-latch timeout. It is a known flaky testcase that [CBRD-28593](https://jira.cubrid.org/browse/CBRD-28593) (`[TC][flaky]`, Develop) tracks.

The PR changes only `file_tracker_item_reuse_heap ()` in `src/storage/file_manager.c` (it checks the dropped-file entry against the global oldest visible MVCCID) and an OOS unit test. All three signatures also occur on develop engines that are ancestors of the merge base, with equal testcase files.

**Next action:** Do not rerun automatically. `cbrd_28239.sql` fails almost every time (92 FAIL / 2 PASS), so a rerun will reproduce it, and `bug_bts_14565.sh` is a crash with no tracking issue. File `[TC][seems-broken]` issues for `cbrd_28239.sql` and for the `bug_bts_14565.sh` `csql` crash, and decide on the proposed `cubrid-tcr` rules. Run CI again after the `cbrd_28239` fix is in `develop` and in `tc/pr-8955`.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8955](https://github.com/CUBRID/cubrid/pull/8955) draft, `[CBRD-27982] Reuse a dropped heap file only after older transactions end`, head `d18c8250ac60222a83442c0bd021f08007cc1573`, base `develop` |
| Changed files | `src/storage/file_manager.c` (+11/−6), `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/test_oos_real_vacuum_server.cpp` (local `git diff 7c02f03bcb d18c8250ac`) |
| Run | [47491120789](https://github.com/CUBRID/cubrid/actions/runs/47491120789) attempt 1 (`issue_comment`, created 2026-12-05T06:51:52Z, completed 07:39:07Z); cubrid-ci-watch request 210 |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`; `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`, identity `established`; collected 2026-12-05T07:40:49Z (16:40 KST) |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8955/d18c8250ac60222a83442c0bd021f08007cc1573/observations/20261205T074044.054230351Z-1936700-0` |
| Testcases | `tc/pr-8955`: cubrid-testcases `72c1145de59b2da1a576155fc525ce174205872b` (medium, sql, sql_by_cci), cubrid-testcases-private-ex `c42c4ad2d5fc72516b89dec8dc3a3ffcf20958eb` (shell); all failing testcases exist locally at these commits |
| Builds | debug `d18c8250ac` (medium, shell, sql); release `d18c8250ac` (sql_by_cci) |
| Baseline | target `develop` `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` = merge base (observed 2026-12-05T07:41:15Z); `collect-base` exit 3, `verify` exit 3, all four suites `not_observed`: `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | FAILURE | validated | 3794 tests (3764 run), 3762 passed, 1 failure, 1 error, 30 skipped; jobs `shard shell 00` and `shard shell 15` failed |
| `test_sql` | FAILURE | **collection_failed** | *raw* `collect/failed.list`: 1 case (shard 03); job `shard sql 03` failed, other shards succeeded; *raw* shard totals 17979 of 17998 planned (`plan/split.meta`) |
| `test_sql_by_cci` (opt-in; the PR reports it) | FAILURE | validated | 17998 tests, 17997 passed, 1 failure, 0 errors |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | TC merge gate ([run 47491096094](https://github.com/CUBRID/cubrid/actions/runs/47491096094)): "TC changes for this PR are not on TC develop yet." This is the TC isolation gate, separate from the regression suites. Finalize it at the merge handoff. |

Acquisition ledger: every shard of every suite is `retained` (medium 1, shell 50, sql 10, sql_by_cci 10). The `test_sql` failure is in validation, not in acquisition. The binary budget was not used (0 of 536870912 bytes).

`test_sql` diagnostic (`integrity`, `identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (`cbrd-27500`, `27556`, `27584`, `27633`, `27634`, `27742`, `27927`). `raw/shards/01/summary_info` has 3562 `:ok` lines and a `total:3543` header. This is the same CI result-recording problem as on the earlier head and on many other PRs (see [ci-analysis.md](ci-analysis.md), cause B). The PR does not touch PL/CSQL or the CI harness. The 19 cases have no validated verdict.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` (shard 15) | `shell/_06_issues/_15_1h/bug_bts_14565/cases/bug_bts_14565.sh` | error | `NOK server crash!`; `csql` core, `is_label_allowed` ← `sensitivity_label_drop_of_dropped_class` (`sensitivity_label.cpp:1040`) ← `sm_delete_class_mop` (`schema_manager.c:13965`) ← `db_drop_class_ex` ← `do_drop` (`cubrid-tcr` signature `sensitivity-label-drop-class-crash`) | uncomparable (no baseline) | new-bug candidate (client crash) | unlikely | high |
| `test_shell` (shard 00) | `shell/_06_issues/_26_2h/cbrd_27099/cases/cbrd_27099.sh` | failure | `NOK setup failed`; `timed out waiting on READ on page 0\|1153` (signature `page-lock-read-timeout-setup`) | uncomparable (no baseline) | known flaky (CBRD-28593) | unlikely | medium |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | 3× `show trace`: answer `SCAN (temp) > HASHJOIN > RUNTIME FILTER, BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` | uncomparable (develop has no baseline for this suite) | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* `failed.list`; JUnit `failures=1`) | same as the CCI row (signature `trace-hashjoin-vs-hash-probe`) | uncomparable | new-bug candidate | unlikely | high |

Reconciliation: validated head failures 2 (shell 1, sql_by_cci 1), validated errors 1 (shell). *Raw* `test_sql` failures 1. Shared with base 0, additional on head 0, uncomparable 3 (+1 raw), base-only 0, because there is no baseline.

## Analysis by cause

### A. `bug_bts_14565.sh`: `csql` crash in `sensitivity_label_drop_of_dropped_class` during DROP (new-bug candidate)

- **Observed:** `csql -u dba $dbname -i 2.sql` gets a segmentation fault. The core analyzer reports `Core dumped in is_label_allowed at src/object/sensitivity_label.cpp:1040`, from `sm_delete_class_mop` during `DROP`. The crash is in the client process (`PROCESS NAME: [csql]`), not in `cub_server`.
- **Observed (history):** `cubrid-tcc 0.3.0` `history ... --suite shell` returns `SEEN_BEFORE`: 22 ERROR / 2017 PASS on 16 PRs plus develop, first on 2026-12-03T14:54Z (PR #8853, engine `94919ad8c3`). Develop dispatch run 47364542508 shard 11 (Chronicle execution 249156, engine `8af5558c64`, testcase `57e5665dbe`, branch `develop`) has the same `NOK server crash!` and the same `is_label_allowed at src/object/sensitivity_label.cpp:1040` frames in its retained JUnit. Engine `8af5558c64` is an ancestor of the merge base `7c02f03bcb`. The testcase directory tree (`500bb87123`) is equal at `c42c4ad2d5` and `57e5665dbe`.
- **Observed (registry):** `cubrid-tcr check --ci-attempt ... test_shell`: `no_match` (no rule); `--record` attached signature `sensitivity-label-drop-class-crash`. A suspected link to CBRD-27358 (Sensitivity Label feature, Resolved) exists. `cubrid-jira-dup candidate-find --json` found no tracking issue; nearest are CBRD-27359, CBRD-27420, CBRD-27421 (Resolved feature issues) and CBRD-28440 (Confirmed, label output in DESC/SHOW COLUMNS), which do not describe this crash. `cubrid-tc-health pr 8955` (cached snapshot) classifies it as `lax_flaky`, action `RERUN`.
- **Inference:** The crash comes from the develop sensitivity-label code on the client DROP path. It occurs in about 1% of runs. The PR changes only server-side heap-file reuse, which the client crash site does not call.
- **Unknown:** The exact null or stale access at line 1040, and why it occurs intermittently.
- **Falsifier:** The crash does not occur on develop engines after more runs, or it occurs only with this PR's change to `file_tracker_item_reuse_heap ()`.
- **Action:** File a `[TC][seems-broken]` or bug issue for the sensitivity-label DROP crash (owner of the Sensitivity Label feature, CBRD-27358). Decide on the proposed rule below.

### B. `cbrd_27099.sh`: READ page-latch timeout in setup (known flaky, CBRD-28593)

- **Observed:** In the setup, a DML statement fails with `timed out waiting on READ on page 0|1153. You are waiting for user(s) (null) to release the page lock.` The script reports `NOK setup failed`.
- **Observed (history):** 72 FAIL / 771 PASS on 46 PRs plus develop since 2026-11-26. Develop dispatch runs 47364638358 and 47364648260 shard 48 (Chronicle executions 250237 and 250117, engines `50c23980cd` and `6e7ea8c6db`, both ancestors of `7c02f03bcb`) have the same `NOK setup failed` with `timed out waiting on READ on page 0|1601`. The testcase directory tree (`fac96ba788`) is equal at `c42c4ad2d5` and `827c2a4617`.
- **Observed (registry):** `cubrid-tcr`: `no_match` (no rule); `--record` attached signature `page-lock-read-timeout-setup`; link `tracks` CBRD-28593 (`[TC][flaky]`, Develop). `cubrid-tc-health` (cached): `flaky`, `RERUN`.
- **Inference:** This is the flaky page-latch timeout that CBRD-28593 tracks. The PR makes heap-file reuse more conservative (a new file can be allocated instead). There is no evidence that this changes latch waits in this testcase. The page ID differs (0|1153 against 0|1601), so the matching symptom does not prove the same page or root cause.
- **Falsifier:** The timeout rate on PR #8955 heads is clearly higher than the develop rate (about 8%), or the timed-out page belongs to a reused heap file.
- **Action:** None for this PR. CBRD-28593 tracks the fix.

### C. `cbrd_28239.sql`: `show trace` plan shape differs from the answer (new-bug candidate)

- **Observed:** `test_sql_by_cci` compares the output with `answers/cbrd_28239.answer`. Each of three `show trace` statements expects `HASHJOIN` with `BUILD`/`PROBE` under a temp scan. The actual trace has `SCAN (hash_probe: #?)` and `SUBQUERY (uncorrelated) > HASH BUILD #?`. The case blob (`95b248f803`) and answer blob (`fea5351ae1`) at `72c1145de5` are equal to develop `2d18e802e1` (cubrid-testcases #4673, CBRD-28239, for engine PR #8911).
- **Observed (history):** `SEEN_BEFORE`: 92 FAIL / 2 PASS on 50 PRs plus develop since 2026-12-04T07:31Z. The only passes are PR #8911 runs on engine `ac281f1009` (last 2026-12-04T06:51Z). Develop push or dispatch runs fail on engines `9629301d02` (the #8911 merge commit) and `7ec8a510cd`, both ancestors of `7c02f03bcb`. Develop execution 249682 retains only `failed.list` (`03 sql/_13_issues/_26_2h/cases/cbrd_28239.sql`), not the diff, so the symptom match on develop is by case, not by diff text. Earlier PR analyses ([ci-analysis.md](ci-analysis.md), cubrid-tcr notes 109–116) recorded the same diff on many PRs.
- **Observed (registry):** `test_sql_by_cci`: `known_job` (rule `sql-by-cci-every-branch-20270108`, no tracking issue; its `not_covered` text does not describe this symptom). `check --case ... --suite test_sql`: `no_match`. `cubrid-jira-dup` found no tracking issue (nearest CBRD-28112, CBRD-26719, CBRD-27696, CBRD-28412 are about hash join behavior). `cubrid-tc-health` (cached): `untriaged_repeated`, `TRIAGE_AND_REGISTER`.
- **Inference:** The #4673 answer does not match the trace format of the current develop engine. The PR does not touch the optimizer, hash join, or trace output.
- **Unknown:** Whether the answer or the engine is wrong, and which develop commit made the difference (not bisected).
- **Falsifier:** The case passes on develop `7c02f03bcb` with testcase `72c1145de5`.
- **Action:** File a `[TC][seems-broken]` JIRA issue under the December CI TC health EPIC (CBRD-28582) and fix the answer or the engine (owner of cubrid-testcases #4673 / CBRD-28239).

### D. `test_sql` shard 01 JUnit/summary_info mismatch (CI recording problem)

See the diagnostic under [Suites](#suites) and cause B of [ci-analysis.md](ci-analysis.md). Until CI infrastructure fixes it, `cubrid-ci` cannot validate `test_sql`, and every PR analysis stays a warning report.

## Baseline comparison

`collect-base` resolved target `develop` `7c02f03bcbb62165edde8970b5f4dce16ea41f6a`, which is also the merge base (observed 2026-12-05T07:41:15Z). Discovery used all exact-commit statuses and check runs, without a repository-wide scan. It found no gha-ci status for any requested suite, so all four suites are `not_observed`: `baseline: unavailable`. No head failure is classified as shared or additional. `test_sql_by_cci` has no develop baseline by design. The develop evidence in causes A–C is Chronicle history on ancestor engines, not the exact merge-base comparison.

Baseline observation: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/7c02f03bcbb62165edde8970b5f4dce16ea41f6a/observations/20261205T074230.930483275Z-1958138-0`.

## Testcase history scope

`cubrid-tcc 0.3.0`. `sync-data --run 47491120789 --revisit-limit 0` for `shell` (50 snapshots inserted, 2 partial, 14 unavailable files) and for `sql` (10 snapshots inserted, 2 partial, 3 unavailable files); `missing_remaining` 3452 in both. Selected occurrences: shell execution 253377 (`bug_bts_14565`, shard 15, ERROR), 253362 (`cbrd_27099`, shard 00, FAIL), and sql execution 253415 (`cbrd_28239`, shard 03, FAIL), all with engine `d18c8250ac`. `cubrid-tcr` gives the sync hint `--missing --since 2026-11-21T08:10:08Z --until 2026-11-25T01:56:09Z --suite shell`; it was not run. That gap is before the first failure of `bug_bts_14565` and `cbrd_28239`, but it can hide earlier `cbrd_27099` failures. History for `test_sql_by_cci` is not available (no Chronicle suite). History does not establish identical root causes or exempt the PR from CI requirements.

## Registry writes and proposals

Writes done (then `cubrid-tc-health refresh --wait`, completed 2026-12-05T07:45:26Z):

- `cubrid-tcr check --ci-attempt ... test_shell --record`: signatures `page-lock-read-timeout-setup` (`cbrd_27099.sh`) and `sensitivity-label-drop-class-crash` (`bug_bts_14565.sh`) recorded for this run.
- `cubrid-tcr check --ci-attempt ... test_sql_by_cci --record`: `known_job`; no signature recorded (the signature exists only for suite `sql`).
- `cubrid-tcr note` on `cbrd_27099.sh` (`shell`), `bug_bts_14565.sh` (`shell`), and `cbrd_28239.sql` (`sql`): this occurrence, the develop ancestor evidence, and the `cubrid-jira-dup` result.

Proposed rules (not added; each needs user approval through `cubrid-tcr rule add` without `--yes` first):

- `cbrd_28239.sql` (`test_sql`), signature `trace-hashjoin-vs-hash-probe`: `known` after a JIRA issue is filed (same proposal as in the PR #8954, #8964, and #8903 analyses).
- `bug_bts_14565.sh` (`test_shell`), signature `sensitivity-label-drop-class-crash`: `known` after a tracking issue is filed.
- `cbrd_27099.sh` (`test_shell`), signature `page-lock-read-timeout-setup`: `known` linked to CBRD-28593.

## Actions

1. File a `[TC][seems-broken]` issue for `cbrd_28239.sql` and fix the answer or the engine.
2. File an issue for the `bug_bts_14565.sh` `csql` crash in `sensitivity_label_drop_of_dropped_class`.
3. Decide on the three proposed `cubrid-tcr` rules.
4. Run CI again after the `cbrd_28239` fix is in `develop` and `tc/pr-8955`. A shell-only `/run rerun 47491120789` can clear the two shell failures, but `test_sql` and `test_sql_by_cci` will stay red.
5. Fix the `test_sql` shard 01 JUnit/summary_info mismatch in CI infrastructure (it repeats on many PRs).
6. `Check TC PRs`: finalize the TC PR at the merge handoff.

## Evidence files

- Head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8955/d18c8250ac60222a83442c0bd021f08007cc1573/providers/github-actions/runs/47491120789/attempts/1/` (`test_shell/summary.json`, `test_shell/failures/shell_06_issues_15_1h_bug_bts_14565_cases_bug_bts_14565_sh-5e61908999/`, `test_shell/failures/shell_06_issues_26_2h_cbrd_27099_cases_cbrd_27099_sh-c4babc8f81/`, `test_sql_by_cci/summary.json`, `test_sql_by_cci/failures/sql_13_issues_26_2h_cases_cbrd_28239_sql-0336b20995/`, `test_sql/raw/collect/failed.list`, `test_sql/raw/shards/01/summary_info`, `test_sql/raw/shards/03/linux_sql_64bit_optdebug.xml`, `test_sql/raw/plan/split.meta`)
- Baseline observation: see [Baseline comparison](#baseline-comparison).
- Chronicle executions: 253362, 253377, 253415 (this run); 249156, 250117, 250237, 249682 (develop).
