I found no defects in this PR within my scope (systems, storage and performance, recovery). Coverage is complete for the assigned invariants, but every result is from reading source only: I ran no build or database probes. I list the probes the coordinator should run at the end.

## Pinned identity
- Checkout `/home/vimkim/gh/cb/CBRD-28259-pr-8839`. `git rev-parse HEAD` = `1200a78d99c76a1b2e68048578357675b6b7d8cb` (matches head), and the tree is clean.
- base = merge base = `7bfcaf7c8c`. The patch matches `patch.diff`: 2 files, +7/−31.
- `gh-pr-info`: PR #8839, state OPEN, head branch `CBRD-28259`, base branch `develop`.
- Instruction sources read: `CUBRID.md`, the reviewer contract and `AGENTS.override.md`. There is no `AGENTS.user.md`. The root `AGENTS.md` (35 lines) was found but I did not read it.

## Paths inspected
- `src/loaddb/load_server_loader.cpp`: `init` (643–683), `destroy`, `finish_line` (883–961), `flush_records` (965–1063), `start_scancache`/`stop_scancache` (1388–1441), `start_attrinfo` (1444–1454), and the class installer BU locking (405–430).
- The same file at the base (`7bfcaf7c8c`) and before the OOS merge (`68a9c7766f^`).
- `src/transaction/locator_sr.c`: `locator_insert_force` (6836–7180), `locator_finalize_oos_record` (6770–6795), `locator_add_or_remove_index_internal` (10197–10510), `locator_multi_insert_force` (16766–16922).
- `src/query/partition.c`: `partition_find_root_class_oid` (3115), `partition_load_pruning_context` (3165–3275, cached), `partition_find_partition_for_record` (4070), `partition_prune_insert` (4208), `partition_load_uncached_pruning_context` (4321), `partition_check_record_for_partition` (4471–4575), `partition_is_global_index` (5146).
- `src/storage/heap_oos.cpp`: `heap_oos_finalize_record` (189).
- `src/storage/heap_file.c`: `heap_scancache_start_modify` (6890), `heap_scancache_reset_modify` (6986), bulk logging (27010), `heap_alloc_new_page` (30117), `heap_log_postpone_heap_append_pages` (30993).
- `src/storage/btree.c`: unique-stats update in `btree_fix_root_for_insert` (33122–33175), the unique check (34611–34670), undo-time stats updates (40228–41569).
- `src/loaddb/load_session.cpp:78–85` (the batch lifecycle) and `load_grammar.yy:215–216`.

## Invariants checked
1. Each row goes only into the heap and the indexes of the partition named in the load file.
2. Each row in a batch for a partition has passed the membership check before it is queued.
3. Unique statistics, including those of global (shared) unique and primary-key indexes, end up correct after commit, abort and the filtered per-row path.
4. Out-of-row (OOS) values go to the OOS file of the partition being loaded, and are undone on failure.
5. A multi-row insert into a partition rolls back cleanly, and recovers the same way as for a non-partitioned class.
6. `m_scancache` describes exactly the class being loaded; nothing still uses `m_pruning_type`; error handling in `start_attrinfo` stays correct.

## Safety facts
Evidence levels follow the contract (2 = pinned source; 3 = complete source-path argument).

**S1. The insert target is fixed to the loaded class (level 3).**
- `start_scancache` takes the class OID from `m_class_entry`, gets its heap file ID with `heap_get_class_hfid`, and passes both to `heap_scancache_start_modify` (`load_server_loader.cpp:1393,1399`). `heap_scancache_reset_modify` stores them in `node.class_oid` and `node.hfid` (`heap_file.c:7004–7011`).
- Both flush paths pass those fields with `DB_NOT_PARTITIONED_CLASS` (`load_server_loader.cpp:970,1013,1045`).
- With that type, `locator_insert_force` skips the pruning block (`locator_sr.c:6878`), so the real class and heap stay equal to the inputs (6869–6870). They feed:
  - OOS finalization (6942),
  - the heap insert (6967),
  - index maintenance (7102).
- `locator_multi_insert_force` passes the same class and heap file to every inner insert, to `heap_alloc_new_page`, and to the postponed page append (`locator_sr.c:16802, 16815, 16834, 16841, 16900, 16919`).
- No path can choose a different heap.

