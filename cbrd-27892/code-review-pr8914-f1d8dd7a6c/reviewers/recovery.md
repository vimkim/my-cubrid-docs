# Recovery & LOB Lifecycle Specialist Review — CUBRID/cubrid#8914 (CBRD-27892) at `f1d8dd7a6c`

## 1. Pinned Identity

| Field | Value |
|---|---|
| Repository / PR | `CUBRID/cubrid` #8914 (`CBRD-27892`) |
| Worktree (strictly read-only) | `/home/vimkim/gh/cb/CBRD-27892` (verified clean via `git status --short`) |
| Base / Merge-base SHA | `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7` |
| Head SHA | `f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1` |
| Patch file & SHA-256 | `/home/vimkim/.local/state/cubrid-review-flow/drafts/cubrid-cubrid-pr-8914-f1d8dd7a6ccd/diff.patch` (`ff88a820d53224bd05085d13446f4f9ec81c42fe28733177813c2bc30c9f65a5`) |
| Diff stat (`base..HEAD`) | 20 files changed, +1076 / -88 |
| Prior review report | `/home/vimkim/gh/my-cubrid-docs/cbrd-27892/code-review-pr8914-3afbd7d/report.md` |
| Identity evidence | `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8914-f1d8dd7a6c/reviewer-recovery/evidence/git-identity.txt` |

## 2. Assigned & Inspected Paths

Assigned scope (all inspected in full or across every relevant section):
- `src/object/elo.c` (lines 1-698), `src/object/elo.h` (lines 1-60)
- `src/compat/db_elo.c` (lines 1-214)
- `src/storage/heap_file.c` (`heap_attrinfo_set_uninitialized` L15880-16030, `heap_lob_column_dir`/`heap_lob_copy_to_column_dir` L16604-16695, `heap_attrvalue_copy_lob`/`heap_attrinfo_dbvalue_to_recdes` L17320-17440, `heap_prepare_record_keep_header` + `heap_lob_*` + `heap_relocate_workspace_lob_values` + `heap_relocate_workspace_lobs` L17780-18250, `heap_attrinfo_transform_variable_to_disk` L18450-18560, `heap_object_relocate_lobs` L28914-29032)
- `src/transaction/transaction_transient.cpp` (lines 1-696), `src/transaction/transaction_transient.hpp` (lines 1-108)
- `src/storage/es_posix.c` (lines 1-1173), `src/storage/es_posix.h` (lines 1-76)

Cross-boundary dependencies inspected:
- `src/object/lob_locator.hpp` (L1-79), `src/object/lob_locator.cpp` (L1-132)
- `src/object/object_template.c` (`obt_apply_assignments` L2630-2960, `obt_update_internal` L3030-3110, `obt_assign` ordering L991-1011)
- `src/storage/es.c` (L1-650), `src/storage/es_common.c` (L1-110), `src/storage/docs/external-storage-lob.md` (L1-115)
- `src/transaction/transaction_sr.c` (L1-600), `src/transaction/transaction_cl.c` (L1400-1660)
- `src/transaction/log_manager.c` (`log_append_savepoint`/`log_sysop_start`/`log_sysop_end_unstack` L3780-4200, `log_commit_local`/`log_abort_local` L5880-6140, `log_abort_partial` L6360-6460)
- `src/transaction/locator_sr.c` (`locator_finalize_oos_record`/`locator_insert_force` L7215-7520, `locator_update_force` L8770-9000, `locator_resolve_internal_lob_dml_slots`/`locator_force_for_multi_update` L9720-10150, `xlocator_force`/`locator_allocate_copy_area_by_attr_info` L10940-11340, `xlocator_relocate_lobs` diff lines)
- `src/transaction/locator_cl.c` (`locator_mflush_force` L4110-4360, `locator_mflush` L4880-4980, `locator_internal_flush_instance` L5180-5290)
- `src/communication/network_interface_cl.c` (`log_*_lob_locator` L2760-2950, `es_posix_get_file_size` L11485-11540)
- `src/communication/network_interface_sr.cpp` (`slog_*_lob_locator` L3050-3210, `ses_posix_get_file_size` L10800-10845)
- `src/query/execute_statement.c` (`update_objs_for_list_file` L9960-10120, `do_update` L10890-10980, `do_execute_update` L11900-12020, `delete_list_by_oids`/`do_delete` L12390-12890, `do_on_duplicate_key_update`/`do_insert_template`/`insert_local` L14915-16600)
- `src/query/execute_schema.c` (`PT_PROMOTE_PARTITION` savepoint L1336-1353, `do_promote_partition_list` diff lines)
- `src/base/error_manager.c` (`er_set_internal` L1545-1695, `er_stmt_fail_note` L2607-2632)
- `src/loaddb/` (grep confirming `load_sa_loader.cpp` / `load_db_value_converter.cpp` construct `DB_ELO` via `elo_init_structure`, not `elo_create`/`elo_copy`)
- Post-`3afbd7d` commits inspected via `git show`: `0422005b2f`, `083b5bc193`, `f2bf4cec1a`, `952dbf4de9`, `ae4df645a0`, `4288056c4e`, `261a210ff7`, `690dd9a9d2`, `f1d8dd7a6c`, plus merged develop commits `6999c2b130` (`CBRD-28725` / `#9105`) and `60f8fbe6a6` (`CBRD-28540` / `#9536`).

## 3. Post-`3afbd7d` & Prior-Findings Re-Verification Summary

