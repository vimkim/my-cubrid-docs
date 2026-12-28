# Systems, Protocol & HA/DDL Specialist Review — CUBRID/cubrid#8914 (CBRD-27892)

## 1. Pinned Identity & Provenance

| Field | Value |
|---|---|
| Repository / PR | `CUBRID/cubrid#8914` (`CBRD-27892`) |
| Worktree (read-only) | `/home/vimkim/gh/cb/CBRD-27892` (verified 0 dirty entries) |
| Base / Merge-base SHA | `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7` |
| Head SHA | `f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1` |
| Patch file | `/home/vimkim/.local/state/cubrid-review-flow/drafts/cubrid-cubrid-pr-8914-f1d8dd7a6ccd/diff.patch` |
| Patch SHA256 | `ff88a820d53224bd05085d13446f4f9ec81c42fe28733177813c2bc30c9f65a5` |
| Evidence file | `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8914-f1d8dd7a6c/reviewer-systems/evidence/provenance-and-static.txt` |
| Diff size | 20 files changed, +1076 / -88 |
| Execution scope | Source & static verification only (no builds or DB execution per contract; coordinator handles runtime probes) |

## 2. Assigned & Inspected Paths

Assigned diff files (all read in full diff context and surrounding source):
- `src/base/xserver_interface.h`
- `src/communication/network.h`, `network_interface_cl.{c,h}`, `network_interface_sr.{cpp,h}`, `network_sr.c`, `src/communication/AGENTS.md`
- `src/query/execute_schema.c` (`do_promote_partition_list`, `do_promote_partition`)
- `src/storage/es_posix.{c,h}`
- `src/object/elo.{c,h}`, `src/compat/db_elo.c`, `src/object/object_template.c`

Additional supporting paths inspected to verify invariants, callers, HA/applier exclusion, allocator behavior, and build boundaries:
- `src/transaction/locator_cl.c` (`locator_lock`, `locator_fetch_instance`, `locator_cache_object_instance`, `locator_mflush_set_dirty`, `locator_mflush_force`, `locator_mflush`, `locator_internal_flush_instance`, `locator_flush_all_instances`, `locator_add_instance`, `locator_update_instance`, `locator_can_skip_fetch_from_server`)
- `src/transaction/locator_sr.c` (`locator_finalize_oos_record`, `locator_update_force`, `locator_resolve_internal_lob_dml_slots`, `xlocator_relocate_lobs`)
- `src/storage/heap_file.{c,h}`, `src/storage/es.c` (`es_get_file_size`)
- `src/object/work_space.c` (`ws_mop`, `ws_update_oid_and_class`, `ws_cache`, `ws_decache`, `ws_defer_free`)
- `src/object/quick_fit.c` (`db_ws_alloc`, `db_ws_free`), `src/object/object_accessor.c` (`obj_set`, `obj_alloc`, `obj_free_memory`), `src/object/authenticate_access_class.cpp` (`au_fetch_instance_force`, `fetch_instance`), `src/object/schema_manager.c` (`sm_flush_and_decache_objects*`), `src/object/trigger_manager.c` (`do_flush_before_trigger` call sites)
- `src/query/execute_statement.c` (`do_statement` replication suppression, `is_stmt_based_repl_type`)
- `src/transaction/log_impl.h` (`LOG_CHECK_LOG_APPLIER`), `src/transaction/boot.h` (`DB_CLIENT_TYPE_LOG_APPLIER`), `src/base/porting.c` (`os_rename_file`)
- `cubrid/CMakeLists.txt`, `cs/CMakeLists.txt`, `sa/CMakeLists.txt`

## 3. Shared Adversarial Challenge Q1 — Independent Analysis

Target: U1 fix (`42e028a283` + `301f72bd73`, `src/object/object_template.c:2646-2648`) and `src/transaction/locator_cl.c:4931-4945, 5254`.

### 3.1 Summary Verdict on Q1
- **Original U1 UAF (pointer changed after `ws_decache` + trigger re-fetch): FIXED** at source level (Level 3). When the re-fetched `object->object` is at a different address from `mobj`, `(mobj != NULL && object->object != mobj)` is true and `au_fetch_instance_force (object, &mobj, AU_FETCH_UPDATE, LC_FETCH_MVCC_VERSION)` runs, updating `mobj`, acquiring `X_LOCK`, and marking `ws_dirty`.
- **Two residual defects found in the Q1 mechanism (both Level 3, unproven at runtime):**
  1. **SYS-1 (proposed P2):** **ABA pointer reuse** on `db_ws_alloc` (`hl_lea_alloc`) bypasses `object->object != mobj` when `object` was flushed via **`LC_IS_FLUSH_INSERT`** (`locator_cl.c:4939-4943` resets `ws_set_lock (mop, NULL_LOCK)`). The trigger's `AU_FETCH_READ` re-fetches `object` into the exact same freed address `mobj` with `NULL_LOCK`. `obt_apply_assignments()` skips `au_fetch_instance_force(..., AU_FETCH_UPDATE, ...)`, writes to `mobj`, and marks `ws_dirty(object)` while `object->lock == NULL_LOCK`. A subsequent `AU_FETCH_UPDATE` / `db_put` on a default `REUSE_OID` class before flush calls `locator_lock(..., X_LOCK)`, forces `chn = NULL_CHN` (`locator_cl.c:718-726`), fetches the stale disk copy, and overwrites `object->object` via `ws_cache()`, **silently losing the uncommitted update**. (Even on `LC_FLUSH_UPDATE`, ABA leaves `object` clean during the assignment loop so a mid-loop error leaves partial mutations in a clean MOBJ.)
  2. **SYS-2 (proposed P2):** **`locator_mflush()` clears `ws_set_lock (mop, NULL_LOCK)` before `locator_mflush_force()` sends the copy area** (`locator_cl.c:4939-4943`). If `locator_force()` fails (e.g., unique/FK/check violation in the batch), `locator_mflush_force()` recovers the temp-OID object via `locator_cache(..., locator_mflush_set_dirty, NULL)` (`locator_cl.c:4340-4354`) **without restoring `X_LOCK`**. The recovered temp-OID MOP has `OID_ISTEMP(oid) == true` and `crt_lock == NULL_LOCK`, which fails `locator_can_skip_fetch_from_server()` (`locator_cl.c:7019`: `if (crt_lock != NULL_LOCK && (*lock == crt_lock || OID_ISTEMP (oid)))`). The next `db_get` or `db_put` sends the negative temp OID to the server via `locator_fetch()`, gets `ER_HEAP_UNKNOWN_OBJECT`, and `locator_lock()` (`locator_cl.c:834-838`) sets `WS_SET_DELETED(mop); ws_decache(mop);`, destroying the uncommitted workspace object.

