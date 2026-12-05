# CI analysis (warning report): CUBRID/cubrid#8964 at ee54fcb653

> **Warning:** `cubrid-ci verify` did not validate `test_sql` (`collection_failed`, integrity error). Thus `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`, `comparison_scope: none`). The exact merge-base baseline is `unavailable`: merge base `7c02f03bcb` has no exact-commit gha-ci result (all four suites `not_observed`). This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files.

**Result:** The same two testcases fail as at the previous head `d1356339bb` ([ci-analysis-d1356339bb.md](ci-analysis-d1356339bb.md)). No failure points to this PR. Both failures also occur on `develop` and on many other develop-based PRs.

1. `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` fails in `test_sql_by_cci` (validated) and in `test_sql` (*raw*). The `show trace` plan shape differs from the answer. Chronicle: 94 FAIL / 2 PASS on 52 PRs since 2026-12-04. No JIRA issue tracks it. It is a new-bug candidate (testcase answer vs develop engine).
2. `shell/_06_issues/_15_1h/bug_bts_14565/cases/bug_bts_14565.sh` errors in `test_shell` (validated). `csql` dumps core in `is_label_allowed` (`sensitivity_label.cpp:1040`) during `DROP`. Chronicle: 23 ERROR / 2017 PASS on 16 PRs and 1 develop dispatch run since 2026-12-03. It is intermittent. No active JIRA issue tracks it. It is a new-bug candidate (sensitivity-label client crash).

