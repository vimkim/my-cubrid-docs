# SYSTEMS reviewer report, CUBRID/cubrid#8914 (CBRD-27892), head 3afbd7dbb4

## 1. Identity, scope, coverage

- Identity verified. `git rev-parse HEAD` returned 3afbd7dbb4caca8eb44755a009ca82c2d128ca32. `git merge-base HEAD bb59e59b4f…` returned bb59e59b4f2906847434e6340507b5b8185ca310. `git status --short` was clean. I read the patch (1400 lines) and `pr.json`.
- Read-only. No builds, no DB runs, no agents spawned, no files written.
- Assigned paths inspected:
  - `src/storage/es_posix.c` (`xes_posix_move_file_with_prefix`, `es_os_move_file_noreplace_abs`, `es_get_unique_name`, `es_make_dirs_with_prefix`, `es_make_abs_path`)
  - `src/storage/es.c` (`es_move_file_with_prefix`)
  - `src/object/elo.c` (`elo_copy_with_prefix`)
  - Protocol: `src/communication/network.h`, `network_sr.c`, `network_common.cpp`, `network_histogram.*`, `network_interface_cl.c/.h`, `network_interface_sr.cpp/.h`, `src/base/xserver_interface.h`, and `src/communication/AGENTS.md` ("Adding a Server Request")
  - `src/transaction/boot_sr.c/.h`, `transaction_transient.cpp/.hpp`
  - `locator_sr.c`: `locator_finalize_oos_record`, `xlocator_relocate_lobs`, and `xlocator_upgrade_instances_domain` as the sibling for comparison
  - `heap_file.c`: `heap_lob_*`, `heap_relocate_workspace_lobs`, `heap_object_relocate_lobs`, the transform/dbvalue_to_recdes edits, `heap_prepare_record_keep_header`, `heap_class_get_partition_info`, `heap_get_class_supers`
  - `object_representation_sr.c`: `or_class_get_partition_info`, `orc_superclasses_from_record`
  - For the shared challenge: `locator_cl.c` (`locator_mflush`, `locator_mflush_force`, `locator_internal_flush_instance`, `locator_lock_nested`, `locator_cache`), `work_space.c` (`ws_decache`, `ws_mop`, `ws_set_lock`), `object_template.c`, `object_accessor.c`, `trigger_manager.c`, `compile.c`, `execute_statement.c`, `execute_schema.c`
- Coverage: complete for the assigned slice by source reading. Runtime evidence is absent everywhere (evidence levels 2 and 3 only).

## 2. Checked invariants and safety facts

**es_posix.c move (`xes_posix_move_file_with_prefix`, 872-912; `es_os_move_file_noreplace_abs`, 923-961). No defect found.**
- `errno` is preserved.
  - After a failed `unlink(src)`, `save_errno` is captured, `unlink(dst)` runs, then `errno` is restored (951-957).
  - The caller reads `errno` immediately (903) and calls `er_set_with_oserror` with no intervening syscall.
  - Level 3.
- Same-FS limits are unchanged from `rename()`.
  - `EXDEV` returns -1 with no fallback, and `rename()` would fail the same way.
  - Fallback to `rename()` happens only for EPERM, ENOTSUP, EOPNOTSUPP, EMLINK (944).
  - On Linux `ENOTSUP == EOPNOTSUPP`. The duplicate comparison is harmless because `-Wlogical-op` is not enabled (`CMakeLists.txt` 643-647 use `-Wall -Wextra` only).
  - Level 2.
- Link-then-unlink failure leaves no second name unless the cleanup `unlink(dst)` also fails. In that case a name is leaked in the column dir, not referenced, removed by DROP/TRUNCATE.
  - The caller sees `ER_ES_GENERAL`.
  - `elo_copy_with_prefix` takes `error_return` and the source file is intact.
  - A crash between link and unlink leaves two names. The `ces_*` one is removed at boot. Orphan-only, no value loss.
  - Level 3.