### 3.2 Sub-checks in Q1 (Cleared at Source Level)
- **ABA on `LC_FLUSH_UPDATE` (no `LC_FLUSH_INSERT`, no `decache_upload`):** No UAF occurs under ABA because `object->object == mobj` means `mobj` is the live, freshly re-fetched MOBJ owned by `object->object` (same class and attribute offsets). `object->lock` remains `X_LOCK` (not cleared for `LC_FLUSH_UPDATE`), `object->pruning_type` is untouched by `ws_decache`, and `ws_dirty(object)` is called at `object_template.c:2777` on success. (Minor residual: if assignment #2 fails mid-loop after assignment #1 mutated `mobj`, `ws_dirty` is skipped because `au_fetch_instance_force` didn't pre-dirty it.)
- **Class update (`mobj == NULL`, commit `301f72bd73`):** `access_object()` (`object_template.c:2123-2127`) sets `*object = OBT_BASE_CLASSOBJ(template_ptr)` and `*objptr = NULL`. `cleaned` is false (`!template_ptr->is_class_update` at line 2631). With `mobj != NULL && object->object != mobj`, a class update no longer mis-triggers `au_fetch_instance_force(class_mop, ...)`. Safe (Level 3).
- **Nested templates (`a->obj != NULL`, `object_template.c:2761`):** `pin = ws_pin(object, 1)` executes at line 2671 **before** the assignment loop. While recursing into `obt_apply_assignments(a->obj, check_uniques, level + 1)`, `WS_ISPINNED(object)` is true, so `locator_mflush` sets `decache_lob = !WS_ISPINNED(mop) && ...` to `false`. An inner trigger flush therefore cannot decache the outer `object` or invalidate outer `mobj`/`mem`. Safe (Level 3). (The known stale-locator behavior for pinned instances remains prior note N6, P3.)
- **`locator_internal_flush_instance` retry (`locator_cl.c:5254`):** Guard `error_code == NO_ERROR && chn != CHN_UNKNOWN_ATCLIENT && inst_mop->object != NULL && chn == WS_CHN (inst_mop->object)`. When `locator_mflush` decaches `inst_mop`, `ws_decache` sets `inst_mop->object = NULL`. On `error_code == NO_ERROR`, `locator_mflush_force` never re-caches instances (`locator_cl.c:4319-4337` only fetches root-class MOPs, and `locator_cache` runs only on `error_code != NO_ERROR`). Thus `inst_mop->object` stays `NULL` and freed `inst` is never dereferenced. Safe (Level 3).

## 4. Candidate Findings

### Candidate SYS-1 (proposed P2): ABA pointer reuse in `obt_apply_assignments()` after `LC_FLUSH_INSERT` lock reset skips `AU_FETCH_UPDATE` and causes silent lost update on `REUSE_OID` tables

- **Stable local ID & proposed priority:** `SYS-1`, **P2**
- **Short failure statement:** Comparing `object->object != mobj` in `obt_apply_assignments()` is vulnerable to ABA pointer reuse in the workspace LEA heap (`db_ws_alloc` / `hl_lea_alloc`). When a dirty newly-inserted (`LC_FLUSH_INSERT`) BFILE/CFILE row is flushed and decached inside a `BEFORE UPDATE` trigger (which resets `mop->lock = NULL_LOCK`) and then re-fetched by the trigger via `obj.<attr>` (`AU_FETCH_READ`) into the same memory address `mobj`, `obt_apply_assignments()` skips `au_fetch_instance_force(..., AU_FETCH_UPDATE, ...)`, leaving the dirty instance with `NULL_LOCK`; a subsequent `AU_FETCH_UPDATE` / `db_put` on a `REUSE_OID` table (the CUBRID default) fetches the stale on-disk row and overwrites `object->object`, silently losing the update.
- **Pinned location & symbols:**
  - `src/object/object_template.c:2646-2648` (`obt_apply_assignments`, commits `42e028a283` + `301f72bd73`)
  - `src/transaction/locator_cl.c:4931-4945` (`locator_mflush`, commit `8df5bfe982`)
  - `src/transaction/locator_cl.c:717-727, 7019` (`locator_lock`, `locator_can_skip_fetch_from_server`)
  - `src/object/quick_fit.c:105-150, 236` (`db_ws_alloc` / `db_ws_free` -> `hl_lea_alloc`)
- **Reachable preconditions, configuration, actors, input:**
  - Any `REUSE_OID` table (`PRM_ID_TB_DEFAULT_REUSE_OID = yes`, default) with a `BFILE`/`CFILE` column and a `BEFORE UPDATE` trigger whose action references `obj.<attr>`.
  - Actor: C API client (`db_create` -> `db_put` -> `db_put`, without intermediate commit/flush; no unique/FK/function-key on the first `db_put` so `obt_apply_assignments` does not immediately flush at line 2912), in CS or SA mode at default READ COMMITTED.
- **Violated invariant:** A dirty instance modified by `obt_apply_assignments()` must hold `X_LOCK` (via `AU_FETCH_UPDATE`) in the workspace so subsequent `AU_FETCH_UPDATE` calls skip server refetch (`locator_can_skip_fetch_from_server`) instead of overwriting unflushed workspace changes.
- **Source argument:**
  1. `db_create(cls)` -> `locator_add_instance()` (`locator_cl.c:5874-5878`) caches `mop` with temp OID, `mop->object = P` (size `class_->object_size` from `ws_Heap_id` LEA heap), `mop->dirty = 1`, `mop->lock = X_LOCK`.
  2. First `db_put(mop, "x", &v10)` enters `obt_apply_assignments()`: `was_dirty == true` -> `cleaned = false`; `access_object()` returns `mobj = P`.
  3. `tr_before_object()` runs `do_flush_before_trigger()` -> `locator_all_flush()` -> `locator_mflush(mop)`: `OID_ISTEMP` -> `LC_FLUSH_INSERT`; `!WS_ISPINNED(mop)` and `locator_class_has_lobfile_attribute` -> `decache_lob = true`; `ws_decache(mop)` frees `P` to `ws_Heap_id` (`db_ws_free(P)`) and sets `decached = 1, object = NULL, dirty = 0`; `locator_cl.c:4943` executes `ws_set_lock(mop, NULL_LOCK)`; `locator_mflush_force()` inserts the row on server (no server lock) and calls `ws_update_oid_and_class` to set the permanent OID.
  4. The trigger evaluates `obj.<attr>` via `AU_FETCH_READ` -> `locator_fetch_instance(mop, DB_FETCH_READ, ...)` -> `locator_lock(mop, LC_INSTANCE, NULL_LOCK, ...)`. `tf_disk_to_mem` -> `obj_alloc` -> `db_ws_alloc(class_->object_size)` allocates from `ws_Heap_id` (LEA heap) and can reuse the just-freed exact-size chunk `P` (ABA). `ws_mop()` clears `decached = 0` (`work_space.c:717`); `ws_cache(P, mop, class_mop)` sets `mop->object = P`; `mop->lock` remains `NULL_LOCK`.
  5. Back in `obt_apply_assignments()` (`object_template.c:2646-2648`): `object->decached == 0`, `object->object == mobj` (`P == P`), `cleaned == false`. `au_fetch_instance_force(object, &mobj, AU_FETCH_UPDATE, LC_FETCH_MVCC_VERSION)` is skipped. `obt_apply_assignments()` writes `x = 10` to `P`, sets `ws_dirty(mop)` (`object_template.c:2777`), and returns with `mop->dirty == 1` and `mop->lock == NULL_LOCK`.
  6. Second `db_put(mop, "y", &v20)` calls `au_fetch_instance_force(mop, ..., AU_FETCH_UPDATE, ...)` -> `locator_lock(mop, LC_INSTANCE, X_LOCK, ...)`: `locator_can_skip_fetch_from_server` returns `false` because `crt_lock == NULL_LOCK`; for `REUSE_OID`, `locator_cl.c:718-726` forces `chn = NULL_CHN`; server returns the stale on-disk row (`x = NULL/0`); `locator_cache_object_instance` -> `ws_cache()` frees `mop->object` (`x = 10`) and replaces it with the stale copy. After `y = 20` and `COMMIT`, `x = 10` is lost.
- **How the reviewed change introduces/exposes it:** Base never decached or cleared `X_LOCK` on an ordinary flush of a BFILE/CFILE insert (`8df5bfe982`), and commit `42e028a283` relies on `object->object != mobj` to detect post-trigger decache+refetch instead of checking dirty/lock state.
- **User impact & fix direction:** Silent lost update on C API clients updating a newly inserted row of a `BFILE`/`CFILE` table with a `BEFORE UPDATE` trigger. Fix: change `object_template.c:2646-2648` to also re-fetch when `!WS_ISDIRTY (object) || ws_get_lock (object) < X_LOCK` (guarded by `mobj != NULL`, i.e., `object->decached || (mobj != NULL && (object->object != mobj || !WS_ISDIRTY (object) || ws_get_lock (object) < X_LOCK)) || (cleaned && !WS_IS_DELETED (object))`).
- **Evidence level & execution status:** **Level 3** (source-only; runtime reproduction not executed per reviewer contract; coordinator replay needed using a small C API test binary against head).
- **Disproof attempts:** Checked whether `obt_apply_assignments()` forces flush at line 2912 (only when uniques/FKs/function keys/force_flush/serializable conflict apply — not on plain non-indexed columns in C API `db_put`), whether `ws_decache` preserves `X_LOCK` (`locator_cl.c:4943` explicitly overrides it to `NULL_LOCK` for `LC_IS_FLUSH_INSERT`), and whether `locator_cache_object_instance` preserves dirty MOBJs (no, `ws_cache` unconditionally calls `obj_free_memory` on `mop->object` at `work_space.c:2747`).

---

### Candidate SYS-2 (proposed P2): `locator_mflush()` resets `ws_set_lock(mop, NULL_LOCK)` before `locator_force()`; on flush failure, recovered temp-OID MOP sends temp OID to server and is destroyed

- **Stable local ID & proposed priority:** `SYS-2`, **P2**
- **Short failure statement:** `locator_mflush()` clears `ws_set_lock(mop, NULL_LOCK)` for `decache_lob && LC_IS_FLUSH_INSERT(operation)` before `locator_mflush_force()` sends the flush to the server. If `locator_force()` fails, `locator_mflush_force()` re-caches the still-temporary-OID MOP via `locator_cache(..., locator_mflush_set_dirty, NULL)` without restoring `X_LOCK`, violating `locator_can_skip_fetch_from_server()`'s assumption that temp-OID MOPs hold `X_LOCK`. Any subsequent read or write on that MOP sends a temporary OID to the server (`ER_HEAP_UNKNOWN_OBJECT`) and marks the MOP deleted.
- **Pinned location & symbols:**
  - `src/transaction/locator_cl.c:4936-4945` (`locator_mflush`, commit `8df5bfe982`)
  - `src/transaction/locator_cl.c:4260-4274, 4340-4354` (`locator_mflush_force`)
  - `src/transaction/locator_cl.c:4096-4107` (`locator_mflush_set_dirty`)
  - `src/transaction/locator_cl.c:7018-7023` (`locator_can_skip_fetch_from_server`), `locator_cl.c:834-838` (`locator_lock`)
- **Reachable preconditions, configuration, actors, input:**
  - Any table with a `BFILE`/`CFILE` column (plus a unique/check/FK constraint or another dirty object in the same flush batch that causes `locator_force()` to fail).
  - Actor: C API client creating an instance (`db_create` + `db_put`), attempting a flush (`locator_all_flush` / `db_commit_transaction` / `do_flush_before_trigger`) that fails without aborting the transaction or rolling back past `db_create`, then accessing the MOP via `db_get` or `db_put` to inspect or fix it.
- **Violated invariant:** Every live temporary-OID MOP (`OID_ISTEMP(ws_oid(mop))`) in the workspace holds `X_LOCK` (established by `locator_add_instance()`, `locator_cl.c:5878`) so `locator_can_skip_fetch_from_server()` (`locator_cl.c:7019`: `if (crt_lock != NULL_LOCK && (*lock == crt_lock || OID_ISTEMP (oid)))`) never sends a temporary OID to the server.
- **Source argument:**
  1. `locator_add_instance()` sets `OID_ISTEMP`, `ws_dirty(mop)`, and `ws_set_lock(mop, X_LOCK)`.
  2. `locator_mflush()` packs `mop` into `mflush->copy_area`, calls `ws_decache(mop)`, and unconditionally calls `ws_set_lock(mop, NULL_LOCK)` (`locator_cl.c:4939-4943`) **before** `locator_mflush_force()` runs `locator_force()`.
  3. `locator_force()` returns an error (e.g., `ER_BTREE_UNIQUE_FAILED`, `ER_FK_REF_VIOLATED`, lock timeout, or failure on another object in the batch).
  4. In `locator_mflush_force()`: line 4265 restores `obj->oid` in `copy_area` to `ws_oid(mop)` (still temp OID) because `error_code != NO_ERROR`; line 4352 calls `locator_cache(mflush->copy_area, NULL, NULL, locator_mflush_set_dirty, NULL)`, which re-caches `mop->object` and marks `mop` dirty, **never restoring `ws_set_lock(mop, X_LOCK)`**.
  5. Subsequent `db_get(mop, ...)` or `db_put(mop, ...)` enters `locator_lock()` -> `locator_can_skip_fetch_from_server()`: `crt_lock == NULL_LOCK`, so line 7019 (`crt_lock != NULL_LOCK && ...`) is false; for read (`*lock == NULL_LOCK`), `ws_is_mop_fetched_with_current_snapshot(mop)` is also false.
  6. `locator_lock()` calls `locator_fetch(temp_oid, ...)` with a negative temp OID. Server returns `ER_HEAP_UNKNOWN_OBJECT`; `locator_lock()` (`locator_cl.c:834-838`) sets `WS_SET_DELETED(mop); ws_decache(mop);`, permanently destroying the uncommitted workspace object.
- **How the reviewed change introduces/exposes it:** Base already had this flaw for `decache_upload` (CBRD-26929 internal BLOB/CLOB upload tokens); this PR extends the same premature `ws_set_lock(mop, NULL_LOCK)` to every `BFILE`/`CFILE` insert (`decache_lob && LC_IS_FLUSH_INSERT(operation)`), breaking recovery of failed flushes on `BFILE`/`CFILE` tables where base preserved `X_LOCK`.
- **User impact & fix direction:** C API applications (or multi-object flushes) that catch a flush/commit error and inspect or repair the failed `BFILE`/`CFILE` insert object get spurious `ER_HEAP_UNKNOWN_OBJECT` and lose the object. Fix: either restore `if (OID_ISTEMP (ws_oid (mop))) ws_set_lock (mop, X_LOCK);` inside `locator_mflush_set_dirty()`, or defer `ws_set_lock (mop, NULL_LOCK)` to `locator_mflush_force()` right after `ws_update_oid_and_class()` succeeds (when `mop->object == NULL`).
- **Evidence level & execution status:** **Level 3** (source-only; coordinator replay needed).
- **Disproof attempts:** Verified `locator_cache_object_instance` (`locator_cl.c:3482-3520`) does not call `ws_set_lock` for `LC_FETCH`, and `locator_mflush_set_dirty` (`locator_cl.c:4096-4107`) only calls `ws_dirty_keep_trigger_involved`. Verified normal non-LOB inserts do not call `ws_set_lock(mop, NULL_LOCK)` in `locator_mflush`, so they survive `locator_mflush_force` failure intact.

---

## 5. Verification of Additional Checks & Prior Findings (N5, N9, N10)

### 5.1 Protocol & Merge Check (`network.h`, `network_sr.c`, `network_interface_cl.{c,h}`, `network_interface_sr.{cpp,h}`, `xserver_interface.h`)
- `network.h:343-346`: After merging develop (`NET_SERVER_INTERNAL_LOB_READ`), `NET_SERVER_LC_RELOCATE_LOBS` is cleanly appended at the very end of `NET_SERVER_REQUEST_LIST`, preserving all existing wire ordinals and `NET_SERVER_PING_WITH_HANDSHAKE = 999`. `NET_SERVER_REQUEST_ITEM` expands identically in `network.h` and `network_common.cpp`.
- `network_sr.c:295-297`: Registered with `action_attribute = (CHECK_DB_MODIFICATION | IN_TRANSACTION)` and `processing_function = slocator_relocate_lobs`, matching sibling `NET_SERVER_LC_UPGRADE_INSTANCES_DOMAIN`.
- `network_interface_cl.c:11786-11823`: Both `CS_MODE` and `SA_MODE` branches are present and match `locator_upgrade_instances_domain`. Build files confirm `locator_sr.c`, `heap_file.c`, and `transaction_transient.cpp` build into both `cubrid/` (`libcubrid`) and `sa/` (`libcubridsa`).
  - Minor P3 nit: On `class_oid == NULL || OID_ISNULL(class_oid)`, CS_MODE returns `ER_QPROC_INVALID_PARAMETER` without `er_set`, while SA_MODE calls `xlocator_relocate_lobs` which calls `er_set` and returns `ER_UNEXPECTED`. Unreachable from `do_promote_partition_list` (`ws_oid(subclass)` is valid) and identical to `locator_upgrade_instances_domain`.
- `network_interface_sr.cpp:10875-10892`: Unpacks `OID`, invokes `xlocator_relocate_lobs`, calls `return_error_to_client` on `error != NO_ERROR`, packs `error`, sends reply. Matches `slocator_upgrade_instances_domain`.
- **Prior N5 (P3 hardening):** `xlocator_relocate_lobs()` still does not validate that `class_oid` is not a partition (only checks `class_oid == NULL || OID_ISNULL(class_oid)`). Unchanged, non-blocking (same as `xlocator_upgrade_instances_domain`).

### 5.2 `src/storage/es_posix.{c,h}` & Prior N9
- `es_os_move_file_noreplace_abs` (`es_posix.c:953-991`):
  - `#if defined (SA_MODE) || defined (SERVER_MODE)` wraps both the prototype (line 68) and definition (line 953), so `cs/` builds without unused-static warnings.
  - `#if defined (WINDOWS)` delegates cleanly to `es_os_rename_file_abs (src, dst)` with no unused locals.
  - POSIX path uses `link (abs_src_path, abs_dst_path)` + `unlink (abs_src_path)`:
    - Fallback list now includes `ENOSYS` (added in `f2bf4cec1a`, addressing prior N9's `ENOSYS` point): `EPERM || ENOTSUP || EOPNOTSUPP || ENOSYS || EMLINK` -> `os_rename_file (abs_src_path, abs_dst_path)`. (Note: on Linux with `fs.protected_hardlinks=1`, `link()` returns `EPERM`, not `EACCES`, so `EACCES` omission is safe.)
    - `errno` preservation: on `link()` failure with `EEXIST`, returns `-1` directly with `errno == EEXIST` intact -> `xes_posix_move_file_with_prefix` retries with a new `es_get_unique_name`. On `unlink(abs_src_path)` failure, saves `save_errno = errno`, unlinks `abs_dst_path` (preserving the original `abs_src_path`), restores `errno = save_errno`, returns `-1`.
  - `PATH_MAX` truncation in `es_make_abs_path` (`es_posix.c:320-329`): `es_make_abs_path` returns `snprintf`'s result without checking `>= PATH_MAX`, so `es_os_move_file_noreplace_abs` (`> 0`) inherits the pre-existing pattern of `es_os_rename_file_abs` and `es_abs_open` (P3 pre-existing nit; `es_make_dirs_with_prefix` already bounds directory paths to `< PATH_MAX`, though a ~4000-byte `es_base_dir` + long filename could still truncate).
  - Unbounded `EEXIST` retry loop in `xes_posix_move_file_with_prefix` (`es_posix.c:908-935`): matches pre-existing `xes_posix_copy_file_with_prefix` (`es_posix.c:774-812`); `es_get_unique_name` uses monotonic `es_get_unique_num()` + random suffix.
- **Prior N9 status:** `ENOSYS` fixed in `f2bf4cec1a`. Remaining N9 items (`HFID hfid` uninitialized before `if (!hfid_read)` in `heap_file.c:17999`, unbounded `EEXIST` retry) remain harmless P3 nits.

### 5.3 `src/object/elo.{c,h}` & `src/compat/db_elo.c` (Commits `952dbf4de9`, `f2bf4cec1a`, `083b5bc193`)
- All callers of `elo_copy` and `elo_copy_with_prefix` updated across `src/` (`db_elo.c` preserves external API by passing `true`; `object_template.c:2755` passes `is_same_lob`; `heap_file.c:16680` passes `reuse_deleted`); zero callers in `unit_tests/`.
- `elo_copy()` (`elo.c:338-352`):
  - `952dbf4de9` fixes missing `ret = er_errid ()` when `db_private_strdup (NULL, out_uri)` fails in `LOB_PERMANENT_CREATED` / `LOB_NOT_FOUND` (previously returned `NO_ERROR` with uninitialized `*dest`).
  - `f2bf4cec1a` adds `es_delete_file (out_uri)` when `lob_locator_add` fails, preventing an orphaned copied file.
  - Note (pre-existing, untouched by PR): line 265 in `!ELO_NEEDS_TRANSACTION` (`ES_LOCAL`) still omits `ret = er_errid ()` on `db_private_strdup` failure.
- `elo_copy_with_prefix()` (`elo.c:445-467`):
  - Pre-allocates `locator = (char *) db_private_alloc (NULL, sizeof (ES_URI))` before `es_move_file_with_prefix`, then copies via `strlcpy (locator, out_uri, sizeof (ES_URI))`. Allocator pairing with `elo_free_structure` (`db_private_free_and_init (NULL, elo->locator)`) is exact; no leaks or double frees on any error path (`error_return` uses `db_private_free_and_init`).
  - Note (P3, pre-existing line 464 exposed on move error): if `lob_locator_change_state` fails *after* `es_move_file_with_prefix` moved the file (e.g., OOM in `xtx_change_state_of_locator`), pre-existing line 464 calls `es_delete_file (out_uri)`, deleting the only copy of the file (while `heap_relocate_workspace_lob_values:18081` restores `LOB_PERMANENT_CREATED` pointing to the unlinked source). Only reachable on OOM inside `xtx_change_state_of_locator`.
- `elo_file_is_missing()` (`elo.c:211-221`):
  - Properly pairs `er_stack_push ()` and `er_stack_pop ()`, avoiding error-stack pollution.
  - Minor P3 note: `es_get_file_size (elo->locator) < 0` cannot distinguish `ENOENT`/`ENOTDIR` from `EACCES`/`EIO`/RPC error (unlike server-side `heap_lob_file_is_missing` which checks `errno == ENOENT || errno == ENOTDIR`). On `EACCES`, a trigger archiving `old.b` to another table takes `LOB_TRANSIENT_DELETED` on the client and then fails properly on the server with `EACCES` during relocation (unless copying back into the same table's directory). On RPC error, the immediately following `lob_locator_change_state` propagates the failure.
- `object_template.c:2721-2756`: `is_same_lob` null-checks `a->variable`, `new_elo`, `new_elo->locator`, and `elo->locator` before `strcmp`, cleanly closing prior note N3 for client template updates/triggers.

### 5.4 `src/query/execute_schema.c` (`do_promote_partition_list`) & HA / Log Applier Consistency
- `do_promote_partition_list` (`execute_schema.c:8378-8411`):
  - Computes `has_lob` with `TP_IS_LOBFILE_TYPE (TP_DOMAIN_TYPE (att->domain))` **before** `do_promote_partition (smsubclass)` (essential because `dbt_finish_class` frees/replaces `smsubclass`).
  - Calls `sm_flush_and_decache_objects (subclass, true)` before `locator_relocate_lobs (ws_oid (subclass))`: verified `sm_flush_and_decache_objects_internal` (`schema_manager.c:6638-6675`) calls `locator_flush_class (subclass)` first (flushing the promoted class metadata ahead of dirty instances), then `locator_flush_all_instances (subclass, true)` which visits `ws_map_class` (both dirty and clean instances) and decaches them all.
- **HA / Log Applier exclusion consistency across all 20 files:**
  - Client `object_template.c:2714`: `db_get_client_type () != DB_CLIENT_TYPE_LOG_APPLIER` (pre-existing).
  - Client `locator_cl.c:4616` (`locator_class_has_lobfile_attribute`): `db_get_client_type () == DB_CLIENT_TYPE_LOG_APPLIER` -> `return false`.
  - Client `execute_schema.c:8394` (`do_promote_partition_list`): `db_get_client_type () != DB_CLIENT_TYPE_LOG_APPLIER`.
  - Server `locator_sr.c:7244` (`locator_finalize_oos_record`): `from_workspace && !LOG_CHECK_LOG_APPLIER (thread_p)`.
  - Server `locator_sr.c:9893` (`locator_resolve_internal_lob_dml_slots`): `from_client && !LOG_CHECK_LOG_APPLIER (thread_p)`.
  - Server `locator_sr.c:17164` (`xlocator_relocate_lobs`): sets `thread_p->no_supplemental_log = true` and restores `save_no_supplemental_log` on all exits; `do_statement()` (`execute_statement.c:532, 3800-3813`) suppresses transaction data replication during `PT_ALTER` (`is_stmt_based_repl_type` returns `true` for all DDL), so row rewrites during PROMOTE are not data-replicated and only the DDL statement replicates.
  - All 6 client/server exclusion points are consistent (verified `LOG_CHECK_LOG_APPLIER` in `log_impl.h:210` checks `DB_CLIENT_TYPE_LOG_APPLIER`, the sole log-applier client type in `boot.h`).
- **Prior N10 status:** Unchanged (pre-existing in kind, now documented in `locator_sr.c:17094-17096`): on a shared `lob-base-path` HA deployment, slave rows keep old locators because the applier skips relocation, so a replicated `DROP TABLE` of the old partitioned table removes files slave rows still reference. Non-blocking.

### 5.5 GNU Indent & C++ Exception Boundaries
- `git diff --check 60f8fbe6..f1d8dd7a` exits 0 (no whitespace errors).
- All C++-specific syntax (`nullptr`) added to `.c` files (`heap_file.c:17792, 18116, 18129`, `locator_sr.c:7246`) lies inside existing `/* *INDENT-OFF* */` ... `/* *INDENT-ON* */` blocks.
- No new throwing STL operations (`std::*`, `new`) were added in any of the 20 files; `heap_pending_record` is pre-existing and passed by pointer.

## 6. Safety Facts & Effects Outside the Diff

| Effect | Safety Fact | Source Paths | Evidence Level |
|---|---|---|---|
| Wire protocol compatibility | `NET_SERVER_LC_RELOCATE_LOBS` is appended at the end of `NET_SERVER_REQUEST_LIST` after `NET_SERVER_INTERNAL_LOB_READ`; no ordinals shift; `NET_SERVER_PING_WITH_HANDSHAKE = 999` intact; `CHECK_DB_MODIFICATION \| IN_TRANSACTION` set | `network.h:343-358`, `network_sr.c:295-297`, `network_common.cpp:31-33` | 3 |
| CS/SA/Server build parity | `locator_relocate_lobs` has both `CS_MODE` and `SA_MODE` branches; `xlocator_relocate_lobs` & `heap_*relocate*` compile into both `cubrid/` and `sa/`; `es_os_move_file_noreplace_abs` is guarded by `SA_MODE \|\| SERVER_MODE` | `network_interface_cl.c:11786-11823`, `es_posix.c:56-68, 953`, `{cubrid,cs,sa}/CMakeLists.txt` | 2-3 (unbuilt) |
| Non-replacing POSIX move | `link()` fails with `EEXIST` without replacing dst; `unlink(src)` failure removes `dst` and preserves `errno`; unsupported-hardlink errnos (`EPERM/ENOTSUP/EOPNOTSUPP/ENOSYS/EMLINK`) fall back to `os_rename_file` | `es_posix.c:908-991`, `porting.c:1297-1315` | 3 |
| `elo_copy*` memory & file ownership | `elo_copy` sets `ret = er_errid()` on strdup OOM and deletes `out_uri` on `lob_locator_add` failure; `elo_copy_with_prefix` allocates `sizeof(ES_URI)` before move with matching `db_private_free_and_init` | `elo.c:211-221, 338-352, 445-542` | 3 |
| PROMOTE flush & decache ordering | `sm_flush_and_decache_objects(subclass, true)` flushes promoted class metadata first, then flushes/decaches all instances (clean & dirty) before `locator_relocate_lobs` runs; `has_lob` is read before `do_promote_partition` replaces `smsubclass` | `execute_schema.c:8378-8411`, `schema_manager.c:6638-6675`, `locator_cl.c:5416-5438` | 3 |
| HA / Log Applier exclusion | Applier is excluded symmetrically on client (`DB_CLIENT_TYPE_LOG_APPLIER`) and server (`LOG_CHECK_LOG_APPLIER`); PROMOTE row updates run with `no_supplemental_log = true` and `do_statement` replication suppression | `locator_cl.c:4616`, `execute_schema.c:8394`, `locator_sr.c:7244, 9893, 17164`, `execute_statement.c:532, 3813` | 3 |
| U1 fix on non-ABA / class / nested / retry paths | Non-ABA re-fetch triggers `object->object != mobj`; class updates guard with `mobj != NULL`; nested templates keep outer pinned; `locator_internal_flush_instance` checks `inst_mop->object != NULL` | `object_template.c:2646-2671, 2761`, `locator_cl.c:4932, 5254` | 3 |
| **Unproven safety fact (SYS-1 / SYS-2)** | **`obt_apply_assignments()` does not guard against ABA pointer reuse after `LC_FLUSH_INSERT` lock reset, and `locator_mflush()` clears `X_LOCK` on temp-OID MOPs before `locator_force()` succeeds** | `object_template.c:2646-2648`, `locator_cl.c:4939-4943, 4340-4354, 7019` | **Unproven (Level 3 candidate defects)** |

## 7. Rejected Hypotheses

1. **Nested template UAF via outer `mobj` decache during `obt_apply_assignments(a->obj, ..., level + 1)`:** Rejected — `pin = ws_pin(object, 1)` runs at `object_template.c:2671` before the assignment loop, so `WS_ISPINNED(object)` is true during recursion and `locator_mflush` sets `decache_lob = false`.
2. **Dangling `smsubclass` pointer in `do_promote_partition_list`:** Rejected — `has_lob` is computed at `execute_schema.c:8378-8386` before `do_promote_partition(smsubclass)` calls `dbt_finish_class`, and `smsubclass` is not dereferenced afterwards.
3. **Clean cached instances of a promoted partition keeping stale locators after PROMOTE:** Rejected — `sm_flush_and_decache_objects(subclass, true)` calls `locator_flush_all_instances(subclass, true)`, which traverses `ws_map_class` (all instances, not just dirty) and calls `ws_decache` on every one (`locator_cl.c:5425`, `4938`).
4. **UAF in `locator_internal_flush_instance` retry when `decache_lob` decaches `inst_mop`:** Rejected — on `error_code == NO_ERROR`, `locator_mflush_force` never re-caches instance MOPs, so `inst_mop->object` remains `NULL` and line 5254 short-circuits before `WS_CHN(inst_mop->object)`.
5. **UAF on ABA pointer reuse for `LC_FLUSH_UPDATE` in `obt_apply_assignments()`:** Rejected as UAF — if `object->object == mobj`, `mobj` points to the live, newly re-fetched MOBJ owned by `object->object` (no freed memory access; only the `LC_FLUSH_INSERT` `NULL_LOCK` issue in SYS-1 and minor mid-loop error cleanliness issue occur).
6. **Linux `fs.protected_hardlinks=1` returning `EACCES` and bypassing `es_os_move_file_noreplace_abs` fallback:** Rejected — Linux `link(2)` returns `EPERM` for `fs.protected_hardlinks`, which is already in the fallback list (`es_posix.c:974`).
7. **CS build break from `es_os_move_file_noreplace_abs` static prototype:** Rejected — line 68 is inside `#if defined (SA_MODE) || defined (SERVER_MODE)` (`es_posix.c:56-68`).
8. **GNU indent breakage from C++ `nullptr` in `.c` files:** Rejected — all added `nullptr` tokens in `heap_file.c` and `locator_sr.c` are inside existing `/* *INDENT-OFF* */` ... `/* *INDENT-ON* */` blocks.

## 8. Unresolved Questions & Coordinator Replay Plan

Because this specialist reviewer did not compile or execute head:
1. **Replay SYS-1 (C API probe on head):**
   - Schema: `CREATE TABLE t (id INT, x INT, y INT, b BFILE); CREATE TRIGGER tr_bu BEFORE UPDATE ON t EXECUTE PRINT 'hit';` (replace PRINT with an expression action referencing `obj.id`, e.g., `UPDATE t_log SET v = obj.id`).
   - C API sequence in one transaction: `op = db_create(t); db_put(op, "x", 10); db_put(op, "y", 20); db_commit_transaction();`
   - Under `gdb`: verify at `object_template.c:2646` during `db_put(op, "x", 10)` whether `object->object == mobj` (ABA from `ws_Heap_id`), `object->decached == 0`, and `ws_get_lock(object) == NULL_LOCK`; then verify after `db_put(op, "y", 20)` + commit whether `x` is `NULL` (lost update) instead of `10`.
2. **Replay SYS-2 (C API probe on head):**
   - Schema: `CREATE TABLE t (id INT UNIQUE, b BFILE); INSERT INTO t (id) VALUES (1); COMMIT;`
   - C API sequence: `op = db_create(t); db_put(op, "id", 1);` -> trigger a flush (`locator_all_flush()` or `db_commit_transaction()`) which fails with unique violation -> call `db_get(op, "id", &v)` or `db_put(op, "id", 2)`.
   - Expected (base / non-LOB): `db_put(op, "id", 2)` succeeds and fixes the object.
   - Predicted (head): `locator_can_skip_fetch_from_server` returns `false` because `op->lock == NULL_LOCK`; `locator_lock` sends temp OID to server, fails with `ER_HEAP_UNKNOWN_OBJECT`, and marks `op` deleted.
3. **Replay original U1 probe from prior report (`3afbd7d`) on head** to confirm non-ABA U1 is resolved in SQL (`UPDATE tu SET x = x + 10` returns `(1,10,0),(2,10,1)` with zero valgrind errors).

## 9. Coverage & Budget

- **Source coverage:** `complete` across all assigned files, Q1 challenge, protocol/merge checks, `es_posix.c`, `elo.c`, `execute_schema.c`, prior findings N5/N9/N10, HA/applier exclusion across all 20 files, GNU indent, and C++ exception boundaries.
- **Execution coverage:** `partial` (static/provenance checks run; compilation and runtime probes deferred to coordinator per contract).
- **Tool-call budget:** ~91 tool calls used (within ~120 target budget).
