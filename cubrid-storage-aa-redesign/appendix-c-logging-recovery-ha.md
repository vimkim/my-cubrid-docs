# Track 3 — Logging / Recovery / HA: structural defects and Active-Active implications

> 이 문서는 [제안서](proposal.md)의 부록 C이다. 범위: LSA와 LOG_CS, 물리 로깅, 복제 레코드, applylogdb, 복구, 2PC. `file:line` 인용의 정확성을 보존하기 위해 트랙 원문(영어)을 그대로 싣는다. 한국어 요약과 결정은 제안서에 있다.

- Source: CUBRID `develop` @ dd84074ab80659cbc9300d01b36803c032a7a06c (CUBRID develop, 2026-12-10). All `file:line` are relative to that repo root at that commit.
- Status: DONE (25 findings: LG-01..10 logging core, HA-01..08 replication/HA, RC-01..07 recovery)
- Work-tracker: #1258, Herdr Space w32N, tab w32N:t4. Read-only; nothing built or run.
- AA models: (a) shared/disaggregated-storage AA (RAC / PolarDB / Aurora); (b) shared-nothing multi-master (logical replication or consensus); (c) extending current HA (copylogdb/applylogdb)
- Phases: A = incremental, disk/protocol compatible; B = major-version breaking redesign; C = AA runtime/coordination

## 0. Executive summary

1. **Model (c) is not viable as an AA path.** Current HA is single-writer by construction (HA-01): standby rejects writes, applied changes are never re-logged (no origin id), heartbeat fails back a second master. On top: no conflict detection (HA-05), PK-less tables silently skipped (HA-02), master physical row bytes installed on the slave (HA-03, LG-07), one single-threaded applier (HA-04), DDL as SQL text (HA-06), serials as absolute values (HA-07), positions as master LSAs (HA-08). Extending it to AA means replacing every component.
2. **Model (a) is blocked by the log's single-node assumptions**: one LSA order under one mutex that also carries vacuum/checkpoint state (LG-01), one page LSA as the only redo idempotence key with slot-addressed redo (LG-06), single TRANID/MVCCID counters (RC-06), old MVCC versions read out of the WAL (LG-05), offline whole-DB recovery (RC-01). Feasible only after Phase B log/MVCC redesign.
3. **Model (b) needs a real logical change stream that does not exist yet.** Today's "logical" records are pointers into physical records (LG-07), split across HA and CDC side channels (LG-08), without origin, global position or conflict hooks. Building that stream (Phase A/B) is the common prerequisite for (b) and also fixes the worst HA/CDC defects for the single-master product.
4. **Single-node bottlenecks worth Phase A regardless of AA**: LOG_CS mixes drain/write/fsync/archive/reads (LG-02), HA shipping runs inside LOG_CS (LG-03), checkpoint stalls appends (RC-05), recovery is serial (RC-01).

## 1. Scope and files read

- Logging core: `src/transaction/log_append.cpp`, `log_append.hpp`, `log_prior_inflight.hpp`, `log_page_buffer.c` (flush, group commit, archive, checkpoint), `log_manager.c` (commit/abort, LOG_CS, flush daemon, supplemental log, sysop), `log_record.hpp`, `log_lsa.hpp`, `log_impl.h`, `log_storage.hpp`, `src/storage/storage_common.h`, `src/storage/heap_file.c` (prev-version walk, supplemental emit), `src/transaction/mvcc.h`, `src/base/system_parameter.c` (archive params).
- HA / replication: `src/transaction/replication.c`, `log_applier.c`, `log_applier.h`, `log_writer.c`, `log_writer.h`, `log_comm.c`, `locator_sr.c` (repl emit and `xlocator_repl_force`), `src/query/serial.c`, `src/query/execute_statement.c`, `execute_schema.c`, `src/base/object_representation_sr.c`, `src/connection/server_support.c`, `src/executables/master_heartbeat.c`, `util_cs.c`, `src/loaddb/load_server_loader.cpp`.
- Recovery: `src/transaction/log_recovery.c`, `log_recovery_redo.hpp`, `log_recovery_redo_parallel.cpp`, `recovery.h`, `recovery.c`, `log_2pc.c`, `log_tran_table.c`, `mvcc_table.cpp`, `log_postpone_cache.cpp`, `src/storage/double_write_buffer.cpp`, `file_io.h`, `page_buffer.c`, `btree.c`.
- Method: two in-process read-only subagents (HA path; recovery path) produced candidate evidence; every decisive line quoted below was re-read by me at dd84074ab8. Lines marked "agent read" were reported by a subagent and spot-checked only for neighbouring lines; anything not read in code is marked INFERRED.
- Existing docs used (cited, not duplicated): ../log-manager/cubrid-log-manager-overview_4cfc837_claude.md (map of append/flush/recovery at an older commit; line numbers there are stale), ../log-manager/CONTEXT.md (LSA glossary), ../cdc-ha-failover/cdc-ha-failover-analysis-4cfc8370e-claude.md (CDC bookmark = node-local LSA, GTID gap), ../cbrd-26659/oos-ha-bugs-explained-ko_e3589ae_codex.md (CBRD-27800/27801 applier buffer/PK defects), ../sa-mode-removal/SA_MODE-libcubridsa-removal-roadmap.md (SA_MODE emits no repl records — see HA-01/`log_comm.c:272-313`).

## 2. Findings table

| ID | Title | Severity | Key file:line | AA impact (a / b / c) |
|---|---|---|---|---|
| LG-01 | One global LSA order under `prior_lsa_mutex`, which also carries vacuum/MVCC/checkpoint state | High (Crit. for a) | src/transaction/log_append.cpp:1407-1582 | blocker / needs global commit order / n.c. |
| LG-02 | LOG_CS mixes drain, write, fsync, archive and log reads | High | src/transaction/log_manager.c:11179-11199; log_page_buffer.c:3383 | must split / caps node / ship path inside |
| LG-03 | HA shipping inside flush: LOG_CS held while waiting for log writer threads | High | src/transaction/log_page_buffer.c:3983-4015; log_writer.c:2812-2870 | – / must be async / scaling limit |
| LG-04 | Locks released before commit is durable; durability = local `nxio_lsa` | Medium | src/transaction/log_manager.c:5635-5663; log_page_buffer.c:4113-4220 | global durable SCN / certify point / failover loss |
| LG-05 | MVCC old versions read out of the WAL | High | src/storage/heap_file.c:33870-33950; src/transaction/mvcc.h:45 | blocker / ok / ok |
| LG-06 | Physiological redo: (vol,page,offset/slot) + single page LSA idempotence | Critical | src/transaction/log_record.hpp:160-167; log_recovery.c:546-554 | needs global page LSN + ownership / unusable cross-node / – |
| LG-07 | Repl records are LSA pointers into physical records; applier decodes heap/ovf/OOS | High | src/transaction/log_record.hpp:231-237; log_applier.c:5767-5830 | – / blocker / every format change breaks HA |
| LG-08 | Four side channels in one WAL (physical, HA, CDC, vacuum chain) | Medium | src/transaction/log_record.hpp:116-139; log_manager.c:5310-5330 | ok / needs one stream / double maintenance |
| LG-09 | LSA = page geometry (`pageid:48`,`offset:16`), log page size fixed | Medium | src/transaction/log_lsa.hpp; log_impl.h:122 | translation everywhere / peer coupling / peer coupling |
| LG-10 | HA archive retention opt-in, only for connected standbys | Medium | src/base/system_parameter.c:3110-3116; log_page_buffer.c:6355-6385 | – / needs repl slots / rebuild risk |
| HA-01 | HA is single-writer by construction (write refusal, no re-emit, split-brain failback) | Critical (for c) | src/transaction/log_comm.c:272-313; master_heartbeat.c:910-937 | – / needs origin+membership / blocker |
| HA-02 | Row identity by PK; PK-less tables silently not replicated | High | src/transaction/locator_sr.c:11126-11131; execute_schema.c:10412-10415 | – / needs global row key / silent divergence |
| HA-03 | Applier installs master's record bytes; rep id overwritten | High | src/transaction/locator_sr.c:9181-9192 | – / blocker / no mixed versions |
| HA-04 | Single-threaded applier, time-batched commits | High | src/transaction/log_applier.c:9923, 472-476 | – / needs parallel apply / N×(N-1) appliers |
| HA-05 | No conflict detection; failed rows skipped; FK bypass | Critical (for b,c) | src/transaction/locator_sr.c:9697-9711, 5711-5715 | – / needs certification / blocker |
| HA-06 | DDL / USE_SBR DML as SQL text, re-executed | High | src/transaction/log_applier.c:6984-7200; execute_statement.c:518-546 | – / needs ordered catalog changes / no DDL order |
| HA-07 | Serials replicated as absolute `_db_serial` row image | High (for AA) | src/query/serial.c:1743-1762 | global sequence / step/offset or leases / duplicates |
| HA-08 | SEMISYNC=SYNC=fetched; positions are master LSAs; no GTID | Medium/High | src/executables/util_cs.c:3743-3747; log_applier.c:7522 | – / needs (origin,seq) / blocker for merge |
| RC-01 | Serial, boot-blocking recovery; one-thread analysis/undo; redo dispatcher | High | src/transaction/log_recovery.c:773, 2712, 5208; log_recovery_redo_parallel.cpp:628 | needs online per-instance recovery / RTO / RTO |
| RC-02 | `LOG_RCVINDEX` positional on-disk format; release-level compat only | High | src/transaction/recovery.h:38-41, 200-204; recovery.c:56 | same binary everywhere / via logical only / mixed-version break |
| RC-03 | Logical undo inside sysops; six sysop end types; many recovery paths | Medium | src/transaction/log_recovery.c:375-404; log_record.hpp:295-303 | survivor undo on shared pages / local / local |
| RC-04 | MVCC visibility before postpone and commit record | Medium (part INFERRED) | src/transaction/log_manager.c:5602-5655 | global commit SCN / certify before visible / – |
| RC-05 | Checkpoint full pool scan + trantable snapshot under 3 locks | Medium | src/transaction/log_page_buffer.c:7379-7556; page_buffer.c:4800 | per-instance ckpt / local / local |
| RC-06 | TRANID / MVCCID / trantable single-node | High (for a) | src/transaction/log_tran_table.c:2028-2043; mvcc_table.cpp:624-631 | blocker / commit order only / – |
| RC-07 | 2PC gtrid 32-bit non-unique, synchronous votes | Medium | src/transaction/log_2pc.c:355-435, 405 | – / seed for distributed commit / – |

