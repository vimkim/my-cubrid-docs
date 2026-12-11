CONCURRENCY / MVCC / CLIENT-WORKSPACE reviewer report: CUBRID/cubrid#8914 (CBRD-27892)

## 1. Pinned identity, scope, coverage

- Worktree /home/vimkim/gh/cb/CBRD-27892 is clean. HEAD is 3afbd7dbb4caca8eb44755a009ca82c2d128ca32 and merge-base is bb59e59b4f2906847434e6340507b5b8185ca310. I re-checked both after the host restart (`git rev-parse HEAD`, `git status --short` is empty, `git merge-base`).
- I read the PR body (pr.json), the brief, and reviewers.md (shared method, Concurrency role, candidate record).
- **Assigned paths:** src/transaction/locator_cl.c (locator_mflush decache, locator_internal_flush_instance), src/query/execute_schema.c (do_promote_partition_list), src/transaction/locator_sr.c (xlocator_relocate_lobs, locator_finalize_oos_record), src/transaction/transaction_transient.cpp/.hpp (xtx_has_lob_locator), src/communication/network_interface_sr.cpp, network_interface_cl.c and network_sr.c (relocate request).
- **Other code I read outside the diff to decide impact:**
  - object_template.c: make_template, access_object, obt_apply_assignments, obt_update_internal, make_temp_object.
  - object_accessor.c: obj_delete, obj_set_att, obj_get_att, obj_get_value, get_object_value, obj_assign_value.
  - trigger_manager.c: eval_condition, eval_action, execute_activity, tr_execute_activities, tr_before_object, its_deleted.
  - compile.c (pt_exec_trigger_stmt, pt_set_trigger_obj_post), parse_evaluate.c (pt_eval_path_expr), name_resolution.c (pt_eval_value_path).
  - work_space.c: ws_decache, deferred free, ws_mop decached reset, ws_clean, ws_pin, ws_update_oid_and_class, ws_cull_mops.
  - locator_cl.c: locator_mflush_force, locator_flush_* family, locator_all_flush, locator_cache_have_object.
  - locator_sr.c: xlocator_force, xlocator_lock_and_fetch_all, locator_has_isolation_conflict.
  - heap_file.c: heap_relocate_workspace_lobs, heap_object_relocate_lobs, helpers.
  - elo.c (elo_copy_with_prefix, elo_delete, elo_read), execute_statement.c (update paths, do_flush_before_trigger), schema_manager.c (sm_flush_and_decache_objects), set_object.c (set_get_setobj), object_primitive.c (getmem copy semantics), load_sa_loader.cpp (pins), cas_execute.c (ux_oid_put).
- **Coverage:** complete at source level for the assigned slice. Every safety fact is level 2–3 and unproven at runtime: under the brief I ran no builds or DB.

## 2. Checked invariants and safety facts

- **I1. No caller keeps using a freed instance MOBJ after a flush decaches it. VIOLATED, see CF-1.**
  - Pinned objects are skipped (`decache_lob = !WS_ISPINNED`, locator_cl.c:4782). obt_apply_assignments pins at once on the no-trigger path (object_template.c:2488) and the INSERT path (2510).
  - The UPDATE path with a BEFORE trigger does not pin across tr_before_object (2531). It re-fetches only when `object->decached || cleaned` (2539).
  - `decached` is reset to 0 by any re-fetch through ws_mop (work_space.c:690-716, reached from locator_cache_have_object at locator_cl.c:3667). Level 3.
- **I2. A dirty change is not lost when a batch fails after decache.** Holds.
  - On error, locator_mflush_force re-caches every object from the copy area and marks it dirty (locator_cl.c:4213-4227, `locator_cache(... locator_mflush_set_dirty)`).
  - The server batch runs in a top operation that is aborted on error (locator_sr.c:9696, 9946). Level 2.
  - A map failure before the force (for example class lock timeout in locator_fetch_class) loses decached objects. Base loses them the same way: ws_clean resets dirty before the force (locator_cl.c:4796-4799). Pre-existing, no change in effect.
