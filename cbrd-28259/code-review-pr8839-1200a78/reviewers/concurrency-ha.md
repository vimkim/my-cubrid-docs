**Role: Concurrency + HA reviewer for CUBRID PR #8839 (CBRD-28259). Coverage: complete. One candidate finding (CH-1), proposed P2, source-proven but not yet run.**

## 1. Pinned identity
- Checkout `/home/vimkim/gh/cb/CBRD-28259-pr-8839` is clean. `HEAD` = `1200a78d99c76a1b2e68048578357675b6b7d8cb`. Its parent and the merge base are both `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`.
- `gh-pr-info` returned PR #8839, OPEN, base `develop`, head `CBRD-28259`, `headRefOid` equal to HEAD.
- The patch has 2 files (`load_server_loader.cpp`, `.hpp`, +7/-31). I read it in full.
- I did not read the root `AGENTS.md`. The assignment did not need it.

## 2. Inspected paths
- **Loader (all at HEAD):** `src/loaddb/load_server_loader.cpp` (register 336-440, `init` 649-690, `finish_line` 880-960, `flush_records` 965-1065, scancache 1394-1440), `load_session.cpp` (batch execution 120-200), `load_grammar.yy:215`.
- **Pruning and membership:** `src/query/partition.c` (`partition_load_uncached_pruning_context` ~4321-4470, `partition_check_record_for_partition` 4471-4560, `partition_prune_insert` ~4208, `partition_find_partition_for_record` ~4070, `partition_find_root_class_oid`, `partition_load_pruning_context`).
- **Locator:** `src/transaction/locator_sr.c`
  - `locator_insert_force` 6836-7260, pruning block 6878-6957
  - `locator_add_or_remove_index_internal` ~10190-10520
  - `locator_multi_insert_force` 16766-16930
  - the applier path (`locator_force_for_multi_update`, `xlocator_repl_force`) near 9300
- **Heap and OOS:** `heap_file.c` (`heap_scancache_start_modify`, `heap_get_class_partitions`, `heap_insert_logical` 26890-27080, `heap_alloc_new_page`, `heap_rv_postpone_append_pages_to_heap`), `heap_oos.cpp` (`heap_oos_finalize_record`).
- **Locks:** `lock_manager.c` (`lock_object` TT_LOADDB branch ~7265-7310, `lock_subclass` 8889, `lock_has_lock_on_object` 9959), `lock_table.c` compatibility matrix.
- **B-tree and statistics:** `btree.c` (`btree_insert_internal` 32845, `btree_fix_root_for_insert` ~33040-33176, duplicate checks ~34585-34680), `btree_unique.cpp`, `log_tran_table.c` (unique-stats update), `recovery.c:530`, `query_aggregate.cpp:2005-2060`, `xasl_generation.c:4690-4730`.
- **HA and replication:** `replication.c` (`repl_log_insert_internal`, `repl_log_abort_after_lsa`), `log_manager.c` (sysop abort 4259-4300, `repl_insert_lsa` 2352), `log_applier.c:5890-5940`, `locator_cl.h:54-62`.
- **History:** `68a9c7766f^` and `68a9c7766f` diff, `ef12ae8ce7` (CBRD-27441), `276d0eb9dc` (CBRD-23315, origin of the row path).
- **PR context:** the PR body and the Greptile review comment on the PR.

## 3. Invariants checked
I1. Every row inserted for a partition target is in the correct partition. This must hold without insert-time pruning.
I2. The locking contract holds: worker batches borrow the session's BU lock, and nothing the removed pruning took is missing.
I3. The `locator_multi_insert_force` assumptions hold for a partition heap: BU lock, bulk logging, `m_index_stats`, OOS destination.
I4. The replicated class name and OID, and the repl-record lifetime, are the same as in the base for HA.
I5. Per-btree unique statistics match the actual entries after each insert path.
I6. Concurrent workers, concurrent sessions and concurrent DDL do not break I1-I5.

## 4. Safety facts (evidence levels per the contract)

**Locks and concurrency (levels 2-3)**
- **F-L1 (level 3).**
  - Each loaddb batch is its own worker transaction (`load_session.cpp:151` `logtb_assign_tran_index`, commit at `:187`), committed in order.
  - The BU lock is acquired once, in the session transaction, at class registration (`xlocator_find_class_oid(..., BU_LOCK)` in `locate_class`).
  - Workers borrow it: `lock_has_lock_on_object` and `lock_object` map `TT_LOADDB` threads to the connection's tran index (`lock_manager.c:9975-9984` and the branch at ~7265).
  - For a partition target, `m_scancache.node.class_oid` is the partition itself. `has_BU_lock` (`load_server_loader.cpp:974`) is true in all cases, as for ordinary classes. This is the same expression as in the base, so there is no change.
