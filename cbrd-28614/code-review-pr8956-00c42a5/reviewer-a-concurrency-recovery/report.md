## Delta review, round 2: PR #8956 (CBRD-28614), head 00c42a5eca

I found no defects in the delta. Round-1 suggestions S1 (the assert), S2 (the ODKU comments) and part of S3 (tests for vacuum after reuse and move, and for rollback of a move after reuse) are addressed. S3's ODKU-with-OOS and HA-replica tests were not added. I accept that as non-blocking and do not raise it again.

### Scope & revision checked
- Checkout `/home/vimkim/gh/cb/CBRD-28614-pr-8956`, HEAD `00c42a5ecab3772fd4c895dc7b6ebebe25507d27`, clean tree. Delta is `10af6e1583..00c42a5eca` (`delta.patch`, 219 lines).
- The delta adds one debug assert in `locator_update_force`, rewords four comments, adds two tests, two setup tables and three gtest filter edits.
- Read only. I did not build, run anything or spawn agents. I read the round-1 reports only after forming my own view.

### Answers to Q-A2

**(1) Can the assert fire on a legitimate route? No.** Evidence level 3 (source traced) for every route below.

The assert is `assert (pending == nullptr || !pending->reuses_stubs_of (real_class_oid))` at `locator_sr.c:7953`.
- **Where the recorded class comes from.** Only `heap_file.c:16072` sets it, to `attr_info->class_oid`. That code runs only when `reuse_oos_stubs` is true. The only source of true is `locator_sr.c:10167` in `locator_attribute_info_force`. Every other `locator_update_force` caller passes `pending == NULL`, so the assert holds trivially for them:
  - `locator_sr.c:8874`, the replica / repl-force path.
  - `locator_sr.c:9523` and `:9772`, copyarea and workspace flush through `locator_force`. This includes client-side DDL redistribution.
- **Executor UPDATE and MERGE on the root.**
  - `attr_info` is started with the scanned tuple's class OID (`query_executor.c:20109`, `:20144`). `qexec_upddel_setup_current_class` maps that OID to a real partition (`:39633-39640`).
  - A row moved by another transaction is deleted at its old OID, so reevaluation fails before the force.
  - So recorded class = the row's class. A move requires `real_class_oid != row class`, so `real_class_oid != recorded` and the assert holds.
- **UPDATE issued directly on a partition (`DB_PARTITION_CLASS`).** `partition_prune_update` raises `ER_INVALID_DATA_FOR_PARTITION` when the pruned class is not the selected partition (`partition.c:4685-4692`). No move happens.
- **ODKU on a partitioned table.**
  - `qexec_execute_duplicate_key_update` asserts `attr_info->class_oid == pcontext->root_oid` (`query_executor.c:22270`). The recorded class is therefore the root.
  - `real_class_oid` is always a partition and never the root, so the assert cannot fire.
  - The unique-btid pruning comment (`locator_sr.c:7920`) is about this case. `class_oid` comes in as the root, and `heap_get_class_oid` corrects it to the row's real partition. `attr_info`, and so the recorded class, stays the root.
- **ODKU inserted directly into a partition.** A duplicate found in another partition is rejected (`query_executor.c:22149-22156`). An assignment that would move the row fails in `partition_prune_update`, as in the direct-partition UPDATE case.
- **Increment (`INCR`).** `attr_info` is started with `crt_incr_info.m_class_oid`, which the select-phase lookup resolves (`query_executor.c:24948`, `:24671`). That class is the row's class, or at worst the root. Neither can equal a move destination that differs from the row's class.
- **FK SET NULL / CASCADE and domain upgrade.**
  - FK SET NULL / CASCADE (`locator_sr.c:6313`, `:6701`) passes `DB_NOT_PARTITIONED_CLASS`, so the branch that contains the assert never runs.
  - Domain upgrade (`heap_file.c:25554`, `compactdb_sr.c:266`) uses `UPDATE_INPLACE_OLD_MVCCID`, so reuse is never enabled.