- **I3. Only instances are decached; class objects are not.** Holds: decache_lob is computed only in the instance branch (locator_cl.c:4757-4782). Level 2.
- **I4. MOPs survive a decache, and DB_VALUE copies and set references stay valid.** Holds.
  - ws_decache keeps the MOP (work_space.c:2776-2828). Culling needs `released` (work_space.c:1439-1470).
  - getmem copies by default (object_primitive.h:162, object_primitive.c:5708-5720).
  - Set references re-locate through their owner (set_object.c:2184-2187).
  - The trigger temp MOP holds the template, not a MOBJ (object_template.c:3025-3053). Level 2.
- **I5. Partition re-OID of a decached MOP is safe.** Holds: ws_update_oid_and_class does not touch mop->object (work_space.c:1129-1170). Level 2.
- **I6. The locator_internal_flush_instance retry no longer reads freed `inst`.** Holds.
  - It now checks `inst_mop->object != NULL` (locator_cl.c:5102-5105).
  - tf_mem_to_disk increments the CHN (transform_cl.c:860/904), so a flushed, still-cached object never retries. Level 2.
- **I7. PROMOTE runs with no concurrent accessor of the promoted class.** Holds.
  - dbt_edit_class takes SCH_M on the partition (execute_schema.c:8401); the ALTER takes SCH_M on the root.
  - xlocator_lock_and_fetch_all asks for SCH_M again, which is already held (locator_sr.c:14692-14693).
  - Vacuum takes no locks, but it only cleans versions; the MVCC update keeps the OID, so the scan from last_oid does not revisit rows. Level 2.
- **I8. The PROMOTE flush-and-decache frees no MOBJ that is still in use.** Holds.
  - The ALTER savepoint already ran locator_all_flush (execute_schema.c ~1349 → transaction_cl.c:1182-1185), so the flush is effectively a no-op.
  - do_promote_partition_list holds no instance MOBJ, and smsubclass is not used after do_promote_partition. Level 2.
- **I9. No page latch is held during the PROMOTE file copy.** Holds.
  - The copy runs before locator_attribute_info_force (heap_file.c:25944 then 25960+).
  - The fetch scan cache ends on every call. Level 2.
- **I10. Older snapshots still read relocated rows.** Holds: the MVCC update (UPDATE_INPLACE_NONE, heap_file.c:25960-25964) keeps the previous version. Modify and locking-read cases are in CF-3. Level 2.
- **I11. xtx_has_lob_locator touches only state its own transaction owns.** Holds.
  - Only the thread serving the transaction's request uses tdes->lob_locator_root.
  - It is called only on the xlocator_force path with !LOG_CHECK_LOG_APPLIER (locator_sr.c:6788-6791), the same pattern as xtx_find_lob_locator. RB_EMPTY is a pointer check.
  - Nested PL/method callbacks are sequential: the outer worker is blocked while they run. Level 2.
- **I12. The slocator_relocate_lobs error path is standard.** It is the same shape as slocator_upgrade_instances_domain: return_error_to_client, then the packed int (network_interface_sr.cpp:10561-10590).
  - The request flags are CHECK_DB_MODIFICATION | IN_TRANSACTION (network_sr.c:294-296). There is no interrupt check (declared).
  - The server does no authorization check. This matches upgrade_instances_domain, so it is an observation, not a finding.

## 3. Candidate findings

### CF-1. Use-after-free of the instance MOBJ in obt_apply_assignments (BEFORE UPDATE trigger window) → silent lost update or heap corruption

- **Status:** NEW exposure from this PR. The latent `decached`-flag heuristic is in base, but base never decached on an ordinary flush. Proposed priority **P1**.
- **Location:**
  - locator_cl.c:4782/4786: the new `decache_lob` frees any dirty, unpinned instance of a LOB class on every flush.
  - Consumer: object_template.c:2518-2539 (heuristic), 2563 (pin), 2579 (`mem = mobj + offset`), 2597/2614/2671 (read and write through `mem`).
