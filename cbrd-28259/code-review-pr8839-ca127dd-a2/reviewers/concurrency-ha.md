# Concurrency + HA review, attempt 2, PR #8839 (CBRD-28259)

## Verdict

**No defect found in the ca127dd6ed delta.** Source evidence is level 3 for all four assigned invariants. The one execution result I can cite, from attempt 1, covers a single-index partition on base and is level 5 for that case only.

The safety fact holds by source argument: the per-row unique-stats undo record reverts the in-memory transaction stats on sysop abort. It stays unproven by execution on head, and the probes below close that gap.

## Pinned identity

- `git rev-parse HEAD` = `ca127dd6ed8299fe5844b3c47ffc44c6d8f1cfc1`, and the checkout is clean.
- `gh-pr-info` reports PR #8839, state OPEN, `headRefName` `CBRD-28259`, `baseRefName` `develop`, `headRefOid` equal to the pinned head.
- `git diff 7bfcaf7c8c ca127dd6ed` touches only `src/loaddb/load_server_loader.cpp` and `src/loaddb/load_server_loader.hpp`.
- I ran no builds, no databases and no probes, and wrote no files.

## Inspected paths

- `src/loaddb/load_server_loader.cpp`: `flush_records` (966-1075), `start_scancache` (1391), `stop_scancache` (1413).
- `src/loaddb/load_session.cpp`: `load_task::execute` (136-215) and `session::wait_for_previous_batch` (311).
- `src/loaddb/load_worker_manager.cpp`, `src/loaddb/load_error_handler.cpp`.
- `src/transaction/locator_sr.c`: `locator_insert_force` (6836), `locator_add_or_remove_index_internal` (10197, op_type read at 10334), `has_errors_filtered_for_insert` (16925).
- `src/storage/btree.c`: `btree_insert_internal` (32845), `btree_fix_root_for_insert` (33023; stats update at 33118-33180), `btree_fix_root_for_delete` (36604), `btree_rv_update_tran_stats` (23346).
- `src/storage/btree_load.c:1098` (`btree_rv_mvcc_save_increments`), `src/storage/btree_unique.cpp`.
- `src/storage/heap_file.c:6892-6945` (`heap_scancache_start_modify`) and `7100-7170`.
- `src/transaction/log_tran_table.c`: `logtb_tran_update_unique_stats` (3894-3931), `logtb_tran_find_btid_stats` (3824), `logtb_tran_create_btid_unique_stats` (3647), `logtb_tran_update_all_global_unique_stats` (4007), `logtb_complete_mvcc` (4613), `logtb_get_global_unique_stats_entry` (5396), `logtb_update_global_unique_stats_by_delta` (5546).
- `src/transaction/log_manager.c`: `log_append_undo_crumbs_internal` (2418), `log_sysop_abort` (4259), `log_sysop_attach_to_outer` (4343), `log_rollback` (7993), `log_rollback_record` (7777), `log_update_global_btid_online_index_stats` (11208).
- `src/transaction/log_recovery.c:285`, `src/transaction/recovery.c:530`, `src/transaction/recovery.h:308-312`.
- `src/transaction/replication.c`: `repl_log_insert_internal` (461-500), `repl_log_abort_after_lsa` (814).
- `src/transaction/lock_manager.c:7273`.
- `src/storage/btree.h:52-65`.

## Shared challenge question

**Answer: yes by source argument, no for execution on head, and nothing else of consequence changes.**

**Unique statistics are exact after filtered failures (level 3, source only).** I did not execute this.

- `SINGLE_ROW_INSERT` makes `locator_add_or_remove_index_internal` pass `unique_stat_info = NULL` (`locator_sr.c:10334-10341`).
- `btree_fix_root_for_insert` then sends the increment to the transaction's own stats, not the scan cache (`btree.c:33153-33169`), and logs a page-less undo record, `RVBT_MVCC_INCREMENTS_UPD`, with the negated deltas (`log_tran_table.c:3919, 3926`).
- This happens before the leaf duplicate check, inside the per-row sysop. `is_first_try` (`btree.c:33069`) guarantees one increment per `btree_insert` call, so a restarted traversal cannot double-count.

