# R2 (Concurrency + Recovery) report: CUBRID PR #8956 (CBRD-28614)

**Verdict:** I found no defect in my scope that this PR introduces or exposes. Q1 holds: chain C is reclaimed exactly once, only after no visible version references it, through ordinary rollback and through crash restart. One P3 hardening suggestion and two P3 test gaps follow. Nothing was executed, so every claim below is source evidence (level 2–3).

## Pinned identity
- Checkout `/home/vimkim/gh/cb/CBRD-28614-pr-8956`. HEAD verified as `10af6e1583bbef9b140d8c1178b62fd7cc40592b`, tree clean.
- Merge base `64f49d205457b91858c125c99513f1e372ef15ef`.
- Patch `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8956-10af6e1583-a1/pr.patch` (426 lines, 7 files).
- No build, ctest, server or TLA+ run. All evidence is pinned source.

## Inspected paths
- `src/transaction/locator_sr.c`
  - `locator_attribute_info_force`, 10040–10215
  - `locator_move_record`, 7275–7340
  - `locator_update_force` pruning and finalize, 7905–7985
  - `locator_insert_force` prune and finalize, 6841–6970
  - `locator_delete_force_for_moving` / `_internal`, 8326–8525
- `src/storage/heap_oos.cpp`
  - `heap_oos_copy_reused_value` and `heap_oos_finalize_record`, 189–378
  - `heap_oos_delete_unreferenced` and `heap_oos_log_update_drop`, 1092–1159
- `src/storage/heap_oos_value_ref.cpp`: `decode_stub`, `read_into`
- `src/storage/heap_pending_record.{hpp,cpp}`: `retain`, destructor, `reuses_stubs*`
- `src/storage/heap_file.c`
  - `heap_attrinfo_plan_reused_oos_stubs`, 14497–14530
  - transform, 16045–16075
  - MVCC update drop sites, 30540–30556 and 31034–31046
  - MVCC delete reclaim guards, 29768–29773 and 30113–30120
  - `HEAP_UPDATE_IS_MVCC_OP`, `heap_file.h`:289–294
- `src/storage/oos_file.cpp`
  - `oos_read` with identity check, 2944–2975
  - ADR-0008 intents comment, `oos_file.hpp`:65–74
  - `oos_log_update_drop_intent`, 4081–4109
- `src/query/vacuum.c`: `vacuum_heap_prepare_oos_vfid`, 2354–2402; REMOVE sysop with OOS reclaim intent, 2622–2775
- `src/query/query_executor.c`
  - per-row class and `attr_info` restart, 20109–20147
  - ODKU, 22255–22346 and 23305–23336
  - increment path, 24673
- `src/query/fetch.c`: `TYPE_CLASSOID`, 1715–1719
- `src/query/partition.c`: `partition_prune_insert`, 4208–4290
- `src/query/execute_schema.c`: `do_redistribute_partitions_data`, 6112–6150 (ALTER PARTITION runs `UPDATE t SET key=key`)
- `/home/vimkim/gh/my-cubrid-docs/cbrd-28614/pr-context.md`

## Invariants checked
- **I1 (chain–file affinity).** A record in heap H keeps a disk stub as-is only if the chain lives in H's OOS file. Otherwise the value is copied into H's OOS file.
- **I2 (single reclaimer).** Each chain is reclaimed exactly once. That happens either through an MVCC UPDATE drop-postpone (`RVOOS_UPDATE_DROP_POSTPONE`, then `RVOOS_NOTIFY_VACUUM`) or through a vacuum REMOVE of the last version that holds it.
- **I3 (no early reclaim).** Neither reclaimer runs while a snapshot can still see a version that holds the chain.
- **I4 (abort and undo).** No undo of a reusing or copying UPDATE deletes the shared chain C.
- **I5 (log-format stability).** No new log record or recovery index exists, and restart replay is unchanged.
- **I6 (concurrent copy read).** The copy read in `heap_oos_copy_reused_value` cannot race with a reclaim of C.

