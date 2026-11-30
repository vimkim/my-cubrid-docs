## Locator/storage review, attempt 2: PR #8839 at `ca127dd6ed`

**Verdict:** The fix at `ca127dd6ed` keeps the unique statistics exact after a `-670`-filtered load, for both partitions and ordinary classes. The source chain is complete (level 3), but I did not run anything, so it is not proven by execution. No new defect was found. There is one P3 source-only risk: the fix keys only on `-670`, so the same inflation remains when the violation is reported as `-886`.

### Pinned identity
- `git rev-parse HEAD` in `/home/vimkim/gh/cb/CBRD-28259-pr-8839` returned `ca127dd6ed8299fe5844b3c47ffc44c6d8f1cfc1`, which matches the pinned head. Base and merge base are `7bfcaf7c8c`; the previous head was `1200a78d99`.
- The incremental diff is a single hunk at `src/loaddb/load_server_loader.cpp:1008-1018`. It adds `row_op_type = insert_errors_filtered ? SINGLE_ROW_INSERT : op_type` at `:1011` and uses it at `:1017`.

### Paths inspected
- `load_server_loader.cpp`: `flush_records` (`:965-1069`), `start_scancache` and `stop_scancache` (`:1391-1442`), the `finish_line` flush trigger (`:950-955`).
- `load_session.cpp:70-190`: the batch order is `destroy()` then commit or abort.
- `locator_sr.c`: `locator_add_or_remove_index_internal` (`:10328-10378`), the replication emit (`:10473-10496`), `has_errors_filtered_for_insert` (`:16925`).
- `btree.c`: `btree_insert_internal` (`:32907-32990`), `btree_fix_root_for_insert` (`:33023-33175`), the unique-violation return (`:34586-34595`, `:34656-34668`), the stats handling in the delete root fix (`:36736-36782`), `btree_rv_update_tran_stats` (`:23346-23372`).
- `log_tran_table.c:3860-3955, 3976-4024, 4645`.
- `log_manager.c:169` (`LOG_IS_PAGELESS_RCVINDEX`), `:4259-4295` (`log_sysop_abort`), `:7777-7783` (`log_rollback_record`), `:8107-8192` (`log_rollback` dispatch).
- `log_recovery.c:285`, `recovery.c:530`, `recovery.h:312`, `heap_file.c:6917-6943`, `btree_unique.cpp:112-121`, `load_error_handler.cpp:76-180`, `system_parameter.c:3161-3170`.

### Invariants checked

**I1. Stats match the actual rows after a `-670`-filtered load, including partial-row aborts.** Holds, level 3. I did not repeat the attempt-1 probe on this head.
- With `SINGLE_ROW_INSERT`, the locator passes `unique_stat_info = NULL` (`locator_sr.c:10334-10341`).
- `btree_fix_root_for_insert` counts each unique-index insert, NULL keys included, with `logtb_tran_update_unique_stats (…, incr, true)` (`btree.c:33153-33175`).
- That call updates the transaction stats in `tdes` and appends an `RVBT_MVCC_INCREMENTS_UPD` undo record holding the negated increment (`log_tran_table.c:3894-3928`).
- This happens on the first try only (the `is_first_try` guard at `btree.c:33047-33081`), so a restarted traversal does not count twice.
- Partial row (index 0 inserts, a later unique index fails): the row's system operation holds, in LSA order, the heap insert, the stats undo for index 0, the B-tree insert of index 0, and the stats undo for the failing index. The failing index never reached its leaf insert, so it logged no B-tree insert.
- `log_sysop_abort` undoes all of these in reverse.
- Undoing a B-tree insert does not touch the stats: undo purposes return before the stats code at `btree.c:36736-36738`. So each counted change is reverted exactly once, by its own stats undo record.
- No nested system operation that commits wraps the root-fix stats record. That matters because a parent's rollback skips a committed nested operation.

**I2. A system-operation abort reverts the transaction's in-memory stats, and commit, rollback and restart stay consistent.** Holds, level 3.
- `log_sysop_abort` calls `log_rollback (… LAST_SYSOP_PARENT_LSA)` (`log_manager.c:4291`).
- `log_rollback` dispatches `LOG_UNDO_DATA` records to `log_rollback_record` (`:8157-8192`).
- `RCV_IS_LOGICAL_LOG` includes this record type (`recovery.h:312`), so it qualifies even without a page.
- `log_rollback_record` calls the undo function directly, with no compensation record (`log_manager.c:7777-7783`). The undo function is `btree_rv_update_tran_stats`, which re-applies the negated delta to `tdes` with `write_to_log=false` (`btree.c:23369`).
- Rows that succeed are attached to the outer transaction (`load_server_loader.cpp:1039`), so their stats undo records stay in the transaction.
  - On commit, `logtb_tran_update_all_global_unique_stats` publishes the remaining `tdes` delta to the root (`log_tran_table.c:4645`, `:3976-4024`).
  - On abort, every undo record runs and the `tdes` stats are thrown away.
