# CI analysis (warning report): CUBRID/cubrid#8958 at 07b141210b

> **Warning:** `cubrid-ci verify` did not validate `test_sql` (`collection_failed`, integrity error in shard 01 JUnit). Thus `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`, `comparison_scope: none`). The exact merge-base baseline is `unavailable`: no CI is observed on merge base `7c02f03bcb`. This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files.

**Result:** Three testcases fail. All three also fail on many unrelated develop-based PRs, and two of them also fail on develop push runs. The PR changes only `src/storage/oos_file.cpp` and one OOS unit test.

- `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` fails in `test_sql_by_cci` (validated) and in `test_sql` (*raw*). The `show trace` plan shape differs from the answer. This is the same answer drift as in the previous analysis of this PR ([ci-analysis.md](ci-analysis.md), head `9e26fa7f27`). It now has 85 FAIL / 2 PASS on 50 PRs and on develop push runs, including the CBRD-28239 engine commit `9629301d02`. No JIRA issue tracks it. New-bug candidate (testcase answer vs develop engine). PR relation: unlikely.
- `shell/_06_issues/_15_1h/bug_bts_14565/cases/bug_bts_14565.sh` errors in `test_shell` (validated): a `csql` core in `is_label_allowed` / `sensitivity_label_drop_of_dropped_class` (`sensitivity_label.cpp:1040`) during `DROP`. The same stack occurs on PRs #8973 and #8975. The testcase is intermittent (19 ERROR / 2012 PASS on 14 PRs since 2026-12-03). No JIRA issue tracks it. New-bug candidate (client crash after the Sensitivity Label merge). PR relation: unlikely.
- `shell/_06_issues/_26_2h/cbrd_27099/cases/cbrd_27099.sh` fails in `test_shell` (validated): setup times out on a page lock. This is a known flaky testcase, tracked by CBRD-28593 (`Develop`). It has 70 FAIL / 765 PASS on 45 PRs and fails on develop push runs. PR relation: unlikely.

