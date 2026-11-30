# Develop-interaction review, PR #8839 at `e1c96bc90f` (attempt 4, round 4)

**Verdict: no candidate findings.** Nothing in develop's `7bfcaf7c8c..26c69b7c69` interacts with the PR's batch-path change to create a P0/P1/P2 defect. Evidence is source-only (levels 2-3). I ran no build, database or probe, per the read-only assignment.

## Pinned identity (verified)
- `git rev-parse HEAD` is `e1c96bc90fbc367be4f68ee37a2fa3d89fc97c21`, detached, status clean.
- `git merge-base 26c69b7c69 e1c96bc90f` is `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`.
- `git merge-base 7bfcaf7c8c e1c96bc90f` is `7bfcaf7c8c`.
- `git diff 26c69b7c69 e1c96bc90f --stat` gives the same four files and `+19/-47` as attempt 3.
  - The files are `load_server_loader.cpp` and `.hpp`, and `locator_sr.c` and `.h`.
- `range-diff.txt` shows all four commits as `=`.
- `gh-pr-info` on the detached HEAD needs a selector. `gh-pr-info 8839` returned PR #8839, OPEN, base `develop`, `headRefName` `CBRD-28259`, and `headRefOid` equal to the pinned head.
- The develop delta is the four commits `18607263cc`, `a09a504592`, `c0eea28d87` and `26c69b7c69`. It touches 17 non-test files:
  - `heap_file.c`, `heap_file.h`, `heap_oos.cpp`
  - `oos_file.cpp`, `oos_file.hpp`
  - `vacuum.c`, `vacuum_oos.cpp`
  - `page_buffer.c`, `thread_entry.cpp`, `boot_sr.c`
  - `system_parameter.c`, `system_parameter.h`
  - `fault_injection.c`, `fault_injection.h`
  - `error_code.h` and the two `cubrid.msg` files
- None of these is a loaddb, partition or locator file, so the develop delta and the PR patch overlap in no file.

## Inspected paths
- **Loader:** `load_server_loader.cpp` `init` (`:663-680`), `finish_line` (`:899-917`), `flush_records` (`:966-1072`), `start_scancache` and `start_attrinfo` (`:1396-1459`).
- **Locator:** `locator_sr.c` `locator_finalize_oos_record` (`:6766-6793`), `locator_insert_force` (`:6836-7187`), `locator_multi_insert_force` (`:16779-16921`), and `locator_sr.h:208-213`.
- **Heap and OOS layout:**
  - `heap_file.c`: the threshold functions (`:14253-14316`), `heap_attrinfo_determine_disk_layout` (`:14401-14540`), the transform (`:15570-15700`), `heap_attrinfo_prepare_record` (`:14936-14970`), `heap_alloc_new_page` (`:30158`), `heap_get_insert_location_with_lock` (`:24221-24229`).
  - `heap_oos.cpp`: `needs_record_preparation` (`:119-130`), `finalize_record` (`:190-330`), `begin_insert_publication` (`:887-905`), `insert_serialized_values` (`:915-940`).
- **Page buffer:** `page_buffer.c` `:7090-7125` and `:7530-7547`.
- **OOS reclaim and vacuum:** `oos_file.cpp` reclaim, `vacuum_oos.cpp`, `vacuum.c`.
- **Threads and params:** `thread_entry.cpp:670-695`, `system_parameter.c/.h`, `boot_sr.c`, `oid.c:386`.
- **Loaddb error filter:** `load_error_handler.cpp:150-190`.
- **Prior reports:** the attempt-1, attempt-2 and attempt-3 reports, and attempt 3's `reviewer-*` reports.

## Q1. `a09a504592`: which class OID reaches the threshold code