## Safety facts

**SF1: the partition's own IDs flow through the whole path (level 2).**
- In UPDATE, `attr_info->class_oid` is the scan tuple's class, which is the partition (`query_executor.c`:20109–20147, `fetch.c`:1715–1719).
- `locator_update_force` re-derives the row's real class and HFID from the OID (`locator_sr.c`:7922–7929) before finalize at 7971 and `heap_create_update_context` at 7981.
- The drop intent uses `context->hfid`, the partition heap (`heap_oos.cpp`:1158).
- Vacuum resolves the OOS VFID from `helper->hfid`, the partition heap of the log record (`vacuum.c`:2354–2402).
- I found no place that substitutes the root OID or root HFID.
- Drop notifications under partition HFIDs already existed before this PR: an update without reuse dropped all old chains through `heap_oos_log_update_drop` at `heap_file.c`:31039. So the PR adds no new consumer.

**SF2: the reuse-or-copy decision preserves I1 (level 3).**
- The reused class is set to `attr_info->class_oid` (`heap_file.c`:16068–16071).
- Finalize keeps a stub only if that class equals `destination` (`heap_oos.cpp`:311); otherwise it copies (318).
- For a row that stays, `destination` is the row's real class (`locator_sr.c`:7922), which owns the chain.
- For a row that moves, `destination` is the pruned partition (7952 → 7303), which is not the source, so the value is copied.
- In ODKU on a partitioned root, `attr_info` is the root (`query_executor.c`:22268–22270). Its class is never a destination (assert at `locator_sr.c`:7283), so the value is always copied. This matches pr-context.md: "ODKU … no reuse, as before".

**SF3: C cannot be reclaimed while it is copied (level 3).**
- `old_recdes` is the latest version, X-locked (`locator_sr.c`:10057–10099). It references C.
- A drop-postpone for C needs a committed later version that drops C. None exists, because the source is the latest version and the X lock blocks other writers.
- A REMOVE of C needs the source version to be MVCC-deleted, and that delete to be older than every active snapshot. The only delete is this transaction's own, done after the copy (`locator_move_record` inserts at 7303/7320 before deleting at 7334). Vacuum cannot act on it before commit.
- The ordering is therefore not even load-bearing.
- `oos_read` checks the chain's identity stamp (`oos_file.cpp`:2969 passes `&ref`), so a stale chain would raise an error, not return wrong bytes.

**SF4: an MVCC delete reclaims nothing eagerly (level 2).**
- `heap_file.c`:30113–30120 and 29768–29773 gate the eager reclaim on `!is_mvcc_op`.
- The move delete is an ordinary MVCC `heap_delete_logical` (`locator_sr.c` around 8520).
- The only reclaimer of the source version's chains is vacuum REMOVE, which logs a reclaim intent for every chain in the record inside one sysop (`vacuum.c`:2687–2703 and 2749–2772).

**SF5: no new log records (level 2).**
- The copy is a read.
- The destination write goes through `heap_oos_insert_serialized_values`, which emits the same `RVOOS_INSERT` records that partitioned UPDATEs emitted before the PR (they then read the values at prepare time).
- A row that stays emits no insert and no drop for unassigned columns, exactly like a plain table.
- SA_MODE never reuses: `HEAP_UPDATE_IS_MVCC_OP` is false there (`heap_file.h`:293).

**SF6: latches (level 2).**
- Finalize runs before any heap page is fixed for the insert or update.
- `oos_read` holds one read latch on one OOS page at a time and releases it (`oos_file.cpp`:2956–2970).
- The pre-PR move path already did OOS writes at this same point, so the PR adds no new latch-order edge.

## Q1 answer (actor and state sequence)

Initial state: v1 is in partition P1's heap at OID o, with stub → C in P1's OOS file.

