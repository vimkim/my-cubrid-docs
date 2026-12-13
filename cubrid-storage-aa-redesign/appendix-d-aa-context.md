# Track 4 — AA context: institutional knowledge + CUBRID code assumptions that constrain Active-Active

> 이 문서는 [제안서](proposal.md)의 부록 D이다. 범위: 기존 문서와 JIRA 조사, catalog/DDL/serial/OID/lock/broker/heartbeat의 AA 전제. `file:line` 인용의 정확성을 보존하기 위해 트랙 원문(영어)을 그대로 싣는다. 한국어 요약과 결정은 제안서에 있다.

- Source: CUBRID `develop` worktree @ `dd84074ab80659cbc9300d01b36803c032a7a06c` (CUBRID develop, 2026-12-10). All `file:line` are repo-relative at this commit.
- Knowledge bases (read-only): `my-cubrid-docs`, `my-cubrid-jira`, plus the OOS normative repo `cubrid-oos-context` (ADRs referenced from my-cubrid-docs live there).
- Method: 5 parallel read-only sub-agents (docs survey, JIRA survey, catalog/DDL, serial/OID/lock/MVCC, broker/HA/2PC). The track lead then re-read every decisive citation with `sed -n`/`grep -n` (marked ✔ where re-verified line-exact). Anything not traced end to end is marked **INFERRED**.
- Status: COMPLETE.

---

## 1. Scope and files read

### 1.1 Code areas read (develop @ dd84074ab8)

| Area | Main files |
|---|---|
| Boot / catalog anchors | `src/transaction/boot_sr.c`, `src/transaction/boot.h`, `src/storage/oid.c`, `src/storage/system_catalog.c`, `src/storage/catalog_class.c` |
| Class names / DDL / schema cache | `src/transaction/locator_sr.c`, `src/transaction/locator_cl.c`, `src/object/class_object.c`, `src/object/transform_cl.c`, `src/object/schema_manager.c`, `src/object/work_space.c`, `src/transaction/log_manager.c`, `src/query/xasl_cache.c`, `src/storage/heap_file.c` |
| Statement/row replication | `src/query/execute_statement.c`, `src/transaction/replication.c`, `src/transaction/log_applier.c`, `src/transaction/log_comm.c`, `src/transaction/log_record.hpp`, `src/base/object_representation_sr.c` |
| Serial / AUTO_INCREMENT | `src/query/serial.c`, `src/object/object_template.c`, `src/object/class_object.h` |
| OID exposure | `src/compat/dbtype_def.h`, `src/base/object_representation.h`, `src/object/object_primitive.c`, `src/broker/cas_protocol.h`, `src/broker/cas_net_buf.c`, `src/broker/cas_execute.c`, `cubrid-jdbc/src/jdbc/cubrid/sql/CUBRIDOIDImpl.java`, `cubrid-cci/src/cci/cas_cci.h` |
| Lock / unique / FK / MVCC | `src/transaction/lock_manager.c`, `src/storage/btree.c`, `src/storage/btree_lock.cpp`, `src/storage/btree_unique.hpp`, `src/transaction/mvcc_table.cpp`, `src/transaction/mvcc.c`, `src/transaction/log_storage.hpp`, `src/query/vacuum.c` |
| HA runtime | `src/executables/master_heartbeat.c`, `src/connection/heartbeat.h`, `src/connection/server_support.c`, `src/transaction/log_tran_table.c`, `src/communication/network_sr.c`, `src/communication/network_interface_sr.cpp`, `src/transaction/log_writer.c`, `src/transaction/log_page_buffer.c` |
| Broker | `src/broker/broker_config.c`, `src/broker/cas_execute.c`, `src/transaction/boot_cl.c`, `src/communication/network_cl.c` |
| 2PC / XA | `src/transaction/log_2pc.c`, `src/query/dblink_2pc.c`, `src/broker/cas_xa.c`, `CMakeLists.txt`, `build.sh` |
| Storage process exclusivity | `src/storage/file_io.c`, `src/storage/disk_manager.c`, `src/storage/page_buffer.c`, `src/storage/oos_file.hpp` |

### 1.2 Institutional sources read
- my-cubrid-docs: `oos/`, `feat-oos/`, `feature-oos-merge/`, `oos-presentation/` (empty), `sidecar/`, `inner-table/`, `code-analysis/` (incl. `formal-methods/`, lock-manager book, OOS/vacuum book), `cdc-ha-failover/`, `cbrd-26659/`, `olap-htap-roadmap/`, `storage-grill/`, `pgbuf-grill/` (empty log), `pgbuf-rebuild-spec/`, `log-manager/`, `mvcc-version-read-path/`, `research/`, `sa-mode-removal/`, `jit-compiling/`, `docs/adr/`, `CONTEXT.md`, all ADR files.
- `cubrid-oos-context/OOS-CONTEXT.md`, `docs/adr/0001…0011`.
- my-cubrid-jira: `CONTEXT.md`, `README.md`, `AGENTS.md`, keyword sweep over `issues/` (~441 files), `reviews/`, `comments/`.

### 1.3 Institutional knowledge survey (FOCUS A)

**Headline:** neither knowledge base contains any Active-Active, multi-master, RAC/Aurora/PolarDB, consensus, quorum, fencing, or split-brain design. A JIRA keyword sweep for `active-active|multi-master|RAC|Aurora|PolarDB|split-brain` gives **0 hits**. Two docs put the topic explicitly out of scope:
- `../olap-htap-roadmap/htap_olap_roadmap.md:361`: "multi-master 동기화는 본 로드맵 범위 외" ("multi-master sync is outside this roadmap").
- `../code-analysis/lock-lock-manager-self-lock-mvcc-lock/.../research/scope.md:71`: distributed lock and HA replication lock are excluded.

What does exist is detailed, verified knowledge of today's single-writer engine. That knowledge constrains every AA model.

| # | Proposal / ADR / model | Path | Summary | Decisions that constrain AA |
|---|---|---|---|---|
| K1 | **OOS spec + ADR-0001…0011** (accepted; target 11.5; merged on develop: `src/storage/oos_file.hpp`) | `cubrid-oos-context/OOS-CONTEXT.md`, `docs/adr/*`; `../oos/*` | Large values are stored as chunk chains in a per-heap `FILE_OOS`. The heap row keeps a 24 B stub. Reclaim runs as a commit postpone plus `RVOOS_NOTIFY_VACUUM`. A failed reclaim is fail-stop (ADR-0008). | (1) The **identity stamp is a page LSA**, so it is a coordinate in one node's log: stub = OID(8) + length(8) + stamp(8) (`OOS-CONTEXT.md:142`; code `src/storage/oos_file.hpp:43,58-64,142-143` ✔). (2) "Master and replica OOS OIDs may differ" (`:265`); value equality only (`:271`). (3) ADR-0006 requires an exact storage-format stamp match at boot, and new page types may only be appended. (4) Reclaim eligibility depends on the local MVCC horizon and local vacuum. (5) Fail-stop converts a transient fault into a failover (CBRD-28377). |
| K2 | **Sidecar** (Gate 1 approved 2026-11-04; local branch, no PR) | `../sidecar/design.md`, `grounding.md`, `decisions.tsv`, `model/*.tla`; epic CBRD-28053 | Each large value is an ordinary MVCC heap record in a per-heap store file, and stock vacuum handles its lifecycle. | Store OIDs are permanent (`REC_MARKDELETED`, `design.md:12`). New `RVREPL_DATA_*_SC` items carry `(attrid, LSA)` lists, which works only because copylogdb keeps the master's logical page ids (`design.md:677`). The design requires the same build on both sides and does not replicate classes without a PK (`design.md:679`). `grounding.md:349`: "no mixed-version HA story". |
| K3 | **Inner Table** (proposed; epic CBRD-28054) | `../inner-table/design.md` | A hidden MVCC chunk relation keyed by **logical value IDs**. It writes full logical before/after images. | This is the most AA-friendly identity model in the repo: the replica allocates its own IDs (`design.md:104-109`). It requires apply position and local commit to be atomic (`:223-227`), which today's applier does not provide (INFERRED). Value-ID continuation after failover is unchecked (CBRD-28054:55). |
| K4 | **CDC × HA failover analyses** (static, 2026-07-22) | `../cdc-ha-failover/*-claude.md`, `*-codex.md` | CDC breaks across master→standby→master. It has "not a single line" of HA-role awareness. | The CDC cursor is a bare LSA, and LSAs on different nodes are not one coordinate system. The applier re-executes each change as a new local transaction, so the trid, LSA, user (DBA) and commit time are all new. The docs propose a `(node-id, LSA)` bookmark, a GTID-like id, or an origin→applied LSA map. **This is the only existing GTID-like proposal.** |
| K5 | **Log manager overview + grill** | `../log-manager/cubrid-log-manager-overview_4cfc837_claude.md`, `grill-session-log_2026-07-28_claude.md` | One prior list under `prior_lsa_mutex` and one consumer under `LOG_CS`. Vacuum walks one global `prev_mvcc_op_log_lsa` chain (`:510-513`). | The mutex protects three things at once: LSA assignment, the MVCC-op chain link and the tdes state. Archive retention is held by vacuum, `logwr_get_min_copied_fpageid` and CDC (`:457-463`). SYNC replication sits inside the flush path (`:521`). **Contradiction:** `:522` says applylogdb "re-executes SQL", but `sidecar/grounding.md:335` (verified) says it sends RECDES bytes to `xlocator_repl_force`. The code agrees with grounding (see AA-05). |
| K6 | **Vacuum / MVCC engine facts** | `../oos/reclaim-engine-facts.md:33-85` | Vacuum REMOVE means `delid < threshold` and never asks whether the transaction committed or aborted. Vacuum starts only after restart undo. | A node-local threshold cannot be correct when another node holds older snapshots (INFERRED). AA-19 covers this. |
| K7 | **MVCC version read path** (draft, measurement first) | `../mvcc-version-read-path/*proposal*` | Old versions are rebuilt from the WAL via `prev_version_lsa`. A version store is explicitly out of scope (§7). | Under shared storage, a reader would need the writer's log (INFERRED). |
| K8 | **pgbuf rebuild spec** (normative, single process) | `../pgbuf-rebuild-spec/ch01…ch10` | A rewrite spec for `page_buffer.c`. | Invariant I3 says all page writes go through one function. There is no coherence or ownership protocol, so model (a) would need a new one. |
| K9 | **OLAP/HTAP roadmap** (draft) | `../olap-htap-roadmap/htap_olap_roadmap.md` | Memory tables, a DuckDB phase and tablespaces. | Memory tables are excluded from HA (`:177`). The DuckDB phase is eventually consistent only. Multi-master is out of scope (`:361`). |
| K10 | **Lock-manager book** | `../code-analysis/lock-lock-manager-self-lock-mvcc-lock/f30f1c2_codex/` | The lock table is volatile, except 2PC-prepared X locks, which are serialized and reacquired at restart (`research/packets/cubrid.md:69,:548`). | **This is the only existing durable cross-node coordination artifact.** |
| K11 | **SA-mode removal** | `../sa-mode-removal/` | Removes the SA build, but the replacement must keep exclusive offline access (`:104,:237`). | Exclusive-access tools conflict with shared storage (INFERRED). |
| K12 | **OOS HA bug explainer + CI replan ADR** | `../cbrd-26659/oos-ha-bugs-explained-ko_e3589ae_codex.md`, `cbrd-26659/ci-replan/docs/adr/0001-*.md` | CBRD-27800 and CBRD-27801 applier defects. The ADR accepts "ordinary HA replication" as an explicit CI coverage gap. | HA has weak regression coverage (also CBRD-26854: 95 HA manual failures triaged). |
| K13 | Other ADRs | `docs/adr/0001-pr7600-effective-key-routing.md`, `0002-personal-cubrid-instance-control.md`, `formal-methods/z3-adoption.md` | Partition-key routing, personal tooling, tool evaluation. | No AA relevance. Also not relevant: `jit-compiling`, `research`, `feat-oos`, `feature-oos-merge`. |

