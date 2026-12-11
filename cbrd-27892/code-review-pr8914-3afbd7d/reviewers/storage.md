STORAGE / HEAP-RECORD and PERFORMANCE review of CUBRID/cubrid#8914 (CBRD-27892). Read-only source review. No build, no DB run, no probe executed.

## 1. Pinned identity, scope, coverage

- Worktree /home/vimkim/gh/cb/CBRD-27892: `git rev-parse HEAD` = 3afbd7dbb4caca8eb44755a009ca82c2d128ca32; `git merge-base HEAD bb59e59b4f2906847434e6340507b5b8185ca310` = bb59e59b4f2906847434e6340507b5b8185ca310; `git status --short` is empty.
- Assigned:
  - src/storage/heap_file.c (all hunks except locator-state rollback), plus heap_file.h.
  - src/transaction/locator_sr.c (locator_finalize_oos_record, xlocator_relocate_lobs).
  - The performance claims.
  - The shared challenge question.
- Inspected, beyond the assigned files:
  - diff.patch (all of it) and the PR body.
  - src/transaction/transaction_transient.cpp, src/object/elo.c, src/object/lob_locator.cpp/.hpp.
  - src/storage/es_posix.c, es.c.
  - src/storage/heap_oos.cpp (needs_record_preparation, finalize_record).
  - src/base/object_representation_sr.c (or_mvcc_get_header/set_header).
  - src/object/object_template.c (obt_apply_assignments).
  - src/transaction/log_manager.c and transaction_sr.c (topop abort, partial abort, commit order).
  - The locator_sr.c force paths: xlocator_force at about 9690-9800, multi-update at about 8889, repl_force at about 9497.
- Coverage: complete for the assigned slice. Partial for client-side locator_cl.c decache and execute_schema.c (outside my slice; only used for context).

## 2. Checked invariants and safety facts (file:line, evidence level)

Evidence levels: 2 = source locations, 3 = full path argument. No level 4 or 5 evidence exists because no execution was allowed.

**S1. heap_prepare_oos_record behavior is unchanged for OOS (level 3).**
- Base logic: attrinfo_start, then read_dbvalues, then prepare_record(copy_lobs=false), then header fix-up (repid, HAS_OOS flag recomputed, or_mvcc_set_header, set_record_length), then attrinfo_end.
- Head, heap_file.c:15515-15556: the same statements, moved into heap_prepare_record_keep_header. Every error path still reaches heap_attrinfo_end in the caller (15554).
- Same error-code mapping (`er_errid () == NO_ERROR ? ER_FAILED : er_errid ()`). The same function is used on both sides, so it is byte-identical for the OOS path.

**S2. Rebuilt record is byte-correct, including the MVCC header and the area (level 3).**
- heap_attrinfo_transform_to_disk_internal reserves `inline_size_after_oos += OR_MVCC_MAX_HEADER_SIZE - OR_MVCC_INSERT_HEADER_SIZE` (heap_file.c:16394).
- So or_mvcc_set_header (object_representation_sr.c:4427-4455) can grow the header to ins_id, del_id and prev_version_lsa without overflowing `area_size`. Its only failure path is `assert(false)` plus ER_FAILED.
- The rebuild uses copy_lobs=false (LOB_FLAG_EXCLUDE_LOB) and reuse_oos_stubs=false (heap_file.h:604). So there is no second LOB copy (the dbvalue_to_recdes and variable_to_disk copy branches need INCLUDE_LOB and HEAP_WRITTEN_ATTRVALUE, heap_file.c:15271 and 16164). The value is marked HEAP_WRITTEN_LOB_ATTRVALUE at 15790, which both branches ignore.
- A relocated record flows through the normal OOS planner. A row that grows by about 15-20 bytes per LOB locator (the column-dir prefix is longer) and crosses the inline threshold is demoted to OOS by heap_attrinfo_determine_disk_layout (heap_file.c:16376). It is not stored oversize.
- Hypothesis "relocated record exceeds OOS threshold and is stored wrongly" is rejected.

**S3. locator_finalize_oos_record flow (level 3).**
- locator_sr.c:6770-6818.
- The header is validated first: heap_oos_needs_record_preparation calls validate_disk_record when the header is invalid (heap_oos.cpp:119-123). Relocation decodes the record only after that.
- Relocation runs only for `from_workspace && !LOG_CHECK_LOG_APPLIER` (6788).
- `received` is non-null on both call sites:
  - locator_insert_force passes `&received`, a stack object.
  - locator_update_force does `received.emplace ()` when `from_copyarea || from_workspace` (locator_sr.c:7986-7991).
