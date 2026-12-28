# Concurrency & Workspace Specialist Review — CUBRID/cubrid#8914 (CBRD-27892)

## 1. Pinned Identity & Coverage

| Field | Value |
|---|---|
| Repository / PR | `CUBRID/cubrid#8914` (CBRD-27892) |
| Worktree (strictly read-only) | `/home/vimkim/gh/cb/CBRD-27892` (`git status --short` clean) |
| Verified `HEAD` SHA | `f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1` |
| Verified base / merge-base SHA | `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7` |
| Prior reviewed head SHA | `3afbd7dbb4caca8eb44755a009ca82c2d128ca32` |
| Total PR diff (`60f8fbe6a6..f1d8dd7a6c`) | 20 files changed, +1076 / -88 |
| Assigned scope diff | `src/object/object_template.c` (+12/-2), `src/transaction/locator_cl.c` (+46/-3) |
| Evidence directory | `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8914-f1d8dd7a6c/reviewer-concurrency/evidence/` |
| Coverage | `complete` (source-only; runtime build/replay owned by coordinator) |
| Tool calls used | 133 (bounded; no subagents spawned, no builds/DBs started) |

Provenance: [`evidence/snapshot-identity.txt`](/home/vimkim/.local/state/cubrid-code-review/runs/pr-8914-f1d8dd7a6c/reviewer-concurrency/evidence/snapshot-identity.txt).

## 2. Assigned and Inspected Paths

Assigned changed files:
- `src/object/object_template.c`
- `src/transaction/locator_cl.c`

Cross-boundary files inspected to verify workspace, locking, trigger, allocator, and server-side contracts:
- `src/object/work_space.c`, `src/object/work_space.h` (`ws_mop`, `ws_decache`, `ws_cache`, `ws_clean`, `ws_dirty`, `ws_pin`, `ws_set_lock`, `ws_update_oid_and_class`, `ws_mark_deleted`, `ws_abort_mops`, `ws_decache_allxlockmops_but_norealclasses`, `ws_defer_free`)
- `src/object/authenticate_access_class.cpp`, `src/object/authenticate.h` (`au_fetch_instance`, `au_fetch_instance_force`, `fetch_instance`)
- `src/object/object_accessor.c` (`obj_alloc`, `obj_free_memory`, `obj_assign_value`, `obj_set_att`, `obj_get_att`, `obj_get_value`, `obj_copy`, `obj_delete`)
- `src/object/trigger_manager.c` (`eval_condition`, `eval_action`, `tr_before_object`, `tr_after_object`, `its_deleted`)
- `src/object/quick_fit.c`, `src/heaplayers/lea_heap.c`, `src/heaplayers/malloc_2_8_3.c` (`db_ws_alloc`/`db_ws_free` -> `hl_lea_alloc`/`hl_lea_free` -> dlmalloc `mspace` / `malloc`)
- `src/object/elo.c` (`elo_copy`, `elo_copy_with_prefix`, `elo_read`, `elo_size`)
- `src/parser/compile.c` (`pt_set_trigger_obj_post`, `pt_exec_trigger_stmt`)
- `src/query/execute_statement.c` (`do_flush_before_trigger`, `do_update`, `update_real_class`, `update_objs_for_list_file`, `update_object_tuple`, `do_set_pruning_type`, `do_delete`, `delete_real_class`)
- `src/query/execute_schema.c` (`do_promote_partition_list`)
- `src/query/scan_manager.c` (scan locking for `S_UPDATE`)
- `src/transaction/locator_cl.h`, `src/transaction/lock_table.h`, `src/storage/oid.h`
- `src/transaction/locator_sr.c` (`xlocator_fetch`, `locator_fetch_object`, `locator_insert_force`, `locator_move_record`, `locator_update_force`, `locator_delete_force_for_moving`, `locator_force_for_multi_update`, `xlocator_force`, `xlocator_relocate_lobs`, `xlocator_assign_oid`)
- `src/transaction/transaction_cl.c` (`tran_commit`, `tran_savepoint_internal`, `tran_abort_upto_system_savepoint`)
- `src/transaction/transaction_transient.cpp` (`xtx_change_state_of_locator`, `tx_lob_locator_clear`)
- `src/communication/network_interface_cl.c`, `src/communication/network_interface_sr.cpp` (`locator_fetch`, `slocator_fetch`)
- `src/storage/heap_file.c`, `src/storage/es_posix.c` (`heap_relocate_workspace_lob_values`, `heap_attrinfo_set_uninitialized`, `xes_posix_rename_file`)

## 3. Verification of Prior Findings (U1, N6, N7) and Delta Commits Since `3afbd7dbb4`

First-parent commits since `3afbd7dbb4` affecting our boundary:
- `42e028a283` + `301f72bd73`: U1 fix in `obt_apply_assignments()` (`src/object/object_template.c:2644-2648`).
- `0422005b2f`: Updated `locator_class_has_lobfile_attribute()` (aligned with CBRD-26929 internal LOB merge: `TP_IS_LOB_TYPE` -> `TP_IS_LOBFILE_TYPE` for `BFILE`/`CFILE`, and `locator_resolve_internal_lob_dml_slots()` now also calls `heap_relocate_workspace_lob_values()`).
- `083b5bc193` + `f2bf4cec1a` + `952dbf4de9` + `4288056c4e` + `261a210ff7`: `is_same_lob` calculation in `obt_apply_assignments()` (`src/object/object_template.c:2721-2755`) and `reuse_deleted` parameter to `elo_copy()`.

Status of prior concurrency/workspace findings:
- **U1 (Use-after-free / lost update in `obt_apply_assignments()`)**: **UAF and lost-update defect CLOSED** by `42e028a283` + `301f72bd73` (even under ABA pointer reuse, `object->object == mobj` guarantees `mobj` points to the live re-cached `MOBJ` of `object`, not freed memory). However, ABA pointer reuse **still skips `au_fetch_instance_force(..., AU_FETCH_UPDATE)`**, leaving `object->dirty == 0` and `object->lock == NULL_LOCK` entering the assignment loop — tracked as **CF-3 (P3)** and detailed in Section 4.
- **N6 (Pinned nested-template outer object keeps stale pre-relocation locator until next flush)**: **Still present (P3, unchanged)**. `locator_cl.c:4932` still gates `decache_lob` on `!WS_ISPINNED(mop)`. Confirmed `elo_read()` (`src/object/elo.c:658`) and `elo_size()` (`src/object/elo.c:629`) call `es_read_file()` / `es_get_file_size()` directly on `elo->locator` without consulting `lob_locator_find()`, so a client `elo_read` on a pinned outer object flushed during a nested template gets `ENOENT` before re-flush. Same family as the PR's declared risk 1.
- **N7 (PROMOTE PARTITION RR/SERIALIZABLE `-1158` scope)**: **Still present (P3 documentation note, unchanged)**. `xlocator_relocate_lobs()` (`src/transaction/locator_sr.c:17098-17250`) rewrites every relocated row via `UPDATE_INPLACE_NONE` under `SCH_M_LOCK`, so concurrent RR/SERIALIZABLE transactions hit `-1158` on `UPDATE` of any column, `DELETE`, `SELECT ... FOR UPDATE`, or client `AU_FETCH_UPDATE` fetch of any relocated row.