**JIRA defect classes relevant to AA** (my-cubrid-jira/issues). Full list in Appendix J.
- **Applier fragility:** CBRD-27800 (RECDES pool reuse corrupts the slave). CBRD-27801 (a poison item crashes applylogdb in a loop while the node stays "standby"; failover waits on `css_check_ha_log_applier_done`). CBRD-28292:169 (no replication protocol version check; an old applier silently skips unknown items). CBRD-28567 (a serial row with an OOS stub stops the slave). CBRD-28051:127 (DDL is replicated as SQL text).
- **Single-node commit ordering is not airtight:** CBRD-28065 (commit ack before the commit record is durable). CBRD-28422 (a checkpoint between the `LOG_2PC_PREPARE` append and the state change loses the in-doubt branch). CBRD-27936 (saved space freed before the commit record; fixed by cd9645e5c7/CBRD-28305 for 2PC). CBRD-27964 (LOB unlinked before the commit record). CBRD-27987, 28102, 28046 (postpone).
- **Physical slot undo plus slot reuse:** CBRD-27935, 27858, 27781, 27237, 26950. This class kept recurring, and it is why both Sidecar and Inner Table exist.
- **Serial bypass path:** CBRD-28271, 28272, 28292, 28395, 27744, 27746.
- **TDE side channels:** CBRD-28072, 27937, 27942, 28071, 28257, 28386 (supplemental and HA statement logs are written in plaintext).

**Gaps that nobody has documented.** All of these are AA prerequisites:
1. Global row identity. The only cross-node identity is the PK, and classes without a PK are not replicated.
2. Global MVCCID, snapshot or commit timestamp, and a GTID.
3. Distributed lock manager or page cache coherence.
4. Merging multiple log streams, which vacuum's single chain, `prev_version_lsa` and the OOS stamps all assume away.
5. Write-conflict detection and resolution policy.
6. DDL replication semantics and schema-version divergence.
7. Serial and AUTO_INCREMENT across writers.
8. Split-brain, fencing, quorum, and data-loss bounds per copylogdb mode.
9. Applier idempotence and atomicity of the apply position.
10. Mixed-version and rolling-upgrade HA.
11. Replication of external LOB files.
12. Replication-lag metrics and consistency checking. checksumdb appears only as a PoC acceptance tool.
13. HA log encryption.
14. Using `log_2pc.c` as an AA primitive.

---

## 2. Findings table

Severity is for an AA programme overall. The impact columns say how hard each finding blocks each model. **B** = blocker, **H** = high effort, **M** = moderate, **L** = little or none.

| ID | Title | Sev | Primary file:line | (a) shared storage | (b) shared-nothing MM | (c) extend HA |
|---|---|---|---|---|---|---|
| AA-01 | Single-active invariant enforced in 4 independent layers | Critical | `src/transaction/log_comm.c:288-310`, `src/connection/server_support.c:1764-1767`, `src/transaction/boot.h:113-117`, `src/executables/master_heartbeat.c:909-915` | M | H | **B** |
| AA-02 | Split-brain possible by design: no quorum, ping-host-only isolation, loser SIGKILLed, writes discarded | Critical | `src/executables/master_heartbeat.c:1051-1057`, `:1465-1483`, `:1600` | **B** (no fencing) | **B** | **B** |
| AA-03 | Replication record has no origin id, GTID or version; applier follows one source; applier writes never re-emitted | Critical | `src/transaction/log_record.hpp:230-237`, `src/transaction/log_applier.c:9923`, `src/transaction/locator_sr.c:10767-10772` | L | **B** | **B** |
| AA-04 | Apply = find-by-PK and overwrite (last applied wins); failed items logged and skipped, so nodes silently diverge | Critical | `src/transaction/locator_sr.c:9180-9193`, `src/transaction/log_applier.c:5995-6026`, `:7609-7656` | L | **B** | H |
| AA-05 | Applier stores the source's raw row bytes and stamps the local latest `repr_id`; assumes byte-identical schema | Critical | `src/transaction/locator_sr.c:9180-9193` | L | **B** | H |
| AA-06 | Tables without PK (or qualifying NOT NULL unique) silently not replicated | High | `src/base/object_representation_sr.c:4810-4850`, `src/transaction/locator_sr.c:10767-10772` | L | H | H |
| AA-07 | DDL replicated as SQL text under the applier's session; partial context; no ordering or conflict check | High | `src/query/execute_statement.c:517-553`, `src/transaction/replication.c:773-858`, `src/transaction/log_applier.c:6984-7170` | L | **B** | H |
| AA-08 | Applier skips FK and RESTRICT checks (trusts the single master) | High | `src/transaction/locator_sr.c:4505-4508`, `:5711-5714` | L | H | H |
| AA-09 | Serial issue: no row lock, per-node block cache, redo-only own sysop that survives rollback | Critical | `src/query/serial.c:604-606`, `:1685-1697`, `:2303-2305` | **B** | **B** | **B** |
| AA-10 | Serial replication is a "forward" merge; AUTO_INCREMENT has no node offset or stride | Critical | `src/query/serial.c:2335-2346`, `:2455-2458`, `src/object/object_template.c:1225-1239` | L | **B** | **B** |
| AA-11 | Physical OID (pageid, slotid, volid) stored inside rows, sets and indexes | Critical | `src/compat/dbtype_def.h:1055-1060`, `src/object/object_primitive.c:5239` | L | **B** | H |
| AA-12 | Physical OIDs in the wire protocol and driver APIs (OID_GET/PUT, include-OID, CUBRIDOID) | Critical | `src/broker/cas_protocol.h:219-220`, `src/broker/cas_net_buf.c:240-248`, `cubrid-jdbc/.../CUBRIDOIDImpl.java:246-256` | M | **B** | H |
| AA-13 | Catalog anchors are fixed physical addresses read once into a per-process `boot_Db_parm` | Critical | `src/transaction/boot_sr.c:123-143`, `:300-318`, `:436`, `:5249` | **B** | L | L |
| AA-14 | Class-name uniqueness lives in an in-memory hash under a CSECT; the persistent `classname_table` EHID is vestigial | Critical | `src/transaction/locator_sr.c:175`, `:390-478`, `:590-760`; `src/transaction/boot_sr.c:129`, `:5265` | **B** | H | H |
| AA-15 | `repr_id` assigned by the client; the catalog hash assumes a single updater (serialized by local SCH_M) | High | `src/object/class_object.c:7555-7561`, `src/storage/system_catalog.c:277-285` | **B** | H | H |
| AA-16 | DDL coherency: local SCH_M plus process-local invalidation (XASL, filter-pred, partition, heap repr caches) plus client CHN pull | Critical | `src/transaction/log_manager.c:5519-5532`, `src/query/xasl_cache.c:1264-1306`, `src/transaction/locator_cl.c:656-714` | **B** | M | M |
| AA-17 | Lock manager and deadlock detection are single-process; global deadlock hooks vestigial | Critical | `src/transaction/lock_manager.c:345-350`, `:578-604`, `:641`, `:11053` | **B** | H | H |
| AA-18 | Unique-key check = local latch + first-object lock + local "is active" + page-LSA recheck; unique stats per server | Critical | `src/storage/btree.c:34578-34590`, `:30044-30139`; `src/transaction/log_tran_table.c:6269` | **B** | **B** | H |
| AA-19 | MVCCID counter in the single log header; local snapshot bitmap; local oldest-visible for vacuum; `prev_version_lsa` and OOS stamps are single-log coordinates | Critical | `src/transaction/mvcc_table.cpp:622-633`, `:284`, `:413`; `src/transaction/log_storage.hpp:131`; `src/storage/oos_file.hpp:43` | **B** | H | M |
| AA-20 | Exclusive per-process volume lock; all allocators (sectors, volid, LSA, trid) process-local | Critical | `src/storage/file_io.c:1029`, `:1078`; `src/storage/disk_manager.c:199-214`; `src/base/system_parameter.c:1221-1225` | **B** | L | L |
| AA-21 | copylogdb ships physical log pages bound to one DB lineage; SYNC waits unbounded in the flush path; applier ignores 2PC records | High | `src/transaction/log_writer.c:740-755`, `src/transaction/log_page_buffer.c:3983-4016`, `src/transaction/log_applier.c:7904-8130` | M | **B** (as transport) | H |
| AA-22 | 2PC/XA exists only as a dblink coordinator (under `CCI_XA`) and an XA participant; gtrid is a local int; not HA-aware | Medium | `src/transaction/log_2pc.c:90-108`, `:355-426`; `CMakeLists.txt:639-641`; `build.sh:38-40` | L | M (seed) | M |
| AA-23 | Broker finds the writer by elimination (handshake RW mismatch), with no master discovery or key routing | Medium | `src/broker/broker_config.c:165-170`, `src/communication/network_cl.c:296-309`, `src/transaction/boot_cl.c:733-880` | M | H | M |
| AA-24 | `css_check_ha_log_applier_working` condition is always true (side bug in role-change path) | Low | `src/connection/server_support.c:1630-1642` | L | L | M |

