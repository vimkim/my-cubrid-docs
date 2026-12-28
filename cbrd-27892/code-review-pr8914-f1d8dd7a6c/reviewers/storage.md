# Storage & OOS/Internal-LOB Specialist Review — CUBRID/cubrid#8914 (CBRD-27892)

## 1. Pinned Identity & Verification

| Field | Value |
|---|---|
| PR / Issue | `CUBRID/cubrid#8914` (`CBRD-27892`) |
| Worktree (read-only) | `/home/vimkim/gh/cb/CBRD-27892` (not modified) |
| Head SHA (`git rev-parse HEAD`) | `f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1` (verified, exit 0) |
| Base / Merge-base SHA (`git merge-base HEAD 60f8fbe6...`) | `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7` (verified, exit 0) |
| Diff scope (`src/transaction/locator_sr.c`, `src/storage/heap_file.c`) | `locator_sr.c`: +209/-2; `heap_file.c`: +618/-63 (total PR: 20 files, +1076/-88) |
| Prior report consulted | `/home/vimkim/gh/my-cubrid-docs/cbrd-27892/code-review-pr8914-3afbd7d/report.md` |
| Runtime execution | Not executed by this reviewer (coordinator owns builds/probes per contract) |
| Coverage | `complete` (source audit at Evidence Levels 2–3; runtime probes delegated to coordinator) |
| Tool-call count | 124 (122 read/grep/git calls + report write + `send_message`) |

## 2. Assigned & Inspected Paths

Assigned primary files:
- `src/transaction/locator_sr.c`: `locator_finalize_oos_record` (`:7226-7274`), `locator_insert_force` (`:7319-7540`), `locator_move_record` (`:7981-8120`), `locator_update_force` (`:8280-8370`, `:8830-8980`), `locator_resolve_internal_lob_dml_slots` (`:9753-9927`), `locator_force_for_multi_update` (`:9945-10120`), `xlocator_repl_force` (`:10725-10815`), `xlocator_force` (`:10944-11260`), `locator_allocate_copy_area_by_attr_info` (`:11280-11350`), `locator_attribute_info_force` (`:11378-11635`), `xlocator_lock_and_fetch_all` (`:16598-16885`), `xlocator_upgrade_instances_domain` (`:16912-17079`), `xlocator_relocate_lobs` (`:17098-17245`), `locator_redistribute_partition_data` (`:17745-17805`), `locator_multi_insert_force` (`:19245-19380`).
- `src/storage/heap_file.c`: `heap_attrvalue_transform_to_dbvalue` (`:13550-13660`), `heap_attrinfo_read_dbvalues` (`:14449-14520`), `heap_attrinfo_delete_lob` (`:14740-14815`), `heap_attrinfo_plan_reused_oos_stubs` (`:15812-15847`), `heap_attrinfo_set_uninitialized` (`:15868-16005`), `heap_lob_column_dir` (`:16606-16610`), `heap_lob_copy_to_column_dir` (`:16629-16692`), `heap_internal_lob_clone_locator` (`:17093-17123`), `heap_internal_lob_insert_value` (`:17190-17335`), `heap_attrvalue_copy_lob` (`:17357-17376`), `heap_attrinfo_dbvalue_to_recdes` (`:17378-17435`), `heap_attrinfo_insert_to_oos` (`:17665-17740`), `heap_attrinfo_prepare_record_internal` (`:17746-17784`), `heap_prepare_record_keep_header` (`:17787-17814`), `heap_prepare_oos_record` (`:17839-17855`), `heap_lob_path_relative` / `is_under` / `file_is_missing` / `is_top_level` / `is_same_top_level` / `owner_class` (`:17863-17988`), `heap_relocate_workspace_lob_values` (`:17997-18093`), `heap_relocate_workspace_lobs` (`:18098-18146`), `heap_attrinfo_transform_to_disk*` (`:18162-18950`), `heap_get_class_info` / `heap_get_class_hfid` (`:28200-28246`), `heap_object_upgrade_domain` (`:28830-28915`), `heap_object_relocate_lobs` (`:28937-29032`), `heap_hfid_cache_get` (`:36255-36300`).

Supporting files verified for cross-boundary contracts:
- `src/storage/heap_oos.cpp` (`:125-550`), `src/storage/internal_lob_file.cpp` (`:680-760`), `src/storage/es_posix.c` (`:140-260`, `:780-990`), `src/storage/oid.c` (`:400-417`).
- `src/transaction/transaction_transient.cpp` (`:190-696`), `src/transaction/transaction_sr.c` (`:335-470`), `src/transaction/mvcc.h` (`:100-291`), `src/transaction/mvcc.c` (`:494-600`), `src/transaction/locator_cl.c` (`:4595-4950`, `:5210-5265`, `:5460-5550`, `:5750-5805`).
- `src/object/elo.c` (`:203-698`), `src/object/object_template.c` (diff), `src/object/object_primitive.c` (`:6178-6250`), `src/base/object_representation_sr.c` (`:4345-4435`).
- `src/query/execute_schema.c` (`:1595-1665`, `:1730-1765`, `:8350-8450`, `:8545-8600`, `:12675-12720`, `:17085-17160`), `src/query/heap_attrinfo.h` (`:1-100`).

---

## 3. Checked Invariants & Safety Facts