- **Preconditions:**
  1. The class has a BLOB/CLOB attribute.
  2. The class has a BEFORE UPDATE trigger whose action is a statement that references `obj.<attr>`.
  3. The row being updated through a client template is already dirty when its template starts (`was_dirty`), so `cleaned == false`. That happens when an earlier client template changed the row without a flush: READ COMMITTED (the CUBRID default), the assigned columns not unique, no FK or function key on them, not partitioned, not ODKU (object_template.c:2753-2766, 891-898; execute_statement.c:9056-9060).
- **Call chain:**
  1. obt_apply_assignments: `was_dirty` is true (2518). access_object sets `mobj = A` (2054). There is no ws_clean (2522-2529).
  2. tr_before_object (2531) → eval_action → **do_flush_before_trigger** (trigger_manager.c:4969) → locator_all_flush (execute_statement.c:18755) → locator_mflush: the row is dirty, unpinned and in a LOB class → ws_decache frees A and sets decached=1 (locator_cl.c:4786-4788; work_space.c:2796, 2827). There is no deferred free outside a server-down abort (work_space.c:2837-2845).
  3. pt_exec_trigger_stmt (trigger_manager.c:5065) → pt_set_trigger_obj_post evaluates `obj.<attr>` (compile.c:1880, 1735-1746) → pt_eval_path_expr → **db_get(obj, …)** (parse_evaluate.c:301) re-fetches the row → locator_cache_have_object → ws_mop **resets decached=0** (work_space.c:716) and the MOP now holds new memory B.
  4. Back in obt_apply_assignments: `object->decached == 0 && !cleaned`, so there is no re-fetch (2539). Pin (2563). `mem = A + offset` (2579).
  5. obj_get_value (2597/2614: AFTER-trigger old values, LOB old value for db_elo_delete) reads freed A. obt_apply_assignment → obj_assign_value → setmem **writes into freed A** while the bound bit is set on B (object_accessor.c:698-705).
  6. ws_dirty (2678). The flush serializes B, which lacks the assignment. Result: the update is lost, or the heap is corrupted or the client crashes (csql/CAS).
- **Reachable SQL path:** a BEFORE UPDATE trigger on t updates another row of t, so that row is dirty before its own outer template.
  - The nested client update leaves the row dirty: RC, has_trigger, and no flush at the end (execute_statement.c:9787-9797, 9912-9931).
  - When the outer loop reaches that row, make_template sees `was_dirty` and skips ws_clean (object_template.c:844-855).
- **Driver/C API path:** two template updates of the same OID in one transaction (C API `db_put` → obj_set_att uses templates when there are triggers, object_accessor.c:787-799; CCI/JDBC `oid_put` / updatable ResultSet → ux_oid_put → dbt_edit_object, cas_execute.c:4216-4257), with a single BEFORE UPDATE trigger that references `obj.*`.
- **Violated invariant:** a MOBJ held across code that can flush must be pinned or re-derived. make_template's own comment says caching the memory pointer unpinned is "Dangerous" (object_template.c:857-860). The PR comment at locator_cl.c:4781 assumes in-use objects are pinned; this window is in use but not pinned.
- **Why base is safe:** the same flush in base only did ws_clean (no free), so A stayed valid and was the object the trigger re-read.
- **Probe A (SQL, decisive with gdb or valgrind):** run on a head debug build in CS mode, then on base:

      CREATE TABLE t (id INT PRIMARY KEY, x INT, y INT, b BLOB);
      INSERT INTO t (id, x, y) VALUES (1, 0, 0), (2, 0, 0);
      CREATE TRIGGER t_bu BEFORE UPDATE ON t EXECUTE UPDATE t SET y = y + 1 WHERE id = obj.id + 1;
      COMMIT;
      UPDATE t SET x = x + 10;
      COMMIT;
      SELECT id, x, y FROM t ORDER BY id;

  - Expected (base): (1,10,0), (2,10,1).
  - Failing (head): (2,0,1) (lost update), a crash, or a malloc abort.
  - The visible symptom depends on the allocator: if B reuses A's address, the result looks correct. Use one of these deterministic checks:
    - Run csql under `valgrind` and look for "Invalid write ... obj_assign_value/mr_setmem_int" with the free stack ws_decache ← locator_mflush ← locator_all_flush ← do_flush_before_trigger.
    - Run it under gdb with `break object_template.c:2563` and print `mobj`, `object->object`, `object->decached` and `cleaned`. Head shows, for row 2, `mobj != object->object`, `decached == 0`, `cleaned == 0`. Base shows them equal.