**S2. Every queued row was checked first (level 3).**
- Rows enter `m_recdes_collected` only at `finish_line:939`. The other changes to the queue are clears (691, 1039, 1060).
- `finish_line` routes rows by the result of `init`:
  - **Partitioned class** (`DB_PARTITIONED_CLASS`): every row is rejected with error -1395 (903–909).
  - **Partition** (`DB_PARTITION_CLASS`): every row must pass `partition_check_record_for_partition` (910–921).
  - **If loading the pruning context fails:** the session fails before the scan cache starts, so `finish_line` returns at once (664–671, 885).
- Classifying a real partition as not partitioned would need a missing or multiple superclass, or a superclass with no partitions (`partition.c:4363–4384`). If the superclass is partitioned but its partitions do not include this class, the load fails with error -890 (4396–4401).
- Inheriting from a partitioned table is forbidden (`ER_INHERIT_FROM_PARTITION_TABLE`, -1174). A partitioned child would be treated as `DB_PARTITIONED_CLASS` (4349–4355) and rejected. Every case fails closed.

**S3. Index maintenance does not depend on pruning (level 3).**
- `locator_add_or_remove_index_internal` takes the index list from the partition's own class representation, via `heap_attrinfo_start_with_index` on `class_oid` (`locator_sr.c:10260`).
- Global indexes (every primary key, plus any unique index that does not contain the partition key, per `partition.c:5188–5206`) appear in each partition's representation with a shared index ID. `btree_insert` stores the partition's class OID in the leaf record when it differs from the top class (`btree.c:2918–2962`).
- The base per-row path also called this function with the real class equal to the partition (`locator_sr.c:7102`). Index placement is therefore identical in base, head and the pre-OOS code.

**S4. Unique statistics are attributed correctly (level 3).**
- `heap_scancache_start_modify(MULTI_ROW_INSERT)` creates `m_index_stats` keyed by the partition representation's index IDs (`heap_file.c:6917–6936`).
- `btree_insert` adds to that structure for multi-row operations (`btree.c:33152–33162`).
- `stop_scancache` passes each entry to `logtb_tran_update_unique_stats` (`load_server_loader.cpp:1417–1435`). This runs from `destroy`, which follows `flush_records` (`load_grammar.yy:215–216`, `load_session.cpp:85`).
- The key is the same index ID that the base's per-row single-row inserts updated directly (`btree.c:33169`). For a global index, all partitions report into the one shared ID, which is correct.
- The base comment saying "stats discarded with the pruning context" described the partition scan cache that the base created per row. The PR removes that scan cache, and with it the reason for single-row inserts.
- During abort, the undo of a B-tree insert updates the transaction's statistics directly (`btree.c:40228–41569`). It therefore cancels the increment that `m_index_stats` still carries, which `stop_scancache` adds later. This works the same as for non-partitioned classes.
- Uniqueness is still checked at insert time for `MULTI_ROW_INSERT`: only multi-row updates are exempt (`btree.c:32916, 34656`).

**S5. OOS placement is unchanged (level 3).**
- On both paths, OOS finalization uses the partition's class OID (`locator_sr.c:6942`; `16802`).
- In the base per-row path, the real class was the pruned partition, which `partition_prune_insert:4294–4301` forces to equal the selected partition, which is this class. So the OOS file was also the partition's in the base.
- `heap_oos_finalize_record` reads the record's representation from the destination class (`heap_oos.cpp:217`). The record was prepared with `m_attrinfo` started on the partition (1446), so the representation IDs match.
- On failure, it calls `heap_oos_begin_insert_publication` and `pending->finish(false)` (`heap_oos.cpp:318–322`). `flush_records` also resets the publication before `log_sysop_abort` (1020, 1051).

**S6. Rollback and recovery match the non-partitioned path (level 3).**
- A batch runs inside one system operation (1044–1062):
  - It writes the OOS chains of all rows first (`locator_sr.c:16798–16808`), with ordinary logging.
  - It fills new pages that are marked not-in-heap (`heap_file.c:30130`). Records on them use bulk logging, which skips per-record logging (`heap_file.c:27010`), followed by `pgbuf_log_redo_new_page` (`locator_sr.c:16867`).
  - Index inserts are logged as usual.
  - It logs postponed RVHF_APPEND_PAGES_TO_HEAP / RVHF_MARK_PAGES_IN_HEAP entries carrying the partition's heap file and class OID (`heap_file.c:31031–31032`).