- `relocated` makes `pending = received`, so heap_oos_finalize_record sees a prepared record owned by `received` (heap_oos.cpp:192-199).
- When `!needs_preparation && !relocated`, heap_oos_begin_insert_publication is still called (6812). When relocation rebuilt the record, the rebuild itself begins publication (heap_file.c:15481).
- Partition move: locator_update_force returns through locator_move_record (7970), which calls locator_insert_force with from_workspace. The relocation is then done against the destination partition, so the owner is the root. The old row delete in a move does not touch LOB files, because locator_delete_lob_force has a single caller (the FK cascade, locator_sr.c:6274).

**S4. heap_relocate_workspace_lobs ownership and lifetime (level 3).**
- heap_file.c:15682-15809.
- classrepr is freed on every path (15718). attr_info is ended on every path after a successful heap_attrinfo_start (15807). The only early returns are before the start.
- On failure, dbvalue is untouched: meta_data is restored (15424-15428) and new_meta_data is freed on all three failure returns in heap_lob_copy_to_column_dir (15406-15423).
- `value->state = HEAP_WRITTEN_LOB_ATTRVALUE` is set only after a successful copy (15790).

**S5. The "no extra work without LOB locators" claim (level 3, from code).**
- Verified: heap_file.c:15703 returns before heap_classrepr_get when `xtx_has_lob_locator` is false. It is a TDES lookup plus RB_EMPTY, O(1) (transaction_transient.cpp:213-223).
- Caveat: the gate is per transaction, not per LOB. Any entry (TRANSIENT_DELETED from any delete, or PERMANENT_CREATED from one insert) switches on one classrepr get/free for every later client-flush row of every class until commit. For a LOB class it also adds a full-row attrinfo_start plus read_dbvalues (O(row size)) and an RB-tree lookup per LOB value.
- This agrees with the author's measured +4.8 percent server instructions for a LOB table. No regression was observed for non-LOB tables.

**S6. The move is single-owner only (level 3).**
- Move happens when:
  - state is TRANSIENT_CREATED (heap_file.c:15739, then elo_copy_with_prefix TC branch, elo.c:402), or
  - state is PERMANENT_CREATED, the path is under a top-level ces_ directory, and `strcmp (real_locator, elo->locator) == 0` (15769-15773).
- A client copy (obt_apply_assignments, object_template.c:2641) creates a distinct ces file per assignment. After the first move, `lob_locator_change_state (K, P1, PC)` makes real_locator differ from any other elo that carries the same key. Any later elo with that key therefore takes the copy path (elo.c:448-471, copy from real_locator).
- So the same LOB value in two rows or columns cannot lose its file through a move.

**S7. heap_lob_path_relative and the related helpers (level 2-3).**
- heap_file.c:15561-15585, 15587-15594, 15617-15621.
- Trailing separator: handled (`es_base_dir[len-1] == PATH_SEPARATOR`).
- Prefix collisions:
  - '/a/lob' vs '/a/lob2/x' gives NULL, because path[len] is '2'.
  - Dir "5633_0_5632_0" vs "…_10/…": is_under requires `rel[len] == '/'`.
- Two-depth layout: CUBRID_OWFS_POSIX_TWO_DEPTH_DIRECTORY is never defined (grep over the CMake files and src shows only es_posix.c uses). So that branch is dead code, and the absolute-path reduction only applies to user data such as loaddb absolute paths.
- heap_lob_path_is_temporary uses the same "ces_" keyword as boot's fileio_lob_remove_matching_dir (boot_sr.h:48; boot_sr.c:2637, 3178, 5546).

**S8. Move via link/unlink (level 2-3).**
- es_posix.c:873-961.
- EEXIST leads to retry with a new unique name (es_get_unique_name always changes).
- If unlink(src) fails after link, dst is removed and errno is preserved.
- EXDEV is not in the rename fallback list. It fails in the same way as the old rename().
- elo.c:402-428: allocation now precedes the move, so the failure path cannot delete the only copy.

**S9. heap_lob_owner_class (level 2-3).**
- Allocation and ownership:
  - part.values is db_seq_free'd.
  - supers (malloc in orc_superclasses_from_record) is free_and_init'd.
  - The "no superclasses" path leaves super_count = 0, as initialised.
