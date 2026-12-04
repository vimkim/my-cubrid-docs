# Review report R1 (Systems + Storage/performance), PR #8956 (CBRD-28614)

## Result

I found no P0–P2 defect in the assigned scope. There are three P3 observations (a test gap, a comment inaccuracy, and a gdb confirmation to run), and two design trade-offs for a human to decide. I did not build, run ctest, start a server, or modify the tree. I used the coordinator's `ctest-update-reuse.log` only as secondary evidence.

## Pinned identity

- Checkout: `/home/vimkim/gh/cb/CBRD-28614-pr-8956`, HEAD `10af6e1583bbef9b140d8c1178b62fd7cc40592b`. `git rev-parse` matched at start and end, and the tree was clean (0 changes).
- Merge base `64f49d205457b91858c125c99513f1e372ef15ef`.
- Patch: `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8956-10af6e1583-a1/pr.patch` (426 lines, 7 files).
- Policies read: `AGENTS.md`, `src/AGENTS.md`, `unit_tests/oos/AGENTS.md`, and `reviewers.md` (shared method, Systems, Storage/perf, candidate record).

## Paths inspected

Assigned files, read in full or by hunk with callers:
- `src/storage/heap_oos.cpp`: lines 156–375 (new `heap_oos_copy_reused_value` and the changed branch in `heap_oos_finalize_record`), plus 800–975 and `heap_oos_insert_serialized_values`.
- `src/storage/heap_pending_record.{hpp,cpp}` and `heap_oos_value_ref.{hpp,cpp}`.
- `src/storage/heap_file.c`: the transform hunk at 16061–16072, `heap_attrinfo_plan_reused_oos_stubs` (14484–14522), `heap_attrinfo_set_uninitialized`, `heap_attrinfo_dbvalue_to_recdes`, and the grouped-read and `heap_attrvalue_read_oos_inline` precedents.
- `unit_tests/oos/{CMakeLists.txt, scripts/setup_update_reuse_tables.sh, test_oos_update_reuse_server.cpp}`.

Unchanged code that determines correctness:
- `src/storage/oos_file.cpp`: `oos_read`, `oos_read_chunk_in_page`, `oos_read_across_pages`, `oos_fix_page_if_oos`, `oos_check_head_header`.
- `src/transaction/locator_sr.c`: `locator_attribute_info_force`, `locator_update_force`, `locator_move_record`, `locator_insert_force`, `locator_finalize_oos_record`.
- `src/query/query_executor.c`: `qexec_execute_update`, ODKU (`qexec_execute_duplicate_key_update`, `qexec_oid_of_duplicate_key_update`, `qexec_settle_on_duplicate`), `qexec_execute_increment`.
- `src/query/partition.c`: `partition_prune_update`, `partition_find_partition_for_record`.
- `src/base/{span.hpp, memory_wrapper.hpp, memory_cwrapper.h, memory_alloc.h}`.

## Invariants checked and safety facts