**Invariants and evidence**
- **I1. Every class OID on the loaddb path is the partition's own OID, so layout and insert agree.**
  - `init` sets `class_oid = m_class_entry->get_class_oid ()` (`:660`) and calls `start_scancache (class_oid)` and `start_attrinfo (class_oid)` (`:679-680`) with that one OID.
  - `heap_attrinfo_start` sets `attr_info->class_oid = *class_oid` (`heap_file.c:10989`).
  - `heap_scancache_start_modify` sets `scan_cache->node.class_oid` and `hfid` from the same OID (`heap_file.c:6734, 6749`).
  - `flush_records` passes `&m_scancache.node.hfid` and `&m_scancache.node.class_oid` on both the per-row call (`:1021-1024`) and the batch call (`:1053-1056`).
  - The root OID is never looked up on this path. The PR removed `partition_find_root_class_oid` from `start_attrinfo` (`:1452-1459`).
  - Level 3.
- **I2. The demotion target is consulted only at layout time, from the attrinfo class OID.**
  - The only loaddb-reachable consumer is `heap_attrinfo_determine_disk_layout`, which calls `heap_oos_inline_target_size (&attr_info->class_oid)` (`heap_file.c:14486`).
  - `finish_line` reaches it through `heap_attrinfo_prepare_record` (`:899`).
  - The class OID is the partition's. `oid_is_system_class` is `oid_is_cached_class_oid` (`oid.c:386`), so it is false for a user partition and the threshold applies to it.
  - Level 3.
- **I3. Nothing checks the target at insert time, so no record can be checked against a different target.**
  - `heap_oos_needs_record_preparation` is the only other consumer of `heap_oos_inline_target_size`. It is gated in `locator_finalize_oos_record` by `(from_copyarea || from_workspace)` (`locator_sr.c:6767-6769`).
  - Loaddb's per-row call passes `from_copyarea=false` and `force_flags = DONT_CHECK_FK | HAS_BU_LOCK`, with no `FROM_WORKSPACE` (`:1015, 1024`).
  - `locator_sr.h:212` defaults `from_copyarea=false`, so every inner `locator_insert_force` call in `locator_multi_insert_force` (`:16822, 16853, 16908`) also skips it.
  - So loaddb takes `heap_oos_finalize_record (class_oid, record, pending)` (`locator_sr.c:6793`). It either writes the OOS chains for a prepared record or, with `pending == nullptr`, only validates stub structure (`heap_oos.cpp:195-197`).
  - Neither branch consults the target.
  - `locator_multi_insert_force` first finalizes every row with `heap_oos_finalize_record (class_oid, ...)` (`:16801-16808`). `class_oid` is the same partition OID, so the OOS file comes from `heap_get_class_hfid` of the partition (`heap_oos.cpp:921`). That is the same destination the per-row path uses.
  - Level 3.
- **I4. The threshold cannot change between `finish_line` and the flush.**
  - The parameter has static flags `PRM_FOR_SERVER` only (`system_parameter.c`, +840/+5840 hunk). It has no `PRM_USER_CHANGE`, no `PRM_RELOADABLE`, and `PRM_CLEAR_DYNAMIC_FLAG` is `0x0` (`system_parameter.h:704`).
  - It is therefore a process-lifetime constant, checked at boot against `[auto target, heap_Maxslotted_reclength]` (`heap_file.c:14284-14295`, `boot_sr.c` hunks).
  - A batch is collected and flushed in one server process, so a record cannot be prepared under one threshold and inserted under another.
  - Level 2-3. This is a code-based argument, not an executed one.
- **I5. A larger inline target cannot produce an oversized or unlogged row on the batch path.**
  - `heap_attrinfo_transform_to_disk_internal` rejects any user-class row whose inline size plus the full MVCC header exceeds `heap_Maxslotted_reclength` (`heap_file.c:15626-15632`). The threshold is capped at that same value.
  - Rows that reach `locator_multi_insert_force` therefore always fit an empty heap page. Both paths for a row of that size are safe:
    - The hint-page insert returns `ER_SP_NOSPACE_IN_PAGE` instead of falling back to an unlogged page (`heap_file.c:24224-24226`).
    - The `heap_is_big_length` branch in the multi-insert is unreachable for user classes from loaddb.
  - Level 3.