- The root resolves to itself.
- Cost: heap_class_get_partition_info does a PEEK read of the class record page (heap_file.c:13858), and heap_get_class_supers does another. Each LOB value copied costs 1 to 2 extra class-record reads, plus the pre-existing get_class_name and get_class_hfid. No new latch-ordering issue: the same kind of reads were already in this position and no page latch is held there.

**S10. xlocator_relocate_lobs (level 3).**
- Structure matches xlocator_upgrade_instances_domain (locator_sr.c:14958-15122): fetch area freed per batch and at exit, attr_info cleared per row, scan cache ended on every path, no_supplemental_log restored at `exit:`.
- Row lock: X lock per row. Snapshot: the dirty snapshot (guarded by SCH_M).
- Update path: locator_attribute_info_force with lock_policy LOCATOR_LOCK_AT_SELECT takes the heap_get_last_version branch (locator_sr.c:10085-10096). The assert that the X lock is held holds because xlocator_lock_and_fetch_all took X_LOCK.
- reuse_oos_stubs is true (pruning_type is DB_NOT_PARTITIONED_CLASS, MVCC op, locator_sr.c:10187), so OOS columns the relocation does not assign keep their stubs.
- The MVCC update keeps the OID, so indexes are not re-keyed.
- atts_id is freed on every path. It is non-NULL only after an allocation, so the `n_atts_id == 0` return does not leak.
- There is no interrupt check in the loop (declared by the author).

## 3. Candidate findings

### F1 (proposed P2, shared challenge "yes"; mostly pre-existing, exposure widened by this PR)

**Failure.** A LOB_TRANSIENT_DELETED mark made by a statement that is later partially rolled back survives the rollback. At COMMIT the file is unlinked, although the committed (rolled-back-to) row version still points to it. A later read gives "External file ... was not found" (data loss).

**Location.**
- transaction_transient.cpp:456-470: in the rollback branch, `need_to_delete` excludes `LOB_TRANSIENT_DELETED` (line 464), and the entry is removed only `if (need_to_delete)` (line 471). A TD entry created in the rolled-back statement has no `prev`, so the pop loop (434-460) does nothing, and the entry stays.
- Commit: lines 425 and 482-486. A non-PC entry gets `es_delete_file (entry->top->locator)` for TD, or vacuum_notify_es_deleted for PD. This happens before the commit record is appended (log_manager.c:5503-5511).
- Where the TD entry comes from: elo_delete, NOT_FOUND state, `lob_locator_add (..., LOB_TRANSIENT_DELETED)` (elo.c:550-551).
  - Client: obt_apply_assignments, `db_elo_delete (old)` (object_template.c:2624).
  - Server: heap_attrinfo_set_uninitialized (heap_file.c:14625-14650) and heap_attrinfo_delete_lob.