| # | Invariant / Affected Behavior | Safety Fact(s) & Pinned Sources | Evidence Level |
|---|---|---|---|
| I1 | Client workspace rows with **both** internal `BLOB`/`CLOB` and external `BFILE`/`CFILE` relocate BFILEs exactly once and never double-copy or skip relocation. | Every client flush enters `xlocator_force` (`locator_sr.c:10944`) or `locator_force_for_multi_update` (`locator_sr.c:9945`). If `locator_resolve_internal_lob_dml_slots` rebuilds the record (`resolved_area != NULL`), it calls `heap_relocate_workspace_lob_values` (`locator_sr.c:9899`) with `from_client == true` and callers pass `from_workspace = false, from_copyarea = false` (`locator_sr.c:10083, 11075, 11120`) so `locator_finalize_oos_record` does not relocate again. If `resolved_area == NULL` (including internal LOB upload tokens or raw inline values), callers pass `from_workspace = true, from_copyarea = true`, and `locator_finalize_oos_record` (`locator_sr.c:7244-7252`) runs `heap_relocate_workspace_lobs` once. | 3 |
| I2 | `locator_allocate_copy_area_by_attr_info(..., LOB_FLAG_INCLUDE_LOBFILE)` after `heap_relocate_workspace_lob_values` neither re-copies relocated BFILEs nor copies untouched BFILEs in the same row. | `heap_attrinfo_read_dbvalues` sets every attribute's `value->state = HEAP_READ_ATTRVALUE` (`heap_file.c:13584, 13644`). `heap_relocate_workspace_lob_values` sets relocated BFILEs to `HEAP_WRITTEN_LOBFILE_ATTRVALUE` (`heap_file.c:18088`). Both `heap_attrinfo_set_uninitialized` (`heap_file.c:15947`), `heap_attrinfo_dbvalue_to_recdes` (`heap_file.c:17397`), and `heap_attrinfo_transform_variable_to_disk` (`heap_file.c:18517`) trigger deletion/copy **only** when `value->state == HEAP_WRITTEN_ATTRVALUE`. Neither `HEAP_READ_ATTRVALUE` nor `HEAP_WRITTEN_LOBFILE_ATTRVALUE` matches, so untouched BFILEs keep their original locators and relocated BFILEs serialize their new locators directly. | 3 |
| I3 | Partitioned tables store `BFILE`/`CFILE` in the **root** partitioned class's column directory while storing internal `BLOB`/`CLOB` in the **target partition's** internal LOB file. | All `from_client` callers of `locator_resolve_internal_lob_dml_slots` and `locator_finalize_oos_record` pass either the root or a partition `class_oid` (`LC_FLUSH_INSERT_PRUNE` prunes to `&lob_class_oid` at `locator_sr.c:11056`; `LC_FLUSH_UPDATE_PRUNE` passes source partition `&obj->class_oid` at `:11107` and cross-partition move passes `&real_class_oid` at `:8872`). Inside `heap_relocate_workspace_lob_values`, `heap_lob_owner_class` (`heap_file.c:17946-17988`) resolves any partition to its root superclass (and keeps a non-partition as itself) for the BFILE directory, while `attr_info.class_oid` remains the partition for internal `BLOB`/`CLOB` and OOS storage. | 3 |
| I4 | `heap_prepare_record_keep_header` preserves MVCC header, `repid`, `OR_RECORD_FLAG_HAS_OOS`, and MVCC-disabled class layout. | Extracted verbatim from base `heap_prepare_oos_record` (`heap_file.c:17787-17814`). For MVCC-disabled classes, `heap_attrinfo_prepare_record` lays out `OR_NON_MVCC_HEADER_SIZE` (`mvcc_extra = 0`) and `heap_prepare_record_keep_header` masks out `OR_RECORD_MVCC_FLAG_MASK` so `or_mvcc_set_header` (`object_representation_sr.c:4367-4382`) sees `old_mvcc_size == new_mvcc_size` and never resizes. For MVCC classes, `heap_attrinfo_transform_to_disk_internal` reserves `mvcc_extra = OR_MVCC_DELETE_ID_SIZE + OR_MVCC_PREV_VERSION_LSA_SIZE` (`heap_file.c:18753-18762`), guaranteeing `target.area_size` fits any header from `source`. `header.repid` is set to `attr_info->last_classrepr->id`, and `OR_RECORD_FLAG_HAS_OOS` is recomputed from `heap_recdes_contains_oos(&target)`. | 3 |
| I5 | Older-version `ces_NNN` BFILEs keep their path on `SET b = b` and `PROMOTE PARTITION`, and are copied into the destination column dir when assigned to another column or table. | See Section 5 (Shared Challenge Q2) for full case-by-case proof across server UPDATE, client template (`obt_apply_assignments`), trigger archiving, and `PROMOTE PARTITION`. | 3 |
| I6 | `xlocator_relocate_lobs` does not touch untouched OOS/internal-LOB chains when relocating BFILEs on `PROMOTE PARTITION`. | **REFUTED (Finding S1).** `xlocator_relocate_lobs` pre-reads every column via `heap_attrinfo_read_dbvalues` (`locator_sr.c:17210`), setting `HEAP_READ_ATTRVALUE` on all columns. `heap_attrinfo_plan_reused_oos_stubs` (`heap_file.c:15829`) only reuses `HEAP_UNINIT_ATTRVALUE` columns, so `PROMOTE PARTITION` clones every untouched internal `BLOB`/`CLOB` chain and duplicates every untouched ordinary OOS chain for every row whose BFILE is relocated. | 3 (source proof; runtime probe specified) |
| I7 | Partition column directory naming (`<root_hfid>_<partition_attrid>`) matches `DROP`/`TRUNCATE` directory cleanup (prior N4). | Holds by design: CUBRID enforces identical `attrid` between root and partition via `partition_parent_atts` / `retain_former_ids` (`schema_manager.c:10271, 16726`). Unchanged since `3afbd7d`; remains a P3 hardening note. | 3 |