- **Abort** (`log_sysop_abort`, or abort of the whole transaction after `attach_to_outer`): this undoes the OOS inserts, the index inserts and the page allocation. The postponed append never runs, so the new pages never join the partition's heap.
- **Crash before commit:** the redo-only page images are rolled back by the undo of the file allocation, and the postponed entries are ignored because the transaction never committed.
- **Crash after commit:** restart re-runs the postponed append for the logged heap file and class.
- Nothing here depends on whether the class is a partition, and the pre-OOS code ran the same path. The `assert (pruning_type == DB_NOT_PARTITIONED_CLASS && HA_DISABLED ())` at `locator_sr.c:16792` holds.

**S7. Locks are unchanged (level 2).**
- `init` asserts a BU lock on the partition (`load_server_loader.cpp:682`). Both paths derive `has_BU_lock` from the partition's OID (974; `locator_sr.c:16777`), as the base did.
- The base's pruning branch only re-checked BU on the real class (`locator_sr.c:6893–6894`), which for a partition is the same class.

**S8. No stale code remains (level 2).**
- Grep finds no remaining `m_pruning_type` in `src/loaddb`. The only use of `pruning_type` in `load_sa_loader.cpp:4892` is the unrelated standalone (SA mode) loader.
- `start_attrinfo` keeps its single error path (1446–1453). The removed `partition_find_root_class_oid` failure branch has no replacement and needs none, because `init` already loads the classification and handles its errors (664–671).
- Passing `&m_scancache.node.hfid` and `&m_scancache.node.class_oid` as in/out arguments is safe: `locator_insert_force` writes back the real class and heap (7176–7179), which equal the inputs without pruning. The multi-row path relied on this before the OOS merge.

## Shared challenge question (answered independently)
**Can a row reach another heap or index?** No. Both paths go to `m_scancache`'s heap file and class with pruning disabled (S1). Indexes come from the partition's representation, and global indexes are shared by design (S3).

**Can a row be inserted without a membership check?** No. Each value returned by `partition_load_uncached_pruning_context` is handled:

| Result | Handling |
|---|---|
| `DB_PARTITION_CLASS` | Every row is checked (`finish_line:910–921`). |
| `DB_PARTITIONED_CLASS` | Every row is rejected with -1395. |
| `DB_NOT_PARTITIONED_CLASS` | Only for a class that is neither a partitioned class nor a partition (`partition.c:4363–4384`). |
| Error | The session fails and the scan cache never starts. |

**By partition type:**
- **Range and list:** checked against the selected partition's own definition, which cannot change while the BU lock is held. If the definitions disagree, the load fails with -890 (`partition.c:4498–4553`).
- **Hash:** checked against the whole definition. A partition count that differs from the hash size, which means an ADD or COALESCE is in progress, fails the batch at `init` (4416–4440).
- **Subpartitions:** CUBRID has none. A partition that was itself partitioned would be rejected as a partitioned class.
- **A class with `has_partition_info` that is neither root nor leaf:** handled by the table above and fails closed.

**Partition definition changing during the load:** the private context is loaded per batch while the BU lock is held, and every row is checked against it (design from CBRD-27441, `partition.c:4302–4320`).

The base's extra per-row `partition_prune_insert` added no protection. Its range and list lookup could not disagree with the selected partition without also failing the check above. It also read, and could populate, the shared partition cache through `partition_load_pruning_context` (`partition.c:3199, 3255`) without holding a lock on the partitioned class. The comment on the uncached loader (4307–4312) says this must be avoided. Removing that call reduces risk.

**Unique statistics and global indexes:** consistent; see S4.

## Candidate findings
None at P0, P1 or P2.

**CF-1 (proposed P3, outside the diff, level 2): stale comment and unnecessary lock fan-out in the class installer.**
- `load_server_loader.cpp:405–429` takes a BU lock on every partition when the load file names the partitioned class itself. The comment says this happens "before any worker routes a row to a child heap".
- No row is routed: rows for the partitioned class are rejected at `finish_line:903–909`. The base already rejected them; this PR removes the last routing code.
- **Impact:** loading the partitioned class blocks DML on all of its partitions for the rest of the transaction, even though every row is rejected.
- **Suggested fix:** decide whether this hunk from the OOS merge should go too. If it stays, correct the comment. Not a correctness defect, and not introduced by this PR.