| # | Fact | Evidence | Level |
|---|---|---|---|
| S1 | **Ownership and pairing.** The buffer is `malloc`ed (`heap_oos.cpp:~203`) and freed only on the failure branch (read or retain failed). `heap_pending_record::retain` (`.cpp:62-75`) is a `push_back` with strong guarantee. On `bad_alloc` it returns an error without storing, so the caller's `free_and_init` is the sole owner. On success the pending record owns the buffer and frees it in `~heap_pending_record` (`.cpp:52-60`). Both files include `memory_wrapper.hpp` last, so `malloc`/`free` map to `cub_alloc`/`cub_free` in SERVER_MODE and to plain `malloc`/`free` in SA_MODE. The existing retained payloads (`heap_attrinfo_dbvalue_to_recdes`, `heap_file.c:15250`) use the same `malloc`. | source | 3 |
| S2 | **Lifetime of `payload`.** `values[i].payload` is a span over `data` (pointer plus size), not a pointer into `m_values`. A later `retain` that reallocates `m_values` does not invalidate it. The buffer lives until the pending record is destroyed at the end of `locator_attribute_info_force`, which is after `heap_oos_insert_serialized_values`. `retain`'s `index` out-parameter is unused: copies are never resolved through `resolve()` and only memory stubs are. | source | 3 |
| S3 | **Error path.** A failure at column N breaks out of the loop before any `oos_insert_many`, so no chain has been written. Earlier copies are owned by pending. The outer `catch(bad_alloc)` is also leak-free for the same reason. The tail does `finish(false)` and then `heap_oos_begin_insert_publication`, which resets `oos_oids` and the LSA queue. | `heap_oos.cpp:296-371` | 3 |
| S4 | **Size types.** `ref.length()` is `size_t`, bounded to `1..DB_MAX_STRING_LENGTH` (0x3fffffff) by `decode_stub`. `ER_OUT_OF_VIRTUAL_MEMORY` takes `%1$zu`. `oos_read` casts the destination size to `int`, which fits. | `heap_oos_value_ref.cpp:70-72`, `msg/en_US.utf8/cubrid.msg:75`, `oos_file.cpp:2944` | 2 |
| S5 | **`read_into` locates the chain by head OID only.** It goes to `oos_read(ref.m_value.disk, dest)`, then `oos_fix_page_if_oos(vpid)`. It never uses a class or OOS VFID, so the source partition's OOS file need not be known. It validates identity stamp, chunk index, and length before copying a byte. It fails with `ER_HEAP_OOS_CORRUPTED_RECORD` on a stale stub. | `oos_file.cpp:2669, 2944-3003, 2772-2795` | 3 |
| S6 | **No latch overlap with the destination insert.** `oos_read` holds at most one OOS page under a read latch and releases it by scope exit before the next fix and before returning. All copies finish (the loop) before `oos_insert_many` begins. No heap page is held (`locator_attribute_info_force` copies the record). The only transaction-level state is the X lock on the row plus IX on the destination partition. The read moved from `heap_attrinfo_set_uninitialized` to finalize. It still precedes the destination write and holds no latch, so I see no new lock-order edge. | source | 3 |
| S7 | **`reused[]` and `values[]` ordering.** In the loop, every OOS column does exactly one `reused.push_back`, and every non-reused column one `values.push_back`, in attribute order. A copied column is `reused=false` plus a value. In a move nothing is reused, so `values.size()==reused.size()` and `heap_oos_publish_reused_in_order` is skipped. The new chains publish in attribute order from `oos_insert_many`. Mixed rows (memory stub plus copy) keep the same order. The same-class all-reused case still takes the unchanged marker path. | `heap_oos.cpp:313-329, 354-357` | 3 |
| S8 | **`m_reused_stubs_class` lifecycle.** It has one writer, `heap_file.c:16071`, called only when the plan returned true. The default is `OID_INITIALIZER` (null), and the move constructor copies it (`heap_pending_record.cpp:43`). The only pending object that can reach it is the local `heap_pending_record pending` in `locator_attribute_info_force`. It is created per call, so no state goes stale across rows or retries. `attr_info->class_oid` is written only by the `heap_attrinfo_start*` functions (`heap_file.c:11400, 11933, 16401`) and is never mutated during force. `qexec_execute_update` restarts the attr_info when the row's class changes (`query_executor.c:20113-20144`). Other `pending` objects never call `set_reused_stubs_class`: loader rows, `received`, REPLACE (`heap_attrinfo_prepare_record(..., false)`), and the `reuse=false` call at `heap_file.c:15556`. | grep plus source | 3 |
| S9 | **Class recorded for reuse.** It is `attr_info->class_oid`. In plain partitioned UPDATE this is the row's source partition. The executor passes the vallist class to `heap_attrinfo_start`, and `partition_prune_update` states "class_oid will still hold the OID of the partition". Reuse therefore compares source partition against destination partition, which is the right test for "same OOS file". | `heap_file.c:16068-16072`, `query_executor.c:20144`, `partition.c:4630-4640` | 3 |
| S10 | **"Non-null but different class" occurs in exactly two flows.** (a) A real partition move (destination from `locator_move_record` → `locator_insert_force` → `real_class_oid`). (b) ODKU on a partitioned table, where `attr_info` is the root and `qexec_execute_duplicate_key_update` asserts `OID_EQ(&attr_info->class_oid, &pcontext->root_oid)`. The root never equals a partition, so ODKU always takes the copy path. This matches "ODKU still copies". Classes with OOS but no reuse (non-MVCC, in-place, `SA_MODE` where `HEAP_UPDATE_IS_MVCC_OP` is `false`) never carry disk stubs, and `reuses_stubs()==false` plus a disk stub still hits the old `ER_GENERIC_ERROR` guard. | source | 3 |
| S11 | **Memory.** The copy buffer is bounded by the stub length (at most 1 GiB per column), allocated at once and retained until the statement's pending record dies. The pre-PR move path held at least 2 copies per unassigned column (the `DB_VALUE` read in `heap_attrinfo_set_uninitialized` plus the serialized payload retained by `retain`). The post-PR move holds 1 copy per column, and same-partition holds 0. Bounded by the same limits as pre-PR and strictly smaller. | source | 2 |
| S12 | **Extra I/O.** None on moves: the same chain is read once, as before. The same-partition path now skips the read and the destination insert entirely. For reused columns `reused.push_back(true); continue;` runs, and when `requests.empty()` the OOS file lookup is skipped too. For ODKU on partitions, `odku->attr_info` reads the whole old row regardless, so I/O is unchanged. | `heap_oos.cpp:311-315, 339`, `query_executor.c:22262` | 2 |
| S13 | **Old-chain liveness when the copy happens.** `old_recdes` is the row's latest version, X-locked. That holds for the update branches (`locator_lock_and_get_object`, `heap_get_last_version` under an asserted X lock) and for ODKU (`qexec_settle_on_duplicate` locks X and returns the last version). The latest version is not vacuum-eligible, so its chain cannot be reclaimed between plan and finalize. `oos_read` validates identity, so any other cause fails loudly. | `locator_sr.c:10045-10160`, `query_executor.c:21722-21765` | 2 |