- **Probe B (driver):** with autocommit off, call `cci_oid_put` (or JDBC updatable ResultSet `updateRow`) twice on one OID of a LOB table that has `BEFORE UPDATE ... EXECUTE INSERT INTO log VALUES (obj.id)`. Commit and check that the second put's value persisted.
- **Impact:** silent loss of committed UPDATE values, client-side heap corruption or crash, and possibly db_elo_delete on a garbage locator when the assigned column is a LOB.
- **Fix direction:**
  - In obt_apply_assignments, after tr_before_object, re-fetch when `object->object != mobj`, or always re-derive `mobj` with `au_fetch_instance_force` whenever trstate != NULL, instead of trusting `object->decached`.
  - Or restrict decache_lob so that it does not touch an object whose memory is borrowed. The first option is minimal and also closes the base latent hole.
- **Evidence level:** 3 (complete source path). Unproven at runtime. Coordinator replay: pending.

### CF-2. A pinned object flushed and relocated keeps a stale client locator; client LOB reads before the next flush fail with ENOENT

- **Status:** NEW and narrow. Proposed priority **P3**.
- The server moves (link+unlink) the client's `ces_*` source (heap_file.c:15769-15785). The pinned object keeps the old locator (locator_cl.c:4781).
- elo_read and elo_size use `elo->locator` directly with no real_locator mapping (elo.c:587, 616). A client read of that LOB before the re-flush fails. The re-flush itself copies from real_locator: the declared leak, value correct.
- **Reach:** the C API nested-template window. The outer object is pinned during the assignment loop, and a nested template's unique/FK flush runs locator_flush_instance → ws_map_dirty (object_template.c:2645-2653, 2753-2763).
- The obj_delete BEFORE DELETE pin (object_accessor.c:2182-2187) is benign, because the row is then deleted.
- The PR declares only the copy leak for this case, not the stale read.
- **Probe:** a C API nested template that assigns a LOB to the outer object and creates a nested object that has a unique attribute. After obt_update, call `db_elo_read` on the outer object's LOB before commit. Expected: content; failing: ES file-not-found.
- **Fix direction:** have the server return relocated locators, or decache after unpin.
- **Evidence level:** 2–3.

### CF-3. The -1158 RR conflict is as declared, plus locking reads

- **Status:** clarification, proposed priority **P3**. Not worse than declared in substance.
- The relocation is an MVCC update. locator_has_isolation_conflict raises ER_MVCC_SERIALIZABLE_CONFLICT (-1158, error_code.h:1486) for RR/SERIALIZABLE snapshots older than the PROMOTE commit on any lock-and-get of such rows (locator_sr.c:15992-16027, called from locator_lock_and_get_object_internal at 16279).
- It therefore also hits `SELECT … FOR UPDATE` and client fetch-for-update, not only UPDATE/DELETE.
- It does not affect:
  - plain reads: the snapshot follows the previous version;
  - READ COMMITTED transactions;
  - transactions that start after the PROMOTE commit;
  - rows with NULL LOBs, LOBs already in their column directory, or files outside the LOB base path (heap_file.c:25898-25925).
- Any column update of a relocated row conflicts, not only a LOB-column update.
- **Probe:** the PR's repro-promote-rr variant with `SELECT … FOR UPDATE` instead of UPDATE. Expected on head: -1158.