- **F-L2 (level 3). The removed per-row pruning provided no lock that is now missing.**
  - In base, the only lock call in the pruning block was `lock_subclass(IX)` on the partition and, through it, IX on the root (`locator_sr.c:6893-6896`).
  - It is guarded by `has_BU_lock && lock_has_lock_on_object(&real_class_oid, BU)`. For loaddb that guard is always true, so the call was dead.
  - `heap_insert_logical` takes no IX lock when `is_bulk_op` is set (`heap_file.c:26971-26981`).
  - A `TT_LOADDB` thread asking `lock_object` for IX would hit `assert(false)` and `LK_NOTGRANTED` (`lock_manager.c:7292-7301`). Workers therefore must not need other locks.
  - The root class was never locked in either version.
- **F-L3 (level 2).** BU conflicts with IS, S, IX, SIX, X and SCH-M, and is compatible with BU, SCH-S and NULL (`lock_table.c`).
  - Other readers and writers of the partition wait for the session.
  - Any DDL that changes the loaded partition's own definition needs SCH-M on it and waits for the session.
  - DDL on other partitions of the same root proceeds. It does not change the loaded partition's own range or list values.
  - Two loaddb sessions into one partition both hold BU. This is the same as for ordinary classes.
- **F-L4 (level 2). `locator_multi_insert_force` assumptions hold for a partition heap.**
  - The partition is an ordinary `FILE_HEAP` with its own HFID.
  - `heap_scancache_start_modify(..., MULTI_ROW_INSERT)` builds `m_index_stats` from the partition's own classrepr indexes (`heap_file.c:6925-6945`).
  - `heap_alloc_new_page`, `heap_log_postpone_heap_append_pages` and the postpone handler depend only on `hfid` and `class_oid`. There is no partition-specific branch.
  - The `assert (pruning_type == DB_NOT_PARTITIONED_CLASS && HA_DISABLED ())` at `locator_sr.c:16792` is satisfied.
- **F-L5 (level 3).**
  - `m_pcontext`, `m_scancache` and `m_recdes_collected` are per `server_object_loader`, one per worker. Nothing is shared.
  - Unique statistics are per btid and per worker transaction, merged by delta at commit.
  - The same pattern exists for ordinary classes and for the base partition path.
- **F-L6 (level 2).** OOS values go to the partition's OOS file on both paths.
  - Multi path: `heap_oos_finalize_record(class_oid = partition)` at `locator_sr.c:16802`.
  - Row path: `locator_finalize_oos_record(&real_class_oid)` at `locator_sr.c:6942`, where `real_class_oid` equals the partition.
  - The record's rep id is the partition's, because `m_attrinfo` is started on the partition. `partition_find_partition_for_record` only rewrites the rep id when `class_oid != partition`, which is not the case here.

**HA and replication (levels 2-3)**
- **F-H1 (level 3).** `pruning_type` is consumed only in the pruning block of `locator_insert_force` (`locator_sr.c:6878`).
  - Replication items come from `locator_add_or_remove_index_internal`: `repl_log_insert(class_oid = &real_class_oid, ...)` at `locator_sr.c:10473-10498`. The class name is `heap_get_class_name(class_oid)` in `repl_log_insert_internal`.
  - Before and after this PR, `real_class_oid` equals the partition (`COPY_OID` at the start of the function, and pruning returned the same partition). The replicated class name, instance OID, key and LSA are identical.
  - OOS repl items use the same `class_oid`.
  - The LSA comes from RVHF_INSERT or RVHF_MVCC_INSERT (`log_manager.c:2352`). `is_bulk_op` is the same in both versions because `HAS_BU_LOCK` is passed in both.
- **F-H2 (level 3).** `log_sysop_abort` calls `repl_log_abort_after_lsa` (`log_manager.c:4283`). A rolled-back row's repl items therefore get `LOG_REPL_DONT_NEED_FLUSH`. This is unchanged and independent of op_type.
- **F-H3 (level 2).** The slave applier resolves the class by the logged name and calls `sm_partitioned_class_type`.
  - It applies a partition with `LC_FLUSH_INSERT_PRUNE_VERIFY` (`log_applier.c:5918-5933`, `locator_cl.h:54-57`). That path re-checks membership (`ER_INVALID_DATA_FOR_PARTITION`).
  - The applier does not depend on how the master routed the row. A master-side membership gap would stop the applier, so the `finish_line` check is the master's only guard.