(n.c. = no change needed; "–" = not applicable to that model.)

## 3. Findings in detail


### LG-01 One global LSA order, assigned under one mutex that also carries vacuum, MVCC and recovery bookkeeping

- Severity: **High** (Critical for model a). Every log-producing thread in the server goes through one `std::mutex`, and the LSA it hands out is the only ordering primitive that recovery, vacuum, HA and page WAL checks use.
- Evidence:
  - `src/transaction/log_append.hpp:130-148` `struct log_prior_lsa_info { LOG_LSA_ATOMIC prior_lsa; ... LOG_PRIOR_NODE *prior_list_header; ... std::mutex prior_lsa_mutex; }`, one instance `log_Gl.prior_info`.
  - `src/transaction/log_append.cpp:1407-1589` `prior_lsa_next_record_internal()`: lock at `:1420`, `log_Prior_lsa = log_Gl.prior_info.prior_lsa.load ()`, link into the single list at `:1566-1575`, publish at `:1560`.
  - In the same critical section: `vacuum_produce_log_block_data()` at `:1437` (vacuum block boundary), `prior_update_header_mvcc_info()` at `:1482` (global `log_Gl.hdr.mvcc_op_log_lsa` chain), and transaction-state transitions that checkpoint depends on, for example `:1502-1503`:
    ```c
    /* for correct checkpoint, this state change must be done under the protection of prior_lsa_mutex */
    tdes->state = TRAN_UNACTIVE_TOPOPE_COMMITTED_WITH_POSTPONE;
    ```
  - `LOG_RECORD_HEADER` (`src/transaction/log_record.hpp:150-157`) chains `prev_tranlsa`/`back_lsa`/`forw_lsa`: one physical byte stream.
- Mechanism: (1) a worker builds a `LOG_PRIOR_NODE` outside the lock; (2) takes `prior_lsa_mutex`; (3) receives `start_lsa = prior_lsa`, advances it by arithmetic over `LOGAREA_SIZE`; (4) while still holding it, appends to the global MVCC op chain (`vacuum_info->prev_mvcc_op_log_lsa = log_Gl.hdr.mvcc_op_log_lsa`), possibly produces a vacuum block, sets `tdes->rcv.*` LSAs and `tdes->state`; (5) links the node. So the LSA is a total order over all transactions, MVCC operations and sysops of the node, and checkpoint, vacuum and recovery all assume that one total order.
- AA impact:
  - (a) Blocker. A RAC/Aurora design needs either per-instance redo threads merged by a global SCN, or one log service. Here the LSA is a byte address in one file (`pageid:48, offset:16`, see LG-09), the vacuum chain is one linked list in `log_Gl.hdr`, and checkpoint correctness is tied to this mutex. A second instance cannot append without a cross-node lock on this mutex.
  - (b) Each node keeps its own LSA space (fine), but nothing in the log can order transactions across nodes, so a global commit order (HLC/GTS) must be added above it.
  - (c) Matches the one-writer design; no change needed but no scale-out either.
- Remediation: Phase A — move vacuum block production and MVCC header updates out of the mutex into the drain (they need order, not the mutex) and measure `PSTAT_PRIOR_LSA_LIST_MAXED`; Phase B — split "log position" (LSN as a monotonic 64-bit byte offset) from "page geometry", add a per-record commit timestamp/SCN field; Phase C — per-instance log streams + global SCN merge for model (a), or HLC commit timestamps for model (b).

### LG-02 LOG_CS is one coarse critical section for drain, page write, fsync, archive, header and many log readers

- Severity: **High**. Group commit throughput, archive creation, HA shipping and some MVCC reads all queue on one reader/writer csect.
- Evidence:
  - `src/transaction/log_manager.c:17232-17240` `LOG_CS_ENTER()` = `csect_enter (thread_p, CSECT_LOG, INF_WAIT)`.
  - Call sites: 26 in `log_manager.c`, 25 in `log_page_buffer.c`, 3 in `log_recovery.c`, 3 in `log_append.cpp`, 2 in `log_writer.c`, plus `src/storage/heap_file.c:33906`, `src/query/vacuum.c:1209`, `src/transaction/log_tran_table.c:473`, `src/transaction/flashback.c` (grep `LOG_CS_ENTER`).
  - Flush daemon: `log_manager.c:11179-11199` `log_flush_execute()` holds LOG_CS across `logpb_flush_pages_direct()` = drain (`logpb_prior_lsa_append_all_list`, `log_page_buffer.c:3216`) + write + `fileio_synchronize` (`log_page_buffer.c:3841`, `:3904`) + the HA writer handshake (LG-03). `logpb_flush_all_append_pages()` asserts LOG_CS ownership at `log_page_buffer.c:3383`.
  - MVCC reader path: `src/storage/heap_file.c:33895-33912` — when a previous version is neither in the in-flight window nor copied, the reader takes LOG_CS to force a drain (`LOG_CS_ENTER; logpb_prior_lsa_append_all_list; LOG_CS_EXIT`).
  - Archive removal takes LOG_CS: `log_page_buffer.c:6340`.
- Mechanism: (1) commit appends LOG_COMMIT, then waits on `gc_cond` (LG-04); (2) the flush daemon takes LOG_CS in write mode, drains the whole prior list, writes the dirty log pages, fsyncs, and in HA waits for the log writer threads; (3) for that whole time, any thread that needs LOG_CS (log page fetch for rollback `LOG_CS_FORCE_USE`, archive, checkpoint, prev-version reader on a window miss) blocks. One fsync latency plus, in HA, one standby round trip is serialized per flush.
- AA impact: (a) a shared log service would need this split into append (lock-free reserve), durability (ack by a log store quorum), and read (immutable segments) roles — the current csect mixes all three; (b) not a cross-node blocker but caps single-node commit rate that each master must sustain; (c) the HA ship path is inside it (LG-03).
- Remediation: Phase A — separate "copy to buffer" (drain) from "write+fsync" so drain does not hold the csect across I/O; make log page fetch of already-flushed pages lock-free (pages below `nxio_lsa` are immutable). Phase B — segment-based log files with immutable sealed segments readable without LOG_CS.

### LG-03 HA log shipping runs inside the log flush: the flusher holds LOG_CS while it waits for every log writer thread to send pages to copylogdb

