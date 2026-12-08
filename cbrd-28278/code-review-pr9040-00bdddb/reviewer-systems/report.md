# Systems reviewer report: PR #9040 (CBRD-28278) at 00bdddbcac

(Saved verbatim by the coordinator from the reviewer's final text; HTML entities decoded. Reviewer: sonnet, effort xhigh. Model probe copied to `evidence/layout_model.py` and `evidence/layout_model.out`.)

## 1. Pinned identity
- `git rev-parse HEAD` returned `00bdddbcacdda69da8f566e5176abf3104e8acd6`. `git status --short` is empty before and after my work. I only wrote to the scratchpad.
- `patch.diff` SHA-256 is `12d3c68f…f390`, which matches the manifest.
- `gh-pr-info` returned PR 9040, state OPEN, head `CBRD-28278`, base `develop`. The checkout role is `review`, so no push, commit or CI action was taken.
- Base for comparison is `e228a2a9d0` (retrieved with `git show`).
- I read the PR body (`gh pr view`, read only) to see which claims #1 to #6 the tests are meant to back.

## 2. Inspected paths
- `src/storage/heap_file.c`:
  - `heap_attrinfo_determine_disk_layout` (14892-15035), `heap_attrinfo_keep_column_form`, `heap_attrinfo_plan_reused_oos_stubs`, `heap_attrinfo_transform_to_disk_internal`.
  - `heap_scancache_start_internal`, `_reset_modify`, `_quick_start_internal`, `_quick_end`, `_switch_class`, `_start_modify`, `_check_with_hfid`.
  - `heap_classrepr_get`, `_get_from_cache`, `_get_from_record`, `heap_oos_find_vfid_internal` (skimmed only; the vacuum-latch reviewer owns it).
- `src/storage/heap_file.h` (`HEAP_SCANCACHE`) and `src/storage/heap_oos.{cpp,hpp}`.
- `src/transaction/locator_sr.c`:
  - `locator_finalize_oos_record`, `locator_insert_force`, `locator_update_force` (class and instance branches), `locator_delete_force_internal`.
  - `locator_move_record`, `xlocator_force`, `locator_force_for_multi_update`, `locator_get_partition_scancache`.
- `src/query/partition.c` (`partition_new_scancache`) and `src/storage/btree_sort.c` (memset sites).
- `src/base/object_representation_sr.{c,h}`.
- DDL for the OOS storage attribute: `src/query/execute_schema.c:12924-12936` and `src/object/schema_manager.c` (`build_storage_order`, `install_new_representation`).
- `src/loaddb/load_server_loader.cpp` (`finish_line`, `flush_records`) and `src/storage/heap_pending_record.hpp`.
- `src/object/object_primitive.c` (`pr_data_writeval_disk_size`, `mr_lengthval_string_internal`, `mr_data_lengthval_json`, `mr_data_lengthval_set`).
- `src/compat/db_json.cpp:4017`.
- All six unit-test files plus `unit_tests/oos/CMakeLists.txt` and `unit_tests/oos/sql/CMakeLists.txt`.

## 3. Formatting and policy checks (executed, evidence level 4)
- **GNU indent 2.2.11 (`-l120 -lc120`)** on copies of `heap_file.c`, `heap_file.h`, `object_representation_sr.c`, `object_representation_sr.h` and `locator_sr.c`: zero diff at head and at base.
- **astyle (CI flags)** on `heap_oos.cpp`, `heap_oos.hpp`, `load_server_loader.cpp` and the five unit-test `.cpp` files: zero diff at head and at base.
- `git diff --check` is clean.
- Output is under `/mnt/nvme/data-5/tmp/claude-1000/s/584703959690/scratchpad/fmt/{head,base,ahead,abase}`.
- **INDENT markers** in the function are balanced: OFF/ON pairs at 14892/14898, 14970/14972, 14985/14990, 14995/15000, 15002/15004 and 15027/15035. The removed OFF/ON block took its own markers with it.
- **Throwing STL operations** are `oos_plan->resize` (also reached through `heap_attrinfo_keep_column_form`) and `oos_candidates.push_back`. Both are inside the function-try block, and the `catch (std::bad_alloc)` converts to `ER_OUT_OF_VIRTUAL_MEMORY`, which follows the CUBRID.md policy.
- The `sizeof (int)` term was removed from the message estimate. It is only an estimate, and `ER_OUT_OF_VIRTUAL_MEMORY` takes a size_t as before.

## 4. Invariants, safety facts and evidence

### Q1: `column_size[]` removal (heap_file.c:14892-15035)

| Category | Base | Head | Same? |
|---|---|---|---|
| Fixed | size added to payload; `!is_fixed` excludes it from candidates | same, but size is not stored | yes |
| Reused stub (`plan[i].reused`) | `column_size = OR_OOS_INLINE_SIZE`; excluded because `selected` is true and size is not above the stub | excluded by the explicit `!reused`; `pr_data_writeval_disk_size` is never called on its (uninitialized) dbvalue | yes |
| FORCE_OUTLINE, non-null, size above stub | `selected = true`, payload gets the stub, excluded from candidates | identical | yes |
| FORCE_OUTLINE, NULL or size at or below the stub | not selected; size 0 or small, so not a candidate | recomputed size is the same (0 or small), not a candidate | yes |
| FORCE_INLINE | excluded | excluded | yes |
| PREFER_INLINE / DEFAULT | candidate when size is above the stub | recomputed size, same test | yes |
| `keep_form != NULL` | candidate loop never runs | same | yes |

Safety facts (level 3):
- **No dbvalue mutation between the loops.** The candidate loop only runs when `keep_form == NULL`. `heap_attrinfo_keep_column_form` is only called when `keep_form != NULL`, and it only reads `old_recdes`, `value->state` and `last_attrepr`, and writes `plan`. `heap_attrinfo_get_record_header_size` and `heap_oos_inline_target_size` do not touch values.
- **The two size calls agree.** `mr_lengthval_string_internal` guards compression with `DB_TRIED_COMPRESSION`. The first call compresses and caches, and the second call takes the same path, so the sizes are equal. Other variable types are pure functions of the value.
- **Pre-populated `oos_plan`** comes only from `heap_attrinfo_plan_reused_oos_stubs` (heap_file.c:14504), which sets `selected` and `reused` together. A "selected but not reused" entry cannot arrive from outside.

I also ran a transcription model of both algorithms (not the C code). It covered 400,000 random inputs across all column categories, `keep_form`, pre-planned reuse, NULLs, sizes around the stub boundary, and targets and headers. Candidate lists, candidate sizes, payload, `has_oos` and the final plan matched every time. It is level 3 only (a model).
- Probe: `/mnt/nvme/data-5/tmp/claude-1000/s/584703959690/scratchpad/probe/layout_model.py`
- Output: `.../probe/layout_model.out`, whose content is `trials 400000 mismatches 0`.
- Command: `python3 -I layout_model.py`

### Q2: scan-cache `oos_prep` memo
- **Who reads the memo.** The only reader and writer is `heap_oos_needs_record_preparation`, and only when `locator_finalize_oos_record` has `(from_copyarea || from_workspace)`. The passed `local_scan_cache` is one of these (level 3):
  - **a.** `xlocator_force` (9672): its `scan_cache` is started on object 0 through `locator_start_force_scan_cache` → `heap_scancache_start_modify` → `start_internal`, which resets the memo. It lives for the request and is shared by all objects of the batch, including other classes. The memo is keyed by `OID_EQ(class_oid)`, so class switches are safe. Partition inserts key on `real_class_oid` and are safe. A single-entry memo thrashes between partitions but that is correct.
  - **b.** `locator_force_for_multi_update`: started before use, and it never touches class records.
  - **c.** Partition `ins_cache->scan_cache` from `locator_get_partition_scancache`: raw `db_private_alloc`, then started in the same function (15173) or discarded.
  - **d.** `locator_move_record` with `context == NULL` (7316): a per-call temporary started and ended around the insert. The memo is harmless there but useless.
  - **e.** loaddb passes `from_copyarea=false` and no `FROM_WORKSPACE`, so it never reaches the memo.
  - Every other `locator_insert_force`/`locator_update_force` caller uses default `from_copyarea=false` or `LC_FORCE_FLAG_NONE, false`, which skips the gate.
  - A NULL scan cache falls back to the base behaviour.
- **Initialization.** `HEAP_SCANCACHE` has no copy or assignment sites (grep). The memsets in `btree_sort.c:1164, 2247` are followed by `heap_scancache_start`, and a zeroed OID is not a valid class OID. Every start path calls `reset_oos_prep`. `heap_scancache_start_internal` has one early `return ret` (heap_get_class_hfid failure) before the reset, but that leaves the scan cache unstarted, as for its other fields. No uninitialized memo can reach the gate.
- **Staleness.**
  - Changing the OOS storage attribute does not bump the representation id. `build_storage_order` sets `needrep` only for added, dropped or domain-changed attributes (`schema_manager.c:10050-10150`), and the policy flag is just `found_att->flags` (`execute_schema.c:12924-12936`). So `or_rep_id(record) == cached id` does not protect the FORCE_OUTLINE bit.
  - What does protect it: each class-record update or delete goes through `locator_update_force` (class branch) or `locator_delete_force_internal`. Both now call `scan_cache->reset_oos_prep()` next to `fpcache_remove_by_class` (locator_sr.c:7670, 8499), and in `xlocator_force` that is the same `force_scancache` the instances use. A request containing [instance, class update, instance] therefore refetches after the class update.
  - A DDL from another transaction cannot interleave, because it needs SCH-M/X on the class while the DML transaction holds IX/BU. The scan cache lifetime is one request, and the only longer-lived one (loaddb's `m_scancache`) never uses the memo.
  - A memo that is behind in repr id is conservative: a newer record gives `needs=true`. Only "same id, FORCE_OUTLINE newly set, memo not reset" is unsafe, and that needs a path that rewrites the class record without the reset hooks. None found.
  - The base also relies on the classrepr cache being decached on class-record updates (`HEAP_MAYNEED_DECACHE_GUESSED_LASTREPRS`, heap_file.c:510).
- **Residual contract risk.** Nothing binds the memo to a representation generation. A future caller that keeps a scan cache across DDL while passing `from_copyarea=true` would silently skip FORCE_OUTLINE preparation. This is a design note and not a current defect (level 3, unproven by execution).

### Q3: `has_oos_force_outline`
- `OR_CLASSREP` is allocated at exactly three sites: `or_get_current_representation` (2422), `or_get_old_representation` (3018) and `or_get_all_representation` (3209). All three zero the flag before any early return, and no stack or copy construction exists (grep). In `or_get_all_representation` the zeroing happens before the `n_attributes == 0` `continue`.
- In the current representation the flag is set only in the `!is_fixed` branch, after `att->oos_storage` is assigned (2519-2535), over `i < n_attributes`. That matches the base loop `!is_fixed && FORCE_OUTLINE`.
- `heap_classrepr_get(NULL_REPRID)` builds the current representation through `or_get_classrep` → `or_get_current_representation`. A cache hit returns `repr[last_reprid]`, which was built from the current id. The "cache full" path also returns the current representation. So the flag is always set for the current rep (level 3).
- `or_get_old_representation` never assigns `att->oos_storage`, which stays zero from `calloc`. Its new flag computation can never fire (dead code). The base had the same behaviour for old reps, so there is no divergence (finding S2).

### Q4: loaddb `capacity()` → `size()` (load_server_loader.cpp:954)
- `clear()` keeps capacity and `push_back` grows it by doubling. The base test `capacity()*sizeof(heap_pending_record) + retained_bytes >= 8 MiB` could therefore stay permanently true after one large batch, forcing a flush per row.
- `retained_bytes()` already counts record area, OOS buffers and `m_values.capacity()*sizeof(oos_buffer)`, so adding `size()*sizeof(heap_pending_record)` is the right measure of live queued data.
- Memory bound: live data is under 8 MiB plus one record. The vector's own storage is at most about twice its high-water size, plus transient reallocation. All paths that reset `m_retained_bytes` also clear the vector, and the multi-insert error path leaves both, but the session is failed there and `finish_line` returns early. Level 3.

### Q5: unit tests (source reading; execution is the coordinator's)
- **Registration.**
  - The new real-vacuum case is correctly appended to the `latch_timeout` filter with the trailing colon. The test name matches (including the "Insid" typo).
  - `UpdateOverEightColumns…` and `UpdateScancacheOosPrepGate…` are covered by the existing `OosSqlDeferredWrite.Update*` prefix in `unit_tests/oos/sql/CMakeLists.txt:88-92` (ctest `test_oos_sql_deferred_write_updates`, TIMEOUT 30). No registration gap.
  - The `heap_alloc_new_pages (…, NULL)` edits only fix an existing signature mismatch: `heap_file.h` already declared 6 parameters at base.
- **Non-vacuous.**
  - `FindVfidWithCreateDoesNotBlock…` fails on base: a worker's WRITE fix blocks behind the main thread's READ latch for the 5 s poll window.
  - `LiveOosRowInsidVacuum…` fails on base: the VFID lookup on the held header gives a deferral or a failure.
  - `UpdateOverEightColumns…` (16 columns, so above 8) needs demotion to succeed at all, since 12,000 bytes cannot be stored inline. Data equality is checked.
- **Weak or vacuous in part:** see findings S3 to S6.

## 5. Rejected hypotheses
- A second `pr_data_writeval_disk_size` returns a different value (string compression is mutating): rejected. `DB_TRIED_COMPRESSION` makes it idempotent. The only asymmetry is an OOM inside compression, where the second call gives a smaller size and `payload_size` is over-estimated, which is the safe direction.
- A reused stub column passes through the candidate loop with an uninitialized dbvalue: rejected.
- `keep_column_form` mutates a dbvalue between the loops: rejected.
- An uninitialized `HEAP_SCANCACHE` reaches the memo: rejected for every non-loaddb family listed above.
- A stale memo from an OOS-storage ALTER with no repr bump: rejected within a request by the reset hooks, and across requests because no scan cache survives one.
- Partition memo conflation between `class_oid` and `real_class_oid`: rejected.
- `OR_CLASSREP` flag uninitialized: rejected.
- Unbounded growth after `capacity()` → `size()`: rejected.

## 6. Candidate findings
No defect that corrupts data was found. All of these are P3 (cosmetic, test strength, or description accuracy).

**S1: P3, PR claim #4 is inaccurate, and a small cost increase on oversized rows.**
- Location: heap_file.c:14925 (first loop) and 14982 (candidate loop), function `heap_attrinfo_determine_disk_layout`.
- The PR text says `pr_data_writeval_disk_size` is computed "only when OOS demotion is needed". In fact the first loop still calls it for every variable, non-reused column on every row, as in the base. The candidate loop calls it again for each non-FORCE_INLINE, non-selected variable column, but only when the row is above the OOS target. So the per-row saving is only the `std::vector<int>` allocation for tables with more than 8 columns. This matches the measured -0.26% instructions on the 32-column INSERT.
- The double call is cheap for strings and bit strings (O(1), compression cached). For JSON (`db_json_serialize_length`, db_json.cpp:4017, a full tree walk) and for non-disk sets (`or_packed_set_length`) it is a second O(n) walk. This only happens on rows already above about 4 KB, where OOS serialization costs far more.
- Evidence level 2-3, from source and the PR numbers. It is not measured, and this is not a claimed regression.
- Fix direction: correct the PR text, or cache sizes only for rows above the target.

**S2: P3, dead code in `or_get_old_representation`.** At object_representation_sr.c:3112-3117 `att->oos_storage` is never assigned in that function, so the flag block cannot fire. It is harmless because the memo only uses the current rep. Either drop the block or comment that old reps carry no OOS policy. Level 2.

**S3: P3, `UpdateScancacheOosPrepGateCachesAndResets` cannot tell a memo hit from a miss** (test_oos_sql_deferred_write.cpp, new test at ~2244-2310).
- The second call on the same class expects `false`, and a recompute also gives `false`.
- The FORCE_OUTLINE switch is a first call (a miss), so `true` comes from recomputation.
- No class reset hook (`locator_update_force`, `locator_delete_force_internal`, `reset_modify`, `switch_class`) is exercised, and no older-repr record is tried.
- Suggested probe (not run): after the second call add
  ```
  scan_cache.oos_prep_has_force_outline = true; needs_prep = false;
  ASSERT_EQ (heap_oos_needs_record_preparation (plain_input.thread_p, &plain_input.class_oid, &plain_input.record, &needs_prep, &scan_cache), NO_ERROR);
  EXPECT_TRUE (needs_prep);
  ```
  Expected `true` if the memo is consulted.
- A second probe: set `oos_prep_repr_id` to a different value and expect `true`.

**S4: P3, the `stale` ref in `BatchIntentReclaimsSamePageSingleChunkAndMixedChains` is processed after the real delete.**
- The list is `{s0, s1, stale, multi0, s2, s3}`, and `oos_rv_reclaim_on_postpone` walks it in order (oos_file.cpp:4745-4767). When `stale` is reached, `s0`'s slot is already empty, so this tests the skip path and not stamp-mismatch rejection against a live chunk.
- The test never asserts the outcome.
- Suggested change: put the stale ref before the real one, or point it at a live chunk and assert that chunk survives.

**S5: P3, `UpdateOverEightColumnsDemotesAndReusesStubs` checks only data equality.** It does not assert that OOS was used or that stubs were reused, and it passes with or without the `!reused` clause. It guards behaviour at more than 8 columns but not the claim in its name.

**S6: P3, test hygiene.**
- (a) `FindVfidWithCreateDoesNotBlock…` (test_oos_server.cpp:1896-1960) declares `result` after `destroy_pool` and `unfix_hdr`, so `result` is destroyed first. In the failure case the blocked worker writes to it after its lifetime ends (the frame is still valid, so benign). Move `result` above `destroy_pool`.
- (b) The new SQL tests create and commit `t_wide16` and `t_oos_forced` and never drop them, while the fixture only drops `t_oos_show_*`. This would collide on a re-run against the same database.
- (c) `insert_chain` asserts inside a void helper, so the callers continue after a helper failure. This is an existing pattern, but the new test indexes `singles[i][0]` straight after.

## 7. Unverified risks and cheapest decisive checks
- **U1.** None of the new tests has been executed by me. Replay (build dir is the coordinator's `debug_gcc`):
  - `ctest --test-dir <build> -R '^(test_oos_server|test_oos_reclaim|test_oos_vacuum_server|test_oos_real_vacuum_snapshots|test_oos_real_vacuum_latch_timeout|test_oos_sql_deferred_write_updates)$' --output-on-failure`
  - The SQL and real-vacuum binaries need the `OOS_DB` fixture, so run them through ctest and not directly.
  - Single-case gtest filters: `OosSqlDeferredWrite.UpdateScancacheOosPrepGateCachesAndResets`, `OosSqlDeferredWrite.UpdateOverEightColumnsDemotesAndReusesStubs`, `OosServerTest.FindVfidWithCreateDoesNotBlockOnReadLatchedHeaderWhenOosExists`, `OosReclaimTest.BatchIntent*`, `OosRealVacuumHeaderHeld.LiveOosRowInsidVacuumDoesNotWaitForHeldHeapHeader`.
- **U2.** The risk that a future long-lived scan cache with `from_copyarea=true` crosses a DDL cannot be tested by a probe today. Cheapest decisive check: an SA-mode test that fills the memo, runs `ALTER … STORAGE FORCE_OUTLINE` (no repr bump), then calls the gate on the same scan cache and expects `true`. Today it would return `false`, which documents the contract. Optionally add a debug assert or a generation check.
- **U3.** No release-build (`-Werror`) compile was run. I found no unused variable or other warning source in the diff, but the coordinator's debug build will not prove it.

## 8. Coverage and budget
- Coverage: complete at source level for questions 1 to 5. Execution (ctest) belongs to the coordinator.
- Evidence levels: Q1 at level 3 with a level-3 model; formatting at level 4; Q2 and Q3 at level 3; Q4 at level 3; test review at level 2 to 3. No finding is reproduced.
- Budget: single pass, no agents spawned, no build. Two scratchpad artifacts were produced (model and formatting copies).
