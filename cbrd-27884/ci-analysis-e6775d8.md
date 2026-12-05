# CI analysis (warning report): CUBRID/cubrid#8369 at e6775d8697

> **Warning:** `cubrid-ci verify` did not validate `test_sql`: it is `collection_failed` with the same shard 01 JUnit/summary_info integrity error as the earlier snapshot. Thus `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`, `comparison_scope: none`). The exact merge-base baseline is `unavailable`: merge base `7c02f03bcb` has no exact-commit `gha-ci` status. This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files. The earlier snapshot for head `1c88c9da61` stays in [ci-analysis.md](ci-analysis.md).

**Result:** Three testcases fail in the validated suites. None of them is a probable result of this PR, which changes only `src/storage/heap_file.c` (LOB copy helper).

1. `shell/_06_issues/_15_1h/bug_bts_14565/cases/bug_bts_14565.sh` (`test_shell`, error): `csql` core in `sensitivity_label_drop_of_dropped_class` during `DROP TABLE` (assert in `sm_ch_name`). The same crash frame occurs intermittently on 11 other develop-based PRs. The first occurrence is 2026-12-03T14:54Z, about 8 hours after CBRD-27358 (#8815, Sensitivity Label) merged to `develop`. No JIRA issue tracks it. **New-bug candidate.**
2. `shell/_06_issues/_26_2h/cbrd_27099/cases/cbrd_27099.sh` (`test_shell`, failure): setup fails with a page-lock READ timeout. This is a known flaky test, tracked by CBRD-28593 (status Develop). It has no `cubrid-tcr` `known` rule.
3. `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` (`test_sql_by_cci`, failure; also *raw* `test_sql`): the same `show trace` answer drift as in the earlier snapshot. The diff is byte-identical on PRs #8903, #8954, and #8967. A develop ancestor of the merge base shows it too (*raw*). No JIRA issue tracks it. **New-bug candidate** (testcase answer vs develop engine).

`test_medium` passes (validated).

**Next action:** File JIRA issues for the two new-bug candidates. (a) The `sensitivity_label_drop_of_dropped_class` crash, against CBRD-27358 / #8815. (b) `cbrd_28239.sql` as `[TC][seems-broken]` under the December CI TC health EPIC (CBRD-28582). Then run CI again after the fixes reach `develop`. Do not rerun automatically. Two failures have no tracking issue and no `known` rule, `cbrd_28239.sql` is deterministic, and `test_sql` is not validated. A manual `/run rerun 47475654984` is eligible but cannot pass while `cbrd_28239.sql` fails.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8369](https://github.com/CUBRID/cubrid/pull/8369) draft, `[CBRD-27884] Share one LOB copy helper in heap attribute writers`, head `e6775d8697e72bedbc393f240af7ce20b2a68d2a`, branch `CBRD-27881-oos-lob-copy`, base `develop` |
| Changed files | `src/storage/heap_file.c` only, +65/-75 (`gh pr view --json files`) |
| Run | [47475654984](https://github.com/CUBRID/cubrid/actions/runs/47475654984) attempt 1 (`issue_comment`; the run's `headSha` field shows the develop tip `7c02f03bcb`, as for every comment-triggered run; the tested engine is proven per shard below); cubrid-ci-watch request 204 |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`; `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`, identity `established`; collected 2026-12-05T04:59:25Z (13:59 Asia/Seoul) |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8369/e6775d8697e72bedbc393f240af7ce20b2a68d2a/observations/20261205T045919.537312345Z-852180-0` |
| Testcases | cubrid-testcases `d3452a39aa` (medium, sql, sql_by_cci); cubrid-testcases-private-ex `f57f893bd2` (shell). All three failing testcases exist locally at these revisions. |
| Builds | every summarized shard reports build `e6775d8697` (debug for medium/shell/sql, release for sql_by_cci) |
| Baseline | target `develop` `7c02f03bcb` = merge base `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` (observed 2026-12-05T04:59:50Z); `collect-base` exit 3, `verify` exit 3; all four suites `not_observed`: `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | FAILURE | validated | 3794 tests, 3762 passed, 1 failure, 1 error, 30 skipped; failing jobs `shard shell 11`, `shard shell 27` |
| `test_sql` | FAILURE | **collection_failed** | *raw* `collect/failed.list`: 1 case (`cbrd_28239.sql`, shard 03); job `sql / shard sql 03` failure, other shards success |
| `test_sql_by_cci` (opt-in; the PR reports it) | FAILURE | validated | 17998 tests, 17997 passed, 1 failure, 0 errors |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | TC merge gate, separate from the regression suites (see [ci-analysis.md](ci-analysis.md)). Finalize it at the merge handoff. |

Acquisition ledger: all shards of all four suites are `retained` (medium 1, shell 50, sql 10, sql_by_cci 10). The `test_sql` failure is in validation, not in acquisition. Binary budget: 0 of 536870912 bytes consumed.

`test_sql` diagnostic (`integrity`, `identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/`. The same message occurs in the PR #8954 and #8967 observations. It is a CI result-recording problem, not a failure of this PR. The 19 cases have no validated verdict.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` (shard 11) | `shell/_06_issues/_15_1h/bug_bts_14565/cases/bug_bts_14565.sh` | error | `NOK server crash!`; `csql` core, `Assertion header->ch_type == SM_META_ROOT \|\| header->ch_type == SM_META_CLASS failed` in `sm_ch_name` (`schema_manager.c:5257`) ← `sensitivity_label_drop_of_dropped_class` (`sensitivity_label.cpp:1049`) ← `sm_delete_class_mop` ← `db_drop_class_ex` ← `do_drop` (new `cubrid-tcr` signature `sensitivity-label-drop-class-crash`) | uncomparable (no baseline) | new-bug candidate (develop crash) | unlikely | medium-high |
| `test_shell` (shard 27) | `shell/_06_issues/_26_2h/cbrd_27099/cases/cbrd_27099.sh` | failure | `NOK setup failed`; `timed out waiting on READ on page 0\|1089` (signature `page-lock-read-timeout-setup`) | uncomparable | known flaky (CBRD-28593) | unlikely | high |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | 3× `show trace`: answer `SCAN (temp) > HASHJOIN > BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` (signature `trace-hashjoin-vs-hash-probe`) | uncomparable | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* `failed.list`) | same as the CCI row | uncomparable | new-bug candidate | unlikely | high |

Reconciliation: validated head failures 2 (shell 1, sql_by_cci 1), errors 1 (shell); *raw* test_sql failures 1. Shared with base 0, additional on head 0, uncomparable 3 (+1 raw), base-only 0, because there is no baseline.

## Analysis by cause

### A. `bug_bts_14565.sh`: `csql` crash in `sensitivity_label_drop_of_dropped_class` (new-bug candidate)

- **Observed:** The test runs `init-data.sh` in the background and runs `csql -i 2.sql` up to 300 times. `2.sql` does `drop table if exists foo; create table foo ...; update statistics on all classes`. The client `csql` aborted on the `sm_ch_name` assertion that the class header type is root or class. The caller is `sensitivity_label_drop_of_dropped_class` (`sensitivity_label.cpp:1049`) inside `sm_delete_class_mop`.
- **Observed (history):** `cubrid-tcc 0.3.0` `history ... bug_bts_14565.sh --suite test_shell` returns `SEEN_BEFORE`. Since 2026-12-03 the case has 18 ERROR / 264 PASS (about 6%). The errors are on PRs #8853, #8052, #8938, #8731, #8945, #8946, #8965, #8908, #8677, #8973, #8975, one run without a PR, and this run. Each has a different engine SHA, and each run targets `develop`. There are no earlier errors in the retained index. The selected occurrence is id 252342: run 47475654984, shard 11, ERROR, engine `e6775d8697`, testcase `f57f893bd2`, which matches the pins. I inspected the retained JUnit bytes of executions 224270 (first, #8853), 233002, 249156, and 251975. All four crash in `sensitivity_label_drop_of_dropped_class`. One is an assert in `sm_ch_name`, and three are in `is_label_allowed` at `sensitivity_label.cpp:1040`.
- **Observed (develop):** `5fd4f3a5a0` `[CBRD-27358] Add CUBRID Sensitivity Label (#8815)` merged to `develop` at 2026-12-03T07:14Z. It is the only develop commit since 2026-12-01 that touches `sensitivity_label.cpp` or `schema_manager.c` (GitHub commits API, path filter). CBRD-27358 is Resolved/Fixed.
- **Observed (registry):** `cubrid-tcr check --ci-attempt ... test_shell --record`: `no_match`, no rule, no link, no signature before this analysis. `cubrid-jira-dup candidate-find --json` (synced) found no active matching issue. The closest are CBRD-27688 (Closed, older `sm_ch_name` regression at another line), CBRD-27359/27420 (Resolved sensitivity-label design sub-tasks), and CBRD-27547 (Test, a workspace class accessed after abort). A JQL text search for `sensitivity_label_drop_of_dropped_class` returns 0 issues. `cubrid-tc-health pr 8369 --no-fallback` (cached snapshot): `lax_flaky`, `RERUN`, no tracking issues.
- **Inference:** #8815 added the sensitivity-label cleanup to the DROP path. That cleanup intermittently reads a class object whose header is no longer a class, probably a race with the concurrent `init-data.sh` workload. This PR changes only LOB copy code in `heap_file.c`, on the server heap path, and the crash is in client-side schema code.
- **Unknown:** The exact race. Whether the merge base `7c02f03bcb` reproduces it (no baseline). No bisect.
- **Falsifier:** The crash does not occur on `develop` after #8815 with this test, or it occurs only on heads that contain the `heap_file.c` change.
- **Action:** File a crash issue (Correct Error) against CBRD-27358 / #8815 with the stacks above, then link it with `cubrid-tcr link`. Consider the proposed rule below.

### B. `cbrd_27099.sh`: page-lock READ timeout in setup (known flaky, CBRD-28593)

- **Observed:** Setup fails with `ERROR: Your transaction ... timed out waiting on READ on page 0|1089`. `cubrid-tcr` matched the existing signature `page-lock-read-timeout-setup` (`record: added`, then `unchanged`). The test is linked `tracks` to CBRD-28593 (`[TC][flaky] cbrd_27099.sh ...`, status Develop). Chronicle: 63 FAIL / 204 PASS since 2026-12-03, on many unrelated develop PRs. `cubrid-jira-dup` ranks CBRD-28593 first. `cubrid-tc-health` (cached): `flaky`, `RERUN`.
- **Inference:** Known flakiness, independent of this PR.
- **Unknown:** No `known` rule exists, so `cubrid-tcr` returns `no_match`, not `known`.
- **Falsifier:** The case fails on every rerun of this head and passes on `develop`.
- **Action:** None for this PR. CBRD-28593 is in progress.

### C. `cbrd_28239.sql`: `show trace` plan shape differs from the answer (new-bug candidate)

- **Observed:** This is the same symptom as in [ci-analysis.md](ci-analysis.md) section A. `test_sql_by_cci` compares with `answers/cbrd_28239.answer`, because no `.answer_cci` exists at `d3452a39aa`. The testcase was added by cubrid-testcases `2d18e802e` (#4673, CBRD-28239, 2026-12-04). This head's `diff.txt` is byte-identical (`cmp`) to the retained diffs of PRs #8903 (run 47474747819), #8954 (47329459929), and #8967 (47337186920). The *raw* `test_sql` `failed.list` also lists it on develop commit `9506a1b8e2` (run 47364580318). That commit is an ancestor of the merge base: `7c02f03bcb` is 8 commits ahead of it.
- **Observed (history):** `cubrid-tcc history ... cbrd_28239.sql --suite test_sql`: 85 FAIL / 2 PASS on 50 PRs. The only passes are the engine PR #8911 runs (engine `ac281f1009`). This run's `test_sql` shard 03 is occurrence 252618 (FAIL, engine `e6775d8697`, testcase `d3452a39aa`). `test_sql_by_cci` has no Chronicle suite.
- **Observed (registry):** `cubrid-tcr check ... test_sql_by_cci --record`: `known_job` (rule `sql-by-cci-every-branch-20270108`, no tracking issue; its `not_covered` text does not describe this symptom). Signature `trace-hashjoin-vs-hash-probe` exists, with no link and no rule. `cubrid-jira-dup candidate-find --json` and a JQL text search for `cbrd_28239` found no tracking issue. CBRD-28239 itself is Resolved. `cubrid-tc-health diagnose ... --suite test_sql_by_cci` (cached): `likely_new`.
- **Inference:** The #4673 answer does not match the trace format of the current develop engine. This PR does not touch the optimizer, hash join, or trace output.
- **Unknown:** Whether the answer or the engine is wrong.
- **Falsifier:** The case passes on `develop` `7c02f03bcb` with testcase `d3452a39aa`.
- **Action:** File a `[TC][seems-broken]` issue under CBRD-28582 (owner of #4673 / CBRD-28239), and fix the answer or the engine.

### D. `test_sql` collection integrity (CI recording problem)

- **Observed / inference / action:** The same as [ci-analysis.md](ci-analysis.md) section B. The shard 01 JUnit drops 19 PL/CSQL `ok` cases. This is independent of this PR. Fix it in the CI infrastructure.

## Baseline comparison

`collect-base` resolved target `develop` `7c02f03bcbb62165edde8970b5f4dce16ea41f6a`, which is also the merge base (observed 2026-12-05T04:59:50Z). Discovery used exact-commit statuses and check runs only: the combined status of `7c02f03bcb` has 0 statuses. `gh run list --commit 7c02f03bcb` lists `issue_comment` runs. Their `headSha` is the default-branch tip, not an exact-commit execution, so they were not used as baseline evidence. All four suites are `not_observed`: `baseline: unavailable`. No head failure is classified as shared or additional. `test_sql_by_cci` has no develop baseline by design. Baseline observation: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/7c02f03bcbb62165edde8970b5f4dce16ea41f6a/observations/20261205T050105.357097749Z-862271-0`.

Contextual (not baseline) develop evidence: run 47364580318 on develop ancestor `9506a1b8e2` (*raw* `test_sql` lists `cbrd_28239.sql` failed).

## Testcase history scope

`cubrid-tcc 0.3.0`. Run syncs: `test_shell` (3794 observations, 50 snapshots) and `test_sql` (10 snapshots), with `--revisit-limit 0`. `cubrid-tcr` gives the sync hint `--missing --since 2026-11-21T06:14:28Z --until 2026-11-25T01:56:09Z --suite shell`; it was not run. Both shell failures first appear after that window (bug_bts_14565: 2026-12-03; cbrd_27099: 2026-11-26 in the retained index, history status `UNKNOWN` for older data). History does not establish identical root causes or exempt the PR from CI requirements.

## Registry writes and proposals

Writes done (then `cubrid-tc-health refresh --wait`, completed, generated 2026-12-05T05:05:14Z):

- `cubrid-tcr check --ci-attempt ... test_shell --record` (twice) and `... test_sql_by_cci --record`.
- `cubrid-tcr signature add` `sensitivity-label-drop-class-crash` on `bug_bts_14565.sh` (`shell`), text `sensitivity_label_drop_of_dropped_class`. The second check recorded the occurrence against it.
- `cubrid-tcr note` on `bug_bts_14565.sh` (`shell`): the crash frames, the start after #8815, the 18/264 counts and PRs, and the `cubrid-jira-dup` miss.
- `cubrid-tcr note` on `cbrd_28239.sql` (`sql`): the missing `.answer_cci`, the identical diffs on other PRs, and the *raw* develop-ancestor failure.

Proposed rules (not added; each needs a JIRA issue, then user approval through `cubrid-tcr rule add` without `--yes` first):

- `bug_bts_14565.sh` (`test_shell`), signature `sensitivity-label-drop-class-crash`: `known` after the crash issue is filed.
- `cbrd_28239.sql` (`test_sql`), signature `trace-hashjoin-vs-hash-probe`: `known` after a JIRA issue is filed (same proposal as in earlier analyses).
- `cbrd_27099.sh` (`test_shell`), signature `page-lock-read-timeout-setup`, issue CBRD-28593: `known` while CBRD-28593 is open.

## Rerun recommendation

`/run rerun 47475654984` (suites shell, sql, sql_by_cci) is eligible. The source run is on the same head, it is complete and recent, every shard finished with testcase verdicts, and the collect logs show no `held` or `rerun_short` message. It is **not** recommended automatically. `cbrd_28239.sql` fails deterministically and will fail again. `bug_bts_14565.sh` has no tracking issue or `known` rule. `test_sql` is not validated.

## Actions

1. File a crash issue for `sensitivity_label_drop_of_dropped_class` (against CBRD-27358 / #8815) and a `[TC][seems-broken]` issue for `cbrd_28239.sql`. Then link them in `cubrid-tcr` and decide on the proposed rules.
2. Run CI again (`/run rerun 47475654984` or `/run all`) after the `cbrd_28239` fix reaches `develop` and `tc/pr-8369`.
3. Fix the `test_sql` shard 01 JUnit/summary_info mismatch in CI infrastructure.
4. `Check TC PRs`: finalize at the merge handoff.

## Evidence files

- Head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8369/e6775d8697e72bedbc393f240af7ce20b2a68d2a/providers/github-actions/runs/47475654984/attempts/1/` (`test_medium/summary.json`, `test_shell/summary.json`, `test_shell/failures/shell_06_issues_15_1h_bug_bts_14565_cases_bug_bts_14565_sh-5e61908999/`, `test_shell/failures/shell_06_issues_26_2h_cbrd_27099_cases_cbrd_27099_sh-c4babc8f81/`, `test_sql_by_cci/summary.json`, `test_sql_by_cci/failures/sql_13_issues_26_2h_cases_cbrd_28239_sql-0336b20995/`, `test_sql/raw/collect/failed.list`)
- Head observation: `.../pr-8369/e6775d8697e72bedbc393f240af7ce20b2a68d2a/observations/20261205T045919.537312345Z-852180-0`
- Baseline observation: `.../commits/7c02f03bcbb62165edde8970b5f4dce16ea41f6a/observations/20261205T050105.357097749Z-862271-0`
- Chronicle executions: 252342 (bug_bts_14565), 252358 (cbrd_27099), 252618 (cbrd_28239 test_sql); earlier crash evidence 224270, 233002, 249156, 251975
