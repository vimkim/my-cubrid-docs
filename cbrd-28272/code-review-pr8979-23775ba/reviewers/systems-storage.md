# Systems + Storage review of CUBRID PR #8979: final report

## 0. Identity and scope

- Worktree HEAD re-verified after the restart: `23775ba7320f14ed19ed392706bca917ae04e34b`. `git status` is clean. The worktree is read-only for me.
- Method: source and static evidence only. I ran no build, no runtime and no probe. I wrote no scratch files; every claim cites `file:line` at head. Evidence levels follow the reviewer contract.
- Inspected:
  - `src/query/serial.c`: `serial_store_cur_val_of_serial` (1115-1277), `xserial_get_next_value_internal` (1378-1676), `serial_row_target` (1688), `serial_update_serial_object` (1723-), `serial_row_write_begin/keep_value/undo` (2547-2800), `SERIAL_DDL_UNDO` and `serial_rv_undo_ddl_update` (2670-3100), and the callers at 570-630.
  - `src/storage/heap_file.c`: `heap_prepare_get_context` (7853), `heap_get_last_version` (34214), `heap_clean_get_context` (34325), `heap_init_get_context` (34365), `heap_scancache_quick_start_modify_with_class_oid` (27665), `heap_update_relocation` (30484-30884), `heap_update_relocation_serial_keep_value` (30894), `heap_update_logical` (31863), `heap_update_home` (~31090), `heap_fix_forward_page` and `heap_fix_header_page` (27904-28000), `heap_update_physical`, `heap_rv_undoredo_update`, the classrepr cache path (2249-2760), and `heap_attrinfo_start/recache/end/read_dbvalues`.
  - Supporting files: `slotted_page.c` (`spage_update`, `spage_get_record`), `page_buffer.c` (`pgbuf_ordered_fix` ordering, `page_was_unfixed`), `log_append.hpp/.cpp` and `log_manager.c` (LOG_DATA_ADDR and vfid uses).

## 1. Result summary

- No confirmed defect introduced by the PR in the systems/storage scope.
- One unverified risk (F1, low to medium). It is a residual unlatched gap that the PR's last commit claims to close but closes only for the latest class representation. It exists in develop already and the PR does not make it worse.
- Several observations (section 6), none a defect.
- The change to `heap_update_relocation` for ALL tables is correct and harmless (section 4).
- The PR text mentions the compile variants, `static_assert` and `LOG_DATA_ADDR`. I found no problem there (section 5).

## 2. Task 1: `xserial_get_next_value_internal` and `serial_store_cur_val_of_serial` path audit

### Safety facts

**S1. `context` is initialized on every path that reaches `exit` or `exit_on_error`.**
- In both functions the order is: `db_make_null(&key_val)`, `heap_attrinfo_start` (early `return ret`), `heap_scancache_quick_start_modify_with_class_oid`, `heap_init_get_context`, `heap_get_last_version`.
- `serial_store_cur_val_of_serial` has these steps at 1128-1158. Its `CHECK_MODIFICATION` early return at 1137 sits above everything that needs cleanup.
- `xserial_get_next_value_internal` has them at 1407-1423.
- No `goto` precedes `heap_init_get_context` in either function. The `goto exit` in `serial_store_cur_val_of_serial` (the `row_moved` branch) comes after the heap_get_last_version call.
- The `claimed_entry` and cache-entry logic lives in the callers (serial.c:586-620) and in the success tail (1630-1660).
- Level 3 (complete path argument).

**S2. The new early `return ret` after a `heap_attrinfo_start` failure (1147 and 1414) skips nothing that the old `goto exit_on_error` released.**
- `key_val` is only `db_make_null`, so there is nothing to clear.
- `attr_info_p` was NULL in the old path, so `heap_attrinfo_end` was skipped there too.
- The scan cache and the context are not started yet in the new order, so there is nothing to end.
- `heap_attrinfo_start` cleans itself on failure (heap_file.c:11526-11530, `exit_on_error` calls `heap_attrinfo_end`, which is idempotent via `num_values = -1`, 11905).
- `claimed_entry` is never released inside `xserial_get_next_value_internal`. The caller does it on any return, with `drop = (state == INIT)` (serial.c:615-618).
- No mutex or lock is taken or released inside the callee. The entry mutex stays with the caller, and the order is still entry mutex then page latch.
- The return value is identical to the old one: `ret` was already non-zero.
- The new order also moves a possible classrepr-cache-miss page fix out from under the latches and the entry mutex (an improvement).
- Level 3.