**(2) Is it the right condition? Yes, it is exactly the hazard.** Evidence level 3.
- **When finalization keeps a stub.** `heap_oos_finalize_record` keeps a disk stub only when `reuses_stubs_of (*destination)` is true (`heap_oos.cpp:311`). Otherwise it copies the value.
- **The destination in a move.** `locator_move_record` calls `locator_insert_force` (`locator_sr.c:7303`, `:7321`). That function finalizes with `real_class_oid` (`:6947`). Re-pruning a partition OID returns the same partition, and the path without a pcontext passes `DB_NOT_PARTITIONED_CLASS` and keeps it as is. So the destination is the update path's `real_class_oid`.
- **Why that is the whole hazard.** The stubs name chains in the OOS file of the row's class. A move implies the destination differs from the row's class. Keeping a stub is therefore wrong exactly when `recorded == destination`, which is what the assert tests.
- **The non-move path is safe without an assert.**
  - With partitioning, the destination is `class_oid` after `heap_get_class_oid` (`:7975`), which is the row's class. If the recorded class equals it, keeping the stub is correct. If not (the ODKU root case), the value is copied, which is also correct.
  - Without partitioning, destination = recorded = the class of `attr_info`. Every reusing caller of that kind updates the row's own class.

**(3) Does `partition_prune_update` change `pending` before the assert? No.** Evidence level 3.
- It takes `const heap_pending_record *` (`partition.c:4599`). It passes it only to `partition_find_partition_for_record` (`:4679`), which calls `heap_attrinfo_read_dbvalues (..., pending)` (`:4103`). That is a read through a const pointer.
- The recorded class lives only in `pending`, so nothing between the prune and the assert can change it.

**(4) Is there a reachable hazard in release builds? No.** Evidence level 3.
- Per (1), no route reaches the condition, so compiling the assert out leaves nothing reachable.
- If a future caller did reach it, a partition row would hold a stub naming a chain in another partition's OOS file. Vacuum or a drop of the source file could then strand that stub. The debug assert is the right tripwire for that.

### Test review (5)
- **Both new tests exercise the copy path after reuse.**
  - The first `update_row (k, DB_PARTITIONED_CLASS)` runs on the opened p0, with `attr_info` of p0. The row id stays 1, so the row stays in p0 and the update reuses the stubs. `VacuumReclaimsTheSource...` asserts this directly with stub equality.
  - `update_partition_key (oid, 11)` moves the row to p1 (LIST p1 is `IN (11,12,13)`, `setup_update_reuse_tables.sh:42`). The recorded class is p0 and the destination is p1, which takes the copy branch.
  - The tests confirm the move's new OID by `OID_EQ (&moved, &oid)`. This works because `locator_move_record` writes the new OID back (`locator_sr.c:7342`).
- **`VacuumReclaimsTheSourceChainsOfARowThatReusedThemAndMoved` checks the right things.**
  - `move_block` is captured before the commit. `close_log_block` advances the log past `move_block+1` and commits, so the update-1 and move blocks are both eligible for vacuum.
  - `oos_stats ().num_recs == 0` is checked while `class_oid` is still p0, which is the source OOS file. `num_recs == 2` is checked after reopening p1.
  - The 6000-byte values make each chain one OOS record, consistent with the existing `PartitionMove...` test's `num_recs == 2`. A reclaimed chain therefore does not leave a partial tail behind, and the count cannot lag.
  - `k == "1"` is correct because the first update set it.
- **`RollbackOfAMoveAfterReuseKeepsTheSourceChains` checks the right things.**
  - `find_setup_row` on p1 scans with the active transaction's snapshot, so it sees the row it just inserted.
  - After the abort, the destination copies are gone and p1's `num_recs` is 0 (`class_oid` is p1 at that point).
  - The row is restored in p0 at its original OID, and the source chains survive a 3 s vacuum window. This follows the existing `TransactionRollbackKeepsTheChains` pattern.
- **Flakiness.** The 50 s wait returns as soon as its predicate holds. The 3 s negative wait always runs to its end. Both ctests stay inside their existing 60 s `TIMEOUT`, the same budget the existing reclaim tests already rely on.
- **gtest filters (`CMakeLists.txt:487-520`).**
  - In the write filter, both new names sit after the first `-`, so gtest treats them as negative. They are excluded from the write test as intended. This matters: running them there too would consume the setup row, and they would fail on a second run.
  - The reclaim filter lists `VacuumReclaimsTheSource...` as positive. The rollback filter lists `RollbackOfAMove...` as positive.
  - Each new test runs exactly once, and no existing test is dropped. Each test uses its own table (`t_reuse_part_move_vacuum`, `t_reuse_part_move_abort`), so ctest order does not matter.

