**Report — CBRD-27924 / PR #8845, reviewer role: Storage/performance + Recovery**

## Identity and coverage

- Checkout: `/home/vimkim/gh/cb/CBRD-27924-pr-8845`. `git rev-parse HEAD` = `e6cea5272c7e6d8d93b0dbd68c46bd37056f2537`, which matches the pinned head. Base is `7bfcaf7c8c`. `gh-pr-info` reports PR #8845, head `CBRD-27924`, base `develop`, OPEN. Patch read in full (435 lines).
- Coverage is **complete** for the assigned source reading and **partial** for execution. Nothing was built or run. No files written, no agents spawned, nothing posted to GitHub.
- Paths inspected:
  - `src/storage/compactdb_sr.c` (new function at 517-606)
  - `src/executables/compactdb.c`
  - `src/storage/heap_file.c`: asserts (1146, 24005, 25943, 26173, 26485), the update paths, `transform_to_disk_internal` (15534-15700), `determine_disk_layout` (14378), the read-dbvalues family, `heap_update_logical`
  - `src/storage/heap_oos.cpp` (940-1140)
  - `src/storage/oos_file.cpp` (3335-3395, 3960-4300)
  - `src/transaction/locator_sr.c`: `locator_attribute_info_force`, `locator_update_force`, `locator_insert_force`, `locator_finalize_oos_record`, `locator_update_index`, `locator_check_foreign_key`, the repl/force/multi-insert callers
  - `src/transaction/log_manager.c` (`log_append_postpone` 2934, `log_do_postpone` 8567), `src/transaction/log_comm.c:272`, `src/storage/oid.c`
  - `src/loaddb/load_server_loader.cpp`, `src/base/object_representation_sr.c`
  - Design docs: `my-cubrid-docs/cbrd-27924/pr-body.md`, `pr-context.md`, `cbrd-27259/review-20261111/heap-bigone-assert.md`.

## Candidate findings

### SR-1 — P2 (low likelihood, data-loss class), pre-existing in `heap_update_relocation`, exposed by SA compactdb. Evidence 2-3, unproven by execution

`heap_update_relocation` logs the OOS reclaim postpone **before** it writes anything:
- `heap_file.c:26157-26167` calls `heap_oos_delete_unreferenced` for the old `REC_NEWHOME` forward record.
- The physical work follows it: `heap_insert_newhome` at `26210`, with `goto exit` on error at `26212-26216`. The home update and forward delete come after.
- A postpone is only safe because every normal caller aborts to a statement savepoint, which discards it (comment at `26152-26156`: "a rollback of the update keeps them").

`boot_compact_rewrite_instance` has no savepoint or system operation (`compactdb_sr.c:532-606`). `disk_update_instance` just prints and returns 0 (`compactdb.c:669-674`), and `process_object` counts a failure and moves on (`compactdb.c:520`). `compactdb_start` commits unconditionally at `compactdb.c:248`.

Failure schedule:
1. A relocated row with OOS stubs in its `REC_NEWHOME` record, in an old representation, whose rewrite grows past both pages, so `!fits_in_forward && !fits_in_home` (`26197`).
2. `heap_insert_newhome` fails, for example out of space or an interrupt.
3. The old forward record is untouched and still references its chains. The postpone naming those chains stays in the transaction.
4. `db_commit_transaction()` runs the postpone, so the chains are reclaimed.
5. Later reads of the row dangle (an OOS read error).

- **Why it matters for this PR:** compactdb SA now routes every rewrite through this heap code, and "skip the failed row and continue" is the documented design (`pr-context.md`, decision 3). The old SA path also called `heap_update_logical`, so the heap ordering is **pre-existing**. The PR did not introduce it, but nothing in the PR makes it safe.
- **`heap_update_home` is safe by comparison.** Its intent is logged after the physical update (`26651-26662`), so a failure before it leaves no stray intent.
- **Fix direction:**
  - Wrap each rewrite in a per-row system operation or savepoint and abort it on failure. `xlocator_force` and `xlocator_repl_force` already do this with `xtran_server_start_topop` (`locator_sr.c:9261`, `9561`).
  - Or abort compaction on any error other than `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE`.
  - Independently, move the reclaim intent in `heap_update_relocation` after the successful writes, as `heap_update_home` does.