**S3. No double `heap_attrinfo_end`.**
- `attr_info_p` is now set right after the start.
- On a `heap_attrinfo_read_dbvalues` failure the callee no longer ends the attrinfo itself. It goes to `exit_on_error`, which ends it once.
- The `exit:` path ends it once.
- `heap_attrinfo_end` is idempotent anyway (`num_values = -1`).
- The `if (attr_info_p != NULL)` guard in `exit_on_error` is now always true. That is dead but harmless.
- Level 3.

**S4. Pairing of `heap_clean_get_context` and `heap_scancache_end`.**
- `heap_scancache_quick_start_internal` sets `cache_last_fix_page = true` (heap_file.c:7500).
- `heap_init_get_context` does not take a page from the fresh scan cache, because `scan_cache->page_watcher.pgptr` is NULL (34383).
- `heap_clean_get_context` (34325) moves the home page into `scan_cache->page_watcher` with `pgbuf_replace_watcher`, which leaves `context->home_page_watcher.pgptr` NULL. It unfixes the forward watcher.
- `heap_scancache_quick_end` (7507-7513) then unfixes `scan_cache->page_watcher`. That is exactly one unfix of the home page and one of the forward page. There is no leak and no double unfix.
- A second `heap_clean_get_context` call is a no-op. This matters because `heap_prepare_get_context`'s own `error:` label already cleaned (8100-8104). After that, the home page is already in the scan cache and `exit_on_error` cleans again with nothing left.
- The `return S_DOESNT_EXIST` paths in `heap_prepare_get_context` leave pages in the context. `exit_on_error` cleans them. Base cleaned them inside `heap_get_visible_version`.
- Comparison with base: `heap_get_visible_version` called `heap_clean_get_context` before returning, so the home page ended in `scan_cache.page_watcher` and the forward page was unfixed. Head defers the same end state until after the write. The home page is latched for the same duration as in base. Only the forward page is now held longer.
- Level 3.

**S5. Same fetch semantics as the old call.**
- `_db_serial` is non-MVCC and `scan_cache->mvcc_snapshot` is NULL (7510).
- Base `heap_get_visible_version_internal` therefore skipped the snapshot and CHN logic, except the header read, and called `heap_get_record_data_when_all_ready`. Head's `heap_get_last_version` does the same.
- Head always also calls `heap_get_mvcc_header` for REC_HOME and REC_RELOCATION. With `old_chn == NULL_CHN`, `MVCC_IS_CHN_UPTODATE` is false (mvcc.h:140). `heap_get_last_version` is already used for all classes (locator_sr.c:4799, 10065 and others), so non-MVCC records are fine.
- Level 2.

**S6. Latch mode of both pages.**
- `heap_scancache_quick_start_modify_with_class_oid` sets `scan_cache->page_latch = PGBUF_LATCH_WRITE` (27672).
- `heap_init_get_context` then sets `context->latch_mode = PGBUF_LATCH_WRITE` (34408-34415).
- `heap_prepare_object_page` fixes both the home page and the forward page with `context->latch_mode` (7871, 7934, 7977).
- On `S_SUCCESS` for REC_RELOCATION the forward watcher is non-NULL: the `return S_SUCCESS` at 7949 is reached only after `ret == NO_ERROR` from the forward fix.
- `spage_update` also asserts a WRITE latch (slotted_page.c:2585).
- So the forward page pointer is neither NULL nor read-latched at the write.
- Level 3.

## 3. Task 2: `serial_row_target`, `serial_update_serial_object`, record type

**LOG_DATA_ADDR**
- `LOG_DATA_ADDR addr (NULL, pgptr, slotid)` at serial.c:1732 uses the constructor at log_append.cpp:85. The result is `{vfid=NULL, pgptr, offset=slotid}`.
- Base used `LOG_DATA_ADDR addr;`, which is `= default` (log_append.hpp:61), so `vfid` was indeterminate. Only `pgptr` and `offset` were assigned.
- For `log_append_redo_recdes(RVHF_UPDATE)` the `vfid` is only read when `pgptr == NULL` (log_manager.c:2557, TDE) or on MVCC vacuum info (log_append.cpp:1009). Neither applies here.
- NULL `vfid` is the same as the intended behavior, and it removes a latent uninitialized field. No behavior change. Level 2.

