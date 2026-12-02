# Code review: CUBRID/cubrid PR #8844 (CBRD-28051) at head 492c574637 (attempt 7)

- **Goal:** `cubrid-pr-flow` review attempt 7 of PR [#8844](https://github.com/CUBRID/cubrid/pull/8844), pinned at head `492c574637`, with the linked TC PRs reviewed against their rulebooks and the round-7 ping-pong check.
- **Engine result:** the one-commit delta fixes attempt 5/6's F-E1. `ALTER … ADD <column> INHERIT x OF <wider superclass>` and `ADD CLASS ATTRIBUTE … INHERIT …` are now rejected with -1397, the new column is rolled back with the ALTER, and the row stays updatable. The earlier replay suite shows no regression. **No engine finding remains.**
- **TC result:** the TC content runs clean (CTP 33/33 on this build), but two rulebook breaches are confirmed: the TC PR bodies and titles are still the bot defaults (T-1), and two TC comments say what their answer files do not show (T-2). Rule 4 of this review makes a confirmed rulebook breach blocking. **Verdict: `changes-required`, TC-only.**

| Field | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | #8844, ready for review, author `vimkim`, base `develop` |
| Base and merge base | `fc874e82ad819596628c9503d260dfd7b7b0756a` |
| Head | `492c57463761a38f95fed392c5645e379675d479` |
| PR comparison | `git diff fc874e82ad819596628c9503d260dfd7b7b0756a 492c57463761a38f95fed392c5645e379675d479`: 10 files, +561 -29, sha256 `7ff67086b4fe55f06b7b3c6bcb02b9fc2430145a69b66d1baa3644ef9484737f` |
| Incremental comparison | `git diff 171a4991d1b545c5a80eea324c19f763251ed2cc 492c57463761a38f95fed392c5645e379675d479`: 1 commit, `src/query/execute_schema.c` +18 -4, sha256 `6e65b267a850c66a7829c8c73a3e6912486de44bb68d1168f99b2d07f3357475` |
| TC PRs | [cubrid-testcases#4582](https://github.com/CUBRID/cubrid-testcases/pull/4582) `tc/pr-8844` at `b35ae02a27` (merge base `464d9f6c32`); [cubrid-testcases-private-ex#5283](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5283) `tc/pr-8844` at `6167d3f4c3` |
| Snapshot | 2026-12-03 KST; engine and TC heads rechecked before publication |
| Review mode | coordinator review of the engine delta with replays; one TC-rulebook reviewer agent (opus); coordinator CTP run |

## Verdict and follow-up

- **Verdict:** `changes-required`. Findings: P0 0, P1 0, P2 2 (T-1, T-2, both TC rulebook breaches), P3 6. **Blocking count:** 2.
- **Engine source:** no confirmed defect at this head within the inspected scope.
- **Follow-up review required:** yes, a delta review of the TC branches (and of any engine commit) after the TC fixes. The engine delta itself needs no further round.

## Prior blocking finding F-E1: fixed

The delta makes `do_alter_may_widen_instance_attributes` return `resolution_list != NULL` for `PT_ADD_ATTR_MTHD`. For that code the widening path reuses the savepoint that the ADD branch already took (`UNIQUE_SAVEPOINT_ADD_ATTR_MTHD`, `execute_schema.c:621`) instead of taking `UNIQUE_SAVEPOINT_CHANGE_INHERITANCE`, so a rejection also rolls back the new column installed by the first `dbt_finish_class`. The sizes are saved after that first finish, so only the growth from the INHERIT is measured. Every other clause keeps its attempt-5 behavior.

Coordinator replays on the installed `debug_gcc` build of `492c574` ([replay/](replay/)):

| Case | Statement | Result at 492c574637 | At 171a4991d1 (attempt 6) |
|---|---|---|---|
| F-E1 recheck ([fe1_recheck.out](replay/fe1_recheck.out)) | `alter table a6_c add attribute z int inherit x of a6_b` | -1397 (16360 B); `x` stays `BIT(8)` from `a6_a`, no `z`; UPDATE ok | accepted, `x` became `BIT(1600)`, UPDATE failed |
| A7-2 | same ALTER whose widening fits (`bit(64)`) | accepted; `x` from `b2_b`, `z` added, UPDATE ok | — |
| A7-3 | ADD+INHERIT on a class whose **subclass** holds the big row | -1397; `x` unchanged in both classes; UPDATE ok | — |
| A7-4 | ADD whose own new column overflows, with INHERIT attached | rejected by the ADD check (16357 B); nothing added | — |
| A7-5 | `add class attribute ca int inherit x of b5_b` (hornetmj's shape) | -1397 (16356 B); no `ca`, `x` unchanged; UPDATE ok | — |
| A7-6 ([a7_notnull_hard.out](replay/a7_notnull_hard.out)) | `add attribute nn int not null inherit …` with `add_column_update_hard_default=yes` | fits: accepted, row filled with 0; widening past the limit: -1397, nothing added | — |
| A7-7 no-autocommit ([a7_txn.out](replay/a7_txn.out)) | INSERT, then a rejected ADD+INHERIT, then COMMIT | the INSERT survives (2 rows), no `z`, both rows update | — |

Notes:
- A7-6 without the parameter failed with "existing NULL values" for a plain `ADD … NOT NULL` too ([a7_notnull_ctrl.out](replay/a7_notnull_ctrl.out)): that is this environment's `add_column_update_hard_default` default, not the change. It was rerun with the parameter on.
- Regression: the attempt-5 replay suite was rerun on a fresh database (`a5_rerun/`). All ten outputs match attempt 5 except the trailing `EXIT=` lines and `a5_paths` case 5, which is F-E1 and now flips from accepted to rejected.
- `cubrid checkdb` exit 0 on both replay databases. `ctest -R "oos_sql_|oos_workspace"`: 33/33 passed. The full `ninja` build fails only in `unit_tests/oos/test_oos_{vacuum,real_vacuum}_server.cpp` (`heap_alloc_new_pages` arity), which is the same pre-existing develop break as in attempts 4-6; the engine and its install are complete.
- `cubrid-static-check 171a4991d1..492c574637` ([static-check-delta.md](static-check-delta.md)): 0 new cppcheck, clang-tidy, or clone findings; `do_alter_one_clause_with_template` CCN 197 → 198.
- Source-only note, not a finding: when `do_save_min_record_sizes` itself fails in the ADD+INHERIT path, the code returns after `dbt_abort_class` without rolling back to the ADD savepoint. The pre-existing `do_add_resolutions` failure path of the same ADD clause behaves the same way, and the save fails only on fetch or allocation errors.

## TC review (rule 4)

Rulebooks read from `origin/develop`: cubrid-testcases `sql/AGENTS.md`, `sql/rules/writing-rules.md`, `sql/rules/test-perspectives.md`; private-ex `shell/AGENTS.md`. Full reviewer report: [reviewer-tc/report.md](reviewer-tc/report.md).

**Checker output** ([tc-rules-check.txt](tc-rules-check.txt)), `cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 8844 --base origin/develop --fetch`: `PASS: 0 error(s), 6 warning(s), 0 waived, 6 TC file(s) checked`. The warnings are five commit subjects that do not start with `Add sql testcase for`/`Revise testcase for`, and a comment in `cbrd_26659_oos_bigone.sql:29` that may state an expected result.

**CTP run on this build** (native testkit, attempt `~/tk/a7b`, verify exit 0): `sql/_36_guava/cbrd_28051` (4 files), `sql/_36_guava/cbrd_26659` (28 files), and `sql/_01_object/_01_type/_002_bit_varbit/1003`: **33/33 success**. The answer files match the output of `492c574637`. A first attempt (`~/tk/a7`) failed in setup because its preflight ran outside the worktree; it is kept. The JDBC driver came from the `CBRD-28051` install, built from the same `cubrid-jdbc` submodule commit `75451af4`.

**What the TCs get right:**
- Cases 11 and 12 of `cbrd_28051_force_inline_inheritance` (the F-E1 cases) take the bug path: at `171a4991d1` the Case 11 ALTER was accepted (attempt-6 replay of the same statement shape), and now it prints -1397 with no `z` and `x` still `BIT(8)`.
- Every `evaluate` label and Coverage line of the four new `cbrd_28051` files matches its answer file (reviewer check, per case). Placement under `_36_guava/cbrd_28051` fits the issue (a Sub-task with Planned Version `guava`, not Correct Error).
- The private-ex `histogram.answer` line `HEAP_GET_MAXSLOTTED_RECLENGTH … 0+ …` is justified: `check_min_record_size` (`schema_manager.c`) now calls `heap_get_maxslotted_reclength` on CREATE, an existing request (`network.h:113`); its position follows the enum order.

### T-1 [P2, rulebook]: both TC PRs still carry the bot's default title and body

- cubrid-testcases#4582 is **no longer a draft**, but its title is `[CBRD-28051] Draft: TC changes for PR CUBRID/cubrid#8844` and its body is the bot default ("This is a draft PR for testing TC changes…").
- `sql/AGENTS.md` → The PR: the body starts with the Jira link and the engine PR, then the cases and the builds the TC ran on (with and without the change), and a changed answer file needs a line saying which lines changed and why. Two existing answer files change here with no explanation in the PR: `cbrd_26659_oos_bigone.answer` (+9 -15: `0`→`Error:-1428`, two `Error:-1397`→`Error:-493`, row and count blocks removed) and `1003.answer` (the first CREATE now prints `Error:-1428`). The reasons exist only in commit messages.
- private-ex#5283 (still a draft) has the same default body, and the reason for the new `histogram.answer` line is only in commit `638f4b5505`; `shell/AGENTS.md` asks for it in the PR.
- **Fix:** rewrite both PR titles and bodies: Jira link, engine PR, case list, builds with and without the change (for example `develop fc874e82ad`: Case 11 accepted / `492c574637`: Case 11 -1397), and the changed answer lines with their reasons.

### T-2 [P2, rulebook]: two TC comments say what their answer files do not show

- `cbrd_28051_force_inline_inheritance.sql:39`: `-- Each table has a row with a 16100-byte FORCE_INLINE value … and a row with a 100-byte value.` `fi_add`, `fi_i_c`, `fi_d_c`, `fi_c_c`, `fi_n_c`, and `fi_m_c` get only the 16100-byte row; the answer shows one row for each. Breaks writing-rules "Make every label, comment, and line of the header block say what its query and its answer file actually show".
- `cbrd_26659_oos_bigone.sql`: since the CREATE of `t_oos_big_over` is now rejected with -1428, Cases 1 and 2 print `Error:-493` (no such table) three times each. They check a different error from the refusal they were written for (test-perspectives "a statement that must be refused prints the error code of that refusal, not another error"). The -1428 itself prints before any label and is explained only by a `--` comment (the checker's warning), and the header still says that each case prints "the row count after each rejection".
- **Fix:** correct line 39 to name the tables that hold the 100-byte row. In `cbrd_26659_oos_bigone`, make the rejected CREATE a labelled case with a `db_class` check after it, and drop Cases 1 and 2 (their path is covered by `cbrd_28051_fixed_part_ddl` Case 3) or rewrite them, updating the header.

### Minor (P3, non-blocking)

1. **TC for `ADD CLASS ATTRIBUTE … INHERIT`:** hornetmj's review of `171a4991d1` (comment 4773506721) asked for one TC case each for `ADD COLUMN … INHERIT` and `ADD CLASS ATTRIBUTE … INHERIT` and said approval would follow. Only the first was added (Cases 11 and 12). The class-attribute shape takes a different path (no ADD-clause row check; only the widening check), and replay A7-5 shows the engine handles it. That review thread has no reply yet.
2. **File split** (writing-rules "split … only when the scenarios need different setup"): four `cbrd_28051` files; `fixed_part_ddl` and `self_ref_drop_super` are both -1428 checks without data, and `force_inline_add_column` and `force_inline_inheritance` share the FORCE_INLINE row pattern. Inheritance Case 1 repeats add_column Case 1.
3. **Effect checks:** `force_inline_add_column` Cases 2 and 3 do not select the catalog after the accepted ADD COLUMN, and Case 9 checks the refused ALTER on `t_super` only with `show create table t_sub`.
4. **ORDER BY:** `select id, v, … from t_sub;` (add_column Case 9) and similar single-row selects have no ORDER BY.
5. **Commit subjects:** five sql commits and private-ex `638f4b5505` do not use `Add sql testcase for`/`Revise testcase for`, and some commits mix a new TC with an existing TC's answer change. Do not rewrite pushed history; use the form for the next commits.
6. **Carried from attempt 5:** when a DROP of a superclass is rejected by the subclass check, -1428 reports "Cannot define class <subclass>" (already in the PR Remarks).

Carried unverified risk (not counted): **R-1 (low)**, a possible lock-upgrade deadlock between concurrent DDLs on one hierarchy from the read fetch of subclasses before the DDL; one side aborts, no data damage.

## Ping-pong check (round 7)

- The engine discussion has converged. F-E1 was an implementation gap measured against the option-A scope the author chose in round 4, it was raised independently by hornetmj, and it is now fixed. No engine finding remains, so there is nothing to bounce.
- T-1 and T-2 are new only because this is the first round whose instructions include the TC rulebook review (rule 4). They are clear rulebook breaches with mechanical fixes, not spec or design trade-offs, so `needs-decision` does not apply.

## Other state

- **CI at this head** (`/run all` posted 2026-12-02T19:00Z): build (debug, release) and `test_medium` succeeded; `test_sql`, `test_sql_by_cci`, and `test_shell` were still pending at publication. `Check TC PRs` FAILURE is the TC Merge Gate while both TC PRs are open, as expected.
- **Approval gate:** `REVIEW_REQUIRED`; hornetmj's latest review (on `171a4991d1`) is a comment that requests the F-E1 fix and TC cases. No approval exists yet.

## Coverage and budget

- **Coverage:** [coverage.md](coverage.md). The engine delta (1 file) was reviewed by the coordinator with replays; the rest of the engine patch is unchanged since attempt 5, whose coverage applies. Both TC PRs were reviewed in full against their rulebooks by one reviewer agent and checked by the coordinator (CTP run, spot reads of each claimed breach).
- **Budget:** bounded default mode, no explicit limit and no hard enforcement. One reviewer agent (opus, about 152k tokens, 35 tool calls). No other usage telemetry.
- **Local run directory:** `~/.local/state/cubrid-code-review/runs/pr-8844-492c574637-a7/`.
