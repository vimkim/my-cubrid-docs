I could not run any TC or CI myself, so every verdict below comes from reading the `.sql` files, the answer files and the engine diff.

# Testcase review for CUBRID/cubrid#8844 (CBRD-28051)

## Verdicts

**CUBRID/cubrid-testcases#4582 (b35ae02a27): the content is sound, but the PR metadata must be fixed before merge.**
- In every new file, each `evaluate` label and Coverage line matches its answer file, with one wrong comment in the inheritance file (F3).
- The newest commit (Cases 11 and 12 of `cbrd_28051_force_inline_inheritance`) is correct and exercises the bug path. Case 11 would fail on develop, and also on the earlier PR commit 171a4991d1, which did not yet check this case.
- Placement under `_36_guava/cbrd_28051` is correct. Jira shows CBRD-28051 as a Sub-task (of a Task), with no Fix Version and Planned Version `guava`. It is not a Correct Error issue.
- The PR is **no longer a draft**, but it still has the default title and body. The body has no Jira link, no cases, no builds with and without the change, and no explanation of the changed answer lines.

**CUBRID/cubrid-testcases-private-ex#5283 (6167d3f4c3): the answer change is correct; only the PR metadata is missing.**
- The added line is `HEAP_GET_MAXSLOTTED_RECLENGTH      0 X          0+         0 b,   0.0 s` at `histogram.answer:13`.
- The PR does **not** add a new request. `NET_SERVER_HEAP_GET_MAXSLOTTED_RECLENGTH` is already on develop (`src/communication/network.h:113` at fc874e82ad, used by `log_applier.c`).
- What the PR adds is the first call to it from CREATE: `check_min_record_size()` in `src/object/schema_manager.c:13160` calls `heap_get_maxslotted_reclength()` whenever the smallest record grows. That is always true for a new user class, so `create table t1(id int)` in `test2.sql` sends the request once.
- The line's position is right: the histogram follows enum order, and the request sits after `HEAP_CREATE` (network.h:107) and before `BTREE_FIND_UNIQUE` (:140).
- The column padding fits the reply: 0 bytes sent (1 digit) and 4 bytes received (1 digit), the same shape as the `MNT_SERVER_START_STATS` line.
- No other shell or SQL answer file holds a request histogram (grep for `HEAP_CREATE  `).
- The PR is still a draft.

## Findings

| id | file:line | rule anchor | severity | evidence |
|---|---|---|---|---|
| F1 | PR #4582 body and title | sql/AGENTS.md "The PR" (body starts with the Jira link and engine PR, then cases and builds); "Before the PR" (write the results without and with the change); "When you change an existing answer file, write in the PR which lines changed" | **blocking (pre-merge)** | The body is the bot default ("This is a draft PR for testing TC changes…"). Title: `[CBRD-28051] Draft: TC changes for PR CUBRID/cubrid#8844`. `isDraft:false`, so the title rule applies now. Not explained anywhere in the PR: `cbrd_26659_oos_bigone.answer` (numstat 9 added, 15 removed: `0`→`Error:-1428`, two `Error:-1397`→`Error:-493`, row and count blocks removed) and `1003.answer` (the first CREATE now prints `Error:-1428`). The reasons are only in commit messages 4fbb39bb6 and 696431a1a. |
| F2 | PR #5283 body and title | shell/AGENTS.md "Start the PR title…Jira link on the first line"; "When you change an answer file, write in the PR which lines changed and why" | **blocking (pre-merge)**; the title is only a pre-merge item while the PR is a draft | Default body. The reason for the new line is only in commit 638f4b5505. |
| F3 | inheritance.sql:39 | writing-rules "Make every label, comment, and line of the header block say what its query and its answer file actually show" | minor | The comment reads `-- Each table has a row with a 16100-byte FORCE_INLINE value ... and a row with a 100-byte value.` But fi_add, fi_i_c, fi_d_c, fi_c_c, fi_n_c and fi_m_c get only row 1. The answer shows only `1     1     16100` at lines 25, 80, 109, 168 and 195. |
| F4 | bigone.sql:9-13, 28; answer:4-25 | Same rule; test-perspectives "a statement that must be refused prints the error code of that refusal, not another error"; "Leave out … cases that neither the reproduction nor the check needs" | minor | The header still says `BIT(140000) keeps 17500 bytes` and `Each case prints … the row count after each rejection`. Cases 1 and 2 now print `Error:-493` three times each, from a missing table, and check nothing about CBRD-26659. The `Error:-1428` of the CREATE prints before any label, and only a `--` comment explains it (already flagged by the checker). Suggestion: make the CREATE a labelled case followed by a `db_class` count, and drop the INSERT cases. Their "rejected with no OOS value" path is now covered by `cbrd_28051_fixed_part_ddl` Case 3 (`Error:-1397`, answer:39). |
| F5 | cbrd_28051 directory, 4 files | writing-rules "split … only when the scenarios need different setup or … large data" | minor | `fixed_part_ddl` and `self_ref_drop_super` are both -1428 checks with no data and no shared setup that differs. `force_inline_add_column` and `force_inline_inheritance` use the same 16100-byte FORCE_INLINE row pattern. A split into a -1428 file and a -1397 file is defensible; four files are not. |
| F6 | inheritance.sql:41-47 vs add_column.sql:25-34 | sql/AGENTS.md "search the existing TCs … drop the scenario or turn it into a variant" | note | Inheritance Case 1 ("contrast") repeats add_column Case 1: the same 16100-byte row, `add column pad bit(1600)`, and -1397. |
| F7 | add_column.sql:86-89 (Case 9) | test-perspectives "after a refused statement, check that the catalog … did not change" | minor | The refused ALTER targets `t_super`, but only `show create table t_sub` runs. SHOW CREATE of a subclass does not list inherited columns (see fixed_part answer:140), so a `pad` added to t_super would not show. Only the UPDATE result of `1` covers it indirectly. |
| F8 | add_column.sql:37-45 (Cases 2 and 3) | test-perspectives "After a DDL … succeeds, check its effect with a SELECT" | minor | Nothing confirms that `pad bit(64)` and `pad2 bit(1600)` exist; the cases only show row values. |
| F9 | fixed_part.sql:50; add_column.sql:52, 65 | test-perspectives "ORDER BY on … a unique key" | note | `select id, v from t_ok_var;` and similar queries have no ORDER BY. They return one row today, but a regression that lets row 2 in would print in an unstable order. |
| F10 | commits dacaf34cd, ebe2fa565, 4fbb39bb6 (sql); 15912a2cb | sql/AGENTS.md "Put a new TC and a change of an existing TC … in separate commits … write … why" | minor; do not rewrite pushed history | These commits change the new cbrd_28051 files together with `1003.answer` or `cbrd_26659`. 15912a2cb has an empty message body. b35ae02a2 says "Revise" for a TC that is new in this PR. |
| F11 | private-ex 638f4b5505 | shell/AGENTS.md: commit subject `Revise testcase for …` | minor; history | Same issue as the checker's warning on the sql commits, in this repo. |