**Same (page, slot) for check, log and write**
- `spage_is_updatable` (1784), `log_append_redo_recdes` (1790) and `spage_update` (1793) all use `addr.pgptr` (which is `pgptr`) and `slotid`.
- Level 3.

**Record type**
- `heap_get_record_data_when_all_ready` (8175) reads REC_RELOCATION from the forward page with `spage_get_record(..., COPY)`.
- `spage_get_record_data` sets `recdes->type = slot->record_type` (slotted_page.c:3938). That is REC_NEWHOME for a relocated row.
- With `HEAP_RECDES_DONT_CONSUME_RAW_BYTES`, `heap_record_replace_oos_oids` returns immediately (heap_oos.cpp:638-643). It does not touch type or bytes.
- Nothing between the fetch and `new_recdesc.set_type(recdesc->type)` (serial.c:1780) modifies `recdesc->type`. `heap_attrinfo_read_dbvalues` and `transform_to_disk_keep_form` only read it.
- So the logged type equals the slot type at both targets: REC_HOME on the home slot, REC_NEWHOME on the forward slot.
- Level 3.

**`spage_update` versus redo**
- `spage_update` never changes the slot's record type. It uses `slot_p->record_type` (slotted_page.c:2539) or in-place.
- Redo (`heap_rv_redo_update` calls `heap_rv_undoredo_update`, heap_file.c:24289-24320) goes through `heap_update_physical`, which rewrites the slot type to `recdes.type` when it differs (31229-31233).
- The old code logged REC_NEWHOME against the home slot, which corrupted it on redo. The new code logs against the forward slot and type matches.
- Level 3.

**Space check**
- For a relocated row the forward slot is `REC_NEWHOME`. Its `spage_is_updatable` check uses the forward slot's own old length.
- Failure goes through `ER_QPROC_CANNOT_UPDATE_SERIAL` before any log append (1784-1788).

**`serial_row_target` (1688)**
- REC_HOME gives (home page, `oid_p->slotid`). REC_RELOCATION gives (forward page, `forward_oid.slotid`).
- REC_BIGONE gives the new error before any redo is appended. Errors are cleaned through `exit_on_error`, and there is no side effect before it.
- `record_type` is the one from the last `heap_prepare_get_context` pass (7898, set every pass).
- Level 3.

## 4. Task 3: `heap_update_relocation` and `heap_update_logical`

**Buffer lifetimes**
- `forward_recdes` (local, `IO_MAX_PAGE_SIZE + MAX_ALIGNMENT`, `area_size = DB_PAGESIZE`) is filled with COPY at 30528-30536 and refilled in place at 30567-30575. COPY does not change `area_size`, so reuse is sound.
- `serial_row_write_keep_value` re-reads both rows with `heap_attrinfo_read_dbvalues` on every call. The second call resets `serial_write->merged` and `context->recdes_p` first (30905-30906), so a stale merged pointer is never used.
- `serial_merged` is the caller-owned `record_descriptor` in `heap_update_logical` (31869). `serial_merged_recdes` is refreshed from it after every merge (30917-30918).
- `serial_row_write_undo` runs only in the in-place forward branch (30794-30800). That branch is mutually exclusive with the two branches that re-read `forward_recdes` after the update, `remove_old_forward` and `update_old_home` (assert at 30709-30711). `old_info` therefore always matches the `forward_recdes` that is logged.
- The undo's `old_recdes->type` assert (REC_HOME or REC_NEWHOME) holds: `forward_recdes.type` is REC_NEWHOME from `spage_get_record`, and the REC_HOME branch uses `home_recdes` with `record_type == REC_HOME`.
- Level 3.

**`context->recdes_p` redirection and type mutation**
- The branch mutations `context->recdes_p->type = REC_NEWHOME` and `= REC_HOME` (30667, 30680, 30688) come only after both merge passes. The client recdes type is therefore untouched during the first merge and the recompute.
- When the row merged, the mutation hits `serial_merged_recdes` (a local copy, `.type` initialized from `client_recdes->type`). When it did not merge, `context->recdes_p` is the client recdes. That is the old behavior, a pre-existing mutation of the client recdes type.
- `heap_update_logical` restores `context->recdes_p = client_recdes_p` at its `exit:` label (32144) on every path, including early `goto exit` from inside `heap_update_relocation`. It also runs `serial_row_write_end`.
- The ten callers of `heap_update_logical` (locator_sr.c 7063, 7139, 7527, 7626, 7982; compactdb.c:741; catalog_class.c; tde.c; boot_sr.c) own their recdes and use it after the call. None observes the redirected merged recdes.
- Level 2. I did not trace what each caller's index and replication code does with the client recdes type. It cannot be worse than base, because a merge only avoids the type mutation.