---

## 4. Deep Audit of Commit `0422005b2f` (`locator_resolve_internal_lob_dml_slots`)

### 4.1 Complete caller inventory of `locator_resolve_internal_lob_dml_slots`

| Caller (`locator_sr.c`) | `class_oid` passed | `is_update` | `from_client` | Relocation behavior & double-relocation check |
|---|---|---|---|---|
| `locator_insert_force` (`:7442`, `UPDATE_INPLACE_OLD_MVCCID`) | `&real_class_oid` (target partition) | `false` | `false` | Partition redistribution (DDL): `from_client == false`, skips relocation (BFILE already in root dir). Sets `from_workspace = false` if `lob_area != NULL`. |
| `locator_update_force` (`:8872`, cross-partition move) | `&real_class_oid` (dest partition) | `false` | `from_workspace` | If `from_workspace == true` and `moved_area != NULL`: relocates BFILE once (`heap_lob_owner_class(&real_class_oid)` -> root), then passes `from_workspace = false` to `locator_move_record` (`:8899`). If `moved_area == NULL`: passes `from_workspace = true` to `locator_move_record` -> `locator_insert_force` -> `locator_finalize_oos_record` (relocates once). If `from_workspace == false` (already rebuilt at `:11107` or server UPDATE): skips relocation. |
| `locator_force_for_multi_update` (`:10067`) | `&obj->class_oid` | `true` | `true` | If `resolved_area != NULL`: relocates once here, then passes `from_copyarea = false, from_workspace = false` to `locator_update_force` (`:10083`). If `resolved_area == NULL`: passes `true, true`, so `locator_finalize_oos_record` relocates once. |
| `xlocator_force` `LC_FLUSH_INSERT*` (`:11064`) | `&lob_class_oid` (pruned partition when `class_has_lob`, else `&obj->class_oid`) | `false` | `true` | `heap_lob_owner_class(&lob_class_oid)` resolves partition to root for BFILE while `attr_info.class_oid` stays `&lob_class_oid` for internal LOB / OOS. Passes `LC_FORCE_FLAG_NONE` (`from_workspace = false`) when `resolved_area != NULL`, else `LC_FORCE_FLAG_FROM_WORKSPACE` (`from_workspace = true`). |
| `xlocator_force` `LC_FLUSH_UPDATE*` (`:11107`) | `&obj->class_oid` (partition or regular class) | `true` | `true` | `heap_lob_owner_class(&obj->class_oid)` resolves partition to root. Passes `from_copyarea = false, from_workspace = false` when `resolved_area != NULL` (so neither same-partition `locator_finalize_oos_record` nor cross-partition `:8872` relocates again), else `true, true`. |

### 4.2 Behavior of `LOB_FLAG_INCLUDE_LOBFILE` on untouched vs. relocated BFILEs
- Immediately before `locator_allocate_copy_area_by_attr_info(..., LOB_FLAG_INCLUDE_LOBFILE)` (`locator_sr.c:9912-9915`):
  - `heap_attrinfo_read_dbvalues` (`locator_sr.c:9807`) populated all columns with `value->state == HEAP_READ_ATTRVALUE`.
  - `heap_relocate_workspace_lob_values` (`locator_sr.c:9899`) updated only relocated BFILE/CFILE columns and marked them `HEAP_WRITTEN_LOBFILE_ATTRVALUE`.
  - Untouched BFILE/CFILE columns remain `HEAP_READ_ATTRVALUE`.
- Inside `locator_allocate_copy_area_by_attr_info` -> `heap_attrinfo_transform_to_disk` -> `heap_attrinfo_transform_to_disk_internal`:
  - `heap_attrinfo_set_uninitialized` (`heap_file.c:15935, 15947`) acts only on `HEAP_UNINIT_ATTRVALUE` and `HEAP_WRITTEN_ATTRVALUE`. Both `HEAP_READ_ATTRVALUE` and `HEAP_WRITTEN_LOBFILE_ATTRVALUE` are untouched.
  - `heap_attrinfo_transform_variable_to_disk` (`heap_file.c:18517`) and `heap_attrinfo_dbvalue_to_recdes` (`heap_file.c:17397`, if a BFILE column is ever demoted to OOS) call `heap_attrvalue_copy_lob` only when `value->state == HEAP_WRITTEN_ATTRVALUE`.
  - Conclusion: `LOB_FLAG_INCLUDE_LOBFILE` copies **neither** untouched BFILEs nor relocated BFILEs. It serializes both with their exact `dbvalue` locators.