- Severity: **High**. In SYNC/SEMISYNC mode, the standby network round trip becomes part of LOG_CS hold time, so every committing transaction pays it, and a slow standby slows the master.
- Evidence:
  - `src/transaction/log_page_buffer.c:3595-3652`: at flush start, if `!HA_DISABLED ()`, the flusher takes `flush_start_mutex` + `wr_list_mutex`, moves every `LOGWR_STATUS_WAIT` entry to `LOGWR_STATUS_FETCH`, and wakes the log writer threads (LWT).
  - `src/transaction/log_page_buffer.c:3983-4015`: after fsync, still under LOG_CS (asserted at `:3383`):
    ```c
    writer_info->flush_completed = true;
    rv = pthread_cond_broadcast (&writer_info->flush_wait_cond);
    ...
    if (entry != NULL)
      rv = pthread_cond_wait (&writer_info->flush_end_cond, &writer_info->flush_end_mutex);
    ```
    `pthread_cond_wait` has no timeout.
  - `src/transaction/log_writer.c:2812-2870` `xlogwr_get_log_pages()`: the LWT waits for `flush_completed`, packs pages, `xlog_send_log_pages_to_client()`, then `xlog_get_page_request_with_reply()` with `PRM_ID_HA_COPY_LOG_TIMEOUT`; only after that does `logwr_write_end()` (`:2559-2581`) signal `flush_end_cond`. In ASYNC the writer is ended before the send (`:2837-2843`).
- Mechanism (SYNC): flush daemon takes LOG_CS → writes + fsyncs → broadcasts `flush_wait_cond` → each LWT sends the new pages over TCP and waits for copylogdb's next request (that is its ack) → last LWT signals `flush_end_cond` → flusher releases LOG_CS → `gc_cond` broadcast releases committers. One slow or stalled standby holds LOG_CS up to `ha_copy_log_timeout`.
- AA impact: (a) n/a (no shipping) but shows that durability ack is coupled to the local flush lock — an Aurora-style quorum ack must be asynchronous to the append lock; (b) logical replication must not sit on the local flush path; (c) adding more masters/standbys multiplies LWT entries waited on inside LOG_CS — a structural scaling limit of extending HA.
- Remediation: Phase A — release LOG_CS before waiting for LWTs; make committers wait on a separate "replicated_lsa" watermark (like `nxio_lsa`) instead of making the flusher wait; Phase C — quorum log service with its own durable-LSN watermark.

### LG-04 Commit releases locks before the commit record is durable, and durability is a single `nxio_lsa` watermark polled with a 1 s timed wait

- Severity: **Medium**. Correct on one node (crash loses both), but it widens the window in which other transactions act on data that a failover can lose.
- Evidence:
  - `src/transaction/log_manager.c:5635-5663` `log_commit_local()`: append commit (with repl info: `log_append_repl_info_and_commit_log`), then `lock_unlock_all (thread_p)` at `:5655`, then `log_change_tran_as_completed()` which calls `logpb_flush_pages()` (`:5111-5119`).
  - `src/transaction/log_page_buffer.c:4113-4220` `logpb_flush_pages()`: with `PRM_ID_LOG_ASYNC_COMMIT` the committer returns without waiting (`need_wait = false`); otherwise loops `while (logpb_need_wal (flush_lsa))` on `pthread_cond_timedwait (&gc_cond, ..., 1000 ms)` (`:4196-4218`).
- Mechanism: T1 appends LOG_COMMIT and releases its locks; T2 reads T1's rows, writes, commits. If T2's commit is flushed in the same group, both are durable together (correct locally). With HA ASYNC/SEMISYNC, the master can crash after T2's client got OK but before copylogdb has the pages; the standby becomes active without T1/T2 (INFERRED from LG-03 + HA modes; the local-crash case is safe because LSA order is preserved).
- AA impact: (a) commit visibility across instances must wait for a global durable SCN, not local `nxio_lsa`; (b) a multi-master certifier needs a "certified/durable" point that is not the local flush; (c) shows why HA ASYNC/SEMISYNC lose acknowledged commits on failover.
- Remediation: Phase A — document and expose a `commit_wait=replicated` option that waits on a replicated watermark; Phase C — commit protocol waits on global durability before ack.

### LG-05 MVCC previous versions are read out of the WAL: snapshot reads depend on the local log buffer and log files

- Severity: **High** (blocker for model a). The heap keeps only the newest version; older versions are undo images inside log records, reached by `prev_version_lsa`.
- Evidence:
  - `src/transaction/mvcc.h:45` `LOG_LSA prev_version_lsa; /* log address of previous version */` in the MVCC record header.
  - `src/storage/heap_file.c:33870-33950` `heap_get_undo_record_for_version()`: reads the version from the in-flight prior node (`log_get_undo_record_from_inflight`, `:33884`), else forces a drain under LOG_CS (`:33906`), else from the log page buffer (`log_get_undo_record_from_buffer`, `:33929`), else `logpb_fetch_page (..., LOG_CS_SAFE_READER, ...)` (`:33943`) and `log_get_undo_record()`.
  - `src/transaction/log_prior_inflight.hpp:20-26`: a whole subsystem (CBRD-27048, commit `68bf13886a`) exists only to avoid forcing a drain when a reader chases a version that is still in the prior list.
- Mechanism: a reader with an old snapshot walks `prev_version_lsa` from the heap record; each hop is a log read, possibly a disk read of an archived log page, possibly a LOG_CS drain. The undo image format (`RVHF_*` undo data, possibly LZ4-zipped and XOR-diffed, `log_append.cpp` `prior_lsa_gen_undoredo_record_from_crumbs`) is therefore also a read-path format.
- AA impact: (a) every compute instance would need low-latency random read access to every other instance's log to serve snapshot reads of rows those instances updated — a remote log read per version hop; Aurora/PolarDB avoid this with page-local undo or versioned page stores; (b) each node reads its own log (no new problem), but a logical-replication applier on another node creates local versions in its own log (fine); (c) no change.
- Remediation: Phase B — move old versions out of the WAL into an undo/version store keyed by row (or in-page version chains), so the log becomes write-only for recovery; Phase A — measure `PSTAT_PRIOR_INFLIGHT_WINDOW_MISS` and archive reads on long snapshots. Cross-track: vacuum track (vacuum also reads the log).

### LG-06 Physiological redo: every data log record is addressed by (volid, pageid, offset/slot) and replayed by a page-layout-specific RV function

- Severity: **Critical** for Phase B and models (a)/(b). The log format is a function of the slotted-page/heap/B-tree physical layout, so any storage redesign is a log format break, and the log cannot be applied to a node with a different layout.
- Evidence:
  - `src/transaction/log_record.hpp:160-167`:
    ```c
    struct log_data {
      LOG_RCVINDEX rcvindex;  /* Index to recovery function */
      PAGEID pageid;          /* Pageid of recovery data */
      PGLENGTH offset;        /* offset of recovery data in pageid */
      VOLID volid;            /* Volume identifier of recovery data */
    };
    ```
    embedded in `LOG_REC_UNDOREDO` / `LOG_REC_UNDO` / `LOG_REC_REDO` (`:170-191`) and their MVCC variants (`:205-229`).
  - `src/transaction/log_append.hpp:150-158`: offset bits double as flags for partial record updates (`LOG_RV_RECORD_INSERT 0x8000`, `LOG_RV_RECORD_DELETE 0x4000`, `LOG_RV_RECORD_UPDATE_PARTIAL`), that is the "offset" field is reused as slot-id-plus-op flags.
  - Page LSA stamping: `pgbuf_set_lsa()` after each append (see RC section for the redo check), so the page header LSA is compared to the record LSA during redo.
  - `rcvindex` is an enum index into the fixed `RV_fun[]` table (`src/transaction/recovery.c`), details in RC-*.
  - Redo idempotence key is the single page LSA: `log_rv_fix_page_and_check_redo_is_needed()` `src/transaction/log_recovery.c:526-565` — `const log_lsa *const rcv_page_ptr = pgbuf_get_lsa (rcv.pgptr); if (rcv_lsa <= *rcv_page_ptr) { /* already applied */ ... return false; }` (`:546-554`).
  - Slot-addressed redo functions: `heap_rv_redo_insert` `src/storage/heap_file.c:24208` `slotid = rcv->offset;` then `:24226` `spage_insert_for_recovery (thread_p, rcv->pgptr, slotid, &recdes);`; B-tree `src/storage/btree.c:35799-35800` `flags = rcv->offset & BTREE_RV_FLAGS_MASK; slotid = rcv->offset & (~BTREE_RV_FLAGS_MASK);`.