**Sysop abort reverts exactly that row.**

- `log_sysop_abort` sets `tdes->state = TRAN_UNACTIVE_ABORTED` and calls `log_rollback` down to the sysop parent LSA (`log_manager.c:4282-4295`).
- `log_rollback` reaches the `LOG_UNDO_DATA` case (7993+), then `log_rollback_record`.
- `RCV_IS_LOGICAL_LOG` is true for this rcvindex (`recovery.h:308-312`), so `log_rollback_record` takes the special `RVBT_MVCC_INCREMENTS_UPD` branch (`log_manager.c:7777`). It calls the undo function directly and writes no compensation.
- The undo function is `btree_rv_update_tran_stats` (`recovery.c:530-533`, `btree.c:23346`), which calls `logtb_tran_update_unique_stats (..., false)` on the current worker's own tdes. That reverts the in-memory transaction stats.
- The btree undo of a successful index insert does not touch stats. `btree_fix_root_for_delete` returns early for `BTREE_OP_DELETE_UNDO_INSERT` (`btree.c:36708-36741`), and `btree.c:33118` states that stats are reverted by the undo logs. So there is no double revert.
- A first-index success followed by a later unique-index failure is therefore net zero for both indexes. Each index's increment has its own undo record in the same sysop, and the sysop's btree and heap records are undone logically.
- Earlier rows' records have LSAs at or below the sysop's parent LSA, so their stats survive.
- The later transaction-level undo skips an aborted sysop. `LOG_SYSOP_END_ABORT` falls into the "jump to last parent" branch of `log_rollback` (`log_manager.c:8174-8177`), so an aborted row's record is not undone a second time.

**No double count between scan-cache stats and transaction stats.**

- `start_scancache` still allocates `m_index_stats` through `heap_scancache_start_modify` with `MULTI_ROW_INSERT` (`load_server_loader.cpp:1402`, `heap_file.c:6917-6935`).
- The only writers of that map on the insert path are the `MULTI_ROW_*` branches at `locator_sr.c:10334-10337`. With `SINGLE_ROW_INSERT` the map stays all-zero.
- `stop_scancache` publishes zero stats: `is_unique()` is `0 == 0 + 0` (`btree_unique.cpp:118`), and `logtb_tran_update_unique_stats` returns early when `is_zero()` (`log_tran_table.c:3935-3944`). No spurious `BTREE_SET_UNIQUE_VIOLATION_ERROR` fires.
- `insert_errors_filtered` is a session-level argument, so a scan cache never mixes the two modes.

**Commit, rollback and restart (level 3).**

- At commit, each worker reflects its net transaction delta into the global stats hash (`logtb_complete_mvcc` calls `logtb_tran_update_all_global_unique_stats`, `log_tran_table.c:4645`, 4007).
- That update runs under the entry mutex from `logtb_get_global_unique_stats_entry` (`log_tran_table.c:5396-5440`). It logs `RVBT_LOG_GLOBAL_UNIQUE_STATS_COMMIT` with absolute redo values, in the same order as the update.
- `RVBT_MVCC_INCREMENTS_UPD` is undo-only and a no-op in restart recovery (`log_recovery.c:285`), so a crash leaves no residue. Uncommitted workers never reached the global stats, and committed ones carry absolute redo values.
- A non-filtered error aborts the whole worker transaction (`load_session.cpp:177-181`). Its transaction stats are discarded with the abort.

**What else `SINGLE_ROW_INSERT` changes on this path.**

- Unique-check timing is unchanged. The unique check is inline at the leaf for both modes.
- OOS, locking and logging of heap and btree records are unchanged. The one added log record is described under invariant 4.
- Replication items and their LSAs are unchanged (see invariant 3).

## Invariants checked

**1. Concurrent workers committing into the same class, `-670` filtered: global stats exact. Level 3 (source).**