- **F-H4 (level 2).** CDC/flashback supplemental logging is keyed by `class_oid` only (`check_supplemental_log`, `heap_file.c:3062`), not by `pruning_type`. See R-1 for the multi-path effect.

**Partition membership (levels 2-3)** — detail in section 7.

**Unique statistics (level 3)** — see CH-1.

## 5. Candidate findings

### CH-1 (proposed P2): filtered unique violations on a partition inflate committed unique statistics
This was derived from source and is not yet reproduced.
- **Statement.** With `--error-control-file` ignoring `-670` (ER_BTREE_UNIQUE_FAILED), `has_errors_filtered_for_insert` is true and `flush_records` uses the row path.
  - That path now calls `locator_insert_force(..., op_type = MULTI_ROW_INSERT, &m_scancache, ...)` for partitions too (`load_server_loader.cpp:1006-1016`).
  - A duplicate-key row increments the in-memory `m_scancache.m_index_stats` before the duplicate is detected.
  - `log_sysop_abort` undoes the heap and index entries but not that in-memory increment.
  - `stop_scancache` (`load_server_loader.cpp:1410-1430`) publishes the stats with `logtb_tran_update_unique_stats(..., true)`. Committed `num_keys` and `num_oids` of the partition's unique btree are one too high per filtered duplicate row.
- **Source argument.**
  1. `locator_sr.c:10334-10337`: for `MULTI_ROW_INSERT`, `unique_stat_info` is `&scan_cache->m_index_stats->get_stats_of(btid)`. For `SINGLE_ROW_INSERT` it is NULL.
  2. `btree.c:33117-33162` (`btree_fix_root_for_insert`, runs first): for a unique btree it does `(*insert_helper->unique_stats_info) += incr`, where `incr` is `insert_key_and_row()`. This happens before the leaf is searched.
  3. `btree.c:34585-34602` and `34663-34675`: the duplicate check afterwards returns `ER_BTREE_UNIQUE_FAILED` with no revert. The only revert in this function is for `MULTI_ROW_UPDATE`, at `btree.c:32962-32980`.
  4. If a later unique index fails, earlier unique indexes of the same row keep their increments too.
  5. `btree_unique_stats::is_unique()` is `rows == keys + nulls` (`btree_unique.cpp:118`). Equal key and row increments pass it, so the check in `stop_scancache` does not catch this.
  6. Base partition path: `row_op_type = SINGLE_ROW_INSERT`. The stats go through `logtb_tran_update_unique_stats(..., true)` (`btree.c:33164-33176`) with an undo record. Undo of `RVBT_MVCC_INCREMENTS_UPD` is `btree_rv_update_tran_stats` (`recovery.c:530-534`), applied by the row's sysop abort. That was correct.
- **How the PR introduces it.** The PR removes `const int row_op_type = pruning_type == DB_NOT_PARTITIONED_CLASS ? op_type : SINGLE_ROW_INSERT`.
  - The row path has passed `MULTI_ROW_INSERT` for ordinary classes since 2019 (`276d0eb9dc`, CBRD-23315). So this is an old defect for ordinary classes that the PR extends to partitions.
  - The comment at `load_server_loader.cpp:1008`, "we disable the unique optimization", is misleading. The code does not disable it.
- **Impact.**
  - `SELECT COUNT(*) FROM t` with a unique index uses these stats. `btree_get_unique_statistics_for_count` is read at `query_aggregate.cpp:2036`, and the optimization is enabled at `xasl_generation.c:4693-4716`. The result can be too large, permanently.
  - SA-mode `checkdb` compares heap oids with the stats (`locator_sr.c:12707-12750`) and reports an inconsistency.
  - Under HA, master statistics diverge from the slave. The slave applies rows itself and stays correct.
  - The data rows are correct.
- **Fix direction.**
  - In the row branch, use `SINGLE_ROW_INSERT` when `insert_errors_filtered`. In HA-only mode an unfiltered duplicate fails the whole load, so `MULTI_ROW_INSERT` is fine there. This also repairs ordinary classes.
  - Alternatively, snapshot and restore the per-row `m_index_stats` on a failed row.
  - Update the comment.
- **Evidence level.** 3. It is a complete path argument, with no runtime evidence yet. Probe A below is the decisive check.
- **Disproof attempts (none succeeded).**
  - I grepped every `unique_stats_info` user in `btree.c`. There is no revert for `MULTI_ROW_INSERT`.
  - `locator_insert_force` error paths do not touch `m_index_stats`.
  - `stop_scancache` does not detect it.
  - The PR's own test ("-670 ignored, only the duplicate rows dropped") checks rows, not statistics.