### 4.3 Error paths after `heap_relocate_workspace_lob_values` moved a file
- Every `from_client == true` path executes inside `xlocator_force`'s topop (`xtran_server_start_topop(thread_p, &lsa)` at `locator_sr.c:10963`, plus per-object nested topop `&oneobj_lsa` at `:11008` when `num_ignore_error > 0`).
- `xtran_server_start_topop` calls `tx_lob_locator_separate_sysop` (`transaction_sr.c:360`), ensuring `topop_lsa` strictly exceeds any pre-flush locator `savept_lsa`.
- If `heap_oos_begin_insert_publication` (`:9907`), `locator_allocate_copy_area_by_attr_info` (`:9912`), or the subsequent heap/index write (`locator_insert_force` / `locator_update_force`) fails:
  - `xlocator_force` jumps to `error:` (`:11245`, or aborts `&oneobj_lsa` at `:11191`) and calls `xtran_server_end_topop(thread_p, LOG_RESULT_TOPOP_ABORT, ...)`, which calls `tx_lob_locator_clear(thread_p, tdes, false, topop_lsa)` (`transaction_sr.c:440`).
  - `tx_lob_locator_clear` (`transaction_transient.cpp:585-609`) pops the relocation state and calls `es_rename_file(entry->top->locator, meta_name, savept->locator)`. Because `es_rename_file` renames in place inside the column directory (and overwrites `savept->locator`), the file stays in `<owner_hfid>_<attrid>/ces_NNN/` with `savept->locator` pointing to it.
  - For SQL statements, the statement rollback to savepoint deletes the file via `savept->locator` — no data loss, no leak.
  - For non-SQL C API / CCI retries or `num_ignore_error > 0` without a savepoint rollback: see Observation S2 (P3).

### 4.4 Completeness check (no skipped path, no double relocation)
- All client workspace flushes enter the server exclusively through `xlocator_force` (`network_interface_sr.cpp:1934`, `network_interface_cl.c:819`).
- Log applier uses `xlocator_repl_force` (`locator_sr.c:10534`), which does not set `from_workspace` and has `LOG_CHECK_LOG_APPLIER(thread_p) == true`.
- Server-side DML uses `locator_attribute_info_force` (which places BFILEs directly in the root column directory via `heap_attrvalue_copy_lob` -> `heap_lob_owner_class`).
- Server-side bulk `loaddb` uses `locator_multi_insert_force` (with `from_workspace = false`; standalone `loaddb` uses `xlocator_force`).
- `locator_finalize_oos_record` guards entry on `(from_copyarea || from_workspace) && catcls_Enable && !oid_is_oos_excluded_class(class_oid) && (*record)->length > 0` (`locator_sr.c:7231`). `oid_is_oos_excluded_class` (`oid.c:412`) excludes only `oid_Root_class_oid` and `oid_Serial_class`, neither of which can hold user BFILE/CFILE attributes.
- Therefore, no user-table client flush can skip both `locator_resolve_internal_lob_dml_slots` and `locator_finalize_oos_record`, and no path relocates twice.

---

## 5. Independent Analysis of Shared Challenge Q2

### 5.1 Older-version `ces_NNN` BFILEs
An older-version BFILE resides at `file:ces_NNN/<meta>.<key>` (top-level under `es_base_dir`, `heap_lob_path_is_top_level == true`, committed before the current transaction, so initially `LOB_NOT_FOUND` in `tdes->lob_locator_root`).

1. **`SET b = b` (server-side XASL UPDATE)**:
   - `heap_attrinfo_set_uninitialized` (`heap_file.c:15961-15967`): reads old value, `heap_lob_is_same_top_level(save, &value->dbvalue)` is `true` -> sets `value->state = HEAP_WRITTEN_LOBFILE_ATTRVALUE`, skips `db_elo_delete` and skips `heap_attrvalue_copy_lob` (`:18517`). The row keeps `file:ces_NNN/...` with no delete and no copy.
   - Safe on both regular and partitioned tables (including cross-partition UPDATE, because `locator_delete_force_for_moving` does not delete BFILEs).
2. **`SET b = b` (client-template `obt_apply_assignments`, e.g., table has trigger or view)**:
   - `object_template.c:2736-2755`: `is_same_lob == true`. `db_elo_delete(old)` adds `LOB_TRANSIENT_DELETED`; immediately after, `elo_copy(elo_p, &dest_elo, true)` calls `lob_locator_change_state(..., NULL, LOB_PERMANENT_CREATED)`.
   - In `xtx_change_state_of_locator` (`transaction_transient.cpp:301-312`): with no savepoint between the two calls, `entry->top->prev == NULL && LSA_GE(&entry->top->savept_lsa, &last_lsa)` removes the entry from `lob_locator_root`. On flush, `heap_relocate_workspace_lob_values` sees `LOB_NOT_FOUND` and leaves the path untouched.
   - Even if a prior savepoint entry existed (`bottom_state == LOB_TRANSIENT_DELETED`), `heap_relocate_workspace_lob_values` (`heap_file.c:18066-18077`) transitions to `LOB_PERMANENT_DELETED` -> `xtx_change_state_of_locator` converts it to `LOB_TRANSIENT_DELETED` (`transaction_transient.cpp:316-324`) -> `heap_lob_copy_to_column_dir(..., move_deleted=true)` sets `reuse_deleted = true` -> `elo_copy_with_prefix` keeps the path and sets `LOB_PERMANENT_CREATED` without moving the file.
