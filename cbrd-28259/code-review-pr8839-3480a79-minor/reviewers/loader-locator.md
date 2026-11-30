The incremental commit 3480a79914 adds no P0, P1 or P2 regression. It fixes M2 and M3, and I found no candidate finding against it. Coverage is complete; no source was edited.

## Pinned identity
- `git rev-parse HEAD` returned `3480a79914409749eaa9c6e1e9f022042d638fa3` and the tree is clean. Base is 7bfcaf7c8c, previous reviewed head is ca127dd6ed.
- I read the incremental diff, the commit message, the contract, and the attempt-2 report (M1-M4).

## Inspected paths
- `src/transaction/locator_sr.c:16764-16939` (INDENT-OFF region and the function), includes at lines 27-80, header `locator_sr.h:234`
- `src/loaddb/load_server_loader.cpp:397-432`, `663-701`, `884-962`, `966-1067`
- `src/loaddb/load_error_handler.cpp:76-190`, `load_object.c:1157-1166`, `load_db.c:741`, `load_session.cpp:175-187`
- `src/storage/btree.c:34560-34705`, `heap_file.c:13431-13600` and `21360-21420`
- `src/base/error_code.h:764, 813, 1105, 1112, 1404, 1799`
- `src/query/partition.c:4471-4548`, `src/broker/cas_common_execute.c:419`
- The base version of `load_server_loader.cpp` via `git show 7bfcaf7c8c:`

## Invariants checked

**I1. `has_errors_filtered_for_insert ()` is correct and compiles. Holds, level 4 for the logic, level 4 indirect for the compile.**
- **Logic and types:**
  - Both macros are plain `int` literals: `-670` (`error_code.h:813`) and `-886` (`error_code.h:1105`). The braced list deduces `std::initializer_list<int>`.
  - `<algorithm>` is included at `locator_sr.c:27`. `<initializer_list>` comes in through `<algorithm>` and `<vector>`; the vector is already in the function's signature.
  - The code sits inside the existing `// *INDENT-OFF*` region (`16764`-`16939`). Its brace style matches the old body.
  - `locator_sr.c` compiles as C++ (`cubrid/CMakeLists.txt:693`, `sa/CMakeLists.txt:729`, `CMAKE_CXX_STANDARD 17` at `CMakeLists.txt:292`).
- **Standalone probe:**
  - I compiled a verbatim copy of the function with `g++ -std=c++17 -Wall -Wextra` (GCC 11.5.0): exit 0, no warnings.
  - Output `0 1 1 1 0` for the inputs `{}`, `{-670}`, `{-886}`, `{-1,-886,-670}` and `{-631,-1109}`, as expected.
  - Files: `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-28259-pr-8839/ed8c058c-d600-4450-8b3c-65896edcec59/scratchpad/probe_filter.cpp`, `.../scratchpad/probe_filter.build.txt`, `.../scratchpad/probe_filter.out.txt`.
- **Coordinator's real build:**
  - `build_preset_debug_gcc/{cubrid,sa}/.../locator_sr.c.o` have mtimes 00:00:26-28. The source mtime is 00:00:10, after the commit time (23:58).
  - So the debug_gcc server and SA builds compiled the head source. I did not check a release build.
- **Single caller:** `load_server_loader.cpp:1004`. It now returns true in exactly one extra case: `-886` is in the error-control list.

**I2. `-886` is raised only for unique violations. Holds, level 2.**
- Its only producers are `btree.c:34586-34595` (the RR-snapshot visible-duplicate branch) and `btree.c:34656-34668` (a new-object insert finding a visible key).
- Both branches are guarded by `PRM_ID_UNIQUE_ERROR_KEY_VALUE`. Each is the alternative to the `-670` return on the same condition.
- The codebase already treats the two codes as one class (`cas_common_execute.c:419`).

**I3. The per-row path treats a filtered `-886` exactly like `-670`. Holds, level 3.**
- `flush_records()` (`:1022-1037`) calls `m_error_handler.on_failure()`. That calls `is_last_error_filtered()` (`load_error_handler.cpp:174-190`), which looks up the actual `er_errid ()` in `m_ignored_errors`.
- If the code is filtered: `er_clear`, the session stays alive, `log_sysop_abort` runs, and the loop continues.
- `m_ignored_errors` is filled for any code in `(ER_LAST_ERROR, 0)` (`load_object.c:1159-1163`), so `-886` reaches the vector.
- `SINGLE_ROW_INSERT` is chosen from `insert_errors_filtered` (`:1011`). The unique-stats analysis from the previous round (SF1-SF7) therefore applies unchanged.

**I4. No load that succeeded before changes outcome. Holds, level 3.** Four configurations change or could have:
- **Ordinary class, HA off, `-886` filtered, no duplicates.** It moves from batch to per-row `SINGLE_ROW_INSERT`. The rows loaded are identical. The cost is the per-row logging and stats undo, about 20% in the earlier debug measurement for `-670`. No other configuration is affected; default loads keep the batch path.
- **Ordinary class or partition, `-886` filtered, with duplicates, `print_key_value_on_unique_error=yes`.**
  - Before: one duplicate aborted the whole batch, and the filter hid it (the commit message reports 910 rows and 0 failures for 1000 rows with 10 duplicates).
  - Now: only the duplicate rows are skipped. This is a fix, not a regression. For ordinary classes it also fixes behavior that predates the PR.
