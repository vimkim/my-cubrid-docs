# Round 2 delta review of PR #8956 (head 00c42a5eca)

## Scope & revision checked

- **Checkout:** `/home/vimkim/gh/cb/CBRD-28614-pr-8956`, HEAD `00c42a5ecab3772fd4c895dc7b6ebebe25507d27`, clean.
- **`gh-pr-info`:** PR #8956, head `CBRD-28614`, base `develop`, open.
- **Delta (`10af6e1583..00c42a5eca`):**
  - One new debug `assert`, at `src/transaction/locator_sr.c:7953`.
  - Four comment edits: `heap_file.c`, `heap_oos.cpp`, `heap_pending_record.hpp`, and `locator_sr.c` near line 10160.
  - Two new tests, two new setup tables and the matching gtest filter edits.
- **No behaviour change:** there is no production-code change in release builds.
- **Not done:** I ran nothing (no build, test, server or gdb). "Evidence 3" below means traced in source. Nothing reaches level 4.
- **Round-1 report:** I read it only after forming my view of the delta.

## Answers to Q-A2

### (1) Can `assert (pending == nullptr || !pending->reuses_stubs_of (real_class_oid))` fire on a legitimate route? No. Evidence 3.

**How the recorded class is set.** The recorded class (`m_reused_stubs_class`) is set in exactly one place, `heap_file.c:16072`, to `attr_info->class_oid`. `locator_attribute_info_force` copies the same value into its local `class_oid` (`locator_sr.c:10050`).

**Routes where `pending` is null, so the assert short-circuits.** `locator_update_force` has four callers. Three pass no `pending`:
- `locator_sr.c:8874` passes `... true, NULL, true`, so `pending` is NULL.
- `locator_sr.c:9523` and `locator_sr.c:9772` take the default `nullptr` (`9772` also passes NULL explicitly).

These three cover workspace/copyarea flush through `locator_force`, HA replica apply and the other `LC_FLUSH_UPDATE_PRUNE` flows. DDL redistribution never reaches `locator_update_force`. It calls `locator_insert_force` with a `heap_prepare_oos_record` result (`locator_sr.c:15540-15563`), which sets no recorded class.

**Routes where `pending` is non-null.** Only `locator_sr.c:10205` (`locator_attribute_info_force`) passes one. The assert sits inside `if (pruning_type != DB_NOT_PARTITIONED_CLASS)` and inside `if (!OID_EQ (class_oid, &real_class_oid))`. Callers that pass `DB_NOT_PARTITIONED_CLASS` never reach it: compactdb, the heap representation upgrade, FK SET NULL, dblink and the INSERT paths.

| Route | Recorded class A | Destination D (`real_class_oid`) | Assert evaluates |
|---|---|---|---|
| Executor UPDATE on the root, or on a partition row | The class of the scanned row (the `class_oid` value from the val_list, `query_executor.c:20144`) | The pruned partition | true; a move needs D != row class, so D != A |
| MERGE | Same as UPDATE: `qexec_execute_merge` calls `qexec_execute_update` and `qexec_execute_insert` (`query_executor.c` around 39770) | Same | Same |
| ODKU on a partitioned table | The root R (`query_executor.c:22270` asserts `attr_info->class_oid == pcontext->root_oid`) | A partition | true; R is never a destination |
| UPDATE through unique-btid pruning (the `heap_get_class_oid` comment above `locator_sr.c:7922`) | At worst R, when `qexec_upddel_setup_current_class` takes the "root class" branch (`query_executor.c:39620`) | A partition | true |
| Direct UPDATE of a partition (`DB_PARTITION_CLASS`) | The partition | If D differs from the selected partition, `partition_prune_update` returns `ER_INVALID_DATA_FOR_PARTITION` before the assert (`partition.c` around 4690) | not reached |