| Item | Commit(s) | Status at `f1d8dd7a6c` | Notes |
|---|---|---|---|
| **N1** (pre-existing `LOB_TRANSIENT_DELETED` lost on savepoint/stmt rollback) | `6999c2b130` (`#9105`, CBRD-28725) merged into base | **Resolved in base** | `tx_lob_locator_clear()` forgets post-savepoint `LOB_TRANSIENT_DELETED` on partial rollback and pops rebound `LOB_TRANSIENT_DELETED` on full abort; `xtran_server_start_topop()` calls `tx_lob_locator_separate_sysop()`. |
| **N3** (`AFTER UPDATE` archiving `old.b` into another table stayed in source table's column dir) | `083b5bc193`, `f2bf4cec1a`, `261a210ff7` | **Resolved** (with one new defect **REC-1** on non-`ENOENT` errors in `elo_file_is_missing()`) | `elo_copy(..., reuse_deleted=false)` and `heap_lob_copy_to_column_dir(..., move_deleted=false)` copy `LOB_TRANSIENT_DELETED` / `LOB_PERMANENT_DELETED` values into the destination table's column directory instead of keeping the source path. |
| **Savepoint rollback protection for `LOB_PERMANENT_DELETED`** | `f2bf4cec1a` | **Resolved** | `elo_copy_with_prefix()` no longer moves `LOB_PERMANENT_DELETED` when `reuse_deleted == false`, so server-side `UPDATE`/`INSERT` after a savepoint copies instead of moving a file that `ROLLBACK TO SAVEPOINT` restores. |
| **Missing BFILE tolerance** | `f2bf4cec1a`, `952dbf4de9` | **Partial — Defect REC-1** | Server `heap_lob_file_is_missing()` properly filters `errno == ENOENT \|\| errno == ENOTDIR`. Client `elo_file_is_missing()` treats *every* `es_get_file_size() < 0` failure (`EACCES`, `EIO`, OOM, RPC error) as missing and discards the error (**REC-1**). Also minor hardening note **REC-3a** (`LOB_PERMANENT_CREATED` missing file). |
| **Older-version `ces_NNN` preservation** | `60f8fbe6a6` (`#9536`), `4288056c4e`, `261a210ff7` | **Resolved** | Boot/shutdown now sweeps only `ces_temp_` (`#9536`); `heap_attrinfo_set_uninitialized()` keeps same-column `SET b = b` top-level files; `heap_object_relocate_lobs()` skips top-level `ces_NNN`; client-template `SET b = b` keeps `ces_NNN` both directly (entry removed) and across a savepoint (converted back to `LOB_TRANSIENT_DELETED` by `CBRD-28725`'s bottom-state check). |
| **Client-written row with both BLOB/CLOB and BFILE/CFILE** | `0422005b2f` | **Resolved** | `locator_resolve_internal_lob_dml_slots()` calls `heap_relocate_workspace_lob_values()` before rebuilding with `locator_allocate_copy_area_by_attr_info()`; `HEAP_WRITTEN_LOBFILE_ATTRVALUE` / `HEAP_READ_ATTRVALUE` prevents double-copy or deletion in `heap_attrinfo_set_uninitialized()` / `heap_attrinfo_transform_variable_to_disk()`. |
| **N2** (pre-savepoint handle relocated to table A -> rolled back -> reused in client-template table B) | Unchanged | **Still present (REC-2a, P3)** | `tx_lob_locator_clear()` still calls `es_rename_file()`, leaving the moved file inside table A's column directory under the post-move key `K1` while the RB-tree entry stays keyed by `K0`. |
| **`es_os_move_file_noreplace_abs` `ENOSYS` fallback** | `f2bf4cec1a`, `ae4df645a0` | **Resolved** | `ENOSYS` added alongside `EPERM`, `ENOTSUP`, `EOPNOTSUPP`, `EMLINK`. |

## 4. Checked Invariants & Safety Facts

| Invariant / Material Effect | Safety Fact | Source Paths | Level | Status |
|---|---|---|---|---|
| **I1: `SET b = b` on older-version `ces_NNN` never moves or deletes `ces_NNN` file across commit, savepoint rollback, or abort** | Server path: `heap_attrinfo_set_uninitialized()` detects `heap_lob_is_same_top_level()` and sets `HEAP_WRITTEN_LOBFILE_ATTRVALUE` without delete/copy. Client path: `obt_apply_assignments()` passes `is_same_lob=true`; without a prior savepoint `xtx_change_state_of_locator()` removes the `LOB_TRANSIENT_DELETED` entry so relocation skips it; with a prior savepoint `bottom_state == LOB_TRANSIENT_DELETED` forces `LOB_PERMANENT_DELETED -> LOB_TRANSIENT_DELETED`, so `elo_copy_with_prefix(..., true)` keeps `L0`. | `heap_file.c:15961-15967`, `heap_file.c:16668-16676`, `heap_file.c:18067-18080`, `object_template.c:2734-2756`, `elo.c:279-327,435-489`, `transaction_transient.cpp:300-325,574-631` | 3 | Cleared (source-only; coordinator probe recommended) |
| **I2: Archiving `old.b` into another table isolates its file from source `DROP`/`TRUNCATE` and survives `ROLLBACK TO SAVEPOINT`** | For both `LOB_TRANSIENT_DELETED` (out-of-txn) and `LOB_PERMANENT_DELETED` (same-txn, e.g., `INSERT SELECT` copy), `reuse_deleted` is `false` when target is another table/column (`!is_same_lob` on client, `!heap_lob_path_is_under` on server), forcing copy (`state = LOB_NOT_FOUND`) instead of rebind or move. On `ROLLBACK TO SAVEPOINT`, the copy (`savept_lsa >= sp`) is deleted while the source's pre-savepoint state is restored. | `object_template.c:2734-2756`, `elo.c:279-286,435-439`, `heap_file.c:16666-16676`, `transaction_transient.cpp:587-657` | 3 | **Broken under non-`ENOENT` errors in `elo_file_is_missing()` (REC-1)**; cleared when file exists and is readable (source-only) |
| **I3: Non-`ENOENT` stat errors (`EACCES`, `EIO`, RPC/OOM) are never misclassified as missing files** | Holds on server (`heap_lob_file_is_missing()` checks `errno == ENOENT \|\| errno == ENOTDIR`), **violated on client** (`elo_file_is_missing()` checks only `es_get_file_size() < 0` and pops the error stack). | `heap_file.c:17894-17911`, `elo.c:211-221,279-285`, `es_posix.c:1060-1081`, `network_interface_cl.c:11498-11534` | 3 | **Violated (REC-1)** |
| **I4: Partial rollback / topop abort restores relocated files to their pre-move location and key** | **Does not hold** when `es_move_file_with_prefix()` moved a file across directories with a new key: `tx_lob_locator_clear()` calls `es_rename_file()` (in-place rename only, no cross-dir move or key restoration, plus leading `'/'` from `lob_locator_put_meta()`). Safe only when an outer statement savepoint (`S_stmt <= S0`) deletes the entry altogether. | `transaction_transient.cpp:398-411,598-611`, `es_posix.c:216-256,861-893`, `heap_file.c:18067-18089`, `locator_cl.c:4340-4352` | 3 | **Unproven / Violated in cross-savepoint reuse and non-rolled-back flush retry (REC-2)** |
| **I5: `PROMOTE PARTITION` LOB relocation is atomic under statement rollback and preserves MVCC readers & older-version `ces_NNN`** | `PT_PROMOTE_PARTITION` runs under `UNIQUE_PARTITION_SAVEPOINT_ALTER`; `heap_object_relocate_lobs()` only copies (never deletes old files), skips external absolute paths (`heap_lob_path_relative == NULL`) and older-version `ces_NNN` (`heap_lob_path_is_top_level`), uses MVCC update (`UPDATE_INPLACE_NONE`) under `SCH_M_LOCK` with `mvcc_satisfies_dirty`, and rolls back copies via `tx_lob_locator_clear(savept_lsa)`. | `execute_schema.c:1336-1353,8378-8411`, `locator_sr.c:17098-17250`, `heap_file.c:28936-29032` | 3 | Cleared (source-only) |
| **I6: `ER_NOTIFICATION_SEVERITY` for missing BFILE never leaves a stale error on the thread or trips client statement-failure tracking** | `er_set_internal()` pushes/pops if a prior error exists and calls `crt_error.clear_error()` for `ER_NOTIFICATION_SEVERITY`; `er_stmt_fail_note()` ignores `severity > ER_ERROR_SEVERITY`. | `error_manager.c:1555-1560,1673-1683,2607-2614`, `heap_file.c:18059,28991` | 3 | Cleared (source-only) |
| **I7: `es_os_move_file_noreplace_abs` atomicity & crash safety** | Uses `link()` + `unlink()` with `EEXIST` retry (falling back to `os_rename_file()` on `EPERM`/`ENOTSUP`/`EOPNOTSUPP`/`ENOSYS`/`EMLINK`); failed `unlink(src)` cleans up `dst` and preserves `errno`. A crash between `link()` and `unlink()` leaves at most an extra link in an uncommitted transaction (no data corruption). | `es_posix.c:905-991` | 3 | Cleared (source-only) |
| **I8: Mixed Internal LOB (BLOB/CLOB) + BFILE/CFILE client-written row relocation** | `locator_resolve_internal_lob_dml_slots()` calls `heap_relocate_workspace_lob_values()` before `locator_allocate_copy_area_by_attr_info()`. Relocated values have `HEAP_WRITTEN_LOBFILE_ATTRVALUE`, untouched values have `HEAP_READ_ATTRVALUE`; neither triggers delete/re-copy in `heap_attrinfo_set_uninitialized()` or `heap_attrinfo_transform_variable_to_disk()`. | `locator_sr.c:9893-9920`, `heap_file.c:15946,17397,18089,18517` | 3 | Cleared (source-only) |

All checks above are **source-only (Level 3)** because building and starting databases are owned by the coordinator.

---

## 5. Shared Adversarial Challenge Q2 — Independent Analysis

### Q2.1: Older-version `ces_NNN` BFILE updated with `SET b = b` through a client template (e.g., `BEFORE UPDATE` trigger)

Let `L0 = "file:ces_042/t.<K0>"` be a committed older-version BFILE (`<K0>` = 20 digits + `_` + 4 digits).

#### Case 1 — Standard `UPDATE t SET b = b` (no prior deletion of `L0` in the same transaction)
1. `obt_apply_assignments()` (`src/object/object_template.c:2721-2756`):
   - `old` = `L0`, `a->variable` = `L0` -> `is_same_lob = true`.
   - `db_elo_delete(L0)` -> `elo_delete(L0, false)` (`src/object/elo.c:571-594`): `lob_locator_find(L0)` returns `LOB_NOT_FOUND` -> `lob_locator_add(L0, LOB_TRANSIENT_DELETED)`.
   - `xtx_add_lob_locator()` (`src/transaction/transaction_transient.cpp:200-211`) inserts entry `m_key = <K0>` with `top = { state = LOB_TRANSIENT_DELETED, savept_lsa = S_a, prev = NULL, locator = L0 }`, where `S_a = max(tdes->savept_lsa, tdes->topop_lsa)`.
   - `elo_copy(L0, &dest_elo, true)` (`src/object/elo.c:278-327`): `lob_locator_find(L0)` returns `LOB_TRANSIENT_DELETED`. Since `reuse_deleted == true`, it enters `case LOB_TRANSIENT_DELETED:`, duplicates `L0`, and calls `lob_locator_change_state(L0, NULL, LOB_PERMANENT_CREATED)`.
   - **`xtx_change_state_of_locator()` (`src/transaction/transaction_transient.cpp:296-313`)**:
     - `last_lsa = max(tdes->savept_lsa, tdes->topop_lsa) = S_a`.
     - `entry->top->state == LOB_TRANSIENT_DELETED`, `entry->top->prev == NULL`, and `LSA_GE(&entry->top->savept_lsa, &last_lsa)` is **true**.
     - Therefore `xtx_change_state_of_locator()` **removes and frees the entry** from `tdes->lob_locator_root` and returns `NO_ERROR`.
2. Server flush (`heap_relocate_workspace_lob_values`, `src/storage/heap_file.c:18011-18030`):
   - Either `xtx_has_lob_locator()` returns `false`, or `lob_locator_find(L0)` returns `LOB_NOT_FOUND`.
   - `L0` is skipped; the stored row keeps `file:ces_042/t.<K0>`, and the file is never moved.
3. Subsequent `ROLLBACK TO SAVEPOINT` or `ABORT`: no entry exists in `tdes->lob_locator_root`; `L0` remains intact on disk.

#### Case 2 — Savepoint-separated rebind (when `L0` was already `LOB_TRANSIENT_DELETED` before a savepoint `S1`, e.g., another row with `L0` deleted before `sp1`, or C API `db_elo_copy(L0)` after `sp1`)
This is the path that actually executes the chain in `heap_relocate_workspace_lob_values()`:
1. Before `SAVEPOINT sp1` (`S1 > S0`): entry `<K0>` has `top = { LOB_TRANSIENT_DELETED, S0, prev = NULL, L0 }`.
2. After `SAVEPOINT sp1`: client `elo_copy(L0, &dest, true)` calls `lob_locator_change_state(L0, NULL, LOB_PERMANENT_CREATED)`.
   - In `xtx_change_state_of_locator()`: `LSA_GE(S0, S1)` is **false**, so it does not remove the entry. `LSA_LT(S0, S1)` is **true**, so it **pushes** `top = { LOB_PERMANENT_CREATED, S1, L0 }` on top of `bot = { LOB_TRANSIENT_DELETED, S0, L0 }`.
3. Server flush (`xlocator_force` -> `xtran_server_start_topop` -> `tx_lob_locator_separate_sysop` sets `tdes->topop_lsa = L_top > S1`):
   - `heap_relocate_workspace_lob_values()` (`heap_file.c:18026-18089`):
     - `lob_locator_find(L0, real_locator)` returns `LOB_PERMANENT_CREATED`, `real_locator == L0`.
     - `heap_lob_path_is_top_level(L0)` is `true` and `strcmp(real_locator, L0) == 0` -> calls `lob_locator_change_state(L0, NULL, LOB_PERMANENT_DELETED)` and sets `move_source = true`.
     - **What `xtx_change_state_of_locator()` actually stores (`transaction_transient.cpp:314-346`)**:
       - `entry->top->state` is `LOB_PERMANENT_CREATED` and requested `state == LOB_PERMANENT_DELETED`.
       - Line 316 checks `lob_locator_bottom_state(entry) == LOB_TRANSIENT_DELETED` -> **TRUE**!
       - Line 321 **converts `state` to `LOB_TRANSIENT_DELETED`** (NOT `LOB_PERMANENT_DELETED`).
       - Since `LSA_LT(S1, L_top)` is true, it pushes `top = { LOB_TRANSIENT_DELETED, L_top, L0 }` onto `{ LOB_PERMANENT_CREATED, S1, L0 } -> { LOB_TRANSIENT_DELETED, S0, L0 }`.
     - `heap_lob_copy_to_column_dir(..., move_deleted = true)` (`heap_file.c:16666-16680`):
       - `lob_locator_find(L0)` returns `LOB_TRANSIENT_DELETED`.
       - `reuse_deleted = (move_deleted /* true */ || ...)` -> `true`.
       - Calls `elo_copy_with_prefix(elo_p, lob_path_prefix, &dest_elo, true)`.
     - `elo_copy_with_prefix(..., true)` (`elo.c:434-489`):
       - `lob_locator_find(L0)` returns `LOB_TRANSIENT_DELETED`.
       - Enters `case LOB_TRANSIENT_DELETED:` (NOT `case LOB_PERMANENT_DELETED:`), so **it keeps the `ces_NNN` path `L0` and does NOT move it**!
       - Calls `lob_locator_change_state(L0, NULL, LOB_PERMANENT_CREATED)`, which sees `entry->top->prev != NULL` and `LSA_LT(L_top, L_top) == false`, overwriting `top` in place to `{ LOB_PERMANENT_CREATED, L_top, L0 }`.
       - (Minor nit **REC-3c**: `heap_relocate_workspace_lob_values()` still sets `*relocated = true` and rebuilds the record even though `L0` did not change.)
4. **`ROLLBACK TO SAVEPOINT sp1` (`S1`)**:
   - `tx_lob_locator_clear(S1)` (`transaction_transient.cpp:587-631`) pops `L_top` (`L_top >= S1`, `strcmp(L0, L0) == 0` -> no rename) and pops `S1` (`S1 >= S1`, `strcmp == 0`), leaving `bot = { LOB_TRANSIENT_DELETED, S0, L0 }`. Because `S0 < S1`, `bot` is kept so `COMMIT` deletes `L0` (matching the pre-`sp1` deletion whose post-`sp1` rebind was rolled back).
5. **Full `ABORT` (`ROLLBACK`, `savept_lsa == NULL`)**:
   - `tx_lob_locator_clear(NULL)` (`transaction_transient.cpp:574-631`): `lob_locator_bottom_state(entry) == LOB_TRANSIENT_DELETED` sets `pop_states = true`, popping `L_top` and `S1` down to `bot = { LOB_TRANSIENT_DELETED, S0, L0 }`. Because `entry->top->state == LOB_TRANSIENT_DELETED`, `need_to_delete` is `false`; the entry is freed at transaction end and `L0` is preserved on disk.

**Verdict for Q2.1**: Safe. `xtx_change_state_of_locator()` preserves `ces_NNN` without accidentally moving it, and both `ROLLBACK TO SAVEPOINT` and `ABORT` preserve consistency.

---

### Q2.2: Same-txn created BFILE -> `SAVEPOINT sp1` -> `UPDATE` replacing it + archiving `old.b` in another table -> `ROLLBACK TO SAVEPOINT sp1` -> `COMMIT` / `DROP`

There are **two distinct key-tracking shapes** for a same-txn created BFILE:

#### Shape A — Created via `BIT_TO_BFILE(...)` / `elo_create()` (moved to a new key `K1 != K0`)
1. `INSERT INTO t VALUES (1, BIT_TO_BFILE(X'112233'))`:
   - `elo_create()` creates `L_tmp = "file:ces_temp_100/ces_temp.<K0>"`, adding Entry E0 (`m_key = K0`, `LOB_TRANSIENT_CREATED`, `S0`).
   - Whether `t` uses server INSERT (`es_move_file_with_prefix`) or client INSERT (relocated on flush by `heap_relocate_workspace_lob_values`, note `SAVEPOINT sp1` flushes dirty objects first via `tran_savepoint_internal()` -> `locator_all_flush()` at `transaction_cl.c:1426`), the file is moved to `L1 = "file:<t_hfid>_1/ces_200/t.<K1>"` where `K1 != K0`.
   - Entry E0 (`m_key = K0`) has `top = { LOB_PERMANENT_CREATED, L_ins, L1 }`.
2. `SAVEPOINT sp1` (`S1 > L_ins`).
3. `UPDATE t SET b = BIT_TO_BFILE(X'445566') WHERE id = 1` with `AFTER UPDATE ON t EXECUTE INSERT INTO arch VALUES (obj.id, old.b)`:
   - `obt_apply_assignments()` on `t` calls `db_elo_delete(L1)`: `lob_locator_find(L1)` searches key `K1`, gets `LOB_NOT_FOUND` (E0 is keyed by `K0`), and adds Entry E1 (`m_key = K1`, `LOB_TRANSIENT_DELETED`, `S_u`, `L1`).
   - New BFILE for `t` gets Entry E2 (`m_key = K2`, `savept_lsa >= S1`).
   - Trigger `INSERT INTO arch VALUES (1, old.b)`:
     - Server path (`arch` has no trigger): `heap_lob_copy_to_column_dir(arch_oid, attrid, L1, false)` finds E1 (`LOB_TRANSIENT_DELETED`); `!heap_lob_path_is_under(L1, <arch_hfid>_1)` -> `reuse_deleted = false` -> copies `L1` to `L3 = "<arch_hfid>_1/ces_.../arch.<K3>"` (Entry E3, `LOB_PERMANENT_CREATED`, `savept_lsa >= S1`). E1 stays `LOB_TRANSIENT_DELETED`.
     - Client path (`arch` has trigger): `elo_copy(L1, &dest, false)` finds E1 (`LOB_TRANSIENT_DELETED`), `!elo_file_is_missing(L1)` -> `state = LOB_NOT_FOUND` -> copies `L1` to `ces_.../arch.<K3>`, relocated on flush to `<arch_hfid>_1/...` (Entry E3, `savept_lsa >= S1`). E1 stays `LOB_TRANSIENT_DELETED`.
4. `ROLLBACK TO SAVEPOINT sp1` (`S1`):
   - `tx_lob_locator_clear(S1)`:
     - E0 (`K0`): `L_ins < S1` -> untouched (`L1` stays on disk).
     - E1 (`K1`): `S_u >= S1`, `LOB_TRANSIENT_DELETED` -> `need_to_forget = true` -> removed without deleting `L1`.
     - E2 (`K2`) and E3 (`K3`): `savept_lsa >= S1`, `LOB_PERMANENT_CREATED` -> deleted from disk.
5. `COMMIT`: only E0 (`LOB_PERMANENT_CREATED`) remains -> keeps `L1`. Row 1 of `t` points to `L1` in `<t_hfid>_1/` and reads back `X'112233'`. `DROP TABLE t` removes `<t_hfid>_1/` cleanly.
   - (Also verified: if committed *without* rolling back to `sp1`, E0 keeps `L1` while E1 (`LOB_TRANSIENT_DELETED`) deletes `L1`; `t` has `L2` in `<t_hfid>_1/` and `arch` has `L3` in `<arch_hfid>_1/`, so `DROP TABLE t` preserves `arch`'s BFILE. If rolled back completely without `sp1`, E0 deletes `L1` and E1 is skipped.)

#### Shape B — Created via `INSERT INTO t SELECT 1, b FROM src` (`es_copy_file_with_prefix`, so `m_key == K1`)
1. `INSERT INTO t SELECT 1, b FROM src`: `elo_copy_with_prefix()` copies `src.b` to `L1 = "file:<t_hfid>_1/ces_200/t.<K1>"` and calls `lob_locator_add(L1, LOB_PERMANENT_CREATED)` at `S0` (Entry E1, **`m_key = K1`**).
2. `SAVEPOINT sp1` (`S1 > S0`).
3. `UPDATE t SET b = BIT_TO_BFILE(X'445566') WHERE id = 1` + `AFTER UPDATE` trigger archiving `old.b` into `arch`:
   - `db_elo_delete(L1)` finds E1 (`LOB_PERMANENT_CREATED`) and pushes `{ LOB_PERMANENT_DELETED, S_u, L1 }` on top of `{ LOB_PERMANENT_CREATED, S0, L1 }`.
   - Trigger `INSERT INTO arch`:
     - Server path: `heap_lob_copy_to_column_dir(..., move_deleted = false)` sets `reuse_deleted = false` for `LOB_PERMANENT_DELETED` (`heap_file.c:16667`) -> `elo_copy_with_prefix()` converts to `LOB_NOT_FOUND` -> **copies** `L1` into `<arch_hfid>_1/` instead of moving it (`f2bf4cec1a` fix!).
     - Client path: `elo_copy(..., reuse_deleted = false)` converts `LOB_PERMANENT_DELETED` to `LOB_NOT_FOUND` (`elo.c:279`) -> **copies** `L1` instead of renaming it.
4. `ROLLBACK TO SAVEPOINT sp1` (`S1`):
   - E1 (`K1`) pops `S_u` (`strcmp(L1, L1) == 0`), restoring `bot = { LOB_PERMANENT_CREATED, S0, L1 }`. `L1` was never moved or deleted.
   - New BFILEs for `t` and `arch` (`savept_lsa >= S1`) are deleted.
5. `COMMIT`: Row 1 of `t` reads `L1` from `<t_hfid>_1/`; `DROP TABLE t` removes `<t_hfid>_1/`. (Without rollback, `COMMIT` notifies vacuum / deletes `L1` via `LOB_PERMANENT_DELETED`, while `arch` keeps its own copy in `<arch_hfid>_1/`.)

**Verdict for Q2.2**: Safe under normal filesystem operation (both Shape A and Shape B). Commit `f2bf4cec1a` properly closes the `LOB_PERMANENT_DELETED` savepoint-rollback hole.

---

### Q2.3: Missing file handling (`elo_file_is_missing` in `elo.c`, `heap_lob_file_is_missing` in `heap_file.c`)

1. **`er_stack_push`/`pop` and non-`ENOENT` errors (DEFECT — see REC-1)**:
   - `heap_lob_file_is_missing()` (`heap_file.c:17894-17911`) calls `stat(path, &st)` directly and returns `stat(...) != 0 && (errno == ENOENT || errno == ENOTDIR)`. Non-`ENOENT` errors (`EACCES`, `EIO`, `ELOOP`, `ENAMETOOLONG`) return `false` and fall through to `es_copy_file_with_prefix()`, which fails and reports the OS error.
   - `elo_file_is_missing()` (`elo.c:211-221`) calls `es_get_file_size(elo->locator) < 0` inside `er_stack_push()` / `er_stack_pop()`. Because `xes_posix_get_file_size()` (`es_posix.c:1074-1079`) returns `-1` for **every** `stat()` failure, `es_posix_get_file_size()` (`network_interface_cl.c:11509-11525`) returns `< 0` on `malloc` or RPC failure, and `es_get_file_size()` (`es.c:607-650`) returns `< 0` for `ER_ES_NO_LOBFILE_PATH` / OWFS / invalid URI, **all non-`ENOENT` errors are misclassified as missing files and silently discarded by `er_stack_pop()`**.
   - As traced in **REC-1**, this allows `EACCES`/`EIO` on `UPDATE t SET b1 = NULL, b2 = b1` (with trigger) or multi-table `UPDATE t1, t2 SET t1.b = NULL, t2.b = t1.b` (with trigger) to commit silently with a cross-column/cross-table pointer into the deleted column/table's directory, leading to committed data loss on subsequent `DROP COLUMN` / `DROP TABLE`.
2. **Absolute vs relative paths in `heap_lob_file_is_missing()`**:
   - Relative path (`"0_1_5_1/ces_001/t.<K>"`): `heap_lob_path_relative()` returns `path`; `snprintf` prepends `es_base_dir + '/'`; overflow (`>= sizeof(abs_path)`) conservatively returns `false` (leaving error reporting to copy). Note: `snprintf` return `< 0` is not checked (benign on POSIX for `%s%c%s`).
   - Absolute path inside `es_base_dir` (including `es_base_dir` with trailing `'/'`): `heap_lob_path_relative()` strips `es_base_dir` + separators, then `heap_lob_file_is_missing()` reconstructs `es_base_dir + '/' + rel` and `stat()`s it.
   - Absolute path outside `es_base_dir` (`"/tmp/ext.bin"`): `heap_lob_path_relative()` returns `NULL`; `heap_lob_file_is_missing()` calls `stat("/tmp/ext.bin", &st)` directly.
   - Edge case: if `es_base_dir` is uninitialized (`""`), a relative path becomes `"/0_1_5_1/..."` -> `ENOENT` -> returns `true` (bypassing `ER_ES_NO_LOBFILE_PATH` in `elo_copy_with_prefix` if `state == LOB_TRANSIENT_DELETED`; reachable only when no LOB path is configured at all).
3. **`LOB_TRANSIENT_CREATED` vs `LOB_PERMANENT_CREATED` missing file in `heap_relocate_workspace_lob_values()` (`heap_file.c:18055-18061`)**:
   - `LOB_TRANSIENT_CREATED` (missing temp file): skips line 18055 -> `heap_lob_copy_to_column_dir()` -> `es_move_file_with_prefix()` fails with `ER_ES_GENERAL` (`ENOENT`). Correct: a newly created transient file must not silently commit pointing to `ces_temp_NNN/`.
   - `LOB_PERMANENT_CREATED` (missing file): line 18055 logs `ER_NOTIFICATION_SEVERITY` `ER_ES_FILE_NOT_FOUND` (which does not set thread error or `er_stmt_fail_note`), and `continue;` leaves the row pointing to the missing path. This is intended for a rebound `LOB_TRANSIENT_DELETED` old missing file, but also silently tolerates a newly created same-txn client file that disappeared between `elo_copy()` and flush (**REC-3a**).

---

### Q2.4: Partial failure mid-row (2 BFILE columns: 1st moved, 2nd fails) and mid-flush (topop abort + `tx_lob_locator_clear(topop_lsa)`)

Trace:
1. Client prepares a row of `t (id INT, b1 BFILE, b2 BFILE)` with `L1_client = "file:ces_100/t.<K1>"` (Entry E1, `m_key = K1`, `LOB_PERMANENT_CREATED`, `savept_lsa = S0`) and `L2_client = "file:ces_200/t.<K2>"` (Entry E2, `m_key = K2`, `LOB_PERMANENT_CREATED`, `savept_lsa = S0`).
2. `xlocator_force()` (`locator_sr.c:10960`) calls `xtran_server_start_topop(thread_p, &lsa)`.
   - `tx_lob_locator_separate_sysop()` (`transaction_transient.cpp:525-541`) appends `LOG_DUMMY_GENERIC` if `tdes->tail_lsa == max(savept_lsa, topop_lsa)`, so `log_sysop_start()` records `L_top > S0`.
3. `heap_relocate_workspace_lob_values()` (`heap_file.c:18017-18090`):
   - **Column `b1`**: calls `lob_locator_change_state(L1_client, NULL, LOB_PERMANENT_DELETED)` (pushes `{ LOB_PERMANENT_DELETED, L_top, L1_client }` onto `S0`), then `heap_lob_copy_to_column_dir(..., true)` -> `es_move_file_with_prefix()` **moves** `ces_100/t.<K1>` to `L1_col = "file:<t_hfid>_1/ces_333/t.<K1_new>"` (unlinking `ces_100/t.<K1>`!) and updates `top` to `{ LOB_PERMANENT_CREATED, L_top, L1_col }`.
   - **Column `b2`** fails (e.g., `EACCES`/`ENOSPC`/missing `LOB_TRANSIENT_CREATED`): line 18084 restores `b2`'s locator state to `LOB_PERMANENT_CREATED` (at `L_top`; `L2_client` was not moved on disk) and breaks with `error != NO_ERROR`. (Equivalently, Row 1 succeeds relocating `b1` and Row 2 or an index insert fails later in the same `xlocator_force()`.)
4. `xlocator_force()` jumps to `error:` (`locator_sr.c:11243`) and calls `xtran_server_end_topop(thread_p, LOG_RESULT_TOPOP_ABORT, &lsa)` -> `tx_lob_locator_clear(thread_p, tdes, false, &L_top)` (`transaction_sr.c:440`).
5. **Inside `tx_lob_locator_clear(L_top)` (`transaction_transient.cpp:587-631`)**:
   - For **E2 (`b2`)**: `strcmp(L2_client, L2_client) == 0`, pops `L_top`, keeps `bot = { LOB_PERMANENT_CREATED, S0, L2_client }`. Intact.
   - For **E1 (`b1`)**: `entry->top->savept_lsa == L_top >= L_top`, `strcmp(L1_col, L1_client) != 0`:
     - Calls `lob_locator_put_meta(L1_client, meta_name)` -> `meta_name = "/t"` (leading `'/'` because `lob_locator_meta()` returns `strrchr(locator, '/')` without `+1`).
     - Calls `es_rename_file(L1_col, "/t", savept->locator)` (`transaction_transient.cpp:605`).
     - **`es_rename_file()` / `es_rename_path()` (`es_posix.c:216-256`) CANNOT move `L1_col` back to `ces_100/t.<K1>`**: it renames `<t_hfid>_1/ces_333/t.<K1_new>` in place to `<t_hfid>_1/ces_333//t.<K1_new>` and **overwrites `savept->locator`** (an `out_uri` parameter!) with `"file:<t_hfid>_1/ces_333//t.<K1_new>"`.
     - Because `S0 < L_top` (guaranteed by `tx_lob_locator_separate_sysop()`), line 614 (`LSA_GE(S0, L_top)`) is **false**: E1 stays in `tdes->lob_locator_root` as `{ LOB_PERMANENT_CREATED, S0, "file:<t_hfid>_1/ces_333//t.<K1_new>" }` while **`ces_100/t.<K1>` is gone from disk**.
6. **Caller outcomes after `xlocator_force()` returns error**:
   - **Normal SQL DML with statement savepoint taken before `elo_create` (`insert_local` with trigger -> `UisP`, `update_objs_for_list_file` -> `UusP`)**: The client rolls back to the statement savepoint (`S_stmt <= S0`), which triggers `tx_lob_locator_clear(S_stmt)` -> deletes `L1_col` (`<t_hfid>_1/ces_333//t.<K1_new>`) and discards the dirty workspace row. (For `UPDATE` where `BIT_TO_BFILE(...)` was evaluated in the SELECT phase before `UusP`, `S0 < S_uusp`, so `UusP` rollback pops to `LOB_TRANSIENT_CREATED` in `<t_hfid>_1/ces_333//ces_temp.<K1_new>`, which `COMMIT` or `ROLLBACK` then deletes.)
   - **Non-rolled-back flush failure / retry (C API `db_create`/`db_put` + `locator_all_flush()`, or client flush error recovery without rolling back to before `S0`)**: `locator_mflush_force()` (`locator_cl.c:4340-4352`) re-caches Row 1 as dirty from `copy_area` still holding the stale client locator `L1_client = "file:ces_100/t.<K1>"`. Reading `b1` on the client (`elo_read`) fails immediately with `ER_ES_FILE_NOT_FOUND`. Re-flushing Row 1 succeeds (because `lob_locator_find(L1_client)` returns `real_locator = "file:<t_hfid>_1/ces_333//t.<K1_new>" != L1_client`, so `move_source = false` copies it to a *second* file `<t_hfid>_1/ces_444/t.<K1_new2>`), but **leaks the first file `<t_hfid>_1/ces_333//t.<K1_new>` as an unreferenced orphan in `<t_hfid>_1/` at `COMMIT`** (**REC-2b**).

---

## 6. Candidate Findings

### REC-1 (Proposed P2) — `elo_file_is_missing()` treats all `es_get_file_size()` failures (including `EACCES`, `EIO`, OOM, and CS RPC errors) as missing files, silently swallowing errors and committing cross-column/cross-table BFILE pointers

- **Pinned location**: `src/object/elo.c:211-221` (`elo_file_is_missing`), `src/object/elo.c:279-285` (`elo_copy`); relies on `src/storage/es_posix.c:1060-1081` (`xes_posix_get_file_size`), `src/communication/network_interface_cl.c:11498-11534` (`es_posix_get_file_size`), `src/storage/es.c:604-650` (`es_get_file_size`).
- **Changed hunk**: Introduced by commit `f2bf4cec1a`.
- **Reachable preconditions**:
  - Configuration: Default Linux POSIX external LOB storage (both `CS_MODE` and `SA_MODE`), default `READ COMMITTED`.
  - Actors/Input: Any table with a client-template `UPDATE` (e.g., `BEFORE UPDATE` or `AFTER UPDATE` trigger) that deletes an existing committed BFILE from column/table A and assigns it to column/table B in the same statement/savepoint (`UPDATE t SET b1 = NULL, b2 = b1` or multi-table `UPDATE t1, t2 SET t1.b = NULL, t2.b = t1.b`), OR an `AFTER UPDATE` trigger archiving an older-version `ces_NNN` BFILE into another table that also has a trigger — when `stat()` fails with a non-`ENOENT` OS error such as `EACCES` (e.g., temporary directory permission issue) or `EIO` (or CS-mode OOM/RPC error during `es_posix_get_file_size()`).
- **Violated invariant**:
  1. Non-`ENOENT` storage errors must fail the copy/statement rather than being silently swallowed (explicitly stated in the sibling helper `heap_lob_file_is_missing()` at `src/storage/heap_file.c:17894`: *"Any other failure of stat () is left to the copy, which reports it."*).
  2. CBRD-27892 core column-directory ownership invariant: a BFILE value stored in column B / table B must reside in B's column directory so `DROP COLUMN A` / `DROP TABLE A` does not destroy B's committed data.
- **Source argument**:
  1. In `CREATE TABLE t (id INT PRIMARY KEY, b1 BFILE, b2 BFILE)` with a `BEFORE UPDATE` trigger, `obt_assign()` stores assignments indexed by `att->order` (`src/object/object_template.c:1001`), so `b1 = NULL` runs before `b2 = b1` in `obt_apply_assignments()` under the single statement savepoint `UusP` (`S_uusp`).
  2. `b1 = NULL` calls `db_elo_delete(L0)` -> adds `L0 = "file:<t_hfid>_1/ces_NNN/t.<K0>"` to `tdes->lob_locator_root` as `{ LOB_TRANSIENT_DELETED, S_uusp, prev = NULL, L0 }`.
  3. `b2 = b1` has `is_same_lob = false` (`old` of `b2` is NULL) -> calls `elo_copy(L0, &dest_elo, false)` (`object_template.c:2755`).
  4. `elo_copy()` (`elo.c:279-285`) sees `state == LOB_TRANSIENT_DELETED` and calls `elo_file_is_missing(elo)`.
  5. `elo_file_is_missing()` (`elo.c:216-218`) calls `es_get_file_size(L0) < 0` inside `er_stack_push()`/`er_stack_pop()`. `xes_posix_get_file_size()` (`es_posix.c:1074-1079`) returns `-1` for **every** `stat()` error (`EACCES`, `EIO`, `ENAMETOOLONG`, etc.), so `elo_file_is_missing()` returns `true` and `er_stack_pop()` discards the error.
  6. `elo_copy()` therefore enters `case LOB_TRANSIENT_DELETED:` (`elo.c:312-327`), keeps `L0` (`<t_hfid>_1/...`, `b1`'s directory!), and calls `lob_locator_change_state(L0, NULL, LOB_PERMANENT_CREATED)`.
  7. `xtx_change_state_of_locator()` (`transaction_transient.cpp:304-311`) sees `entry->top->prev == NULL && LSA_GE(S_uusp, S_uusp)` and **deletes `L0` from `tdes->lob_locator_root`**.
  8. On server flush, `heap_relocate_workspace_lob_values()` gets `LOB_NOT_FOUND` (`heap_file.c:18026-18030`) and skips `L0`.
  9. `UPDATE` and `COMMIT` succeed silently with zero error and zero notification; `b2` now points into `b1`'s column directory `<t_hfid>_1/`.
  10. After permissions recover (`chmod 755`), `ALTER TABLE t DROP COLUMN b1;` removes `<t_hfid>_1/` (`CBRD-28744`), destroying `b2`'s committed file (`SELECT BFILE_TO_BIT(b2) FROM t` fails with `ER_ES_FILE_NOT_FOUND`).
  11. By contrast, without the trigger (server-side `UPDATE`), `heap_lob_file_is_missing()` returns `false` on `EACCES` and `UPDATE` properly fails with `ER_ES_GENERAL` (`Permission denied`).
- **How reviewed change introduces/exposes failure**: Newly introduced in commit `f2bf4cec1a`, which added `elo_file_is_missing()` using `es_get_file_size() < 0` rather than distinguishing `ENOENT`/`ENOTDIR`.
- **Suggested runtime probe for coordinator** (not executed by this reviewer — builds/DB startup prohibited):
  ```sql
  -- Setup (SA or CS mode on head build):
  CREATE TABLE t (id INT PRIMARY KEY, b1 BFILE, b2 BFILE);
  INSERT INTO t VALUES (1, BIT_TO_BFILE(X'112233'), NULL);
  CREATE TRIGGER tr BEFORE UPDATE ON t EXECUTE PRINT 'x';
  COMMIT;
  -- Shell: locate <lob_base>/<h>_<v>_<f>_1 directory for b1 and run: chmod 000 <lob_base>/<h>_<v>_<f>_1
  -- (Run as non-root user so EACCES applies!)
  UPDATE t SET b1 = NULL, b2 = b1 WHERE id = 1;
  COMMIT;
  -- Shell: chmod 755 <lob_base>/<h>_<v>_<f>_1
  SELECT BFILE_TO_BIT(b2) FROM t WHERE id = 1;  -- currently succeeds (pointing into b1's dir!)
  ALTER TABLE t DROP COLUMN b1;
  COMMIT;
  SELECT BFILE_TO_BIT(b2) FROM t WHERE id = 1;  -- predicted: ER_ES_FILE_NOT_FOUND (data lost!)
  ```
  - **Expected**: `UPDATE` fails with `ER_ES_GENERAL` (Permission denied), matching server-side `UPDATE` without the trigger.
  - **Predicted actual on head**: `UPDATE` and `COMMIT` succeed silently; `b2` points into `b1`'s directory; `DROP COLUMN b1` destroys `b2`'s file.
- **User impact & scope**: Silent error swallowing on permission/I/O/network failures during client-template BFILE updates, corrupting column/table directory ownership and causing committed BFILE data loss upon later `DROP COLUMN` / `DROP TABLE` / `TRUNCATE`.
- **Suggested fix direction**: Have `xes_posix_get_file_size()` (`src/storage/es_posix.c:1074`) distinguish `errno == ENOENT || errno == ENOTDIR` by setting `ER_ES_FILE_NOT_FOUND` (matching `xes_posix_read_file()` at `es_posix.c:553`), and have `elo_file_is_missing()` check `es_get_file_size(elo->locator) < 0 && er_errid() == ER_ES_FILE_NOT_FOUND` before `er_stack_pop()` (returning `false` for all other errors so `es_copy_file()` runs and reports them, and propagating `ER_NET_*`/`ER_INTERRUPTED` rather than swallowing them).
- **Evidence level**: 3 (complete source path argument; execution missing — coordinator replay required).
- **Disproof attempts**: Checked `obt_assign()` ordering (`object_template.c:1001` uses `att->order`, guaranteeing `b1` runs before `b2`); checked whether `AFTER UPDATE` with a savepoint catches `EACCES` on server flush (it catches column-dir files, but still swallows `EACCES` on older-version `ces_NNN` files because `heap_relocate_workspace_lob_values()` keeps `L0` via `move_source=true` without re-stat'ing/copying; and single-statement `UPDATE t SET b1 = NULL, b2 = b1` or multi-table `UPDATE` has no savepoint between delete and copy so `xtx_change_state_of_locator()` removes the entry and server flush never sees it).
- **Coordinator replay status**: Pending.

---

### REC-2 (Proposed P3 — Retained prior N2 + Q2.4 topop-abort rollback asymmetry) — `tx_lob_locator_clear()` rolls back moved BFILEs via in-place `es_rename_file()`, leaving files in the wrong directory under a new key

- **Pinned location**: `src/transaction/transaction_transient.cpp:398-411` (`lob_locator_put_meta`), `src/transaction/transaction_transient.cpp:598-611` (`tx_lob_locator_clear`); `src/storage/heap_file.c:18026-18030,18067-18089` (`heap_relocate_workspace_lob_values`); `src/storage/es_posix.c:216-256,861-893` (`es_rename_path`, `xes_posix_rename_file`).
- **Changed hunk**: Relocation in `heap_relocate_workspace_lob_values()` (PR `#8914`) interacts with pre-existing `tx_lob_locator_clear()` rollback rename.
- **Reachable preconditions**:
  - **Subcase REC-2a (retained N2)**: A `LOB_TRANSIENT_CREATED` handle (created before a savepoint via C API `db_create_fbo` / JDBC `createBlob` / CCI or host variable) is written to table A (moved to `<A_hfid>_<a>/ces_MMM/A.<K1>`), rolled back to the savepoint, and then reused to insert into table B via a client template (trigger/view).
  - **Subcase REC-2b (Q2.4 partial flush failure without rolling back to before `S0`)**: A dirty client workspace row with `b1` (`ces_100/t.<K1>`) is flushed in `xlocator_force()`, `b1` is moved to `<t_hfid>_1/ces_333/t.<K1_new>`, a second BFILE column or later object in the same flush fails, `xlocator_force()` aborts topop `L_top` (`L_top > S0`), and `locator_mflush_force()` re-caches the dirty row still holding `ces_100/t.<K1>`.
- **Violated invariant**:
  - Savepoint / topop rollback must restore a moved LOB file to its pre-move path (or ensure subsequent lookup/relocation still recognizes it as needing relocation into its final owner's column directory) and must not leave re-cached client rows pointing at an unlinked source path.
- **Source argument**:
  1. `es_move_file_with_prefix()` moves a file across directories *and* generates a new key `K1 != K0` via `es_get_unique_name()`. The RB-tree entry remains keyed by `K0`, while `entry->top->locator` holds `<A_hfid>_<a>/ces_MMM/A.<K1>` and `savept->locator` holds the old path (`ces_temp_NNN/ces_temp.<K0>` or `ces_NNN/t.<K0>`).
  2. On partial rollback (`tx_lob_locator_clear()`), line 605 calls `es_rename_file(entry->top->locator, meta_name, savept->locator)`. `es_rename_file()` treats its 3rd argument as an **output buffer** and only replaces the basename prefix inside `entry->top->locator`'s directory (`es_rename_path()`), leaving the file inside `<A_hfid>_<a>/ces_MMM/` under key `K1` and overwriting `savept->locator` with `"file:<A_hfid>_<a>/ces_MMM//<old_meta>.<K1>"` (note the double slash because `lob_locator_meta()` returns `strrchr(locator, '/')`, including `'/'`).
  3. **In REC-2a**: Reusing the handle for client-template table B causes `elo_copy()` to rename the file in place inside `<A_hfid>_<a>/ces_MMM/B.<K1>`. When B flushes, `heap_relocate_workspace_lob_values()` calls `lob_locator_find` with key `K1` -> gets `LOB_NOT_FOUND` (RB tree is keyed by `K0`) -> skips relocation. B commits pointing into A's column directory, and `DROP TABLE A` deletes B's committed BFILE.
  4. **In REC-2b**: After `xlocator_force()` topop abort (`L_top > S0`), `ces_100/t.<K1>` is gone on disk while the re-cached dirty workspace row still names `ces_100/t.<K1>`. A client `elo_read()` before re-flush hits `ER_ES_FILE_NOT_FOUND`, and a later successful flush retry copies from `real_locator` (`<t_hfid>_1/ces_333//t.<K1_new>`) into a second file `<t_hfid>_1/ces_444/t.<K1_new2>`, leaking the first file as an unreferenced orphan in `<t_hfid>_1/` at `COMMIT`. (Ordinary SQL statements with a statement savepoint `S_stmt <= S0` roll back and delete the file cleanly.)
- **How reviewed change introduces/exposes failure**: Prior `3afbd7d` review classified REC-2a (N2) as a new P3 gap in the PR's relocation invariant (not a regression vs base, which lost client LOBs at restart before `#9536`). REC-2b is exposed specifically by `heap_relocate_workspace_lob_values()` moving `L1_client` inside `xlocator_force()`'s topop.
- **Suggested runtime probe for coordinator** (REC-2a via C API/CCI or host var; REC-2b via 2-column BFILE table + `chmod 000` on col 2's target dir during C API flush):
  - For REC-2a: create BFILE handle `h` -> `SAVEPOINT sp1` -> `INSERT INTO a VALUES (1, h)` (server or client) -> `ROLLBACK TO SAVEPOINT sp1` -> `INSERT INTO b VALUES (1, h)` (table `b` has a trigger) -> `COMMIT` -> `DROP TABLE a` -> `SELECT BFILE_TO_BIT(b) FROM b` (predicted: `ER_ES_FILE_NOT_FOUND`).
- **Suggested fix direction**:
  - Either teach `tx_lob_locator_clear()` to move the file back to `savept->locator` (exact path, via `es_os_rename_file_abs` without overwriting `savept->locator` or mangling the meta with leading `'/'`), OR in `heap_relocate_workspace_lob_values()` also copy any `LOB_NOT_FOUND` locator that lies under another table/column directory inside `es_base_dir` (not `ces_NNN` and not `column_dir`) — wait: note the latter would require care not to re-copy unmodified rows' cross-table user data, whereas fixing `tx_lob_locator_clear()` to actually restore `savept->locator` fixes both REC-2a and REC-2b at the root!
- **Evidence level**: 3 (complete source path argument; execution missing).
- **Disproof attempts**: Checked whether normal SQL `INSERT`/`UPDATE` with triggers triggers REC-2b: disproved for single-statement failures because `insert_local()` (`UisP`) and `update_objs_for_list_file()` (`UusP`) roll back to a statement savepoint that cleans up the file; checked `loaddb` (`num_ignore_error > 0`): disproved because `loaddb` constructs `DB_ELO` via `elo_init_structure` without `lob_locator_add`. So REC-2 remains P3 (non-blocking).
- **Coordinator replay status**: Pending.

---

### REC-3 (Proposed P3 — Hardening notes on post-`3afbd7d` code)

- **REC-3a (`src/storage/heap_file.c:18055-18061`)**: `heap_relocate_workspace_lob_values()` tolerates a missing file for *any* `state == LOB_PERMANENT_CREATED` (logging `ER_NOTIFICATION_SEVERITY` `ER_ES_FILE_NOT_FOUND` and leaving the row pointing to the missing path). While intended for a rebound `LOB_TRANSIENT_DELETED` old missing file, it also silently tolerates a newly created same-txn client BFILE whose file disappeared between `elo_copy()` and flush, committing a row pointing to a nonexistent `ces_NNN/` file without error. (Distinguishing `bottom_state == LOB_TRANSIENT_DELETED` would tighten this to only truly pre-existing missing files.)
- **REC-3b (`src/storage/heap_file.c:18051-18079`)**: If an external absolute-path BFILE outside `es_base_dir` (`heap_lob_path_relative == NULL`, e.g., `loaddb` user data) is deleted before a savepoint and rebound after it (`top == LOB_PERMANENT_CREATED`, `bottom == LOB_TRANSIENT_DELETED`), `heap_relocate_workspace_lob_values()` does not skip `heap_lob_path_relative == NULL` and has `move_source = false`, so it copies the external file into the table's column directory — inconsistent with server-side `heap_lob_copy_to_column_dir()` (`heap_file.c:16675`) and `heap_object_relocate_lobs()` (`heap_file.c:28962`), both of which preserve paths outside `es_base_dir`.
- **REC-3c (`src/storage/heap_file.c:18067-18090`)**: When `heap_relocate_workspace_lob_values()` runs on a savepoint-rebound older-version `ces_NNN` file (Q2.1 Case 2), `heap_lob_copy_to_column_dir(..., true)` keeps the exact same locator string `L0`, yet line 18090 unconditionally sets `*relocated = true`, forcing an unnecessary record rebuild via `heap_prepare_record_keep_header()`. Comparing old vs new locator avoids the redundant rebuild.

---

## 7. Rejected Hypotheses (Cleared with Source Evidence)

1. **R1 — Client-template `SET b = b` on older-version `ces_NNN` accidentally moves the file into the column directory**: Disproved. Without a prior savepoint, `xtx_change_state_of_locator()` removes the entry so relocation skips it. Across a prior savepoint, `xtx_change_state_of_locator()` sees `lob_locator_bottom_state() == LOB_TRANSIENT_DELETED` (`transaction_transient.cpp:316`) and converts `LOB_PERMANENT_DELETED` to `LOB_TRANSIENT_DELETED`, so `elo_copy_with_prefix(..., true)` enters `case LOB_TRANSIENT_DELETED:` and keeps `ces_NNN` (`elo.c:471-489`).
2. **R2 — Q2.2 same-txn created BFILE lost after `SAVEPOINT` -> `UPDATE` + trigger archive -> `ROLLBACK TO SAVEPOINT` -> `COMMIT`**: Disproved for both `elo_create`-moved BFILEs (Shape A: E0 `K0` stays `LOB_PERMANENT_CREATED < S1`, E1 `K1` `LOB_TRANSIENT_DELETED >= S1` is forgotten) and `INSERT SELECT`-copied BFILEs (Shape B: `f2bf4cec1a` sets `reuse_deleted = false` for `LOB_PERMANENT_DELETED`, preventing move; rollback pops back to `LOB_PERMANENT_CREATED < S1`).
3. **R3 — Prior N1 (`LOB_TRANSIENT_DELETED` lost on partial rollback) still exposed**: Disproved. `CBRD-28725` (`#9105`, commit `6999c2b130`) is merged into base `60f8fbe6a6` and fixes `tx_lob_locator_clear()` + `tx_lob_locator_separate_sysop()`.
4. **R4 — Prior N3 (`AFTER UPDATE` archiving `old.b` into another table stays in old table's column dir)**: Disproved for normal readable files. Commits `083b5bc193`, `f2bf4cec1a`, `261a210ff7` force copy when archiving into another table (or another column on server) on both client (`elo_copy(..., false)`) and server (`heap_lob_copy_to_column_dir(..., false)`), including for older-version `ces_NNN` sources. (Only broken when `elo_file_is_missing()` hits a non-`ENOENT` error — reported as **REC-1**.)
5. **R5 — Self-archiving `old.b` into another row of the *same* table via `AFTER UPDATE` trigger corrupts savepoint rollback**: Disproved. `heap_lob_copy_to_column_dir()` sets `reuse_deleted = true` because `heap_lob_path_is_under(path, lob_path_prefix)` is true for the same table+column; both rows live under the same column directory, and `CBRD-28725`'s savepoint stack (`tx_lob_locator_separate_sysop()` + `bottom_state == LOB_TRANSIENT_DELETED`) preserves correct behavior on `COMMIT`, `ROLLBACK TO SAVEPOINT`, and full `ABORT`.
6. **R6 — `loaddb` with `num_ignore_error > 0` leaks relocated BFILEs on ignored unique violations**: Disproved. `src/loaddb/load_sa_loader.cpp` and `load_db_value_converter.cpp` construct `DB_ELO` via `elo_init_structure()` without calling `elo_create()`/`elo_copy()`, so `xtx_has_lob_locator()` is `false` and `heap_relocate_workspace_lob_values()` is never entered.
7. **R7 — `locator_resolve_internal_lob_dml_slots()` double-copies or deletes BFILEs on mixed BLOB+BFILE rows (`0422005b2f`)**: Disproved. `heap_attrinfo_read_dbvalues()` marks attributes `HEAP_READ_ATTRVALUE`, and `heap_relocate_workspace_lob_values()` marks relocated BFILEs `HEAP_WRITTEN_LOBFILE_ATTRVALUE`. Both `heap_attrinfo_set_uninitialized()` (`heap_file.c:15946`) and `heap_attrinfo_transform_variable_to_disk()` (`heap_file.c:18517`) act only on `HEAP_WRITTEN_ATTRVALUE`.
8. **R8 — `er_set(ER_NOTIFICATION_SEVERITY, ...)` for missing BFILE leaves a thread error or trips client statement failure tracking**: Disproved. `error_manager.c:1555-1560,1673-1683,2611` pushes/pops if an error exists, clears `crt_error`, and ignores `severity > ER_ERROR_SEVERITY` in `er_stmt_fail_note()`.
9. **R9 — `PROMOTE PARTITION` lacks statement savepoint protection on partial relocation failure**: Disproved. `execute_schema.c:1344` establishes `UNIQUE_PARTITION_SAVEPOINT_ALTER` before calling `do_alter_partitioning_pre()` -> `do_promote_partition_list()`.
10. **R10 — Partitioned table client-template `SET b = b` on same-txn BFILE (meta `"p"` -> `"p__p__p1"`) loses file on `ROLLBACK TO SAVEPOINT` on Linux**: Disproved on POSIX. `es_rename_file()` renames in the same directory `<root_hfid>_1/ces_NNN/`; on rollback `lob_locator_put_meta()` yields `"/p"` and `es_rename_file()` renames `p__p__p1.<K>` to `//p.<K>`, which POSIX normalizes back to `p.<K>`.
11. **R11 — Post-move `lob_locator_change_state()` failure in `elo_copy_with_prefix()` deletes the only copy**: Disproved. `elo_copy_with_prefix()` runs only in `SERVER_MODE`/`SA_MODE` (`es_move_file_with_prefix()` returns `ER_FAILED` in `CS_MODE`), so there is no RPC failure; `lob_locator_find()` already validated both `lob_locator_key != NULL` and `tdes != NULL`.

---

## 8. Unresolved Questions & Recommended Coordinator Runtime Probes

Because this specialist reviewer is strictly read-only and did not compile or run CUBRID, all findings and safety facts are at **Evidence Level 3**. Recommended coordinator probes on a head (`f1d8dd7a6c`) build:

1. **REC-1 probe (highest priority — validates proposed P2)**: Run the `chmod 000` `EACCES` probe from Section 6 (`REC-1`) on a non-root user in SA or CS mode; verify whether `UPDATE t SET b1 = NULL, b2 = b1` (with `BEFORE UPDATE` trigger) silently succeeds and loses `b2` after `ALTER TABLE t DROP COLUMN b1`, while the same SQL without the trigger fails with `ER_ES_GENERAL`.
2. **Q2.1 runtime confirmation**: Plant an older-version `ces_NNN/t.<key>` BFILE row, run `UPDATE t SET b = b` with a `BEFORE UPDATE` trigger (and also the savepoint-separated rebind variant if desired), inspect the stored locator and filesystem path, and verify `ROLLBACK TO SAVEPOINT`, `ROLLBACK`, and `COMMIT` all preserve `ces_NNN/t.<key>`.
3. **Q2.2 runtime confirmation**: Test both Shape A (`BIT_TO_BFILE(...)`) and Shape B (`INSERT INTO t SELECT 1, b FROM src`) -> `SAVEPOINT sp1` -> `UPDATE t` + `AFTER UPDATE` trigger archiving `old.b` into `arch` (both with and without trigger on `arch`) -> `ROLLBACK TO SAVEPOINT sp1` -> `COMMIT` -> verify `t.b` reads back cleanly and `DROP TABLE t` leaves no orphan files; also test without rollback -> `COMMIT` -> `DROP TABLE t` -> verify `arch.b` still reads back cleanly.
4. **Q2.3 missing-file confirmation**: Remove the underlying BFILE on disk (`rm` -> `ENOENT`), run `UPDATE t` + `AFTER UPDATE` trigger archiving `old.b` into `arch` (both server and client paths), verify statement succeeds and logs `ER_ES_FILE_NOT_FOUND` notification without breaking the transaction.

---

## 9. Coverage & Budget Accounting

- **Coverage**: `partial` — **source-complete** across all assigned files, all post-`3afbd7d` commits, `#9536`/`#9105` base interactions, and all 4 sub-questions of Shared Adversarial Challenge Q2; runtime probes not executed per read-only reviewer contract (delegated to coordinator).
- **Tool calls used**: 88 (target budget: ~120 max), including final `send_message` delivery to coordinator.
- **Worktree integrity**: `/home/vimkim/gh/cb/CBRD-27892` untouched (`git status --short` empty).
