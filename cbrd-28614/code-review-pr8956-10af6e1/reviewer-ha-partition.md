# R3 report: HA and partition/locator semantics, PR #8956 (CBRD-28614)

Reviewer: R3 (HA + partition/locator semantics). Mode: static source review only, no build, no run, no server, no agents, nothing published, no file modified.

## 0. Verdict

- I found no P0, P1 or P2 defect in my scope. Evidence is static only (levels 2-3, no runtime).
- I found one P3 hardening item (C1), one P3 test-gap item (C2), and one pre-existing assumption (C3) that this PR leans on slightly more.
- The Q1 sequence (reuse, then cross-partition move) reclaims chain C exactly once. Rollback and crash handling are inherited from existing undo and postpone machinery, with no new gap found.
- Two items are design trade-offs for a human, not bugs. They are listed in section 9.

## 1. Pinned identity

- Repo: `/home/vimkim/gh/cb/CBRD-28614-pr-8956`, branch `CBRD-28614-pr-8956`.
- HEAD: `10af6e1583bbef9b140d8c1178b62fd7cc40592b`, re-verified with `git rev-parse` at the end of review. Working tree clean (`git status --short` empty).
- Merge base: `64f49d205457b91858c125c99513f1e372ef15ef`.
- Patch: `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8956-10af6e1583-a1/pr.patch` (7 files, +266/-25).
- Review checkout: no push and no CI authorization applies, and I did neither.

## 2. What the PR changes (the part that matters here)

- `src/transaction/locator_sr.c:10162` now sets `reuse_oos_stubs = HEAP_UPDATE_IS_MVCC_OP (!mvcc_is_mvcc_disabled_class (&class_oid), force_update_inplace)` for every MVCC UPDATE, partitioned classes included. Before, partitioned classes (not `DB_NOT_PARTITIONED_CLASS`) were excluded.
- `src/storage/heap_file.c:16068-16071`: when a plan reuses at least one stub, `pending->set_reused_stubs_class (attr_info->class_oid)`.
- `src/storage/heap_pending_record.hpp:78-89`: `reuses_stubs_of (class)` and the new `reuses_stubs ()`.
- `src/storage/heap_oos.cpp:290-356`, `heap_oos_finalize_record`, per OOS column holding a non-memory stub:
  - if `!pending->reuses_stubs ()`, return `ER_GENERIC_ERROR` (line 305);
  - if `pending->reuses_stubs_of (*destination)`, keep the stub and push `reused=true` (lines 311-314);
  - otherwise `heap_oos_copy_reused_value` (line 318) reads the value through the stub into a pending-owned buffer, `heap_oos_insert_serialized_values (destination, ...)` writes a new chain (line 339), and the stub is rewritten (lines 343-349).
  - Marker publication (`heap_oos_publish_reused_in_order`, line 356) happens only when `values.size () != reused.size ()`, that is, only when at least one column was reused in place.
- The invariant the PR depends on: `m_reused_stubs_class == destination` implies the stubs name chains in the destination class's OOS file.

## 3. Inspected paths (all read, nothing modified)

- PR code:
  - `src/transaction/locator_sr.c`: `locator_attribute_info_force` (~10014-10200), `locator_update_force` (7381-8120), `locator_move_record` (7275), `locator_insert_force` (finalize at 6947), `locator_finalize_oos_record` (6769), `locator_delete_force_internal`, `xlocator_repl_force` (~9300-9560), `locator_repl_prepare_force` (9024), `locator_oos_repl_rcvindex` (17131), `locator_copy_reused_oos_stub` (~17177), `locator_fixup_oos_oids_in_recdes` (~17253), `locator_area_op_to_pruning_type` (15139), `locator_redistribute_partition_data` (~15380-15600), `locator_lock_and_get_object` (16442), master repl-item logging in `locator_add_or_remove_index_internal` (~10640-10665) and `locator_update_index` (~11480-11520).
  - `src/storage/heap_oos.cpp`, `heap_oos_value_ref.*`, `heap_pending_record.*`.
  - `src/storage/heap_file.c`: plan (14497), transform (~16045-16200), `heap_attrinfo_set_uninitialized`, MVCC delete and update OOS hooks (29773, 30120, 30548, 31039), `heap_prepare_get_context` (~7875), `heap_init_get_context` (34253).
