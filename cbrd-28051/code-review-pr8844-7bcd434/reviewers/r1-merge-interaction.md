# Merge-interaction review (systems + storage/vacuum), attempt 3: CBRD-28051 / PR #8844

## 0. Pinned identity and coverage

- `git rev-parse HEAD` = `7bcd43425574f35798c8288a666f85b19d6f6932`, checkout `~/gh/cb/CBRD-28051-pr-8844`. The fast-forward had landed.
- `gh-pr-info` reports PR #8844 open, head `CBRD-28051` at the same SHA, base `develop`. The author is vimkim, so this is an own-implementation PR. I pushed nothing.
- Merge parents are 37dd43c4cc and 26c69b7c69. `git show --cc` lists exactly three conflicted files: `msg/en_US.utf8/cubrid.msg`, `msg/ko_KR.utf8/cubrid.msg` and `src/base/error_code.h`.
- Coverage: **complete by source reading, level 2-3 only**. I ran no build, test or database, as instructed. Probes for the coordinator are in section 5.
- Budget: about 42 tool calls, at the ~40 target, so I am stopping here.

Paths inspected:

- All 9 PR-touched files.
- `src/storage/heap_file.c`, `heap_oos.cpp`, `oos_file.cpp` and `oos_file.hpp`.
- `src/transaction/locator_sr.c`, `boot_sr.c`, `src/base/system_parameter.c` and `error_manager.c`.
- `src/query/vacuum.c`, `vacuum_oos.cpp` and `execute_schema.c`.
- `src/storage/page_buffer.c` and `src/thread/thread_entry.cpp` (develop diffs only).
- The unit tests that develop and the PR changed.
- PR #8844's body, and the TC PRs `CUBRID/cubrid-testcases#4582` and `CUBRID/cubrid-testcases-private-ex#5283` (read-only `gh`).

## 1. Merge correctness (Q1)

**S1. The merge only changed what it should (level 2).**
- `git diff 37dd43c4cc 7bcd434255 -- src/object/schema_manager.c src/query/execute_schema.c unit_tests/oos/sql/test_oos_sql_bigone.cpp unit_tests/oos/test_oos_workspace.cpp` is empty. The PR's source and test hunks are byte-identical to the previously reviewed head.
- For `unit_tests/oos/CMakeLists.txt` and `test_oos_sql_storage.cpp`, `git diff 26c69b7c69 7bcd434255` shows only the PR's own hunks:
  - the gtest filter rename in `CMakeLists.txt`;
  - the `FixedTypeNonOosBigoneIsRejected` rewrite in `test_oos_sql_storage.cpp`.
- Develop's additions to those two files (the trigger-threshold tests and `test_pgbuf_conditional_latch_server`) are intact.

**S2. Error-code numbering is correct (level 2).**
- `error_code.h:1832` has `ER_VACUUM_OOS_RECLAIM_DEFERRED` -1425, line 1834 has `ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE` -1426, and line 1836 has `ER_LAST_ERROR` -1427.
- A script over `$set 5` of both catalogs (`<scratch>`) printed:
  - IDs run contiguously 1..1427 with no gaps and no duplicates;
  - the en and ko ID sets are identical;
  - IDs 1425, 1426 and 1427 sit at en lines 1560, 1562 and 1563 and ko lines 1559, 1561 and 1562;
  - the printf positional arguments match between en and ko: 1425 has `%1$d..%5$d`, and 1426 has `%1$s %2$d %3$d`.
- `error_manager.c:716-746` loads catalog IDs `2..|ER_LAST_ERROR|-1`, so the "Last Error" line sitting at 1427 is what the loader expects.