- Mechanism: redo of `RVHF_INSERT` at (vol, page, slot) calls the heap/slotted-page redo function, which writes the record into that exact slot; if the target page layout (slot directory, record header, MVCC header) differs, the redo is wrong. The same records are what HA applier (LG-07) and CDC (LG-08) decode.
- AA impact: (a) shared storage can keep physiological logging (Aurora does), but needs a global page LSN/SCN and page ownership so two instances never redo the same page from two LSA spaces (one `LOG_LSA` in the page header cannot order two logs); (b) physical log is useless across nodes — a separate logical log is required (exists today only as LOG_REPLICATION_*, LG-07); (c) no change.
- Remediation: Phase B — version the record payload per rcvindex, add a record-format version in the log header, define page LSN as global; Phase C — page ownership/redo-routing service for (a).

### LG-07 HA "logical" replication records are pointers into physical heap/overflow/OOS records; applylogdb rebuilds rows by decoding physical redo

- Severity: **High**. The replication stream is not self-describing, so applylogdb is bound to the heap record format, overflow page format and OOS chunk format of the master, and every physical-format change also changes the replication protocol.
- Evidence:
  - `src/transaction/log_record.hpp:231-237` `struct log_rec_replication { LOG_LSA lsa; int length; int rcvindex; }` — the `lsa` points at the physical record holding the row image.
  - `src/transaction/replication.c:582` `LSA_COPY (&repl_rec->lsa, &tdes->repl_insert_lsa)`, `:601` `repl_rec->lsa = log_Gl.prior_info.prior_lsa`, `:605` `LSA_COPY (&repl_rec->lsa, &tdes->tail_lsa)`, `:613` `LSA_COPY (&repl_rec->lsa, &oos_lsa)`; update path `:236-269` `repl_add_update_lsa()`.
  - `src/transaction/log_applier.c:5767-5830` `la_get_recdes()`: reads the log record at that LSA, then decodes by physical rcvindex: `RVOVF_CHANGE_LINK` → `la_get_overflow_recdes (..., RVOVF_PAGE_UPDATE)`, `REC_BIGONE` → overflow pages, `RVHF_INSERT && REC_ASSIGN_ADDRESS` → `la_get_next_update_log()`, `REC_RELOCATION` → `la_get_relocation_recdes()`.
  - `src/transaction/log_applier.c:6370-6371` `la_apply_update_log()` accepts only `RVHF_UPDATE`, `RVOVF_CHANGE_LINK`, `RVHF_MVCC_INSERT`, `RVHF_UPDATE_NOTIFY_VACUUM`, `RVHF_INSERT_NEWHOME`.
  - `src/transaction/log_record.hpp:140-143` `LOG_DUMMY_OOS_RECORD = 53`: a new physical marker record added on the master only "so the slave applier can distinguish a multi-chunk OOS record"; applier side `log_applier.c:5110-5121`, `:5399`, `:5479`, `:6599`, `:6640`.
  - CDC uses the same pointer design: `log_manager.c:5310-5330` `log_append_supplemental_lsa()` stores `classoid + undo_lsa/redo_lsa` (24 bytes) and the consumer dereferences the physical records.
- Mechanism: master emits RVHF_* physical record (row image in heap format) → at commit, `LOG_REPLICATION_DATA` with `lsa` to it → copylogdb ships all pages → applylogdb finds the repl record, jumps to `lsa`, decodes heap recdes (incl. overflow/relocation/OOS chains spread over several records), then converts it with the master's class representation to DB_VALUEs and runs a client-side insert/update (`db_find_class (item->class_name)`, `log_applier.c:6380`).
- AA impact: (a) n/a; (b) Blocker for using today's records as the logical stream: a multi-master logical log must carry self-contained row images (column values + PK + version), independent of heap layout; (c) every storage change (OOS, Phase B slotted page/OID) needs matching applier decode code; OOS already needed new physical marker records and repeated HA fixes (see ../cbrd-26659/oos-ha-bugs-explained-ko_e3589ae_codex.md).
- Remediation: Phase A — emit an optional self-contained logical row record (values + PK) in LOG_REPLICATION_DATA behind a version flag, keep the LSA pointer for old appliers; Phase B — one logical change record shared by HA, CDC and flashback (LG-08).

### LG-08 Four consumers, four side channels in one WAL: physical undo/redo, HA repl records, CDC supplemental records, vacuum MVCC chain

- Severity: **Medium**. Write amplification and divergence risk: each channel is emitted from a different set of call sites, so a new write path must remember all of them.
- Evidence:
  - Record types `src/transaction/log_record.hpp:116-117` (`LOG_REPLICATION_DATA`, `LOG_REPLICATION_STATEMENT`), `:136-139` (`LOG_SUPPLEMENTAL_INFO`, "transaction user info, DDL statement, undo lsa, redo lsa for DML, or undo images that never retrieved from the log"), `:195-202` `LOG_VACUUM_INFO.prev_mvcc_op_log_lsa` inside MVCC records.
  - CDC emit sites outside log_manager.c: 17 (`grep log_append_supplemental_`), e.g. `src/storage/heap_file.c:29748, 30235, 30677` (undo records), `:32096, 32307, 32600` (LSA pairs), `src/query/serial.c:1239, 1591`, `src/communication/network_interface_sr.cpp:3249-3254` (DDL text).
  - HA emit: `repl_log_insert_internal()` `src/transaction/replication.c:399`; serial special-casing `log_record.hpp:239-243` (`LOG_REPL_SERIAL_PRIOR_VALUE_MAGIC`, `LOG_REPL_SERIAL_ISSUE_MAGIC`).
  - Gate: `log_manager.c:1323` `PRM_ID_SUPPLEMENTAL_LOG`.
- Mechanism: an UPDATE writes the physical MVCC undo/redo (linked into the vacuum chain under `prior_lsa_mutex`), CDC supplemental info + undo image when `supplemental_log>0`, and a repl record at commit when HA is on. DDL is logged as SQL text twice (repl statement, CDC DDL). A write path that adds only the physical record (a new storage feature) silently produces no HA/CDC event.
- AA impact: (a) acceptable (physical only); (b) a multi-master design needs exactly one authoritative logical change stream; today there are two partial ones; (c) every new feature must patch both.
- Remediation: Phase A — inventory and a debug-mode checker that every committed MVCC heap change has a matching repl/CDC event; Phase B — unify into one logical change record type consumed by HA, CDC, flashback.

### LG-09 LSA is a page geometry address (`pageid:48`, `offset:16` within `LOGAREA_SIZE`), and log page size is fixed per database

- Severity: **Medium**. Coupling of log identity to page geometry blocks byte-stream shipping to storage services and makes log page size a format constant.
- Evidence:
  - `src/transaction/log_lsa.hpp` `struct log_lsa { std::int64_t pageid:48; std::int64_t offset:16; }`.
  - `src/transaction/log_impl.h:122` `#define LOGAREA_SIZE (LOG_PAGESIZE - SSIZEOF(LOG_HDRPAGE))`; `src/storage/storage_common.h:99` `#define LOG_PAGESIZE db_Log_page_size`.
  - `src/transaction/log_append.cpp:49-53` `LOG_PRIOR_LSA_LAST_APPEND_OFFSET () { return LOGAREA_SIZE; }` and the "advance when does not fit" arithmetic.
  - Direct-mapped buffer `src/transaction/log_page_buffer.c:433-436` `return log_pageid % log_Pb.num_buffers;` with a "should not happen" dirty-victim path at `:909-923`.
- Mechanism: an LSA is not a byte offset; record lengths and alignment depend on `LOG_PAGESIZE`; all consumers (vacuum blocks `vacuum_get_log_blockid(pageid)`, archive numbers, HA `fpageid` requests, CDC) count in log pages.
- AA impact: (a) a disaggregated log store works in byte/segment ranges; mapping needs translation everywhere; (b)/(c) a node cannot ship to a peer with another log page size.
- Remediation: Phase B — 64-bit byte LSN, page as a container only.

### LG-10 Archive retention for HA is opt-in and only sees standbys that are connected right now

- Severity: **Medium** (operational). Default settings delete archives a lagging standby still needs, which forces a full standby rebuild.
- Evidence:
  - `src/base/system_parameter.c:3110-3116` `force_remove_log_archives` default `true`; `:11138-11150` HA mode does not flip it to `no` (only `HA_MODE_REPLICA` forces `yes`).
  - `src/transaction/log_page_buffer.c:6355-6385` `logpb_remove_archive_logs_exceed_limit()`: only `if (!PRM_ID_FORCE_REMOVE_LOG_ARCHIVES)` is `logwr_get_min_copied_fpageid()` consulted.
  - `src/transaction/log_writer.c:2920-2950` `logwr_get_min_copied_fpageid()`: minimum over the in-memory `writer_list` only — a disconnected copylogdb has no entry; with no entries the result is `NULL_PAGEID` and nothing is deleted (`log_page_buffer.c:6359-6363`).
  - Other holders: vacuum (`:6328`, `:6338`), CDC/flashback (`:6342`, `:6424`), crash recovery (`:6401-6403`).