---

## 2b. AA model comparison matrix (FOCUS C, draft)

Each cell gives the effort level and the finding IDs that cause it. **Blocker** means the model cannot work without a structural redesign of that area.

| CUBRID constraint | (a) Shared / disaggregated storage | (b) Shared-nothing multi-master | (c) Extend current HA |
|---|---|---|---|
| Process exclusivity of the DB (volume lock, single buffer pool, single log) | **Blocker**: AA-20, AA-13, plus K8 (no coherence protocol). Needs a global cache or ownership protocol, per-instance logs and merged recovery | N/A. Each node owns its DB | N/A |
| Locking and deadlock | **Blocker**: AA-17. Needs a GES/GCS-class global lock service | High: no cross-node locks, so conflicts surface only at apply (AA-04) | High: same as (b) once two writers exist |
| MVCC (MVCCID, snapshot, vacuum horizon) | **Blocker**: AA-19. Needs a global MVCCID sequencer or timestamp oracle, global snapshots, and a global vacuum horizon. The `prev_version_lsa` and OOS stamp formats change (Phase B) | High: each node's MVCCIDs are local, which is fine for local reads. No cross-node snapshot isolation; only eventual consistency or certification | Moderate: same as (b), weaker requirements if writes are partitioned |
| Unique, FK and constraint enforcement | **Blocker**: AA-18 (page-LSA recheck assumes one LSA space) | **Blocker**: AA-18, AA-08. Duplicate keys and orphan FKs are accepted on both nodes. Needs certification or partitioned key ownership | High: AA-08 plus applier skip-on-error (AA-04) |
| Row identity (OID) in data and protocol | Moderate: OIDs stay valid if space allocation is coordinated, but slot reuse is already a single-node hazard (K1/JIRA physical-undo class) | **Blocker**: AA-11, AA-12. Same row has different OIDs per node. Object-domain columns and OID-holding clients break | High: OID differs after failover, already true today (K1 `OOS-CONTEXT.md:265`) |
| Serial / AUTO_INCREMENT | **Blocker**: AA-09 (no row lock; page latch is per process) | **Blocker**: AA-09, AA-10. Duplicate values. Needs per-node stride or a global allocator | **Blocker**: same as (b). Phase A stride is a cheap mitigation |
| Catalog, DDL, schema caches | **Blocker**: AA-13 to AA-16. Every cache and the class-name table are process-local | **Blocker**: AA-07, AA-05, AA-15. DDL is text with no ordering, and rows are byte images keyed to local `repr_id` | High: same as (b), but tolerable if DDL is restricted to one designated node |
| Replication stream semantics | N/A (no replication) | **Blocker**: AA-03, AA-06, AA-21. No origin id, GTID or before-image; keyless tables are skipped; transport is physical pages | **Blocker**: AA-01, AA-03 (single source, single active) |
| Cluster membership and failover | **Blocker**: AA-02 (no storage fencing) | **Blocker**: AA-02 (no quorum or term) | **Blocker**: AA-02, AA-01 |
| Client routing | Moderate: AA-23, any node can serve | High: AA-23. Needs key- or partition-aware routing or conflict-tolerant apps | Moderate: AA-23 plus a new "writable peer" state |
| Distributed commit seed | Not needed if one lock or MVCC domain exists | Moderate: AA-22. A dblink 2PC coordinator plus XA participant exists; needs a global gtrid and an HA-safe decision log | Moderate |
| **Overall** | **~10 blockers in core engine subsystems.** Effectively a new engine (buffer, lock, log, MVCC, catalog). Not recommended as CUBRID's first AA step | **7 blockers.** Most are in replication, identity and DDL layers that Phase A/B can evolve | **Lowest entry cost.** Becomes (b) "partitioned-write AA" once AA-01/02/03/09/10 are fixed |

**Recommendation (for the proposal):** take path **(c) → constrained (b)**. Extend HA into *partitioned-write active-active*: each node is authoritative for disjoint tables, key ranges or tenants, so it is conflict-free by construction. Build it on a logical replication stream that carries origin ids and a GTID, with serial stride and a designated DDL node. Defer general multi-master certification (full (b)) to Phase C. Treat (a) as a separate long-horizon research track. The pgbuf rebuild spec (K8) and the lock, MVCC and log designs would all have to be redone for (a), and nothing in the institutional record has started on that.

---

## 3. Findings in detail

### AA-01 — Single-active invariant enforced in four independent layers
- **Where / symbols:**
  1. **Replication emission gate:** `log_does_allow_replication` (`src/transaction/log_comm.c:288-310` ✔).
  2. **Server write gate:** `css_change_ha_server_state` calls `logtb_disable_update` on STANDBY (`src/connection/server_support.c:1764-1767` ✔), which sets `db_Disable_modifications = 1` (`src/transaction/log_tran_table.c:3708-3712` ✔). Only `BOOT_WRITE_ON_STANDY_CLIENT_TYPE` clients are exempt (`src/transaction/boot.h:113-117` ✔).
  3. **HA state table:** `ha_Server_state_transition[]` / `css_transit_ha_server_state` (`src/connection/server_support.c:1458-1535`) has exactly one writable state, ACTIVE (MAINTENANCE aside). The enum is at `src/transaction/boot.h:152-162` ✔.
  4. **Heartbeat:** "case : split-brain" demotes a second master (`src/executables/master_heartbeat.c:909-915` ✔).
- **Mechanism:**
  1. A server that is not ACTIVE or TO_BE_STANDBY never writes `LOG_REPLICATION_DATA` or `LOG_REPLICATION_STATEMENT`:
     ```c
     ha_state = css_ha_server_state ();
     if (ha_state != HA_SERVER_STATE_ACTIVE && ha_state != HA_SERVER_STATE_TO_BE_STANDBY)
       { return false; }
     assert (db_Disable_modifications == 0);
     ```
  2. A STANDBY server disables updates process-wide. Requests flagged `CHECK_DB_MODIFICATION` fail with `ER_DB_NO_MODIFICATIONS`, and the connection is set to `reset_on_commit` (`src/communication/network_interface_sr.cpp:471-474`, per agent).
  3. Exempt client types can write on a standby (`DB_CLIENT_TYPE_LOG_APPLIER`, `RW_BROKER_REPLICA_ONLY`, `ADMIN_CSQL_WOS`, `ADMIN_COMPACTDB_WOS`), but by step 1 those writes are never replicated.
  4. If two masters become visible, heartbeat demotes one (AA-02).
- **Severity:** Critical. Every second writer must relax all four gates together; relaxing one alone produces unreplicated writes or a node that gets killed.
- **AA impact:** (a) Moderate: replaced wholesale by cluster membership. (b) High: the code needs a "writer + applier" role. (c) **Blocker**: this is exactly the invariant (c) must break.
- **Remediation:**
  - **Phase A:** factor the four checks into one `ha_role` policy object (`can_accept_writes`, `can_emit_replication`, `is_applier`), with no behaviour change. Add a debug assertion that the four agree.
  - **Phase C:** add a `HA_SERVER_STATE_ACTIVE_PEER` role (writer + applier), and gate each table or partition by an ownership map instead of a global flag.

### AA-02 — Split-brain is possible by design; no quorum; the loser is SIGKILLed and its writes discarded
- **Where / symbols:** `hb_cluster_calc_score` (`src/executables/master_heartbeat.c:1600` ✔), `hb_cluster_is_isolated` (`:806-822` ✔), `hb_cluster_job_check_ping` (`:1051-1057` ✔), `hb_cluster_job_failback` (`:1395-1497`, with `kill (proc->pid, SIGKILL)` at `:1465-1483` ✔). States are in `src/connection/heartbeat.h:88-101`.
- **Mechanism:**
  1. Each node computes a score of `priority | state-bit` from its **own local view**. The lowest score becomes master. There is no majority, term or lease.
  2. A peer whose heartbeat gap exceeds `ha_max_heartbeat_gap` becomes UNKNOWN. A SLAVE that sees the master as UNKNOWN fails over.
  3. A master that sees all peers as UNKNOWN checks ping hosts. With none configured, it stays master. The code says so:
     ```c
     /* If Ping Host is either empty or marked invalid, MASTER->MASTER, SLAVE->MASTER. It may cause split-brain
      * problem. */
     if (hb_Cluster->state == HB_NSTATE_MASTER)
       { goto ping_check_cancel; }
     ```
  4. When the partition heals and `num_master > 1`, the worse-priority node runs failback, which SIGKILLs its `cub_server`. Nothing reconciles the writes it took during the split.
  5. copylogdb then refuses the diverged log by lineage or restore-time checks (AA-21), so the slave must be rebuilt (INFERRED).