- **Provenance.** I derived the mechanism from `btree_fix_root_for_insert` before I read the Greptile comment on the PR. That comment makes the same claim and agrees with my reading.
- **Coordinator replay status.** Pending (Probe A).

### CH-2 (P3, cleanup)
- `load_server_loader.cpp:405-431` takes BU on every partition of a root class with the comment "before any worker routes a row to a child heap". After this PR no code routes rows.
- It was already dead in the base, because `finish_line` rejects every row for a root class with `-1395` (`:903`). It still takes BU on all partitions and then fails the load.
- The comment and rationale are stale. This is not a correctness issue. The locks are harmless but over-broad. Consider removing or rewording them in a follow-up. This ties to the PR's own note about future root-class loading (CBRD-23296).

## 6. Cleared risks and rejected hypotheses
- **R-1 (unverified risk, P3, not a finding).** CDC/flashback behavior for partitions changes on the multi path.
  - In HA-off, no-filter mode, partition batches now use `LC_FORCE_FLAG_BULK_LOGGING` page logging (`locator_multi_insert_force`, `locator_sr.c:16850-16860`).
  - There, `heap_log_insert_physical` is skipped. `supp_redo_lsa` stays NULL, so no supplemental INSERT record is appended (`heap_file.c:27010-27019`, `27071-27076`).
  - Base partitions used per-row logging and did emit supplemental records. This matches ordinary tables, which already behave this way. I found no CDC gating in loaddb.
  - It is unknown whether the CDC owners accept this. Probe C is optional.
- **Rejected: "the removed per-row pruning took IX on the root or the partition".** Dead under BU (F-L2).
- **Rejected: "`m_pruning_type` was needed for correctness".** It was only consumed by the removed code, which never routed a row anywhere. Rows for a root class never reached `flush_records`. The removed classification was also wrong for a root class with one superclass. `partition_find_root_class_oid` returns the superclass, so it was classified `DB_PARTITION_CLASS`. That case is now unreachable.
- **Cleared: HA repl records.** Class name, OID and key are identical before and after (F-H1). Aborted rows are dropped (F-H2).
- **Cleared: function-index predicates.** Base passed per-partition cached `func_preds`. Now they are NULL, so the key is computed per row. This is correct and only slower. Ordinary classes already do this.
- **Cleared: `op_type` effects.** `op_type` is used only for unique-stat selection in `locator_add_or_remove_index`. Switching back to `SINGLE_ROW_INSERT` (the CH-1 fix) is safe: `m_scancache`'s non-NULL `m_index_stats` is simply unused.
- **Cleared: `m_scancache` hfid and class OID.** `locator_insert_force` copies `real_hfid` and `real_class_oid` back to `m_scancache.node`. These equal the old values, because there is no pruning.
- **Cleared: unique-index scope.**
  - Each partition has its own btree and its own stats. There is no cross-partition global unique index.
  - Cross-partition uniqueness depends on membership, which is checked (section 7).
  - CUBRID's grammar has no subpartitions (no `SUBPARTITION` token in `csql_grammar.y`), so heaps are one level deep.

## 7. Shared challenge question: independent answer

Can any row reach a heap or index other than the correct partition's, be inserted without a membership check, or leave unique statistics inconsistent?

**Wrong heap or index (level 3).**
- All inserts go to `m_scancache.node.hfid` and `m_scancache.node.class_oid` (`load_server_loader.cpp:1013, 1045`). That is the target class, resolved and BU-locked at registration.
- Indexes come from `heap_attrinfo_start_with_index(class_oid = target)`, which are the partition's own local btrees.
- No code path remains that changes the destination.

**Membership coverage by return value of `partition_load_uncached_pruning_context` (`partition.c:4321-4470`):**

| Return | Meaning | What `finish_line` does |
|---|---|---|
| `DB_PARTITION_CLASS` | The class has exactly one superclass, the superclass is partitioned, and the class is in its list. | `m_pcontext_loaded` is true. `partition_check_record_for_partition` runs for every collected row (`:910-921`). Collected rows are a subset of rows that passed it, including OOS-key rows, because the record is passed as `pending`. |
| `DB_PARTITIONED_CLASS` | Root class. | Every row fails with `-1395` (`:903`). Error-filtered rows are dropped, not collected. |
| `DB_NOT_PARTITIONED_CLASS` | The class has `!= 1` superclasses, or the superclass is not partitioned, or it is a root with zero partitions. | No membership notion. Rows go to the class's own heap. In the base the same happened. Not reachable for a real partition, which has exactly one superclass (the base would have mis-routed it too). |
| Error | Definition unreadable, or not in the list, or hash count `!= size`. | `m_session.fail()` and no batch is started (`:664-672`). |