- Mechanism: default → archives beyond `log_max_archives` deleted regardless of standby; `force_remove_log_archives=no` → no deletion at all while no standby is connected (disk fills) and correct retention only while connected. There is no persistent per-replica "needed from LSA" slot.
- AA impact: (a) n/a; (b) any logical replication design needs persistent replication slots; (c) extending HA to N nodes multiplies this.
- Remediation: Phase A — persistent replica progress records (like replication slots) in the log header or a catalog, used by archive removal.

### HA-01 Current HA is single-writer by construction: standby rejects writes, applied changes are never re-logged, and two masters are treated as split-brain

- Severity: **Critical** for model (c). Not a missing feature flag: three independent mechanisms each assume exactly one writer.
- Evidence:
  - Write refusal: `src/connection/server_support.c:1729-1767` `css_change_ha_server_state()` → `logtb_disable_update()` on STANDBY; request gate `CHECK_MODIFICATION_NO_RETURN` `src/transaction/log_impl.h:223-240` (called from `src/communication/network_sr.c:980`) returns `ER_DB_NO_MODIFICATIONS`; only `BOOT_WRITE_ON_STANDY_CLIENT_TYPE` (applier, RW_BROKER_REPLICA_ONLY, *_WOS tools) is exempt (`src/transaction/boot.h:113-117`).
  - No re-emission: every repl emit site is gated by `!LOG_CHECK_LOG_APPLIER (thread_p) && log_does_allow_replication ()` (e.g. `src/query/serial.c:1743`, `src/transaction/log_manager.c:5633-5634`); `log_does_allow_replication()` `src/transaction/log_comm.c:272-313` returns false unless state is ACTIVE/TO_BE_STANDBY. Record payload has no origin/node id (`replication.c:470-560` packs class name, key, digest only).
  - Split-brain: `src/executables/master_heartbeat.c:910-937` `/* case : split-brain */ ... "Multiple master nodes (%s, %s) are detected"` → `hb_cluster_job_queue (HB_CJOB_FAILBACK, ...)`.
- Mechanism: a change applied by applylogdb on node B is never written as a repl record on B, so B cannot forward it (no cascade, no A↔B); if B also accepted local writes, A would never see them; if both became master, heartbeat forces one to fail back.
- AA impact: (a) n/a; (b) needs origin-tagged change records, loop prevention by origin id, and a membership/consensus layer instead of heartbeat failback; (c) blocker — AA by "extending HA" means rewriting the emit gate, the payload, the applier and heartbeat, i.e. a new system.
- Remediation: Phase A — add origin node id + per-origin sequence to repl records (ignored by old appliers); Phase C — membership via consensus (Raft) instead of heartbeat score failback.

### HA-02 Row identity on the slave is a replication key (PK); tables without one are silently not replicated

- Severity: **High**. Silent divergence by default; in AA the same gap becomes unresolvable conflicts.
- Evidence:
  - `src/transaction/locator_sr.c:11126-11131` `/* No need to replicate this record since there is no primary key */ repl_info->need_replication = false;` (also `:11668`).
  - Lookup by key on the slave: `locator_repl_prepare_force()` `src/transaction/locator_sr.c:9196-9202` `xbtree_find_unique (...) != BTREE_KEY_FOUND` → `ER_OBJ_OBJECT_NOT_FOUND`.
  - Candidate keys: `or_is_replication_candidate_key()` `src/base/object_representation_sr.c:4810-4856` (PK always; UNIQUE NOT NULL only with the option).
  - DDL guard is off by default: `src/query/execute_schema.c:10412-10415` returns `NO_ERROR` when `!prm_get_bool_value (PRM_ID_HA_ENABLE_REPLICATION_OPTION)`; that parameter is hidden and defaults to `false` (`src/base/system_parameter.c:5902-5908`).
- Mechanism: CREATE TABLE without PK succeeds in HA; DML on it writes physical log only; the standby keeps the old rows; no error anywhere.
- AA impact: (b) every replicated table needs a stable global row key (PK or hidden row-id independent of OID); (c) same, plus today's silent skip.
- Remediation: Phase A — make the PK requirement visible (warning/err on CREATE TABLE in HA, `SHOW` of non-replicated tables); Phase B — hidden stable row id (not OID) for PK-less tables.

### HA-03 The applier installs the master's physical record bytes on the slave (rep id overwritten, not translated)

- Severity: **High**. Replication requires byte-identical class layout on both sides; object references keep master OIDs (INFERRED: no translation found).
- Evidence:
  - `src/transaction/locator_sr.c:9181-9192` in `locator_repl_prepare_force()`: `last_repr_id = heap_get_class_repr_id (...); error_code = or_replace_rep_id (recdes, last_repr_id);`.
  - Only OOS OIDs are rewritten: `locator_fixup_oos_oids_in_recdes` (`locator_sr.c:9583`); class matched by name `db_find_class (item->class_name)` (`src/transaction/log_applier.c:6380`).
  - Source bytes come from physical log decode (LG-07).
- Mechanism: master row in representation R_m → recdes bytes shipped → slave stamps its own latest rep id on the same bytes → correct only if attribute layout is identical. A rolling schema change or Phase B record-format change on one side breaks it. OID-typed columns / object sets carry master OIDs that mean nothing on the slave (INFERRED).
- AA impact: (a) n/a; (b) blocker — needs value-level (column) change records; (c) prevents mixed-version clusters and online upgrade across a format change.
- Remediation: Phase A — emit/consume DB_VALUE-level images (see LG-07); Phase B — forbid OID-valued user columns in replicated tables or translate them via a global key.

### HA-04 applylogdb is one single-threaded client per peer log, and it merges master transactions into time-based slave commits

- Severity: **High**. Apply throughput caps at one client connection replaying all master changes serially; standby lag grows with master concurrency.
- Evidence:
  - Main loop `la_apply_log_file()` `src/transaction/log_applier.c:9923` (outer `while` `:10100`, per-record `la_log_record_process` `:10386`, `la_check_time_commit` `:10439`); FIFO `la_apply_commit_list()` `:7723` → `la_apply_repl_log()` per item `:7539-7604`.
  - Parallelism is a TODO: `log_applier.c:472-476` `/* TODO(CBRD-26618): when parallel applylogdb is introduced, migrate these globals ... */`. The only `pthread_create` is the TDE key thread (`:11135`).
  - `la_check_time_commit()` `:8536-8615` / `la_log_commit()` `:8359-8401`: flush items → update `_db_ha_apply_info` → `db_commit_transaction` — several master transactions in one slave transaction.
- Mechanism: master runs N concurrent writers with group commit; applier replays them one by one through the client API (`ws_add_to_repl_obj_list` → `xlocator_repl_force`), with per-row server round trips batched by `LA_MAX_UNFLUSHED_REPL_ITEMS`.
- AA impact: (b) any multi-master scheme needs parallel apply with dependency tracking (write-set / key hashing); (c) each additional master adds another single-threaded applier on every node (N×(N-1) appliers).
- Remediation: Phase A — CBRD-26618 parallel apply by key hash with commit-order barrier; Phase C — write-set based parallel apply.

### HA-05 No conflict detection or resolution: failed rows are logged, counted and skipped; FK checks are bypassed

- Severity: **Critical** for models (b)/(c). Divergence is accepted silently and permanently.
- Evidence:
  - `src/transaction/locator_sr.c:9697-9711` in `xlocator_repl_force()`:
    ```c
    locator_repl_add_error_to_copyarea (reply_area, &reply_recdes, obj, &key_value, er_errid (), er_msg ());
    error_code = NO_ERROR;
    num_continue_on_error++;
    ```
  - Client side `la_flush_repl_items()` `src/transaction/log_applier.c:5940-6015`: `ER_HA_LA_FAILED_TO_APPLY_*`, `la_Info.fail_counter++`, then continues. Retry only for lock timeout (`LA_RETRY_ON_ERROR`, `src/transaction/log_applier.h:34-40`) and the configured retry list; ignore list `PRM_ID_HA_APPLYLOGDB_IGNORE_ERROR_LIST` (`log_applier.c:2348-2353`).
  - FK bypass: `src/transaction/locator_sr.c:5711-5715` `|| LOG_CHECK_LOG_APPLIER (thread_p)) { /* the log applier skips the restrict check */ continue; }` (also `:4505`, `:6152`, `:6553` per agent read).
  - Statement replication: `src/transaction/replication.c:845-849` "statement replication does not check log conflicts".
  - Missing `_db_serial` row is treated as applied (`serial_repl_skip_missing_row`, `locator_sr.c:9567-9572`).