- Callers and partitioning:
  - `src/query/query_executor.c`: `qexec_execute_update` (19790, attr_info start 20144, force 20454), `qexec_upddel_setup_current_class` (39609), the ODKU functions (~22010-22400), increment (~24610-24690), `qexec_execute_selupd_list_find_class` (~24730), MERGE (39767).
  - `src/query/partition.c`: `partition_find_partition_for_record`, `partition_prune_insert`, `partition_prune_update` (~4597), `partition_load_pruning_context` (3165).
  - `src/query/execute_schema.c`: `do_redistribute_partitions_data` (6112), plus promote/remove/reorganize/coalesce.
  - `src/query/execute_statement.c:3735-3752, 4600-4615`.
- HA:
  - `src/transaction/log_applier.c`: `la_repl_add_object`, `la_apply_update_log`, `la_apply_oos_insert_log`, `la_apply_oos_reuse_log`.
  - `src/transaction/replication.c`: `repl_log_insert_internal` (OOS_REUSE null LSA at ~630), `repl_is_oos_item` (984).
- Reclaim and vacuum:
  - `src/storage/oos_file.cpp`: insert log (3362), `oos_log_update_drop_intent` (~4075), `oos_rv_reclaim_on_postpone` (~4237), `oos_rv_update_drop_on_postpone` (~4362).
  - `src/query/vacuum.c`: `vacuum_heap_record` (2590-2780), and `src/query/vacuum_oos.cpp` (~150).
- Tests: `unit_tests/oos/test_oos_update_reuse_server.cpp`, `unit_tests/oos/scripts/setup_update_reuse_tables.sh`, `unit_tests/oos/test_oos_server.cpp`.
- Docs: `/home/vimkim/gh/my-cubrid-docs/oos/*`. I found no partition-specific reuse design there. Git history is squashed, so I could not recover why the original `DB_NOT_PARTITIONED_CLASS` gate existed.

## 4. Evidence-level convention (my reading, since no run was permitted)

- 1 = inference or documentation only.
- 2 = a single path read in source.
- 3 = both ends of the contract read, writer and reader.
- 4 = an existing test exercises it.
- 5 = executed or reproduced here. Nothing in this report reaches 5.

## 5. Route table: who reaches `locator_attribute_info_force` with `reuse_oos_stubs` set

`class_oid` inside the function is `attr_info->class_oid` (`locator_sr.c:10046`, copied before pruning rewrites anything). `m_reused_stubs_class` is the same value (`heap_file.c:16071`). The destination for finalize is `heap_get_class_oid (oid)` after `partition_prune_update` (`locator_sr.c:7913-7922`), or `real_class_oid` on a move (`locator_sr.c:7952`, then the insert-side finalize at 6947).

| Route | attr_info class | pruning_type | old_recdes source | Destination at finalize | Result | Level |
|---|---|---|---|---|---|---|
| Executor UPDATE on partitioned table, row stays | row's actual partition P (`qexec_upddel_setup_current_class`, query_executor.c:39609) | `DB_PARTITIONED_CLASS` (root) or `DB_PARTITION_CLASS` (UPDATE directly on P) | `locator_sr.c:10154`, `copy_recdes` of the locked row | P (`heap_get_class_oid`, 7922) | `reuses_stubs_of(P)` true, reuse | 2-3 |
| Executor UPDATE, key change moves the row | P1 | as above | same | P2 (`real_class_oid`), via `locator_move_record` (7952) then `locator_insert_force` finalize (6947) | `reuses_stubs_of(P2)` false, copy into P2 | 3 |
| MERGE update, increment (`qexec_execute_increment`) | actual row partition | as above | same | same as UPDATE | reuse or copy as above; increment columns keep the ordinary path (plan skips `do_increment != 0`, heap_file.c:14530) | 2 |
| ODKU (`qexec_execute_duplicate_key_update`) | root, after `heap_attrinfo_clear_dbvalues` | `DB_PARTITIONED_CLASS` | locked unique row in P | P | `reuses_stubs_of(P)` false (root != P), always copy; fail-safe | 2 |
| `DB_NOT_PARTITIONED_CLASS` | the class itself | n/a | n/a | same class | unchanged by the PR | 2 |
| Slave applier (`xlocator_repl_force` -> `locator_update_force`) | n/a | prune verify | n/a | n/a | `pending == NULL`, no reuse on slave (see section 6) | 3 |
| Client-side/workspace flush, loaddb | n/a | n/a | n/a | n/a | no pending reuse | 2 |
| DDL redistribute (`do_redistribute_partitions_data`, execute_schema.c:6112; `locator_redistribute_partition_data`) | n/a | `heap_prepare_oos_record` | n/a | n/a | not via `locator_attribute_info_force`'s reuse path | 2 |