- The EEXIST retry (878, 903-905) regenerates the name through `es_get_unique_name` (`es_posix.c` 79-109).
  - The name is `metaname.<unum 20 digits>_<r%10000>`. `unum` comes from microsecond `gettimeofday` (`es_common.c` 104) and `r` from `rand_r` on the per-thread seed.
  - Each retry draws a new `r`. The loop is practically bounded.
  - It is unbounded in code, the same as the copy variant at 385/428.
  - Level 2.
- Buffers: `new_path` is written with `snprintf(..., PATH_MAX)`. The caller passes `ES_POSIX_PATH_POS(out_uri)`, which leaves at least `PATH_MAX+3` bytes (`es.h` 33, `es_common.h` 41). `dst_buf` and `src_buf` are `PATH_MAX` with the same `es_make_abs_path` truncation behaviour as the old rename helper.
- Compile guards: both the declaration (67) and definition lie inside `#if SA_MODE||SERVER_MODE` (56..1053). The WINDOWS branch delegates to `es_os_rename_file_abs`, which keeps replace semantics (MoveFileEx REPLACE_EXISTING). `link`, `unlink` and `unistd.h` are included only in the non-Windows branch (36).

**elo.c `elo_copy_with_prefix` (404-425). No defect found.**
- The `db_private_alloc(NULL, sizeof(ES_URI))` reorder is correct. All paths free `locator` and `meta_data` at `error_return` (342-349).
- `strlcpy(locator, out_uri, sizeof(ES_URI))` fits, and `out_uri` is an `ES_URI`.
- Error codes are propagated from `er_errid()` or the `es_` return value.
- Pre-existing and unreachable: `es_delete_file(out_uri)` after a failed `lob_locator_change_state` would delete the only copy. `xtx_change_state_of_locator` can fail only on a missing key or missing tdes, and neither can occur after `lob_locator_find` returned TRANSIENT_CREATED/PERMANENT_DELETED.
- Cost: each moved LOB locator holds a 4104-byte buffer instead of `strlen+1`. It lives only as long as the per-row server DB_VALUE, so this is a P3 nit.

**Protocol plumbing. Consistent, nothing missing.**
- `NET_SERVER_LC_RELOCATE_LOBS` is appended last in `NET_SERVER_REQUEST_LIST` (`network.h` 320-321), as `src/communication/AGENTS.md` step 1 requires.
- The name table (`network_common.cpp` 28-33), the histogram array (`network_histogram.hpp` 49, `.cpp` 132/158/209) and the `net_Requests[NET_SERVER_REQUEST_END]` table (`network_sr.c` 68) are all built from the same macro, or sized by `NET_SERVER_REQUEST_END`.
- The dispatch entry (`network_sr.c` 294-296) copies the flags of `NET_SERVER_LC_UPGRADE_INSTANCES_DOMAIN` (`CHECK_DB_MODIFICATION|IN_TRANSACTION`).
- Client (CS):
  - The request is `OR_ALIGNED_BUF(OR_OID_SIZE)` with `or_pack_oid`. The reply is `OR_ALIGNED_BUF(OR_INT_SIZE)`.
  - The server does `or_unpack_oid`, packs an int, and calls `return_error_to_client` before the data reply on error. This matches `slocator_upgrade_instances_domain` exactly.
  - If `req_error != 0` the client returns `ER_FAILED` (-1), and `er_errid()` is already set by `net_client_request`. Same pattern as the sibling.
- SA branch: `enter_server`, `xlocator_relocate_lobs`, `exit_server`. The null/OID_ISNULL check lives in the x-function (`locator_sr.c` 15167).
- Prototypes are in `network_interface_cl.h`, `network_interface_sr.h` and `xserver_interface.h`.
- Level 2/3. `reqlen` is unused as in the siblings, and `-Wno-unused` is set.

