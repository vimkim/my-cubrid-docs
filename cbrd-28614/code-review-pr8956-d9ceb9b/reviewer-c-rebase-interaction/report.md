# Round 3 semantic-conflict review of PR #8956 (CBRD-28614) at d9ceb9b22c: Systems + Recovery + HA seat

## Scope & revisions

- **Pinned checkout:** `/home/vimkim/gh/cb/CBRD-28614-pr-8956` at HEAD `d9ceb9b22ce7d981e3aa6c80c24d29d045a84fb5`. The tree is clean.
- **PR state:** `gh-pr-info` returned #8956, OPEN, head branch `CBRD-28614`, base `develop`, head OID matching HEAD.
- **Instruction files:**
  - `AGENTS.md` and `/home/vimkim/my-cubrid/CUBRID.md` exist.
  - `AGENTS.user.md` is absent.
- **Question reviewed:** whether the four develop commits (a76b0c0f68, eb4b7a676a, 8af5558c64, 7c02f03bcb) change anything the PR logic depends on, even without touching its files.
- **Method:** I diffed `64f49d2054..7c02f03bcb` (63 files, 2955 lines, copied to the scratchpad as `develop4.diff`) against the PR's dependency path. I did not edit, build, run or spawn anything.
- **PR files:** the PR touches only these 7 files, and none of them changed on develop:
  - `src/storage/heap_file.c`
  - `src/storage/heap_oos.cpp`
  - `src/storage/heap_pending_record.hpp`
  - `src/transaction/locator_sr.c`
  - `unit_tests/oos/CMakeLists.txt`
  - `unit_tests/oos/scripts/setup_update_reuse_tables.sh`
  - `unit_tests/oos/test_oos_update_reuse_server.cpp`

## Answers

### 1. Paths into the PR code and the MVCC / `class_oid` decisions: not changed (evidence level 3)

- **File-level check:** `git diff --stat 64f49d2 7c02f03bcb` over this set of files is empty:
  - `heap_file.[ch]`, `heap_oos*`, `oos_*`, `heap_pending_record.hpp`
  - `locator_sr.[ch]`
  - `partition_sr.c`
  - `mvcc.[ch]`
  - `vacuum*`
  - `replication.c`, `log_applier.c`, `log_manager.c`, `log_recovery.c`, `recovery.[ch]`
  - `slotted_page.c`, `page_buffer.c`
- **MVCC decision:** `HEAP_UPDATE_IS_MVCC_OP` (`heap_file.h:290,293`) and `mvcc_is_mvcc_disabled_class` are untouched. The PR's only use is `locator_sr.c:10167`.
- **`query_executor.c`:** the only change is a comment (`qexec_gby_skip_regu_is_local`, about line 33402).
- **How `attr_info->class_oid` is chosen is unchanged:**
  - UPDATE uses `heap_attrinfo_start (class_oid…)` per subclass at `query_executor.c:20144`.
  - ODKU starts `odku_assignments->attr_info` on `insert->class_oid` (the root) at `:23323`, then calls `locator_attribute_info_force` at `:22346`.
  - INCR starts on `class_oid` at `:24630` and calls `locator_attribute_info_force` at `:24673`.
- **Other callers:** no other call site of `locator_attribute_info_force` or `heap_attrinfo_prepare_record` is touched.
- **Parser / XASL changes:** the CBRD-28177 and CBRD-28520 changes in `xasl_generation.c`, `view_transform.c`, `query_graph.c`, `type_checking.c` and `name_resolution.c` are SELECT-side only:
  - `parser_copy_tree_list` for `orderby_for`.
  - New `class_*_by_oid` operators.
  - Neither affects UPDATE/MERGE class selection.
- **CAS statement cache (8af5558c64):**
  - It is client-side and caches compiled `DB_SESSION`s (`db_stmt_cache.hpp`).
  - It adds no server path into `locator_*` or OOS code.

### 2. Catalog / statistics updates and OOS reuse: no (evidence level 3)

- **Removed path:** eb4b7a676a deletes `catcls_update_class_stats`, which did `heap_create_update_context` + `heap_update_logical` on `_db_class`.
- **Replacement path:** `ci_stats_strategy` is now stored in the CLS_INFO record in the catalog directory pages:
  - `system_catalog.c` writes it at `CATALOG_CLS_INFO_STATS_STRATEGY_OFF` = 40, inside the former reserved tail.
  - That is catalog-page storage, not a heap row. It has no `attr_info`, no OOS and no `pending`.