- The unsafe direction needs `attr_info class == destination` while the stubs name another class's file. That would need the row's actual class to differ from `attr_info->class_oid`, with the destination equal to `attr_info->class_oid`.
  - The destination of a move is always a partition (`partition_prune_update`).
  - Executor attr_info is the row's actual class.
  - ODKU's attr_info is the root, which is never a prune destination.
  - So the unsafe direction is unreachable on today's routes. This is the basis of C1.
- `heap_prepare_get_context` (heap_file.c:~7875) only fills `class_oid` when it is null (the "Output class_oid if necessary" block). It does not validate an in/out `class_oid` against attr_info's class.

## 6. HA findings

- Master logging:
  - Items are logged under the partition class (the `class_oid` that `locator_update_force` rewrites to `heap_get_class_oid (oid)` after pruning).
  - A same-partition reusing UPDATE yields `RVREPL_OOS_REUSE` markers (null LSA, replication.c:~630) in attribute order plus `RVREPL_DATA_UPDATE`.
  - The marker is only published when at least one column was reused in place (heap_oos.cpp:350-356).
  - A moved row therefore emits no marker, because every column ends with `reused=false`, so `values.size () == reused.size ()`. It emits `RVREPL_OOS_INSERT` items for the copied chains, under the destination class.
- Slave apply:
  - `xlocator_repl_force` (~9449) calls `locator_fixup_oos_oids_in_recdes` before the update. The fixup copies the stub from the slave's own previous version (`locator_copy_reused_oos_stub`).
  - `locator_update_force` then runs with `pending == NULL` (~9521), pruning verify against the partition class.
  - A marker for a row that would move on the slave cannot arise, because the master never emits a marker for a moved row. This is the property the PR test `PartitionReplicatesReusedColumnsAsMarkersAndMovedOnesAsInserts` (test_oos_update_reuse_server.cpp:1230) asserts on the master side.
- What is new for HA in this PR: partitioned classes now emit markers where before they always emitted `OOS_INSERT`. The slave marker path itself (pre-existing, CBRD-27230) is class-agnostic, but I found no unit test that applies a marker to a partition-class row on the slave (see C2).
- Readers of the changed fields:
  - Writer: `heap_file.c:16071`.
  - Readers: `heap_oos.cpp:305` (guard that reuse was planned), `heap_oos.cpp:311` (same-class decision). No other reader exists (`grep` for `reuses_stubs`, `set_reused_stubs_class` and `reuse_oos_stubs` shows only these plus the `locator_sr.c:10029/10162/10169` flag plumbing).
- DDL: `do_redistribute_partitions_data` (execute_schema.c:6112) issues `UPDATE /*+ NO_SUPPLEMENTAL_LOG */ [t] SET [key]=[key]`, and DDL row-level replication is suppressed (`execute_statement.c:3735-3752, 4600-4615`). Redistribution does not produce row markers on the slave, so it is not a new HA path.

## 7. Q1: reuse, then move, then reclaim