Coordinator evidence (secondary): `evidence/ctest-update-reuse.log` shows `test_oos_update_reuse_{write,reclaim,rollback}` all passing. The write group ran 13 tests, including the 6 new partition tests, and the vacuum test was moved to the reclaim group as intended. Setup took 9.60 s of 60 s and the reclaim group 5.40 s of 60 s.

## Tests

- **Same-partition tests are discriminating.** `PartitionedClassReusesChainsBy{Hash,Range,List}` and `PartitionKeyUpdateWithinThePartitionReusesChains` assert byte-equal stubs, an unchanged `num_recs`, and equal values. The old code would write new chains, so these fail on the base.
- **The move test exercises the copy path by inference, not by direct observation.** `PartitionMoveWritesChainsInTheDestination` asserts value equality through the attribute layer, two chains in the destination OOS file, and the old chains still live. The old (pre-PR) code gives the same observable result. What forces the copy branch is that `reuse_oos_stubs` is now true, the plan reuses c1 and c2 (the same schema and rep id as the passing same-partition tests), and the only finalize branch that can accept a foreign disk stub is the copy. Level 3. Nothing in the test directly shows `heap_oos_copy_reused_value` ran.
- **Existing SQL tests exercise the same path.** `UpdateDomainsPreserveUnassignedValuesThroughMovementAndRollback` has a 40000-byte multi-chunk unassigned value moved across 13 key domains. `RollbackPreservesMultiChunkValuesAndLiveOwnership` and `UpdateForcedKeyUsesCanonicalValueAndRejectsWrongPartition` (OOS partition key) also run it. They live in `test_oos_sql_deferred_write_updates` and `_routing`. The coordinator has not run these yet, and they are the best coverage of the copy path through the real executor with a `pcontext`.
- **gtest filter.** `OosUpdateReuseSetupRow.*-OosUpdateReuseSetupRow.VacuumReclaims...` is valid: gtest splits at the first `-`, and the coordinator log shows 13 tests in write and the vacuum test only in reclaim. The unit-test timeouts have headroom.
- **Setup script.** `${spec%%:*}` and `${spec#*:}` split correctly because no partition clause contains `:`. The `$row`, `$columns`, and partition strings expand inside double quotes, so there is no word-splitting. It ran in 9.6 s with no hazard. The row for LIST and RANGE tables stays in p0. One re-run hazard matches the existing suite convention: running the binary without the setup fixture a second time fails `ASSERT_TRUE(find_setup_row(...p0))` in the move test, because the row has moved to p1.