**S3. No consumer hardcodes the old numbers (level 2).**
- A repo-wide grep for `-1425|-1426|-1427` and bare `1425|1426|1427`, excluding locales, third-party and `.git`, finds none outside `error_code.h` and the msg files.
- `ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE` is used only symbolically: `schema_manager.c:13170`, `test_oos_sql_storage.cpp:1334` and `test_oos_sql_bigone.cpp:95`.
- `ER_VACUUM_OOS_RECLAIM_DEFERRED` is used only in vacuum and OOS code and tests.
- Every `ER_LAST_ERROR` consumer sizes by the macro, so it follows the new value:
  - `load_object.c:994-1159`
  - `work_space.c:182`
  - `network_interface_sr.cpp:1842`
  - `error_manager.c:299-300,716-746,1508,2211,2220,2793`
  - `system_parameter.c:851` (ERROR_LIST)
- `cubrid-cci/src/cci/base_error_code.h:1789` still says `ER_LAST_ERROR -1386`. That drift predates this PR. The base already had -1426, and `src/base/AGENTS.md` says not to touch `cubrid-cci` in an engine PR.
- The `src/broker/query_replace.c:3329` comment quotes -1374. It is a stale comment with no code effect.

**S4. PR body and TC PR use -1426 (level 2).**
- The PR #8844 body says `-1426` throughout. Its `-1425` references are absent.
- `cubrid-testcases#4582` (head `ebe2fa56…`) has 12 occurrences of `Error:-1426` and none of `-1425`. That includes `_002_bit_varbit/answers/1003.answer`.
- `cubrid-testcases-private-ex#5283` listed no files. I could not verify that it is empty.
- This matters because -1425 now means "vacuum reclaim deferred". A stale TC answer would be a text mismatch.

**S5. The `CMakeLists.txt` filter change is a stale-name fix (level 2).**
- The base test file already had `LoaderRejectsEveryBigoneUserRecord` at `test_oos_workspace.cpp:285`. The old filter name `LoaderRejectsOosBigoneButKeepsOrdinaryBigone` matched nothing.
- The PR makes the filter name match the existing test, which is benign.

**S6. Develop's new tests do not collide with the new DDL check (level 2).**
- `ConfiguredThreshold*` use only `BIT VARYING [STORAGE …]` columns, so their fixed part is tiny.
- The 17000-byte FORCE_INLINE insert at T=max still produces `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE`.
- `test_oos_trigger_threshold.sh` creates only `int` tables.

## 2. Threshold interaction (Q2)

**S7. check_only uses the same layout function and the same target as a real write (level 2-3).**
- The check_only call is `locator_sr.c:14810`: `heap_attrinfo_prepare_record (thread_p, &attr_info, &recdes, &layout, false)`.
- The real INSERT/UPDATE call is `locator_sr.c:10012`. The other write paths are `query_executor.c:21490` and `21727`.
- All of them reach `heap_attrinfo_transform_to_disk_internal` (`heap_file.c:15557`), which calls `heap_attrinfo_determine_disk_layout` (call at `:15601`).
- The layout function takes the target from `heap_oos_inline_target_size (&attr_info->class_oid)` at `heap_file.c:14486`.
- `attr_info->class_oid` is set in `heap_attrinfo_start` (`heap_file.c:10989`). check_only starts it with the class OID the client passed (`ws_oid(class_mop)`), per subclass in the hierarchy recursion.
- check_only runs in the server process (SERVER_MODE, or SA through `xlocator_upgrade_instances_domain`), so it reads the same `oos_trigger_threshold` as inserts do.
- The parameter is `PRM_FOR_SERVER` only (`system_parameter.c:5843-5853`) with no user-change flag. It is fixed per server start and validated at boot (`boot_sr.c:2315,5011,5595`).

**S8. The accept/reject decision does not depend on T for any valid T (level 3, by path argument, not run).**
- Boot validation (`heap_file.c:14285-14295`) guarantees T == 0 or `auto_target <= T <= heap_Maxslotted_reclength`.
- The demotion trigger and loop compare `header+payload+mvcc_extra` against T (`:14487-14530`).
- The reject test is `heap_is_big_length` (`heap_file.c:1129`, `length > heap_Maxslotted_reclength`), applied to `header+payload+(MAX-INSERT)` (`:15622-15630`). That is the same quantity.
- Case analysis, with `min_size` the size after every eligible variable column is demoted:
  - Size at most T: nothing is demoted, and size <= T <= max, so the row is accepted.
  - Size above T and `min_size` at most max: demotion runs until size <= T or the candidates run out. Either way the final size is <= max, so the row is accepted.
  - `min_size` above max: T <= max < `min_size`, so the loop never exits early, every candidate is demoted, and the final size is `min_size` > max, so the row is rejected.