Setup: row R in P1, version v1 holds a stub s1 naming chain C (head OID in P1's OOS file, identity stamp sigma).

T1 = non-assigning UPDATE that keeps R in P1:
1. `qexec_execute_update` (query_executor.c:20454) -> `locator_attribute_info_force` with attr_info class P1. The reuse flag is set (`locator_sr.c:10162`) and the plan (heap_file.c:14497) keeps s1 for each unassigned OOS column (guard: `or_rep_id (old_recdes) == last_classrepr->id`). `set_reused_stubs_class (P1)` (heap_file.c:16071).
2. `locator_update_force`: `partition_prune_update` (7913) does not move the row. Finalize (7971): `reuses_stubs_of (P1)` is true (heap_oos.cpp:311), so no chain is inserted and a marker is published.
3. `heap_update_logical` (7982) with the MVCC flag: v1 goes to the log (prev_version_lsa), the heap holds v2 with the same s1. `heap_oos_log_update_drop` (heap_file.c:30548 / 31039) computes dropped = old refs minus new refs, which is empty (C is in both), and returns without logging an intent (heap_oos.cpp: early return on `dropped_refs.empty ()`). Nothing is scheduled for C.
4. Rollback of T1: the heap undo restores v1. T1 wrote no OOS log record (nothing inserted, no intent), so C is untouched.

T2 = UPDATE that moves R to P2 (key change):
5. `locator_update_force`: `partition_prune_update` returns `real_class_oid = P2` (7913), `heap_get_class_oid` gives P1 (7922), the two differ (7936), `lock_subclass (P2, IX_LOCK)` (7939), then `locator_move_record` (7952) runs `locator_insert_force` on P2 first (finalize at 6947).
6. `heap_oos_finalize_record (destination = P2)`: stub is non-memory, `reuses_stubs ()` true, `reuses_stubs_of (P2)` false, so `heap_oos_copy_reused_value` reads C through the stub (class-independent `oos_read`) and `heap_oos_insert_serialized_values (P2)` writes C' with `RVOOS_INSERT` undo logging (oos_file.cpp:3362). The stub is rewritten to C'. No marker is published.
7. `locator_delete_force_for_moving (P1, oid)` performs an MVCC delete (locator_sr.c:7340ff). The eager-reclaim guard at heap_file.c:30120 is `!is_mvcc_op`, which is false, so nothing eager happens. v2 stays physically in P1, delete-stamped, still referencing C. A delete never logs an update-drop intent.
8. After T2 commits and no snapshot can see v1 or v2, vacuum REMOVEs v2 (`vacuum_heap_record`, vacuum.c:2590-2780), logs a reclaim intent as a sysop postpone (`vacuum_heap_oos_log_reclaim_intent`, vacuum_oos.cpp:~150, `RVOOS_RECLAIM_POSTPONE`), and `oos_rv_reclaim_on_postpone` (oos_file.cpp:~4237) deletes C. C is reclaimed exactly once. C' stays, referenced by v3 in P2.

Answers to the sub-questions:
- Never while a visible version references it. v1's chain reference is protected because T2's MVCCID is greater than T1's MVCCID (T1's X lock is held to commit, so T2 locks R only after T1 commits). A snapshot that can read v1 was taken before T1's commit, so it holds vacuum's oldest-visible boundary at or below T1's MVCCID, which blocks REMOVE of v2 (delete MVCCID = T2's). Undo images are never a deletion source (comment at heap_oos.cpp ~1096), so v1's log record cannot trigger a second reclaim of C. Level 2-3.
- Rollback of the moving UPDATE (T2): undo reverses the MVCC delete (v2 live again), the P2 heap insert, and `RVOOS_INSERT` (C' reclaimed). No postpone was logged for C, so C stays live under v2. Level 2-3.
- Rollback of the reusing UPDATE (T1): see step 4. Whole-transaction rollback of T1+T2 in one transaction undoes T2 as above and then T1, leaving v1 referencing C. Statement or savepoint rollback of T2 alone behaves as above. Level 2-3.
- Crash recovery:
  - Before T2 commits: loser-transaction undo reclaims C' (logged `RVOOS_INSERT`) and restores v2 and v1 as above.
  - After T2 commits but before vacuum: the vacuum data restarts and the REMOVE runs once.
  - Crash mid-REMOVE sysop: the reclaim is a sysop postpone that reruns on restart, with identity-stamp checking making a repeat skip safely (ADR-0008; the `cubrid-verify-vacuum-slot-undo` TLA+ model covers this class of sequence). I did not run the model. Level 2 (code read, no execution).
- Same-transaction T1 then T2: v2 is never visible to others; T2's MVCC delete still goes through vacuum REMOVE (no eager reclaim because the op is MVCC). Same conclusion. Level 2.

## 8. Safety facts (invariant, evidence, file:line)

1. Reuse implies same OOS file: for every route in section 5, `attr_info->class_oid` is the class of the row that supplied `old_recdes`, or the root with the row in a partition (which mismatches and fails safe to copy). Level 3. `query_executor.c:39609`, `locator_sr.c:10046/10154/7922`, `heap_file.c:16071`.
2. A move never reuses: destination P2 differs from `attr_info` class P1, so every non-memory stub is copied (`heap_oos.cpp:311-318`). Level 3.
3. A moved row emits no reuse marker (`heap_oos.cpp:350-356`), so the slave never gets a marker that its own pruning would turn into a cross-class stub. Level 3 (also asserted by an existing PR test, level 4 on paper, not run by me).
4. A stub with no reuse plan is rejected, not trusted (`heap_oos.cpp:305`). Level 2.
5. Update-drop accounting is by reference set difference (`heap_oos_collect_dropped_refs`, heap_oos.cpp:~1024), so a reused chain is never reported as dropped by the reusing UPDATE, and a copied chain's old stub is dropped under the old row's version when vacuum reclaims it. Level 3.
6. MVCC-disabled classes and in-place updates do not set the flag (`locator_sr.c:10162`), so they keep the eager-reclaim path (`heap_file.c:30120`), where no sharing exists. Level 2.
7. `or_rep_id` guard in the plan (`heap_file.c:14497`): a record in an older representation takes the ordinary path. This covers schema changes after `ALTER ADD COLUMN`. Level 2.

## 9. Design trade-offs needing a human decision (not defects)

- D1. After a same-partition update, the stubs and chains are shared across versions, so a chain lives until vacuum has retired every version that references it. This is the existing CBRD-27230 trade-off, now extended to partitioned classes. It is intended and consistent with the PR title.
- D2. A cross-partition move copies the value (read from the source chain, write to the destination). That is the same cost as before the PR (the unassigned values were already re-read and rewritten), so it is not a regression. Whether to avoid the copy by moving the chain's ownership is a design question the PR does not attempt.

## 10. Candidate findings

### C1: P3, hardening (this PR, design robustness)
- Title: the same-class decision rests on an unasserted equality between two independently derived class OIDs.
- Locations: writer `heap_file.c:16071` (`attr_info->class_oid`); reader `heap_oos.cpp:311` (destination from `heap_get_class_oid` / `real_class_oid` at `locator_sr.c:7922/7952`).
- Description: all current routes keep the equality honest (section 5). Nothing asserts that the row supplying `old_recdes` belongs to `attr_info->class_oid`, and `heap_prepare_get_context` does not validate an in/out `class_oid` against attr_info (heap_file.c:~7875, fills only a null `class_oid`). A future caller that builds attr_info for class X but passes a row of class Y, and whose destination is X, would keep a stub naming Y's OOS file inside X.
- Suggested hardening (not required for correctness today): in `locator_attribute_info_force`, after fetching `old_recdes`, compare `heap_get_class_oid (oid)` with `class_oid` and set `reuse_oos_stubs` false (or `assert`) on mismatch; or derive `m_reused_stubs_class` from the row's own class rather than attr_info.
- Type: robustness suggestion, not an implementation bug. Evidence level 3. Confidence in "no live bug": high for current routes.

### C2: P3, test coverage (this PR)
Existing PR tests already cover: HASH/RANGE/LIST reuse (test_oos_update_reuse_server.cpp:1133-1143), in-partition key change (1150), move writes destination chains and old chain stays live (1172), vacuum reclaims only the dropped chain (1200), master markers vs inserts (1230), and non-partitioned rollback/snapshot cases (587-1016). Gaps I could identify:
- (a) Composite Q1 sequence: reuse UPDATE, then moving UPDATE, then vacuum. `PartitionMoveWritesChainsInTheDestination` (1172) starts from the setup row (no prior reuse), asserts `chain_live (old)` immediately after commit, and never waits for vacuum or checks C' survives.
- (b) Rollback of a moving UPDATE (C live, C' reclaimed).
- (c) Slave apply of a marker into a partition-class row via `xlocator_repl_force` with `LC_FLUSH_UPDATE_PRUNE_VERIFY`.
- (d) ODKU on a partitioned table with OOS columns (copy path, no marker, value correct).
- (e) UPDATE issued directly on a partition table (`DB_PARTITION_CLASS`).
- (f) A partitioned table after `ALTER ... ADD COLUMN` (the representation test at 1112 uses non-partitioned `t_reuse_repr`).
- (g) MERGE on a partitioned target.
Evidence level 3 (list read in full). Proposed probes are in section 12.

### C3: pre-existing assumption, slightly widened (attributed to this PR for exposure, but not introduced by it)
- Title: ODKU reads and now also plans stubs for a partition row using the root's representation layout.
- Locations: `qexec_execute_duplicate_key_update` (query_executor.c:~22222-22400, attr_info root), `heap_attrinfo_plan_reused_oos_stubs` (heap_file.c:14497, uses `value->last_attrepr->location` from attr_info's class), `heap_attrinfo_set_uninitialized` (reads by the root repr recached for the row's rep id).
- Reasoning: before the PR, ODKU already depended on "root repr N has the same layout as partition P's repr N" when it read uninitialized columns. The PR's plan adds a second consumer of the same layout (byte locations of stubs), guarded by `or_rep_id (old_recdes) == attr_info->last_classrepr->id`. By my reasoning the guard only passes when P's repr id equals root's latest id, which requires both to have taken the same number of alterations, hence the same cascaded layout (representation ids of a partition lag the root's by a constant, the alterations before the partition's creation). I could not confirm that `ALTER ... ADD COLUMN ... FIRST/AFTER` yields the same attribute order in root and partitions. If it did not, the failure would predate the PR for the non-OOS read path and would be widened, not introduced, here.
- Proposed severity: P3 if confirmed, otherwise a non-finding. Type: pre-existing assumption. Evidence level 1-2 (no repro). Probe is in section 12.

## 11. Rejected hypotheses

1. R-a: the reuse marker could be logged under the root class instead of the partition class. Rejected: items are logged under the class from `locator_update_force`'s rewritten `class_oid` (the partition). Level 2-3.
2. R-b: a moved row emits a marker naming the source partition's chain. Rejected: marker publication requires at least one in-place reuse, and a move reuses none (heap_oos.cpp:350-356). Level 3.
3. R-c: `m_reused_stubs_class == destination` with stubs naming another file via ODKU (root attr_info vs partition row). Rejected: root never equals the destination, so ODKU always copies. Level 2.
4. R-d: double reclaim of C (T1's update log record plus T2's vacuum REMOVE). Rejected: T1 logs no intent; undo images are never a deletion source; only the REMOVE of v2 reclaims C. Level 2-3.
5. R-e: C reclaimed while v1 is still visible. Rejected by the MVCCID ordering argument in section 7. Level 2-3.
6. R-f: `DB_PARTITION_CLASS` vs `DB_PARTITIONED_CLASS` mix-up changes which class's repr is used for restamp. `partition_find_partition_for_record` restamps the record to the destination partition's current repr (~4070-4210); layout equality across partitions is the existing assumption and is unrelated to OOS. Level 2.
7. R-g: sub-partitioning. A grep for "subpartition" in `partition.c`, `execute_schema.c`, `parse_tree.h` finds nothing, so I treat it as unsupported (level 2, not exhaustively verified).
8. R-h: DDL redistribution (`do_redistribute_partitions_data`) now reuses chains and breaks HA. Rejected: DDL row replication is suppressed and the path does not use the reuse flag. Level 2.

## 12. Unresolved questions and probes for a coordinator replay (not run by me)

All probes use `unit_tests/oos/test_oos_update_reuse_server.cpp` fixtures (`OosUpdateReuseSetupRow`, `update_row`, `update_partition_key`, `chain_live`, `wait_for_vacuum`, `close_log_block`, `latest_record`, `oos_column_of`).

1. Q1 composite (closes C2a). On `t_reuse_part_move`: `update_row (oid, &k, nullptr, nullptr, UPDATE_INPLACE_NONE, DB_PARTITIONED_CLASS)` (reuse), commit, record C; `update_partition_key (oid, 11)`, commit, `close_log_block`; `wait_for_vacuum ([&]{ return !chain_live (C_c1); }, 50)`.
   - Expected: it returns true, `chain_live (C')` is true for both columns in P2, the moved row reads `C1_VALUE`/`C2_VALUE`, and the source and destination OOS record counts match one chain per column.
   - Failing: a live C after vacuum (leak), a dead C' (premature reclaim), or an OOS stats mismatch.
2. Rollback of the moving UPDATE (C2b). Same setup, then `update_partition_key`, then `xtran_server_abort` instead of commit.
   - Expected: `chain_live (C)` true, `chain_live (C')` false after the abort, source row visible with the original values.
   - Failing: C' still live (leaked) or C dead.
3. Slave apply into a partition (C2c). Build the master items from `PartitionReplicatesReusedColumnsAsMarkersAndMovedOnesAsInserts`, then replay them through `xlocator_repl_force` with `LC_FLUSH_UPDATE_PRUNE_VERIFY` against the slave-side copy.
   - Expected: the slave stubs equal its previous version's stubs and the column values read correctly.
   - Failing: a `heap_oos_finalize_record` error from the `reuses_stubs ()` guard (`ER_GENERIC_ERROR`), or wrong values.
4. ODKU on a partitioned table with OOS columns (C2d). `INSERT ... ON DUPLICATE KEY UPDATE k = k + 1` on a row in a partition, compare master repl items and OOS stats.
   - Expected: the row stays in P, a new OOS chain per unassigned column (copy path), no `RVREPL_OOS_REUSE` item, values equal.
   - Failing: marker emitted, or value mismatch.
5. ODKU layout probe (C3). `ALTER TABLE t ADD COLUMN v VARCHAR(9000) FIRST`, `ALTER TABLE t ADD PARTITION ...`, insert rows, run ODKU, compare results on base (`64f49d2054`) and head (`10af6e1583`).
   - Expected: identical results on both.
   - Failing: a diff in column values on head only means the PR widened the exposure. A diff on both means the issue is pre-existing.
6. UPDATE directly on `t__p__p0` (C2e), expected same as the root UPDATE: reuse on a same-partition update. And MERGE on a partitioned target (C2g): reuse on update, copy on move.

Unresolved without a run: C3's FIRST/AFTER attribute order across root and partitions; whether the `locator_delete_force_for_moving` path takes the MVCC branch for every MVCC class (I read it as yes, `locator_sr.c:~7340`, level 2).

## 13. Coverage status

- Complete at the source level for scope items (1), (2) and (3) and for Q1.
- Partial for: slave apply of a partition marker (static only, no executed evidence), HASH/LIST/RANGE semantics (static, plus the PR's own tests read but not run), and representation-id differences after ALTER (guard reasoning only, no repro).
- No runtime evidence of any kind (level 4-5 absent by constraint).
- I reached no unreadable required file. The squashed git history prevented recovering the rationale for the original `DB_NOT_PARTITIONED_CLASS` gate.

## 14. Time spent

About 30 minutes of the 90-minute budget (the checkpoint at 60 minutes was not reached).