- **Replay (coordinator, debug SA build):** build a table with a relocated OOS row, then `ALTER TABLE ... ADD COLUMN` with a large default so the row is in an old representation. Run `cubrid compactdb -S <db> dba.<t>` under gdb with `break heap_insert_newhome`. At the stop, call `er_set` with a valid error code from `include/error_code.h`, then `return` that code. Afterwards run `cubrid checkdb <db>` and `SELECT` the row. Expected if the hypothesis holds: the row's OOS chain is gone or the read fails with an OOS error. Actual result not obtained.

### SR-2 — P3, introduced as a design choice. Evidence 2

Same root cause: no per-row atomicity. Failures after the OOS chains are written leave residue in a transaction that is committed anyway.

- `locator_finalize_oos_record` inserts the new chains first (`locator_sr.c:7966`). The heap update (`7977`) and then the index update and FK check (`8002+`) follow.
- A failure at any later step (I/O, interrupt, out of space) leaves the freshly inserted chains orphaned, because their undo only runs on a rollback. It can also leave the heap and an index disagreeing, for example a dangling OID set to NULL in an indexed column.
- The rejected-row path is clean: nothing is written before `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE` (see Cleared risks). This finding concerns the non-rejection errors.
- **Fix:** same as SR-1.

### SR-3 — P3. Pre-existing counter, blast radius widened by this PR. Evidence 2

`failed_objects` is a file-static counter that is never reset (`compactdb.c:58`). `process_class` uses it to decide whether to drop old representations (`compactdb.c:463-466`). The PR makes a rejected row an ordinary event (`compactdb.c:520`).

After the first rejected row in any class, no later class gets its old representations dropped, even when all its rows were rewritten. This errs in the safe direction (space or catalog leak, not corruption), but it is a systematic loss of the compaction benefit.

**Fix:** use a per-class failure count, as `class_objects` already is.

### SR-4 — P3, model only, not measured. Evidence 2 (source) / model

The whole run is one transaction, committed once (`compactdb.c:248`). That is functionally fine: postpones are durable log records and restart reruns them. Costs I can derive from the code:
- **Commit time:** `log_do_postpone` (`log_manager.c:8567`) walks the log from the first postpone to the tail, then runs each `RVOOS_RECLAIM_POSTPONE` in its own sysop. The postpone cache is bounded by `PRM_ID_LOG_POSTPONE_CACHE_SIZE` entries and a 100 KB redo buffer (`log_postpone_cache.hpp:54,77`). Past that it falls back to the log walk, so commit does one linear pass over the transaction's log. Reclaim is non-interruptible (`oos_file.cpp:4130-4140`).
- **Space:** the peak is old plus new OOS chains for all rewritten rows. The old chains are only deleted at the final commit, and emptied pages only return on later growth (`heap_oos.cpp` comment, around `1087`).
- **Crash before the final commit:** everything is undone at restart. The undo is cheap per chain: `RVOOS_INSERT` has a tiny undo image (`oos_file.cpp:3361`).
- **Log volume:** about 1x payload per OOS column (redo only). `RVOOS_DELETE` is redo-only and empty (`3381`). That is not worse than the old BIGONE path, which logged the record as both undo and redo. I am retracting any "4x" estimate.

Optional mitigation: commit per class. This weakens the all-or-nothing semantics, but failed rows are already skipped. Next check: a large-table run, with the transaction's log bytes and commit wall time recorded.

### SR-5 — P3 performance, model only. Evidence 2