- Mechanism: update for a key missing on the slave → `ER_OBJ_OBJECT_NOT_FOUND` → row skipped, position advances past it (HA-08) → never retried.
- AA impact: (b) needs certification (write-set conflict check before commit, Galera/Group Replication style) or deterministic resolution (LWW with HLC, CRDT); none of the hooks exist; (c) blocker.
- Remediation: Phase A — "strict" applier mode that stops on first failure and a checksum compare tool (checksumdb exists); Phase C — certification-based commit.

### HA-06 DDL (and USE_SBR DML) are replicated as SQL text and re-executed by `db_execute` on the slave

- Severity: **High**. Non-deterministic expressions and environment differences re-evaluate on the slave.
- Evidence:
  - `is_stmt_based_repl_type()` `src/query/execute_statement.c:518-546` (all DDL + DML with `PT_HINT_USE_SBR`); `do_replicate_statement()` `:18440-18449` returns without logging when there is no `sql_user_text` ("this should be loaddb").
  - `la_apply_statement_log()` `src/transaction/log_applier.c:6984-7200`: `AU_SET_USER`, `db_set_system_parameters_for_ha_repl (item->ha_sys_prm)`, `la_update_query_execute (stmt_text, false)` → `db_execute` (`:6914`); failure → `ER_HA_LA_FAILED_TO_APPLY_STATEMENT`, `fail_counter` (`:7213-7219`).
  - CDC also stores DDL as text: `src/communication/network_interface_sr.cpp:3249-3254` `LOG_SUPPLEMENT_DDL`.
- Mechanism: `CREATE TABLE t AS SELECT ... SYS_DATETIME`, `ALTER ... DEFAULT`, `UPDATE /*+ USE_SBR */ ... RAND()` produce different data on the slave; OIDs/class ids assigned by the slave's own catalog differ from the master's.
- AA impact: (a) n/a (one catalog); (b) needs DDL ordering via consensus and deterministic DDL (catalog change records, not text); (c) concurrent DDL on two masters has no ordering.
- Remediation: Phase A — reject/flag non-deterministic SBR statements in HA; Phase B/C — logical catalog-change records ordered by a global DDL lock/consensus.

### HA-07 Serial / AUTO_INCREMENT state is replicated as an absolute `_db_serial` row image

- Severity: **High** for AA (guaranteed duplicates with two writers); fine for one writer.
- Evidence: `src/query/serial.c:1743-1762` `repl_log_insert_serial_issue()` / `repl_log_insert_serial_write_back()`; markers `LOG_REPL_SERIAL_ISSUE_MAGIC` / `LOG_REPL_SERIAL_PRIOR_VALUE_MAGIC` `src/transaction/log_record.hpp:239-243`; write-back forces replication even under DDL suppression (`src/transaction/replication.c:704-729`); CDC copy `log_append_supplemental_serial` (`src/storage/heap_file.c:25414`, `serial.c:1239, 1591`).
- Mechanism: node A reserves `[cur, cur+cache)` and replicates the new `current_val`; node B independently does the same from its copy; each overwrites the other's row → overlapping values (INFERRED for two writers; single-writer path verified).
- AA impact: (a) needs a global sequence service (one catalog page, but cross-instance lock); (b)/(c) needs per-node offset/step or range allocation from a coordinator.
- Remediation: Phase A — `auto_increment_increment/offset`-style per-node step parameters; Phase C — sequence range leases from a coordinator.

### HA-08 Durability and position semantics: SEMISYNC = SYNC = "copylogdb fetched", positions are master LSAs, skipped rows are lost

- Severity: **Medium/High**. Failover can lose ASYNC tail, and even SYNC does not mean applied; there is no portable logical position (no GTID).
- Evidence:
  - `src/executables/util_cs.c:3743-3747` `/* 'SEMISYNC' is treated as 'SYNC'. */`; modes `src/transaction/log_writer.h:48-53`.
  - ASYNC unregisters before send (`src/transaction/log_writer.c:2837-2843`); SYNC waits for the next page request (`:2857-2859`, `PRM_ID_HA_COPY_LOG_TIMEOUT`).
  - Failover waits for apply: `css_check_ha_log_applier_done` (`src/connection/server_support.c:1720`).
  - Position: `_db_ha_apply_info` updated in the same slave transaction (`la_update_ha_last_applied_info` `log_applier.c:2166-2300`, `la_log_commit` `:8359-8401`); skip-on-restart by `LSA_LE (commit_lsa, &la_Info.last_committed_lsa)` (`:7522`). Failure to update position is logged and returns `NO_ERROR` (`:8388-8398`).
  - CDC has the same problem: bookmark is node-local physical LSA (../cdc-ha-failover/cdc-ha-failover-analysis-4cfc8370e-claude.md §2.3, §6.3).
- Mechanism: positions are (pageid, offset) in a mirrored copy of one master's log; after failover the new master writes a new LSA space; nothing maps "transaction X" across nodes.
- AA impact: (b) needs GTID-like (origin, seq) positions; (c) blocker for merging streams from two writers.
- Remediation: Phase A — add (origin, commit seq) into LOG_COMMIT/repl records and `_db_ha_apply_info`; Phase C — global transaction ids from the commit protocol.

### RC-01 Restart recovery is a serial, boot-blocking pipeline: single-threaded analysis and undo, parallel redo bottlenecked on one dispatcher

- Severity: **High**. Failover/restart time (RTO) grows with log volume since the checkpoint and with the number and size of in-flight transactions; the server accepts no work until undo ends.
- Evidence:
  - `log_recovery()` `src/transaction/log_recovery.c:773` runs inside `log_initialize` (`src/transaction/log_manager.c:1564`) with LOG_CS held; analysis → redo → undo → 2PC → full `logpb_checkpoint` + `pgbuf_flush_all` (`log_recovery.c:1013-1018`).
  - Analysis: `log_recovery_analysis()` `:2712`, one forward `while (!LSA_ISNULL (&lsa))` loop from `log_Gl.hdr.chkpt_lsa`.
  - Undo: `log_recovery_undo()` `:5208`, picks the global max `undo_nxlsa` across all tdes (`:5270-5280`) and walks backwards one record at a time.
  - Parallel redo: `log_recovery_redo()` `:4022`; worker count fixed `MAX (16, num_cpus)` (`:3329-3345`, "minimum_threads_to_redo = 16"); dispatch `src/transaction/log_recovery_redo_parallel.cpp:628` `m_vpid_hash (a_job->get_vpid ()) % m_task_count`; null-VPID and volume records forced synchronous by `log_rv_need_sync_redo()` `log_recovery.c:578-600`; MVCCID / `mvcc_op_log_lsa` / 2PC / sysop bookkeeping on the main thread (agent-read lines `:4263-4302`, `:4545`, `:4610-4620`); workers re-fetch the log page themselves (`log_recovery_redo_parallel.cpp:750`, so pages are read twice — per agent read).