**Conclusion.** For a partition on the batch path, the attrinfo class, the scan-cache class, the finalize destination and the OOS file owner are all the same partition OID. No consumer re-checks the target at insert. Layout and finalize cannot diverge, and this interaction does not depend on the PR's routing change.

## Q2. `26c69b7c69`, `oos_file.cpp`, `vacuum_oos.cpp`

- **Reclaim and notification work is not in loaddb's path.**
  - The delta changes only the consumers of a reclaim intent:
    - `oos_reclaim_notified_chains`, a vacuum-only caller (`vacuum_oos.cpp:270`).
    - `oos_rv_reclaim_on_postpone`, run from the `RVOOS_RECLAIM_POSTPONE` recovery entry (`recovery.c:918-921`).
    - `oos_delete_chain`, plus fault-injection hooks and the new `ER_VACUUM_OOS_RECLAIM_DEFERRED` (-1425).
  - Intents are logged only by `heap_oos.cpp:1118` (UPDATE/DELETE drop) and `vacuum_oos.cpp:193` (vacuum REMOVE).
  - Loaddb's insert path logs no reclaim intent and no notification. It calls `heap_oos_insert_serialized_values` and `oos_insert_many`, which this delta does not modify.
  - Level 2-3.
- **Per-row `log_sysop_abort` rollback is unchanged.**
  - It rolls back OOS inserts through their own undo records. It does not call the reclaimer.
  - `heap_oos_begin_insert_publication`, `oos_oids` and `oos_insert_lsa_queue` are untouched. The only `heap_oos.cpp` change is one line, `heap_oos_inline_target_size (class_oid)` at `:129`.
  - Level 2-3.
- **Batch bulk page logging is unaffected.**
  - `pgbuf_log_redo_new_page` and `heap_log_postpone_heap_append_pages` are in `locator_sr.c`, which the delta does not touch. `heap_file.c`'s delta covers only the threshold functions and `heap_attrinfo_determine_disk_layout`.
  - The postpone that appends bulk pages is `heap_rv_postpone_append_pages_to_heap`. It is unrelated to `RVOOS_RECLAIM_POSTPONE`.
  - Level 2.
- **Renumbering does not affect the error control file.**
  - `ER_LAST_ERROR` moved from -1425 to -1426. Loaddb's filter arrays are sized `-ER_LAST_ERROR` and bounds-checked with `errcode >= -ER_LAST_ERROR` (`load_object.c:994, 1044, 1075`), and the same macro sizes the server side (`network_interface_sr.cpp:1842`).
  - A build-time constant moves consistently, and the default notification codes (0, -24..-33, -125, -614) are unaffected.
  - Level 2.
- **Reverse direction.** Rows loaded by the batch path are later vacuumed by the same vacuum code with or without the delta. Nothing in `vacuum.c`'s delta (`vacuum_is_oos_deferral`, the deferral-code bookkeeping) depends on how the row was inserted.

## Q3. `18607263cc` page buffer and `c0eea28d87` log writer slot

**`18607263cc` (`page_buffer.c:7098-7125`, `:7532-7547`)**
- It changes two behaviors:
  - A refused conditional latch from a non-holder no longer sets `waiter_exists`.
  - `pgbuf_unlatch_bcb_upon_unfix` places a void-zone BCB in an LRU list when every blocked waiter gave up.
- Both are general buffer-manager behavior. The loaddb batch path uses the same fix and latch primitives as any heap insert. The only spots where a refused conditional latch can occur on that path are the ordered-fix retry in `pgbuf_ordered_fix` (`page_buffer.c:2338`) and the heap best-space search. Both fall back to an unconditional fix or move to another page after a refusal. Neither reads `waiter_exists`.
- A new page from `heap_alloc_new_page` is not reachable by other threads until the postpone appends it to the heap, so the batch hint page is uncontended. `heap_oos_find_vfid (..., docreate=true)` in `finalize` is unconditional (`heap_file.c:14688-14690, 14672-14675`). The conditional variant `heap_oos_find_vfid_nowait` is used only by vacuum.
- If anything, parallel loaddb workers on one heap benefit, because refused conditional fixes no longer leave stale waiter state.
- Level 3 by source, with no loaddb-specific dependency.