- On restart, the undo of `RVBT_MVCC_INCREMENTS_UPD` does nothing (`log_recovery.c:285`). That is correct, because global stats change only at commit.
- There is no per-statement savepoint on this path. `destroy()` runs `stop_scancache` before `xtran_server_commit` or `xtran_server_abort` (`load_session.cpp:85, 180, 187`).

**I3. No double counting.** Holds, level 3.
- On the filtered path, B-tree inserts never write to `m_index_stats` (`unique_stat_info` is NULL).
- The scan cache is still started as `MULTI_ROW_INSERT` (`load_server_loader.cpp:1402`), so `m_index_stats` exists but stays all-zero (`heap_file.c:6929-6934`).
- In `stop_scancache`, zero stats pass `is_unique()` (0 == 0+0) and `is_zero()` makes the update a no-op (`btree_unique.cpp:112-121`, `log_tran_table.c:3938-3941`). Nothing is published twice.
- `insert_errors_filtered` and `HA_DISABLED()` are fixed for the whole session, so one scan cache never mixes the two modes.

**I4. Other effects of the switch.** Source level 2-3. Performance is reasoned from the code, not measured.
- **Unique-check timing:** unchanged. For inserts, `op_type` only selects where the stats go (`btree.c:33153`). `is_unique_multi_update` applies only to `MULTI_ROW_UPDATE` (`btree.c:32916`). The duplicate check runs immediately in both modes.
- **Heap and OOS:** no `op_type` dependence. The heap only uses it for scan-cache allocation (`heap_file.c:6917`). Inside `locator_insert_force`, `op_type` reaches only the index path (`locator_sr.c:7102`).
- **HA replication:** unchanged. `repl_log_insert` does not depend on `op_type` (`locator_sr.c:10473-10496`). Unique stats are not replicated, and each slave keeps its own. With HA on and no filter, the path stays `MULTI_ROW_INSERT` as in attempt 1.
- **Locking:** unchanged. The B-tree lock calls do not branch on `op_type`.
- **Logging volume and CPU:** each row now adds one `RVBT_MVCC_INCREMENTS_UPD` undo record per unique index. That is a header plus 32 bytes of data, appended to the shared log prior list, plus one `mht_get` on the transaction's stats hash. Before the fix this was one record per index per batch.
  - Each row already logs a heap insert, one B-tree record per index, and a system-operation end, so the extra cost is a small fraction per row.
  - The worst case is narrow rows with many unique indexes under several loader workers.
  - This applies only when `-670` is in the error control file. It now also covers ordinary classes, which fixes their pre-existing inflation (`tn` showed 1010 on base in attempt 1).

### Safety facts
| ID | Fact | Evidence | Status |
|---|---|---|---|
| SF1 | A system-operation abort undoes each row's `RVBT_MVCC_INCREMENTS_UPD` record and reverts the `tdes` stats | `log_manager.c:4291, 8157-8192, 7777-7783`; `btree.c:23369`; `recovery.c:530` | Level 3. Not executed on head. Indirect level-5 support: base's partition path used the same `SINGLE_ROW_INSERT` with system-operation abort and gave 1000/1000 in attempt 1. Standard SQL duplicate-insert rollback uses the same mechanism. |
| SF2 | Undoing a B-tree insert does not change unique stats, so nothing is reverted twice | `btree.c:36736-36738` | Level 2-3 |
| SF3 | On the filtered path `m_index_stats` stays zero and is not published | `locator_sr.c:10334-10341`, `btree_unique.cpp:112-121` | Level 3 |
| SF4 | Commit publishes only the `tdes` delta; restart undo does nothing | `log_tran_table.c:3976-4024, 4645`; `log_recovery.c:285` | Level 3. Unchanged shared machinery. |

### Candidate findings
None.