- **Severity:** Critical. Today's failure model is "two writers for a while, then silently drop one side". AA multiplies that exposure.
- **AA impact:** (a) **Blocker**: no storage fencing (I/O fencing or SCSI reservation) exists, only the per-process `fcntl` lock (AA-20). (b) **Blocker**: needs quorum or consensus membership. (c) **Blocker**.
- **Remediation:**
  - **Phase A** (compatible): (1) refuse HA start, or warn loudly, when `ha_ping_hosts` is empty and the node count is 2. (2) Log the LSA range written while isolated, so the lost-write window is at least auditable. (3) Add an optional witness or tie-breaker node.
  - **Phase C:** Raft-style membership with epochs or terms. Every replication record carries the epoch; a stale epoch is rejected (a fencing token).

### AA-03 — Replication records carry no origin id, GTID or version; the applier follows exactly one source; applied changes are never re-emitted
- **Where / symbols:**
  - `struct log_rec_replication { LOG_LSA lsa; int length; int rcvindex; }` (`src/transaction/log_record.hpp:230-237` ✔). The general header has only `trid` and LSAs (`:150-157` ✔).
  - `la_apply_log_file (const char *database_name, const char *log_path, ...)` (`src/transaction/log_applier.c:9923` ✔).
  - The emission guard `!LOG_CHECK_LOG_APPLIER (thread_p) && log_does_allow_replication ()` (`src/transaction/locator_sr.c:10767-10772` ✔).
- **Mechanism:**
  1. Each replication item identifies a change only by the master's local LSA and rcvindex. There is no node id, global transaction id, schema version or protocol version. CBRD-28292:169 confirms that an old applier silently skips unknown items.
  2. One applylogdb process reads one copied log directory from one source.
  3. Changes the applier makes are excluded from emission. That prevents echo loops, but a change A→B can never travel B→C, so N writers need N·(N−1) copylogdb/applylogdb pairs.
  4. The CDC analysis (K4) shows the applied change gets a new trid, LSA, user and commit time on the target. Origin identity is lost.
- **Severity:** Critical. Without origin and GTID you cannot do loop control, conflict attribution, exactly-once failover of consumers, or position reconciliation after failover.
- **AA impact:** (a) Little: no logical stream is needed. (b) **Blocker**. (c) **Blocker** for more than one writer, and already a pain point for CDC across failover (K4).
- **Remediation:**
  - **Phase A:** add a server-id or epoch to the log header, plus a `LOG_DUMMY_*` "origin marker" record. That is append-only and old appliers ignore unknown dummy types (verify per CBRD-28292). Add a replication protocol version handshake between copylogdb and applylogdb.
  - **Phase B:** a self-describing logical replication record: `{origin_node, gtid, commit_ts, schema_version, before_image|pk, after_image}`, decoupled from redo bytes (see CBRD-27230 and CBRD-28292 on dependence on physical WAL bytes).
  - **Phase C:** GTID-set based positioning (MySQL-style), so any peer can resume from any other.

### AA-04 — Apply means "find by PK and overwrite"; failed items are logged and skipped, so nodes silently diverge
- **Where / symbols:**
  - `locator_repl_prepare_force` (`src/transaction/locator_sr.c:9155-9240`; `xbtree_find_unique` then `or_replace_chn (recdes, old_chn + 1)`).
  - `la_flush_repl_items` (`src/transaction/log_applier.c:5927-6038`; the per-object error path at `:5995-6026` ✔).
  - `la_apply_repl_log` (`:7609-7656` ✔).
- **Mechanism:**
  1. An UPDATE item carries the full after-image read from the master's heap redo record (`la_get_recdes`). The server looks the row up by key and overwrites it. There is no before-image or version comparison, and no conflict hook. The agent found no "conflict" token in `log_applier.c`.
  2. On a per-object flush failure the applier raises `ER_HA_LA_FAILED_TO_APPLY_{INSERT,UPDATE,DELETE}` with the class and PK, increments `fail_counter`, and then **sets `error = NO_ERROR` and continues** (`:6024-6025` ✔):
     ```c
     la_Info.fail_counter++;
     ...
     __gv_loc_repl.ws_clear_all_repl_errors_of_error_link ();
     error = NO_ERROR;
     ```
  3. In the per-item path, any error that is not server-down and not retryable falls through to `la_skip_oos_row_item (apply, item)` and the loop advances (`:7645-7656` ✔). The retryable set is lock or latch timeout, deadlock, and TDE (`src/transaction/log_applier.h:34-45`, per agent), adjustable by `ha_applylogdb_{retry,ignore}_error_list`.
- **Severity:** Critical. The two classic multi-master conflicts (duplicate key on insert, missing row on update or delete) neither stop replication nor get resolved. The nodes just differ, and you only find out by reading the error log.
- **AA impact:** (a) Little. (b) **Blocker**: there is no conflict detection at all. (c) High: even single-writer HA can drift silently (see CBRD-27800, which found corruption only on read).
- **Remediation:**
  - **Phase A:** (1) add a parameter `ha_apply_on_conflict = {skip (current), stop, quarantine}`, where quarantine writes the failed item to a side table. (2) Expose `fail_counter` in `cubrid hb status` / `applyinfo`. (3) Add a PK-range checksum utility (generalize checksumdb) for divergence audits.
  - **Phase B/C:** compare the before-image or row version (origin commit timestamp) on apply. Make the policy pluggable (reject, LWW by HLC, or custom).

### AA-05 — The applier stores the source's raw row bytes and stamps the local latest `repr_id`
- **Where / symbols:** `locator_repl_prepare_force` (`src/transaction/locator_sr.c:9180-9193` ✔), `la_apply_insert_log` (`src/transaction/log_applier.c:6781-6865`).
- **Mechanism:**
  1. The applier reads the master's heap redo RECDES from the copied log.
  2. The server replaces the representation id with whatever the local class's latest `repr_id` is:
     ```c
     last_repr_id = heap_get_class_repr_id (thread_p, &obj->class_oid);
     ...
     error_code = or_replace_rep_id (recdes, last_repr_id);
     ```
  3. No layout translation happens. If the master's row was encoded for repr N and the replica's latest repr is N or N+1 with a different layout (DDL applied in a different relative order, or a different ALTER history producing a different layout), the bytes are misinterpreted. The row is corrupted rather than rejected (INFERRED for the exact symptom; the mechanism is verified).
  4. `repr_id` numbering is itself node-local (AA-15).
- **Severity:** Critical. This is silent corruption for any topology where DDL and DML can interleave differently across nodes.
- **AA impact:** (a) Little. (b) **Blocker**. (c) High: safe today only because one writer totally orders DDL and DML in one log.
- **Remediation:**
  - **Phase A:** ship the source `repr_id` plus a schema hash in the replication item (an append-only subtype). The applier refuses on mismatch instead of overwriting.
  - **Phase B:** logical row images (attribute-id → value) or a global schema version, so the receiver re-encodes.

### AA-06 — Tables without a PK (or qualifying NOT NULL unique key) are silently not replicated
- **Where / symbols:** `or_is_replication_candidate_key` (`src/base/object_representation_sr.c:4810-4850` ✔). Callers at `src/transaction/locator_sr.c:10767-10772` ✔ (insert and delete) and `:11182-11198` (update).
- **Mechanism:**
  1. A PK always qualifies. A unique key with at least one NOT NULL attribute qualifies only when `ha_enable_replication_option` is on. An online-building index never qualifies.
  2. If no candidate exists, `repl_log_insert` is never called, and nothing is returned to the user.
  3. Sidecar confirms this as a design premise ("A class without a primary key is not replicated", `../sidecar/design.md:679`).
- **Severity:** High. Silent data loss on failover for keyless tables, and an unbounded divergence source in AA.
- **AA impact:** (a) Little. (b) High: a global row identity is needed. (c) High.
- **Remediation:**
  - **Phase A:** a DDL-time warning plus a `checkdb`/`hb status` report of non-replicated classes under HA. An option to reject `CREATE TABLE` without a PK when HA is on.
  - **Phase B:** a hidden stable row id (logical, not OID) for keyless tables, used as the replication key.

### AA-07 — DDL is replicated as SQL text under the applier's session, with partial context and no ordering or conflict check
- **Where / symbols:**
  - `is_stmt_based_repl_type` (`src/query/execute_statement.c:517-553` ✔): all DDL, `DROP VARIABLE`, and DML with `USE_SBR`.
  - Data replication is suppressed during the statement: `db_set_suppress_repl_on_transaction (true)` (`:3742`).
  - `do_replicate_statement` (`:18428-18760`).
  - `repl_log_insert_statement` (`src/transaction/replication.c:773-858`), with the in-code admission "statement replication does not check log conflicts" (`:847-848` ✔).
  - Replay in `la_apply_statement_log` (`src/transaction/log_applier.c:6984-7170`): `AU_SET_USER`, `db_set_system_parameters_for_ha_repl`, `db_execute`.