- Each batch gets its own worker tdes via `logtb_assign_tran_index` (`load_session.cpp:151`). Each tdes has its own `log_upd_stats` hash, mutated only by its worker thread, so there is no cross-thread race on transaction stats.
- Commits are ordered by `wait_for_previous_batch` (`load_session.cpp:185`) and are additionally serialized per btid by the global-stats entry mutex. The `by_delta` read-modify-write and its log append happen under that mutex (`log_tran_table.c:5546-5640`).
- Global-stats creation never takes the mutex while holding the root latch. `logtb_tran_create_btid_unique_stats` does not read global stats (`log_tran_table.c:3647-3715`).
- Appending the undo record while holding the btree root latch is the same pattern as every ordinary single-row INSERT.
- There is no execution evidence for this invariant.

**2. Sysop abort reverts exactly that row, including a partially inserted row. Level 3 (source), plus level 5 on base for one case.**

- The abort sequence is the chain described under the shared question.
- Attempt-1 table, base `7bfcaf7c8c`: a partition with 10 filtered duplicates showed header 1000/1000 and `COUNT(*)` 1000. Base used `SINGLE_ROW_INSERT` there, so this is real execution evidence of the same revert mechanism for a one-index first-index failure.
- The multi-index, first-succeeds/second-fails case and the head build are unexecuted.

**3. HA: unchanged in kind, op_type unchanged without filtered errors. Level 3 (source).**

- `row_op_type = insert_errors_filtered ? SINGLE_ROW_INSERT : op_type` (`load_server_loader.cpp:1011`). With no filtered errors, `op_type` stays `MULTI_ROW_INSERT` on both the HA per-row path and the batch path.
- Replication items do not depend on op_type. `repl_log_insert` is called at `locator_sr.c:~10492-10497` on `index->type == BTREE_PRIMARY_KEY` (guard at `locator_sr.c:~10467`), with no op_type reference.
- For `RVREPL_DATA_INSERT`, the item's LSA is `tdes->repl_insert_lsa` (`replication.c:461-465`). It is set only when an `RVHF_INSERT` or `RVHF_MVCC_INSERT` record is appended (`log_manager.c:2352, 2682`). The extra `RVBT_MVCC_INCREMENTS_UPD` records, appended afterwards, do not move it. They also set no `repl_*_lsa`.
- `repl_log_abort_after_lsa` (`replication.c:814`, called from `log_sysop_abort`, `log_manager.c:4280-4283`) marks records with `lsa > sysop parent LSA` as `DONT_NEED_FLUSH`. A failed row's heap-insert LSA lies inside the aborted sysop and so is above the parent. Earlier rows' LSAs are below the parent. Neither depends on op_type.
- Readers of op_type or `BTREE_IS_MULTI_ROW_OP` reached from `locator_insert_force` to `btree_insert` on this path:

  | Reader | Affected by the switch? |
  |---|---|
  | `locator_sr.c:10334` (picks the stats target) | Yes, intended |
  | `btree.c:33153` (stats destination) | Yes, intended |
  | `btree.c:32916, 32959, 32987, 35359, 34678` (`is_unique_multi_update`, `is_ha_enabled`) | No: guarded by `op_type == MULTI_ROW_UPDATE` |
  | `btree.c:35488, 36758-36764, 37541` | No: update/delete only |
  | `heap_file.c:6917` | No: called once at scan-cache start, with `MULTI_ROW_INSERT` |
  | `locator_get_partition_scancache` (`op_type`) | Not reached: `pruning_type == DB_NOT_PARTITIONED_CLASS` and `pcontext == NULL` |

- There is no deferred unique check on insert. Violations are raised at the leaf.
- HA applylogdb consumes replication data. `RVBT_MVCC_INCREMENTS_UPD` is already present in the log stream for every ordinary single-row DML, so no new record kind is introduced.
- For partitions the base used `SINGLE_ROW_INSERT` in the per-row path. Head uses it only when filtered. In HA without filtered errors it uses `MULTI_ROW_INSERT`, which is correct because any insert error is fatal there. Replication items are identical either way.