- **Remaining catalog writes:**
  - `catcls_update_instance` still builds records through `catcls_put_or_value_into_record` and calls `heap_update_logical` directly.
  - It never enters `locator_attribute_info_force` or `heap_attrinfo_prepare_record`.
  - It never sets `reuse_oos_stubs`, so the PR's reuse and copy logic is not on this path.
- **Other callers of `locator_attribute_info_force`:** `dblink_global_tran_catalog.c:238,390` and `compactdb_sr.c:266`. Neither file is touched by develop.
- **Can a system class have OOS columns?** In principle yes. System classes use the automatic inline target (`heap_oos_inline_target_size`, `heap_file.c:14796`). `_db_class` is not reached through the PR path, so the PR does not affect it.
- **Dropped columns:** `checked_time` and `statistics_strategy` leave `_db_class`, and the removed code was their only users.
- **Dangling references:** a repo-wide grep for the removed symbols (`catcls_update_class_stats`, `catcls_copy_or_value_times_and_statistics`, `CT_CLASS_CHECKED_TIME_INDEX`, `CT_CLASS_STATISTICS_STRATEGY_INDEX`) returns nothing. The PR files and the PR test reference none of them.

### 3. Compat level, version gates and record formats: no dependency (evidence level 3)

- **The revert:** a76b0c0f68 changes one line, `disk_compatibility_level` 11.51 to 11.5 in `release_string.c:104`.
- **Consumers of the level:** it feeds only log-header, backup-header and boot-credential checks:
  - `log_manager.c:1397`
  - `log_page_buffer.c:1415,2542,9858,9999,11822`
  - `boot_sr.c:3496`
  - `boot_cl.c:1284`
  - `file_io_backup.c:1033`
- **Absent from OOS and replication code:** `heap_oos.cpp`, `heap_pending_record.hpp` and the `oos_*` files contain no `disk_compat`, `rel_*` or version gate. `replication.c` and `log_applier.c` carry no compat check around OOS items.
- **`RVREPL_OOS_REUSE`:** it is defined in `recovery.h:211` and is not a new rcvindex. It is consumed at `log_applier.c:6099,7312`, `replication.c:630,984-991` and `log_manager.c:7000`, and produced by `locator_oos_repl_rcvindex` (`locator_sr.c:17145`). None of these changed on develop.
- **No format change from the PR:**
  - In the move or ODKU copy case `heap_oos_finalize_record` sets `reused=false`, so values are inserted as ordinary OOS chains.
  - That publishes `RVREPL_OOS_INSERT`, or `RVREPL_DUMMY_OOS_RECORD` for multi-chunk heads.
  - `heap_oos_publish_reused_in_order` is skipped when `values.size() == reused.size()`.
  - So the PR emits no new rcvindex and no new record format.
- **Unrelated format and version changes:**
  - The CLS_INFO layout change from eb4b7a676a uses bytes that were zero-filled before.
  - `SYSTEM_METADATA_VERSION` is still 1, and no log, heap or OOS record layout changed.
  - The new catalog attribute-count check in `catalog_class.c` returns `ER_SYSMETA_UPGRADE_REQUIRED` at boot for a database whose `_db_class` still has the dropped columns.
  - Those changes are physical catalog-page changes and do not touch OOS recovery or undo.

### 4. `lock_manager.c` additions: no effect on the move path or vacuum (evidence level 3)

- **The addition:** `lock_manager.c` gains only `lock_class_has_conflicting_holder` (+32 lines, `lock_manager.c:10132+`).
- **Behavior:** it is read-only. It searches a resource's holder list and releases the resource mutex.
- **Callers:** its only caller is `catalog_get_class_info_nowait` (`system_catalog.c:4312`), which serves the new `class_*_by_oid` fetch operators.
- **Unchanged locking and vacuum:**
  - `lock_subclass` and the IX lock on the destination partition (`locator_sr.c`, the move branch around line 7940) are unchanged.
  - The only lock-manager change is the one function above, and nothing in the PR's lock sequence calls it.
  - The new nowait path locks only the catalog directory S lock and the IS lock on its virtual class. Neither is taken by `locator_update_force` or `locator_move_record`.
  - No vacuum file changed. The PR's safety argument still rests on unchanged code: a locked row's previous version keeps the chain alive, and vacuum reclaims it only afterwards (`heap_oos.cpp`, `heap_oos_copy_reused_value` comment).

### 5. Anything else that could make the identical patch behave differently