- Mechanism: crash → boot → one thread scans the whole log tail to rebuild the transaction table → one thread decodes every record and hands page records to workers → one thread undoes every loser transaction in global LSA order, generating CLRs, often fetching archived pages → only then are clients accepted. No online/deferred undo (except 2PC prepared transactions which re-acquire locks).
- AA impact: (a) instance recovery in RAC/Aurora must be per-instance and online (survivors keep running while the failed instance's log is redone and its locks released) — the current design is whole-database and offline; (b)/(c) failover RTO of HA promotion includes `css_check_ha_log_applier_done` + this.
- Remediation: Phase A — parallel analysis by log segment, deferred undo after opening the server with loser-row locks (ARIES/"undo in background"), make the worker count a parameter; Phase C — per-instance online recovery.

### RC-02 The recovery index (`LOG_RCVINDEX`) is a positional on-disk format; compatibility is one release-level float

- Severity: **High** for Phase B and for rolling upgrade/mixed-version AA.
- Evidence:
  - `src/transaction/recovery.h:38-41` rule: "NEW ENTRIES SHOULD BE ADDED AT THE BOTTON ... to AVOID OLD DATABASES TO BE RECOVERED UNDER OLD FILE"; `:200-204` "RV_fun[] in recovery.c is positionally indexed by rcvindex ... Renumbering invalidates the recovery logs"; `RVDK_NEWVOL = 0` (`:43`) ... `RV_LAST_LOGID = RVSP_2PC_SAVED_SPACES` (149, `:219`).
  - `struct rvfun RV_fun[]` `src/transaction/recovery.c:56`; ordering check `rv_check_rvfuns()` `recovery.c:994` is `#if !defined (NDEBUG)` only (`recovery.h:268-270`).
  - Version gate is per database, not per record: `LOG_HEADER.db_compatibility` `src/transaction/log_storage.hpp:124`, set `log_page_buffer.c:1415`, checked via `rel_get_disk_compatible` `:2542`.
  - Churn evidence: recent develop commits keep appending indices (`cd9645e5c7` CBRD-28305 → `RVSP_2PC_SAVED_SPACES`, `0f71189047` CBRD-28200 → `RVBT_2PC_UNIQUE_STATS`, `f4c1a82107` CBRD-27761 → `RVHF_BESTSPACE_MAP_*`).
- Mechanism: a log written by release N may contain index k whose redo function changed meaning or does not exist in release N−1; nothing in the record says which payload version it is. HA copies the master's log to a slave binary (applier decodes `RVHF_*`/`RVOVF_*`/`RVOOS_*`, LG-07), so master and slave must agree on the index set.
- AA impact: (a) all instances must run the same binary for redo on shared storage; (b)/(c) mixed-version replication works only through the logical layer — which is itself physical-format bound (LG-07).
- Remediation: Phase A — record-level payload version byte in `LOG_DATA` reserved bits or a new `LOG_REC_*` header flag; release-mode `rv_check_rvfuns`; Phase B — stable string/ID registry for rcvindex with explicit deprecation.

### RC-03 Logical undo and compensation run inside system operations, and sysop/postpone have six end types and dedicated recovery paths

- Severity: **Medium**. Correctness rests on a complex nested protocol; recovery generates new structural log records (B-tree splits) during undo.
- Evidence:
  - `log_rv_undo_record()` `src/transaction/log_recovery.c:224`; for logical records `log_sysop_start` → `RV_fun[rcvindex].undofun` → `log_sysop_end_logical_compensate (thread_p, &rcv->reference_lsa)` (`:375-404`).
  - `LOG_SYSOP_END_TYPE` `src/transaction/log_record.hpp:295-303`: `COMMIT, ABORT, LOGICAL_UNDO, LOGICAL_MVCC_UNDO, LOGICAL_COMPENSATE, LOGICAL_RUN_POSTPONE`; `log_rec_sysop_end` `:316-334` (union of undo / mvcc_undo / compensate_lsa / run_postpone).
  - `log_sysop_commit_internal()` `src/transaction/log_manager.c:4124` appends HA repl info (~`:4188-4193`) and runs sysop postpones before the end record (~`:4198`); `log_sysop_attach_to_outer()` `:4482`; `log_sysop_start_atomic()` `:3961`.
  - Recovery special cases: `log_rv_analysis_sysop_end` `log_recovery.c:1774-1815` (`is_sysop_postpone` disambiguation), `log_recovery_abort_interrupted_sysop` `:4742`, `log_recovery_finish_sysop_postpone` `:4854`, `log_recovery_abort_atomic_sysop` `:5107`.
  - Institutional evidence: postpone/sysop correctness already needed TLA+ models — ../oos/reclaim-model/*.tla (OOS reclaim postpone, ADR-0008: ../oos/adr-0008-confirmation.md), ../cbrd-27945/develop-heap-reservation/DevelopHeapReservation.tla, ../sidecar/model/recovery/SidecarRecovery.tla.
- Mechanism: a B-tree key undo re-traverses the tree from the key (`btree_rv_keyval_undo_insert`, `src/storage/btree.c:24187` per agent read) and may split/merge pages inside a sysop; nested sysops attach postpones to parents; crash in any window needs the right one of several recovery paths.
- AA impact: (a) with shared storage, a surviving instance undoing a dead instance's transaction would run these logical undos against pages other instances are modifying — needs page ownership and the dead instance's sysop state; (b)/(c) local only.
- Remediation: Phase A — model-check (TLA+) the sysop/postpone state machine as one spec; Phase B — reduce end types (e.g. make run-postpone a normal redo-only record), keep logical undo only for B-tree.

### RC-04 Commit ordering: MVCC visibility is published before postpone and before the commit record; deallocation postpones run after the logical commit point

- Severity: **Medium** (one part INFERRED, see below). This ordering defines what "committed" means, and an AA protocol must redefine it.
- Evidence:
  - `log_commit_local()` `src/transaction/log_manager.c:5585`: `logtb_complete_mvcc (thread_p, tdes, true); /* after the commit is visible to new snapshots */` (`:5602-5603`) → `TRAN_UNACTIVE_WILL_COMMIT` (`:5605`) → `log_tran_do_postpone` (`:5619`; `LOG_COMMIT_WITH_POSTPONE`, `:4786`) → `log_append_repl_info_and_commit_log` (`:5636`) → `lock_unlock_all` (`:5655`) → flush wait (LG-04).
  - `log_do_postpone()` `:8727` re-scans the transaction log from `posp_nxlsa` when the postpone cache (`src/transaction/log_postpone_cache.cpp:91-102` limits) overflows.
  - Postpone producers include `RVFL_DESTROY`, `RVFL_DEALLOC`, `RVDK_UNRESERVE_SECTORS`, `RVOOS_RECLAIM_POSTPONE` (per agent read: `file_manager.c:4447, 6367`, `disk_manager.c:5025`).
  - Recovery finishes them: `log_recovery_finish_postpone` `log_recovery.c:4964` appends `LOG_COMMIT` (`:5005`).
- Mechanism: (1) MVCC table marks the MVCCID committed; new snapshots see the changes; (2) postpones run (file/page dealloc); (3) commit record appended; (4) locks released; (5) durable. Lock-free MVCC readers can see data whose commit record is not yet in the log. Whether a reader that then commits can become durable before the writer is **INFERRED / not verified** (the reader's later commit LSA is larger, so a group flush covering the reader covers the writer, which suggests it is safe locally).
- AA impact: (a) cross-instance visibility must be ordered by a global commit SCN assigned with the commit record, not by a local MVCC table flip; (b) certification must happen before step (1); (c) HA ships the commit after step (1).
- Remediation: Phase B — assign a commit sequence/timestamp with the commit record and derive visibility from it (commit-timestamp MVCC), so steps (1) and (3) coincide.

### RC-05 Checkpoint scans the whole buffer pool and snapshots the transaction table while holding LOG_CS, TR_TABLE_CS and `prior_lsa_mutex`

- Severity: **Medium**. Periodic append stall proportional to `num_total_indices`; flush cost proportional to buffer pool size.
- Evidence: `logpb_checkpoint()` `src/transaction/log_page_buffer.c:7379`: `LOG_START_CHKPT` under LOG_CS (`:7467-7481`); `pgbuf_flush_checkpoint` (`:7496`) loops `for (bufid = 0; bufid < pgbuf_Pool.num_buffers; bufid++)` (`src/storage/page_buffer.c:4800`); `fileio_synchronize_all` (`:7503`); then LOG_CS (`:7515`) → `TR_TABLE_CS_ENTER` (`:7537`) → `log_Gl.prior_info.prior_lsa_mutex.lock ()` (`:7550`) → loop over `num_total_indices` (`:7555`) → `LOG_END_CHKPT`.
- Mechanism: while the loop runs, no thread can append a log record (LG-01 mutex). Recovery start is bounded by the oldest dirty page LSA (`chkpt.redo_lsa`), so a hot page never flushed keeps redo long.
- AA impact: (a) Aurora-style storage does continuous page materialization, no checkpoint; current design needs per-instance checkpoints and a global min; (b)/(c) local.
- Remediation: Phase A — copy tdes LSAs without `prior_lsa_mutex` using per-tdes seqlock, incremental (dirty-list based) flush instead of full pool scan.

### RC-06 TRANID, MVCCID and the transaction table are single-node counters/arrays in the one log header

- Severity: **High** for model (a); Low for (b)/(c).
- Evidence:
  - `logtb_get_new_tran_id()` `src/transaction/log_tran_table.c:2028`, CAS on `log_Gl.hdr.next_trid`; 32-bit wrap `if (next_trid < 0) next_trid = LOG_SYSTEM_TRANID + 1;` (`:2040-2043`). `TRANID trid` in every `LOG_RECORD_HEADER` (`log_record.hpp:155`).
  - `mvcctable::get_new_mvccid()` `src/transaction/mvcc_table.cpp:624-631`: `m_new_mvccid_lock.lock (); id = log_Gl.hdr.mvcc_next_id; MVCCID_FORWARD (...); unlock`.
  - Fixed trantable size from `max_clients`: `MAX_NTRAN_INDICES` `src/transaction/log_common_impl.h:50-71`; `ER_TM_TOO_MANY_CLIENTS` `log_tran_table.c:1145-1151` (agent read).
- Mechanism: one node hands out all ids; snapshot = local MVCC table; ids are recovered from the local log only.
- AA impact: (a) blocker — needs a global MVCCID/snapshot service (or GTS/commit timestamps) and node-qualified TRANIDs in log records; (b) each node has its own ids, need a global commit order only; (c) none.
- Remediation: Phase B — 64-bit TRANID with node bits, commit timestamps; Phase C — timestamp oracle / HLC.

### RC-07 2PC exists (coordinator + participant, XA, DBLink) but its global id is a 32-bit hash documented as non-unique and votes are synchronous

- Severity: **Medium**. A usable seed for Phase C distributed commit, not usable as-is.
- Evidence: gtrid construction `src/transaction/log_2pc.c:355-435`; comment `:405` "may be duplicated in a remote site, we do not have control about this"; local-only duplicate check `log_2pc_check_duplicate_global_tran_id` (`:439`, used `:416`); coordinator callbacks only `#ifdef CCI_XA` for DBLink (`:100-107`); synchronous vote collection noted at `:237-251`; CAS XA `src/broker/cas_xa.c` (`fn_xa_prepare`, `fn_xa_recover`); restart lock re-acquire of prepared transactions in redo (`log_recovery.c:4394-4424`); recent work keeps 2PC state across restart (commits `0f71189047`, `cd9645e5c7`).
- Mechanism: a prepared transaction survives restart with locks, unique stats and saved spaces; coordinator decisions live in the local log only.
- AA impact: (b) cross-shard/multi-master commit needs a unique 128-bit GTRID, async votes and coordinator failover; (a)/(c) n/a.
- Remediation: Phase A — widen gtrid (XA already gives 128-byte XIDs); Phase C — reuse prepare/recovery path under a consensus-backed coordinator.

## 4. Cross-track dependencies

- **Vacuum/MVCC track (track 2)** — LG-05 (old versions in WAL) and LG-01 (vacuum block production and `mvcc_op_log_lsa` chain inside `prior_lsa_mutex`) are the same defect seen from two sides: vacuum consumes the WAL MVCC chain (`LOG_VACUUM_INFO.prev_mvcc_op_log_lsa`, `log_record.hpp:195-202`) and readers walk `prev_version_lsa` into the WAL. Any Phase B move of versions out of the log (undo/version store) must be designed jointly with vacuum; RC-04 (commit visibility vs commit record) and RC-06 (MVCCID counter) must be fixed together with the snapshot design. Archive retention (LG-10) is also held by vacuum (`log_page_buffer.c:6328-6338`).
- **Storage track (track 1)** — LG-06, LG-07, HA-03 and RC-02 bind log format to slotted page / heap record / OID layout. A Phase B slotted page, record header or OID change requires, in the same release: new rcvindex payload versions (RC-02), new applier decode or (better) value-level repl records (LG-07), and DWB/torn-page rules (page LSA watermark `src/storage/file_io.h:209-213`). OOS already showed this coupling (new `LOG_DUMMY_OOS_RECORD`, `log_record.hpp:140-143`; CBRD-27800/27801).
- **AA-context track (track 4)** — HA-01 (heartbeat split-brain failback), HA-06 (DDL as text, catalog OIDs), HA-07 (serial), RC-07 (2PC/XA gtrid) overlap with catalog/serial/broker findings; the logical change stream (Phase B item below) is the dependency for any model (b) design, and global commit order (LG-01/RC-04/RC-06) is the dependency for model (a).
- Order constraints inside this track: LG-07 + LG-08 (one self-contained logical record) must precede any work on HA-04 parallel apply by key hash (the applier needs PK + values without physical decode) and on HA-05 conflict detection. LG-02 split must precede LG-03 fix (the LWT wait moves to a separate watermark only after drain/flush separation).

## 5. Recommended projects

### Phase A starters (small, landable, disk/protocol compatible)

1. **A1 Move HA writer wait out of LOG_CS (LG-03)**: flusher publishes `nxio_lsa`, releases LOG_CS, then LWTs send; SYNC committers wait on a new `replicated_lsa` watermark next to `gc_cond`. No disk format change; protocol to copylogdb unchanged. Measure with `event_log_log_flush_thr_wait`.
2. **A2 Drain without I/O under LOG_CS (LG-02)**: separate copy-to-buffer from write+fsync; make fetch of pages below `nxio_lsa` lock-free. Behaviour-preserving.
3. **A3 Replication visibility guards (HA-02, HA-05)**: warning or error on CREATE TABLE without PK when `ha_mode` is on (unhide `ha_enable_replication_option` or add a lighter check); expose `fail_counter` and the list of non-replicated classes; optional "stop on first apply failure" applier mode.
4. **A4 Persistent replica progress (LG-10, HA-08)**: record each standby's last copied/applied page in the log header or a catalog row so archive removal respects disconnected standbys; default `force_remove_log_archives` behaviour documented. Header has spare fields? (open question Q3).
5. **A5 Record-level format version + release-mode `rv_check_rvfuns` (RC-02)**: add a version flag to new records only, keep old ones readable.
6. **A6 Checkpoint snapshot without `prior_lsa_mutex` (RC-05)** and dirty-list-based checkpoint flush.
7. **A7 Parallel applylogdb by PK hash with commit barrier (HA-04, CBRD-26618)** — only after the in-applier globals listed at `log_applier.c:472-476` are made per-worker.
8. **A8 Origin id + commit sequence in repl records (HA-01, HA-08)**: appended after existing payload (old appliers ignore trailing bytes as they already do for serial magic, `log_record.hpp:239-243`), and stored in `_db_ha_apply_info`; also gives CDC a failover-safe position (cdc-ha-failover §6.3).

### Phase B items (major version, breaking)

1. **B1 One self-contained logical change record** (values + PK/row-id + origin + commit seq) replacing `LOG_REPLICATION_DATA` pointer records and CDC supplemental LSA records (LG-07, LG-08, HA-03, HA-06 for catalog changes).
2. **B2 Byte-offset 64-bit LSN, segment files, page as container only** (LG-09, LG-02), with sealed immutable segments readable without LOG_CS.
3. **B3 Versions out of the WAL** (LG-05) jointly with track 2: undo/version store or in-page version chains; log becomes write-only for recovery.
4. **B4 Commit-timestamp ordering**: commit SCN assigned with the commit record and used for visibility (RC-04, RC-06, LG-04); 64-bit node-qualified TRANID.
5. **B5 Versioned rcvindex registry** (RC-02, LG-06) and fewer sysop end types (RC-03).
6. **B6 Online/deferred undo and parallel analysis** (RC-01).

### Phase C (AA runtime)

- For (a): per-instance log streams merged by global SCN, page ownership / redo routing, online per-instance recovery, global MVCC snapshot service (needs B2-B4).
- For (b): certification-based commit on B1 write sets, HLC commit order, consensus membership replacing heartbeat failback, sequence range leases (HA-07), 128-bit GTRID 2PC (RC-07) for cross-node transactions.
- (c) is not recommended: every component would be replaced (HA-01, HA-05).

## 6. Open questions

1. RC-04: can a lock-free MVCC reader observe a writer's changes (after `logtb_complete_mvcc`) and get an acknowledged commit that survives a crash in which the writer's commit record is lost? The LSA order suggests the group flush covers both; needs a targeted test or TLA+ model. (INFERRED safe locally; unsafe across HA ASYNC failover per LG-04.)
2. HA-03: are OID-valued user columns / object sets replicated with master OIDs unchanged? No translation was found in `locator_repl_prepare_force`; needs a TC.
3. A4: does `LOG_HEADER` (`src/transaction/log_storage.hpp:110-180`) have reserved space for per-replica progress without a format bump, or must it go into a catalog table?
4. LG-03: in SYNC mode, what happens on `ha_copy_log_timeout` — does the master unregister the writer and continue (silent downgrade to async)? Agent read suggests yes (INFERRED), not traced fully.
5. LG-02/LG-05: what share of LOG_CS wait time comes from prev-version readers on window miss (`PSTAT_PRIOR_DRAIN_READER_GUARD`) vs flush? Needs a perf run (not allowed in this read-only track).
6. RC-01: is the "minimum 16 redo threads" result (`log_recovery.c:3329-3345`) still valid on current hardware, and how much of redo time is main-thread dispatch (perf stats split `main`/`async`)?
7. Page-server remnants (`log_recovery.c:539, 554`, `log_recovery_redo.hpp:666-668` mention "log replication on the page server"): is there an abandoned physical-replication design that model (a) could reuse?