- So the decision is `min_size > max`, for T = 0, auto or max alike.
- The loop uses a stale, possibly wider, var-table header. That can only over-demote, and the header is recomputed afterwards, so it does not change the decision.

**S9. `sm_min_record_size` and `check_min_record_size` do not read the threshold (level 2).**
- `schema_manager.c` ~13066-13178 uses only `OR_MVCC_INSERT_HEADER_SIZE`, `OR_BOUND_BIT_BYTES`, `OR_VAR_TABLE_SIZE_INTERNAL`, `tp_domain_disk_size` and `OR_MVCC_MAX_HEADER_SIZE`.
- The comparison is against `heap_get_maxslotted_reclength` (`:13161`), which returns `heap_Maxslotted_reclength` (`heap_file.c:1140`). That value is set once at `heap_file.c:3972` and is not affected by T.
- The formula mirrors the layout code (`heap_attrinfo_get_record_header_size`, `heap_file.c:14210-14240`), which develop did not touch.

**S10. The PR comment on which rows stay inline is still accurate for raised T (level 2-3).**
- The PR comment is in `do_check_force_inline_rows_fit_in_hierarchy` in `execute_schema.c`, around lines 15268-15275.
- Raising T only changes when demotion starts. The columns that can never leave the row are unchanged:
  - fixed columns;
  - FORCE_INLINE values;
  - OOS stubs;
  - variable columns whose disk size is at most `OR_OOS_INLINE_SIZE` (candidate gate `column_size[i] > OR_OOS_INLINE_SIZE`, `heap_file.c:~14495`).
- Values that merely sit below T are still demotable once the row grows past T. So "cannot grow" depends on `min_size`, not on T.
- Wording nit: the gate is on `pr_data_writeval_disk_size`, which I did not verify includes the length prefix and padding, not on raw value bytes. This is unrelated to the merge.

**S11. check_only is not stricter than the first real UPDATE after ADD COLUMN (level 2-3, not exercised).**
- A real UPDATE reuses an existing OOS stub only when `or_rep_id(old) == last_classrepr->id` (`heap_attrinfo_plan_reused_oos_stubs`, `heap_file.c:14037-14045`).
- After ADD COLUMN every existing row has an older representation, so its first rewrite re-lays out from values. That is what check_only does (`reuse_oos_stubs` defaults to false, and `old_recdes` is non-NULL in both).
- This also covers the existing `execute_schema.c:~11100` remark that a value already in OOS stays there after its column gains FORCE_INLINE.
- The PR comment "otherwise every later UPDATE would fail" holds for the first UPDATE after ADD COLUMN.

**S12. Ordering within ADD COLUMN is correct (level 2).**
- The check runs after `dbt_finish_class` (`execute_schema.c` hunk at ~627-646), so the server's "latest representation" already includes the new column.
- The new representation is therefore what check_only simulates.

## 3. CBRD-28377 interaction (Q3)