**4. Performance and contention for ordinary classes. Source/model only, no measurement.**

- Only loads with `-670` in the filter are affected. These already pay a sysop and a `locator_insert_force` per row.
- The change adds, per unique index per row, one `mht_get` on the transaction-local stats hash and one small undo-only prior-list node (`prior_lsa_alloc_and_copy_crumbs`, `prior_lsa_next_record`) under the global prior-list lock. It also adds about 3 BIGINTs plus a BTID plus a record header of log volume.
- Scan-cache counting no longer applies to these loads.
- The prior-list lock is the same global lock every log append takes. Concurrent loaddb workers contend on it slightly more.
- No regression is claimed. Default loads (HA off, no `-670`) still take the unchanged batch path.

## Safety facts

| ID | Fact | Evidence | Status |
|---|---|---|---|
| SF1 | The per-row `RVBT_MVCC_INCREMENTS_UPD` undo reverts the in-memory transaction stats on sysop abort, on the worker's own tdes. | Level 3 (full source chain above). Level 5 on base for one single-index partition case. | **Unproven on head** by execution. Probes P1 and P5 close it. |
| SF2 | The btree undo of an insert does not itself change stats, so there is no double revert. | Level 2-3: `btree.c:36708-36741` and `33118`. | Holds by source. |
| SF3 | With `SINGLE_ROW_INSERT` the scan cache's `m_index_stats` stays zero and is published as a no-op. | Level 3: `locator_sr.c:10334-10341`, `btree_unique.cpp:112-122`, `log_tran_table.c:3935-3944`, `load_server_loader.cpp:1420-1442`. | Holds. |
| SF4 | Concurrent worker commits are serialized per btid and committed deltas are net of aborted rows. | Level 2-3: `log_tran_table.c:5396, 5546`, `load_session.cpp:185-187`. | Holds. |
| SF5 | Restart: `RVBT_MVCC_INCREMENTS_UPD` is a recovery no-op and the global stats come from absolute commit-time redo. | Level 2: `log_recovery.c:285`, `log_tran_table.c:5546`. | Holds. |

## Candidate findings

**None for the ca127dd6ed delta.** The F1 fix is correct by source.

## Source-only risks (not defects of this delta)

**R1 [P3, pre-existing, unproven, not a candidate for this PR].** `has_errors_filtered_for_insert` tests only `ER_BTREE_UNIQUE_FAILED` (`locator_sr.c:16925`).

- If a user filters another insert-time code, for example `-886` (`ER_UNIQUE_VIOLATION_WITHKEY`, raised when `print_key_value_on_unique_error=yes`) without also listing `-670`, the batch path (`locator_multi_insert_force`, `load_server_loader.cpp:1047-1065`) runs.
- A filtered failure there rolls back the whole batch sysop and `return`s. `m_recdes_collected` is not cleared, and the filtered error does not fail the session (`load_error_handler.cpp:76-82`, `160-171`). The batch's rows are dropped or re-attempted, and the multi-row stats collected in the scan cache are not reverted.
- This is identical on base and untouched by the PR. Next check: a load with only `-886` in the filter and `print_key_value_on_unique_error=yes` on base and head.

**R2 [info, unmeasured].** Log-volume and prior-list-lock overhead for `-670` loads with many unique indexes (see invariant 4). The next check is a measured load of several million rows and a few unique indexes with and without `-670`, workers greater than 1, comparing log bytes and wall time.

## Rejected hypotheses