**`heap_update_relocation_serial_keep_value`**
- It sets `context->recdes_p = client_recdes` first, then redirects only if merged.
- Level 3.

**The new unconditional "page_was_unfixed, re-read forward, recompute `fits_in_*`" path, for ALL tables (30566-30594)**
- Stale flag possible: yes.
  - `page_was_unfixed` is sticky. It is set to true when `pgbuf_ordered_fix` unfixes a watcher (page_buffer.c:13652). It is cleared only by `PGBUF_INIT_WATCHER`/`add_watch_instance(clear=true)` or `heap_prepare_get_context` (7945), which this path never calls.
  - `heap_fix_forward_page` at the start of `heap_update_relocation` can itself unfix and refix the home page (ordered fix of a lower VPID) and leave the flag true.
- Effect of a stale true: one redundant `spage_get_record` COPY and two `spage_is_updatable` calls, only inside the already-rare "big or neither fits, fix header" branch.
- The recompute is always correct when the flag is true. At that moment all three pages (home, forward, header) are latched, so the free-space numbers and the forward record are exact.
- A stale false cannot happen, because the flag is sticky.
- The recompute only makes the decision fresher than base. Base kept pre-fix "neither fits" and always inserted a new newhome. After a gap base could also have kept "fits_in_forward == true" for a page that no longer had room (latent). Both new outcomes are valid: fits in home, fits in forward in place, or neither.
- The `else assert(false)` impossible case (30698-30704) is unreachable for any values of the bools. The four branches are exhaustive:
  - big length: branch 1.
  - not big and neither fits: branch 2.
  - not big and `fits_in_home`: branch 3.
  - not big, not home, `fits_in_forward`: branch 4.
- The recompute only changes the booleans. The big-length condition is still evaluated first.
- Level 3.

**The base re-read after `heap_fix_header_page`**
- Base re-read `forward_recdes` unconditionally after the header fix. Head reads before and re-reads when pages were unfixed. When no page was unfixed, the pages stayed latched and the record cannot change, so freshness is the same.
- Level 3.

**Declared gap, not a new finding**
- The in-place forward branch logs a one-slot logical undo. A move (new forward page via `heap_insert_newhome`, or move to home) logs the physical undo and does not merge a NEXT_VALUE that ran in an ordered-fix gap there. This is stated in the new header comment at 30469-30481 and matches the PR's out-of-scope list.

## 5. Task 4: compile variants

- `serial.c` is built for SA (`sa/CMakeLists.txt:312`) and SERVER (`cubrid/CMakeLists.txt:303`). It is not built for the CS client (no `cs/` entry).
- `heap_file.c` has the same two builds. `serial.h` and `heap_file.h` carry the new types.
- The new code has no `#if` variant of its own:
  - `own_sysop` is `#if defined (SERVER_MODE)` and unchanged.
  - The `repl_*` calls are SERVER-only and unchanged.
- C++ compile: `.c` files are compiled as C++. `LOG_DATA_ADDR x (ptr, page, slot)` constructor use has precedent in heap_file.c (30368, 31091) and in `heap_update_home`. `static_assert` has precedent in heap_file.c (28046).
- `static_assert (offsetof (SERIAL_DDL_UNDO, repid) == 8 && sizeof (SERIAL_DDL_UNDO) == 112, ...)` at file scope after the struct and `#define SERIAL_DDL_UNDO_VERSION 2` (2694-2697):
  - `offsetof` is already used in serial.c (169-172), so the header is present.
  - The struct is standard-layout (chars, ints, char arrays).
  - Hand computation: 6 chars give offset 6, pad to 8 for `repid`. Ten ints end at 48. `written[32]` ends at 80 and `bound[32]` at 112. Alignment 4, so size 112 on LP64 and ILP32. Version 1 has 5 chars and 3 padding bytes, with the same `repid` offset and size. The assert is true and pins the version 1 layout.
  - Level 2. A compile would confirm it, but no builds are allowed.