**boot_sr / transaction_transient.**
- `BOOT_LOB_TEMP_DIR_KEYWORD` is now defined only in `boot_sr.h` 48. Its uses are at `boot_sr.c` 2637, 3178 and 5546, and `heap_file.c` 15620. `heap_file.c` already includes `boot_sr.h` (55). No duplicate definition exists.
- `xtx_has_lob_locator` (`transaction_transient.cpp` 218-224) is a read of the thread's own tdes tree. `RB_EMPTY` exists at `rb_tree.h` 63. The file is in `cubrid/` and `sa/` (CMake 500). It is declared in the `.hpp`, reachable from `heap_file.c` through `log_impl.h` (`log_impl.h` 62), and heap_file.c is built only for SERVER/SA.

**heap_file.c / locator_sr.c, C-level.**
- Pairing is correct.
  - `heap_get_class_name` returns `strdup`; `free_and_init` is used (`heap_file.c` 11314). `heap_get_class_supers` uses `malloc`/`free_and_init` (`object_representation_sr.c` 699).
  - `heap_lob_owner_class` initialises `part.values=NULL`, frees with `db_seq_free` and re-NULLs. `or_class_get_partition_info` sets `values` only on success (3472-3520).
  - `heap_object_relocate_lobs` frees `atts_id` on every early return. `heap_relocate_workspace_lobs` always calls `heap_attrinfo_end` after a successful `heap_attrinfo_start` and frees the `repr` (`heap_classrepr_free_and_init`) before use of `attr_info`.
- Path buffers are bounded. `heap_lob_file_is_missing` checks the `snprintf` truncation. `heap_lob_path_is_under` reads `rel[len]` only after `strncmp` has proved `rel` has at least `len` chars. `heap_lob_path_relative` guards `es_base_dir[len-1]` with `len>0`.
- `xlocator_relocate_lobs`: all declarations that have initialisers sit at the top of the function, so no `goto exit` crosses an initialisation (C++ rule). `thread_p->no_supplemental_log` is saved and restored at `exit:`. Scan cache, attrinfo and fetch area are released on every error path.
- `locator_finalize_oos_record`: `received` is non-null whenever `from_workspace` is true. The caller at 7988 does `received.emplace()` for `from_copyarea||from_workspace`, and the insert caller passes `&received`. The release build does not rely on the `assert` at 6790.
- Nit (P3): `HFID hfid` in `heap_relocate_workspace_lobs` is initialised only on first use under `hfid_read`. A newer GCC `-Wmaybe-uninitialized` could flag `&hfid` passed as `const HFID*` at the `heap_lob_column_dir` call. The author's release `-Werror` build passed. Initialising with `HFID_SET_NULL` is cheap insurance.
- Nit (P3): `heap_lob_copy_to_column_dir` returns `ER_FAILED` with no `er_set` when `heap_get_class_name` returns NO_ERROR with a NULL name. That is the `ER_HEAP_NODATA_NEWADDRESS` case, which is cleared inside the callee. This is the same as base behaviour for the old `S_ERROR`.
- Nit (P3): `locator_relocate_lobs` (CS) returns `ER_FAILED` instead of the real `req_error`. This is the same as the sibling, and the real error stays in `er_errid()`.
- Not checked: the `heap_attrinfo_prepare_record(..., copy_lobs=false)` call inside `heap_prepare_record_keep_header` for stale-state interplay, beyond reading that all non-written values are in the READ state.

**Compile variants (by reading).**
- `locator_cl.c` and `execute_schema.c` are client-side code, so there is no SERVER/SA concern for the CS-only symbols.
- `slocator_relocate_lobs` and `xlocator_relocate_lobs` are built into libcubrid and libcubridsa through the normal lists.
- `-Wredundant-decls`, `-Wmissing-prototypes` and the unused-variable rules are satisfied. The two static forward declarations inside the INDENT-OFF block at `heap_file.c` 988 are not repeated.

## 3. Candidate findings