1. **T_a: an UPDATE that does not assign c1, same partition.**
   - Reuse is enabled (`locator_sr.c`:10162).
   - The plan copies C's stub (`heap_file.c`:14497–14530) and sets the reused class to P1 (16071).
   - Pruning keeps the row in P1 (7913–7929). Finalize keeps the stub (`heap_oos.cpp`:311–314).
   - `heap_update_logical` writes v2 in place. v1 now exists only as the undo image (prev-version LSA).
   - `heap_oos_log_update_drop` finds C in the new record, so it logs no drop for C (`heap_file.c`:31039, `heap_oos.cpp`:1153–1158).
   - T_a commits. C is now referenced by v1 (log image) and v2 (heap).
2. **T_b: an UPDATE that moves the row to P2.**
   - It X-locks o, and `old_recdes` = v2.
   - Pruning picks P2, so `locator_move_record` runs (7952).
   - The insert into P2 happens first (7303): finalize sees destination P2, which differs from the reused class P1, so `heap_oos_copy_reused_value` reads C through `oos_read` with the stamp check and inserts C′ into P2's OOS file (`heap_oos.cpp`:318 and 339; `RVOOS_INSERT` logged). Heap insert of v3 follows.
   - Then the MVCC delete of v2 in P1 sets T_b's delete MVCCID (7334). No eager reclaim happens (SF4).
3. **Commit of T_b.** There is no OOS postpone. Vacuum later reads T_b's delete log entry. Once T_b's MVCCID is older than every active snapshot, it REMOVEs v2's slot and reclaims C inside one sysop (`vacuum.c`:2687–2703).
   - **Exactly once:** the only REMOVE of C comes from v2's slot, and no drop-postpone for C exists (step 1 logged none, and the move path never calls `heap_update`).
   - **Never early:** any snapshot that can see v1 or v2 started before T_b committed, so it holds back the vacuum horizon.
4. **Rollback of T_b** (whole transaction, statement or savepoint). Undo runs in reverse log order:
   - clear the delete MVCCID on v2 in P1;
   - undo the heap insert of v3 in P2;
   - undo the `RVOOS_INSERT`s, which delete C′.
   No undo record names C (the copy was only a read), so C survives. v2 is restored with its stub to C.
5. **Rollback of T_a before commit.** The heap-update undo restores v1's image (stub → C). T_a inserted no chain and logged no drop, so nothing touches C. The design comment says a rollback discards the drop postpone (`oos_file.hpp`:74), but T_a has none for C anyway.
6. **Crash recovery.**
   - **Crash before T_b commits:** T_b is a loser. Restart undo equals step 4 and leaves C durable.
   - **Crash after T_b commits:** redo replays the P2 insert and the P1 delete. Vacuum reprocesses the log block after restart and does step 3.
   - **Crash inside the vacuum REMOVE sysop:** the ADR-0008 restart path reruns the `RVOOS_RECLAIM_POSTPONE`, which skips a deleted or stamp-mismatched head. This mechanism predates the PR and is not changed by it.
   - No new log record (SF5).
   - **Variant:** if T_a's update record is vacuumed after v2 is already REMOVEd, vacuum finds the slot empty or reused with a non-matching header. This is the standard CUBRID vacuum path, unchanged by the PR (level 2).

## Rejected hypotheses
- **H1: cross-file reuse when `attr_info`'s class differs from the source partition.** Rejected for every caller I traced (SF2). This hazard needs `attr_info->class_oid` to equal the destination while differing from the class of `oid`. No such path exists: UPDATE uses the tuple class, which equals the OID's heap class; ODKU uses the root; the FK SET NULL/CASCADE path (`locator_sr.c`:6313) passes `DB_NOT_PARTITIONED_CLASS` and never moves, which predates this PR.
- **H2: the move's delete or reclaim of C runs before the copy.** Rejected by the insert-before-delete order in `locator_move_record` and by MVCC gating of REMOVE (SF3, SF4).
- **H3: double reclaim of C (drop-postpone plus REMOVE).** Rejected. The move path never runs `heap_update` on P1, and a stay update that keeps C logs no drop. I also checked mixed sequences: v2 → v3 drops C through a postpone, then a move REMOVEs v3's other chains. Each chain is reclaimed once.
- **H4: undo frees C.** Rejected. The copy is read-only, and only C′ carries an `RVOOS_INSERT` undo.
- **H5: partition DDL (`UPDATE t SET key=key` in `do_redistribute_partitions_data`).** Rows that move are copied before the source partition's files are destroyed at commit. Rows that stay reuse. No new hazard.
- **H6: SA_MODE or MVCC-disabled classes.** Reuse is off in both (`heap_file.h`:293, `locator_sr.c`:10162).