- **Gating:** rewrite only happens for old-representation rows or rows with a dangling reference (`updated_flag`, set only in `load_object.c:891`; `compactdb.c:511`). Cost is O(rewritten rows x row size), with no asymptotic regression.
- **Extra work per rewritten row versus the old path:**
  - `heap_scancache_start_modify` (file type plus HFID lookups), `heap_attrinfo_start`, `heap_get_last_version`, a full `heap_attrinfo_read_dbvalues` including OOS materialisation, and layout and serialization.
  - Two payload copies per OOS column (the `DB_VALUE`, then the `pending` payload at `heap_file.c:14803`/`15628`). Peak is roughly 2x the sum of OOS values for the row.
  - `locator_update_index` still reads both records through the index attrinfo (about two `heap_attrinfo_start_with_index` calls and two read-dbvalues).
- **Savings:** in SA mode `att_id` is non-NULL, so the key loop skips non-filter indexes (`locator_sr.c:10880`). That is cheaper than the old `update_indexes`, which passed NULL and compared every index.
- **No stub reuse:** `reuse_oos_stubs` is constant false in SA (`locator_sr.c:10004`; `HEAP_UPDATE_IS_MVCC_OP` is `(false)` outside SERVER_MODE, `heap_file.h:285-289`). Unchanged OOS columns are therefore re-read and re-inserted on every rewrite. Heap-layer reclaim at commit handles the old chains.
- **Doubled OID work:** the client's `process_object` and the server's `process_value` both probe every OID or set value of a rewritten row.

### SR-6 — informational (answer to the shared challenge)

The new debug asserts can only fire from a writer that bypasses `heap_attrinfo_transform_to_disk_internal`. Details in the Q4 section below.

## Q1-Q5 answers

### Q1. OOS chain lifecycle

Fresh chains: `reuse_oos_stubs` is false (`locator_sr.c:10004`; macro constant in SA). `heap_attrinfo_plan_reused_oos_stubs` is skipped, so every OOS column gets a new chain via `heap_oos_finalize_record`.

Old-record reclaim, by record type:
- **REC_HOME:** `heap_update_home:26651-26662` calls `heap_oos_delete_unreferenced` after the physical update. In SA `is_mvcc_op` is false.
- **REC_RELOCATION / REC_NEWHOME:** `heap_update_relocation:26157-26167` handles the forward record's chains. The home slot holds only a forwarding OID, so the forward record is the right source. See SR-1 for the ordering problem.
- **REC_BIGONE:** `heap_update_bigone` (25850-26080) has no reclaim call. This is safe only because an overflow record cannot carry OOS stubs: `has_oos` combined with a big record is rejected at `heap_file.c:15602-15609`, and `heap_update_adjust_recdes_header` asserts `!has_oos` for big records (`23967`). Rows written by the old SA compactdb are fully inline: `desc_obj_to_disk` never emits stubs, and the base `heap_update_home` reclaimed the old chains. Pre-rule rows were written before OOS existed.
  - Residual: a BIGONE row carrying OOS stubs could only exist in a database written by a development build between OOS and the rule. No assert checks the old overflow record for `HAS_OOS`.
- **No double free:** a new chain cannot share a head OID with an old one. The old chains are still allocated while the new ones are inserted, because reclaim is a postpone. `heap_oos_collect_dropped_refs` (`heap_oos.cpp:970-1040`) compares head OIDs, and `oos_rv_reclaim_on_postpone` converges on rerun (`oos_file.cpp:4101-4180`).
- **Rejected row:** `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE` is set at `heap_file.c:15606`. The first OOS write (`heap_attrinfo_serialize_oos_value`) is at `15628`, so nothing is written before the rejection. `locator_attribute_info_force` returns `ER_FAILED` with the specific error still on the stack, and `disk_update_instance` prints `er_msg()` (`compactdb.c:669-674`).
- **Abort:** `RVOOS_INSERT` is undoredo (`oos_file.cpp:3361`) and is undone at rollback. A postpone is discarded on abort, so old chains stay.
- **Crash restart:** the reclaim intent is a durable postpone record that restart reruns (`oos_file.cpp:4101-4180`, `log_manager.c:8567`).
- **Replication logging:** `log_does_allow_replication()` is false in SA (`log_comm.c:272-276`), so no replication records come out of the rewrite.
- **Huge single transaction:** see SR-4. Per-row failure atomicity: see SR-1 and SR-2.

### Q2. Value materialization and cost