## Cleared risks and rejected hypotheses
- **H1: "The OOS merge needed pruning to place OOS values in the right file."** Rejected. The base's real class always equalled the partition (S5).
- **H2: "Multi-row statistics for a partition are lost or attributed to the root."** Rejected (S4). The base's reason for single-row inserts applied only to the per-row partition scan cache, which this PR removes.
- **H3: "Bulk page logging or the postponed append breaks recovery for partitions."** Rejected at source level (S6). The code is shared with non-partitioned classes and the pre-OOS code. No restart probe has been run.
- **H4: "Indexes with function or filter predicates behave differently."** Rejected. Function predicates are NULL in every variant, and the base's `locator_get_partition_scancache` call also had no function index (`locator_sr.c:6912–6915`).
- **H5: "The flush can land in a different partition than the one checked."** Rejected. The check runs in `finish_line`, the insert in `flush_records`, both in the same batch under the same BU lock, and the target never comes from pruning.
- **Performance (from the code, not measured):** each row on the base path loaded the cached pruning context, started a partition scan cache (with its class-representation lookup) and freed both. Inserts were then logged per record. Head batches pages and keeps statistics in one structure. I expect an improvement but made no measurement.

## Unresolved, outside this PR
- **U1 (level 2, generic, not partition-specific):** `btree_fix_root_for_insert` adds to the unique statistics before the leaf-level unique check (`btree.c:33122–33175` vs 34656). When `-670` is filtered in the error control file and a row hits a duplicate, the statistics may be counted too high. The base and pre-OOS code have the same behavior, so this PR does not introduce it.
  - Cheapest check: run probe R3 and compare `COUNT(*)` answered from statistics with a full-scan count.
- **U2:** `has_errors_filtered_for_insert` only looks for `-670`, not `-886` (`ER_UNIQUE_VIOLATION_WITHKEY`, used when `unique_error_key_value` is on). This predates the PR.

## Requested coordinator runtime probes (debug build, HA off)
Setup, with names adjusted if `UNIQUE(k)` without the partition key is rejected:
```sql
CREATE TABLE t (id INT PRIMARY KEY, k INT UNIQUE, v VARCHAR) PARTITION BY RANGE (id)
  (PARTITION p0 VALUES LESS THAN (1000), PARTITION p1 VALUES LESS THAN MAXVALUE);
```
Use OOS-sized `v` values: about 12–16 KB each, or whatever per-column STORAGE option forces OOS.

- **R1, multi-row path.** Load a file with `%class t__p__p0 (id k v)` and ids 0–999 using `cubrid loaddb -C -u dba -d r1.obj <db>`.
  - Expect 1000 rows in `t__p__p0`, 0 in `t__p__p1`, and 1000 from `SELECT COUNT(*) FROM t`. `COUNT(*)` from statistics should equal a full-scan count such as `SELECT COUNT(*) FROM t WHERE v IS NOT NULL`. `cubrid checkdb -S <db>` should be clean, with no assertion in `locator_multi_insert_force` or the B-tree code.
  - Inserting an existing `id` through `t` should fail with -670 or -886.
  - Repeat on the base for comparison; the speedup on head is optional evidence.
- **R2, abort.** Same as R1, with a duplicate id in the last batch and no error filter.
  - Expect the session to fail and the batch to roll back. `checkdb` should be clean, with no live OOS chains left behind (OOS heap diagnostic or checkdb's OOS check), and statistics should still match the full-scan count.
- **R3, filtered per-row path.** Same as R2 with an error control file containing `-670`.
  - Expect the duplicates to be skipped, other rows loaded, statistics equal to the full-scan count (this covers U1), and `checkdb` clean.
- **R4, membership.** Put `id=5000` into the `t__p__p0` load.
  - Expect -1109 and the session to fail. With `-1109` filtered, the row is dropped and no row appears in `p1`.
- **R5, hash and list.** Repeat R1 and R4 for `PARTITION BY HASH(id) PARTITIONS 4` and for a list partition.
- **R6, crash.** Run gdb on the server with a breakpoint after `log_sysop_attach_to_outer` in `flush_records`, then `kill -9`.
  - Expect the partition to be empty after restart and `checkdb` clean.
  - Repeat with the breakpoint inside the RVHF_APPEND_PAGES_TO_HEAP postpone after commit: the rows should be present after restart.

## Coverage and budget
- **Coverage:** complete for the assigned invariants, at levels 2–3 only. Execution evidence (levels 4–5) is missing for every safety fact; R1–R6 would supply it.
- **Budget:** about 40 tool calls, within the target.