## Candidate findings (none P0–P2)

**R2-01, P3 (hardening, not a defect).** The reuse decision keys on `attr_info->class_oid` instead of the actual class of `old_recdes`.
- Location: `heap_file.c`:16071 with `heap_oos.cpp`:311.
- Correctness depends on every caller passing an `attr_info` whose class is the OID's heap class, or one that can never be a destination. That holds today (SF2, H1).
- Suggestion: in `locator_update_force`, add a debug assert after 7922 that `pending->reuses_stubs()` implies the reused class equals the re-derived `class_oid`. Alternatively, set the reused class from the source heap's class.
- Attribution: this PR exposes it, because before the PR a mismatch failed loudly with `ER_GENERIC_ERROR`. Evidence level 2.

**R2-02, P3 (test gap).** No test covers abort of a moving UPDATE whose `pending` reuses stubs. Probe for the coordinator, a new gtest in `unit_tests/oos/test_oos_update_reuse_server.cpp` on a fresh LIST table:
1. `find_setup_row("<t>__p__p0")`, then record `old_c1` and `old_c2`.
2. `update_partition_key(oid, 11)`, then `xtran_server_abort`.
3. **Expected:** `chain_live(old_c1)` and `chain_live(old_c2)`; `value_of` in p0 equals `C1_VALUE`/`C2_VALUE`; p1 `oos_stats().num_recs == 0`; `cubrid checkdb` rc 0.
4. **A failure looks like:** a dead source chain, or orphan records left in p1.

**R2-03, P3 (test gap).** No test covers the full chain-sharing lifecycle across a move: reuse, then move, then vacuum. Probe:
1. On `t_reuse_part_vacuum`, run `update_row(k)` and commit; record `shared_c1` and `shared_c2`.
2. Run `update_partition_key` to move the row and commit; then `close_log_block(blockid)`.
3. Wait until `!chain_live(shared_c1) && !chain_live(shared_c2)`.
4. **Expected:** the moved row in p1 reads `C1_VALUE`/`C2_VALUE`; checkdb rc 0, with no double-delete error or skipped-cleanup diagnostic in the server error log.
5. An optional variant opens a REPEATABLE READ snapshot before the move. The chains must stay live until it ends; that is the same pattern as `SnapshotOfTheReusingVersionHoldsTheReclaim`.

**Design trade-off for human decision (not a bug).** ODKU on a partitioned table still copies the value on every update, because its `attr_info` is the root. That is correct but not optimized, and pr-context.md already lists it as a follow-up.

## Unresolved questions
- I did not verify that vacuum treats the slot correctly when T_a's update record is vacuumed after REMOVE (Q1 variant). It is standard vacuum behaviour and unchanged by the PR, but I have no level-3 trace.
- Whether `RVREPL_OOS_INSERT` vs `RVREPL_OOS_REUSE` on a move is applied correctly on the replica is out of my scope; that belongs to the HA reviewer.
- Representation-ID alignment between source and destination partitions for stub locations is the same before and after the PR, and belongs to the systems or storage reviewer.

## Coverage and budget
- Coverage is **complete** for the assigned invariants I1–I6 and Q1, at source-evidence level 2–3. Nothing was executed (level 4/5): R2-02 and R2-03 are the cheapest decisive replay probes.
- Time spent was about 55 minutes.