**`c0eea28d87` (`thread_entry.cpp:679`)**
- The new early `break` fires only when `conn_entry->stop_phase == THREAD_STOP_LOGWR`. That value is set at one place, the copylogdb log writer's connection (`log_writer.c:2626`).
- Loaddb workers take the session's client connection (`load_session.cpp:127`), which is initialized to `THREAD_STOP_WORKERS_EXCEPT_LOGWR` (`connection_sr.c:284, 378`). They never match the condition, so their slot handling is unchanged.
- Level 3.

## Safety facts

| ID | Fact | Evidence | Level |
|---|---|---|---|
| D-1 | The partition's own OID is the attrinfo, scan-cache and OOS-finalize class on the batch path | `load_server_loader.cpp:660, 679-680, 1021-1024, 1053-1056`; `heap_file.c:10989, 6734` | 3 |
| D-2 | The inline target is read only at layout, from the attrinfo class; insert only validates stubs | `heap_file.c:14486`; `locator_sr.c:6767-6793`; `locator_sr.h:212`; `heap_oos.cpp:195-197` | 3 |
| D-3 | The threshold is static for the process lifetime and bounded by the max slotted record length | `system_parameter.h:704`; `heap_file.c:14284-14295` | 2-3 |
| D-4 | The develop OOS and vacuum changes are in reclaim consumers that loaddb's insert path never calls | `oos_file.cpp` delta; `heap_oos.cpp:1118`; `vacuum_oos.cpp:193, 270`; `recovery.c:918` | 2-3 |
| D-5 | The page-buffer conditional-latch fix and the log-writer slot change do not apply to loaddb workers | `page_buffer.c:7098-7125, 7532-7547`; `thread_entry.cpp:679`; `load_session.cpp:127`; `log_writer.c:2626` | 3 |
| D-6 | All callers of the renamed `heap_oos_inline_target_size` were updated, and no leftover reference to the PR's removed symbols exists | grep of `src/` and `unit_tests/` | 2 |

## Candidate findings
None. No P0, P1 or P2.

## Source-only risks (not PR-introduced, not new from develop)
- **R-1 (P3, pre-existing): an empty heap page per near-page-sized row.**
  - If a single record satisfies `DB_ALIGN (len, 8) + slot >= heap_max_page_size` (`locator_sr.c:16811, 16837-16839`), the batch path allocates and logs an empty page. It also appends that page to the heap on postpone (`:16844, 16872-16876, 16919`).
  - The row is then inserted normally, so there is no corruption, only wasted pages.
  - A high `oos_trigger_threshold`, above roughly 0.9 times the nonheader page capacity, makes this reachable by ordinary rows. FORCE_INLINE or fixed-width columns could already reach it.
  - Ordinary tables already took the batch path on develop, so the PR only extends the same behavior to partitions.
  - Evidence level 2. Not reproduced.
- **R-2 (carried, unchanged): attempt-3 N1 and N2.** N1 is error code 0 among the default notification codes. N2 is CDC visibility differing between the batch and per-row paths. Both predate the PR. Develop does not change them.

## Cleared risks and rejected hypotheses
- H1, a record laid out under one class OID and finalized or checked under another, is rejected. D-1 to D-3 show the same OID throughout and no insert-time target check.
- H2, a threshold change between prepare and flush, is rejected by D-3.
- H3, `oid_is_system_class` returning true for a partition or hitting its non-null assert, is rejected.
  - A partition is not a cached system class OID.
  - `oid_is_system_class` asserts a non-null OID (`oid.c:388`), and `heap_attrinfo_start` always sets `class_oid`.