The only way to fire the assert is A == D together with S != D (S being the row's real class after `heap_get_class_oid`). That means `attr_info` was started for the destination partition while the row lives in another one. No caller does this.

### (2) Is it the right condition? Yes, it is exact. Evidence 3.

**Where stubs are kept.** `heap_oos.cpp:311` keeps a stub iff `reuses_stubs_of (*destination)`.

**Which file the chains are in.** The chains always live in the source row class's OOS file, S.

**The hazard.** A kept stub is wrong iff A == D and D != S.

**Move path.** D != S by definition, so the hazard reduces to A == D, which is exactly what the assert tests. It sits after pruning and the `lock_subclass`, with no side effects.

**Non-move path.** D equals S, because `class_oid` was refreshed by `heap_get_class_oid` at `locator_sr.c:7922` and is the destination passed to `locator_finalize_oos_record`. A stub is kept only if A == S == D, which is correct. If A != S, the value is copied, which is safe. So the non-move path is safe by construction and needs no assert.

**Non-partitioned classes.** They have D == A, and the old record is read under that class.

**Re-pruning in the move.** `locator_move_record` re-prunes inside `locator_insert_force` (`locator_sr.c:6890`), but the destination is the same D, so the check holds.

**Alternative assert.** Round-1 S1 suggested asserting that the row supplying `old_recdes` belongs to A. That is not assertable, because ODKU and root-pruned UPDATE legitimately have A = R != S. The delta's choice is the correct invariant.

### (3) Does `partition_prune_update` alter `pending` or the recorded class before the assert? No. Evidence 3.

- It takes `const heap_pending_record *` (`partition.c:4599`).
- It forwards `pending` only to `partition_find_partition_for_record` (`partition.c:4679`), which uses it to resolve memory-kind OOS refs in `heap_attrinfo_read_dbvalues` (`partition.c:4103`).
- `heap_pending_record` has no `mutable` members and no `const_cast`.
- The recorded class is written only at `heap_file.c:16072`, during record preparation. That runs before `locator_update_force` and before pruning.

### (4) Does compiling the assert out in release builds leave a reachable hazard? None today. Evidence 3.

Hitting it needs A == D with a move, which no route in (1) produces. The remaining risk is a future caller that starts `attr_info` for a class other than the row's class. For that, the debug assert is the right guard. There is no release-build exposure in current code.

## Test review (5)

### Filters

**gtest and CMake syntax (`unit_tests/oos/CMakeLists.txt:487-520`).** The two new test names appear after the first `-` in the write filter. gtest treats every pattern after the first `-` as negative, so `OosUpdateReuseSetupRow.*` still matches all other SetupRow tests. The negatives remove these three:
- `...VacuumReclaimsOnlyTheChainAPartitionRowDrops`
- `...VacuumReclaimsTheSourceChainsOfARowThatReusedThemAndMoved`
- `...RollbackOfAMoveAfterReuseKeepsTheSourceChains`

The negative group ends without a trailing colon, so the syntax is right.

**Coverage.** I checked all 15 `OosUpdateReuse.*` tests and all 10 `OosUpdateReuseSetupRow.*` tests (`unit_tests/oos/test_oos_update_reuse_server.cpp`). Each runs in exactly one ctest. Nothing previously run is dropped.
- The vacuum test runs only in `test_oos_update_reuse_reclaim`.
- The rollback test runs only in `test_oos_update_reuse_rollback`.
- Neither runs in `test_oos_update_reuse_write`.

### Table independence

`t_reuse_part_move_vacuum` and `t_reuse_part_move_abort` are referenced only by their own test and by the setup script. The script syntax is valid and the row is `id=1`, which goes to p0 of the LIST table. Moving to `id=11` goes to p1.

### Test 1: `VacuumReclaimsTheSourceChainsOfARowThatReusedThemAndMoved` (line 1201)

**Path exercised.**
- The first update keeps the row in p0, so A = D = p0 and the stubs are kept (same stub bytes asserted).
- The second update assigns the key, so D = p1 and the values are copied. Here the assert evaluates with a recorded class set.

**Which OOS file `oos_stats()` reads.** `oos_stats()` uses the `class_oid` member, which `find_setup_row` sets through `open_table`:
- The first `oos_stats` call, expecting 0, reads p0's file. That is the source file.
- After `close_table` and `find_setup_row(p1)`, the call expecting 2 reads p1's file. That is the destination file.

**The `num_recs` expectation.**
- A chain is one chunk, so p0 goes from 2 records to 0 once both heads are gone.
- `oos_get_stats_by_vfid` (`oos_file.cpp:4900-4955`) walks the slots and uses a conditional latch. A busy page can only undercount, so the `== 0` check cannot flake. The `== 2` check on p1 has no concurrent writer.

**Detection of the hazard.** If the move had kept the source stubs, vacuum would drop the chains the moved row still references. The test would then fail on `chain_live(after)` and on `p1.num_recs == 2`.

### Test 2: `RollbackOfAMoveAfterReuseKeepsTheSourceChains` (line 1240)

**OIDs and moving.**
- `update_partition_key` and `force` take `OID &`, and `locator_move_record` copies the new OID into the same object (`COPY_OID (obj_oid, &new_obj_oid)`). So `OID_EQ(&moved, &oid)` is valid.
- `find_setup_row(p1)` finds the transaction's own uncommitted insert through `logtb_get_mvcc_snapshot` (the transaction's own insert is visible to its own snapshot).