**Next action:** Do not rerun automatically. `cbrd_28239` fails on almost every develop-based head, so a rerun cannot make `test_sql` or `test_sql_by_cci` green. No failure has a `known` rule, and the `test_sql` evidence is not validated. Triage `cbrd_28239.sql` and `bug_bts_14565.sh` under the December CI TC health EPIC (CBRD-28582). Run CI again after the `cbrd_28239` fix reaches `develop` and `tc/pr-8958`.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8958](https://github.com/CUBRID/cubrid/pull/8958) draft, `[CBRD-28036] Check interrupts while waiting for OOS growth lock`, head `07b141210bf374bbe5df98f7f17701f0728b22d7`, base `develop` |
| Changed files | `src/storage/oos_file.cpp`, `unit_tests/oos/test_oos_growth_sweep.cpp` (3 commits; rebased onto develop `7c02f03bcb`) |
| Run | [47478533501](https://github.com/CUBRID/cubrid/actions/runs/47478533501) attempt 1 (event `issue_comment`, created 2026-12-05T04:25:05Z, `completed`/`failure`); cubrid-ci-watch request 205 |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)` (in `~/.cargo/bin`, not on the default agent `PATH`); `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`, identity `established`; collected 2026-12-05T05:30:16Z |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8958/07b141210bf374bbe5df98f7f17701f0728b22d7/observations/20261205T053010.322236644Z-1516518-0` |
| Testcases | `tc/pr-8958`: cubrid-testcases `44023b4d28` (medium, sql_by_cci), cubrid-testcases-private-ex `9cc35df060` (shell); all failing testcases exist locally at those SHAs |
| Builds | debug `07b141210b` (medium, shell); release `07b141210b` (sql_by_cci) |
| Baseline | target `develop` `7c02f03bcb`, merge base `7c02f03bcb` (observed 2026-12-05T05:30:52Z); `collect-base` exit 3, `verify` exit 3, all four suites `not_observed`: `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | FAILURE | validated | 3794 tests, 3762 passed, 1 failure, 1 error, 30 skipped |
| `test_sql` | FAILURE | **collection_failed** | *raw* `collect/verdict`: `fail`; *raw* `collect/failed.list`: 1 case (shard 03, `cbrd_28239.sql`) |
| `test_sql_by_cci` (opt-in; the PR reports it) | FAILURE | validated | 17998 tests, 17997 passed, 1 failure, 0 errors |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | TC merge gate (run [47478504380](https://github.com/CUBRID/cubrid/actions/runs/47478504380/job/145543565954)). This is separate from the regression suites. Finalize it at the merge handoff. |

Acquisition ledger: all shards of all four suites are `retained` (medium 1, shell all, sql 10, sql_by_cci 10). The `test_sql` failure is in validation, not in acquisition. Binary budget: 0 of 536870912 bytes consumed; no binary artifacts were needed.

`test_sql` diagnostic (`integrity`, `identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (`cbrd-27500`, `27556`, `27584`, `27633`, `27634`, `27742`, `27927`). This is the same shard 01 mismatch as in the previous analysis of this PR and in the PR #8955 and #8956 analyses. It is a CI result-recording problem, not a failure of this PR. The 19 cases have no validated verdict.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | 3× `show trace`: answer `SCAN (temp) > HASHJOIN > RUNTIME FILTER, BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` (`trace-hashjoin-vs-hash-probe`) | uncomparable (no baseline) | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* `failed.list`) | not validated; Chronicle indexes this run's shard 03 as FAIL | uncomparable | new-bug candidate | unlikely | high |
| `test_shell` (shard 14) | `shell/_06_issues/_15_1h/bug_bts_14565/cases/bug_bts_14565.sh` | error | `NOK server crash!`; `csql` core `is_label_allowed` ← `sensitivity_label_drop_of_dropped_class` (`sensitivity_label.cpp:1040`) ← `sm_delete_class_mop` (`schema_manager.c:13965`) ← `do_drop` (`sensitivity-label-drop-class-crash`) | uncomparable (no baseline) | new-bug candidate (intermittent client crash) | unlikely | high |
| `test_shell` (shard 18) | `shell/_06_issues/_26_2h/cbrd_27099/cases/cbrd_27099.sh` | failure | `NOK setup failed`; `timed out waiting on READ on page 0\|1601` (`page-lock-read-timeout-setup`) | uncomparable (no baseline) | known flaky testcase (CBRD-28593) | unlikely | high |

Reconciliation: validated head failures 3 (shell 1 failure + 1 error, sql_by_cci 1 failure); *raw* test_sql failures 1. Shared with base 0, additional on head 0, uncomparable 3 (+1 raw), base-only 0, because there is no baseline.

## Analysis by cause

### A. `cbrd_28239.sql`: `show trace` plan shape differs from the answer (new-bug candidate)

- **Observed:** `test_sql_by_cci` compares with `answers/cbrd_28239.answer` (no `.answer_cci` exists at `44023b4d28`). Each of the three `show trace` statements expects a `HASHJOIN` with `BUILD`/`PROBE` under a temp scan. The actual trace has `SCAN (hash_probe: #?)` and `SUBQUERY (uncorrelated) > HASH BUILD #?`. The case and answer blobs at `44023b4d28` (`95b248f8`, `fea5351a`) are the same blobs as at `62e0fb922f` in the previous analysis. The testcase was added by cubrid-testcases `2d18e802e` (#4673, CBRD-28239, 2026-12-04).
- **Observed (history):** `cubrid-tcc 0.3.0` `history sql/_13_issues/_26_2h/cases/cbrd_28239.sql --suite test_sql`: `SEEN_BEFORE`, 87 occurrences: 85 FAIL / 2 PASS, on 50 PRs, first failure 2026-12-04T07:31:56Z. The selected occurrence is run 47478533501, shard 03, FAIL, engine `07b141210b`. Develop push runs without a PR also fail: run 47364592004 on `9629301d02` (the CBRD-28239 engine commit), run 47364558117 on `64f49d2054`, and runs on `8af5558c64`, `a76b0c0f68`, `eb4b7a676a`, `f584d6335b`, `9506a1b8e2`, `9fddbdc060`, `7b1239e7b1`, `7ec8a510cd`. The only 2 passes are engine PR #8911 runs on `ac281f1009`.
- **Observed (registry):** `cubrid-tcr 0.2.1` `check --ci-attempt ... test_sql_by_cci --record`: `known_job` (rule `sql-by-cci-every-branch-20270108`, no tracking issue). Its `not_covered` text does not describe this symptom, so the symptom is analyzed here. No links and no rules exist. `cubrid-jira-dup candidate-find --json` found no matching issue. The closest are CBRD-27470 (uncorrelated IN subquery unnest to SEMI JOIN, Resolved), CBRD-28112, CBRD-28636, and CBRD-28634, which are about hash join behavior, not this answer. `cubrid-tc-health pr 8958` (cached snapshot) shows no tracking issue.
- **Inference:** The #4673 answer does not match the trace format of the current develop engine. The develop push run on `9629301d02` fails too. Thus the drift is already on develop, not caused by a PR branch. This PR changes only the OOS growth-lock wait in `oos_file.cpp`. It does not touch the optimizer, hash join, or trace output.
- **Unknown:** Whether the answer or the engine is wrong, and which commit made the difference (not bisected). No exact merge-base result exists.
- **Falsifier:** The case passes on `develop` `7c02f03bcb` with testcase `44023b4d28`, or passes on a rerun of this head.
- **Action:** File a `[TC][seems-broken]` JIRA issue under CBRD-28582, and fix the answer or the engine (owner of cubrid-testcases #4673 / CBRD-28239). Approve or reject the proposed rule below after the issue exists.

### B. `bug_bts_14565.sh`: `csql` core in `sensitivity_label_drop_of_dropped_class` during `DROP` (new-bug candidate)

- **Observed:** Step 1 runs `csql -u dba $dbname -i 2.sql`, and `csql` gets `Segmentation fault (core dumped)`. The core analyzer stack: `is_label_allowed (class_=...)` / `sensitivity_label_drop_of_dropped_class` at `src/object/sensitivity_label.cpp:1040` ← `sm_delete_class_mop` (`schema_manager.c:13965`) ← `db_drop_class_ex` ← `drop_class_name` / `do_drop` (`execute_schema.c`). Build `11.5.0.3244-07b1412`.
- **Observed (history):** `cubrid-tcc history ... --suite test_shell`: `SEEN_BEFORE`, 19 ERROR / 2012 PASS on 14 PRs, first error 2026-12-03T14:54:07Z. The selected occurrence is run 47478533501, shard 14, ERROR, engine `07b141210b`, testcase `9cc35df060`. Retained evidence shows the same `is_label_allowed ... sensitivity_label.cpp:1040` summary in PR #8973 (execution 251426) and PR #8975 (execution 251975). PR #8853 (execution 224270) and PR #8369 (execution 252342) have a core in `sm_ch_name` (`schema_manager.c:5227`/`5247`). That can be a related shape, but it is not the same stack.
- **Observed (registry):** `cubrid-tcr check`: `no_match`, `stack_found: true`; the occurrence was recorded to signature `sensitivity-label-drop-class-crash`. An earlier note links the start to the CBRD-27358 Sensitivity Label merge (#8815, 2026-12-03T07:14Z). No links and no rules existed before this analysis. `cubrid-jira-dup candidate-find --json` found only the Sensitivity Label design and feature issues (CBRD-27359, CBRD-27417..27422, CBRD-28440) and CBRD-28124. None describes this crash.
- **Inference:** An intermittent client-side crash on the `DROP` path. It started after the Sensitivity Label feature reached develop. This PR changes only server-side OOS code (`oos_file.cpp`). It does not touch `sensitivity_label.cpp` or `schema_manager.c`.
- **Unknown:** The trigger condition (the testcase passes about 99% of the time), and whether the `sm_ch_name` cores have the same root cause.
- **Falsifier:** The crash occurs only on heads that contain the CBRD-28036 change, or does not reproduce on develop with the Sensitivity Label code.
- **Action:** File a JIRA bug (or a `[TC][flaky]` Sub-task under CBRD-28582) for the `sensitivity_label_drop_of_dropped_class` crash, for the CBRD-27358 owner. Approve or reject the proposed rule below after the issue exists.

### C. `cbrd_27099.sh`: setup page-lock timeout (known flaky testcase)

- **Observed:** Setup step 10 fails with `ERROR: Your transaction (index 1, ...) timed out waiting on READ on page 0|1601`, then `cbrd_27099-1 : NOK setup failed`.
- **Observed (history):** 70 FAIL / 765 PASS on 45 PRs since 2026-11-26. Develop push runs both fail and pass (for example FAIL on `132b68bc7f`, `fcf619e9b6`, `6e7ea8c6db`, `50c23980cd`; PASS on `54a19a40ce`, `5163ec4444`, `a6f13eb469`, all on 2026-12-05).
- **Observed (registry):** `cubrid-tcr check`: `no_match`; the occurrence was recorded to signature `page-lock-read-timeout-setup`. Link `tracks` CBRD-28593 (`[TC][flaky] cbrd_27099.sh ...`, status `Develop`). No rule.
- **Inference:** Verified flaky testcase with an active tracking issue. Not related to this PR.
- **Falsifier:** It fails deterministically on this head after reruns.
- **Action:** None for this PR. A `known` rule for CBRD-28593 would let later analyses skip it (proposed below).

## Baseline comparison

`collect-base` resolved target `develop` tip `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` and merge base `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` (the PR is rebased onto the develop tip). All four requested suites are `not_observed` on that commit: no exact-commit CI status or check link exists for it. `verify` reports `baseline: unavailable`. No failure can be classified as `also_observed_on_base` or `additional_on_head`; all are `uncomparable`. The Chronicle develop push-run history above is context, not an exact merge-base comparison.

## Testcase history

- CLI: `cubrid-tcc 0.3.0`. This run was indexed once with `sync-data --run 47478533501 --suite test_shell --revisit-limit 0` (3794 observations) and `--suite test_sql` (0 new observations; the shard 03 FAIL was already indexed).
- Gap: `cubrid-tcr` reports `history.status: UNKNOWN` for the shell cases and suggests `cubrid-tcc sync-data --missing --since 2026-11-21T06:14:28Z --until 2026-11-25T01:56:09Z --suite shell`. This sync was not run; the gap is before the first failure of each shell testcase.
- `test_sql_by_cci` has no Chronicle suite; its history comes from the `test_sql` index of the same testcase.

## Registry writes in this analysis

- `cubrid-tcr check --ci-attempt ... test_shell --record`: recorded both shell occurrences to existing signatures (`sensitivity-label-drop-class-crash`, `page-lock-read-timeout-setup`).
- `cubrid-tcr note` on `cbrd_28239.sql` (`sql`): this occurrence, the develop push-run failures including `9629301d02`, the unchanged blobs, and the `cubrid-jira-dup` miss.
- `cubrid-tcr note` on `bug_bts_14565.sh` (`shell`): this occurrence, the stack, the matching PR #8973/#8975 executions, and the `sm_ch_name` variants.
- `cubrid-tcr link` `bug_bts_14565.sh` (`shell`) → CBRD-27358, relation `suspected`.
- `cubrid-tc-health refresh --wait`: completed (generated 2026-12-05T05:35:27Z).

Proposed rules (not added; each needs a JIRA issue, then user approval through `cubrid-tcr rule add` without `--yes` first):

1. `cbrd_28239.sql` (`sql`, also `test_sql_by_cci`), match `trace-hashjoin-vs-hash-probe`, verdict `known`, after a `[TC][seems-broken]` issue exists.
2. `bug_bts_14565.sh` (`shell`), match `sensitivity-label-drop-class-crash`, verdict `known`, after a crash issue exists.
3. `cbrd_27099.sh` (`shell`), match `page-lock-read-timeout-setup`, verdict `known`, issue CBRD-28593.

## Actions

1. File the `cbrd_28239.sql` answer-drift issue and the `bug_bts_14565.sh` crash issue (CBRD-28582 EPIC), then decide on the three proposed rules.
2. Run CI again for this PR after the `cbrd_28239` fix reaches `develop` and `tc/pr-8958`. A rerun before that cannot turn `test_sql` and `test_sql_by_cci` green.
3. Keep the `Check TC PRs` gate for the final merge handoff.

Evidence files: the observation directory above; suite summaries and `failures/*/{message.txt,diff.txt,metadata.json}` under `providers/github-actions/runs/47478533501/attempts/1/{test_shell,test_sql_by_cci}/`; *raw* `test_sql/raw/collect/{verdict,failed.list}`.