- `heap_attrinfo_read_dbvalues` reads each OOS column in full. Small values use stack scratch. Larger ones use a temporary buffer that is freed after the `DB_VALUE` copy (`heap_file.c:12365-12395`, `12521-12580`). Values are held until `heap_attrinfo_end` (`compactdb_sr.c:602`).
- The `pending` payload (the second copy) is freed in the destructor on function exit. `atts_id` is freed, and `heap_scancache_end_modify` is called on every exit path (`604`). Memory per row is therefore bounded and freed per row.
- LOB columns are not copied: the copy applies only when `value->state == HEAP_WRITTEN_ATTRVALUE` (`heap_file.c:14690`, `15345`), and only OID and set attributes are marked written.
- Cost: see SR-5 (model).

### Q3. Old-representation rows

- **Defaults:** attributes missing from the record's representation are read from `value->last_attrepr->default_value` (`heap_file.c:12430-12447`). The representation is recached from the record's `reprid` (`12795-12810`).
- **OOS refs of an old-representation row:** `heap_recdes_get_oos_refs` walks the variable-offset table by flags, independent of representation (`heap_file.c:31104`).
- **Old key for index maintenance:** in SA `att_id` is non-NULL and `n_atts_id` is 0 when the server found no dangling reference, so the key loop skips every non-filter index. The old key is never computed.
  - A dangling OID in an indexed column gets its attribute id into `atts_id`, so that index is processed.
  - Filter-predicate indexes are evaluated on both records. The old key is computed through the old representation, in `heap_midxkey_get_value` via `heap_midxkey_locate_record_attr`.
  - FK checks are also skipped when `n_att_id == 0` (`locator_sr.c:4235-4275`).
- **Stale-copy hazard:** `copy_recdes` lives in the scan cache's COPY area. Nothing on the SA non-MVCC update path reuses that area before `locator_update_index` reads it.

### Q4. Can a USER-class row reach a REC_BIGONE branch in debug?

Answered independently, from source.

**Choke point.** Every writer that goes through `heap_attrinfo_prepare_record` hits the rejection at `heap_file.c:15602-15609` first. `oid_is_system_class` is a linear compare against the cached system OIDs (`oid.c:386`), and requires a non-null class, so the `OID_ISNULL ||` guard in the helper is needed.

**Writers that reach the four branches:**
- `heap_insert_handle_multipage_record` is called from `heap_insert_logical` (`26991`). `heap_insert_logical` is called from:
  - `locator_insert_force` (`6983`), via workspace flush (`xlocator_force` `9586` with `LC_FORCE_FLAG_FROM_WORKSPACE`), partition move (`7298`/`7316`), server UPDATE and INSERT through `locator_attribute_info_force` (`10025`), partition redistribution (`15368`, `heap_prepare_oos_record`), and loaddb through `locator_multi_insert_force` (`16822`/`16853`/`16908`; rows prepared by `heap_attrinfo_prepare_record`, `load_server_loader.cpp:899`).
  - TDE (`tde.c:216`, class OID NULL; the helper handles it), `boot_sr.c:5154` (root class), and `heap_assign_address` (`heap_file.c:5925`, length capped below the big limit).
- `heap_update_home`, `heap_update_relocation`, `heap_update_bigone` are reached via `heap_update_logical`. Its callers:
  - `catalog_class.c:3957`, `4287`, `4547`, `tde.c:654`, `boot_sr.c:6275`, `locator_sr.c:7058`, `7522`, `7621`: system or root class, so the assert passes.
  - `locator_sr.c:7977` (instances): the `xlocator_force` and multi-update callers (`8854`, `9612`) go through `locator_finalize_oos_record`, which converts any record over about 4 KB. `locator_attribute_info_force` (`10043`) passes a `pending` already built by the transform.
  - `locator_sr.c:7134` is dead: `locator_check_foreign_key` never sets `*is_cached` (4219-4470).