## Rejected hypotheses

| Hypothesis | Reason rejected |
|---|---|
| Double free or leak in the copy helper | See S1 and S3. |
| `payload` dangling after `m_values` reallocation | See S2. |
| `read_into` needs the source class's OOS VFID | See S5. |
| Latch deadlock between source read and destination insert | See S6. |
| `reused` and `values` misaligned on a move | See S7. |
| Stale `m_reused_stubs_class` across rows | See S8. |
| `attr_info->class_oid` mutated mid-statement | Only the start functions write it (S8). |
| Memory or I/O regression | See S11 and S12. |
| ODKU on partitions causes an error or corruption | Plan plus copy matches the pre-PR result; the row is the locked latest version (S10, S13). A runtime probe is still worthwhile (C1). |
| Test timeouts at risk | Cleared by the coordinator log. |
| gtest `*-` concatenation | Cleared (filter note above). |
| Setup-script quoting or word-splitting hazard | Cleared (script note above). |

## Candidate findings (none above P3, none a confirmed defect)

**R1-C1 (P3, test gap on a behavior change)**
- **Statement:** Partitioned ODKU newly enters the reuse plan and the copy path (it used to be excluded by `pruning_type == DB_NOT_PARTITIONED_CLASS`). It has no unit or SQL test with an old row that holds OOS columns. The existing ODKU partition tests insert `X'AB'` and `X'CD'`, which are inline, so the path never sees a disk stub.
- **Location:** `src/transaction/locator_sr.c` hunk (`reuse_oos_stubs` assignment); `src/storage/heap_oos.cpp:305-322`.
- **Preconditions:** `INSERT ... ON DUPLICATE KEY UPDATE` on a partitioned table whose existing row has unassigned OOS columns.
- **Source argument:** I traced it fully and expect it to work. Root `attr_info` records `m_reused_stubs_class=root`, finalize sees destination ≠ root, and the copy runs.
- **Violated invariant:** none found.
- **Attribution:** this PR newly exposes the path.
- **Suggested direction:** add an ODKU partitioned case that has an old row with unassigned OOS columns and values assigned through `ON DUPLICATE KEY UPDATE`. Alternatively keep ODKU out of the plan if it is not worth testing.
- **Probe (coordinator replay):** csql against a scratch debug_gcc server:
  ```sql
  CREATE TABLE t_odku (id INT PRIMARY KEY, k INT, c1 BIT VARYING, c2 BIT VARYING)
    PARTITION BY RANGE (id) (PARTITION p0 VALUES LESS THAN (10), PARTITION p1 VALUES LESS THAN MAXVALUE);
  INSERT INTO t_odku VALUES (1,0,REPEAT(X'A1',6000),REPEAT(X'B2',6000)); COMMIT;
  INSERT INTO t_odku VALUES (1,5,NULL,NULL) ON DUPLICATE KEY UPDATE k = k + 5; COMMIT;
  INSERT INTO t_odku VALUES (1,5,NULL,NULL) ON DUPLICATE KEY UPDATE id = 11; COMMIT;
  SELECT id, k, c1=CAST(REPEAT(X'A1',6000) AS BIT VARYING), c2=CAST(REPEAT(X'B2',6000) AS BIT VARYING) FROM t_odku;
  ```
  Expected: no error, the second statement reports "2 rows affected", and the final row is `(11, 5, 1, 1)`. `SHOW HEAP OOS OF t_odku__p__p1` shows 2 records after the move. Failing output would be a negative error code (for example -1 `ER_GENERIC_ERROR`), a debug assertion, or wrong or garbled `c1`/`c2`. Also run `cubrid checkdb` afterwards.
- **Evidence level:** 3 (source), unproven at runtime.