**New defects discovered during re-review**:
- **CF-1 (proposed P1, blocking)**: Partition-moving `LC_FLUSH_UPDATE_PRUNE` on a `BFILE`/`CFILE` class decaches `mop` without clearing `mop->lock` (`X_LOCK`) when `ws_update_oid_and_class()` rebinds `mop` to the newly inserted, unlocked row in the target partition. The next read fetch (e.g., an `AFTER UPDATE` trigger reading `obj.<col>` or a `DEFERRED` trigger's `its_deleted()`) requests `LC_FETCH_DIRTY_VERSION` with `NULL_LOCK` and crashes debug builds (`SIGABRT`) at `src/transaction/locator_sr.c:2920`. Pure 6-line SQL repro provided.
- **CF-2 (proposed P2)**: Premature `ws_set_lock(mop, NULL_LOCK)` in `locator_mflush()` (`src/transaction/locator_cl.c:4943`) before `locator_mflush_force()` succeeds leaves a failed `LC_FLUSH_INSERT`'s recovered TEMP-OID MOP with `lock == NULL_LOCK`, causing the next write fetch to bypass `OID_ISTEMP` protection in `locator_can_skip_fetch_from_server()` (`locator_cl.c:7017`) and pass a negative TEMP OID to `locator_fetch()` (`SIGABRT` at `network_interface_cl.c:315` in CS_MODE debug; live unsaved MOP marked `DELETED` and decached at `locator_cl.c:836` in release/SA).

---

## 4. Independent Analysis of Shared Adversarial Challenge Q1

### Q1.1 — ABA Pointer Reuse in `obt_apply_assignments()` (`object_template.c:2646-2648`)

Code under review (`src/object/object_template.c:2644-2652`):
```c
if (error == NO_ERROR
    && (object->decached || (mobj != NULL && object->object != mobj)
        || (cleaned && !WS_IS_DELETED (object))))
  {
    error = au_fetch_instance_force (object, &mobj, AU_FETCH_UPDATE, LC_FETCH_MVCC_VERSION);
    object->pruning_type = template_ptr->pruning_type;
```
Provenance: [`evidence/q1-aba-path.txt`](/home/vimkim/.local/state/cubrid-code-review/runs/pr-8914-f1d8dd7a6c/reviewer-concurrency/evidence/q1-aba-path.txt).

#### 1. Reachability of ABA pointer reuse
**Yes — ABA is realistically reachable in both debug and release builds.**
- `obj_alloc()` (`src/object/object_accessor.c:1928`) allocates `MOBJ` via `db_ws_alloc(class_->object_size)`; `obj_free_memory()` (`src/object/object_accessor.c:2162`) frees it via `db_ws_free(obj)`.
- `db_ws_alloc()`/`db_ws_free()` (`src/object/quick_fit.c:105-260`) call `hl_lea_alloc()`/`hl_lea_free()` (`src/heaplayers/lea_heap.c:328-412`):
  - Under `use_system_malloc=yes` (debug builds): system `malloc`/`free` (glibc tcache LIFO — immediate reuse of `P`).
  - Default (release & debug): dlmalloc 2.8.3 (`mspace_malloc`/`mspace_free`, `src/heaplayers/malloc_2_8_3.c`) — freeing a small chunk of size `class_->object_size` into an empty exact-size `smallbin` returns the exact same pointer `P` on the immediately following `obj_alloc(class_, 0)`.
- `ws_Defer_free` (`src/object/work_space.c:2878-2980`) is `false` during normal execution (enabled only during `tran_abort_only_client(is_server_down)` at `src/transaction/transaction_cl.c:731`).
- Reachable schedules where `cleaned == false`:
  1. **Dirty existing row (`was_dirty == true`)**: e.g., the U1 SQL probe (row 1's BEFORE UPDATE trigger dirties row 2; row 2 enters `obt_apply_assignments` with `was_dirty == true`, `cleaned == false`, `mobj == P`), or C API `db_create`/`db_put` followed by `db_put`.
  2. **Single-row updatable VIEW (`template_ptr->base_object != NULL`)**: At `object_template.c:2630`, `if (!was_dirty && template_ptr->base_object == NULL && ...)` is `false` whenever `template_ptr->base_object != NULL`, so `ws_clean()` is NOT called (`cleaned == false`) and `base_object` remains dirty even on a single-row `UPDATE view_on_bfile_table SET ...`!
- Inside `tr_before_object()`:
  1. `eval_action()` -> `do_flush_before_trigger()` -> `locator_all_flush()` -> `locator_mflush(object)`: `decache_lob == true` -> `ws_decache(object)` immediately frees `P`, sets `object->object = NULL`, `object->dirty = 0`, `object->decached = 1`.
  2. Trigger evaluates `obj.<attr>` (`pt_set_trigger_obj_post` -> `pt_eval_value_path` -> `obj_get_att` -> `au_fetch_instance_force(object, &obj, AU_FETCH_READ, TM_TRAN_READ_FETCH_VERSION())` -> `locator_cache_have_object`):
     - `ws_mop(&obj->oid, class_mop)` (`work_space.c:717`) clears `object->decached = 0`.
     - `tf_disk_to_mem()` -> `obj_alloc()` -> `db_ws_alloc(class_->object_size)` returns `P`.
     - `ws_cache(P, object, class_mop)` (`work_space.c:2752`) sets `object->object = P`.
- Back at `object_template.c:2646-2648`: `object->decached == 0`, `object->object == P == mobj`, `cleaned == false` -> **`au_fetch_instance_force(..., AU_FETCH_UPDATE, LC_FETCH_MVCC_VERSION)` is skipped.**

#### 2. Trace of EVERY consequence when `au_fetch_instance_force(..., AU_FETCH_UPDATE)` is skipped under ABA

| Dimension | `LC_FLUSH_INSERT` + ABA | `LC_FLUSH_UPDATE` + ABA | Verdict |
|---|---|---|---|
| **`mobj` memory validity / UAF** | `ws_decache()` set `object->object = NULL`. The only way `object->object == P` (`== mobj != NULL`) afterward is if `ws_cache(P, object, class_mop)` re-cached `object` itself at `P`. Thus `mobj` IS the live, post-flush `MOBJ` of `object` (containing relocated BFILE locators & updated CHN). | Same: `mobj == P == object->object` is live and holds the post-flush row. | **Safe (U1 UAF & lost-update closed)** |
| **Client cached lock (`object->lock`)** | `locator_mflush()` (`locator_cl.c:4943`) set `ws_set_lock(object, NULL_LOCK)`. Trigger `AU_FETCH_READ` uses `DB_FETCH_READ` + `LC_FETCH_MVCC_VERSION` -> `locator_fetch_mode_to_lock()` returns `NULL_LOCK` (`locator_cl.c:2102`) -> `locator_cache_lock()` (`locator_cl.c:343,398`) sets **`object->lock = NULL_LOCK`** (not `S_LOCK`/`IS_LOCK`). | `locator_mflush()` left `X_LOCK`. **However**, during trigger `AU_FETCH_READ`, `locator_can_skip_fetch_from_server()` (`locator_cl.c:7009`) returns `false` on `object == NULL` *before* `lock_conv(lock, crt_lock)`. Thus `cache_lock.lock` stays `NULL_LOCK`, and `locator_cache_lock()` (`locator_cl.c:343,398`) **overwrites `object->lock` from `X_LOCK` down to `NULL_LOCK`**! | **Invariant drift (`NULL_LOCK` on updating/dirty MOP)** |
| **Server lock & concurrency safety** | Server holds no row lock, but `mvcc_ins_id == current_mvccid`: no other tx can see/update this uncommitted row under MVCC. Later flush (`locator_update_force` with `LOCATOR_LOCK_AT_FORCE`) satisfies `locator_sr.c:8678` (`mvcc_ins_id == current_mvccid`). | Same partition: server still holds `X_LOCK` from initial `access_object()`. Partition move (`LC_FLUSH_UPDATE_PRUNE`): hits **CF-1** (`SIGABRT` at `locator_sr.c:2920`) on the trigger's `AU_FETCH_READ` before ABA can even complete! | **No concurrent-writer race** (partition-move case hits CF-1 first) |
| **Subsequent client fetches while `dirty == 1 && lock == NULL_LOCK`** | `OID` is now permanent (`ws_update_oid_and_class` ran). `DB_FETCH_READ` in same stmt skips via `ws_is_mop_fetched_with_current_snapshot`. Next stmt `DB_FETCH_READ`/`DB_FETCH_WRITE` goes to server (extra RPC), but `locator_cache_have_object()` (`locator_cl.c:3742`) checks `!WS_ISDIRTY(*mop_p)` and never clobbers `object->object`; `DB_FETCH_WRITE` restores `X_LOCK`. | Same (`WS_ISDIRTY` protects dirty `MOBJ`; extra RPC on next statement's read/write). | **No data corruption; minor extra RPC** |
| **`object->dirty` across assignment loop (`object_template.c:2675-2795`)** | `ws_decache()` cleared `object->dirty = 0`. Skipping `locator_update_instance()` enters the assignment loop **CLEAN (`dirty == 0`)**, violating `locator_update_instance()`'s documented invariant (`locator_cl.c:6122-6126`). On success, line 2793 calls `ws_dirty(object)` (so normal UPDATE is not lost). **On mid-loop error** (e.g. assignment `i=0` mutates `mobj`, `i=1` fails in `elo_copy`/nested template/LOB error), line 2793 is skipped! With a savepoint, `ws_decache_allxlockmops_but_norealclasses()` still decaches `object` because `object->commit_link != NULL` (from prior `X_LOCK`). **Without a savepoint** (C API `dbt_edit_object`+`dbt_finish_object`, no unique/FK, READ COMMITTED), `object` remains `dirty == 0` with partially mutated in-memory attributes diverging from disk! | Same. | **Real minor defect -> CF-3 (P3)** |
| **`object->pruning_type`** | Set by `access_object()` (`object_template.c:2175`); neither `ws_decache()` nor `ws_mop()` nor `ws_cache()` clears `mop->pruning_type`. | Same. | **Preserved (Safe)** |
| **CHN & fetched attributes** | `ws_cache(P, object, class_mop)` wrote the newly fetched post-flush record (new CHN, relocated BFILE locators, any changes flushed). | Same. | **Up-to-date (Safe)** |
| **BEFORE trigger modified/deleted same row** | (a) Client update (`UPDATE obj`): updates `P` and marks `dirty = 1` + `X_LOCK`; outer template sees trigger's edits in `P` and applies its own. (b) Server-side `UPDATE`/`DELETE`: `sm_flush_and_decache_objects()` decaches `object` (`object->object = NULL != mobj` -> refetches; or if a later BEFORE trigger re-reads `obj`, `P` already contains the server update). (c) Server-side `DELETE`: `xlocator_fetch` returns `ER_HEAP_UNKNOWN_OBJECT`, `WS_SET_DELETED(object)`, `object->object = NULL != mobj` -> line 2664 returns `NO_ERROR`. (d) Client `obj_delete()` without subsequent flush: pre-existing in base (`locator_remove_instance` sets `WS_SET_DELETED` without `ws_decache`). | Same. | **Safe (no regression vs base)** |

**Summary verdict on Q1.1**: The U1 fix (`42e028a283` + `301f72bd73`) **successfully eliminates the P1 UAF and lost-update defect** even if ABA occurs, because `object->object == mobj` guarantees `mobj` is the live re-cached instance memory. However, ABA pointer reuse is reachable and **does** bypass `au_fetch_instance_force(..., AU_FETCH_UPDATE)`, leaving `object->dirty == 0` and `object->lock == NULL_LOCK` entering the assignment loop (**CF-3, P3**). Adding `!WS_ISDIRTY (object)` (or `ws_get_lock (object) < X_LOCK`) to the `mobj != NULL` branch at `object_template.c:2647` makes the check completely immune to ABA.

### Q1.2 — Class Updates, Nested Templates, `obj_set_att`/`db_put`, `locator_internal_flush_instance`, and Other Raw-`MOBJ` Callers

1. **Class updates (`template_ptr->is_class_update`, `mobj == NULL`)**:
   - `access_object()` (`object_template.c:2119-2124`) sets `*object = OBT_BASE_CLASSOBJ(template_ptr)` and `*objptr = NULL` iff `template_ptr->is_class_update` is true; for non-class updates with `error == NO_ERROR`, `*objptr` is guaranteed non-NULL (`object_template.c:2167-2177`).
   - `locator_mflush()` (`locator_cl.c:4889-4934`) computes `decache_lob` only in the `!locator_is_root(class_mop)` instance branch, never for class MOPs.
   - Commit `301f72bd73` (`mobj != NULL && object->object != mobj`) prevents false refetching of classes on class updates. **Safe (Level 3).**
2. **Nested templates (`obt_apply_assignments` recursion at `object_template.c:2775` and `obt_convert_set_templates` at `object_template.c:2218`)**:
   - Outer `obt_apply_assignments()` pins `object` via `pin = ws_pin(object, 1)` (lines 2593, 2615, 2672) before entering the assignment loop and computing `mem = (char *) mobj + a->att->offset`.
   - Any flush triggered inside a nested template sees `WS_ISPINNED(object_outer) == 1`, so `decache_lob = !WS_ISPINNED(mop) && ...` (`locator_cl.c:4932`) evaluates to `false` and does NOT free `object_outer->object`.
   - Residual stale-locator behavior on pinned outer objects remains **N6 (P3)** (same family as declared risk 1). **No UAF introduced (Level 3).**
3. **`obj_set_att()` / `db_put()` (`src/object/object_accessor.c:778-970`)**:
   - With triggers or unique constraints: delegates to `obt_edit_object`/`obt_assign`/`obt_update` (covered by `obt_apply_assignments`).
   - Without triggers/uniques: calls `au_fetch_instance(..., AU_FETCH_UPDATE)` at line 922, immediately calls `ws_pin_instance_and_class(op, &opin, &cpin)` at line 937 (with only `ws_class_has_object_dependencies()` in between — cannot flush), and unpins at line 964 after `obj_assign_value()`. `decache_lob` cannot fire while pinned. **Safe (Level 3).**
4. **`locator_internal_flush_instance()` retry path (`src/transaction/locator_cl.c:5254`)**:
   - Changed check: `if (error_code == NO_ERROR && chn != CHN_UNKNOWN_ATCLIENT && inst_mop->object != NULL && chn == WS_CHN (inst_mop->object))`.
   - If `locator_mflush()` decached `inst_mop` (via `decache`, `decache_upload`, or `decache_lob`), `inst_mop->object` is `NULL` after `locator_mflush_force()` succeeds (no refetch happens inside `locator_mflush_force()` for instances; `ws_update_oid_and_class()` only fetches the class MOP), so the condition short-circuits safely without reading freed `inst` and without retrying. On `error_code != NO_ERROR`, short-circuits on `error_code == NO_ERROR`. **Safe (Level 3).**
5. **Other callers holding raw `MOBJ` across a flush**:
   - Audited all callers of `locator_all_flush`, `locator_flush_instance`, `locator_flush_all_instances`, `locator_flush_for_multi_update`, `ws_identifier` (`src/object/`, `src/query/`, `src/compat/`):
     - `obj_delete()` (`object_accessor.c:2256-2315`): pins `op` and `base_op` across `tr_before_object`, and never dereferences `obj` after `au_fetch_instance`.
     - `obj_copy()` (`object_accessor.c:2106-2129`): never dereferences `src`; reads via `obj_get_att()` which re-fetches if decached.
     - `ws_identifier_with_check()` (`work_space.c:3115`): only uses `ws_oid(mop)`, no raw `MOBJ`.
     - `locator_add_instance()` (`locator_cl.c:5860`): calls `locator_all_flush()` on temp-OID wrap before caching the new `instance` MOP; callers in nested templates have outer MOP pinned.
     - `trigger_manager.c:6240` (`its_deleted`): checks `object->decached` and calls `au_fetch_instance_force(AU_FETCH_READ)` — does NOT hold raw `MOBJ`, **but** IS a trigger point for **CF-1** when a deferred trigger fires on a partition-moved `BFILE`/`CFILE` row!
   - No other raw-`MOBJ` UAF callers found. **Safe (Level 3).**

### Q1.3 — `is_same_lob` Calculation in `obt_apply_assignments()` (`object_template.c:2721-2755`)

Code under review (`src/object/object_template.c:2721-2755`):
```c
bool is_same_lob = false;	/* the assigned value is the old value of this column */
db_value_domain_init (&old, a->att->type->id, DB_DEFAULT_PRECISION, DB_DEFAULT_SCALE);
error = obj_get_value (object, a->att, mem, NULL, &old);
if (error == NO_ERROR && !db_value_is_null (&old))
  {
    ...
    elo = db_get_elo (&old);
    if (elo)
      {
        DB_ELO *new_elo = db_value_is_null (a->variable) ? NULL : db_get_elo (a->variable);
        is_same_lob = (new_elo != NULL && new_elo->locator != NULL && elo->locator != NULL
                       && strcmp (new_elo->locator, elo->locator) == 0);
        error = db_elo_delete (elo);
      }
    db_value_clear (&old);
    error = (error >= 0 ? NO_ERROR : error);
  }
if (error == NO_ERROR && !db_value_is_null (a->variable))
  {
    ...
    error = elo_copy (elo_p, &dest_elo, is_same_lob);
```

Checked every case:
- **NULL old / non-NULL new (`INSERT`, `NULL -> BFILE`)**: `!db_value_is_null(&old)` is `false` -> `is_same_lob = false` -> `elo_copy(..., false)`. Fresh `LOB_TRANSIENT_CREATED` renames to `ces_NNN`; any `LOB_PERMANENT_DELETED` or non-missing `LOB_TRANSIENT_DELETED` (e.g., an AFTER UPDATE trigger archiving `old.b` into another table) is copied under a new file while keeping the source deletion (`elo.c:279-285`). **Safe.**
- **Non-NULL old / NULL new (`BFILE -> NULL`)**: `new_elo = NULL` -> `is_same_lob = false`; `db_elo_delete(elo)` marks old deleted; copy block skipped. **Safe.**
- **Self-assignment (`SET b = b`)**:
  - Committed LOB (in column dir or old-version top-level `ces_NNN`): `is_same_lob = true` -> `db_elo_delete(elo)` adds `LOB_TRANSIENT_DELETED` -> `elo_copy(..., true)` rebinds via `lob_locator_change_state(L, NULL, LOB_PERMANENT_CREATED)` -> `xtx_change_state_of_locator()` (`transaction_transient.cpp:299-307`) removes the entry when no savepoint intervenes -> flush sees `LOB_NOT_FOUND` and preserves the path (including old-version top-level `ces_NNN`).
  - Same-transaction `LOB_PERMANENT_CREATED` LOB (including across a savepoint, and including partitioned table where `sm_ch_name(class_)` is partition name): `db_elo_delete` -> `LOB_PERMANENT_DELETED` -> `elo_copy(..., true)` calls `es_rename_file` inside the same directory (keeping `<hfid>_<attr>/ces_NNN/`), and on savepoint rollback `tx_lob_locator_clear()` (`transaction_transient.cpp:602-611`) renames it back via `es_rename_file`. **Safe.**
- **Cross-column swap / copy (`SET b1 = b2, b2 = b1` or `SET b1 = b2, b2 = NULL`)**:
  - For `b1 = L2`: `old = L1 != L2` -> `is_same_lob = false`; `L1` becomes `LOB_TRANSIENT_DELETED`, `L2` is copied into new file for `b1`.
  - For `b2 = L1`: `old = L2 != L1` -> `is_same_lob = false`; `L2` becomes `LOB_TRANSIENT_DELETED`, `elo_copy(L1, ..., false)` copies `L1` into a new file for `b2` instead of reusing `L1` in `b1`'s column directory, and `L1` stays deleted at commit. **Safe.**
- **Multiple assignments in one template**: `obt_assign()` (`object_template.c:1707`) forbids duplicate assignments to the same attribute when `discard_on_finish == 1` and overwrites `template_ptr->assignments[att->order]` otherwise, so each attribute runs at most once per `obt_apply_assignments()` call. **Safe.**
- **BEFORE trigger modifying the same row's BFILE**: `old` is read from post-trigger `mobj`; if trigger replaced `b` with `L_trig`, `strcmp(L_orig, L_trig) != 0` -> `is_same_lob = false`, so `L_trig` is deleted and `L_orig` is copied cleanly. **Safe.**
- **`mem` and `a->variable` validity**: `a->att->type->id` is `DB_TYPE_BFILE`/`DB_TYPE_CFILE`, so `a->obj == NULL` and `a->variable != NULL` (coerced by `obt_check_assignment()`). `mem` is valid (either live `mobj + offset` for instance attribute, or `NULL` for class/shared attribute where `obj_get_value()` falls back to `&att->default_value.value` at `object_accessor.c:1376`). `db_value_clear(&old)` and `elo_p->meta_data` restore both run cleanly on error paths. **Safe (Level 3).**

---

## 5. Candidate Findings

### CF-1 (Proposed P1 — Blocking): Partition-moving `LC_FLUSH_UPDATE_PRUNE` on a BFILE/CFILE class leaves stale `X_LOCK` on decached MOP, crashing debug builds (`SIGABRT`) at `locator_sr.c:2920` on the next read fetch

- **Stable local ID & priority**: `CF-1`, **P1 (Blocking)** — SQL-reachable `SIGABRT` crash of server (CS_MODE) or client (SA_MODE) in debug builds on a 6-line standard SQL statement.
- **Pinned location, hunk, symbol**:
  - `src/transaction/locator_cl.c:4932-4945` (`locator_mflush`, changed hunk: `decache_lob` and `if (decache_upload || (decache_lob && LC_IS_FLUSH_INSERT (operation)))`)
  - `src/transaction/locator_cl.c:4290-4306` (`locator_mflush_force`, `mop_uoids` loop calling `ws_update_oid_and_class`)
  - Downstream crash site: `src/transaction/locator_sr.c:2920-2926` (`locator_fetch_object`)
- **Reachable preconditions, config, actors, input**:
  - Single transaction, default `READ COMMITTED` isolation (also RR/SERIALIZABLE), both CS_MODE and SA_MODE, debug builds (`!defined(NDEBUG)`).
  - Any partitioned table with a `BFILE` or `CFILE` column (the column value may even be `NULL`) and any `AFTER UPDATE` trigger referencing `obj.<col>` (or a `DEFERRED` `AFTER UPDATE` trigger, or a `BEFORE UPDATE` trigger followed by a read of the moved MOP such as `WITH CHECK OPTION`).
- **Violated invariant**:
  - Workspace lock-cache soundness (`src/transaction/locator_sr.c:2918-2926`, `src/transaction/locator_cl.c:4941-4943`): A decached instance MOP (`mop->object == NULL`) must NOT hold a cached `mop->lock != NULL_LOCK` unless the server actually holds a row lock on `mop`'s current `(oid, class_oid)` (or `S_LOCK`/`>= SIX_LOCK` on its class or root class). Otherwise `locator_lock()` (`locator_cl.c:674-678`) upgrades a plain `DB_FETCH_READ` (`lock = NULL_LOCK`) to `LC_FETCH_DIRTY_VERSION` with `NULL_LOCK`, violating `locator_fetch_object()`'s assertion at `locator_sr.c:2920`.
- **Source argument (Level 3)**:
  1. `UPDATE pt SET id = 20 WHERE id = 1` on a partitioned table with a trigger runs on the client (`is_server_update_allowed()`, `execute_statement.c:10824`). With `WHERE id = 1`, partition pruning skips `p1`, so `p1` is not scanned or locked during SELECT.
  2. `update_object_tuple()` sets `otemplate->pruning_type = DB_PARTITIONED_CLASS` (`execute_statement.c:9242`), and `obt_edit_object()` locks `(O_old, p0)` with `X_LOCK` (`mop->lock = X_LOCK`).
  3. `obt_apply_assignments()` applies `id = 20`, marks `ws_dirty(object)`, unpins `object` (`object_template.c:2804`), and calls `tr_after_object(trstate, object, temp)` (`object_template.c:2824`).
  4. Inside `eval_action()` (`trigger_manager.c:4979`), `do_flush_before_trigger()` -> `locator_all_flush()` -> `locator_mflush(object)`:
     - `operation = LC_UPDATE_OPERATION_TYPE(DB_PARTITIONED_CLASS) = LC_FLUSH_UPDATE_PRUNE` (`locator_cl.c:4886`, `locator_cl.h:59`).
     - `decache_lob = !WS_ISPINNED(mop) && locator_class_has_lobfile_attribute(mflush->class_obj)` = `true` (`locator_cl.c:4932`).
     - Line 4938 calls `ws_decache(mop)` (`mop->object = NULL`, `mop->decached = 1`; `mop->lock` is untouched = `X_LOCK`).
     - Line 4939: `if (decache_upload || (decache_lob && LC_IS_FLUSH_INSERT (operation)))` is **`false`** because `operation == LC_FLUSH_UPDATE_PRUNE`, so **`mop->lock` remains `X_LOCK`**.
     - Line 5001 records `mop` in `mflush->mop_uoids`.
  5. `locator_mflush_force()` sends `LC_FLUSH_UPDATE_PRUNE` to `xlocator_force()` -> `locator_update_force()` (`locator_sr.c:8827-8906`):
     - `partition_prune_update()` resolves target partition `p1 != p0`.
     - `lock_subclass(thread_p, &p1, &pt, IX_LOCK, LK_UNCOND_LOCK)` (`locator_sr.c:8851`) acquires **only `IX_LOCK` (6)** on `p1` (neither `S_LOCK` (5) nor `>= SIX_LOCK` (8); `lock_table.h:42-46`).
     - `locator_move_record()` (`locator_sr.c:7981-8052`) calls `locator_insert_force(..., &p1, &new_obj_oid, ...)` — which takes **no row lock** on `new_obj_oid` (`locator_sr.c:7360,7491`) — then deletes `O_old` in `p0` and returns `(O_new, p1)`.
  6. Back in `locator_mflush_force()` (`locator_cl.c:4298-4302`), `!OID_EQ(WS_OID(mop->class_mop), &obj->class_oid)` calls `ws_update_oid_and_class(mop, &O_new, &p1)` (`work_space.c:1130-1166`), which rebinds `mop` to `(O_new, p1)` **without clearing `mop->lock` (`X_LOCK`)**.
  7. Back in `eval_action()` (`trigger_manager.c:5075`), `pt_exec_trigger_stmt()` evaluates `obj.id` (`pt_set_trigger_obj_post` -> `obj_get_att` -> `au_fetch_instance_force(object, &obj, AU_FETCH_READ, TM_TRAN_READ_FETCH_VERSION())` -> `locator_fetch_instance(mop, DB_FETCH_READ, LC_FETCH_MVCC_VERSION)`):
     - `locator_fetch_mode_to_lock()` returns `lock = NULL_LOCK` (`locator_cl.c:2102`).
     - `locator_lock()` sees `mop->object == NULL` (cannot skip), checks `ws_get_lock(mop) != NULL_LOCK` (`X_LOCK != NULL_LOCK` is `true` at `locator_cl.c:674`), and upgrades `fetch_version_type = LC_FETCH_DIRTY_VERSION` (`locator_cl.c:678`).
     - `locator_fetch()` sends `(O_new, NULL_CHN, NULL_LOCK, LC_FETCH_DIRTY_VERSION, p1, ...)` to `xlocator_fetch()` (`network_interface_cl.c:347`, `network_interface_sr.cpp:772`, passing `LC_FETCH_DIRTY_VERSION` as `initial_fetch_version_type` too).
  8. On the server, `locator_fetch_object()` (`locator_sr.c:2920-2926`): `skip_fetch_version_type_check == false`, `p1 != root`, `lock == NULL_LOCK`, `lock_get_object_lock(O_new, p1) == NULL_LOCK`, `lock_get_object_lock(p1, root) == IX_LOCK`, `lock_get_object_lock(root, NULL) <= IX_LOCK` -> **`assert(...)` FAILS -> `SIGABRT`!**
- **How the reviewed change introduces the failure**:
  - In base (`60f8fbe6a6`), `locator_mflush()` did NOT decache `mop` during `locator_all_flush()` (`mflush->decache == false`), so `mop->object` stayed non-NULL and `locator_can_skip_fetch_from_server()` skipped `xlocator_fetch()`.
  - This PR introduces `decache_lob` (`locator_cl.c:4932`) causing every flush of a `BFILE`/`CFILE` class to call `ws_decache(mop)`, and commit `8df5bfe982` (`locator_cl.c:4939`) only cleared `mop->lock` for `LC_IS_FLUSH_INSERT(operation)`, missing `LC_FLUSH_UPDATE_PRUNE` which also inserts a new unlocked row on partition move.
- **Suggested runtime probe for coordinator (debug build, SA or CS mode)**:
  ```sql
  CREATE TABLE pt (id INT PRIMARY KEY, b BFILE)
    PARTITION BY RANGE (id) (
      PARTITION p0 VALUES LESS THAN (10),
      PARTITION p1 VALUES LESS THAN MAXVALUE
    );
  CREATE TABLE log_t (id INT);
  CREATE TRIGGER pt_au AFTER UPDATE ON pt
    EXECUTE INSERT INTO log_t VALUES (obj.id);
  INSERT INTO pt VALUES (1, NULL);
  COMMIT;
  UPDATE pt SET id = 20 WHERE id = 1;
  SELECT * FROM log_t;
  ```
  - **Expected result**: `UPDATE` succeeds and `log_t` contains `(20)`.
  - **Predicted actual result on head debug build**: `SIGABRT` assertion failure at `src/transaction/locator_sr.c:2920` (on base debug build: succeeds).
  - **Missing execution**: Not run by reviewer (coordinator owns builds/probes).
- **User impact & fix direction**:
  - Crashes debug `cub_server` / `csql -S` on any cross-partition `UPDATE` of a `BFILE`/`CFILE` table with an `AFTER UPDATE` or `DEFERRED` trigger (even when the `BFILE`/`CFILE` column is `NULL` or untouched).
  - **Fix direction**: In `locator_mflush_force()` (`src/transaction/locator_cl.c:4298-4302`), when `ws_update_oid_and_class()` moves `mop_toid->mop` to another partition (where the server inserted a new row without a row lock), call `ws_set_lock (mop_toid->mop, NULL_LOCK);` (or drop `mop->lock` in `locator_mflush()` when `decache_lob && operation == LC_FLUSH_UPDATE_PRUNE`, though clearing it in `locator_mflush_force()` after an actual partition move is strictly cleaner because it preserves `X_LOCK` for same-partition updates and failed flushes).
- **Evidence**: Level 3 (complete source path), [`evidence/cf1-partition-move-path.txt`](/home/vimkim/.local/state/cubrid-code-review/runs/pr-8914-f1d8dd7a6c/reviewer-concurrency/evidence/cf1-partition-move-path.txt). Disproof attempts checked: partition pruning lock on `p1`, `LOCK` enum ordering (`IX_LOCK = 6 < SIX_LOCK = 8`), `ws_decache` and `ws_update_oid_and_class` lock preservation, `initial_fetch_version_type` in both SA and CS RPC paths. Coordinator replay status: `pending`.

---

### CF-2 (Proposed P2): Failed `LC_FLUSH_INSERT` on a BFILE/CFILE class leaves recovered TEMP-OID MOP with `lock == NULL_LOCK`, crashing CS_MODE debug or deleting the unsaved MOP on the next write fetch

- **Stable local ID & priority**: `CF-2`, **P2** — CS_MODE debug `SIGABRT` or workspace corruption (unsaved MOP erroneously marked deleted and decached) after a recoverable flush failure on a newly inserted `BFILE`/`CFILE` row.
- **Pinned location, hunk, symbol**:
  - `src/transaction/locator_cl.c:4936-4945` (`locator_mflush`, changed hunk: `ws_set_lock (mop, NULL_LOCK)`)
  - `src/transaction/locator_cl.c:4096-4106` (`locator_mflush_set_dirty`) and `4337-4354` (`locator_mflush_force` error recovery)
  - `src/transaction/locator_cl.c:7016-7021` (`locator_can_skip_fetch_from_server`), `833-838` (`locator_lock`), `src/communication/network_interface_cl.c:315` (`locator_fetch`)
- **Reachable preconditions, config, actors, input**:
  - A client inserts a new row of a `BFILE`/`CFILE` class into the workspace (`OID_ISTEMP(ws_oid(mop)) == true`, `mop->lock == X_LOCK` from `locator_add_instance()`), and flushes it without a rolling-back savepoint (e.g., C API `db_create` + `db_put` + `db_commit_transaction()` / `locator_all_flush()` / `locator_flush_instance()`, where `tran_commit()` at `transaction_cl.c:369-373` returns the flush error without aborting the transaction; or SQL `INSERT` with trigger deferred to `COMMIT` failing on constraint/LOB error).
  - The flush fails on the server (e.g., unique violation, FK violation, or `ER_ES_*` error) without unilateral abort.
  - The caller handles the error and accesses `mop` for write (`db_put(mop, ...)`, `obt_edit_object(mop)`, `obj_delete(mop)`).
- **Violated invariant**:
  - Every cached TEMP-OID MOP (`OID_ISTEMP(ws_oid(mop))`) in the client workspace MUST retain `mop->lock == X_LOCK` (`locator_add_instance()`, `locator_cl.c:5878`), because `locator_can_skip_fetch_from_server()` (`locator_cl.c:7017`) checks `if (crt_lock != NULL_LOCK && (*lock == crt_lock || OID_ISTEMP (oid)))` and refuses to skip a server fetch if `crt_lock == NULL_LOCK`!
- **Source argument (Level 3)**:
  1. `locator_mflush()` (`locator_cl.c:4938-4944`) executes `ws_decache(mop)` AND `ws_set_lock(mop, NULL_LOCK)` **before** `locator_mflush_force()` sends the flush to the server.
  2. `locator_mflush_force()` (`locator_cl.c:4201`) fails (`error_code != NO_ERROR`). Line 4268 preserves `mop`'s TEMP OID (`volid = NULL_VOLID = -1`, `pageid < -1`, `oid.h:53`).
  3. Lines 4340-4352 recover `mop` back into the workspace via `locator_cache(..., locator_mflush_set_dirty, NULL)`: `mop->object` is restored and `mop->dirty = 1`, **but `mop->lock` stays `NULL_LOCK`**.
  4. On the next `db_put(mop, ...)` / `au_fetch_instance(mop, ..., AU_FETCH_UPDATE)`:
     - `locator_can_skip_fetch_from_server()` (`locator_cl.c:7017`): `crt_lock == NULL_LOCK`, so `crt_lock != NULL_LOCK && ...` is **`false`** despite `OID_ISTEMP(oid)` being `true`.
     - `locator_lock()` calls `locator_fetch(temp_oid, ...)` (`locator_cl.c:792`).
     - In CS_MODE debug (`network_interface_cl.c:315`): `assert (oidp->volid >= 0 && oidp->pageid >= 0 && oidp->slotid >= 0)` -> **`SIGABRT`**.
     - In CS_MODE release & SA_MODE: `xlocator_fetch()` rejects `volid == -1` with `ER_HEAP_UNKNOWN_OBJECT`, and `locator_lock()` (`locator_cl.c:833-838`) executes `WS_SET_DELETED(mop); ws_decache(mop);`, permanently destroying the live unsaved MOP.
- **How the reviewed change introduces or exposes the failure**:
  - Base (`60f8fbe6a6`) already had this latent pattern for `decache_upload` (internal `BLOB`/`CLOB` upload tokens only, commit `c1d6e687bf`). For `BFILE`/`CFILE` classes, base did NOT drop `X_LOCK` on flush; this PR adds `|| (decache_lob && LC_IS_FLUSH_INSERT (operation))` at `locator_cl.c:4939`, exposing every `BFILE`/`CFILE` class insert (even with `NULL` BFILE) to this failure.
- **Suggested runtime probe for coordinator**:
  - Small C API (or CCI/csql unit test) probe on a table `t (id INT UNIQUE, b BFILE)` with existing row `(1, NULL)`:
    1. `mop = db_create(cls); db_put(mop, "id", 1);` (duplicate key, TEMP OID, `dirty=1`, `lock=X_LOCK`)
    2. `db_commit_transaction()` -> fails with `ER_BTREE_UNIQUE_FAILED`, recovers `mop` with `OID_ISTEMP`, `dirty=1`, `lock=NULL_LOCK`.
    3. `db_put(mop, "id", 2)` -> fix duplicate key and retry `db_commit_transaction()`.
  - **Expected result**: `db_put(mop, "id", 2)` and subsequent `db_commit_transaction()` succeed (as on base).
  - **Predicted actual result on head**: `SIGABRT` at `network_interface_cl.c:315` (CS_MODE debug) or `ER_HEAP_UNKNOWN_OBJECT` + `mop` marked deleted (SA_MODE / CS release).
  - **Missing execution**: Not run by reviewer.
- **Fix direction**:
  - Either restore `if (OID_ISTEMP (ws_oid (mop))) { ws_set_lock (mop, X_LOCK); }` inside `locator_mflush_set_dirty()` (`locator_cl.c:4096`), OR defer `ws_set_lock (mop, NULL_LOCK)` to `locator_mflush_force()` right after `ws_update_oid_and_class()` succeeds for `mop_toids` (`locator_cl.c:4272`, when `mop->object == NULL`) and `mop_uoids` (`locator_cl.c:4301`, fixing CF-1 at the same time!), keeping `ws_set_lock (mop, NULL_LOCK)` in `locator_mflush()` only when `!OID_ISTEMP (ws_oid (mop))` in the circular self-reference path (`locator_cl.c:4985`, where `xlocator_assign_oid` acquired no server lock).
- **Evidence**: Level 3 (complete source path), [`evidence/cf2-failed-insert-lock-path.txt`](/home/vimkim/.local/state/cubrid-code-review/runs/pr-8914-f1d8dd7a6c/reviewer-concurrency/evidence/cf2-failed-insert-lock-path.txt). Coordinator replay status: `pending`.

---

### CF-3 (Proposed P3 — Hardening): ABA pointer reuse in `obt_apply_assignments()` skips `au_fetch_instance_force(AU_FETCH_UPDATE)`, leaving `object` clean (`dirty == 0`) and unlocked (`lock == NULL_LOCK`) across the assignment loop

- **Stable local ID & priority**: `CF-3`, **P3 (Non-blocking hardening)** — U1's UAF/lost-update is closed, but pointer-identity comparison is vulnerable to ABA reuse and violates `locator_update_instance()`'s dirty-before-mutate invariant on mid-loop failures without a savepoint.
- **Pinned location, hunk, symbol**:
  - `src/object/object_template.c:2646-2648` (`obt_apply_assignments`, changed hunk: `object->decached || (mobj != NULL && object->object != mobj) || (cleaned && !WS_IS_DELETED (object))`)
- **Reachable preconditions, config, actors, input**:
  - Table with a `BFILE`/`CFILE` column and a `BEFORE UPDATE` trigger referencing `obj.<attr>`.
  - Row enters `obt_apply_assignments()` with `cleaned == false` (either `was_dirty == true` as in the U1 probe, or any single-row `UPDATE` through an updatable `VIEW` where `template_ptr->base_object != NULL`).
  - Inside `tr_before_object()`, `do_flush_before_trigger()` calls `ws_decache(object)` freeing `P`, and `obj.<attr>` calls `AU_FETCH_READ` -> `ws_mop` resets `decached = 0` -> `db_ws_alloc(class_->object_size)` returns `P` (ABA in dlmalloc smallbin or glibc tcache).
  - For observable user-visible corruption: a multi-attribute update without a savepoint (C API `dbt_edit_object` + 2 `dbt_put`s + `dbt_finish_object`, no unique/FK, READ COMMITTED) where assignment 1 mutates `mobj` and assignment 2 fails (e.g., `elo_copy` failure).
- **Violated invariant**:
  - `locator_update_instance()` (`src/transaction/locator_cl.c:6121-6127`): *"it is very important that the instance is set dirty before it is actually updated, otherwise, the workspace may remain with a corrupted instance if a failure happens."*
- **Source argument (Level 3)**: Detailed in Section 4 (Q1.1) and [`evidence/q1-aba-path.txt`](/home/vimkim/.local/state/cubrid-code-review/runs/pr-8914-f1d8dd7a6c/reviewer-concurrency/evidence/q1-aba-path.txt).
- **Suggested runtime probe for coordinator**:
  - Run the U1 SQL probe (or a single-row VIEW update on a `BFILE` table with a `BEFORE UPDATE` trigger reading `obj.id`) under `gdb -nx -batch` breaking at `object_template.c:2646` (with and without `use_system_malloc=yes`), printing `mobj`, `object->object`, `object->decached`, `object->dirty`, `object->lock`. When ABA occurs, observe `mobj == object->object`, `object->decached == 0`, `object->dirty == 0`, `object->lock == 2 (NULL_LOCK)` and verify that line 2650 (`au_fetch_instance_force`) is skipped.
- **Fix direction**:
  - Change `object_template.c:2646-2648` from checking only pointer inequality to also checking `!WS_ISDIRTY (object)` (or `ws_get_lock (object) < X_LOCK`):
    ```c
    if (error == NO_ERROR
        && (object->decached
            || (mobj != NULL && (object->object != mobj || (!WS_ISDIRTY (object) && !WS_IS_DELETED (object))))
            || (cleaned && !WS_IS_DELETED (object))))
    ```
    Because `access_object()` sets `dirty = 1` and `X_LOCK` before `tr_before_object()`, any flush+decache+read-refetch cycle (even with ABA at `P`) leaves `WS_ISDIRTY(object) == 0` and `lock == NULL_LOCK`, guaranteeing re-acquisition of `X_LOCK` and `ws_dirty(object)` before mutating `mobj`.
- **Evidence**: Level 3, [`evidence/q1-aba-path.txt`](/home/vimkim/.local/state/cubrid-code-review/runs/pr-8914-f1d8dd7a6c/reviewer-concurrency/evidence/q1-aba-path.txt). Coordinator replay status: `pending`.

---

## 6. Checked Invariants & Cleared Safety Facts

| Behavior / Invariant | Safety Fact & Pinned Source | Evidence Level |
|---|---|---|
| U1 UAF / lost update in `obt_apply_assignments()` | `ws_decache()` sets `object->object = NULL` (`work_space.c:2864`); `object->object == mobj` (`object_template.c:2647`) holds only if `mobj` was never freed OR `ws_cache(P, object, class_mop)` re-cached `object` itself at `P`. In both cases `mobj` is live, and `ws_dirty(object)` runs at line 2793. | 3 (unverified on head runtime) |
| Class update after BEFORE trigger (`301f72bd73`) | `mobj == NULL` iff `template_ptr->is_class_update` (`object_template.c:2119-2177`); `locator_mflush()` never sets `decache_lob` on class MOPs (`locator_cl.c:4889-4932`). | 3 |
| Nested template outer `MOBJ` lifetime | Outer `obt_apply_assignments()` pins `object` (`object_template.c:2593,2615,2672`) across the assignment loop; `locator_mflush()` guards `decache_lob` with `!WS_ISPINNED(mop)` (`locator_cl.c:4932`). | 3 |
| `obj_set_att()` / `db_put()` direct assignment | Pins `op` and class (`object_accessor.c:937`) immediately after `au_fetch_instance` with no intervening flush; triggers/uniques delegate to templates. | 3 |
| `locator_internal_flush_instance()` retry path | Checks `inst_mop->object != NULL && chn == WS_CHN (inst_mop->object)` (`locator_cl.c:5254`), preventing UAF and spurious retries after `decache_lob`. | 3 |
| `is_same_lob` for BFILE/CFILE assignments | Distinguishes self-assignment (`SET b = b`) from cross-column/cross-row/trigger archival copies (`object_template.c:2734-2755`, `elo.c:279-285`, `transaction_transient.cpp:299-307,602-611`). | 3 |
| Concurrent writer isolation under ABA (`LC_FLUSH_INSERT` / same-partition `LC_FLUSH_UPDATE`) | Inserted rows have `mvcc_ins_id == current_mvccid` (invisible to other txs); same-partition updated rows retain server `X_LOCK` across flush; `locator_update_force` uses `LOCATOR_LOCK_AT_FORCE`. | 3 |
| Multi-row update flush (`locator_flush_for_multi_update`) | `locator_force_for_multi_update()` (`locator_sr.c:10066-10085`) calls `locator_resolve_internal_lob_dml_slots()` and `locator_update_force(..., from_workspace)`, relocating BFILE/CFILEs consistently with `decache_lob`. | 3 |

---

## 7. Rejected Hypotheses

1. **R1 — ABA pointer reuse causes use-after-free or lost UPDATE in `obt_apply_assignments()`**: **Disproved (Level 3)**. `ws_decache(object)` sets `object->object = NULL`. Even if another allocation reuses `P`, `object->object` remains `NULL != P`, forcing a refetch. `object->object == P` holds *only* when `ws_cache(P, object, class_mop)` re-cached `object` itself at `P`, so `mobj == P` is live memory and `ws_dirty(object)` at line 2793 flushes the new assignment.
2. **R2 — ABA after `LC_FLUSH_INSERT` allows a concurrent transaction to overwrite the row without `X_LOCK`**: **Disproved (Level 3)**. Under MVCC, a row inserted by the current transaction carries `mvcc_ins_id == current_mvccid` and is invisible to other transactions until commit; `locator_update_force` (`LOCATOR_LOCK_AT_FORCE`) permits updating own-inserted rows (`locator_sr.c:8678`).
3. **R3 — ABA skips `object->pruning_type = template_ptr->pruning_type` (`object_template.c:2651`), breaking partitioned updates**: **Disproved (Level 3)**. `access_object()` (`object_template.c:2175`) already set `object->pruning_type = template_ptr->pruning_type`, and neither `ws_decache()`, `ws_mop()`, nor `ws_cache()` clears `mop->pruning_type`.
4. **R4 — Server-side `UPDATE`/`DELETE` inside a `BEFORE UPDATE` trigger (e.g., column trigger on `tu(x)` updating `tu(y)`) leaves stale `mobj` at `P` undetected**: **Disproved (Level 3)**. Both `update_at_server()` (`execute_statement.c:10443`) and `build_xasl_for_server_delete()` (`execute_statement.c:12664`) call `sm_flush_and_decache_objects(class_obj, true)`, which sets `object->object = NULL` (`!= mobj`). If a later BEFORE trigger re-fetches `object` at `P`, `P` already holds the post-server-UPDATE image.
5. **R5 — Client `obj_delete()` inside a BEFORE trigger sets `WS_SET_DELETED` without `ws_decache()`, introduced by this PR**: **Disproved as PR-introduced (Level 3)**. `locator_remove_instance()` (`locator_cl.c:6015`) has always called `ws_mark_deleted()` without `ws_decache()`; base's `object->decached || (cleaned && !WS_IS_DELETED(object))` already had identical behavior when a client DELETE in a BEFORE trigger was not flushed.
6. **R6 — `is_same_lob = true` on a same-transaction `LOB_PERMANENT_CREATED` BFILE breaks `ROLLBACK TO SAVEPOINT`**: **Disproved (Level 3)**. `elo_copy(..., true)` calls `es_rename_file()` (`es_posix.c:860`), which renames in-place within the same column directory (preserving `<hfid>_<attr>/ces_NNN/`), and `tx_lob_locator_clear()` (`transaction_transient.cpp:602-611`) renames it back on savepoint rollback if the metaname changed (e.g., partition vs partitioned class).
7. **R7 — `ws_dirty()` with `dirty == 0` under ABA corrupts `op->trigger_involved` CDC flag**: **Disproved (Level 3)**. `tr_before_object()` restores `do_Trigger_involved` on return, so `ws_dirty(object)` at `object_template.c:2793` sets `op->trigger_involved` identically to `locator_update_instance()`.

---

## 8. Unresolved Questions & Missing Runtime Verification

- **Missing runtime execution (owned by coordinator)**:
  1. Replay **CF-1** (6-line SQL probe above) on a head debug build (`f1d8dd7a6c`) and base debug build (`60f8fbe6a6`) to confirm `SIGABRT` at `src/transaction/locator_sr.c:2920`.
  2. Replay **CF-2** (C API or unit test failed `LC_FLUSH_INSERT` followed by `db_put`) on head vs base.
  3. Replay **U1** SQL probe + **CF-3** gdb inspection at `object_template.c:2646` to confirm U1 no longer UAFs/loses updates and to observe ABA skipping line 2650 (`dirty == 0`, `lock == NULL_LOCK`).
- No unresolved source-level questions remain within the assigned scope.