- Check semantics: range and list rows are checked against the selected partition's own `[min,max)` or list values (`partition.c:4499-4506`). Hash rows run the full hash and compare with the selected partition.
- **Window between definition read and insert.**
  - The partition's own definition cannot change while its BU is held (F-L3).
  - Hash resize can only complete after SCH-M on every partition. A resize in progress at `init()` is caught by the count-versus-size check (`partition.c:4419`) and fails the load.
  - Definitions are re-read per batch. Batches are separate transactions, but the session's BU outlives them.
  - The removed insert-time check used the shared partition cache and was redundant with this.
- **Remaining assumption.** `init()` reads the root definition without a lock on the root class (documented design from CBRD-27441, unchanged). The PR neither widens nor narrows it.

**Unique stats.** Inconsistent in the filtered-duplicate case (CH-1). The multi path with no filter fails the whole load on a duplicate, which is rolled back and harmless. Stats are keyed by the partition's btid. Nothing else spans partitions.

## 8. Unresolved questions and cheapest decisive checks
- **U1.** Does CH-1 reproduce on HEAD but not on base for partitions, and does it also reproduce for ordinary classes on both? Run Probe A.
- **U2.** Do CDC owners accept that bulk-logged partition loads emit no supplemental INSERT records (R-1)? Run Probe C, or ask them. Ordinary tables already behave this way.
- **U3.** HA end-to-end: replication-log equality is established from source (F-H1 to F-H3). A run would confirm it but is not required for a verdict.

## 9. Requested coordinator runtime probes

**Probe A (CH-1, required).**
- *Environment:* debug build of HEAD, and of base `7bfcaf7c8c`. CS mode, `ha_mode` off.
- *Schema:*
  ```
  CREATE TABLE tp (id INT PRIMARY KEY, v INT)
    PARTITION BY RANGE (id) (PARTITION p0 VALUES LESS THAN (100), PARTITION p1 VALUES LESS THAN (200));
  CREATE TABLE tn (id INT PRIMARY KEY, v INT);   -- control, ordinary class
  ```
- *Data files:* one unloaddb text object file per class.
  - `tp_p0.obj`: `%class [dba.tp__p__p0] ([id] [v])`, then rows `1 10`, `2 20`, `2 21`, `3 30`, `3 31`, `4 40`.
  - `tn.obj`: the same rows for `[dba.tn]`.
  - Adjust to the PR author's existing test harness if the format differs.
- *Error control file:* `ign.txt` with the single line `-670`.
- *Load:* `cubrid loaddb -u dba -C --no-statistics -e ign.txt -d tp_p0.obj testdb` (add `--no-user-specified-name` if needed). Repeat for `tn.obj` into `tn`.
- *Checks:*
  - `SELECT COUNT(*) FROM tp PARTITION (p0);` Expected 4.
  - `SHOW INDEX HEADER OF tp__p__p0.pk_tp_id;` Expected `Num_oids=4, Num_keys=4, Num_nulls=0`. Failure (inflation) shows 6 and 6.
  - `SELECT COUNT(*) FROM tp;` Expected 4. Failure shows 6 if the unique-index count optimization applies.
  - Same checks on `tn`.
  - Optional: `cubrid checkdb -S testdb` (SA mode). Expected clean. Failure prints `ER_LC_INCONSISTENT_BTREE_ENTRY_TYPE4` or a stats mismatch.
- *Decision table:*
  - Base `tp` correct and HEAD `tp` inflated: CH-1 is a confirmed regression.
  - `tn` inflated on both: the old defect on ordinary classes is confirmed too, and the fix should be generalized.
- Keep the raw command output and exit statuses.

**Probe B (membership, optional replay of the PR's own tests).** On a RANGE partition `p0`: load rows that belong to `p0`, rows that belong to `p1` (expect `-1109`), and rows that belong to no partition (expect `-891`). Also load the root class (expect `-1395`). Do each with and without `-e`. Use enough rows (over about 8 MB retained) to force a flush inside `finish_line`. Include an OOS-valued partition-key row. Expected: only the invalid rows are dropped, and `checkdb` is clean.

**Probe C (CDC, optional).** Set `supplemental_log=1`. Load 1000 rows into `p0` with HA off and no `-e`. Compare the count of supplemental INSERT records for `tp` using the flashback or supplemental-log dump utility, on base versus HEAD. Expect fewer records on HEAD (bulk page logging), the same as for an ordinary table.

## 10. Coverage and budget
- **Coverage:** complete for the assigned scope (concurrency and BU locking, partition membership, HA, shared question).
- **Budget:** about 100 tool calls, read-only. No source modified, nothing built, no files created.