**After the abort.**
- `oos_stats` for p1 gives 0 whether the OOS file was undone or left empty.
- `restored == source` and `latest_record(restored) == original` follow the byte-equality pattern already used by `TransactionRollbackKeepsTheChains` (line 740).
- The negative vacuum wait mirrors the existing test and can only produce a false pass, never a spurious failure.

### Minor nit (harmless)

In the vacuum test, `close_log_block` creates the filler heap with `class_oid` = p0. TearDown destroys it after `find_setup_row(p1)` has switched `class_oid` to p1.
- The `class_oid` argument to `xheap_destroy` is only used by `vacuum_rv_notify_dropped_file` to drop an HFID cache entry (`vacuum.c:6819`).
- Nothing depends on it.

## Comments (6)

All four edits are accurate against the code. In each case "the root owns no OOS file" is consistent with partitioned roots holding no rows.
- `heap_file.c:16066` describes the same-class keep, the another-partition copy and the ODKU root copy. This matches `heap_oos.cpp:311-320`.
- `heap_oos.cpp:316` says the chain "can be in another OOS file". That is accurate. In ODKU's non-move case it is the same partition's file, but the copy is still correct (conservative).
- `heap_pending_record.hpp` is accurate.
- `locator_sr.c:10160` and the assert comment at `7951` are accurate.
- The longest changed line is 119 columns with 8-column tabs, which is under 120.

## Regressions (7)

None. The non-test delta is comments plus one side-effect-free debug assert. Round-1 behaviour is untouched, including reuse in place, copy on move, ODKU and the HA marker logic.

## Remaining S3 items (8)

- **(a) Reuse, move, vacuum:** addressed by the vacuum test.
- **(b) Abort of a move after reuse:** addressed by the rollback test. The existing `PartitionReplicatesReusedColumnsAsMarkersAndMovedOnesAsInserts` test already covered reuse then move on the master's replication side.
- **(c) ODKU on a partitioned table with OOS columns:** still missing. I grepped `unit_tests/oos` and found no ODKU case on a partitioned table. Non-blocking.
- **(d) A replica applying a reuse marker into a partition row:** still missing. The apply path passes `pending == nullptr` (`locator_sr.c:9523`), so the delta does not touch it. Non-blocking.

## Candidate findings

None. No P0–P3 defects found.

## Non-blocking suggestions

- **N1:** Optionally do the `oos_stats()` / `find_setup_row(p1)` checks before `close_log_block`, or reopen p0 before TearDown, to avoid the class mismatch described above. Cosmetic.
- **N2:** S3(c) and S3(d) remain as separate follow-ups.
- **N3 (performance only, not correctness):** ODKU on a partitioned table, and any UPDATE routed through the root class, always copies OOS values instead of reusing them, because A = R != D. The comments now say so. A future optimisation could record the real row class instead of the root.

## Unverified risks

1. **Timing and flakiness of the new tests.** Each ctest has `TIMEOUT 60`, and the reclaim ctest now has seven vacuum-heavy tests. Check:
   - `ctest -R 'test_oos_update_reuse_(write|reclaim|rollback)' --output-on-failure`
   - Then `--repeat until-fail:5` on the reclaim and rollback ctests, and record the reclaim wall time (expected well under 60 s).
2. **Assert only truly executes in a debug build.** The new tests are the only ones that evaluate it with a recorded class and a move. Run the same ctests on a debug preset, where a pass means it did not fire.
3. **Byte-for-byte restore after a moved-and-aborted update.** `EXPECT_EQ (latest_record (restored), original)` extends the single-partition pattern across a move. It is only decided by execution of the rollback ctest.
4. **ODKU and root-routed UPDATE on a debug build.** Run an ODKU that changes the partition key, `UPDATE t SET id = 11 WHERE id = 1` through the unique index, and a MERGE, each on a LIST-partitioned table with BIT VARYING columns of 6000 bytes. A clean run confirms no assert fires, the values are correct and no dangling chain remains.

## Paths checked

- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/transaction/locator_sr.c`
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/storage/heap_file.c`
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/storage/heap_oos.cpp`
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/storage/heap_pending_record.hpp`
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/storage/heap_pending_record.cpp`
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/query/partition.c`
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/query/query_executor.c`
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/query/vacuum.c`
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/src/storage/oos_file.cpp`
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/unit_tests/oos/test_oos_update_reuse_server.cpp`
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/unit_tests/oos/CMakeLists.txt`
- `/home/vimkim/gh/cb/CBRD-28614-pr-8956/unit_tests/oos/scripts/setup_update_reuse_tables.sh`
- `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8956-00c42a5eca-a2/delta.patch`
- `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8956-10af6e1583-a1/report.md`