**S13. The check_only scan cannot surface -1425 (level 3).**
- `ER_VACUUM_OOS_RECLAIM_DEFERRED` is raised in only one place, `oos_file.cpp:4146-4151` (`oos_reclaim_defer_notification`). That function is gated by `defer_transient` at `oos_file.cpp:4369` and `:4443`.
- `defer_transient` comes from `vacuum_is_thread_vacuum_worker` (`vacuum_oos.cpp:268`).
- The only caller of `vacuum_oos_reclaim_notified_chains` is `vacuum.c:3880`, inside `vacuum_process_log_block`.
- The ALTER thread is a client request thread, not a vacuum worker. Its scan path is `xlocator_upgrade_instances_domain` → `heap_vacuum_all_objects` (`locator_sr.c:14743`, `heap_file.c:27947`) → `vacuum_heap_page`. That path never calls `oos_reclaim_notified_chains`.
- The lookup-deferral analogue, `ER_VACUUM_OOS_LOOKUP_DEFERRED`, is also worker-gated (`vacuum.c:2381`).
- Develop's `vacuum.c` and `vacuum_oos.cpp` diffs change only `vacuum_process_log_block`, `vacuum_finished_block_vacuum` asserts, `vacuum_is_oos_deferral` and `vacuum_oos_defer_heap`. They do not change `heap_vacuum_all_objects`, `vacuum_heap_page`, `vacuum_heap_prepare_oos_vfid`, `xlocator_lock_and_fetch_all` or the lock flow.

**S14. The PR never compares against the numeric value (level 2).**
- The only ER check in the PR's ALTER path is `error != ER_LK_UNILATERALLY_ABORTED` (symbolic). The other PR error uses are symbolic too.

**S15. CBRD-28379 conditional-latch change (level 2).**
- It affects only the `waiter_exists` flag on a refused conditional latch (`page_buffer.c:~7098-7125`, plus an unfix fix at `~7532`).
- The scan's only conditional-latch use is `heap_oos_find_vfid_nowait` in `vacuum_heap_prepare_oos_vfid`. On refusal it already falls back to the unconditional path, so there is no semantic change for the PR.
- The `thread_entry.cpp` change (log writer keeps its slot) is unrelated.

## 4. Other develop changes the PR relies on (Q4)

**S16. The size primitives the PR mirrors are unchanged (level 2).**
- Development files changed since the previously reviewed head do not include `heap_is_big_length`, `xheap_get_maxslotted_reclength` or `heap_manager_initialize`'s `heap_Maxslotted_reclength` formula (`heap_file.c:3972`).
- They also do not include `heap_attrinfo_get_record_header_size`, `object_representation*.h`, `object_domain.c`, `object_primitive.c` or `slotted_page.c`. `git diff --stat` on those paths is empty.
- The only layout change is the target function. `heap_oos_inline_target_size` now takes the class OID and returns the configured T for user classes, and the unchanged automatic target for system classes (`heap_file.c:14307-14316`).
- The PR's checks apply only to user classes (`check_min_record_size` skips system classes), so the system-class carve-out does not touch the PR.

## 5. Candidate findings and probes

No P0, P1 or P2 candidates.

**C1 (proposed P3, test gap, level 2): nothing in the repo exercises the new ADD COLUMN check_only reject/accept decision, with or without a nonzero threshold.**
- `FORCE_INLINE` plus `ADD` appear only in `test_oos_sql_storage.cpp:395-519`, which are STORAGE-property eligibility tests.
- The PR's SQL coverage lives in TC PR #4582 (`cbrd_28051_force_inline_add_column.sql`). The develop threshold tests do not combine ALTER with a threshold.
- Suggested fix direction: add a unit test that runs the differential below at T = 0 and T = max.

**Probe P-A: merge and message catalog (level 4-5).**
- A full rebuild is needed, since `error_code.h` changed and arrays are sized by `ER_LAST_ERROR`.
- Install into a scratch `$CUBRID`, then run:
  - `csql -S -u dba -c "CREATE TABLE t_big (a BIT(140000))" <scratchdb>`
  - Expected: an error whose text starts "Cannot define class t_big because its fixed-length columns alone make every record at least …", code -1426, and not "No error message available."
- Then run these ctests:
  - `ctest -R 'test_oos_sql_bigone|test_oos_sql_storage|test_oos_workspace_loader'`
  - or the gtest filters `OosSqlBigone.*:OosSqlStorage.FixedTypeNonOosBigoneIsRejected` and `OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord`
  - Expected: all pass.
- Also run `ctest -R 'test_oos_trigger_threshold|test_oos_real_vacuum_reclaim_fault|test_pgbuf_conditional_latch'` to confirm develop's tests still pass on the merged tree.