**What this PR changes.**
- Base, client-template path: the row keeps the ces locator whose key is the entry key. A later delete finds the entry in state PC and moves it to PD with a saved previous state (`change_state` pushes a savepoint entry). A partial rollback pops it back to PC, which is safe.
- Head: after relocation the stored locator has a new key K', and no entry is keyed K' (change_state only rewrites entry K's `locator`). The relocated, in-transaction-created LOB therefore looks like an old committed LOB (state NOT_FOUND). A later delete creates a TD entry, which survives a statement-level rollback.
- Base had the same hole for LOBs committed in earlier transactions, and for server-path LOBs that were moved (same key change in elo_copy_with_prefix). This PR widens it to client-created-in-this-transaction LOBs, which were protected before.

**Preconditions.**
1. Explicit transaction (autocommit off).
2. The row's LOB was created and stored earlier in the same transaction by a client-template flush (trigger, view, ODKU, partitioned table, etc.).
3. A later statement replaces or deletes that LOB (the old elo is deleted, giving a TD entry) and then fails after that point. Example: a multi-row UPDATE where a later row violates a unique index, or an AFTER trigger error. The statement is rolled back to its savepoint (the update statements use tran_system_savepoint plus tran_abort_upto_system_savepoint, execute_statement.c:9793-9900).
4. The user then commits.

**Violated invariant.** A committed row must not reference a deleted LOB file. The delete mark must be undone by partial rollback.

**Fix direction.** In tx_lob_locator_clear's partial-rollback branch, remove or revert TRANSIENT_DELETED entries with `savept_lsa >= rollback lsa`, since they have no previous state to pop. Alternatively keep tracking the relocated file by giving it an entry for its new key, so a later delete goes PC to PD with a savepoint stack.

**Probe (coordinator, cheapest).** csql in CS mode, autocommit off, on both base and head:
```
CREATE TABLE t(id INT PRIMARY KEY, b BLOB);
CREATE TRIGGER ti BEFORE INSERT ON t EXECUTE PRINT 'i';
CREATE TRIGGER tu BEFORE UPDATE ON t EXECUTE PRINT 'u';   -- forces the client template path
INSERT INTO t VALUES (1, BIT_TO_BLOB(X'AA'));
INSERT INTO t VALUES (2, BIT_TO_BLOB(X'BB'));
UPDATE t SET id = 9, b = BIT_TO_BLOB(X'CC') WHERE id IN (1,2);   -- one row succeeds, the other hits the unique violation, statement rolled back
COMMIT;
SELECT id, BLOB_TO_BIT(b) FROM t ORDER BY id;
```
- Expected correct: (1,AA) and (2,BB).
- Predicted failure on head: one row gives "External file ... was not found".
- Control A, base, same script: no failure predicted, because the LOBs stay tracked as PC.
- Control B, base and head: commit the two INSERTs first in an earlier transaction, then run the failing UPDATE in a new transaction. Failure is predicted on both, which would show the mechanism is pre-existing.
- Also check `ls $CUBRID_DATABASES/<db>/lob/*/` for the removed file after COMMIT.

Evidence level 3 (full source path). Unproven by execution.

### F2 (P3, performance and scalability, NEW but declared in part)

- Per-row cost in a transaction that holds any LOB locator entry (S5).
- PROMOTE (xlocator_relocate_lobs) X-locks and fetch-COPYs every row of the promoted table when it has any LOB attribute, even if no row needs relocation. read_dbvalues also reads OOS payloads of rows with OOS columns.
- The author declared the full-scan cost for PROMOTE, but not the OOS read or the per-row X lock growth. Lock escalation may occur. Not measured.
- Fix direction: skip rows cheaply by checking only the LOB column offsets, and do not read OOS values.

### F3 (P3, robustness, pre-existing quirk, low impact)

- tx_lob_locator_clear rename-back (transaction_transient.cpp:453) calls `es_rename_file (top->locator, meta_name, savept->locator)`.
- In xes_posix_rename_file the third argument is an out parameter. es_rename_path computes the destination from the directory of the current (moved) path, and meta_name carries a leading '/', so the file is renamed inside the column directory and does not return to ces_. `savept->locator` is overwritten with that path.
- This is harmless to correctness, because the entry then tracks the real file and the copy path reads real_locator. It does mean the "restore" does not restore the old name.
- Other consequences:
  - A topop abort followed by a retry flush of the same stale client elo takes the copy path, so one extra column-dir copy per retry stays as an orphan until DROP or TRUNCATE. This is the same class as the author's "pinned object re-flush leaves a copy" remark.
  - If the topop's LSA equals the statement savepoint's LSA (no log record in between), the entry change is not pushed (`LSA_LT (top->savept_lsa, last_lsa)` is false in change_state), and a topop abort then deletes the moved file and the entry (LSA_GE true at 464). A later reuse of the stale client elo, such as ODKU `VALUES(blob)`, gets ENOENT. This is a statement error, not silent loss. Base has the same LSA-coincidence behavior for ces files.

### Observations (not findings)

- heap_file.c:15764 `heap_lob_column_dir (&hfid(owner), value->attrid)`: `value->attrid` comes from an attr_info started on the partition class (15724), while the HFID is the root's. If partition attribute ids differ from the root's (schema_manager.c:8071 has `att->id = -1; /* must reassign this */`), the directory name is `<rootHfid>_<partition attrid>`. It is still under the table-level prefix `"%d_%d_%d_"`, which DROP and TRUNCATE remove (es_posix.c:984-1008), so there is no loss. Unverified whether ids can differ. Cheapest check: after a partitioned-table flush, compare the directory name with the root's attr id.
- Per-transaction decache of LOB-class instances (locator_cl.c) was not reviewed in depth.

## 4. Shared challenge answer

**Is there any reachable sequence after which a committed row references a deleted or renamed-away LOB file, or a rollback leaves the pre-statement committed value pointing to a missing file?**

**Yes, one family (F1).** Schedule: autocommit off. S1 stores a LOB through the client template path, and the file is moved to column dir P1 (entry K = {PERMANENT_CREATED, P1}, the row holds P1 under a new key K', and no entry exists for K'). S2 is a multi-row UPDATE (or trigger-failing statement) that first does `db_elo_delete (old = P1)`, which creates entry K' as TRANSIENT_DELETED, and then fails. The statement is rolled back to its savepoint. The row is back to the S1 version (P1), but K' stays TRANSIENT_DELETED because of transaction_transient.cpp:464 and 471. COMMIT unlinks P1 (line 482). Result: the committed row points to a missing file.
- The mechanism is pre-existing for LOBs created in earlier transactions and for server-path LOBs.
- This PR extends it to client-created-in-this-transaction LOBs, which were protected in base through the PC to PD savepoint stack.

**No for every other listed sequence.** Decisive safety facts:

- **Client-template flush relocation.**
  - Relocation happens only for LOBs this transaction created (state TC or PC, heap_file.c:15739).
  - The move is guarded by real == elo (15769-15773).
  - Commit keeps PC entries (transaction_transient.cpp:425). Rollback deletes the files this transaction created (466).
  - Data is never replaced before the new copy exists.
- **Server UPDATE to the root column dir.**
  - Copy via elo_copy_with_prefix.
  - The root dir is removed only on DROP or TRUNCATE of the root, which also deletes all rows.
  - DROP PARTITION removes only the partition dir, so there is a leak but no loss.
- **PROMOTE relocation.**
  - The copy exists before the MVCC update (heap_file.c:25958-25975).
  - The old file is not deleted (comment at 25889-25896).
  - Rollback deletes the copy through entries (PC) and the row update is undone.
  - A missing source file is skipped with a notification (25943).
  - Paths outside the LOB base are skipped (25904).
- **Statement or savepoint rollback of the relocation itself.**
  - Pop plus rename-back plus delete at 433-470 removes the moved file (S6, F3).
  - The row insert or update is undone by the same topop.
  - The restored entry points to the real (renamed) file, and the stale client elo is resolved through real_locator.
- **Unique-violation retry.**
  - A topop abort removes the new row.
  - A retry with the stale elo copies from real_locator (state PC, real != elo, so move_source is false).
  - The worst case is an ENOENT statement error (F3, LSA coincidence), and the same coincidence exists in base.
- **Multiple flushes of the same object in one transaction.**
  - The second flush copies from real_locator, never moves again.
  - Only orphan copies remain (declared by the author).
  - Each flush's rollback deletes its own copy.
- **Same LOB value referenced by two rows or columns.** Covered by S6: each assignment copies, and after the first move the second elo with the same key takes the copy path.
- **INSERT SELECT or copy of a LOB.** The server transform copies from a NOT_FOUND source and leaves the source row alone. A source created in this transaction is copied or moved by state, with the same single-owner rule.
- **Trigger reading the new row.** Not reviewed in my slice (client decache is the client reviewer's area). On the server side the stored locator is the column-dir path.

## 5. Rejected hypotheses, unresolved questions, budget

Rejected with evidence:
1. heap_prepare_oos_record behavior change (S1).
2. Rebuilt record header overflow or wrong HAS_OOS flag (S2).
3. Rebuilt record oversize or wrongly stored after threshold crossing (S2).
4. Double LOB copy at rebuild (S2, S4).
5. Buffer leak or double free in heap_relocate_workspace_lobs, heap_lob_copy_to_column_dir, heap_object_relocate_lobs, xlocator_relocate_lobs (S4, S10).
6. Prefix collision or trailing separator error in path relativisation (S7).
7. Rename-over-another-file in the move (S8).
8. Move of a file referenced by two rows (S6).
9. Failure of `received` ownership for update flows (S3).
10. No-extra-work claim for transactions without LOB locator entries (S5, with the per-transaction caveat).

Unresolved or unexecuted:
- F1 has no execution evidence.
- The partition attribute id question in the observation above.
- Behavior of obt_apply_assignments flows with a flush failure but no statement rollback (C API) was not traced beyond the copy-path argument.
- The performance figures are the author's; none were reproduced.

Budget: about 75 tool calls used; no further work needed in the assigned slice.