### Source-only risk (not reproduced)
**SR-1 [P3]: the fix does not cover `-886` (`ER_UNIQUE_VIOLATION_WITHKEY`).**
- **Trigger:** the B-tree returns `-886` instead of `-670` when the hidden, deprecated parameter `print_key_value_on_unique_error` is set to yes (`btree.c:34586-34595`; `system_parameter.c:3161-3170`, default false). `has_errors_filtered_for_insert` checks only `-670` (`locator_sr.c:16925-16934`).
- **Effect when `-886` alone is filtered:**
  - With HA off, the batch path runs.
  - One duplicate aborts the whole batch's system operation (`load_server_loader.cpp:1050-1058`). The error is filtered, so the session continues and the other rows in that batch are lost silently.
  - `m_recdes_collected` is not cleared on that return, so a flush triggered mid-batch from `finish_line` would retry the same rows.
  - The `m_index_stats` already counted for rows before the failure are published by `stop_scancache`, which inflates the stats.
  - With HA on, the per-row `MULTI_ROW_INSERT` path inflates the stats as in F1.
- **Attribution:**
  - This is the attempt-1 N3 issue and is pre-existing for ordinary classes.
  - For partitions, base always routed rows one at a time with `SINGLE_ROW_INSERT`, so head extends the issue to partitions.
  - It is not introduced by this incremental fix.
- **Suggested fix:** in `has_errors_filtered_for_insert`, also match `ER_UNIQUE_VIOLATION_WITHKEY`.
- **Evidence:** level 2.

### Cleared risks
- Restarted B-tree traversal counting stats twice: cleared by the `is_first_try` guard.
- Undo of the logically logged insert reverting the stats a second time: cleared by SF2.
- The `is_unique()` guard in `stop_scancache` misfiring on zero stats: cleared.
- `LOG_IS_PAGELESS_RCVINDEX` and `RCV_IS_LOGICAL_LOG` both include `RVBT_MVCC_INCREMENTS_UPD`, so a pageless record does not break page-LSA handling.

### Rejected hypotheses
- "`SINGLE_ROW_INSERT` changes the duplicate-check timing or the tolerance for multiple visible objects." Rejected: that behavior is `MULTI_ROW_UPDATE` only (`btree.c:32916, 34656`).
- "The stats undo record sits inside a nested system operation that commits." Rejected: the stats are logged in the root-fix callback, outside any split system operation.
- "The no-logging-index loader option skips the stats logging." Rejected: `no_logging_index` applies only to index builds (`btree_load.c`), not to `locator_insert_force`.

### Suggested probes (coordinator, debug build of head `ca127dd6ed`)
1. **Re-run the F1 probe on head.** Load `to__p__p1` and `tn` with `--error-control-file` containing `-670`. Expect `COUNT(*)` = 1000 and `SHOW INDEX HEADER` Num_oids/Num_keys = 1000/1000 for both. Expect `checkdb -S` to exit 0, with no `-699` on `tn`.
2. **Partial-row abort.** Use `CREATE TABLE t2 (id INT PRIMARY KEY, u INT UNIQUE, w INT UNIQUE)` and a range-partitioned copy loaded into one partition.
   - Input: 1000 good rows, then 10 rows with a new `id` but a duplicate `u` (PK insert succeeds, a later index fails), then 10 rows with a duplicate `id`, then 10 rows with a new `id`, `u` NULL and a duplicate `w` (tests the null count).
   - Confirm the index order with `SHOW INDEX`.
   - Expect every unique index header to equal the full-scan counts (`COUNT(*) WHERE id IS NOT NULL`, `COUNT(u)`, nulls = `COUNT(*) - COUNT(u)`), and `checkdb -S` to exit 0.
3. **Direct check of SF1.** Attach `gdb -p <cub_server> -batch -ex 'dprintf btree_rv_update_tran_stats,"undo\n"' -ex c` during probe 2. Expect hit count = Σ over failed rows of the unique indexes counted before the failure. Save the output to an evidence file.
4. **Rollback.** Use `-670` plus a small `--periodic-commit` or batch size, with an unfiltered error in a later batch so the session aborts. Expect committed batches' stats to equal their rows and the aborted batch to contribute 0.
5. **Restart.**
   - (a) `kill -9` the server right after probe 1 commits, restart, and re-check the headers and `COUNT(*)`.
   - (b) `kill -9` in the middle of a long `-670` load, so the transaction becomes a loser. Restart, then compare the headers with full-scan counts and run `checkdb -S`.
6. **Optional performance check (release build).** Compare base and head on an ordinary table with 3 unique indexes and `-670` filtered: log bytes from `SHOW LOG HEADER` append LSA before and after, plus wall time. This measures the extra per-row stats records.

### Coverage and budget
- **Coverage:** complete for the incremental hunk and invariants I1-I4 at the source level. Execution evidence is missing. SF1 has only indirect level-5 support from base, so probes 1-3 are the cheapest checks that could refute it.
- **Budget:** about 38 tool calls, within the target.