- C++ `goto` crossing initialization:
  - `LOG_DATA_ADDR addr (...)` in `serial_update_serial_object` is declared in the top declaration block before any `goto` (1732).
  - The `LOG_DATA_ADDR address (...)` at heap_file.c:30806 is inside a nested block that ends before `exit:`.
  - `RECDES *client_recdes_p = context->recdes_p` is a top-of-function initializer in both `heap_update_relocation` and `heap_update_logical`, before any `goto`.
  - So none of these is a `jump bypasses initialization` error.
- INDENT markers: the new constructor and `static_assert` lines use the same function-call-like layout as existing code (30368, 31091, 28046). Existing code needs no `*INDENT-OFF*` for those. The `// *INDENT-OFF*` around `cubmem::stack_block` is unchanged. I saw no indent issue from the new C++-only syntax. Level 2.
- Release (NDEBUG) builds:
  - `serial_row_target`'s `assert (*pgptr != NULL)` is only a check. Non-NULL is guaranteed by the S6 argument.
  - `serial_rv_undo_ddl_update` takes `type = undo.rec_type` in release without validating it, so a corrupt log byte becomes a slot type through `heap_update_physical`. The assert only checks it in debug. Log corruption only.

## 6. Observations (not defects)

- O1. Dead guard `if (attr_info_p != NULL)` in both `exit_on_error` blocks (1269, 1666), cosmetic.
- O2. Compatibility of `SERIAL_DDL_UNDO` version 2 across a binary downgrade: a version-1 reader asserts `version == 1` in debug and in release treats the row as REC_HOME. A relocated row's undo would then rewrite the forward slot as REC_HOME. A downgrade that keeps live undo records is unsupported anyway. This is for the recovery and HA reviewers.
- O3. Forward-slot reads use COPY into the scan-cache area, so `recdesc.data` is not a page pointer for relocated rows (8190-8207). It is released in `heap_scancache_end` after use (same order as before). The REC_HOME path still PEEKs into the page. The success-tail values shared by `pr_share_value` are read through the attribute layer and not freed earlier than in base.
- O4. The forward page is now latched, on top of the home page, from the fetch until `heap_scancache_end`. Base kept only the home page. No new ordering problem: a latched pair acquired by `heap_prepare_get_context` is the standard ordered pair. Further page fixes with both held are only the F1 path. Contention impact is small (one more page for the duration of a single NEXT VALUE, not measured).

## 7. Candidate finding F1 (unverified risk)