3. **Assigning to another column (`SET b2 = b` or `SET b1 = NULL, b2 = b1`) or another table (`INSERT INTO t2 SELECT b FROM t1`, or trigger archiving `old.b`)**:
   - Server path without deletion: `b` is `LOB_NOT_FOUND` -> `heap_lob_copy_to_column_dir` copies `b` into the target column directory.
   - Server path with deletion (`SET b1 = NULL, b2 = b1` or AFTER trigger `INSERT INTO t2 VALUES (old.b)`): `b1` is `LOB_TRANSIENT_DELETED`. In `heap_lob_copy_to_column_dir(..., move_deleted=false)` (`heap_file.c:16670-16676`), `move_deleted` is `false`, `heap_lob_path_relative` is non-NULL (`"ces_NNN/..."`), `heap_lob_path_is_under("ces_NNN/...", target_col_dir)` is `false`, and (when file exists) `heap_lob_file_is_missing` is `false` -> `reuse_deleted = false`. `elo_copy_with_prefix` forces `state = LOB_NOT_FOUND` (`elo.c:435`), copies into the target column directory under a new key, and leaves the old top-level entry as `LOB_TRANSIENT_DELETED` (deleted at commit).
   - Client template path: `is_same_lob` is `false`. `elo_copy(..., false)` (`elo.c:279-285`) sees `!reuse_deleted && state == LOB_TRANSIENT_DELETED && !elo_file_is_missing` -> sets `state = LOB_NOT_FOUND` -> copies to a new `ces_NNN` file (`LOB_PERMANENT_CREATED`) -> on flush `heap_relocate_workspace_lob_values` moves that new copy into the target column directory. The old top-level entry remains `LOB_TRANSIENT_DELETED` (deleted at commit).
   - Missing file edge case: if the older-version file was deleted externally, both `elo_copy` (`:280`), `heap_lob_copy_to_column_dir` (`:16676`), and `heap_relocate_workspace_lob_values` (`:18054`) keep the missing path with a notification log rather than failing the statement.
4. **`PROMOTE PARTITION`**:
   - `heap_object_relocate_lobs` (`heap_file.c:28962-28966`) checks `heap_lob_path_is_top_level(ES_POSIX_PATH_POS(elo->locator))` and skips copying. No `DROP TABLE` deletes top-level `ces_NNN`, and copying would leak the original top-level file permanently. Correct.

### 5.2 Multi-BFILE columns in one row on partial failure
- **In `heap_relocate_workspace_lob_values` (`heap_file.c:18012-18090`)**:
  - Suppose column 1 (`b1`) moves from `ces_NNN` to `<owner_hfid>_<a1>/ces_NNN/` and column 2 (`b2`) fails `heap_lob_copy_to_column_dir` (e.g., `ENOSPC`/`EIO`/`EACCES`):
  - For `b2`: `if (move_source)` restores `b2`'s locator state to `LOB_PERMANENT_CREATED` (`:18084`), then breaks and returns `error`.
  - For `b1`: `xlocator_force` aborts the topop (`:11245` or `:11191`) -> `tx_lob_locator_clear(thread_p, tdes, false, topop_lsa)` pops `b1`'s relocation entry and renames `b1` in place inside `<owner_hfid>_<a1>/ces_NNN/`, updating `savept->locator`. On SQL statement rollback, `b1` and `b2` are cleanly deleted via their current `locator`s. (See S2 for non-rollback C API / `num_ignore_error` behavior.)
- **In `heap_object_relocate_lobs` (`heap_file.c:28937-29032`)**:
  - If `b1` copies to `<promoted_hfid>_<a1>/` (added as `LOB_PERMANENT_CREATED` after the `PROMOTE PARTITION` statement savepoint) and `b2` fails:
  - `atts_id` is freed (`:29009`), `heap_object_relocate_lobs` returns `error`, `xlocator_relocate_lobs` cleans up `no_supplemental_log`, `fetch_area`, `attr_info`, `upd_scancache` (`:17230-17243`), and the `ALTER TABLE ... PROMOTE PARTITION` statement rollback deletes `b1`'s copy via `tx_lob_locator_clear`. Old files in the partitioned root's directory are untouched.

### 5.3 `heap_prepare_record_keep_header`
- Verified in Safety Fact I4 (`heap_file.c:17787-17814`). Byte-for-byte equivalent to base `heap_prepare_oos_record` body; correctly handles MVCC-disabled classes, `header.repid`, `OR_RECORD_FLAG_HAS_OOS`, and buffer reservation (`mvcc_extra`) for `or_mvcc_set_header`.

---

## 6. Audit of `xlocator_relocate_lobs` & `heap_object_relocate_lobs`