## Per-file checklist

**`cbrd_28051_force_inline_inheritance` (newest commit first)**
- **Case 11:** the ALTER prints `Error:-1397` (answer:269). The catalog query then returns only `x     BIT     8     fi_w_a` (answer:272), with no `z` row. The UPDATE prints `1`, and the rows are 16100 and 100 bytes. This matches the label and the Coverage line.
- **Case 11 bug path:**
  - On develop, the ALTER would be accepted and the UPDATE would then print -1397.
  - At 171a4991d1, `do_alter_may_widen_instance_attributes` returned `false` for `PT_ADD_ATTR_MTHD`, so the ALTER would also be accepted.
  - The `z`-not-added check also catches the savepoint fix (`widen_savepoint = UNIQUE_SAVEPOINT_ADD_ATTR_MTHD`).
- **Case 12:** DELETE prints `1` and the ALTER prints `0`. The catalog shows `x BIT 1600 fi_w_b` and `z INTEGER … null`, and the row `2 1 7 100`. This matches the label.
- **Cases 1–10:** the error codes, `prec` and `from_class_name` values all match their labels. Case 4 lists both superclasses, Case 5 shows a class count of 1, and Case 10 shows only `fi_m_b`.
- **Header:** no `'`, `?`, trailing `;` or `--`, and Coverage lists 12 cases.
- **Cleanup:** drops at the start and end cover all 22 tables, including those dropped inside Cases 9 and 10.
- **Comment:** see F3.

**`cbrd_28051_fixed_part_ddl`**
- All 14 labels match their answers. The boundaries are `bit(129568)` accepted and `bit(129576)` giving -1428. Cases 7 and 10 check the schema with SHOW CREATE afterwards.
- Bug path: Cases 2, 4, 5, 7, 9, 10 and 12 would succeed on develop.
- Case 13 checks only "at the limit". SQL cannot build a legacy over-limit table, so the `new_size <= old_size` branch is not exercised (a note, not a defect).
- Cleanup is complete. See F9.

**`cbrd_28051_force_inline_add_column`**
- All 9 labels match their answers. Case 4 (no FORCE_INLINE) and Case 6 (OOS default) are proper controls.
- Bug path: Cases 1, 5, 7 and 9 change on develop.
- See F7 and F8.

**`cbrd_28051_self_ref_drop_super`**
- All 4 cases match their answers. Case 4 prints `Error:-1428`, an `a_sup` count of 1, and a `c_sub` count of 2. The bug path holds.
- Split: see F5.

**`1003` (existing TC)**
- numstat 10 added, 0 removed. The old first CREATE now prints `Error:-1428`, and the old `0` line now belongs to the Case 2 CREATE.
- The labels match. The successful Case 2 CREATE under the same name shows that Case 1 left no class behind.
- The header is fine. The PR explanation is missing (F1).

**`cbrd_26659_oos_bigone` (existing TC):** the labels are honest about `-493`, but the header is stale and the cases are now empty (F4). The PR explanation is missing (F1).

**`histogram.answer` (private-ex):** justified by the engine change, as explained under the verdicts.

## Not verified
- I ran nothing, so I did not confirm the answer files byte for byte or check whether the CCI run needs a `.answer_cci`.
- No run on a build without the change appears in either PR.
- I did not check CI results of the TC branches.
- The Jira Fix Version is empty in the cached issue; placement relies on the Planned Version `guava`.