**F1: residual unlatch gap through a classrepr cache miss on an older representation**
- Proposed priority: low to medium (pre-existing exposure, the PR's comment and commit message overstate coverage).
- Location: `serial.c:1144` and `serial.c:1411` (the new `heap_attrinfo_start` placement), `serial.c:1168` and `serial.c:1434` (`heap_attrinfo_read_dbvalues` with pages latched), `heap_file.c:11777-11840` (`heap_attrinfo_recache`), `heap_file.c:2727-2745` (cache entry exists but older repr missing).
- Failure statement: `heap_attrinfo_start(..., -1)` loads only the latest representation. If the stored row's repid is not the latest, `heap_attrinfo_read_dbvalues` calls `heap_attrinfo_recache(reprid)`. The shortcut at heap_file.c:11805 applies only when `reprid == last_classrepr->id`. Otherwise `heap_classrepr_get` loads the older representation. When that representation is not cached, `heap_classrepr_get_from_record` reads the class record from the root class heap through `heap_get_class_record` (2249-2300).
  - By the PR's own premise, that read is an ordered page fix of a root class page, whose heap group sorts before the serial heap. `pgbuf_compare_hold_vpid_for_sort` (13112) orders by group id first.
  - `pgbuf_ordered_fix` then unfixes and refixes the held serial pages and sets `page_was_unfixed` on them (13652).
  - Nothing after `heap_get_last_version` checks the flag. The PEEKed REC_HOME record, `record_type`, and `forward_oid` can then be stale against a concurrent same-page compaction or an ALTER SERIAL on another transaction (which holds the row's X lock and takes the home page WRITE latch).
  - A stale REC_HOME would again write the whole row over a slot that is now a relocation link. That is the original bug.
- Reachable preconditions (all three needed):
  - (a) A `_db_serial` row still stored under an older `_db_serial` representation, for example in a database upgraded from a release whose `_db_serial` gained attributes. The first NEXT VALUE rewrites it with the latest repid, so this is the first write after the upgrade.
  - (b) That older representation is not cached (cold cache, for example after restart).
  - (c) A concurrent writer or compaction on the same page in the window.
- Violated invariant: the write target is the row that was read, with no unlatch between the read and the write.
- Introduced or exposed by the PR? Pre-existing in develop for REC_HOME. The PR's commit 23775ba7 moved `heap_attrinfo_start` before the latches to close this, but this is only true for the latest representation. The comment at serial.c:1140-1142 ("before any page of the row is latched") is therefore too strong. The PR does not worsen it.
- Disproof attempts: `serial_get_attrid` is read-only after boot (serial.c:3152). `heap_attrinfo_set`, `lock_get_object_lock`, numeric comparisons and `serial_row_has_entry_definition` do not fix pages. `serial_row_write_keep_value` in the client path has the same pattern with its attrinfos started before latch. Only the older-repid recache can fix a page here. I did not read all of `heap_attrinfo_transform_to_disk_internal` (16049, `keep_form`). It may read OOS pages (unordered fix), which cannot unfix ordered watchers. Unverified.
- Suggested fix direction: after `heap_attrinfo_read_dbvalues`, test `context.home_page_watcher.page_was_unfixed || context.fwd_page_watcher.page_was_unfixed` (both sticky) and rerun `heap_get_last_version` plus the read once, or fail with `ER_QPROC_CANNOT_FETCH_SERIAL`. Alternatively cache the row's repr before latching by peeking the repid first. At minimum correct the comment and the commit text.
- Evidence level: 2 (source locations, a path argument with an unverified premise that root-class and serial pages are in different order groups).
- Cheapest decisive check: see P3 below. It needs an upgraded `_db_serial` row, so it is rare and may be skipped.

## 8. Rejected hypotheses

- Uninitialized `HEAP_GET_CONTEXT` reaching `heap_clean_get_context`: no `goto` or `return` after the early return precedes `heap_init_get_context` (S1).
- Leak or double unfix of the home page through `scan_cache->page_watcher`: refuted (S4).
- Forward page NULL or read-latched at the write: refuted (S6).
- REC_NEWHOME type mismatch between log, slot and redo: refuted (section 3).
- `LOG_DATA_ADDR` vfid NULL regression: refuted. Base had an uninitialized vfid that was never dereferenced for this record index.
- `else assert(false)` reachable after recompute: refuted (exhaustive branches).
- Merge pointer staleness across the recompute: refuted (reset at helper entry).
- Client recdes type already mutated at the first merge: refuted (mutation only after both merges).
- Early return skipping `serial_cache_release_entry`: refuted, the caller releases on any return.
- Early return skipping the entry mutex release: refuted, the callee never took it.

## 9. Shared question SQ1

Question: is the (page, slot) that `serial_update_serial_object` checks, logs and writes always (a) write-latched by this thread at that moment, and (b) the slot that physically holds the row whose values were read and merged, for REC_HOME and REC_RELOCATION, including after `heap_prepare_get_context` unfixes and refixes and retries?

Answer: yes, with one exception (F1).

Code path:
1. `heap_attrinfo_start` runs before any latch (serial.c:1144 and 1411).
2. `heap_scancache_quick_start_modify_with_class_oid` sets `page_latch = PGBUF_LATCH_WRITE` (heap_file.c:27672).
3. `heap_init_get_context` copies that into `context->latch_mode = WRITE` (34408-34415).
4. `heap_get_last_version` calls `heap_prepare_get_context` (34214, 7853).

(a) Latched:
- Both pages are fixed through `heap_prepare_object_page` with `context->latch_mode` (WRITE).
- `heap_prepare_get_context` returns `S_SUCCESS` only after the home page is fixed and, for REC_RELOCATION, the forward page is fixed.
- They stay in the context's watchers until `heap_clean_get_context` (serial.c:1260 and 1627, after the write). `spage_update` also asserts WRITE (slotted_page.c:2585).
- Between the fetch and the write, nothing fixes ordered pages in the common path (no classrepr load, since the row's repid equals the latest, `serial_get_attrid` is read-only, no lock waits).

(b) Same slot:
- REC_HOME: `heap_get_record_data_when_all_ready` (8222) PEEKs from `(home_page_watcher.pgptr, oid_p->slotid)`. `serial_row_target` (1692-1694) returns `(home_page_watcher.pgptr, oid_p->slotid)`. The same watcher, so the write goes to the slot that was read.
- REC_RELOCATION: `forward_oid` is read from the home slot's relocation link in the last pass (7922-7924). The forward page is fixed with the same pass (7927-7932). The row is copied from `(fwd_page_watcher.pgptr, forward_oid.slotid)` (8194-8199). `serial_row_target` returns `(fwd_page_watcher.pgptr, forward_oid.slotid)` (1696-1698).

Retry path:
- If the forward fix unfixed and refixed the home page, the home watcher's `page_was_unfixed` is true (13652). The code resets it and repeats once (7938-7945): it re-reads the slot type, re-reads the link, and fixes the pages again.
- On the pass that returns `S_SUCCESS` the flag was false after the forward fix. That means the home page was continuously latched from the link read to the end of the forward fix. `record_type`, `forward_oid` and the page pair come from that pass.
- If a second unfix happens, the function returns `ER_PAGE_LATCH_ABORTED` (7955-7958). The caller turns that into `ER_QPROC_CANNOT_FETCH_SERIAL` and writes nothing. Base used the same function, so a transient NEXT VALUE failure was already possible.
- The row's relocation link can only change while a writer holds the home page WRITE latch (`heap_get_record_location` at 29049 latches home for updates). So with the pair latched, the link and the forward slot cannot change under us.
- Changing record_type between passes (REC_RELOCATION to REC_HOME) is handled by re-reading `slot_p->record_type` every pass (7898) and unfixing the forward page when it is no longer needed (7900-7905). `serial_row_target` reads `context->record_type` from the last pass.

Counterexample: only F1. A cold older-repid classrepr load fixes a root class page while the pair is held. `heap_prepare_get_context` is not re-entered and the flags are unchecked, so (a) and (b) can both fail.

## 10. Requested coordinator probes (deferred; no builds or runs this round)

- P1 (SQ1/C1, debug build): relocated `_db_serial` row, NEXT VALUE twice. Breakpoint at `serial_update_serial_object` (serial.c:1723) and check `pgbuf_get_latch_mode(pgptr) == PGBUF_LATCH_WRITE`, `spage_get_record_type(pgptr, slotid) == REC_NEWHOME`, and `record_type == REC_RELOCATION` in the context. Expect no assertion and `checkdb` clean after the run.
- P2 (retry path): force `forward VPID < home VPID` for a relocated serial row and run 2 sessions: one loops NEXT VALUE, the other loops `ALTER SERIAL ... COMMENT` or `INCREMENT` with commit. Expect no corruption (`checkdb` clean) and at most rare `ER_QPROC_CANNOT_FETCH_SERIAL`.
- P3 (F1): on an upgraded database with an older `_db_serial` representation, restart so the classrepr cache is cold, then run the first NEXT VALUE with a gdb break in `heap_classrepr_get_from_record` while the serial pages are latched. Print `context.home_page_watcher.page_was_unfixed` and `context.fwd_page_watcher.page_was_unfixed` after `heap_attrinfo_read_dbvalues`. This shows whether the root class fix unfixes the serial pages. Skippable if no such database exists.
- P4 (all tables, section 4): a relocated user-table row updated so that neither home nor forward page fits, with concurrent space changes so that `page_was_unfixed` is true after `heap_fix_header_page`. Run `checkdb` after a stress loop. Also check the new branch where the recompute picks `fits_in_home` or `fits_in_forward`.
- P5 (rollback and crash, recovery reviewer): `ALTER SERIAL` on a relocated row in the in-place forward branch, then rollback, and separately crash before commit and restart. Check that the forward slot type stays REC_NEWHOME and the home slot stays REC_RELOCATION (`cubrid diagdb -d1`/page dump or `checkdb`). Also replay of a version-1 `RVHF_SERIAL_DDL_UPDATE_UNDO` record, to exercise the `version >= 2` branch of `serial_rv_undo_ddl_update`.
- P6 (compile): the planned SA and SERVER, debug and release builds already cover the `static_assert`, constructor and `goto` points. I did not compile anything.

## 11. Coverage and budget

- Coverage: complete for the four assigned tasks and for SQ1, with the one unverified risk F1. I did not read `heap_attrinfo_transform_to_disk_internal` and `heap_get_class_record` in full.
- Budget: about 62 tool calls in total across both phases, over the 60-call target and over the 40-call follow-up allowance. I stopped when the assigned invariants had enough source evidence.
- Evidence files: none written. All evidence is the `file:line` citations above, read at head `23775ba7`.