Two items. Neither is a PR defect.

- **(a) Pre-existing build break in two unrelated OOS tests.**
  - `build-keepgoing.log` ends "ninja: build stopped", with these errors:
    - `unit_tests/oos/test_oos_vacuum_server.cpp:1243`
    - `unit_tests/oos/test_oos_real_vacuum_server.cpp:1048,1096,1431`
  - The error in each is `heap_alloc_new_pages` called with too few arguments.
  - **Not caused by the PR or the rebase:**
    - Both test files are unchanged by the PR and by the four develop commits.
    - `heap_file.h` is unchanged by both.
    - The six-argument signature with `cubstorage::bestspace *` is already in the merge base (`heap_file.h:886`), from CBRD-26176 (e84a7f6dcd), an ancestor of the merge base.
  - **Status of the PR's own targets:**
    - The log shows `test_oos_update_reuse_server`, `cub_server` and `libcubrid` linked.
    - The PR's targets are not among the failures.
    - The `test_oos_update_reuse_*` ctests are built; I did not run them.
- **(b) Stale test database, low risk.**
  - **The reuse behavior:** `setup_unittestdb.sh` returns early and reuses an existing `unittestdb` (`if oos_database_exists … exit 0`).
  - **What goes wrong:** a database created by a pre-rebase build still has `_db_class.checked_time` and `statistics_strategy`. The new boot check would refuse to start the server with `ER_SYSMETA_UPGRADE_REQUIRED`.
  - **Timestamp evidence on this worktree:**
    - `cub_server` was linked at 13:32:23.
    - `unittestdb_keys` is dated 13:34:20 and `.oos-unittestdb.owner` 13:34.
    - Only the `lob` directory is older (13:02:59).
    - That suggests the database was recreated by the new build, but mtimes do not prove creation.

## Candidate findings

None. I found no confirmed P0–P3 defect. No develop commit changes the paths into, the inputs of, or the lock and log environment of the PR's logic.

## Unverified risks

- **R3-1 (low, test environment):** the stale `unittestdb` described in 5(b).
  - **Decisive check:** confirm `oos_setup_db` and the `test_oos_update_reuse_*` ctests boot without `ER_SYSMETA_UPGRADE_REQUIRED`. If in doubt, run `oos_cleanup_db` (or `cubrid deletedb unittestdb`) and rerun the fixture.
- **R3-2 (carried from round 2, level 3):** `RVREPL_OOS_REUSE` applied on a replica for a partition row. The apply path is class-agnostic and unchanged, and no develop commit touches it. This is not a new risk.
- **R3-3 (informational):** the pre-existing vacuum-test build break is outside this PR. If CI builds all unit tests, it will fail on develop independently of this PR. Decisive check: build the merge base, or check develop's CI history.

## Paths checked

- `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8956-d9ceb9b22c-a3/pr.patch` (all 550 lines)
- `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8956-d9ceb9b22c-a3/evidence/`: `develop-commits-under-rebase.txt`, `develop-diffstat.txt`, `range-diff.txt`, `build-keepgoing.log`
- `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8956-00c42a5eca-a2/report.md`, read only its headings and unverified-risk section, after forming my view
- Develop-side diffs:
  - `src/storage/catalog_class.c`, `statistics_sr.c`, `system_catalog.c`, `system_catalog.h`
  - `src/transaction/lock_manager.[ch]`, `boot_sr.c`
  - `src/base/release_string.c`, `object_representation_sr.c`
  - `src/storage/storage_common.h`
  - `src/query/query_executor.c`, `query_opfunc.c`, `fetch_arith_ops.c`
  - the parser and XASL files named above
  - `src/compat/db_stmt_cache.hpp`
- Source traced in the checkout:
  - `src/transaction/locator_sr.c` (move branch, `locator_attribute_info_force`, `locator_oos_repl_rcvindex`)
  - `src/storage/heap_file.c` (`heap_attrinfo_transform_to_disk_internal`, `heap_attrinfo_determine_disk_layout`, `heap_oos_inline_target_size`)
  - `src/storage/heap_oos.cpp` (finalize and copy)
  - `src/storage/heap_pending_record.hpp`
  - `src/query/query_executor.c` (attr_info call sites)
  - `src/transaction/boot_sr.c`
  - `src/base/release_string.c` and its consumers
  - `unit_tests/oos/CMakeLists.txt` and `scripts/setup_unittestdb.sh`
- `.cub-workenv/databases` and the build `bin/` directory, timestamps only