### Comments (6)
All four comment edits are accurate:
- `locator_sr.c:7951-7952`, the assert rationale.
- `locator_sr.c:10163-10166`, "keeps it only when the row goes to attr_info's class".
- `heap_oos.cpp:316-318` and `heap_file.c:16066-16068`. Both name the root as what ODKU on a partitioned table records, which matches `query_executor.c:22270`.
- `heap_pending_record.hpp:77-79` says "ODKU on a partitioned table records the root". That is true for ODKU through the root (`DB_PARTITIONED_CLASS`). ODKU inserted directly into a partition records that partition and keeps the stub correctly, because the row cannot leave it. The comment is slightly broader than the code, but nothing is wrong. No action needed.

### Regressions (7)
None found.
- The assert has no side effects: `reuses_stubs_of` is `const` and uses `OID_EQ`.
- No logic outside the tests changed.
- The new setup tables do not clash with existing names.
- Round-1 invariants are unchanged: copy on a foreign destination, reuse only on MVCC updates, and the `ER_GENERIC_ERROR` when a disk stub appears without `reuses_stubs ()`.

### Candidate findings
None.

### Non-blocking suggestions
- **N1.** `RollbackOfAMoveAfterReuseKeepsTheSourceChains` never checks that the first, uncommitted update actually reused the stubs. If the plan silently fell back to writing new chains, the test would still pass while only testing a plain move rollback. Adding `ASSERT_EQ (oos_column_of (latest_record (oid), attr_c1).stub, old_c1.stub)` (and the same for c2) before `update_partition_key`, as the vacuum test does, would close that gap.
- **N2 (optional).** `EXPECT_EQ (latest_record (restored), original)` compares the whole record, header included. That is stricter than the stub and value checks, but it matches the existing `TransactionRollbackKeepsTheChains`. Keep it unless it ever flakes (see U1).

### Unverified risks
- **U1, low.** The rollback test captures `original` from the row the setup script inserted with standalone csql. If vacuum had not yet processed the setup insert, it could clear the insert MVCCID in the restored header between the abort and `latest_record`, and the byte compare would fail. The earlier tests in the same ctest run vacuum, so this is unlikely. Decisive check: run `ctest -R test_oos_update_reuse_rollback --repeat until-fail:20`. Alternatively, confirm that `original`'s MVCC flags carry no insert ID when it is captured.
- **U2, low.** `VacuumReclaimsTheSource...` calls `close_log_block` while p0 is open, so the filler heap is created with p0's OID. `TearDown` then calls `xheap_destroy (filler, &class_oid)` with p1's OID. The only effect I traced is `heap_delete_hfid_from_cache (p1)` (`vacuum.c:6822`), which just evicts a cache entry that reloads on demand. I see no correctness impact. It is visible only if the coordinator watches the HFID cache.

### Paths checked
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/transaction/locator_sr.c` (6313, 6701, 6900-6950, 7275-7342, 7840-7980, 8580-8610, 8874, 9523, 9772, 10018-10210)
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/query/partition.c` (4071-4103, 4577-4700, 4939-4990, 5345-5403)
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/query/query_executor.c` (20100-20150, 21860-21910, 22040-22360, 24617-24690, 24940-24960, 25090-25100, 39609-39720)
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/storage/heap_file.c` (6163, 16040-16090, 25540-25560, 32312)
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/storage/heap_oos.cpp` (200-335)
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/storage/heap_pending_record.hpp`
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/query/vacuum.c` (6506-6830)
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/unit_tests/oos/test_oos_update_reuse_server.cpp` (75-445, 730-765, 1024-1290)
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/unit_tests/oos/CMakeLists.txt` (470-525)
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/unit_tests/oos/scripts/setup_update_reuse_tables.sh`
- `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8956-00c42a5eca-a2/delta.patch`
- Round-1 reports under `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8956-10af6e1583-a1/` (read last)