The new commit `ee54fcb653` ("Count the vacuumed records again after the OOS reclaim") changes only server vacuum code. `test_medium` passes (validated). The `github-actions: Check TC PRs` failure is the TC merge gate, not a regression (see [Suites](#suites)).

**Next action:** File a `[TC][seems-broken]` issue for `cbrd_28239.sql` and a crash issue (or a `[flaky]` sub-task) for `bug_bts_14565.sh` under the December CI TC health EPIC (CBRD-28582). Do not rerun automatically: `cbrd_28239.sql` fails on almost every develop-based head and has no `known` rule, so `test_sql` and `test_sql_by_cci` cannot turn green. A manual `/run rerun 47491206444` is eligible, but it can clear only the intermittent shell crash. Analyze again after the `cbrd_28239` fix reaches `develop` and `tc/pr-8964`.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8964](https://github.com/CUBRID/cubrid/pull/8964) draft, `[CBRD-28022] Release vacuum heap pages before the OOS reclaim`, head `ee54fcb6538a4cdaa8b0b05b381007ad930e66e2`, branch `CBRD-28022`, base `develop` |
| Changed files | `src/query/vacuum.c`, `src/query/vacuum_oos.{cpp,hpp}`, `src/storage/oos_file.{cpp,hpp}`, `src/transaction/log_manager.{c,h}`, `unit_tests/oos/` (4 files) (`gh pr view --json files`); 4 commits, the last is `ee54fcb653` |
| Run | [47491206444](https://github.com/CUBRID/cubrid/actions/runs/47491206444) attempt 1 (`issue_comment`); cubrid-ci-watch request 211 |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)` (in `~/.cargo/bin`); `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`, identity `established`; collected 2026-12-05T07:58:47Z |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8964/ee54fcb6538a4cdaa8b0b05b381007ad930e66e2/observations/20261205T075841.285380816Z-2282111-0` |
| Testcases | `tc/pr-8964`: cubrid-testcases `b3e5202127` (medium, sql, sql_by_cci), cubrid-testcases-private-ex `079d538b38` (shell). Both commits and both failing paths exist locally. Same revisions as at `d1356339bb`. |
| Builds | debug `ee54fcb653` (medium, shell, sql); release `ee54fcb653` (sql_by_cci) |
| Baseline | target `develop` `7c02f03bcb` = merge base `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` (observed 2026-12-05T07:59:11Z); `collect-base` exit 3, `verify` exit 3, all four suites `not_observed`: `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | FAILURE | validated | 3794 tests, 3763 passed, 0 failures, 1 error, 30 skipped; job `shell / shard shell 15` failure |
| `test_sql` | FAILURE | **collection_failed** | *raw* `collect/failed.list`: 1 case (shard 03); job `sql / shard sql 03` failure, other 9 shards success; *raw* `summary_info` totals 17979 (shard 03: 2991 total / 1 fail) + 19 cases missing from JUnit = 17998 planned |
| `test_sql_by_cci` (opt-in; the PR reports it) | FAILURE | validated | 17998 tests, 17997 passed, 1 failure, 0 errors; job `sql_by_cci / shard sql_by_cci 03` failure |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | Run [47491117498](https://github.com/CUBRID/cubrid/actions/runs/47491117498): `TC changes are not on TC develop yet`. This is the TC merge gate, separate from the regression suites. Finalize it at the merge handoff. |

Acquisition ledger: all shards of all four suites are `retained` (medium 1, shell 50, sql 10, sql_by_cci 10). The `test_sql` failure is in validation, not in acquisition. Binary budget: 0 of 536870912 bytes consumed; no binary artifacts were needed. Rerun metadata (`plan/split.meta`): `rerun_short=0`, `rerun_unrun=0`, `rerun_failed=0` for shell, sql, and sql_by_cci; no shard has a `held` marker.

`test_sql` diagnostic (`integrity`, `identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (`cbrd-27500`, `27556`, `27584`, `27633`, `27634`, `27742`, `27927`). In the *raw* shard 01 `summary_info`, these cases appear as `:ok` lines in subsections whose aggregate is `total:0`, and the top-level total is 3543. The plan (`plan/plan.tsv`) assigns 3562 cases to shard 01. The same mismatch occurred in both earlier PR #8964 analyses and in the PR #8954, #8955, #8956, #8958, and #8369 analyses. It is a CI result-recording problem, not a failure of this PR. The 19 cases have no validated verdict.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | `show trace`: answer `SCAN (temp) > HASHJOIN > RUNTIME FILTER, BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` (`cubrid-tcr` signature `trace-hashjoin-vs-hash-probe`) | uncomparable (no baseline) | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* `failed.list`, `summary_info` `fail:1`) | same as the CCI row (Chronicle occurrence 253429, FAIL) | uncomparable | new-bug candidate | unlikely | high |
| `test_shell` (shard 15) | `shell/_06_issues/_15_1h/bug_bts_14565/cases/bug_bts_14565.sh` | error | `bug_bts_14565-1 : NOK server crash!`; `csql` core `Core dumped in is_label_allowed at src/object/sensitivity_label.cpp:1040`, stack `sensitivity_label_drop_of_dropped_class < sm_delete_class_mop (schema_manager.c:13965) < db_drop_class_ex < drop_class_name < do_drop` (`cubrid-tcr` signature `sensitivity-label-drop-class-crash`) | uncomparable (no baseline) | new-bug candidate (intermittent client crash) | unlikely | high |

Reconciliation: validated head failures 1 (sql_by_cci 1), validated errors 1 (shell 1); *raw* test_sql failures 1. Shared with base 0, additional on head 0, uncomparable 2 (+1 raw), base-only 0, because there is no baseline.

## Analysis by cause

### A. `cbrd_28239.sql`: `show trace` plan shape differs from the answer (new-bug candidate)

- **Observed:** `test_sql_by_cci` compares with `answers/cbrd_28239.answer` (the message names it; no `.answer_cci` exists at `b3e5202127`). Each `show trace` statement expects a `HASHJOIN` with `BUILD`/`PROBE` under a temp scan. The actual trace has `SCAN (hash_probe: #?)` and `SUBQUERY (uncorrelated) > HASH BUILD #?`. The case and answer blobs at `b3e5202127` are `95b248f8` and `fea5351a`, unchanged from the previous analysis. The testcase belongs to CBRD-28239 (Resolved, Fixed; host-variable equality selectivity), engine PR #8911.
- **Observed (history):** `cubrid-tcc 0.3.0` `history sql/_13_issues/_26_2h/cases/cbrd_28239.sql --suite test_sql --json` returns `SEEN_BEFORE`: 94 FAIL / 2 PASS on 52 PRs. First failure: run 47288485972 (PR #8323). The only 2 passes are PR #8911 pre-merge runs on engine `ac281f1009`. This run is indexed: occurrence 253429, run 47491206444, shard 03, FAIL, engine `ee54fcb653`, testcase `b3e5202127`, which matches the pinned revisions.
- **Observed (registry):** `cubrid-tcr 0.2.1` `check --ci-attempt ... test_sql_by_cci --record`: `known_job` (rule `sql-by-cci-every-branch-20270108`, no tracking issue; its `not_covered` text does not describe this symptom). The signature `trace-hashjoin-vs-hash-probe` exists. There are no links and no rules. `cubrid-jira-dup candidate-find --json` found no matching issue. The closest are CBRD-26719, CBRD-28112, CBRD-28634, CBRD-27314, and CBRD-28636, which are about hash join behavior or CCI answers in general. `cubrid-tc-health pr 8964 --no-fallback` (cached snapshot) classifies it as `untriaged_repeated`, with no tracking issue.
- **Inference:** The answer does not match the trace format of the current develop engine. This PR changes vacuum heap page release and the OOS reclaim system operation. It does not touch the optimizer, hash join, or trace output.
- **Unknown:** Whether the answer or the engine is wrong, and which commit made the difference (not bisected). No exact merge-base result exists.
- **Falsifier:** The case passes on `develop` `7c02f03bcb` with testcase `b3e5202127`, or passes on a rerun of this head.
- **Action:** File a `[TC][seems-broken]` JIRA issue under CBRD-28582 and fix the answer or the engine (owner of CBRD-28239). Approve or reject the proposed rule below.

### B. `bug_bts_14565.sh`: `csql` core in `is_label_allowed` during `DROP` (new-bug candidate, intermittent)

- **Observed:** The testcase (private-ex `079d538b38`, blob `e83c85c8`) starts `init-data.sh` in the background and runs `csql -u dba db14565 -i 2.sql` up to 300 times. It stops at the first core. The `csql` client dumped core (`Segmentation fault ... csql -u dba $dbname -i 2.sql`). Core analyzer: process `csql`, frame #0 `is_label_allowed` at `sensitivity_label.cpp:1040`, called by `sensitivity_label_drop_of_dropped_class` from `sm_delete_class_mop` (`schema_manager.c:13965`) during `do_drop`. The stack is the same as at `d1356339bb` (run 47481792957, shard 37).
- **Observed (history):** `cubrid-tcc history ... --suite test_shell`: `SEEN_BEFORE`, 23 ERROR / 2017 PASS. The failures occur on 16 PRs and 1 develop `workflow_dispatch` run (47364542508 shard 11, execution 249156), all since 2026-12-03T14:54Z. Passes occur between them (latest pass: run 47483812899, PR #8362). This run is indexed: occurrence 253452, run 47491206444, shard 15, ERROR, engine `ee54fcb653`, testcase `079d538b38`.
- **Observed (registry):** `cubrid-tcr check --ci-attempt ... test_shell --record`: `no_match` (no rule). The record step matched the existing signature `sensitivity-label-drop-class-crash`. `cubrid-tcr` history: 23 failures, all on the `develop` branch or unknown, last 2026-12-05T07:33:33Z. A `suspected` link points to CBRD-27358 (Sensitivity Label, Resolved/Fixed), which is not an active tracking issue. `cubrid-jira-dup candidate-find --json` found no open crash issue. The closest are the Sensitivity Label feature issues CBRD-27359, CBRD-27420, CBRD-27421, CBRD-27418, CBRD-27417, and CBRD-27422 (Resolved), CBRD-28440 (Confirmed, DESC output), and CBRD-28124 (Open, REPEATABLE READ DDL catalog visibility). `cubrid-tc-health` (cached): `lax_flaky`, tracking issue only the suspected CBRD-27358.
- **Inference:** The sensitivity-label code that runs on class drop sometimes reads a class structure that is not valid while another session works on the same database. The crash is in the `csql` client. This PR changes only server-side vacuum, OOS, and log system-operation code.
- **Unknown:** The exact invalidation path (not reproduced). No retained flaky rerun on the same commit exists, so the flaky history is not verified under the `auto_rerun` criteria.
- **Falsifier:** The crash fails repeatedly on heads that contain this PR's vacuum/OOS change and passes on heads without it, or a core shows a frame in the changed files.
- **Action:** File a crash issue (or a `[flaky]` sub-task under CBRD-28582) for the Sensitivity Label owner (CBRD-27358). After it exists, propose a rule.

### C. `test_sql` collection integrity (CI recording problem)

- **Observed:** See the `test_sql` diagnostic above. Job `sql / shard sql 01` succeeded.
- **Inference:** The shard 01 JUnit writer drops 19 PL/CSQL cases that `summary_info` reports in `total:0` subsections. This is independent of this PR.
- **Falsifier:** The 19 cases have a failure verdict in the shard 01 JUnit or logs.
- **Action:** Track it in the CI workflow (it blocks `cubrid-ci` validation of `test_sql` on every PR).

## Baseline comparison

Head pins: PR #8964, head `ee54fcb653`. Target `develop` tip `7c02f03bcb` equals the merge base (unchanged since `d1356339bb`). `collect-base` found no exact-commit gha-ci result for the merge base: all four suites are `not_observed`. Baseline: **unavailable**. No head failure is classified `also_observed_on_base` or `additional_on_head`. The develop evidence in sections A and B comes from Chronicle history on other develop commits, not from the exact merge base.

## Testcase history

`cubrid-tcc 0.3.0`. `sync-data --run 47491206444 --revisit-limit 0` ran once for `test_shell` and once for `test_sql` (the first attempt waited for another Chronicle writer). Both reported partial snapshots, but the run's occurrences are indexed (253429 for `cbrd_28239`, shard 03; 253452 for `bug_bts_14565`, shard 15). `test_sql_by_cci` has no Chronicle suite, so its history is unavailable. `cubrid-tcr` reported a shell `sync_hint` gap (`--since 2026-11-21T08:10:08Z --until 2026-11-25T01:56:09Z`). It was not run, and it does not affect the post-2026-12-03 window. History does not change the report mode or establish causality.

## `cubrid-tcr` writes and proposals

- `check --ci-attempt test_shell --record`: occurrence recorded under the existing signature `sensitivity-label-drop-class-crash`.
- `check --ci-attempt test_sql_by_cci --record`: `known_job`; no record change.
- `note` on `shell/_06_issues/_15_1h/bug_bts_14565/cases/bug_bts_14565.sh` (`test_shell`): PR #8964 `ee54fcb653` occurrence, history, no JIRA match.
- `note` on `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` (`test_sql`): PR #8964 `ee54fcb653` occurrence, testcase blobs, history, no JIRA match.
- No signature was added: both cases already have one.
- `cubrid-tc-health refresh --wait`: completed.
- **Proposed rules (not approved, carried from the earlier analysis):** after a tracking JIRA issue exists, a `cubrid-tcr rule add` for `cbrd_28239.sql` (suites `sql` and `sql_by_cci`, signature `trace-hashjoin-vs-hash-probe`) and one for `bug_bts_14565.sh` (suite `shell`, signature `sensitivity-label-drop-class-crash`). The user must approve them.

## Rerun recommendation

`/run rerun 47491206444` is eligible: the source run is complete, every shard has verdicts, `rerun_short=0`, and no shard is held. Automatic rerun: **no**. No failure has a `known` rule (`cbrd_28239` has only `known_job` for sql_by_cci), both failures are untracked new-bug candidates, the `test_sql` evidence is not validated, and `cbrd_28239` fails on almost every develop-based head. A manual rerun can clear only the intermittent shell crash.

## Actions

1. File a `[TC][seems-broken]` issue for `cbrd_28239.sql` (CBRD-28582 EPIC), then fix the answer or the engine.
2. File a crash issue for `bug_bts_14565.sh` (`sensitivity_label_drop_of_dropped_class`), linked to CBRD-27358.
3. Decide on the two proposed rules.
4. Finalize the TC merge gate (`Check TC PRs`) at the merge handoff.
5. Analyze again after the `cbrd_28239` fix reaches `develop` and `tc/pr-8964`.

## Evidence files

- Head status, result, and verify: `~/.local/state/cubrid-pr-flow/runs/pr-8964-req211-work/{status,result,verify,assessment}.json` (scratch).
- Baseline result and verify: `~/.local/state/cubrid-pr-flow/runs/pr-8964-req211-work/{base-result,base-verify}.json` (scratch).
- Bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8964/ee54fcb6538a4cdaa8b0b05b381007ad930e66e2/providers/github-actions/runs/47491206444/attempts/1/`
  - `test_shell/failures/shell_06_issues_15_1h_bug_bts_14565_cases_bug_bts_14565_sh-5e61908999/{metadata.json,message.txt,diff.txt}`
  - `test_sql_by_cci/failures/sql_13_issues_26_2h_cases_cbrd_28239_sql-0336b20995/{metadata.json,message.txt,diff.txt}`
  - `test_sql/raw/collect/failed.list`, `test_sql/raw/shards/{01,03}/summary_info`, `test_sql/raw/plan/plan.tsv` (*raw*)
- Chronicle executions: 253429, 253452 (this run); 249156 (develop dispatch crash); 252834 (PR #8964 at `d1356339bb`).