### C1 (P2) `mobj` use-after-free and lost UPDATE in `obt_apply_assignments` when a BEFORE trigger flushes a dirty LOB-class row and then re-reads it. NEW to this PR.
- **Location.** `src/object/object_template.c` 2518-2563 (`was_dirty`, `tr_before_object`, `object->decached` check, `pin = ws_pin(object,1)`) and 2579 (`mem = (char *) mobj + a->att->offset`). The trigger: `trigger_manager.c` 4969 (`do_flush_before_trigger()` before `pt_exec_trigger_stmt`) and `compile.c` 1724-1756 (`pt_set_trigger_obj_post` evaluates `new.x`/`old.x`/`obj.x` through the object accessor).
- **Mechanism.** `access_object` returns a raw `mobj` pointer. The row is not pinned during the BEFORE trigger (comment "set pin after before trigger").
  - Step 1: if the row is already dirty (`was_dirty == true`), `ws_clean` is skipped. `do_flush_before_trigger()` then calls `locator_all_flush()`. `locator_mflush` now decaches that unpinned dirty LOB-class instance (`locator_cl.c` 4782-4786). `ws_decache` frees the MOBJ and sets `mop->decached = 1` (`work_space.c` 2784-2827).
  - Step 2: the trigger action reads the same row through a path expression (`old.col`, `new.col`, `obj.col`). `au_fetch_instance` refetches through `locator_cache` (`locator_cl.c` 3667), which calls `ws_mop`. `ws_mop` resets `mop->decached = 0` (`work_space.c` 690-716), and `ws_cache` stores a new MOBJ.
  - Step 3: `obt_apply_assignments` tests `object->decached` (2539), which is now 0, so it does not refetch `mobj`. The local `mobj` still points to the freed block.
  - Step 4: the assignment loop does `mem = mobj + offset`, `obj_get_value(object, att, mem, ...)` for the AFTER-trigger old value (reads freed memory), and `obj_assign_value(op, att, mem, value)` (writes to freed memory). Then `ws_dirty(object)` marks the real (refetched) object dirty, so the flush writes the unmodified values. Result: heap use-after-free, plus the template's UPDATE is silently lost.
- **Why `decached` is not a reliable guard.** It is cleared by any `ws_mop(oid)` lookup, even one that does not cache an object. The correct condition is `mobj != object->object`, or pinning before the trigger.
- **Base behaviour.** In base only an explicit decache flush could free the object, so the heuristic was rarely wrong. The PR makes the decache routine for every unpinned dirty LOB-class instance (`locator_mflush` is also reached from `locator_all_flush`/`locator_flush_class` through `ws_map_dirty`).
- **Preconditions.**
  - The class has a LOB column and a BEFORE UPDATE trigger whose action or condition issues a statement and reads `obj.`/`old.`/`new.` attributes of the same row.
  - The row is dirty when the template starts. Reachable in two ways:
    1. C API or CAS cursor update: two `db_put`/`cci_cursor_update` calls on one object in READ COMMITTED. Both go through templates because the class has triggers (`object_accessor.c` 764-808). The first template leaves the row dirty, because a flush at its end happens only for uniques/fkeys/function keys/force_flush, or at RR and above (`object_template.c` 893-897, 2758).
    2. SQL multi-table UPDATE on the client path (a class with triggers) where one target row matches two source rows (`execute_statement.c` 9860-9990). The second tuple starts with a dirty row, because `check_uniques` is off and `do_flush_before_trigger` skips when `do_Unique_check_deferred > 0`.
  - Not reachable for a clean row. For a clean row `ws_clean` plus the `cleaned` refetch (2539) already handles it. `obj_delete` is safe because it pins before triggers (`object_accessor.c` 2186).
- **Probe (cheapest decisive).** Debug SA build, `csql -S`, with `MALLOC_PERTURB_=165` (or valgrind). Adjust the trigger syntax to the style in the TC `cbrd_27892`:
  ```
  create table t(id int, c int, b blob);
  create table s(k int, v int);
  create table lg(x int);
  insert into t values (1, 0, bit_to_blob(X'01'));
  insert into s values (1,10),(1,20);
  create trigger trg before update on t execute insert into lg values (obj.id);
  update t, s set t.c = s.v where t.id = s.k;
  ```
  The gdb check is a breakpoint at `object_template.c` 2563 (`pin = ws_pin (object, 1);`) printing `mobj == object->object`. Expected on head: it differs on the second tuple. A C-API variant is two `db_put` calls on one object. This is a source argument only (level 3) until run.
