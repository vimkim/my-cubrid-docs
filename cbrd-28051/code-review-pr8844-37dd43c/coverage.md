# Coverage: PR #8844 attempt 2 (head 37dd43c4cc)

Delta `42671ec18852ac708933aa45e42dc3b9de26497b..37dd43c4ccdee3ad0658592b482cffb3eccedf1b`. The other PR paths (`msg/*/cubrid.msg`, `src/base/error_code.h`, `unit_tests/oos/sql/*.cpp`) are unchanged since attempt 1; see the [attempt-1 coverage](../code-review-pr8844-42671ec/coverage.md).

| Changed path or invariant | Primary reviewer | Second owner | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `schema_manager.c` `sm_min_record_size`: `tp_Type_null` counted as `OR_OID_SIZE` (F-C1 fix) | R1 Systems (opus) | Coordinator replay | Level 3 source argument (S1–S6). Level 5 replay: `fc1_fc2.sql` probes A, B and C, plus the 16236 boundary. | Fixed, no regression | None |
| `schema_manager.c` `sm_delete_class_mop`: subclass check after `flatten_subclasses` (F-C2 fix) | R1 Systems | R2 (unwind, shared question) | Level 3 from both reviewers. Level 5 replay: `fc1_fc2.sql` probes D and E, `drop_unwind*.sql`, `checkdb`. | Fixed. New P3 **F-D1** (template leak) | Fix: free `template_` |
| **Shared question:** does a rejected DROP leave anything irreversible or leak? | R1 (opus) | R2 (sonnet) | R1 and R2 answered independently and reached the same answer: no irreversible effect, but `template_` leaks. Greptile reported the leak too. | F-D1 confirmed by gdb (level 4) | None beyond the fix |
| `execute_schema.c` `do_check_force_inline_rows_fit_in_hierarchy`: visited list, `ml_free` | R2 Concurrency/recovery (sonnet) | Coordinator replay | Level 3. Level 5: `diamond2_*` with a gdb `SCAN` trace. | Fixed (Greptile's P2), no leak | None |
| `execute_schema.c` `ER_LK_UNILATERALLY_ABORTED` guard | R2 | — | Level 3. Matches L1432 and L1446. | OK | No deadlock-victim interleaving was staged (not needed) |
| `execute_schema.c` comment on rows not scanned (F-C4) | R2, coordinator | — | Source read at the head; PR body read. | Fixed | None |
| `unit_tests/oos/CMakeLists.txt` filter (F-C3) | R2 | Coordinator ctest | All filter names resolve (level 2). ctest `-V` shows 3 cases, all OK. | Fixed | None |
| `unit_tests/oos/test_oos_workspace.cpp` rewrite (F-C3) | R2 | Coordinator ctest | Reject condition traced to `heap_file.c:15576-15592` (level 2). The test passes. | Fixed | None |
| Recovery and HA effect of the delta | R2 | — | Level 3: no new log record; rejection is compensated by the savepoint. | Not affected | None |
| Storage and performance | Not assigned | — | The delta's only cost change removes repeat scans in a diamond, and the DROP check returns early when the new size is not larger than the old. | Not applicable for this delta | None |