- **Mechanism:**
  1. The master logs the statement text (host variables printed inline), the user, and, for DDL only, the `PRM_FOR_HA_CONTEXT` parameters: timezone, collation, `add_column_update_hard_default`, `auto_increment_cache_size`, and others.
  2. The replica executes the text again. Non-deterministic expressions (`SYS_DATETIME`, `RAND`, serial `NEXT_VALUE` inside DDL defaults) and `CREATE TABLE … AS SELECT` (row replication is suppressed, so the SELECT re-runs on the replica's data) can produce different results (INFERRED, from the mechanism). Session variables and default-schema resolution are not carried (INFERRED).
  3. DDL and DML travel on separate representations (text vs RECDES) and are ordered only by one master's log order (CBRD-28051:127).
- **Severity:** High. Schema divergence is permanent and also triggers AA-05.
- **AA impact:** (a) Little: one catalog. (b) **Blocker**: concurrent DDL on two masters never converges, and the second `CREATE` fails on replay (AA-14). (c) High: tolerable only with a single designated DDL node.
- **Remediation:**
  - **Phase A:** carry the effective schema, user and session timezone in the statement record. Mark non-deterministic DDL and reject it under HA (or rewrite it to literal values). Add a schema-version counter to each class and include it in AA-05's check.
  - **Phase B:** replicate DDL as a catalog delta (logical) with a global schema version, not as text.
  - **Phase C:** a DDL coordinator (single-leader DDL, or a 2PC DDL barrier across nodes).

### AA-08 — The applier skips FK and RESTRICT checks
- **Where / symbols:** `locator_check_foreign_key` path at `src/transaction/locator_sr.c:4505-4508` ✔ (`if (LOG_CHECK_LOG_APPLIER (thread_p)) continue;`), parent delete at `:5711-5714` ✔ (`/* the log applier skips the restrict check */`), and `locator_check_primary_key_delete` (`:6092`, `:6152`, `:6178`). The FK parent S-lock is at `src/storage/btree.c:6676`.
- **Mechanism:**
  1. On the master, a child insert S-locks the parent row in the local lock table, and a parent delete scans for children.
  2. Cascade effects are replicated as ordinary rows.
  3. The applier trusts that the master already validated, so it skips both checks.
  4. With two writers, node A deletes the parent and node B inserts a child. Both pass locally, and neither applier checks, so an orphan is committed on both.
- **Severity:** High. Referential integrity breaks silently in any two-writer topology.
- **AA impact:** (a) Inherits AA-17 and AA-18. (b) High. (c) High.
- **Remediation:**
  - **Phase A:** an `ha_applier_verify_fk` option that runs the check in the applier and routes violations to quarantine (AA-04).
  - **Phase C:** partition FK-related tables to the same owner node, or use certification.

### AA-09 — Serial issue: no row lock, a per-node block cache, and a redo-only own sysop that survives rollback
- **Where / symbols:**
  - `xserial_get_next_value_internal` (`src/query/serial.c:604-606` ✔): "Cache miss. No OID X_LOCK …".
  - `serial_update_serial_object` (`:1662`, `:1685-1697` ✔): `own_sysop`, then `log_append_redo_recdes (… RVHF_UPDATE …)`, `spage_update`, `log_sysop_commit` (`:1731`, `:1774`).
  - `serial_Cache_hashmap` (`:156`), `SERIAL_CACHE_ENTRY.cached_num` (`:125`).
  - The comment at `:2303-2305` ✔: "this node issues values in place without the row's lock".
- **Mechanism:**
  1. On a cache miss, the `_db_serial` row is read through a modify scancache. The heap **page latch** is the only serialization.
  2. A block of `cached_num` values is reserved by an in-place, redo-only update in its own system operation. It is not an MVCC version, it is durable immediately, and a user rollback does not undo it.
  3. The block then lives only in this process's hashmap.
- **Severity:** Critical. Serial is the canonical global-uniqueness primitive, and it relies only on process-local latches and caches.
- **AA impact:** (a) **Blocker**: per-process page latches let two servers read the same `current_val`, which needs a global row lock or page ownership. (b) **Blocker**: each node advances its own copy. (c) **Blocker** with more than one writer.
- **Remediation:**
  - **Phase A:** per-node stride or offset for serial and AUTO_INCREMENT (see AA-10). Fix the known single-node holes CBRD-28271, 28272 and 28395.
  - **Phase B:** move serial state out of the `_db_serial` heap row into a fixed-slot serial state file (CBRD-28292:169 already proposes this).
  - **Phase C:** a global sequence service with block leases (Aurora/Spanner style), or HLC- or UUIDv7-based keys.

### AA-10 — Serial replication is a "forward" merge, and AUTO_INCREMENT has no node offset or stride
- **Where / symbols:**
  - `serial_repl_prepare` (`src/query/serial.c:2313`), `apply->rule = SERIAL_REPL_FORWARD` (`:2346` ✔), skip while this node holds a cache block (`:2335-2340` ✔), and a backwards image is not taken (`:2455-2458` ✔).
  - The sender side is `repl_log_insert_serial_issue` / `repl_log_insert_serial_write_back` (`src/transaction/replication.c:707`, `:747`).
  - AUTO_INCREMENT goes through `serial_get_next_value (&val, &att->auto_increment->oid_info.oid, cached_num, 1, GENERATE_AUTO_INCREMENT)` (`src/object/object_template.c:1225-1239` ✔). `class_object.h:472`: `MOP auto_increment; /* instance of _db_serial */`.
  - `grep auto_increment_offset|auto_increment_increment src` returns nothing ✔.
- **Mechanism:** Nodes A and B each issue 101…120 before either image arrives. The forward rule keeps the larger `current_val`, which cannot undo the duplicates already handed out. Skipped images only raise `ER_HA_REPL_SERIAL_IMAGE_SKIPPED` notifications.
- **Severity:** Critical for multi-writer, because primary keys collide.
- **AA impact:** (a) N/A (single row; AA-09 applies). (b) **Blocker**. (c) **Blocker**.
- **Remediation:**
  - **Phase A** (compatible, small): add system parameters `ha_serial_node_offset` / `ha_serial_node_stride`, applied at issue time to serials flagged as node-partitioned and to AUTO_INCREMENT. Existing serial rows are unchanged.
  - **Phase B:** a serial definition attribute `NODE PARTITIONED`, plus catalog support.

### AA-11 — Physical OIDs are stored inside rows, sets and indexes
- **Where / symbols:**
  - `struct db_identifier { int pageid; short slotid; short volid; }` (`src/compat/dbtype_def.h:1055-1060` ✔).
  - `OR_PUT_OID` (`src/base/object_representation.h:347-352`), `or_pack_oid` (`src/object/object_representation.c:1586`).
  - Object-domain values are written by `mr_data_writeval_object` → `or_put_oid` (`src/object/object_primitive.c:5239`, `~5285-5297`).
  - B-tree leaf entries reference heap OIDs.
  - OOS stubs embed a head OID (`src/storage/oos_file.hpp:58-64`).
- **Mechanism:**
  1. A column whose domain is a class, or a set or multiset of objects, persists the target row's physical address.
  2. Under HA the replica locates rows by PK, so its OIDs differ. This is documented as intended for OOS (`OOS-CONTEXT.md:265,271`).
  3. A replicated row image that embeds an object reference therefore carries the **master's** address, which is wrong or dangling on the replica (INFERRED: no translation found in `la_disk_to_obj` at `src/transaction/log_applier.c:4570-4612`).
- **Severity:** Critical. Object references are a user-visible data type whose value is a node-local physical address.
- **AA impact:** (a) Little: one address space, but slot reuse after vacuum is already hazardous (JIRA physical-undo class). (b) **Blocker**. (c) High: already broken across failover for object-domain columns (INFERRED).
- **Remediation:**
  - **Phase A:** a scan tool that reports object-domain and set-of-object columns in HA databases. A documented "unsupported under HA" for object references.
  - **Phase B:** logical references, (class, PK) or a stable row id, in a new disk format. OIDs become internal only.

### AA-12 — Physical OIDs are part of the wire protocol and driver API
- **Where / symbols:**
  - `CAS_FC_OID_GET = 10`, `CAS_FC_OID_PUT = 11` (`src/broker/cas_protocol.h:219-220` ✔), plus `CAS_FC_GET_CLASS_NUM_OBJS` and `CAS_FC_COLLECTION` (`:225`, `:227`).
  - `net_buf_cp_object` writes pageid, slotid, volid (`src/broker/cas_net_buf.c:240-248` ✔). `net_arg_get_dbobject` turns client bytes straight into `db_object(&oid)` (`:682-691`).
  - `ux_oid_get` / `ux_oid_put` (`src/broker/cas_execute.c:3754`, `:4196`). The inserted OID is returned at `:3082`, and row OIDs come back with include-OID fetch (`:6553-6582`).
  - JDBC `CUBRIDOIDImpl.getOidString()` returns `"@pageid|slotid|volid"` (`cubrid-jdbc/src/jdbc/cubrid/sql/CUBRIDOIDImpl.java:246-256` ✔). CCI has `CCI_U_TYPE_OBJECT = 19` (`cubrid-cci/src/cci/cas_cci.h:353`).
- **Mechanism:** A client fetches an OID, keeps it across statements or connections, and sends it back (OID_PUT, cursor update, bind). The server dereferences it with no indirection. After a failover, or when routed to another AA node, the same bytes name a different row or nothing.
- **Severity:** Critical. Protocol-level identity is node-local, so updatable result sets and OID APIs break under failover or load balancing.
- **AA impact:** (a) Moderate: valid only if allocation is global and slots are never reused while referenced. (b) **Blocker**. (c) High.
- **Remediation:**
  - **Phase A:** deprecation warnings in CCI and JDBC for OID APIs. A broker parameter to reject `OID_GET`/`OID_PUT` on HA brokers. Make updatable cursors PK-based when a PK exists.
  - **Phase B:** protocol v-next with opaque logical row handles.

### AA-13 — Catalog anchors are fixed physical addresses read once into per-process memory
- **Where / symbols:**
  - `struct boot_dbparm` (`src/transaction/boot_sr.c:123-143` ✔): `trk_vfid`, `rootclass_hfid`, `classname_table`, `ctid`, `rootclass_oid`, `nvols`, `last_volid`, `vacuum_data_vfid`, `dropped_files_vfid`, `tde_keyinfo_hfid`.
  - Loaded by `boot_get_db_parm` via `heap_first` (`:300-318`). The boot HFID comes from the volume 0 header (`:2371-2377`).
  - Used in memory, e.g. `volid = boot_Db_parm->last_volid + 1;` (`:436`).
  - The root class OID is assigned once at createdb (`:5249`). Root and system-class OIDs are cached in `oid_Root_class_oid` / `oid_Cache[]` (`src/storage/oid.c:41,82,91-125`).
- **Mechanism:** Every catalog, file tracker, vacuum and TDE structure hangs off one heap record. Each process reads it once and mutates the cached copy (e.g. on `addvoldb`). There is no invalidation protocol, so a second server sharing the volumes keeps stale `nvols` and `last_volid`.
- **Severity:** Critical for (a); harmless for (b) and (c), where each node owns its copy.
- **AA impact:** (a) **Blocker**. (b) Little. (c) Little.
- **Remediation:** **Phase B/C (a only):** an owner-node or lease protocol for DB-wide metadata, or move it to a coordination service.

### AA-14 — Class-name uniqueness exists only in an in-memory hash; the persistent EHID is vestigial
- **Where / symbols:**
  - `static MHT_TABLE *locator_Mht_classnames` (`src/transaction/locator_sr.c:175` ✔), built by a full root-heap scan in `locator_initialize` under `CSECT_LOCATOR_SR_CLASSNAME_TABLE` (`:390-478` ✔).
  - `xlocator_reserve_class_name` (`:590-760`), followed by SCH_M on the class (`:779`). A pseudo OID comes from a static counter (`locator_generate_class_pseudo_oid`, `:1952-1967`).
  - `boot_dbparm.classname_table` (an EHID) is created at createdb (`src/transaction/boot_sr.c:5265` ✔), but `grep classname_table` finds no other use ✔. It is vestigial.
  - `_db_class` has index `i__db_class_unique_name` (`src/storage/catalog_class.c:62`). It is a mirror maintained by `catcls_insert_catalog_classes`. Whether it is enforced as a unique constraint during reservation is **INFERRED: not in this path**.
- **Mechanism:** Name reservation, rename and drop are checked and serialized only against this process's hash table, under a process CSECT.
- **Severity:** Critical for (a); High for (b) and (c).
- **AA impact:** (a) **Blocker**: two servers can both reserve `t`. (b) High: concurrent `CREATE t` on two masters gives two definitions, and replay of the second fails (AA-07). (c) High.
- **Remediation:**
  - **Phase A:** none needed for (c) with a single DDL node. Document the single-DDL-node rule.
  - **Phase B:** a persistent unique name index as the source of truth, with the hash as a cache only. Remove the vestigial EHID.

### AA-15 — `repr_id` is assigned by the client, and the catalog hash assumes a single updater
- **Where / symbols:**
  - `class_->repid = class_->repid + 1;` (`src/object/class_object.c:7555-7561` ✔), with a CHN bump in `src/object/transform_cl.c:4603-4608`.
  - The server stores it via `catalog_insert` (`src/transaction/locator_sr.c:7141`).
  - `src/storage/system_catalog.c:277-285` ✔: "Catalog memory hash table operations are NOT done in CRITICAL SECTIONS, because there can not be simultaneous updaters and readers for the same class representation information."
- **Mechanism:**
  1. The client rebuilds the class in its workspace, increments `repid`, serializes the class object, and flushes it.
  2. Uniqueness and the catalog-hash safety both rest on the local SCH_M lock (AA-16, AA-17).
  3. Representation numbering is node-local history, so two nodes agree only if their DDL histories are identical. This feeds AA-05.
- **Severity:** High.
- **AA impact:** (a) **Blocker** (needs a global SCH_M). (b) High. (c) High.
- **Remediation:** **Phase B:** server-assigned schema versions (global or (node, seq)), and a representation id carried in replication (AA-05).

### AA-16 — DDL coherency rests on local SCH_M, process-local cache invalidation and client CHN pull
- **Where / symbols:**
  - `log_cleanup_modified_class` (`src/transaction/log_manager.c:5519-5532` ✔): `partition_decache_class`, `xcache_remove_by_oid`, `fpcache_remove_by_class`. Also `heap_mark_class_as_modified` (`src/storage/heap_file.c:28377-28417`) and `heap_Classrepr_cache` (`:488`).
  - XASL reuse re-locks related classes and checks `XCACHE_ENTRY_MARK_DELETED` (`src/query/xasl_cache.c:1264-1306`).
  - Client: `ws_clear_all_hints` at commit (`src/object/work_space.c:3521-3557`). `locator_lock` sends `chn = ws_chn (object)` (`src/transaction/locator_cl.c:714` ✔), and the server answers `S_SUCCESS_CHN_UPTODATE` if the stored CHN matches (`src/storage/heap_file.c:7463`). `DB_FETCH_WRITE` on a class becomes SCH_M (`locator_cl.c:2106-2109`).
- **Mechanism:**
  1. A DDL transaction holds SCH_M on the class OID in the local lock table.
  2. At commit it invalidates its own process's plan, filter-predicate, partition and representation caches. No message goes to any other server.
  3. Clients revalidate lazily by a lock + CHN round trip to the server they are connected to.
- **Severity:** Critical for (a).
- **AA impact:** (a) **Blocker**: other servers keep stale plans and representations. A CHN compare is meaningful only if the server's page copy is coherent. (b) Moderate: each node invalidates when it replays the DDL, but in-flight transactions on node B are not blocked by DDL on node A. (c) Moderate.
- **Remediation:** **Phase C (a):** cluster-wide invalidation messages tied to a global schema version. **Phase A/B (b, c):** schema-version checks on apply (AA-05).

### AA-17 — The lock manager and deadlock detection are single-process; the global hooks are vestigial
- **Where / symbols:**
  - `struct lk_global_data` (`src/transaction/lock_manager.c:578-604`: `m_obj_hash_table`, `tran_lock_table`, `TWFG_node`, `TWFG_edge`).
  - `LK_GLOBAL_DATA lk_Gl;` (`:641` ✔).
  - `lock_detect_local_deadlock` (`:11053` ✔).
  - `struct lk_deadlock_victim { /* following two fields are used for only global deadlock detection */ int (*cycle_fun)…; void *args; }` (`:345-350` ✔). This is a leftover hook with no distributed implementation.
  - The lock book (K10) confirms the table is volatile except for 2PC-prepared X locks.
- **Mechanism:** Locks are keyed by OID and owned by a local `tran_index`. The wait-for graph spans local transactions only.
- **Severity:** Critical for (a).
- **AA impact:** (a) **Blocker**: needs a global lock and resource service. (b) High: there are no cross-node locks, so conflicts become apply-time divergence (AA-04). (c) High.
- **Remediation:**
  - **Phase A:** none.
  - **Phase C:** for (b) and (c) use partitioned ownership, so no global locks are needed. For (a), a separate lock-service project.

### AA-18 — The unique-key check is entirely local; unique statistics are per server
- **Where / symbols:**
  - `btree_key_lock_and_append_object_unique` comment (`src/storage/btree.c:34578-34590` ✔): "Protect key by locking its first object. Every transaction that insert or delete objects will follow this rule."
  - `btree_key_find_and_lock_unique_of_unique` (`:29407`) → `mvcc_satisfies_delete` (`~:29512`).
  - `btree_key_lock_object` (`:30044`): conditional lock, `pgbuf_unfix`, unconditional lock, then the page-LSA recheck `if (LSA_EQ (&page_lsa, pgbuf_get_lsa (*leaf_page)))` (`:30139` ✔).
  - `logtb_is_active_other_mvccid` / `logtb_wait_for_tran_end` (`src/storage/btree_lock.cpp:69`, `:114`).
  - Unique stats: `logtb_update_global_unique_stats_by_delta` (`src/transaction/log_tran_table.c:6269`); multi-update check in `src/query/query_executor.c:20717-20723`.
- **Mechanism:**
  1. The inserter latches the leaf and finds the key's first OID.
  2. It asks the local MVCC table whether the inserting or deleting MVCCID is active, and if so waits through the local lock table.
  3. Otherwise it X-locks the first object.
  4. Its "did the page change?" test compares a page LSA, which assumes **one LSA space per page**.
- **Severity:** Critical.
- **AA impact:** (a) **Blocker**: latch, active test, lock and LSA recheck all assume one process and one log. (b) **Blocker**: the same key inserted on two nodes is accepted on both and then collides at apply, where it is skipped (AA-04). (c) High.
- **Remediation:**
  - **Phase A:** quarantine on apply (AA-04).
  - **Phase C:** key-range ownership (partitioned writes), or certification at commit that validates unique keys against a global index or owner.

### AA-19 — MVCC identity, snapshots, vacuum horizon and version-chain pointers are single-node coordinates
- **Where / symbols:**
  - `mvcctable::get_new_mvccid` (`src/transaction/mvcc_table.cpp:622-633` ✔): `id = log_Gl.hdr.mvcc_next_id; MVCCID_FORWARD (...)` under `m_new_mvccid_lock`. `MVCCID mvcc_next_id;` sits in the single log header (`src/transaction/log_storage.hpp:131` ✔).
  - `build_snapshot` copies the local active bitmap (`mvcc_table.cpp:284`; `src/transaction/mvcc_active_tran.hpp:75-90`).
  - `compute_oldest_visible_mvccid` (`:413` ✔) feeds vacuum (`src/query/vacuum.c:3447`, `:8719`).
  - The on-disk header is `MVCC_REC_HEADER { mvcc_ins_id; mvcc_del_id; LOG_LSA prev_version_lsa; }` (`src/transaction/mvcc.h:38-46`).
  - OOS chunk identity is a page LSA (`src/storage/oos_file.hpp:43` ✔).
  - K5: vacuum walks one global `prev_mvcc_op_log_lsa` chain.
- **Mechanism:**
  1. Visibility compares on-disk MVCCIDs against a local snapshot.
  2. Old versions are reached through `prev_version_lsa`, an address in the single local log.
  3. Vacuum removes anything older than the local horizon and never asks whether the transaction committed or aborted (K6).
  4. Two writers would allocate overlapping MVCCIDs and LSAs. A vacuum on node A cannot see snapshots on node B.
- **Severity:** Critical for (a).
- **AA impact:** (a) **Blocker**: needs a global MVCCID or timestamp oracle, global snapshots, a node-qualified log address in every record header and OOS stamp (a disk format change), and a global vacuum horizon. (b) High: local MVCC is fine, but there is no cross-node snapshot isolation. Replicated images carry meaningless MVCCIDs; the applier rewrites them under its own transaction (INFERRED, `src/transaction/log_applier.c:4598-4612`). (c) Moderate.
- **Remediation:** **Phase B:** if (a) is ever pursued, widen `LOG_LSA` to `(node, lsa)` in record headers and OOS stamps, and introduce a commit timestamp alongside the MVCCID. See the Track 2 and Track 3 dependencies.

### AA-20 — Exclusive per-process volume lock; every allocator is process-local
- **Where / symbols:**
  - `fileio_lock` / `fileio_mount`: `F_SETLK`/`F_WRLCK` per volume, failing with `ER_IO_MOUNT_LOCKED` (`src/storage/file_io.c:1029`, `:1078` ✔). Gated by the hidden parameter `PRM_ID_IO_LOCKF_ENABLE` (`src/base/system_parameter.c:1221-1225` ✔).
  - `static DISK_CACHE *disk_Cache` with `pthread_mutex_t mutex_extend` (`src/storage/disk_manager.c:199-214` ✔): sector reservation, so VFID and BTID allocation.
  - `boot_Db_parm->last_volid` (AA-13). The single prior-LSA list under `prior_lsa_mutex` (`src/transaction/log_append.cpp:179`, per agent). `static PGBUF_BUFFER_POOL pgbuf_Pool` (`src/storage/page_buffer.c:880`, per agent).
- **Mechanism:** A second process on the same volumes is refused. Turning the lock off removes the guard, but nothing else coordinates sectors, pages, LSAs or buffers, so the result is immediate corruption (INFERRED).
- **Severity:** Critical for (a).
- **AA impact:** (a) **Blocker**: shared storage means rewriting the buffer manager (K8 has no coherence), the disk and sector allocator, and the log. (b) Little. (c) Little.
- **Remediation:** **Phase C (a only):** this is a separate engine programme, not an increment.

### AA-21 — copylogdb ships physical pages bound to one DB lineage; SYNC waits without bound; the applier ignores 2PC records
- **Where / symbols:**
  - `logwr_set_hdr_and_flush_info` rejects a different `db_creation` with `ER_LOG_DOESNT_CORRESPOND_TO_DATABASE` (`src/transaction/log_writer.c:740-755`), and a restore-time mismatch with `reinit_copylog = true` (`:742` ✔).
  - `LOGWR_MODE_ASYNC/SEMISYNC/SYNC` (`src/transaction/log_writer.h:48-53`).
  - The flush waits on `flush_end_cond` with no timeout while a writer is in FETCH (`src/transaction/log_page_buffer.c:3983-4016`).
  - SEMISYNC delays fsync up to 1 s (`src/transaction/log_writer.c:1541-1556`).
  - `la_log_record_process` (`src/transaction/log_applier.c:7904-8130`): `LOG_2PC_*` records hit `default: break;`, and a `LOG_DUMMY_HA_SERVER_STATE` other than ACTIVE stops the apply (`:8095-8114`).
- **Mechanism:**
  1. The transport is a byte-faithful copy of one master's log, so the replica must share the master's physical lineage. Sidecar even relies on preserved logical page ids (K2).
  2. SYNC puts the slave's ack inside the master's group-commit path with `INF_WAIT`, so a slow slave stalls all commits.
  3. A transaction that is prepared but undecided at failover exists on the new master only as buffered items, not as an in-doubt branch (INFERRED).
- **Severity:** High.
- **AA impact:** (a) Moderate: could serve as a log-shipping substrate for read replicas. (b) **Blocker** as the transport, because physical page streams from two writers cannot be merged. A logical stream is required (AA-03). (c) High: the full mesh needs N·(N−1) streams, and XA is unsafe across failover.
- **Remediation:**
  - **Phase A:** a bounded SYNC wait with a degrade-to-ASYNC policy and alarm. Apply-side handling (or an explicit refusal) for prepared transactions at role change. Fix CBRD-28065 (commit ack before durable) first.
  - **Phase B:** a logical replication channel separate from physical log copy.

### AA-22 — 2PC/XA exists only as a dblink coordinator and an XA participant; the gtrid is a local int
- **Where / symbols:**
  - `struct log_2pc_global_data log_2pc_Userfun` (`src/transaction/log_2pc.c:90-108` ✔): dblink callbacks under `#ifdef CCI_XA`, otherwise all NULL.
  - `CMakeLists.txt:639-641` ✔ adds `-DCCI_XA` only `if(SUPPORT_XA)`. `build.sh:38-40` ✔ defaults `support_xa="true"`. Plain cmake without the flag leaves it off; CMakePresets was not checked.
  - `log_2pc_make_global_tran_id` hashes host id, pid and trid into an `int` (`:355-426` ✔).
  - Participant entry points are `tran_2pc_*` (`src/transaction/transaction_cl.c:856-1030` ✔) and CAS `CAS_FC_XA_PREPARE/RECOVER/END_TRAN` (`src/broker/cas_protocol.h:237-239`, `src/broker/cas_xa.c:49-95`, per agent).
  - Recent hardening: cd9645e5c7 (CBRD-28305, saved space for prepared transactions across restart). Open: CBRD-28422 (checkpoint window loses an in-doubt branch).
- **Mechanism:**
  1. The coordinator persists participants in `_db_global_tran` and flushes the WAL before sending PREPARE (`log_2pc.c:550-578`, per agent).
  2. In-doubt branches survive restart, including X locks (K10).
  3. The gtrid is not cluster-unique, and the decision log is not replicated to the HA peer (AA-21).
- **Severity:** Medium. This is a seed, not a blocker, and it carries known correctness debt.
- **AA impact:** (a) Little: not needed with a global lock and MVCC domain. (b) Moderate: a usable seed for cross-shard atomic commit. (c) Moderate.
- **Remediation:**
  - **Phase A:** fix CBRD-28422. Widen the gtrid to a 128-bit `(node_uuid, seq)` behind a compatibility shim. Add a 2PC record handler in the applier.
  - **Phase C:** reuse `log_2pc` as the participant side of a cluster commit protocol.

### AA-23 — The broker finds the writer by elimination; there is no master discovery or key routing
- **Where / symbols:**
  - `tbl_access_mode[] = { RW, RO, SO }` (`src/broker/broker_config.c:165-170` ✔; no PHRO entry).
  - `ux_database_connect` → `db_set_preferred_hosts`, `db_set_connect_order`, `db_restart_ex` (`src/broker/cas_execute.c:509-547`).
  - `boot_restart_client` makes a two-pass host walk (`src/transaction/boot_cl.c:733-880`).
  - `check_server_capabilities`: `(client_cap ^ server_cap) & NET_CAP_UPDATE_DISABLED` → `DB_HS_MISMATCHED_RW_MODE` (`src/communication/network_cl.c:296-309`). The server advertises `NET_CAP_UPDATE_DISABLED` from `db_Disable_modifications` (`src/communication/network_interface_sr.cpp:504-520`).
- **Mechanism:**
  1. An RW broker tries hosts in order and rejects the update-disabled ones.
  2. On the second pass the capability check is relaxed, so it can end up on a standby. Its writes then fail and it reconnects later via `db_need_reconnect` (`cas_execute.c:11794-11800`).
  3. With two ACTIVE servers it simply takes the first host in the list.
- **Severity:** Medium.
- **AA impact:** (a) Moderate: any node can serve. (b) High: key- or partition-aware routing is needed for conflict-free AA. (c) Moderate.
- **Remediation:**
  - **Phase A:** expose the HA role in the handshake and stop relaxing the RW check on pass 2 for RW brokers (or make it configurable).
  - **Phase C:** a routing table (partition → owner node) pushed to brokers.

### AA-24 — `css_check_ha_log_applier_working` condition is always true
- **Where / symbol:** `src/connection/server_support.c:1630-1642` ✔:
  ```c
  if (ha_Log_applier_state[i].state != HA_LOG_APPLIER_STATE_WORKING
      || ha_Log_applier_state[i].state != HA_LOG_APPLIER_STATE_DONE)
    { break; }
  ```
- **Mechanism:**
  1. `x != A || x != B` is always true, so the loop breaks at `i = 0`. The return test `i == ha_Server_num_of_hosts && (TO_BE_STANDBY || STANDBY)` (`:1643-1647` ✔) therefore fails, and the function returns false whenever there is at least one host.
  2. The callers at `:1743` and `:1910` therefore never see "appliers working". INFERRED consequence: TO_BE_STANDBY→STANDBY completion never comes from applier notifications, only from the "no clients left" path (`:1576-1590`).
- **Severity:** Low. It is a role-change liveness and logic defect, not data loss, but it sits in exactly the state machine AA must extend.
- **AA impact:** (a) Little. (b) Little. (c) Moderate.
- **Remediation:** **Phase A:** change `||` to `&&` (after confirming the intended semantics), plus a unit test. This is a good first landable PR.

---

## 4. Cross-track dependencies

| This track | Depends on / must land with | Why |
|---|---|---|
| AA-19 (MVCCID, `prev_version_lsa`, vacuum horizon) | **Track 2 (vacuum/MVCC)** findings on the vacuum log-block walk and `prev_mvcc_op_log_lsa` chain (K5). **Track 3 (logging)** on the single prior list and LSA format | Any (a) work or global-horizon work changes log record headers and vacuum's work list together. A node-qualified LSA is a Phase B log format change |
| AA-03, AA-05, AA-21 (logical replication stream) | **Track 3 (logging):** replication items reference master WAL bytes (CBRD-27230, 28292). The commit-ack durability hole (CBRD-28065). Postpone ordering (27987, 28102) | A logical stream needs a self-contained record format and a correct durable-commit predicate first. Otherwise AA amplifies single-node commit bugs into cross-node divergence |
| AA-11, AA-12 (OID identity) | **Track 1 (storage):** slotted-page slot reuse and physical slot undo (CBRD-27935, 27858, 27781, 27237, 26950), and OOS stub layout (K1) | A logical row id and the end of slot reuse while references exist are the same Phase B disk-format decision |
| AA-09, AA-10 (serial) | **Track 1/3:** serial's redo-only in-place `RVHF_UPDATE` (CBRD-28271, 28272) and HA serial image handling (27746) | Fix single-node serial durability before adding stride. A Phase B serial state file touches the storage and log formats |
| AA-02, AA-21 (failover, SYNC) | **Track 3:** archive retention held by `logwr_get_min_copied_fpageid` (K5), and CBRD-28423 (backup omits an archive vacuum needs) | Quorum or fencing and rebuild-after-split depend on correct archive retention and backup |
| AA-04, AA-08, AA-18 (conflicts) | **Track 2:** `mvcc_satisfies_committed` unsound walk (CBRD-28063). Partition redistribution drops `PREV_VERSION` (CBRD-28788) | Any certification or before-image compare builds on MVCC visibility primitives that are known to be unsound |
| AA-13 to AA-17, AA-20 (shared storage) | **Track 1:** pgbuf rebuild spec (K8), file and disk allocator. **Track 3:** single log | Model (a) needs all three tracks redesigned together. This is not separable |
| AA-22 (2PC) | **Track 3:** CBRD-28422 (prepare/checkpoint), the 2PC saved-space work (cd9645e5c7) | 2PC as an AA primitive needs a correct in-doubt recovery first |

---

## 5. Recommended Phase A starter projects and Phase B items

### Phase A: small, landable, disk- and protocol-compatible

Ordered by value per effort.

| # | Project | Findings | Size | Compatibility note |
|---|---|---|---|---|
| A1 | Fix `css_check_ha_log_applier_working` `\|\|`→`&&`, with a unit test of role transitions | AA-24 | XS | None |
| A2 | **Applier divergence control:** `ha_apply_on_conflict={skip,stop,quarantine}`, `fail_counter` in `applyinfo` / `hb status`, quarantine table | AA-04, AA-08 | S–M | Default `skip` keeps current behaviour |
| A3 | **Replication protocol version and origin marker:** log-header server-id or epoch, `LOG_DUMMY` origin record, copylogdb↔applylogdb version handshake | AA-03, CBRD-28292 | M | Append-only dummy record type. Check that old appliers ignore it |
| A4 | **Schema guard on apply:** ship the source `repr_id` and a schema hash, and refuse on mismatch instead of `or_replace_rep_id` silently | AA-05, AA-15 | M | New repl item subtype, gated by A3's version |
| A5 | **Serial and AUTO_INCREMENT node stride/offset parameters** | AA-10, AA-09 | S–M | Parameters only; no catalog change |
| A6 | **HA keyless-table and object-reference audit:** a DDL warning under HA, a checkdb report, an optional reject | AA-06, AA-11 | S | Warning by default |
| A7 | **Split-brain hardening:** refuse or warn on 2-node HA without ping hosts; audit-log the writes made while isolated | AA-02 | S | Config validation |
| A8 | **Bounded SYNC wait** with degrade-to-ASYNC and alarm | AA-21 | S | New parameter, default unbounded |
| A9 | **Single-node commit and 2PC correctness:** CBRD-28065, CBRD-28422 | AA-21, AA-22 | M | Bug fixes |
| A10 | **DDL replication context:** carry the effective schema and session timezone; reject non-deterministic DDL under HA | AA-07 | M | Statement record gains fields, gated by A3 |
| A11 | **HA role policy refactor:** unify the four single-active gates behind one `ha_role` API, with no behaviour change | AA-01 | M | Internal |
| A12 | Driver and broker **OID API deprecation**, plus a broker flag to reject `OID_GET`/`OID_PUT` on HA brokers | AA-12 | S | Warnings only |

### Phase B: major version, breaking

1. **Logical row identity.** A stable row id or (class, PK) reference replaces physical OIDs in object-domain columns, sets, client protocol handles and OOS heads. Pair it with Track 1's no-slot-reuse-while-referenced redesign. (AA-11, AA-12, AA-06)
2. **Self-describing logical replication records** decoupled from redo bytes: `{origin, gtid, commit_ts, schema_version, before/pk, after}`, plus a logical channel separate from physical copylogdb. (AA-03, AA-05, AA-21)
3. **Server-assigned global schema versions.** DDL replicated as catalog deltas. A persistent unique class-name index becomes the source of truth, and the vestigial `classname_table` EHID is removed. (AA-07, AA-14, AA-15)
4. **Serial state file** (fixed-slot, MVCC-independent), plus a `NODE PARTITIONED` serial attribute. (AA-09, AA-10; CBRD-28292:169)
5. **Commit timestamp (HLC) alongside the MVCCID** in the record header, as groundwork for conflict resolution and any future global snapshot. If (a) stays on the table, also a node-qualified LSA in `prev_version_lsa` and OOS stamps. (AA-19)
6. **128-bit global transaction id** for 2PC and XA. (AA-22)

### Phase C: AA runtime (recommended order)

1. Raft-style membership with epoch fencing tokens on every replication record. (AA-02)
2. An `ACTIVE_PEER` role and a partition→owner map. The write gate and emission gate consult the map. (AA-01)
3. Full-mesh or hub logical replication with origin filtering and GTID-set positioning. (AA-03)
4. A broker routing table. (AA-23)
5. Only then, optional certification-based general multi-master for non-partitioned tables. (AA-04, AA-18)
6. Model (a) as a separate research track.

---

## 6. Open questions

1. **Product requirement:** does "AA" mean write scaling across nodes, zero-RPO/RTO failover, or geo-distribution? Partitioned-write AA (recommended) covers the first two. General multi-master is needed only if apps cannot partition.
2. Are **object-domain columns, sets of objects and OID APIs** (AA-11, AA-12) used by real customers? This decides whether Phase B logical identity is mandatory or can be a "not supported under AA" restriction.
3. What fraction of customer HA schemas have **keyless tables** (AA-06)? Needs field data.
4. Does `CMakePresets.json` (used by the team's `just` builds) enable `SUPPORT_XA`? `build.sh` does, but this was not checked (AA-22).
5. AA-24: confirm the intended semantics (all appliers WORKING or DONE?) and whether TO_BE_STANDBY completion is actually affected at runtime (INFERRED).
6. Is `i__db_class_unique_name` a unique constraint enforced at catalog insert? If so, it is a partial persistent guard for class names (AA-14, INFERRED).
7. Does the applier ever translate OIDs inside replicated object-domain values (AA-11)? The static read says no (INFERRED). An HA test with an object-domain column would settle it.
8. After a split-brain failback, what exactly happens to the demoted node's log and DB? Is it a full rebuild, or does copylogdb reinit (`reinit_copylog`) silently discard the window? (AA-02, AA-21)
9. Is `ha_enable_sql_logging` (SQL text decoding of applied items) a viable seed for a logical channel, or only a debug aid? The docs contradict each other (K5 vs K2); the code says the apply path is RECDES.
10. Rolling-upgrade policy: Sidecar requires the same build on master and replica (K2), and OOS ADR-0006 requires an exact format stamp. Does the AA programme accept "same build across the cluster", or must Phase A3's version handshake support N/N+1?

---

## Appendix J — my-cubrid-jira survey (condensed)

- **Layout:** `issues/` holds ~441 Korean drafts, plus `comments/` (10) and `reviews/` (3 bundles). `CONTEXT.md` is a 29-line TDE vs transport-security glossary.
- **Keyword hits (files):** AA, multi-master, RAC, Aurora, PolarDB, split-brain = 0. HA 67, replication 35, applylogdb 11, copylogdb 5, failover 14, heartbeat 8, vacuum 167, OID 105, serial 50, auto_increment 9, 2PC 6, XA 3, CDC 26, TDE 107.
- **HA and applier:**
  - 27800: RECDES ring reuse.
  - 27801: composite-PK OOS update crash loop; failover waits on the applier.
  - 28315 / 26871: OIDs differ between master and replica.
  - 27230: replication item points at master WAL bytes.
  - 28567: serial row with OOS stub stops the slave.
  - 28292:130, 169: applier reads the full row image from `RVHF_UPDATE`; no protocol version.
  - 28051:127: DDL as SQL.
  - 28054:43, 55: applier re-ran write logic; value-ID continuation unchecked.
  - 28280: log consumer map; `log_recreate` drops postpone and vacuum work.
  - 26854: 95 HA manual failures.
- **Commit and 2PC:** 28065, 28422, 27936, 27987, 28102, 28046, 27964, 28107, 28849, 28423.
- **Vacuum and MVCC:** 27935, 27858, 27781, 27237, 26950, 27966, 28196, 26939, 28063, 28788, 28377, 28521, 26837.
- **Serial:** 28272, 28271, 28395, 27744, 27746.
- **Side channels:** 28072, 27937, 27942, 28071, 28257, 28386 (TDE plaintext side logs); 28185 (ping stale reply buffer); 27443 (heartbeat fd leak); 28570 (CDC session takeover).