**One reachable bypass.** HA apply (`xlocator_repl_force`, `locator_insert_force` at `9314`, `locator_update_force` at `9363`) takes the master's record image with no OOS conversion and no length check. `heap_oos_validate_disk_record` does not check size (`heap_oos.cpp:52-95`). An oversized user-class image would fire the assert in a debug build. Such an image needs a pre-rule master, or a master/replica page-size mismatch. Release behavior is unchanged. This matches the spec statement that HA apply may store BIGONE (`OOS-CONTEXT.md:113` per the review doc). I did not verify whether HA enforces equal page sizes.

**System-class OID cache not yet populated (rejected).** `catcls_find_and_set_cached_class_oid` runs at `boot_sr.c:2481`, before `catcls_compile_catalog_classes` at `boot_sr.c:2632` (which sets `catcls_Enable`). Any debug test run does createdb, so a miss would show up immediately.

**Unit tests:** none under `unit_tests/` write a BIGONE record directly through `heap_insert_logical` or `heap_update_logical` (grep of `BIGONE|Maxslotted|big_length`).

**Estimate bound:** the transform's size includes the full MVCC header (`heap_file.c:15596`, `14403`) and is an upper bound on the actual record. That is why a transform-accepted row cannot exceed `heap_Maxslotted_reclength`. The one theoretical gap is the `S_DOESNT_FIT` buffer growth loop, which should not trigger when the estimate is exact. Unproven by execution, low risk.

### Q5. Update of a pre-existing BIGONE user row

A legal UPDATE goes through the transform. If the new record is still over `heap_Maxslotted_reclength`, it is rejected before reaching the heap, so `heap_update_bigone`'s big branch and its assert are unreachable. If the transform shrinks it, the `else` branches of `heap_update_bigone` run (HOME or RELOCATION), which are not asserted. The assert can only fire for writers that bypass the transform (the HA apply case above).

Compactdb itself: a pre-rule BIGONE row that cannot shrink (fixed or FORCE_INLINE dominated) is now rejected, counted as failed, and compactdb exits 1. This is intended per the PR body.

## Rejected hypotheses and cleared risks

- **Leftover OOS chain after a rejected row:** cleared (above).
- **Reclaim of BIGONE-referenced chains:** cleared by the invariant above, except for dev-build data.
- **FK cache dead path at `locator_sr.c:7134`:** cleared (is_cached never set).
- **Server `process_value` treats `S_ERROR` differently from the client's "any non-success":** `heap_prepare_object_page` maps `ER_PB_BAD_PAGEID` to `ER_HEAP_UNKNOWN_OBJECT`, and `heap_prepare_get_context` maps that to `S_DOESNT_EXIST` (`heap_file.c:7496-7510`). Refs to deallocated pages are still NULLed. A remaining difference is only for other fatal errors.
- **Client NULLing not propagated to the server's re-read:** the server recomputes the same decision independently. No divergence found.
- **System-class rows demoted to OOS by the new path (unproven, low reach):** `heap_attrinfo_determine_disk_layout` has no class gate, and SA compactdb includes system classes (`compactdb.c:211`), while the CS client excludes them (`compactdb_cl.c:1012`). A system-class row is only rewritten if it has an old representation or a dangling ref. The CS server path already does this to system classes. Not pursued.
- **`qmgr_add_modified_class` growth per row:** deduplicated (`query_manager.c:2589-2647`), bounded.
- **Stale error from `process_value` for deleted refs:** the existing pattern in the CS path. Harmless in SA: later code only reads `er_errid` on failure paths.
- **`#if !defined(NDEBUG)` helper:** used only inside `assert()`, so no unused-function risk in release.

## Unresolved / next checks (coordinator-owned)

1. SR-1 fault-injection replay as described. Expected if confirmed: the row's chain reclaimed while the row still references it.
2. Large-table compactdb run to measure SR-4: transaction log bytes, commit wall time, and peak space. Compare base against head.
3. Debug HA test with an oversized user-class image, only if mixed-version or mixed-page-size HA is supported, to confirm the assert behavior.
4. Run the author's `cbrd_27924` shell TC and `unit_tests/oos` ctest. The PR body already claims 16 TC items OK and 74 ctest passes, but I did not rerun them.

Budget: about 40 minutes of source reading, no execution.