- **Impact.** Client-side heap corruption or a silent lost update on a COMMIT-able path, limited to LOB tables with BEFORE UPDATE triggers.
- **Fix direction.** Pin the instance across `tr_before_object` (as `obj_delete` does). Or refetch whenever `object->object != mobj` or `object->object == NULL`, instead of testing `object->decached`.

### C2 (P3) A pinned flushed instance keeps a stale LOB locator in the client cache. NEW, small.
- `locator_force` replies with descriptors only (`network_interface_cl.c` 717-790), and the client cache is validated by CHN only. A server-side relocation rewrites the stored locator without bumping a CHN the client could notice.
- A pinned instance is not decached (`locator_cl.c` 4782) and stays `ws_clean` with the old locator. It is normally re-dirtied and flushed again (`ws_dirty` at `object_template.c` ~2670), and that later flush decaches it. If the template errors before `ws_dirty`, a cached clean MOBJ with a stale locator remains.
- Impact is bounded, because the transaction normally rolls back to its savepoint. This is the same family as the PR's declared residual risk 1.

### C3 (P3) Behaviour change for client-held LOB handles on the template path. Documented in the PR Remarks (risk 2), noted for completeness.
`elo_read` reads `elo->locator` directly (`elo.c` 606-622), with no locator-table resolution. On the template path the file was not moved before this PR. After flush a pre-flush handle now hits ENOENT. Base already behaves this way on the server XASL path.

### C4 (P3) Minor hardening, not defects.
- The `link()` fallback list omits ENOSYS (FUSE) and EACCES (policy). Other filesystems that cannot link would fail the move where `rename()` would have worked.
- The EEXIST retry is unbounded in code. The Windows branch keeps replace semantics.
- `xlocator_relocate_lobs` never checks for interrupts. The PR declares this.

## 4. Shared-challenge answer

**Question:** can the post-flush decache (and PROMOTE flush-and-decache) free, invalidate or lose state of an object a caller still uses?

**Answer: mostly no, with one concrete yes (C1 above).**

**Yes, one chain.**
- `db_put`/`db_put` (or CAS cursor update twice), or a client multi-table UPDATE with a duplicate target row, on a LOB table with a BEFORE UPDATE trigger whose action reads `obj.`/`old.` attributes.
- Chain: `obt_update` → `obt_apply_assignments` (2518: `was_dirty` true, row unpinned) → `tr_before_object` → `execute_activity` → `eval_action` (`trigger_manager.c` 4969: `do_flush_before_trigger` → `locator_all_flush` → `locator_mflush` 4782-4786 decache) → `pt_exec_trigger_stmt` → `pt_set_trigger_obj_post` → `pt_eval_value_path` → object accessor refetch (`locator_cache` 3667 → `ws_mop` resets `decached`) → back at 2539 the guard is false → 2579 uses the freed `mobj`.
- This is a use-after-free of the MOBJ, plus lost dirty changes (the assigned values go to freed memory).
- PL/JDBC server-side: no workspace interaction found beyond this same client path.