## 4. Shared-challenge answer (independent)

**Yes.** The post-flush decache in locator_mflush can free a MOBJ that a caller still uses. The concrete chain is CF-1:

obt_update_internal → obt_apply_assignments (UPDATE event, BEFORE trigger, row already dirty) → tr_before_object → eval_action → do_flush_before_trigger → locator_all_flush → locator_mflush → ws_decache (A freed) → pt_exec_trigger_stmt → pt_set_trigger_obj_post → pt_eval_path_expr → db_get (re-fetch resets `decached`) → back in obt_apply_assignments the re-fetch is skipped → obj_assign_value writes into freed A → the assignment is lost from the flushed record.

It is reachable from plain SQL (a BEFORE UPDATE trigger chain on the same LOB table, default RC isolation) and from C API `db_put` and CCI/JDBC `oid_put` / updatable ResultSet. It does not depend on LOB values being assigned; the class only needs a LOB attribute.

Paths where I found **no** use-after-free, with the deciding fact:
- **Templates with no trigger, and INSERT with BEFORE trigger:** pinned before the memory is used (object_template.c:2488, 2510).
- **Common SQL UPDATE with BEFORE trigger** (row not dirty beforehand): `cleaned` forces a re-fetch (2522-2529, 2539).
- **AFTER triggers:** only the MOP and template copies are used after unpin.
- **OLD/NEW:** the temp MOP holds the template; old values are DB_VALUE copies.
- **obj_delete:** pinned through BEFORE triggers.
- **Partitions:** ws_update_oid_and_class is safe on a decached MOP.
- **ODKU:** force_flush decaches at the end, so the next touch is a clean re-fetch.
- **REPLACE and MERGE:** they use the same template paths. MERGE or multi-table UPDATE that matches the same row twice may reach the was_dirty precondition; not probed.
- **Cursors and sets:** copies, and owner re-location.
- **PL/JDBC server side:** runs SQL through the same client; the only MOBJ-holding window found is CF-1. SP calls in trigger conditions/actions also flush (trigger_manager.c:4784, 4969).
- **PROMOTE flush-and-decache:** no instance MOBJ is held, and the ALTER savepoint has already flushed.

On the "wrong LOB locator served from cache" part: unpinned objects are re-fetched after decache. The stale case is limited to pinned objects (CF-2).

## 5. Rejected hypotheses, unresolved questions, budget

**Rejected (evidence in §2):**
- UAF in the locator_internal_flush_instance retry: fixed (I6).
- Lost dirty state on a mid-batch force error: recovery re-caches the objects (I2). The map-fail-before-force loss is pre-existing and equivalent to base.
- Class-object decache (I3).
- ws_map iteration break: the same pattern as the existing decache and delete paths.
- MOP GC (I4).
- PROMOTE concurrent access, deadlock, Halloween revisit, latch held during copy (I7, I9).
- PROMOTE UAF (I8).
- xtx_has_lob_locator data race (I11).
- Older-snapshot read visibility (I10).
- Vacuum: the PROMOTE update is an ordinary MVCC update with old versions in the log; vacuum removes no LOB files.
- Supplemental-log flag: restored on every exit (locator_sr.c xlocator_relocate_lobs `exit:`).
- No system catalog class has a LOB attribute, so catalog flush paths (sp_catalog, histogram, trigger objects) are unaffected.
- NULL_LOCK after an inserted object is decached: harmless. The server holds no insert lock (locator_insert_force takes only class IX), and a temp-OID re-cache after an error re-flushes first (locator_cl.c:1533).

**Unresolved:**
- Whether CUBRID multi-table UPDATE or MERGE processes duplicate target OIDs. If it does, CF-1 is also reachable with no trigger chain beyond one BEFORE trigger.
- Runtime confirmation of CF-1 and CF-2: probes above.

**Budget:** about 110 tool calls in one focused pass. I ran no builds or DB.