- **`SINGLE_ROW_INSERT` with a non-null scan-cache `m_index_stats` trips an assertion.** The only readers are guarded by `MULTI_ROW_*` (`locator_sr.c:10334-10337, 10978-10981`), and `num_btids` is read only in `heap_file.c:6925-7160`.
- **The aborted row's stat increment survives because the undo record is skipped.** `log_can_skip_undo_logging` skips only for system-worker transactions outside a sysop, and the worker is an active transaction inside a sysop. The hidden server parameter `no_logging` (`log_No_logging`, `log_manager.c:2436`) would skip it, but that unsafe mode also prevents every heap and btree undo and is out of scope.
- **The no-change shortcut in `log_sysop_abort` (`tail_lsa <= parent`) leaves the stats incremented.** The increment and its undo record are appended consecutively. The heap insert record is logged first, so `tail_lsa` is above the parent whenever any stat was touched.
- **The extra log records shift the replication LSA.** Insert items use `repl_insert_lsa` set at heap-insert append, not `tail_lsa`.
- **`BTREE_IS_MULTI_ROW_OP` users elsewhere are touched.** The `query_executor.c` users are update/delete only and not on this path.
- **Online-index rollback (`log_manager.c:11245-11273`) interacts.** That stats-reflect function runs only for online-index btids at abort. Online-index inserts bypass the stats branch (`btree_is_online_index_loading`) and are independent of op_type.
- **`stop_scancache`'s `is_unique()` check could now fire.** The stats are all zero in the filtered path, so it cannot.

## Suggested probes for the coordinator

All on head `ca127dd6ed`, debug build, `-C` loaddb with an error control file containing only `-670`. For each probe, compare `SHOW INDEX HEADER` Num_oids/Num_keys/Num_nulls and `SELECT COUNT(*)` with a full-scan count (`WHERE v IS NOT NULL`). Run `cubrid checkdb -S` for ordinary tables, and `-i` per partition if the partition-level check is wanted. Use the `/proc/<pid>/exe` cub_server identity check from attempt 1.

- **P1 (partial-row case, ordinary and partition).**
  - Ordinary: `CREATE TABLE tm (id INT PRIMARY KEY, k INT UNIQUE, v VARCHAR(100))`. Load 1000 rows, then 10 rows with a fresh id and an existing k (first index succeeds, second fails), then 10 rows with an existing id and a fresh k (first index fails), then 5 fresh rows with `k NULL`. Repeat with the index definition order swapped, since index order in classrepr may differ.
  - Partition: `CREATE TABLE tp (id INT, k INT, w INT, PRIMARY KEY (id,k), UNIQUE (k,w)) PARTITION BY RANGE (k) ...`, loading `tp__p__<n>` with rows of a fresh `id`, an existing `k` and an existing `w`.
  - Expected: every index header equals the loaded row count, `Num_oids == Num_keys + Num_nulls`, and `COUNT(*)` equals the full-scan count.
- **P2 (concurrency).** Set `loaddb_worker_count` to 4 or more and a small batch size. Place duplicates in different batches, including a duplicate of a key committed by an earlier batch, plus within-batch duplicates. Run repeatedly, and expect exact headers every time. Which duplicate survives may vary by schedule, which is pre-existing semantics.
- **P3 (rollback).** Use a single-batch load with filtered duplicates followed by a non-filtered error, such as a NOT NULL or domain violation. The headers must equal the pre-load values.
- **P4 (restart).** After P1, stop and start the server and recheck. Then run a second load, send `kill -9` to `cub_server` immediately after it prints the committed count, restart and recheck (this exercises redo of `RVBT_LOG_GLOBAL_UNIQUE_STATS_COMMIT`), and run `checkdb -S`.
- **P5 (decisive for SF1, optional).** gdb-batch on the test server's `cub_server`: set a breakpoint on `logtb_tran_update_delta_hash_func` (`log_tran_table.c:~3968`) printing `unique_stats->btid` and `unique_stats->tran_stats`. Expected: the per-commit delta equals the committed row count for that batch and index. A second breakpoint on `btree_rv_update_tran_stats` should fire once per index attempted for each filtered row.
- **HA.** Not cheaply runnable, so source-only (invariant 3). If an HA pair is available, check master and slave header equality after P1.

## Coverage and budget

- **Coverage: complete** for the assigned source paths and invariants at source level. Execution evidence on head is absent, so SF1 stays unproven by execution.
- **Budget:** about 55 tool calls, inside the ~80 target. No files were written.