**No for everything else. Decisive safety facts:**
1. `locator_mflush` decaches only after `locator_mem_to_disk` has serialised the row into the copy area (4745-4786). It touches `mop`, not `object`, afterwards (4786-4870). Dirty content is already captured in the area.
2. Code holding a raw MOBJ pins it, and the PR excludes pinned mops (`!WS_ISPINNED(mop)`, `locator_cl.c` 4782). Instances: `obj_set_att` (`object_accessor.c` 901), `obj_get` (1468), `obj_delete` (2186), and `obt_apply_assignments` during assignments (2488/2510/2563). Nested templates flush the pinned outer harmlessly, and it is re-dirtied at the end.
3. The only reader of a freed instance, `chn == WS_CHN(inst)` in `locator_internal_flush_instance`, is fixed at `locator_cl.c` 5104. A decached mop implies `tf_mem_to_disk` ran, so skipping the retry is right.
4. On flush failure the area's objects are re-cached from the disk-format copy and re-marked dirty (`locator_mflush_force`, `locator_cl.c` 4219-4231). Where the area is not forced (`WS_MAP_FAIL` in `ws_map_dirty`), base already leaves the objects `ws_clean`-marked but unflushed. Decache converts that to a refetch of the server version. The statement fails either way, and the savepoint abort follows.
5. INSERT: `ws_set_lock(mop, NULL_LOCK)` after decache (4789-4794) avoids fetching a decached insert with an unheld cached X lock. `locator_lock_nested` (`locator_cl.c` 1531-1536) holds only `oid` and the earlier `chn` across its flush, and then refetches.
6. Triggers: AFTER triggers use MOPs and re-read from the server. OLD for UPDATE comes from `a->old_value` or the template (`make_temp_object`), not from the decached instance. Deferred triggers handle decached mops through `its_deleted` (`trigger_manager.c` 6123-6131). `obj_delete` refetches `op->decached` (`object_accessor.c` 2231). The cleaned-row path is the only trigger path that refetches unconditionally.
7. Stale locators held by a client DB_VALUE still resolve on the server through the transaction's locator table by key. Only direct client reads of the old path fail (C3).
8. Partitions: `ws_update_oid_and_class` (`work_space.c` 1129-1169) does not dereference `mop->object`, so a decached UPDATE_PRUNE/INSERT mop is handled. `ws_decache` frees with the class the mop had at decache time.
9. PROMOTE: `sm_flush_and_decache_objects` decaches the promoted class's instances (it can decache a pinned instance too, but DDL statements run with no library call holding a pin). The class mops themselves are never decached, so `smclass`/`smsubclass` stay valid (`schema_manager.c` 6593-6645). Only MOPs are used after the call in `do_promote_partition_list`.
10. Deferred-free (`ws_Defer_free`) is not a general guard. It only covers server-down abort (`work_space.c` 139-141, 2896-2940).

## 5. Rejected hypotheses, unresolved questions, budget

**Rejected, with evidence:**
- link()/unlink() errno loss, wrong error code, path-buffer overflow, EEXIST infinite loop in practice, and a compile-guard mismatch: all covered above.
- `slocator_relocate_lobs` or `locator_relocate_lobs` buffer-size or ordering mismatch: they match the sibling, level 3.
- `NET_SERVER_LC_RELOCATE_LOBS` renumbering or histogram/name-table mismatch: not found.
- `-Werror` failures from `ENOTSUP || EOPNOTSUPP` or `goto` crossing initialisation: not found by reading.
- `elo_copy_with_prefix` double free or leak: none.
- A second unpinned MOBJ holder in `obj_get_att`, `obj_set_att`, `obj_delete`, `locator_lock_nested`: all pinned or value-copying.
- A use of a decached `object` inside `locator_mflush` after 4786: none.

**Unresolved / needs a runtime or concurrency view (not a defect claim):**
- PROMOTE: `sm_flush_and_decache_objects` calls `locator_flush_class`, which flushes through `ws_map_dirty` every dirty object, including class mops edited by the DDL in progress. I did not trace whether the server tolerates that intermediate class state. This is for the concurrency/recovery reviewers.
- The `xlocator_relocate_lobs` loop revisits newly created MVCC versions only through the `heap_lob_path_is_under` skip. I did not verify this against `xlocator_lock_and_fetch_all`'s scan ordering.
- The recovery/WAL meaning of moving or copying LOB files (rollback of `PERMANENT_CREATED` or `PERMANENT_DELETED` states) is out of my slice.

**Budget:** roughly 120 tool calls, within the ~150 target. C1 is the only candidate needing coordinator execution (probe above).