- H4, OOS insert, abort or reclaim interplay with the PR's per-row sysop abort, is rejected by D-4.
- H5, a conditional-latch change affecting loaddb's bulk path or its hint page, is rejected by D-5.
- H6, the log-writer slot change affecting loaddb workers, is rejected by D-5.
- H7, `ER_LAST_ERROR` renumbering breaking the error control file range, is rejected. The macro is used consistently on both sides.
- H8, an oversized inline record escaping into REC_BIGONE or an unlogged page under bulk logging with a high threshold, is rejected by I5.

## Suggested probes for the coordinator (optional, no blocker)
1. **Partition with OOS columns under a raised threshold.**
   - Set `oos_trigger_threshold` (for example 8192) in `cubrid.conf` and restart. Create a range partition with a wide VARCHAR column.
   - Load one partition directly, once without and once with an error control file.
   - Compare row counts and value integrity with `SELECT` and run `checkdb -S`. This covers D-1 to D-3 in the running database.
2. **R-1 (optional, low value).** Set the threshold near `heap_Maxslotted_reclength` and load a partition with rows of 14-15 KB at a 16 KB page. Check that the load succeeds and `checkdb` passes, and note the page count against the same load into an ordinary table, which develop already sends down the batch path.
3. **Concurrency.** A `loaddb_worker_count` of 4 or more into one partition with a PK and OOS-sized values, then `checkdb -S`. This is attempt 3's SR-B probe extended with OOS rows.

## Ping-pong assessment (round 4)

**Settled.**
- Attempt 1 found F1 [P2], which was fixed with `SINGLE_ROW_INSERT`.
- Attempt 2 had M2 (`-886`), fixed by the cleanup commit, and M3 (comment), also fixed.
- Attempt 3 found F2 [P2], fixed by the structural rule "any ignored error means per-row". That attempt's two independent reviewers agreed on it, and the coordinator's F2 replay, `-670` probe and timing gave execution evidence.
- Round 4 is a pure rebase, so no new review question exists on the PR's own code.

**No oscillation.**
- The routing rule changed three times, always in the same direction: more loads go per-row. No round reverted a prior round's decision.
- The final rule closes the whole class (any error raised during insert), where earlier rules were allow-lists that each missed a case.
- The one possible reverse swing is the optional M5 refinement, which would not count the default notification codes as insert filters. It would loosen the rule and risk reintroducing F2-class loss. I recommend not doing it in this PR.

**Items for a developer decision. These are ownership calls, not reviewer disagreements:**
1. **Scope and PR description (M1, M5).**
   - The title says "partitions", but the shipped behavior also moves every ordinary-table load that has an error control file to the per-row path. Attempt 3 measured about 1.24x in a debug build on a loaded host.
   - That also fixes pre-existing silent whole-batch loss and `-886` handling.
   - The decision is to accept this explicitly and state it in the description, or to narrow the change. Attempt 3 recorded it as accepted.
   - I found nothing new that changes that trade-off.
2. **CDC visibility (N2).** This is a possible phantom supplemental INSERT, pre-existing and not caused by this PR. If CDC with loaddb is supported, it belongs in a separate issue.
3. **Regression testcase for F2.** None is in the engine diff. It belongs in the TC PRs.

I recommend no further self-review rounds unless the PR content changes. Round 4 found nothing in its own scope, and the remaining items need the author or maintainers, not another review pass.

## Coverage and budget
- **Coverage:** complete for the assigned scope. That covers all four develop commits, the loaddb batch and per-row paths, the OOS finalize and insert path, and the prior reports.
- **Not covered, by constraint:** any build or runtime execution. All claims are level 2-3. The probes above are the cheapest runtime checks.
- **Budget:** about 38 tool calls, within the roughly 40-call target. No agents were spawned and nothing was written. The one `gh-pr-info` call was read-only.