**R1-C2 (P3, comment accuracy)**
- **Statement:** `heap_pending_record.hpp` (`set_reused_stubs_class`) and the `heap_file.c:16066-16069` comment say the recorded class's OOS file holds the stubs' chains. That is true for a plain UPDATE. For ODKU on a partitioned table the recorded class is the partitioned root, which owns no heap or OOS file, and "differs from destination, so copy" works only because root ≠ partition. A future change that makes the ODKU attr_info per-partition would silently enable reuse, which would also be correct, but the invariant is not stated.
- **Location:** `src/storage/heap_pending_record.hpp:78-90`, `src/storage/heap_file.c:16066-16069`.
- **Suggested direction:** one sentence on the root-class ODKU case.
- **Evidence level:** 2. Doc nit only.

**R1-C3 (P3, test gap and confirmation)**
- **Statement:** (i) No test reaches the failure or cleanup branches of `heap_oos_copy_reused_value` (read error, `retain` failure, OOM). (ii) The unit move test uses 6000-byte single-chunk values, so only the SQL suites cover a multi-chunk move. (iii) Nothing directly shows the copy ran in the move test (see the inference above).
- **Probe, direct hit (cheap):**
  1. Run `bash unit_tests/oos/scripts/setup_update_reuse_tables.sh` with the ctest fixture env (`CUBRID`, `CUBRID_DATABASES`, `PATH` as in `ctest-update-reuse.log`).
  2. Run `gdb -batch -ex 'break heap_oos_copy_reused_value' -ex 'commands 1\nsilent\nprintf "COPY HIT len=%lu\n", ref.m_length\ncontinue\nend' -ex run --args build_preset_debug_gcc/bin/test_oos_update_reuse_server --gtest_filter=OosUpdateReuseSetupRow.PartitionMoveWritesChainsInTheDestination`.
  3. Expected: 2 lines `COPY HIT len=6000` and the test OK. 0 hits would mean the move test never reaches the new code.
- **Probe, fault injection (optional):** break on `heap_oos_value_ref::read_into`, then `return (int) -1` on the second hit. Expect the UPDATE to return an error with no crash or assert, `thread_p->oos_oids` empty afterward, `num_recs` 0 in the destination OOS file, and a clean exit under valgrind (no leaked retained buffer).
- **Evidence level:** 2, unproven at runtime.

## Design trade-offs (human decision, not implementation bugs)

- **D1: Full-value `malloc` in the copy path.** The copy is not streamed chunk by chunk, so a column can need up to 1 GiB at once, and several columns add up. This is bounded by the same limits as pre-PR and is smaller than before (S11). A streaming chain-to-chain copy would bound it to a page but needs a new OOS API. I do not recommend it for this PR.
- **D2: The foreign-class guard became an optimization decision.** Before, a disk stub of another class was rejected with `ER_GENERIC_ERROR`. Now it is read and copied, and `oos_read` identity validation is the stale-stub tripwire (S5). That is adequate but weaker than the old unconditional rejection. ODKU on partitions also stays on plan plus copy, which gives no I/O saving over pre-PR (`odku->attr_info` reads the whole old row anyway). If ODKU keeps its copy path, a test should exist (C1).

## Unresolved questions

- U1: ODKU on partitions at runtime (C1 probe).
- U2: Direct hit-count confirmation, failure-branch exercise, and multi-chunk coverage at unit level (C3).
- U3: Not run yet by the coordinator: `ctest -R 'test_oos_sql_deferred_write_(updates|routing)'` (the real executor path, `pcontext`, 40000-byte multi-chunk moves) and `test_oos_workspace_storage_policy`.
- U4: Unrelated to this PR. `test_oos_vacuum_server.cpp:1243` calls `heap_alloc_new_pages` with one argument too few, and this build error exists at the merge base too (`git grep` at `64f49d2054`). The PR diff does not touch it. It stops the full `debug_gcc` build and needs `--keep-going` or a base comparison.

## Coverage and time

Coverage is complete for the assigned scope. The runtime items (C1, C3) are source-complete and unproven at runtime, as stated above. Time spent was about 20 minutes wall-clock by the system clock (about 21:07 to 21:27 KST), under the 60-minute checkpoint. I wrote no files and made no repository changes.