- **`-886` filtered but the parameter is off.**
  - Duplicates raise `-670`, which is not filtered, so the load fails in both versions.
  - The per-row path attaches earlier rows to the outer transaction, but the failed session aborts that transaction (`load_session.cpp:175-180`). The durable outcome is the same.
- **HA on.** The path was already per-row. Only the op type changes, from MULTI to SINGLE, when `-886` is filtered. That is the same as the `-670` case already cleared (SF6: replication does not depend on op type).

**I5. The comment at `load_server_loader.cpp:405-407` is accurate. Holds, level 2. No material inaccuracy.**
- **"For a partitioned class, acquire BU locks on its partitions":**
  - The count includes `partitions[0]`, the root itself (`heap_file.c:13448`, `13475`, `13566`). So the root is re-locked too.
  - The root already holds BU from `xlocator_find_class_oid (..., BU_LOCK)` (`:135/146/167/295`), so re-locking it is redundant and harmless. I did not count this as material.
- **"A partition has no partitions of its own, so nothing is locked":**
  - A partition has `has_partition_info=1`, but `heap_get_class_subclasses` returns 0 subclasses for it. `heap_get_class_partitions` then returns `NO_ERROR` with count 0 (`heap_file.c:13539-13544`).
- **"finish_line () rejects rows for a partitioned class (-1395)":**
  - Confirmed at `:905-911` (`ER_LDR_PARTITIONED_CLASS_NOT_SUPPORTED`, `error_code.h:1799`). `m_is_partitioned_class` is set at `:676`.

**I6. Other ignorable insert errors (assignment item 2). Not affected by this commit.**
- Partition mismatch (`-1109`) is checked per row in `finish_line()` before rows are batched (`:912-921`, `partition.c:4471-4548`). It never reaches the batch path.
- NOT NULL (`-631`) is checked when values are set (`check_not_null`, `:1237`), also before batching.
- Foreign keys are skipped (`LC_FORCE_FLAG_DONT_CHECK_FK`).
- `-891` is not raised on this insert path once the partition was resolved at setup (`:663-676`).

## Safety facts
- **SF-A:** `-886` means exactly a unique violation (I2).
- **SF-B:** the error filter checks the actual error code, so a filtered `-886` is skipped per row just like `-670` (I3).
- **SF-C:** the new true case only moves loads to the per-row path, which the PR already uses for `-670` and HA. It adds no new mechanism.

## Candidate findings
None.

## Source-only risks (not from this commit)
**SR-1, proposed P3, unproven: a data-dependent function-index error that the user filters drops a whole partition batch.**
- **Cause:**
  - With `func_preds == NULL`, an insert evaluates function-index expressions inside `locator_*_insert_force`, using `heap_eval_function_index` → `fetch_peek_dbval` (`heap_file.c:21376-21405`). An expression can therefore fail on a row's data at insert time.
  - The deny-list at `parser_support.c:1593+` allows conversion functions such as `TO_DATE`.
  - If the user filters that error code, the batch path (`:1050-1066`) aborts the whole batch, and `on_failure()` hides the error. Up to an 8 MiB batch disappears with 0 failures reported.
- **Who introduced it:**
  - Base 7bfcaf7c8c used the per-row path for every partition (`if (... || pruning_type != DB_NOT_PARTITIONED_CLASS)`, base line 1005), so base skipped only the bad row.
  - For partitions, PR commit 1200a78d99 introduced this exposure. For ordinary classes it predates the PR. Commit 3480a79914 neither causes nor changes it.
- **Status:** only rare configurations reach it (a function index whose expression can fail on load data, plus that code in the error-control file). Not reproduced.
- **Fix direction:** route to the per-row path whenever `m_ignored_errors` is non-empty, or make the batch path retry per row after a filtered failure.

## Rejected hypotheses
- **The range-for does not compile or narrows types.** Rejected: the macros are `int` literals, and both the probe build and the coordinator's object files compiled it.
- **`-886` can be raised for a non-unique reason.** Rejected: only two producers exist, both unique-violation branches (I2).
- **The filter lookup misses `-886` because it is keyed on the returned code.** Rejected: it uses `er_errid ()`, and the B-tree code calls `er_set` with `-886` before returning it.
- **The BU lock loop is wrong for a partition.** Rejected: the count is 0 (I5).
- **`-1109` and `-631` now drop whole batches.** Rejected: both are checked before rows are batched (I6).

## Suggested probes for the coordinator
1. Your running `-886` probe: with `print_key_value_on_unique_error=yes` and an error-control file holding only `-886`, load 1000 rows with 10 duplicates into a partition and into an ordinary table. Expect 990 rows loaded per table, 10 rows skipped as filtered errors, and exact unique stats in `checkdb`.
2. Optional, for SR-1:
   - Setup: a range-partitioned `t(a INT, s VARCHAR)` with `CREATE INDEX i ON t (TO_DATE(s, 'YYYY-MM-DD'))`.
   - Load 100 rows into `t__p__p0`, one with an invalid `s`, and filter the error code an unfiltered run prints.
   - Expected: base loads 99 rows. Head is expected to load 0 rows and report 0 failures.

## Coverage and budget
- **Coverage:** complete for all three assigned items. HA was checked by source only; no runtime check.
- **Budget:** about 24 tool calls, within target.
