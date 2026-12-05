# CI analysis (warning report): CUBRID/cubrid#8954 at b259dd393e

> **Warning:** `cubrid-ci verify` did not validate `test_sql` (`collection_failed`, integrity error), so `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`, `comparison_scope: none`). The exact merge-base baseline is `unavailable`: merge base `7c02f03bcb` has no exact-commit gha-ci statuses. This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files.

**Result:** Three testcases fail. The PR changes only OOS file code (`src/storage/oos_file.cpp`, `oos_file.hpp`, and the unit test `unit_tests/oos/test_oos_identity_stamp.cpp`). No failure points to that code. Each failure also occurs on many unrelated PRs.

- `test_shell` (validated): `cbrd_27099.sh` gets `NOK setup failed` because a READ page lock wait times out. CBRD-28593 (`[TC][flaky]`, Develop) tracks this flaky case. Chronicle has 71 failures and 771 passes since 2026-11-26.
- `test_shell` (validated): `bug_bts_14565.sh` gets a csql core. The assertion in `sm_ch_name` fails when `sensitivity_label_drop_of_dropped_class` runs during a concurrent `DROP`. This crash started on 2026-12-03, after the Sensitivity Label merge (CBRD-27358, #8815). Chronicle has 21 failures and 2017 passes. No active JIRA issue tracks it. This is a new-bug candidate.
- `test_sql_by_cci` (validated) and `test_sql` (*raw*): `cbrd_28239.sql` gets a different `show trace` plan shape. This testcase was added on 2026-12-04 and fails on almost all develop PRs since then. No JIRA issue tracks it. This is a new-bug candidate. The same candidate is in the earlier report for head `2096884a17` ([ci-analysis.md](ci-analysis.md)).

**Next action:** File JIRA issues for `bug_bts_14565.sh` (Sensitivity Label drop crash) and `cbrd_28239.sql` (answer drift). Then decide on the proposed `cubrid-tcr` rules below. Automatic rerun is not recommended: two failures have no `known` rule, `cbrd_28239.sql` almost always fails, and the `test_sql` evidence is not validated.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8954](https://github.com/CUBRID/cubrid/pull/8954) draft, `[CBRD-27981] Check the link stamp of every OOS continuation chunk`, head `b259dd393e823dd81760fd3410c6c038dbaee14c`, base `develop` |
| Changed files | `src/storage/oos_file.cpp`, `src/storage/oos_file.hpp`, `unit_tests/oos/test_oos_identity_stamp.cpp` |
| Run | [47489357335](https://github.com/CUBRID/cubrid/actions/runs/47489357335) attempt 1; cubrid-ci-watch request 209 |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`; `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`, identity `established`; collected 2026-12-05T07:38:23Z |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8954/b259dd393e823dd81760fd3410c6c038dbaee14c/observations/20261205T073812.361283122Z-1863806-0` |
| Testcases | `tc/pr-8954`: cubrid-testcases `70c65341ef` (medium, sql, sql_by_cci), cubrid-testcases-private-ex `69bfe61a0f` (shell); both objects exist locally |
| Builds | debug `b259dd393e` (shell, sql, medium); release `b259dd393e` (sql_by_cci) |
| Baseline | target `develop` `7c02f03bcb`, merge base `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` (observed 2026-12-05T07:38:49Z); `collect-base` exit 3, `verify` exit 3, all four suites `not_observed`: `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | FAILURE | validated | 3794 tests, 3762 passed, 1 failure, 1 error, 30 skipped |
| `test_sql` | FAILURE | **collection_failed** | *raw* `collect/failed.list`: 1 case (shard 03); *raw* shard `summary_info` totals 17979, 1 fail (shard 03) |
| `test_sql_by_cci` (opt-in; the PR reports it) | FAILURE | validated | 17998 tests, 17997 passed, 1 failure |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | TC merge gate ([run 47489255345](https://github.com/CUBRID/cubrid/actions/runs/47489255345)): `TC changes are not on TC develop yet`. This is separate from the regression suites. Finalize it at the merge handoff. |

Acquisition ledger: all requested shards are `retained` (medium 1, shell 50, sql 10, sql_by_cci 10). The `test_sql` failure is in validation, not in acquisition. Binary budget: 0 of 512 MiB used, no artifacts.

`test_sql` diagnostic (`identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/`. The same mismatch occurs on PRs #8903, #8956, #8958, #8963, #8964, #8967, #8369 and on the previous head of this PR. It is a CI result-recording problem, not a failure of this PR. The 19 cases have no validated verdict.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` (shard 00) | `shell/_06_issues/_26_2h/cbrd_27099/cases/cbrd_27099.sh` | failure | `cbrd_27099-1 : NOK setup failed`; `timed out waiting on READ on page 0\|1601 ... (null) to release the page lock` (signature `page-lock-read-timeout-setup`) | uncomparable | known flaky (CBRD-28593) | unlikely | high |
| `test_shell` (shard 15) | `shell/_06_issues/_15_1h/bug_bts_14565/cases/bug_bts_14565.sh` | error | csql core: `sm_ch_name: Assertion header->ch_type == SM_META_ROOT \|\| SM_META_CLASS failed` (schema_manager.c:5257) from `sensitivity_label_drop_of_dropped_class` (sensitivity_label.cpp:1049) / `sm_delete_class_mop` / `do_drop` (signature `sensitivity-label-drop-class-crash`) | uncomparable | new-bug candidate (develop crash) | unlikely | high |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | 3× `show trace`: answer `SCAN (temp) > HASHJOIN > BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` (signature `trace-hashjoin-vs-hash-probe`) | uncomparable (develop has no baseline for this suite) | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* JUnit `UnexpectedResult`) | same diff as the CCI row | uncomparable | new-bug candidate | unlikely | high |

Reconciliation: validated head failures 2 (shell 1, sql_by_cci 1) and errors 1 (shell); *raw* test_sql 1. Shared with base 0, additional on head 0, uncomparable 3 (+1 raw), base-only 0, because there is no baseline.

## Analysis by cause

### A. `cbrd_27099.sh`: READ page lock timeout during setup (known flaky)

- **Observed:** Step 1 setup runs 14 statements, then fails with `ERROR: Your transaction (index 1, ...) timed out waiting on READ on page 0|1601. You are waiting for user(s) (null) to release the page lock.` The case took 21 s.
- **Observed (history):** `cubrid-tcc history ... --suite test_shell` returns `SEEN_BEFORE`: 71 FAIL, 771 PASS, first failure 2026-11-26T08:47Z. This run is execution 253312 (run 47489357335, shard 00, engine `b259dd393e`, testcase `69bfe61a0f`). Recent failures on PRs 8362, 8908, 8903, 8369, 8958 (2026-12-05).
- **Observed (registry):** `cubrid-tcr` `no_match` (no rule); the occurrence was recorded against signature `page-lock-read-timeout-setup`. A `tracks` link to CBRD-28593 exists (`[TC][flaky] cbrd_27099.sh: 원격 DML이 페이지 래치 대기 시간 초과로 실패해 커밋 직후 가시성 검사가 NOK가 된다`, Develop). `cubrid-jira-dup candidate-find` ranks CBRD-28593 first. `cubrid-tc-health pr 8954` (cached snapshot) classifies it as `flaky`.
- **Inference:** This is the CBRD-28593 flaky failure, not caused by the PR. The PR does not change page latching or locking.
- **Unknown:** Which holder keeps the page lock (the holder is `(null)`).
- **Falsifier:** The case fails repeatedly on this head but passes repeatedly on `develop` `7c02f03bcb` under the same runner load.
- **Action:** None for this PR. Follow CBRD-28593. Decide on the proposed rule.

### B. `bug_bts_14565.sh`: csql core in `sensitivity_label_drop_of_dropped_class` (new-bug candidate)

- **Observed:** The testcase runs `init-data.sh` in the background and runs `csql -i 2.sql` up to 300 times. csql aborted: `sm_ch_name` asserts `header->ch_type == SM_META_ROOT || header->ch_type == SM_META_CLASS` (schema_manager.c:5257). The stack is `sm_ch_name` ← `sensitivity_label_drop_of_dropped_class` (sensitivity_label.cpp:1049) ← `sm_delete_class_mop` (schema_manager.c:13965) ← `db_drop_class_ex` ← `do_drop`. The process is the client (`csql`), not the server.
- **Observed (history):** `cubrid-tcc history ... --suite test_shell` returns `SEEN_BEFORE`: 21 FAIL/ERROR, 2017 PASS, first failure 2026-12-03T14:54Z. This run is execution 253327 (shard 15, engine `b259dd393e`, testcase `69bfe61a0f`). Recent errors on PRs 8973, 8975, 8369, 8958, 8964 (2026-12-05).
- **Observed (registry):** `cubrid-tcr` `no_match`; the occurrence was recorded against signature `sensitivity-label-drop-class-crash`. The only link is `suspected` CBRD-27358 (`CUBRID Sensitivity Label`, Resolved/Fixed), which is the feature issue, not a bug report. `cubrid-jira-dup candidate-find` found no active issue (nearest CBRD-27688 `[Regression] Core dumped in sm_ch_name at schema_manager.c:4895`, Closed; CBRD-27359 design, Resolved). `cubrid-tc-health` (cached) classifies it as `lax_flaky`.
- **Inference:** An intermittent client crash in Sensitivity Label drop handling that entered `develop` with #8815 (merged 2026-12-03T07:14Z). The class object passed to `sm_ch_name` has an invalid header (`clobj` points to an empty string), which suggests a freed or already decached class object during a concurrent drop. The PR does not touch schema manager, sensitivity labels, or client code.
- **Unknown:** The exact race. There is no reproduction.
- **Falsifier:** The crash does not occur on `develop` after #8815 when run many times, or it occurs on `develop` commits before #8815.
- **Action:** File a JIRA bug for the Sensitivity Label drop crash (owner of CBRD-27358) and link it in `cubrid-tcr`. Decide on the proposed rule.

### C. `cbrd_28239.sql`: `show trace` plan shape differs from the answer (new-bug candidate)

- **Observed:** `test_sql_by_cci` compares with `answers/cbrd_28239.answer` (there is no `.answer_cci`). Each of three `show trace` statements expects `HASHJOIN` with `BUILD`/`PROBE` under a temp scan. The actual trace has `SCAN (hash_probe: #?)` and `SUBQUERY (uncorrelated) > HASH BUILD #?`. The *raw* `test_sql` shard 03 JUnit has the same diff. The testcase was added by cubrid-testcases `2d18e802e` (#4673, CBRD-28239, 2026-12-04 07:13Z).
- **Observed (history):** History for `test_sql_by_cci` is not available (no Chronicle suite). `test_sql` is not validated in this run, so this run's `test_sql` occurrence was not indexed. Earlier `cubrid-tcr` notes (PRs 8903, 8955, 8956, 8958, 8963, 8964, 8967, 8369) record 89 FAIL / 2 PASS on 50 PRs; the only passes are on #8911 pre-merge engine `ac281f1009`.
- **Observed (registry):** `test_sql_by_cci` verdict `known_job` (rule `sql-by-cci-every-branch-20270108`, no tracking issue; its `not_covered` text does not cover this symptom). `cubrid-jira-dup candidate-find` found no matching issue (nearest CBRD-27314, CBRD-28013, CBRD-26719, CBRD-28112, all different). `cubrid-tc-health` (cached) classifies it as `untriaged_repeated` with no tracking issue.
- **Inference:** The answer from #4673 does not match the trace of the current develop engine. Earlier notes suspect a semantic merge conflict between #8911 and 23 develop commits that were merged before it. The PR does not touch the optimizer, hash join, or trace output.
- **Unknown:** Whether the answer or the engine is wrong, and which develop commit causes the difference (not bisected).
- **Falsifier:** The case passes on `develop` `7c02f03bcb` with testcase `70c65341ef`.
- **Action:** File a `[TC][seems-broken]` JIRA issue under the December CI TC health EPIC (CBRD-28582) and fix the answer or the engine. Decide on the proposed rule.

## Baseline comparison

`collect-base` resolved target `develop` `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` and merge base `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` (the PR head is rebased on the target tip; observed 2026-12-05T07:38:49Z). The collector observed all four suites as `not_observed` (no exact-commit gha-ci statuses on the merge base), so there is no validated summary. `baseline: unavailable`. No head failure is classified as shared or additional. `test_sql_by_cci` has no develop baseline by design.

## Testcase history scope

`cubrid-tcc 0.3.0`. `sync-data --run 47489357335 --suite test_shell --revisit-limit 0` indexed this run; both shell failures are matched by run and shard with engine `b259dd393e` and testcase `69bfe61a0f`. `cubrid-tcr` gives the shell sync hint `--missing --since 2026-11-21T08:10:08Z --until 2026-11-25T01:56:09Z`; it was not run, so history before 2026-11-25 can be incomplete. `test_sql` was not synced because its evidence is not validated. History for `test_sql_by_cci` is not available. Symptom equality for earlier occurrences comes from the registry signatures and earlier notes; retained bytes of earlier executions were not reread in this analysis. History does not establish identical root causes or exempt the PR from CI requirements.

## Registry writes and proposals

Writes done (then `cubrid-tc-health refresh --wait`, completed 2026-12-05T07:42:22Z):

- `cubrid-tcr check --ci-attempt ... --record` for `test_shell`: recorded `cbrd_27099.sh` against `page-lock-read-timeout-setup` and `bug_bts_14565.sh` against `sensitivity-label-drop-class-crash`.
- `cubrid-tcr check --ci-attempt ... --record` for `test_sql_by_cci`: `known_job`, nothing recorded.
- `cubrid-tcr note` on `bug_bts_14565.sh` (`test_shell`), `cbrd_27099.sh` (`test_shell`), and `cbrd_28239.sql` (`sql`): this occurrence, run, and counts.

Proposed rules (not added; need user approval through `cubrid-tcr rule add` without `--yes` first):

- `cbrd_27099.sh` (`test_shell`), signature `page-lock-read-timeout-setup`, issue CBRD-28593: `known` flaky.
- `bug_bts_14565.sh` (`test_shell`), signature `sensitivity-label-drop-class-crash`: `known` after a JIRA bug is filed.
- `cbrd_28239.sql` (`test_sql`), signature `trace-hashjoin-vs-hash-probe`: `known` after a JIRA issue is filed.

## Actions

1. File a JIRA bug for the `bug_bts_14565.sh` csql crash in `sensitivity_label_drop_of_dropped_class` (Sensitivity Label owner).
2. File a `[TC][seems-broken]` issue for `cbrd_28239.sql` and fix the answer or the engine (owner of cubrid-testcases #4673 / CBRD-28239).
3. Decide on the three proposed `cubrid-tcr` rules.
4. Run CI again after the `cbrd_28239` fix reaches `develop` and `tc/pr-8954`. A rerun before that will fail on `cbrd_28239.sql` again.
5. The `test_sql` shard 01 JUnit/summary_info mismatch (19 PL/CSQL cases) repeats on many PRs. It needs a CI infrastructure fix.

## Evidence files

- Head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8954/b259dd393e823dd81760fd3410c6c038dbaee14c/providers/github-actions/runs/47489357335/attempts/1/` (`test_shell/summary.json`, `test_shell/failures/shell_06_issues_26_2h_cbrd_27099_cases_cbrd_27099_sh-c4babc8f81/`, `test_shell/failures/shell_06_issues_15_1h_bug_bts_14565_cases_bug_bts_14565_sh-5e61908999/`, `test_sql_by_cci/summary.json`, `test_sql_by_cci/failures/sql_13_issues_26_2h_cases_cbrd_28239_sql-0336b20995/`, `test_sql/raw/collect/failed.list`, `test_sql/raw/shards/03/linux_sql_64bit_optdebug.xml`)
- Baseline output: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/7c02f03bcbb62165edde8970b5f4dce16ea41f6a/`
- Chronicle executions: 253312 (`cbrd_27099.sh`), 253327 (`bug_bts_14565.sh`)