- **`dirty_snapshot`**: `MVCC_SNAPSHOT dirty_snapshot;` (`locator_sr.c:17117`) is default-constructed by `mvcc_snapshot::mvcc_snapshot()` (`mvcc.h:192`) because `locator_sr.c` compiles as C++. Setting `dirty_snapshot.snapshot_fnc = mvcc_satisfies_dirty` matches `xlocator_upgrade_instances_domain` (`locator_sr.c:16937`) and other callers. Under `SCH_M_LOCK`, `mvcc_satisfies_dirty` sees all committed rows (including those committed after this transaction's snapshot) and current-transaction uncommitted rows, while skipping deleted rows.
- **Lock/memory/`no_supplemental_log` cleanup**: `save_no_supplemental_log`, `fetch_area`, `attr_info`, `upd_scancache`, and `atts_id` are all properly cleaned up on every exit path (`locator_sr.c:17229-17244`, `heap_file.c:28971, 29009, 29027`).
- **Missing files**: Checked via `heap_lob_file_is_missing` (`heap_file.c:28983-28989`); logs `ER_NOTIFICATION_SEVERITY` (`ER_ES_FILE_NOT_FOUND`) and leaves the row pointing to the missing path without aborting `PROMOTE`.
- **Empty partition / NULL HFID**: Checked and disproved — partitions eagerly call `locator_create_heap_if_needed` at creation (`execute_schema.c:5562, 5804`), so `heap_get_class_hfid` always succeeds, and 0-row batches terminate cleanly (`nobjects == nfetched == 0`).
- **OOS / Internal-LOB co-existence & prior N8**: **Defect found — see Candidate Finding S1 below.**

---

## 7. Candidate Findings

### Candidate S1 (proposed P2 — Storage/Performance: Write & Space Amplification)

- **Stable local ID**: `S1`
- **Proposed priority**: `P2` (material storage/WAL/space amplification on `PROMOTE PARTITION` of tables mixing `BFILE`/`CFILE` with internal `BLOB`/`CLOB` or OOS columns; supersedes and elevates prior P3 note `N8`)
- **Short statement**: `xlocator_relocate_lobs` pre-reads all columns into `attr_info` as `HEAP_READ_ATTRVALUE`, defeating `heap_attrinfo_plan_reused_oos_stubs` and causing `PROMOTE PARTITION` to full-clone every untouched internal `BLOB`/`CLOB` chain and duplicate every untouched ordinary OOS chain for every row with a relocated `BFILE`/`CFILE`.
- **Pinned location & symbols**:
  - `src/transaction/locator_sr.c:17210-17217` (`xlocator_relocate_lobs`)
  - `src/storage/heap_file.c:28937-29032` (`heap_object_relocate_lobs`)
  - `src/storage/heap_file.c:15829` (`heap_attrinfo_plan_reused_oos_stubs`)
  - `src/transaction/locator_sr.c:11500, 11551` (`locator_attribute_info_force`)
- **Reachable preconditions**: Any partitioned table with at least one `BFILE`/`CFILE` column and at least one internal `BLOB`/`CLOB` or OOS-stored variable column (e.g., `VARCHAR` > inline threshold) running `ALTER TABLE ... PROMOTE PARTITION <p>` under default configuration.
- **Violated invariant**: Unmodified OOS and internal `BLOB`/`CLOB` columns in an MVCC update (`UPDATE_INPLACE_NONE`, `DB_NOT_PARTITIONED_CLASS`, `reuse_oos_stubs == true`) are designed to reuse their existing stubs in O(1) (`heap_attrinfo_plan_reused_oos_stubs`, CBRD-27230) instead of cloning chains within the same class.
- **Source argument**:
  1. `xlocator_relocate_lobs` initializes `attr_info` with all attributes (`n_atts = -1`, `locator_sr.c:17130`) and calls `heap_attrinfo_read_dbvalues(thread_p, &obj->oid, &recdes, &attr_info)` (`:17210`) for every row. This decodes every ordinary OOS column from disk into `value->oos_buf`, decodes every internal `BLOB`/`CLOB` stub into an `INTERNAL_LOB_LOCATOR` (`adopted = false`, `heap_file.c:13629-13631`), and sets `value->state = HEAP_READ_ATTRVALUE` on every column.
  2. `heap_object_relocate_lobs` (`heap_file.c:28945-29016`) inspects only `TP_IS_LOBFILE_TYPE` columns, marks relocated ones `HEAP_WRITTEN_LOBFILE_ATTRVALUE`, and calls `locator_attribute_info_force(..., UPDATE_INPLACE_NONE, NULL, LOCATOR_LOCK_AT_SELECT)` (`:29023`).
  3. `locator_attribute_info_force` sets `reuse_oos_stubs = true` (`locator_sr.c:11500`), leaves `pending->lob_stubs_reusable() == true` (`DB_NOT_PARTITIONED_CLASS`), and calls `heap_attrinfo_prepare_record(thread_p, attr_info, old_recdes, &*pending, true, true)` (`:11551`).
  4. `heap_attrinfo_plan_reused_oos_stubs` (`heap_file.c:15829`) checks `if (value->state != HEAP_UNINIT_ATTRVALUE || ...) continue;`. Because every column has `value->state == HEAP_READ_ATTRVALUE`, zero stubs are reused.
  5. Consequently, `heap_attrinfo_transform_to_disk_internal` (`heap_file.c:18805`) calls `heap_internal_lob_insert_value` -> `heap_internal_lob_clone_locator` (`heap_file.c:17264`) for every untouched internal `BLOB`/`CLOB` (performing a 2-pass chunk walk + full chunk-chain clone + WAL logging into the same promoted class's `FILE_INTERNAL_LOB`), and re-serializes + re-inserts every untouched ordinary OOS column into the same promoted class's `FILE_OOS` via `heap_oos_finalize_record`. Meanwhile, rows with no relocated BFILE still paid to read all OOS payloads from disk into `value->oos_buf` (prior N8).
- **How the PR introduces it**: `xlocator_relocate_lobs` and `heap_object_relocate_lobs` are newly introduced by this PR.
- **User impact & scope**: On `PROMOTE PARTITION` of tables mixing `BFILE`/`CFILE` with large `BLOB`/`CLOB` or OOS columns (which are already in the promoted partition's own files and never need moving), execution time, WAL volume, and temporary storage usage scale with the total size of untouched `BLOB`/`CLOB` and OOS data (temporarily doubling disk footprint until vacuum reclaims the old MVCC versions).
- **Suggested fix direction**: In `xlocator_relocate_lobs`, collect only the `BFILE`/`CFILE` `attr_id`s and read them with a BFILE-only `HEAP_CACHE_ATTRINFO` (avoiding OOS/LOB reads on rows that need no relocation). Only when `n_atts_id > 0` populate those relocated `BFILE`/`CFILE` values into the full `attr_info` (leaving all untouched columns in `HEAP_UNINIT_ATTRVALUE`, or clearing untouched slots back to `HEAP_UNINIT_ATTRVALUE` before calling `locator_attribute_info_force`). Then `heap_attrinfo_plan_reused_oos_stubs` reuses every untouched OOS and internal `BLOB`/`CLOB` stub in O(1), and `heap_attrinfo_set_uninitialized` reads only the remaining inline columns from `old_recdes`.
- **Evidence level**: `3` (complete source path proof; runtime execution not run by this subagent).
- **Suggested runtime probe for coordinator**:
  1. Create a partitioned table `pt (id INT, bf BFILE, bl BLOB, s VARCHAR(16000))` partitioned by range on `id` (`p0 < 10`, `p1 < 20`).
  2. Insert a row into `p0` with a real `BFILE` (`BIT_TO_BFILE(...)` or `CHAR_TO_CFILE(...)`), an **incompressible** multi-chunk `BLOB` (e.g., 64 KiB of high-entropy pseudo-random bytes, NOT `repeat(...)`), and an **incompressible** OOS `VARCHAR` (e.g., 12 KiB of high-entropy hex/base64 text so it is stored out-of-row in `FILE_OOS`). Verify non-null `oos_vfid` and `internal_lob_vfid` / stub presence via gdb or page stats.
  3. Record `bl`'s internal LOB head OID (or `FILE_INTERNAL_LOB` / `FILE_OOS` page/chunk counts, or break on `heap_internal_lob_clone_locator` / `heap_oos_insert_serialized_values` in gdb).
  4. Run `ALTER TABLE pt PROMOTE PARTITION p0;`.
  5. **Expected (bug-free)**: `heap_internal_lob_clone_locator` and `heap_oos_insert_serialized_values` are NOT called; `bl` and `s` keep the same stub head OIDs.
  6. **Predicted actual on HEAD**: `heap_internal_lob_clone_locator` clones the untouched `bl` chain and `heap_oos_insert_serialized_values` writes a duplicate `s` OOS chain; both stub head OIDs change and chunk counts double.

---

### Candidate S2 (proposed P3 — Non-blocking Observation: Post-failure in-place rename on failed `xlocator_force`)

- **Stable local ID**: `S2`
- **Proposed priority**: `P3` (observation / hardening; no SQL data loss)
- **Short statement**: When `heap_relocate_workspace_lob_values` moves a top-level `ces_NNN` BFILE into `<owner_hfid>_<attrid>/ces_NNN/` and a later step in `xlocator_force` fails, `tx_lob_locator_clear` renames the file in place inside the column directory rather than moving it back to `ces_NNN/`, leaving a non-rolled-back client object's cached locator stale (`ENOENT` on `elo_read`, or a duplicate copy on retry flush).
- **Pinned location & symbols**:
  - `src/transaction/locator_sr.c:9899-9922` (`locator_resolve_internal_lob_dml_slots`), `:11191, 11245` (`xlocator_force`)
  - `src/storage/heap_file.c:18066-18089` (`heap_relocate_workspace_lob_values`)
  - `src/transaction/transaction_transient.cpp:598-606` (`tx_lob_locator_clear`)
  - `src/storage/es_posix.c:867-895` (`xes_posix_rename_file`)
- **Reachable preconditions**: Non-SQL C API/CCI flush or `num_ignore_error > 0` where `xlocator_force` fails after `heap_relocate_workspace_lob_values` moved a `LOB_PERMANENT_CREATED` `ces_NNN` BFILE (e.g., unique violation, second-column BFILE copy failure, or OOM in `locator_allocate_copy_area_by_attr_info`) and the transaction continues without rolling back to a savepoint.
- **Source argument**: `xtran_server_end_topop(LOG_RESULT_TOPOP_ABORT)` runs `tx_lob_locator_clear(thread_p, tdes, false, topop_lsa)`, which calls `es_rename_file(entry->top->locator, meta_name, savept->locator)`. `xes_posix_rename_file` preserves the directory of `entry->top->locator` (`<owner_hfid>_<attrid>/ces_NNN/`) and overwrites `savept->locator`. For SQL statements, statement-level savepoint rollback deletes the file cleanly via `savept->locator`. For C API without rollback, `elo_read` on the failed cached object fails with `ENOENT` (does not consult `lob_locator_find`), while a retry flush succeeds by copying `real_locator` (leaving one unreferenced file in the column directory until `DROP`/`TRUNCATE`).
- **Evidence level**: `3` (source-only; same family as prior N2/N6).

### Prior findings status (N4, N8)
- **N4**: Still valid as a P3 hardening note (`heap_lob_owner_class` + `heap_lob_column_dir(&hfid, value->attrid, ...)` relies on root and partition `attrid` equality enforced by `partition_parent_atts` / `retain_former_ids`).
- **N8**: Subsumed and elevated by **Candidate S1 (P2)** above — `xlocator_relocate_lobs` not only reads OOS payloads on non-relocated rows, it also clones untouched internal `BLOB`/`CLOB` chains and duplicates untouched ordinary OOS chains on relocated rows.

---

## 8. Rejected Hypotheses

| ID | Hypothesis | Disproof (Pinned Source) |
|---|---|---|
| R1 | `locator_allocate_copy_area_by_attr_info(..., LOB_FLAG_INCLUDE_LOBFILE)` after `heap_relocate_workspace_lob_values` re-copies relocated BFILEs or copies untouched BFILEs in the same row. | Disproved: `heap_attrinfo_read_dbvalues` sets `HEAP_READ_ATTRVALUE` (`heap_file.c:13584, 13644`) and `heap_relocate_workspace_lob_values` sets `HEAP_WRITTEN_LOBFILE_ATTRVALUE` (`:18088`). Both `heap_attrinfo_dbvalue_to_recdes` (`:17397`) and `heap_attrinfo_transform_variable_to_disk` (`:18517`) require `value->state == HEAP_WRITTEN_ATTRVALUE`. |
| R2 | Client-flushed rows with a raw/upload-token internal `BLOB`/`CLOB` and a `BFILE` skip relocation because `locator_resolve_internal_lob_dml_slots` only handles DML slots / locators. | Disproved: When `has_dml_slot == false && has_lob_locator == false`, `resolved_area == NULL`, so callers pass `from_workspace = true, from_copyarea = true` into `locator_insert_force`/`locator_update_force`, and `locator_finalize_oos_record` (`locator_sr.c:7244-7252`) runs `heap_relocate_workspace_lobs`, which relocates BFILEs and calls `heap_prepare_record_keep_header` -> `heap_attrinfo_prepare_record` to consume upload tokens / write internal LOBs. |
| R3 | Cross-partition `LC_FLUSH_UPDATE_PRUNE` on a row with both internal `BLOB` and `BFILE` relocates BFILE twice or puts BFILE in the partition's directory instead of the root's. | Disproved: At `locator_sr.c:11107`, `heap_lob_owner_class(&obj->class_oid)` resolves the source partition to the root. If `resolved_area != NULL`, `locator_update_force` receives `from_workspace = false`, so `:8872` passes `from_client = false` and skips relocation. If `resolved_area == NULL`, `:8872` runs with `from_client = true` (`heap_lob_owner_class(&real_class_oid)` -> root) and passes `from_workspace = false` to `locator_move_record` when `moved_area != NULL`. |
| R4 | `xlocator_relocate_lobs` passes an uninitialized `MVCC_SNAPSHOT dirty_snapshot` (only setting `snapshot_fnc`). | Disproved: `locator_sr.c` compiles as C++, and `struct mvcc_snapshot` defines default constructor `mvcc_snapshot()` (`mvcc.h:192`). |
| R5 | `xlocator_relocate_lobs` fails on `PROMOTE PARTITION` of a newly created empty partition due to `NULL` HFID in `heap_get_class_hfid`. | Disproved: Partition creation eagerly calls `locator_create_heap_if_needed` (`execute_schema.c:5562, 5804`), so every partition has a non-NULL HFID. Empty heaps return `nobjects == nfetched == 0` cleanly. |
| R6 | `xlocator_relocate_lobs` visits a relocated record twice if the longer promoted-class BFILE path causes `heap_update_logical` to relocate the record to a later heap page. | Disproved: `heap_next` only scans `REC_HOME` and `REC_RELOCATION` slots and skips `REC_NEWHOME` overflow targets. |
| R7 | `heap_prepare_record_keep_header` overflows the buffer in `or_mvcc_set_header` when `source` has a larger MVCC header (e.g., `DELID` / `PREV_VERSION`) or is an MVCC-disabled class. | Disproved: For MVCC-disabled classes, `OR_RECORD_MVCC_FLAG_MASK` is cleared (`heap_file.c:17806`) so header size never changes. For MVCC classes, `heap_attrinfo_transform_to_disk_internal` reserves `mvcc_extra = OR_MVCC_DELETE_ID_SIZE + OR_MVCC_PREV_VERSION_LSA_SIZE` (`heap_file.c:18753-18762`). |
| R8 | Older-version `ces_NNN` BFILE assigned to another column/table via trigger archive (`old.b`) is reused in place in `ces_NNN` instead of copied into the target column directory. | Disproved: `heap_lob_copy_to_column_dir` (`heap_file.c:16670-16676`) and `elo_copy` (`elo.c:279-285`) require `reuse_deleted` (or target column dir match / outside LOB base / missing file) to reuse `LOB_TRANSIENT_DELETED`. Top-level `ces_NNN` is no longer in the reuse condition (fixed by commit `261a210ff7`), so it is copied into the target column dir and the old top-level file is deleted at commit. |

---

## 9. Unresolved Questions (for Coordinator Runtime Verification)

1. **Confirm S1 at runtime on HEAD (`f1d8dd7a6c`)**: Run the incompressible `BLOB` + OOS `VARCHAR` + `BFILE` `PROMOTE PARTITION` probe in Section 7 (`S1`) to confirm chain cloning / OOS duplication (`heap_internal_lob_clone_locator` and `heap_oos_insert_serialized_values` hit on untouched columns).
2. **Confirm commit `0422005b2f` at runtime on HEAD (`f1d8dd7a6c`)**: Insert/update a row with both internal `BLOB` (via DML slot / locator) and `BFILE` through a client workspace path (e.g., table with trigger, both regular and partitioned) and verify the `BFILE` lands in `<root_hfid>_<attrid>/ces_NNN/` while the `BLOB` lands in the target partition's internal LOB file, surviving server restart and `DROP PARTITION` of other partitions.
