# Track 2: Vacuum and MVCC. Structural defects and their effect on Active-Active

> 이 문서는 [제안서](proposal.md)의 부록 B이다. 범위: MVCCID, active set, 커밋 가시성, horizon, log-driven vacuum, ADR-0008 OOS 회수. `file:line` 인용의 정확성을 보존하기 위해 트랙 원문(영어)을 그대로 싣는다. 한국어 요약과 결정은 제안서에 있다.

> Space Lead 정정 (2026-12-13): 아래 V13의 B-tree 부분(V13b, `vacuum.c:3969-3984`)은 의도된 정책이며, 현재 코드 버그는 heap 페이지 무한 재시도(V13a)뿐이다. 트랙 원문은 보존하며, 분류는 [제안서 9.3절](proposal.md#93-phase-0-분류-정정)이 우선한다.

- Status: COMPLETE (2026-12-13, Asia/Seoul)
- Source: CUBRID develop `dd84074ab80659cbc9300d01b36803c032a7a06c` (CUBRID `develop` worktree). Read-only. Nothing was built or run.
- Herdr: Space w32N (cubrid-storage-aa-redesign), tab w32N:t3 (vacuum). Work-tracker #1258.
- Labels: **CONFIRMED** means I read the code at the cited lines. **INFERRED** means I reasoned it from that code and did not observe the behavior at runtime. Every file:line refers to `dd84074ab8`.
- AA models. **(a)** shared or disaggregated storage AA (RAC, PolarDB, Aurora style). **(b)** shared-nothing multi-master (logical replication or consensus). **(c)** extend current HA (copylogdb and applylogdb).
- Phases. **A**: incremental, keeps disk and protocol compatibility. **B**: major version with breaking formats. **C**: AA runtime and coordination.

---

## 1. Scope and files read

### Engine source (develop @ dd84074ab8)

| Area | Files and symbols read |
|---|---|
| MVCC table | `src/transaction/mvcc_table.hpp` (whole), `src/transaction/mvcc_table.cpp` (whole: `build_snapshot`, `compute_oldest_visible_mvccid`, `complete_mvcc`, `complete_sub_mvcc`, `get_new_mvccid`, `update_global_oldest_visible`, `share_lowest_visible`, `rv_reactivate_mvccid`) |
| Active set | `src/transaction/mvcc_active_tran.hpp` (whole), `mvcc_active_tran.cpp` (`copy_to`, `is_active`, `set_bitarea_mvccid`, `cleanup_migrate_to_long_transations`, `long_tran_max_size`) |
| Visibility | `src/transaction/mvcc.h` (`MVCC_REC_HEADER`, macros), `src/transaction/mvcc.c` (`mvcc_is_id_in_snapshot`, `mvcc_is_active_id`, `mvcc_satisfies_snapshot`, `mvcc_satisfies_vacuum`), `src/storage/storage_common.h:188,341-370` (MVCCID type) |
| Transaction end | `src/transaction/log_manager.c` (`log_commit_local` 5585+, `log_abort_local` 5723+, `log_change_tran_as_completed` 5111+, `log_complete` 6104+), `src/transaction/log_tran_table.c` (`logtb_get_current_mvccid`, `logtb_is_active_other_mvccid`, `logtb_get_mvcc_snapshot`, `logtb_invalidate_snapshot_data`, `logtb_update_global_unique_stats_by_delta`), `src/transaction/locator_sr.c:15133,15614` |
| Log side of vacuum | `src/transaction/log_append.cpp:1354-1500` (`prior_update_header_mvcc_info`, `prior_lsa_next_record_internal`), `src/transaction/log_record.hpp:195-237`, `src/transaction/log_lsa.hpp:38-43`, `src/transaction/log_page_buffer.c:2026-2027, 6310-6440` (archive removal), `src/transaction/log_recovery.c:4263-4305`, `src/transaction/log_recovery_redo.hpp:401` |
| Vacuum | `src/query/vacuum.c`: data structures 86-193, 470-503; `xvacuum` 1003-1130; `vacuum_boot` 1352-1420; `vacuum_heap` 1568-1675; `vacuum_heap_page` 1691-1800; `vacuum_heap_record_insid_and_prev_version` 2432+; `vacuum_heap_record` 2607-2847; `vacuum_heap_commit_oos_sysop` 2884-2926; `vacuum_produce_log_block_data` 3325-3365; `vacuum_master_task` 3416-3640; `vacuum_process_log_block` 3683-4105; `vacuum_finished_block_vacuum` 4218-4290; `vacuum_process_log_record` 4403+ (dropped-file check at 4544); `vacuum_consume_buffer_log_blocks` 5603+; `vacuum_min_log_pageid_to_keep` / `vacuum_update_keep_from_log_pageid` 6612-6721; dropped files 6756+, 7381-7620; `vacuum_fetch_log_page` 8117-8232; `vacuum_is_mvccid_vacuumed` 8415; `vacuum_log_redoundo_vacuum_record` 8438-8466; `vacuum_rv_undo_vacuum_heap_record` 8476-8481; `vacuum_rv_check_at_undo` 8667-8766 |
| OOS reclaim (ADR-0008) | `src/storage/oos_file.cpp:4248-4340` (`oos_log_reclaim_intent`, `oos_log_heap_reclaim_intent`), 4343-4370 (`oos_log_update_drop_intent`), 4403-4420 (`oos_reclaim_fail_stop`), 4523-4620 (`oos_rv_reclaim_on_postpone`), 4645-4720 (`oos_rv_update_drop_on_postpone`); `src/query/vacuum_oos.cpp` (function list) |
| Heap and B-tree | `src/storage/heap_file.c:24797-24860` (`heap_rv_undo_delete`, `heap_rv_undo_update`), `33852-34060` (`heap_get_undo_record_for_version`, `heap_get_visible_version_from_log`); `src/storage/btree.c:36325-36373` (`btree_vacuum_insert_mvccid`, `btree_vacuum_object`) |
| HA | `src/transaction/log_applier.c` (mvcc references only, 4501-4560), `src/transaction/log_record.hpp:231-237` (`LOG_REC_REPLICATION`) |
| Parameters | `src/base/system_parameter.c:3878-3912`, `src/query/vacuum.h:82,132` |

### Existing documents read (cited, not repeated)

- `../mvcc-version-read-path/mvcc-version-read-path-improvement-proposal_f30f1c2_claude.md`: the old-version read path through the log. It was written at master `f30f1c2`. Its proposals 2 and 3 (in-flight window, in-place buffer read) have since partly landed on develop (`heap_file.c:33870-33950`). Proposal 1 (cache log pages during normal operation) is still open: `log_page_buffer.c:2026-2027` still says "for now, only used to optimize recovery phase".
- `../oos/reclaim-engine-facts.md`: the engine facts behind ADR-0008. Its Q1 (vacuum decides on numbers only, abort undoes before the MVCCID goes inactive, the commit pin) and Q2 (which records enter blocks) hold on develop, with new line numbers (below).
- `../oos/adr-0008-confirmation.md`, `reclaim-redesign.md`, `reclaim-decisions.md`, `design-contradictions.md`: the ADR-0008 decisions. Reclaim is redo-only after finality, as a postpone. UPDATE drops reach vacuum through `RVOOS_NOTIFY_VACUUM`.
- `../cbrd-27858/` (README, `tla-recheck-20261211.md`): the vacuum slot-undo model. It is **OUT OF SYNC** with current develop, because the reclaim became a sysop-commit postpone (CBRD-28022). The model no longer covers develop. A unit test covers it instead.
- `../cbrd-27781/README.md`, `cbrd-27237/README.md`: OOS chunk undo over a reused slot, and forward-walk deletion of a rolled-back chain. Fixed by ADR-0008 (PR #8434).
- `../lob-notify-vacuum-crash/report.md`: `RVES_NOTIFY_VACUUM` is safe, but a commit unlinks LOB files directly before the commit record exists (CBRD-27964).
- `../code-analysis/formal-methods/README.md` (Z3 assessment), `research/` (instance-isolation documents; not relevant to this track).

---

## 2. Findings table

Severity is given for the current single-node engine, and separately where AA changes it. AA impact: **X** = blocks the model (must be redesigned first), **H** = high cost or risk, **M** = medium, **–** = not relevant.

| ID | Title | Sev (single / AA) | Primary file:line | a | b | c |
|---|---|---|---|---|---|---|
| V1 | MVCCID is one node-local counter with dense, totally ordered IDs | Low / Critical | `mvcc_table.cpp:624-649` | X | X | – |
| V2 | The active set is a dense bitmap anchored at the local counter. An ID it has not seen counts as active | Low / Critical | `mvcc_active_tran.cpp:332-367` | X | X | – |
| V3 | No commit-status log. Visibility uses "inactive means committed", so an abort must finish its physical undo before the ID goes inactive | Medium / Critical | `mvcc.c:91-108`, `log_manager.c:5738,5751` | X | X | M |
| V4 | Commit becomes visible before the commit record is appended and flushed | High / High | `log_manager.c:5602,5641,5663` | H | H | H |
| V5 | Every commit and abort is serialized on one mutex, which also appends unique-stats log records | Medium / High | `mvcc_table.cpp:523-597` | H | H | – |
| V6 | The global horizon is an O(tran-table) scan with a spin-wait, and any holder can freeze it (DDL does) | Medium / High | `mvcc_table.cpp:413-478, 757-772` | H | H | – |
| V7 | Long transactions pin the horizon. READ COMMITTED pins its first snapshot. No mitigation exists | High / High | `mvcc_table.cpp:317-344`, `log_tran_table.c:4668-4687` | H | H | M |
| V8 | Old versions are stored in the WAL (`prev_version_lsa` = a node-local 48-bit LSA) | High / Critical | `mvcc.h:45`, `log_lsa.hpp:38-43` | X | H | – |
| V9 | Vacuum finds its work by chaining WAL records. One log means one vacuum | Medium / Critical | `log_append.cpp:1437-1483`, `vacuum.c:86-90` | X | X | – |
| V10 | The master stops at the first block that is not ready, at whole-block granularity | High / High | `vacuum.c:3482-3488, 3538-3565` | H | H | M |
| V11 | The vacuum backlog pins log archives and overrides `log_max_archives` | High / High | `log_page_buffer.c:6328-6338, 6406-6419` | H | H | H |
| V12 | Vacuum stops dispatching while the TDE key is not loaded, but DML continues | Medium / Medium | `vacuum.c:3469-3478` | M | M | M |
| V13 | Release builds swallow errors. A failing heap page spins forever, and B-tree vacuum errors are dropped | High / High | `vacuum.c:1593, 1646-1660, 3969-3984` | H | H | H |
| V14 | A full block-data buffer silently drops vacuum work in release builds | Medium / Medium | `vacuum.c:3352-3362, 477` | M | M | M |
| V15 | Every insert costs a second write: heap insid removal plus one B-tree traversal per index | Medium / High | `vacuum.c:2432+, 3943-3952`, `btree.c:36325-36343` | H | H | M |
| V16 | Dropped-file entries are never removed in server mode, and every log record searches them | Medium / Medium | `vacuum.c:1003-1007, 1123-1124, 4544, 7561-7620` | M | M | M |
| V17 | Slot-reuse safety rests on holding page latches across a sysop and on physical slot undo | High / Critical(a) | `vacuum.c:2644-2649, 2699-2703, 2864-2880, 8476-8481` | X | – | – |
| V18 | Undo depends on the live horizon, so the runtime page image differs from the image that replay produces | Medium / High(a) | `vacuum.c:8703-8721`, `log_recovery_redo.hpp:401` | H | – | M |
| V19 | ADR-0008 OOS reclaim: an MVCC record with a past MVCCID, a fail-stop on error, and whole-block reruns | Medium / Medium | `log_append.cpp:1354-1393`, `oos_file.cpp:4403-4420, 4656-4720`, `vacuum.c:4228-4252` | M | M | – |
| V20 | Vacuum reads the WAL through the shared log buffer and stops the server on a read error | Medium / High | `vacuum.c:3800-3806, 8137, 8212-8216` | H | M | – |
| V21 | Write-write conflicts depend on a node-local MVCCID self-lock | Low / Critical | `log_tran_table.c:4960-4966, 5057-5062` | X | X | – |
| V22 | One vacuum master daemon with a fixed dispatch cap | Low / Medium | `vacuum.c:490, 1403-1413` | M | M | – |
| V23 | `complete_sub_mvcc` writes the event enum into `m_last_completed_mvccid` | Low / Low | `mvcc_table.cpp:612-613` | – | – | – |

---

## 3. Findings in detail

### V1. MVCCID is one node-local counter with dense, totally ordered IDs

- **Evidence (CONFIRMED).** `mvcctable::get_new_mvccid` (`src/transaction/mvcc_table.cpp:624-634`) takes `m_new_mvccid_lock`, reads `log_Gl.hdr.mvcc_next_id` and increments it. `get_two_new_mvccid` (637-649) does the same. The counter is a field of the local log header. Restart rebuilds it by scanning the local log for the largest MVCCID (`log_recovery.c:4263-4266, 4302-4305, 4574-4577`). The ID is an unqualified `UINT64` (`storage_common.h:188`), and ordering is integer comparison (`mvcc.h:144-145`, `MVCC_ID_PRECEDES (id1,id2) ((id1) < (id2))`). A transaction takes its ID lazily on its first write (`log_tran_table.c:4960-4966`).
  ```c
  m_new_mvccid_lock.lock ();
  id = log_Gl.hdr.mvcc_next_id;
  MVCCID_FORWARD (log_Gl.hdr.mvcc_next_id);
  m_new_mvccid_lock.unlock ();
  ```
- **Mechanism.** Visibility, the vacuum horizon, block bounds (`newest_mvccid`, `oldest_visible_mvccid`) and the dropped-file cutoff all compare MVCCIDs as integers. Each comparison assumes that one counter issued every ID, that a smaller ID started earlier, and that IDs have no gaps (V2).
- **Severity.** Low for single node (one mutex per first write is cheap). **Critical for AA.** Two nodes with their own counters issue the same IDs, and the header cannot tell them apart.
- **AA impact.** (a) Every node writes MVCCIDs into shared heap and B-tree pages. The IDs must come from a global sequencer, or be partitioned (for example `node_id << 56 | local`). Partitioning breaks the "smaller is older" rule that vacuum and `mvcc_satisfies_vacuum` (`mvcc.c:321-374`) depend on. (b) Each node can keep a local ID space only if replicated rows are restamped with local IDs. The HA applier already does this (V3 (c) note). (c) Not affected: applylogdb gives every applied row a local MVCCID.
- **Remediation.** A: wrap ID issue and compare behind one interface (`mvcc_id_issue`, `mvcc_id_precedes`), and stop direct reads of `log_Gl.hdr.mvcc_next_id`. B: make the ID a 64-bit "global commit-order timestamp" or a (node, local) pair with a defined order, and record its width in the format. C: a global timestamp oracle or HLC for (a), or per-node ID spaces with restamping for (b).

### V2. The active set is a dense bitmap anchored at the local counter

- **Evidence (CONFIRMED).** `mvcc_active_tran` (`mvcc_active_tran.hpp:73-100`) holds a bitmap of `BITAREA_MAX_SIZE = 500` 64-bit units (32,000 IDs) that starts at `m_bit_area_start_mvccid`, plus a `m_long_tran_mvccids` array sized by the transaction table (`long_tran_max_size` = `logtb_get_number_of_total_tran_indices ()`, `.cpp:103-106`). `is_active` (`.cpp:332-367`) returns **true** for any ID at or beyond `m_bit_area_length`. The only way an ID becomes inactive is that this node calls `set_inactive_mvccid` (`.cpp:507-519`). When the area fills, active IDs move into the long-transaction array (`cleanup_migrate_to_long_transations`, `.cpp:476-504`), which `is_active` scans linearly (`.cpp:338-347`).
  ```c
  size_t position = get_bit_offset (mvccid);
  if (position < m_bit_area_length) { return !is_set (position); }
  else { return true; }
  ```
- **Mechanism.** The structure can represent only one contiguous ID stream that the local node completes. A gap in the stream (an ID issued to another node, or an ID consumed and never completed) is "active" until this node sets its bit. Unset bits also block the left trim, so the gap migrates into the long-transaction array. Each snapshot copies up to about 4 KB of bitmap plus the long array (`copy_to`, `.cpp:283-329`).
- **Severity.** Low single node. **Critical for AA (a) and (b).** A remote committed transaction stays "active" for local readers forever unless every completion is broadcast and applied in order.
- **AA impact.** (a) Each node needs the completion events of every other node, in an order consistent with the shared pages, before a snapshot can be correct. Every commit becomes a cluster-wide broadcast. (b) A local-only active set works only with restamping. (c) Not relevant.
- **Remediation.** A: none needed (it is efficient for one node). B/C: replace it with commit-timestamp snapshots (snapshot = read timestamp; visibility = `commit_ts(insid) <= read_ts`), which need a commit-status store (V3).

### V3. No commit-status log: "inactive means committed"

- **Evidence (CONFIRMED).** `mvcc_is_id_in_snapshot` (`mvcc.c:91-108`) and `mvcc_satisfies_vacuum` (`mvcc.c:321-374`) look at the ID and the snapshot or threshold only. There is no per-ID commit or abort record. `mvcctable::complete_mvcc` stores only the event type of the latest completion, "just for info" (`mvcc_table.hpp:52-53`; `mvcc_table.cpp:538-541`). Correctness depends on the abort ordering in `log_abort_local`: `log_rollback` (`log_manager.c:5738`) restores every changed header first, and only then does `logtb_complete_mvcc (…, false)` (`5751`, also `5769`) make the ID inactive. My reading agrees with `oos/reclaim-engine-facts.md` Q1, which used older line numbers.
- **Mechanism.** If a record header carries ID X and X is not active, readers treat X as committed. This is sound only because an aborted X never stays in a header: physical undo rewrote the header before X turned inactive. The rule has known exceptions. A release-build undo error is ignored (`reclaim-engine-facts.md` Q1 gap 2). During restart, `reset_start_mvccid` (`mvcc_table.cpp:720-728`) marks every ID inactive before the undo pass runs.
- **Severity.** Medium single node: an undo failure in a release build silently becomes a committed change. **Critical for AA.**
- **AA impact.** (a) An abort on node A must finish physical undo on shared pages, and the pages must become visible to other nodes, before A publishes X as inactive. Otherwise node B reads X's uncommitted header as committed. The undo-to-inactive ordering becomes a distributed protocol. (b) A node cannot answer "did remote transaction X commit?" because no status store exists. (c) Not directly affected. Restamping on apply avoids the question.
- **Remediation.** A: add a debug and release check that an abort's undo completed without error before `logtb_complete_mvcc (…, false)`, and turn an undo failure into fail-stop rather than a silent commit. B: add a commit-status store (CLOG-like: 2 bits per ID, or ID → commit timestamp), so visibility no longer depends on "undo before inactive". C: the status store must be global (a) or replicated (b).

### V4. Commit becomes visible before the commit record is appended and flushed

- **Evidence (CONFIRMED).** In `log_commit_local` (`log_manager.c:5585+`), `logtb_complete_mvcc (thread_p, tdes, true)` runs at **5602**. That makes the MVCCID inactive, so new snapshots see the changes. Then come `TRAN_UNACTIVE_WILL_COMMIT` (5606), postpones, `log_append_commit_log` (**5641**), `lock_unlock_all` (5655), and `log_change_tran_as_completed` (**5663**), which flushes at `log_manager.c:5119`. The only protection is for vacuum: the committer's lowest-visible slot is pinned (`mvcc_table.cpp:548-561`) and released after the commit record (`log_manager.c:6170-6174`). The engine's own comment admits the ordering problem (`log_tran_table.c:5066-5068`):
  ```
  * Note: a committer clears its active mark before it appends its commit record, and releases its self-lock only
  *	 after it. A writer that went ahead in between could commit first; restart recovery or the HA applier then
  *	 reverses the two.
  ```
- **Mechanism.** A reader that builds a snapshot after 5602 sees T1's rows. It can return them to a client, or a READ COMMITTED writer can copy them (INSERT … SELECT) and commit T2. If the server crashes before T1's commit record reaches disk, recovery rolls T1 back. Rows that a client already saw then disappear, and T2's derived rows survive. A slave applies transactions in commit-record order, so it can apply T2 before T1. INFERRED: I did not reproduce the anomaly. The window is the postpone phase plus group commit wait, which ADR-0008 OOS reclaim postpones make longer.
- **Severity.** High: durability and read-your-commit anomaly; the replica order differs from the visibility order.
- **AA impact.** (a)(b)(c) H. Every AA model needs commit visibility ordered after commit durability, and a single commit order to replicate. Today there are two orders (visibility order and log order).
- **Remediation.** A: measure the window first (counter: time between `logtb_complete_mvcc` and the commit LSA flush). Then try "flush commit record, then publish inactive" for transactions without postpones, keeping the vacuum pin. The unique-stats logging inside `complete_mvcc` (V5) is why the order is reversed today, so it must move first. B: make publication of commit an explicit step after durability (commit timestamp assigned at durability). C: required for any AA.

### V5. Every commit and abort is serialized on one mutex, which also appends log records

- **Evidence (CONFIRMED).** `complete_mvcc` (`mvcc_table.cpp:523-597`) holds `m_active_trans_mutex` while it (1) opens a new history entry, (2) calls `logtb_tran_update_all_global_unique_stats`, which for each touched unique index appends `RVBT_LOG_GLOBAL_UNIQUE_STATS_COMMIT` through `log_append_undoredo_data2` (`log_tran_table.c:6269-6330`), so it nests `prior_lsa_mutex` inside the MVCC mutex, (3) updates the bitmap, and (4) copies the whole active set into the history ring (`next_tran_status_finish`, `mvcc_table.cpp:513-521`, `copy_to` with `THREAD_SAFE`, which runs `check_valid` twice). The code itself questions this at 534: `// todo - until we activate count optimization (if ever), should we move this outside mutex?`. The history ring holds 2048 entries (`mvcc_table.hpp:106`).
- **Mechanism.** All committers and aborters run through one critical section whose length grows with the bitmap size and the number of unique indexes touched, and which includes a log append. The global unique statistics are absolute per-index counters kept in memory and in the log.
- **Severity.** Medium single node (commit throughput ceiling; INFERRED, not measured). High for AA.
- **AA impact.** (a)(b) H: the same section would have to become a cluster-wide commit sequencer, and absolute unique-index counters cannot be merged across nodes without a delta protocol. (c) –.
- **Remediation.** A: move unique-stats logging out of `complete_mvcc`, before it, since it only needs to precede the state change. Shrink the critical section to the bitmap update. Measure with `PSTAT_LOG_SNAPSHOT_*`. B: keep unique statistics as deltas, mergeable and per node. C: a commit sequencer or per-node commit timestamps.

### V6. Global horizon computation: O(tran-table) scan, spin-wait, freezable by anyone

- **Evidence (CONFIRMED).** `compute_oldest_visible_mvccid` (`mvcc_table.cpp:413-478`) scans `m_transaction_lowest_visible_mvccids[0..NUM_TOTAL_TRAN_INDICES)`. For a slot in the transient `MVCCID_ALL_VISIBLE` state it waits, with `thread_sleep (10)` every 20 retries (`445`). `update_global_oldest_visible` (`757-772`) holds `m_snapshot_share_mutex` for the whole scan, and skips the update while `m_ov_lock_count != 0`. That count is raised by `log_tdes::lock_global_oldest_visible_mvccid` (`log_tran_table.c:7557-7561`), which `xlocator_upgrade_instances_domain` (`locator_sr.c:15133`) and `redistribute_partition_data` (`locator_sr.c:15614`) call. It is released only in `log_complete` (`log_manager.c:6170`).
- **Mechanism.** The vacuum master recomputes the horizon every iteration (`vacuum.c:3447`). While any DDL session holds the lock, which lasts until that transaction ends, the horizon does not move for the whole server. A thread descheduled between the two stores in `build_snapshot` (`mvcc_table.cpp:333-342`) stalls the vacuum master.
- **Severity.** Medium.
- **AA impact.** (a)(b) H: a global horizon must combine every node's oldest snapshot. With a freeze switch any node can stop vacuum on every node.
- **Remediation.** A: replace the freeze counter with a per-transaction pin of a concrete MVCCID, so that the DDL holds back only its own threshold, and measure `PSTAT_LOG_OLDEST_MVCC_*`. C: gossip per-node minima, each node publishing min(local snapshots), and use their minimum as the horizon.

### V7. Long transactions pin the horizon, READ COMMITTED included, with no mitigation

- **Evidence (CONFIRMED).** `build_snapshot` registers a transaction's lowest visible MVCCID **only when its slot is unset** (`mvcc_table.cpp:317-344`; header comment 274-281 says it "is registered for vacuum only when it is unset, and is cleared when the transaction ends"). For READ COMMITTED, each statement drops the snapshot through `logtb_invalidate_snapshot_data` (`log_tran_table.c:4668-4687`), which sets `snapshot.valid = false` and **does not** reset the slot. The slot is reset only by `log_complete` (`log_manager.c:6174`), `complete_mvcc` on abort (`mvcc_table.cpp:562-566`), and catalog-read release (`log_tran_table.c:5305`). No parameter, error code or monitor exists for snapshot-too-old, an idle-in-transaction timeout, or vacuum lag (I searched `system_parameter.h`, `error_code.h` and `perf_monitor.h`; I found only `PSTAT_VAC_*` throughput counters, `perf_monitor.h:424-427, 502-512`).
- **Mechanism.** A session that opens a transaction and then runs short READ COMMITTED statements for hours (a connection pool with autocommit off) holds the horizon at its **first** statement's lowest active ID. V10 then stops all vacuum. V11 then retains all log archives. Old versions in the WAL (V8) and B-tree and heap garbage keep growing. The bloat is not recovered in place: vacuum never compacts B-tree pages, and heap pages are reused only through best-space hints.
- **Severity.** High (operational: disk full, latency growth). The data loss risk is indirect, through archive disk exhaustion.
- **AA impact.** (a)(b) H: one long reader on any node stops vacuum and archive purge on all nodes. (c) M: each HA node has its own horizon.
- **Remediation.** A: advance the slot for READ COMMITTED at statement end. Set it to the lowest active of the next snapshot, or clear it when no statement is running. Keep the order rule of `share_lowest_visible` (`mvcc_table.cpp:670-695`). Add a "vacuum lag" monitor (age of oldest unvacuumed block, horizon age, holding tran index) and an `idle_in_transaction_timeout`-like parameter. B/C: a snapshot-too-old error with a version store retention limit.

### V8. Old versions are stored in the WAL, addressed by a node-local LSA

- **Evidence (CONFIRMED).** `MVCC_REC_HEADER.prev_version_lsa` (`mvcc.h:38-46`) is a `LOG_LSA`: 48-bit pageid and 16-bit offset, with no log or node identity (`log_lsa.hpp:38-43`). A reader walks it in `heap_get_visible_version_from_log` (`heap_file.c:33969+`). Each hop goes through `heap_get_undo_record_for_version` (`33870-33951`): the in-flight prior window, else a drain under `LOG_CS` (`33906-33908`), else the held page, else the log buffer, else `logpb_fetch_page (…, LOG_CS_SAFE_READER, …)`, which can go to archives (see `mvcc-version-read-path` §3 P4 and P5). On a fetch failure the server stops (`33943-33947`, `logpb_fatal_error`). Log pages read from disk are cached only during recovery (`log_page_buffer.c:2026-2027`).
- **Mechanism.** Three things share one lifetime: the version store, vacuum work and log archive retention. Vacuum clears `prev_version_lsa` and insid (V15) mainly so that the log can be dropped later. Every old-version read is a random read across the log.
- **Severity.** High (random log I/O on reader paths, archive dependency, stop on read error).
- **AA impact.** (a) **X**: a reader on node B that follows an LSA written by node A must read A's log. The LSA cannot name A, and the log is private, unless logs are shared and every LSA is qualified. (b) H: each node keeps its own version chains. The chains must not cross the replication boundary, so restamping must also cut `prev_version_lsa` (the applier already rewrites headers, `log_applier.c:4501-4560`). (c) –.
- **Remediation.** A: proposal 1 of `mvcc-version-read-path` (a read cache for log pages during normal operation), and measurement of hops and archive reads per walk. B: an undo or version store separate from the WAL: slotted undo pages, `prev_version` = a (segment, page, slot) pointer. The WAL then no longer holds versions, and vacuum work can be indexed by the undo segment instead of by the log. C: in model (a) the version store must live in shared storage.

### V9. Vacuum finds its work by chaining WAL records (one log, one vacuum)

- **Evidence (CONFIRMED).** Under `prior_lsa_mutex`, `prior_lsa_next_record_internal` (`log_append.cpp:1437-1483`) links every MVCC undo-bearing record to the previous one through `vacuum_info.prev_mvcc_op_log_lsa = log_Gl.hdr.mvcc_op_log_lsa`. When the record's log page crosses a block boundary, it calls `vacuum_produce_log_block_data` (`1430-1438`). The block ID is the log page ID divided by `log_block_npages` (`vacuum.c:86-90, 6612-6622`; default 31 pages, `vacuum.h:82`). A worker walks the chain backwards from `start_lsa` (`vacuum.c:3773-3775`) and re-reads every record from the log (`vacuum_fetch_log_page`, 3800-3806). The block entry (`vacuum.c:107-131`) holds `start_lsa`, `oldest_visible_mvccid` and `newest_mvccid`.
  ```c
  LSA_COPY (&vacuum_info->prev_mvcc_op_log_lsa, &log_Gl.hdr.mvcc_op_log_lsa);
  ...
  prior_update_header_mvcc_info (start_lsa, mvccid, ...);
  ```
- **Mechanism.** No other index of "what needs vacuuming" exists. Losing log, failing to read it, or failing to retain it means losing vacuum work. The block granularity (31 pages) is fixed when the database is created.
- **Severity.** Medium single node: simple, but it couples everything to the log (V8, V11, V20).
- **AA impact.** (a) **X**: N logs produce N independent chains and N vacuum data files, but heap and B-tree pages are shared. Two vacuums can process the same record. Each is safe only if it checks the header under a global page lock (V17), and neither knows the global horizon. (b) **X**/H: a per-node vacuum works only if replicated changes are re-logged locally as MVCC records (logical apply does this today in HA). (c) – (HA already re-logs).
- **Remediation.** A: none (format-bound). B: a vacuum work queue separate from the log: per-page "max delete MVCCID" and dirty-for-vacuum bitmaps (similar to a visibility map), or undo-segment-based cleanup. C: assign vacuum ownership per page or table partition among nodes in model (a).

### V10. The master stops at the first block that is not ready (head-of-line blocking)

- **Evidence (CONFIRMED).** `vacuum_master_task::execute` (`vacuum.c:3480-3498`) iterates the cursor and stops at the first entry that is not ready:
  ```c
  if (!is_cursor_entry_ready_to_vacuum ())
    {
      // next entries cannot be ready if current entry is not ready; stop this iteration
      break;
    }
  ```
  An entry is ready only if `newest_mvccid < m_oldest_visible_mvccid` (`3542-3551`) and its `start_lsa` is not within one page of the log tail (`3553-3562`).
- **Mechanism.** A block becomes vacuumable as a whole. Its newest MVCCID must be below the horizon even when 99 % of its records are old. The "next entries cannot be ready" assumption is not guaranteed: `newest_mvccid` is not monotonic across blocks, because a block can hold only old IDs from a slow transaction. Even so, the scan stops at the first block that is not ready. One long transaction (V7) therefore stops all vacuum progress, not only the progress on its own records.
- **Severity.** High (amplifies V7).
- **AA impact.** (a)(b) H: with a global horizon, the slowest node decides for every block. (c) M.
- **Remediation.** A: keep scanning past entries that are not ready, with a bounded lookahead. The cursor already skips entries in progress and vacuumed entries (`3568-3585`). Measure blocks that are not ready but are behind ready ones. B: track per-record work instead of per-block work (V9).

### V11. The vacuum backlog pins log archives and overrides `log_max_archives`

- **Evidence (CONFIRMED).** `logpb_remove_archive_logs_exceed_limit` (`log_page_buffer.c:6310+`) returns early until vacuum has loaded (`6328-6335`). It then caps deletion at the archive that holds `vacuum_min_log_pageid_to_keep ()` (`6338`, `6406-6419`). That page is the first page of the first block that is not vacuumed (`vacuum.c:6692-6721`):
  ```c
  if (vacuum_first_pageid != NULL_PAGEID && logpb_is_page_in_archive (vacuum_first_pageid))
    { min_arv_required_for_vacuum = logpb_get_archive_number (thread_p, vacuum_first_pageid);
      ... last_arv_num_to_delete = MIN (last_arv_num_to_delete, min_arv_required_for_vacuum);
  ```
- **Mechanism.** The configured `log_max_archives` is a soft limit: the oldest unvacuumed block wins. Combined with V7, V10, V12 and V13, the archive volume grows without bound until the disk is full. Old-version readers (V8) also need these archives, so purging them would break readers.
- **Severity.** High (disk exhaustion and outage).
- **AA impact.** H for all models. In (c), copylogdb retention (`logwr_get_min_copied_fpageid`, 6359-6386) is a second pin on top of this one.
- **Remediation.** A: add an alert when vacuum retention exceeds `log_max_archives`, naming the oldest block and the holding transaction (with V7's monitor). Optionally a hard limit that kills the holding transaction. B: decouple through V8 and V9.

### V12. Vacuum stops dispatching while the TDE key is not loaded

- **Evidence (CONFIRMED).** `vacuum.c:3469-3478`:
  ```c
  if (!tde_is_loaded ())
    { m_cursor.unload (); ... return; }
  ```
  This runs every iteration, after `force_data_update` (3465), so blocks keep queueing but no job starts.
- **Mechanism.** A server started without its key file keeps serving DML on unencrypted tables. No vacuum runs for any block, encrypted or not, and V11 then retains all archives. INFERRED: I did not check whether DML on unencrypted tables is allowed without a key. The comment says only that blocks "may reference a TDE-encrypted log page".
- **Severity.** Medium (operational trap).
- **AA impact.** M: in (a)(b) every node needs the key before cluster vacuum can progress.
- **Remediation.** A: raise a server-level warning when vacuum is held for TDE. Optionally refuse writes, or dispatch blocks whose pages are not TDE (the log page header has a TDE flag).

### V13. Release builds swallow errors: a page retry loop and dropped B-tree vacuum work

- **Evidence (CONFIRMED by reading; the loop is INFERRED, not reproduced).**
  1. `vacuum_heap` (`vacuum.c:1593-1661`): the loop header is `for (page_ptr = …; page_ptr < end;)` with no increment. The page pointer advances only at 1660 (`page_ptr = obj_ptr`). On an unexpected error in a release build, the code clears it and runs `continue` **before** that advance:
     ```c
     #if defined (NDEBUG)
       if (!thread_p->shutdown)
         { er_clear (); error_code = NO_ERROR; continue; }
     #endif
     ```
     The same page is processed again. A deterministic failure, such as `heap_ovf_delete` failing in the REC_BIGONE path (`vacuum.c:2758-2764`) or a corrupt record, keeps the worker in this loop for good. The block never completes. V11 then pins archives, and the worker is lost. The code predates OOS (`git show 68a9c7766f^:src/query/vacuum.c`, lines 1560-1568, have the same `continue`).
  2. B-tree vacuum errors (`vacuum.c:3969-3984`) are cleared ("Release should not stop. Continue."), and the block can still be marked complete (4063 `vacuum_complete = true`). The entry, its insert ID or its delete ID stays in the index for good.
  3. Heap-object collection failure (`3856-3865`) and unknown MVCC rcvindex (`4030-4033`, `assert_release (false)`) are skipped in the same way.
- **Severity.** High: a hidden livelock plus permanent garbage, with no record beyond `vacuum_er_log`.
- **AA impact.** H everywhere: a stuck block pins the horizon of the whole cluster.
- **Remediation.** A (small, landable): in the release branch, advance `page_ptr = obj_ptr` before `continue`. Then mark the block interrupted with a bounded retry count and raise a server-level error naming page and block. Make B-tree vacuum failures keep the block interrupted rather than complete.

### V14. A full block-data buffer silently drops vacuum work in release builds

- **Evidence (CONFIRMED).** `vacuum_produce_log_block_data` (`vacuum.c:3352-3362`), called from the log append path under `prior_lsa_mutex` (`log_append.cpp:1437`):
  ```c
  if (!vacuum_Block_data_buffer->produce (block_data))
    { /* Push failed, the buffer must be full */ ...
      vacuum_er_log_error (...); assert (false); return; }
  ```
  The capacity is 1024 blocks (`vacuum.c:477`). The log header fields are already reset (3336-3338), so the block is forgotten. Only the master drains the buffer (`vacuum_consume_buffer_log_blocks`, 5603+, through `force_data_update`).
- **Mechanism.** If the master stalls (for example in the V6 spin, or on a vacuum data page I/O) while the log grows by more than 1024 × 31 pages (about 500 MB with 16 KB pages), every later block in that window is lost. Its heap and B-tree garbage is never vacuumed. INFERRED: `vacuum_recover_lost_block_data` (6345+) rebuilds only blocks after the last saved block at boot, so a gap in the middle is not recovered.
- **Severity.** Medium: unlikely, but permanent and silent.
- **AA impact.** M.
- **Remediation.** A: on a failed push, keep `does_block_need_vacuum` and the LSA chain so that the next block absorbs this one (blocks may span more pages), or block the producer. Either way, raise a server-level error.

### V15. Every insert costs a second write (heap insid removal plus one B-tree traversal per index)

- **Evidence (CONFIRMED).** `mvcc_satisfies_vacuum` returns `VACUUM_RECORD_DELETE_INSID_PREV_VER` for every committed insert or update once it is below the horizon (`mvcc.c:351-363`). `vacuum_heap_record_insid_and_prev_version` (`vacuum.c:2432+`) then rewrites the record header in place and logs the page (`vacuum_log_vacuum_heap_page`, 3071). For B-trees, each `RVBT_MVCC_INSERT_OBJECT[_UNQ]` record makes the worker call `btree_vacuum_insert_mvccid` (`vacuum.c:3943-3952`), which is a full `btree_delete_internal` root-to-leaf search by the key unpacked from the undo log (`btree.c:36325-36343`). A delete costs another traversal (`btree_vacuum_object`, `btree.c:36357-36373`; `vacuum.c:3933-3942`).
- **Mechanism.** The steady-state write cost per inserted row is: insert, then vacuum later dirties the heap page again, logs it, and searches every index from the root again. Insid removal is needed mainly so that `prev_version_lsa` stops referencing log that will be purged (V8), and so that unique-index checks no longer see insert IDs. Insid removal is not needed for visibility: an old ID is already below `lowest_active`.
- **Severity.** Medium (write amplification; INFERRED, not measured).
- **AA impact.** (a)(b) H: the second write and the search contend for the same shared pages from every node. (c) M (the slave repeats them).
- **Remediation.** A: skip insid-only vacuum for B-trees when the leaf is already being written. Batch work per leaf by sorting B-tree work by (btid, key), as `vacuum_heap` already sorts heap OIDs (1590). B: a commit-timestamp design with lazy "frozen" hints; no forced revisit when the version store is not the WAL.

### V16. Dropped-file entries are never removed in server mode

- **Evidence (CONFIRMED).** `vacuum_cleanup_dropped_files` (`vacuum.c:7390+`) has one call site, `xvacuum` (`1123-1124`), which returns `ER_VACUUM_CS_NOT_AVAILABLE` in server mode (`1005-1007`). `vacuum_Dropped_files_count` only grows in server mode (6905, 6966). The only decrement is inside the cleanup (7473). Every log record a worker processes calls `vacuum_is_file_dropped` (`4544`), which walks **all** dropped-file pages with a READ latch and a `bsearch` per page (`vacuum_find_dropped_file`, 7561-7620).
- **Mechanism.** On a long-running server with frequent DROP or TRUNCATE (temporary staging tables), every vacuumed log record pays O(pages of dropped files). VFID reuse replaces the existing entry (`vacuum_add_dropped_file`, 6756+), so the list is bounded by the number of distinct VFIDs ever dropped. INFERRED.
- **Severity.** Medium.
- **AA impact.** M: in (a) the list must be global.
- **Remediation.** A: run the cleanup from the master in server mode when `oldest_unvacuumed_mvccid` passes an entry's MVCCID. The same cutoff the SA path uses, `vacuum.c:7387`. Add an in-memory sorted cache.

### V17. Slot-reuse safety rests on holding page latches across a sysop, and on physical slot undo

- **Evidence (CONFIRMED).** `vacuum_heap_record` (`vacuum.c:2607-2847`) clears the slot (`spage_vacuum_slot`, 2659) inside `log_sysop_start` (2648) for multi-page records. It logs `RVVAC_HEAP_RECORD_VACUUM` with the full old image as undo (`vacuum_log_redoundo_vacuum_record`, 8438-8466). The undo puts the image back **in the same slot**: `vacuum_rv_undo_vacuum_heap_record` → `heap_rv_redo_insert` (8476-8481). Correctness requires that no other transaction takes the slot before the sysop can no longer abort. The code enforces this by keeping the home and forward pages latched until `LOG_SYSOP_START_POSTPONE` (comment 2699-2703; `vacuum_heap_commit_oos_sysop` 2864-2880). Earlier violations were real defects (CBRD-27858, CBRD-27781; see `cbrd-27858/README.md`). The TLA+ model that checked this is **OUT OF SYNC** with develop since CBRD-28022 (`cbrd-27858/tla-recheck-20261211.md`). Only the unit test `OosServerVacuumCrashRecovery.*` covers the current shape.
- **Mechanism.** The undo of a space-freeing operation is a physical re-insert at a fixed slot. Safety is a latch-lifetime invariant, not a property of the undo record. Every new multi-page path (OOS, relocation, big records) must re-establish it by hand.
- **Severity.** High: several shipped defects came from it, and verification coverage has gone stale.
- **AA impact.** (a) **X**: the latch must become a global page lock held across a sysop that may include log flush waits. Or the undo must become logical. (b)(c) –: each node has its own pages.
- **Remediation.** A: re-sync the TLA+ model (`cubrid-verify-vacuum-slot-undo`) with develop's postpone-based shape. Add a debug assertion in `spage_insert_for_recovery` that the slot is empty and was vacuumed by the same sysop. B: make vacuum's removal non-undoable, as ADR-0008 did for OOS chunks. Decide the removal first (redo-only, after finality), so that no physical undo of freed space exists anywhere.

### V18. Undo depends on the live horizon (non-deterministic replay)

- **Evidence (CONFIRMED).** `vacuum_rv_check_at_undo` (`vacuum.c:8667-8766`) is called from `heap_rv_undo_delete` and `heap_rv_undo_update` (`heap_file.c:24815, 24852`) and from overflow undo (`34976`). It decides whether to strip insid and prev-version from the restored record. At runtime it uses `mvcc_satisfies_vacuum (…, get_global_oldest_visible ())` (8719). During crash recovery it always strips (8703-8716). The change is written to the page without a log record of its own. Redo of the compensation record replays the **undo function** (`log_recovery_redo.hpp:401`), so recovery replays the stripping with the crash-recovery rule, not with the runtime horizon.
- **Mechanism.** For the same log, the page bytes after runtime undo can differ from the bytes after recovery or replay. The difference is harmless in the current single-node design: both images read the same. It breaks any design that ships or compares physical page images.
- **Severity.** Medium (latent).
- **AA impact.** (a) H: page servers that replay the log (Aurora or PolarDB style) produce pages that differ byte for byte from the writer's buffer, so checksums cannot be compared and torn-page repair from a replica is ruled out. (c) M if HA ever moves to physical log shipping.
- **Remediation.** A: log the decision. Add a flag in the compensation data, or log the stripped header as a separate redo-only record, so that replay is deterministic. B: drop the in-undo cleanup; strip insid lazily on a later vacuum pass.

### V19. ADR-0008 OOS reclaim: past-MVCCID record, fail-stop, whole-block reruns

- **Evidence (CONFIRMED).**
  1. An OOS UPDATE records a drop postpone (`oos_log_update_drop_intent`, `oos_file.cpp:4343-4370`). The postpone runs **after** the transaction has completed its MVCC, so `oos_rv_update_drop_on_postpone` (4645-4720) appends an MVCC record `RVOOS_NOTIFY_VACUUM` with an **explicit past MVCCID** (`log_append_mvcc_undo_data_with_mvccid`, 4709). The block logic needs special cases. The block's oldest visible MVCCID is not lowered, so a block can have newest < oldest (`log_append.cpp:1354-1393`), and the debug bound check carries an exception (`vacuum.c:3833-3846`).
  2. Any reclaim error that is not permanent calls `oos_reclaim_fail_stop` (`oos_file.cpp:4403-4420`): it flushes, then stops the server, so that restart recovery reruns the postpone. `oos_rv_reclaim_on_postpone` (4539+) forces unbounded latch waits (`pgbuf_force_latch_wait`).
  3. A deferred OOS lookup or reclaim (`ER_VACUUM_OOS_LOOKUP_DEFERRED`, `ER_VACUUM_OOS_RECLAIM_DEFERRED`) leaves the block interrupted (`vacuum.c:4005-4022, 4055-4060`). It is rerun in full (`vacuum_finished_block_vacuum`, 4228-4252), with no retry limit and no backoff, and it keeps pinning archives (V11) meanwhile.
- **Mechanism.** Log-driven vacuum (V9) forces producers to inject work items as MVCC records into the WAL, even after the producer's transaction has completed. Commit-time postpones turn reclaim errors into server stops. A persistent error therefore risks a restart loop (INFERRED: if the error repeats on rerun at restart).
- **Severity.** Medium.
- **AA impact.** (a)(b) M: the notification must reach the node that owns vacuum for that heap. In (a) the stamped past MVCCID must be comparable globally (V1).
- **Remediation.** A: add a retry budget and backoff for deferred blocks, and a counter of reruns per block. For fail-stop, record repeated failures across restarts (for example a "reclaim quarantine" list) so that a restart loop becomes a skipped-chain report. B: with a separate vacuum work queue (V9), OOS drops become queue entries, not MVCC log records.

### V20. Vacuum reads the WAL through the shared log buffer and stops on a read error

- **Evidence (CONFIRMED).** Each job prefetches its block with `logpb_fetch_page (…, LOG_CS_SAFE_READER, …)` (`vacuum_log_prefetch_vacuum_block`, `vacuum.c:8117-8160`, call at 8137) and fetches any other page with the same call (`vacuum_fetch_log_page`, 8212). A failure is fatal: `logpb_fatal_error` at 3804 and at 8216. The file read path takes `LOG_CS` in read mode on every disk read (`mvcc-version-read-path` §3 P4).
- **Mechanism.** Up to 50 workers (`vacuum.h:132`) read old log through the same log buffer and `LOG_CS` as the appenders. An unreadable archive page (lost or corrupt archive) stops the server instead of quarantining one block.
- **Severity.** Medium.
- **AA impact.** (a) H: vacuum on node B would need node A's log pages, remote reads in the vacuum path. (b) M.
- **Remediation.** A: give vacuum its own read path for archived log, without `LOG_CS` for sealed archives. Downgrade an archive read error to a quarantined block plus an alert.

### V21. Write-write conflicts depend on a node-local MVCCID self-lock

- **Evidence (CONFIRMED).** `logtb_get_current_mvccid` assigns the ID and takes a lock on it (`logtb_self_lock_assigned_mvccid`, `log_tran_table.c:4960-4966`). `logtb_is_active_other_mvccid` (`5057-5062`) treats an ID as in progress if it is in the active set **or** its self-lock is held (`lock_is_transaction_mvccid_held`). Writers wait for the end of the transaction that wrote a stamp through `lock_wait_transaction_mvccid` (`logtb_wait_for_tran_end_on_row`, 5085-5110). `mvcc_satisfies_delete` (`mvcc.c:392+`) relies on this rule (its comment at 386-390).
- **Mechanism.** Waiting for "the transaction that wrote this header" is a node-local lock keyed by MVCCID.
- **Severity.** Low single node. **Critical for AA:** cross-track with the lock-manager track.
- **AA impact.** (a) X: a global lock service keyed by global ID is required. (b) X: conflicts are detected at apply time instead. (c) –.
- **Remediation.** C: a global transaction-wait service (a), or certification or conflict resolution at apply (b).

### V22. One vacuum master daemon with a fixed dispatch cap

- **Evidence (CONFIRMED).** One daemon, `vacuum-master`, runs on a 10 ms looper (`vacuum.c:1409-1413`; `vacuum_master_interval_in_msecs` default 10, `system_parameter.c:3878-3889`). Workers: `vacuum_worker_count` (default 10, maximum 50, `system_parameter.c:3902-3912`; `vacuum.h:132`), worker pool at `vacuum.c:1403`. At most `3 × workers` jobs are outstanding (`vacuum.c:490, 3521-3530`). The master alone loads and updates vacuum data and the cursor (3447-3465).
- **Mechanism.** Dispatch, vacuum data updates, the horizon refresh and finished-job processing are serial in one thread. INFERRED: with the cap, at most 150 blocks (about 4,650 log pages) can be in flight.
- **Severity.** Low (single node). Medium for AA, where one coordinator per cluster would be the bottleneck.
- **Remediation.** A: make the master interval adaptive (wake on block production, which `vacuum_wakeup_master_daemon` 1159 partly does). C: one vacuum owner per page range or per table.

### V23. `complete_sub_mvcc` writes the event enum into `m_last_completed_mvccid`

- **Evidence (CONFIRMED).** `mvcc_table.cpp:612-613`:
  ```c
  m_current_trans_status.m_last_completed_mvccid = mvccid;
  m_current_trans_status.m_last_completed_mvccid = mvcc_trans_status::SUBTRAN;
  ```
  The second line should set `m_event_type` (compare `complete_mvcc`, 539-540).
- **Mechanism.** The diagnostic field ends up holding 2 (`SUBTRAN`). The fields are "just for info" (`mvcc_table.hpp:52-53`), so visibility is not affected.
- **Severity.** Low (wrong diagnostics in dumps and debug).
- **Remediation.** A: one-line fix (`m_event_type = mvcc_trans_status::SUBTRAN`).

---

## 4. Cross-track dependencies

| This finding | Depends on, or must change together with | Why |
|---|---|---|
| V1, V2, V3 (ID space, active set, no status store) | **Logging and recovery track** (log header `mvcc_next_id`, `reset_start_mvccid` at restart), **Storage track** (record header format) | A global or commit-timestamp ID changes the record header (`MVCC_REC_HEADER`), the log record MVCCID fields (`LOG_REC_MVCC_*`) and recovery's ID rebuild (`log_recovery.c:4263+`). It is a Phase B format change across all three tracks. |
| V4 (visible before durable) | **Logging track** (group commit, `log_change_tran_as_completed`), unique statistics (B-tree) | The order can be fixed only after unique-stats logging moves out of `complete_mvcc` (V5), and it needs a group-commit wake path that publishes "inactive" after the flush. |
| V8 (versions in the WAL) | **Logging track** (archive policy, log page buffer `log_page_buffer.c:2026`), **Storage track** (undo or version-store pages) | A version store separate from the WAL is a new storage structure. It is the precondition for removing V9, V11, V15 and V20. |
| V9, V20 (log-driven vacuum) | **Logging track**, and for AA (a) the **shared-storage** design | With several logs, vacuum needs either a merged view or a work index independent of the log. |
| V11 (archive pinning) | **HA track** (copylogdb retention `logwr_get_min_copied_fpageid`), CDC and flashback retention | All four retention pins live in one function (`log_page_buffer.c:6310+`). One retention policy and monitor should cover them together. |
| V17, V18 (physical undo, slot reuse, horizon-dependent undo) | **Storage track** (`slotted_page.c` `spage_insert_for_recovery`, heap undo), **Recovery track** (compensation redo = undo function) | These can be fixed only by changing undo semantics for space-freeing operations, as ADR-0008 did for OOS chunks. |
| V21 (MVCCID self-lock) | **Lock-manager track** | Any AA model must replace node-local MVCCID waits first. |
| V7, V10 (horizon pinning) | **Query or session layer** (READ COMMITTED statement end, connection pools) | Advancing the horizon at statement end needs a well-defined statement boundary (`logtb_invalidate_snapshot_data` callers). |
| V3 (abort ordering) | **Recovery track** (undo error handling, `log_rollback_record` continues after an undo error, see `reclaim-engine-facts.md` Q1 gap 2) | A fail-stop on undo error is a recovery policy decision. |

Order of fixes: V5 → V4. V8 → V9 → (V11, V15, V20 resolved structurally). V21 and V1-V3 before any AA (a)/(b) prototype.

---

## 5. Recommended projects

### Phase A starters (small, landable on develop, disk and protocol compatible)

1. **Stop the release-mode vacuum page loop (V13.1).** Advance `page_ptr` before `continue` in `vacuum_heap` (`vacuum.c:1646-1655`). Mark the block interrupted with a per-block retry counter. Raise a server-level error after N retries. About 20 lines. A unit test can inject a page error. Also keep B-tree vacuum failures out of "complete" (`3969-3984`).
2. **Fix `complete_sub_mvcc` (V23).** One line.
3. **Vacuum and horizon observability (V7, V10, V11, V12).** Expose in `statdump` and `vacuum_dump`: horizon age, the tran index or client holding the horizon, the age of the oldest unvacuumed block, archives held for vacuum, "held by TDE", and per-block rerun counts. Read-only; no format change. Precondition for any tuning.
4. **Advance the READ COMMITTED horizon at statement end (V7).** At `logtb_invalidate_snapshot_data`, reset or raise the transaction's lowest-visible slot under the same order rules as `share_lowest_visible`. Needs a TLA+ or Z3 check of the `MVCCID_ALL_VISIBLE` handshake (`mvcc_table.cpp:317-344`). Benefit: idle or long READ COMMITTED sessions stop pinning vacuum.
5. **Master lookahead past blocks that are not ready (V10).** Replace `break` (`vacuum.c:3482-3488`) with a bounded skip. The cursor already tolerates holes (in-progress and vacuumed entries).
6. **Move unique-stats logging out of `complete_mvcc` (V5).** Call `logtb_tran_update_all_global_unique_stats` before taking `m_active_trans_mutex`. Precondition for item 9.
7. **Server-mode dropped-files cleanup (V16).** Call `vacuum_cleanup_dropped_files` from the master when the cutoff passes.
8. **Deterministic undo for `vacuum_rv_check_at_undo` (V18).** Log the strip decision, so that runtime and replay produce identical pages. Small; makes later physical log shipping possible.
9. **Experiment: publish commit after durability (V4).** Only for transactions without postpones, behind a parameter. Measure the window first (item 3).
10. **Re-sync the vacuum slot-undo TLA+ model with develop (V17).** It is currently OUT OF SYNC. Verification debt on the most defect-prone path.

### Phase B (major version, breaking formats)

- **B1. Version store separate from the WAL (V8, V9, V11, V15, V20).** Undo or version segments in data volumes. `prev_version_lsa` becomes a version-store pointer. Vacuum is driven by segment metadata instead of log blocks. Log archives are needed only for recovery, HA and CDC.
- **B2. Commit-status store and commit timestamps (V1, V2, V3, V4).** A CLOG-like status or commit-timestamp map. Snapshots become a read timestamp. Visibility no longer needs "undo before inactive", and commit can be published after durability.
- **B3. Non-undoable space reclamation everywhere (V17).** Extend ADR-0008's "decide, then reclaim redo-only after finality" from OOS chunks to heap slots and overflow pages, so that no physical undo of freed space remains.
- **B4. Mergeable unique statistics (V5).** Per-node deltas instead of absolute logged counters.

### Phase C (AA runtime and coordination)

- Model (a) needs: a global ID or timestamp oracle (V1), global commit status (V3), a global horizon from per-node minima (V6, V7), vacuum ownership partitioned by page or table (V9, V22), a global page lock or logical undo for vacuum (V17), node-qualified version pointers or a shared version store (V8), and a global transaction-wait service (V21). **Verdict from this track: (a) is not feasible without B1 and B2 first.**
- Model (b) needs: restamping of replicated rows with local IDs (the HA applier already does this, `log_applier.c:4501-4560`) and conflict certification instead of MVCCID waits (V21). Vacuum stays per node. **Verdict: (b) reuses today's vacuum unchanged. It is the cheapest path for the vacuum and MVCC track, but conflict semantics move to the replication layer.**
- Model (c) needs: almost nothing from vacuum. It inherits V4 (visibility order differs from log order on the master) and V11 (archive pinning adds to copylogdb retention). **Verdict: lowest vacuum risk, but it is not true AA without the conflict handling of (b).**

---

## 6. Open questions

1. V4: how long is the window between `logtb_complete_mvcc` and the commit flush under a real load with OOS postpones? Can a reproduction (reader sees T1, kill -9 before the T1 commit flush) be scripted with fault injection? (INFERRED today.)
2. V13: which `vacuum_heap_page` errors are deterministic in practice (a corrupt record, `heap_ovf_delete` failure, an OOS file missing)? Has any field report shown a vacuum worker at 100 % CPU with no progress?
3. V14: has `Cannot produce new log block data! The buffer is already full.` ever appeared in field logs? Does `vacuum_recover_lost_block_data` cover a gap in the middle? I did not read that function in full (6345-6600).
4. V7: is the "register once per transaction" rule for READ COMMITTED intentional (to protect cursors that cross statements, holdable cursors)? Which callers depend on it?
5. V12: is DML on unencrypted tables allowed while the TDE key is missing? If yes, the vacuum stop is a real trap. If no, V12 is moot.
6. V15: what share of vacuum time goes to insid-only work (`PSTAT_HEAP_INSID_VACUUMS` vs `PSTAT_HEAP_REMOVE_VACUUMS`; B-tree insid vs object removal)? Measure on a TPC-C-like load.
7. AA (a) feasibility: does the storage track find a way to qualify LSAs and page ownership that would make V8, V9 and V17 solvable without B1 and B3? This track says no.
8. The `cbrd-27858` TLA+ model is OUT OF SYNC. Is the unit test `OosServerVacuumCrashRecovery.*` enough evidence for the current postpone shape, or should the model be re-synced before any Phase B change to vacuum?