**Probe P-B: ALTER boundary equals INSERT boundary, for each T (level 4).**
- Run it in `test_oos_sql_storage.cpp`, modeled on `ConfiguredThresholdChangesPlacementAndPreservesValues`. Use `scoped_oos_threshold`, `xheap_get_maxslotted_reclength (max)` and `prm_set_bigint_value`.
- For T in {0, max} (optionally one mid value in [auto, max]):
  1. `CREATE TABLE t (id INT, f BIT VARYING STORAGE FORCE_INLINE, v BIT VARYING)`.
  2. Insert one row with an f of about `max - 200` bytes, and a v of about 2000 bytes. Without STORAGE, `v` is demoted to OOS in the real path.
  3. Bisect the smallest `ALTER TABLE t ADD COLUMN c BIT(n)` that fails, rolling back after each failure. Record that n as `S*(T)`.
  4. Build a twin table with the same columns, with `c BIT(n)` declared at create time. Bisect the smallest n whose INSERT of the same row fails with -1397. Record `I*(T)`.
- Expected:
  - `S*(T) == I*(T)` for every T (the twin's DDL check does not trigger, because the fixed part is small).
  - `S*` is identical across all T values.
  - A rejected ADD fails with `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE` (-1397), and `db_class`/attribute count are unchanged after rollback.
  - After an accepted ADD, `UPDATE t SET id = id + 1` succeeds at every T.
- If `S* != I*`, the check_only simulation diverges from the real write path. That would be a P1/P2.

**Probe P-C: -1425 never reaches the ALTER (level 5, sanity only).**
- On a table with FORCE_INLINE and OOS rows, run:
  1. `UPDATE` rows so that `RVOOS_NOTIFY_VACUUM` records exist.
  2. `ALTER … ADD COLUMN` immediately.
  3. `grep -c 'CODE = -1425' $CUBRID/log/server/<db>_*.err`
- Expected: the ALTER returns 0 or -1397/-1426, never -1425. Any -1425 line in the server log carries a vacuum worker thread id, not the ALTER's.
- The source argument in S13 is already strong. This probe only guards against a missed caller.

## 6. Cleared risks

- Merge conflict resolution in the three conflicted files (S1-S2).
- Message catalog continuity and en/ko parity (S2).
- Hardcoded -1425/-1426/-1427 anywhere in the repo, the PR body, or TC PR #4582 (S3-S4).
- Threshold dependence of `sm_min_record_size`, `check_min_record_size` and the accept/reject decision (S8-S9).
- Develop's deferred-reclaim error reaching the ALTER (S13).
- Primitive drift in `heap_get_maxslotted_reclength`, `heap_is_big_length` and the header-size computation (S16).
- Limits of the evidence: source and diff reading only, nothing built or run.

## 7. Rejected hypotheses

- **H1, T changes which rows a check_only run accepts compared with a real write.** Rejected by S7-S8.
- **H2, check_only is stricter than a real UPDATE because of stub reuse.** Rejected by S11. Rows are in an older representation after ADD COLUMN, so stubs are not reused.
- **H3, the ALTER thread can see -1425 or -1402.** Rejected by S13.
- **H4, `sm_min_record_size` depends on T.** Rejected by S9.
- **H5, the PR code or tests compare numeric -1425.** Rejected by S3 and S14.
- **H6, something sizes by or hardcodes the old `ER_LAST_ERROR` = -1426.** Rejected by S3. The only stale values are the CCI submodule's -1386 and a comment, both predating this PR.

## 8. Open questions

- The `cubrid-testcases-private-ex#5283` file list came back empty. I could not confirm that no private TC change is intended.
- The "no PR-specific code runs on the ALTER thread besides the PR's own hunks" argument in S13 relies on `vacuum_is_thread_vacuum_worker` being false for client request threads. I read its call sites but did not read the macro body. That is level 2-3 evidence, not 4.
- Everything above is source-only. If any of probes P-A through P-C cannot be run, the safety facts S8, S11 and S13 remain level 3 ("unproven" by execution).