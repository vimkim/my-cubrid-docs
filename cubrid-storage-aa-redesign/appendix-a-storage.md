# Track 1 — Storage: structural defects and Active-Active implications

> 이 문서는 [제안서](proposal.md)의 부록 A이다. 범위: slotted page, 물리 OID, heap, page buffer, DWB, file/disk manager, lock manager. `file:line` 인용의 정확성을 보존하기 위해 트랙 원문(영어)을 그대로 싣는다. 한국어 요약과 결정은 제안서에 있다.

> Space Lead 정정 (2026-12-13): 아래 S19는 도달 불가 코드이고(`dwb_read_page` 는 항상 `NO_ERROR` 를 반환), S22는 무음 실패가 아니다(release에서 `ER_FAILED` 반환). 트랙 원문은 보존하며, 분류는 [제안서 9.3절](proposal.md#93-phase-0-분류-정정)이 우선한다.

- Source: CUBRID `develop` worktree @ `dd84074ab80659cbc9300d01b36803c032a7a06c` (CUBRID develop, 2026-12-10). All `file:line` below are relative to the repo root at this commit.
- Work-tracker #1258, Herdr Space w32N, track `storage`.
- Method: four parallel read-only sub-analyses (slotted page/heap, physical OID, page buffer/DWB, file/disk/lock manager), each verifying every line with `grep -n`/`sed -n`; the decisive lines for every Critical/High finding were then re-verified by the tab lead (marked **[re-verified]**). Raw notes with longer evidence and answers to every brief question:
  - `track1-raw-slotted-heap.md`, `track1-raw-oid.md`, `track1-raw-pgbuf.md`, `track1-raw-file-disk-lock.md` (local working notes of the track; not retained in Git, summarized here).
- AA models: **(a)** shared/disaggregated storage (RAC / Aurora / PolarDB), **(b)** shared-nothing multi-master (logical replication or consensus), **(c)** extending current HA (copylogdb/applylogdb). Phases: **A** incremental, disk/protocol compatible; **B** major-version breaking redesign; **C** AA runtime/coordination.
- INFERRED = reasoned from read code, not executed or fully traced.

---

## 1. Scope and files read

**Source (read-only):**
- `src/storage/slotted_page.c/.h`, `heap_file.c/.h`, `overflow_file.c/.h`, `heap_oos.cpp`, `oos_file.cpp/.hpp`, `bestspace.cpp/.hpp`, `bestspace_map.cpp`
- `src/storage/page_buffer.c/.h`, `double_write_buffer.cpp`, `file_io.c/.h`, `tde.c/.h`
- `src/storage/file_manager.c/.h`, `disk_manager.c/.h`, `oid.c/.h`, `storage_common.h`, `btree.c/.h`, `system_catalog.c`, `catalog_class.c`
- `src/transaction/lock_manager.c/.h`, `mvcc.h`, `mvcc_table.cpp`, `log_tran_table.c`, `log_2pc.c`, `log_recovery.c`, `log_manager.c` (only where storage state crosses into it), `replication.c`, `log_applier.c`
- `src/query/vacuum.c` (heap-record vacuum and page-removal paths only), `src/object/work_space.c`, `locator_cl.c`, `locator_sr.c`, `src/broker/cas_execute.c`, `src/compat/dbtype_def.h`, `src/base/object_representation*.h`, `src/base/system_parameter.c`, `src/transaction/boot_sr.c`
- Commits inspected: `cd9645e5c7` (CBRD-28305, saved space of prepared transaction), `ea2a214587` (CBRD-28166, prev-version LSA for in-doubt 2PC), `17eb1f6f2b` (CBRD-27936, saved-space release after commit log).

**Existing docs read (cited, not duplicated):**
- `src/storage/AGENTS.md`, `src/storage/docs/*.md` (storage-foundations, heap-record-pages, buffer-io-durability, disk-file-space)
- `../code-analysis/pgbuf/` (README, `pgbuf-defects-report_5cd4f860e_claude.md` D1–D8, `e6ed61e_claude/00,01,02,04,05,09`), `pgbuf-rebuild-spec/ch01,ch09`, `pgbuf-grill/`, `storage-grill/`
- `../oos/design-contradictions.md`, `sidecar/README.md`, `sidecar/grounding.md`
- `../code-analysis/lock-lock-manager-self-lock-mvcc-lock/f30f1c2_codex/report.json` (conclusions only; its line numbers are stale at dd84074ab8)

**Status of defects reported by earlier docs, at dd84074ab8:**

| Earlier report | Status now | Evidence |
|---|---|---|
| sidecar/README #776: commit frees saved space before commit record | **Fixed** | `log_manager.c:5644-5651` (release after commit log appended) **[re-verified]** |
| sidecar/README #775: relocation vacuum releases forward page before sysop commit | **Fixed** | `vacuum.c:2699-2702`, `2733-2734` **[re-verified]** |
| sidecar/README #774: TDE plaintext in relocation vacuum undo | **Fixed** | `tde.h:136` (`RVVAC_HEAP_RECORD_VACUUM` in `LOG_MAY_CONTAIN_USER_DATA`) |
| pgbuf D1: `FLUSHING_TO_DISK` leak on early return | **Fixed** | both returns go to the cleanup at `page_buffer.c:11970` |
| pgbuf P1: lock-free path unregisters a prevent-dealloc it never registered | **Still present** (per sub-analysis) | register `page_buffer.c:2489-2492`, unregister `2585-2590` |
| (new) `dwb_read_page` error path returns holding BCB mutex + VPID page lock | **Present** | `page_buffer.c:9328-9333` vs. the `fileio_read` error path at `9338-9350`, which releases both **[re-verified]** |
| sidecar/grounding line refs 156/337 | **Stale** line numbers | — |

**Correction to the brief:** `REC_MVCC_NEXT_VERSION` does not exist in develop. Record types are 1–7 (`REC_ASSIGN_ADDRESS` … `REC_DELETED_WILL_REUSE`), `storage_common.h:1195-1220`. MVCC versions are not chained in the heap. The heap holds only the newest version, and older versions are reached through `prev_version_lsa` into the **log** (see S09).

**Anchor-type map** (who uses which slot policy):

| Page type | anchor | saved space | Evidence |
|---|---|---|---|
| Heap | `ANCHORED_DONT_REUSE_SLOTS` | on | `heap_file.c:1286-1289` **[re-verified]** |
| Catalog | `ANCHORED_DONT_REUSE_SLOTS` | on | `system_catalog.c:645` |
| OOS | `ANCHORED` | off | `oos_file.cpp:3586` |
| B-tree, extendible hash | `UNANCHORED_KEEP_SEQUENCE` | — | `btree.c:5332`, `extendible_hash.c:661` |
| `UNANCHORED_ANY_SEQUENCE` | no caller | — | — |
| Overflow pages | not slotted | — | `overflow_file.h:37-50` |

---

## 2. Findings table

Severity reflects today's single-node engine, adjusted where the defect becomes a blocker under AA (stated in the detail). AA columns: **B** = blocker, **H** = high cost, **M** = moderate, **L** = low, **–** = not affected.

| ID | Title | Sev. | Primary file:line | (a) | (b) | (c) |
|---|---|---|---|---|---|---|
| S01 | Saved space for undo is in-memory only, keyed by VPID, never logged | High | `slotted_page.c:90-160`, `494-528`, `846-854` | B | – | – |
| S02 | `spage_insert_for_recovery` overwrites an occupied slot in release builds | High | `slotted_page.c:2137-2147` | H | – | – |
| S03 | Vacuum's slot-undo safety rests on an exclusive local latch held to sysop commit | Medium | `vacuum.c:2699-2734`; `slotted_page.c:509-513` | H | – | – |
| S04 | OID is a raw 8-byte physical address with flags stolen from its spare bits | High | `dbtype_def.h:1055-1060`; `btree.c:121-136` | M | B | L |
| S05 | B-tree entries store physical OIDs, are OID-ordered, and vacuum deletes by (key, OID) | High | `btree.h:648-653`; `btree.c:13495`, `17243-17281`; `vacuum.c:3852-3941` | M | B | – |
| S06 | Client workspace, network protocol, CAS and CCI/JDBC exchange raw OIDs | High | `locator_cl.c:6048-6059`; `cas_execute.c:3075-3082`; `cas_cci.h:713-722` | M | H | M |
| S07 | OIDs persist as user data, catalog links and the bootstrap root | Medium-High | `object_primitive.c:5353-5361`; `boot_sr.c:134`, `2461`; `system_catalog.c:183-189` | L | B | M |
| S08 | HA replication is PK-keyed but ships raw heap images; CDC names tables by class OID | Medium (High as AA base) | `replication.c:544-551`; `log_applier.c:4390`, `4570`; `log_manager.c:13472-13474` | – | H | H |
| S09 | Old MVCC versions live only in the local log; rows point to them by an unlogged local LSA | Critical | `mvcc.h:38-46`; `heap_file.c:34448-34477`, `34003`; `log_recovery.c:3484-3487` | B | H | L |
| S10 | MVCCIDs in every record and page, and the MVCCID self-lock, come from one node-local counter | Critical for (a) | `mvcc.h:43-44`; `mvcc_table.cpp:624`; `log_tran_table.c:4898-4911`; `lock_manager.c:8575-8598` | B | H | – |
| S11 | One row read fixes many pages; ordered fix aborts after one retry | Medium | `heap_file.c:8329`, `8389-8446` | H | – | – |
| S12 | Heap header, OOS header, file header and file tracker are per-file/global write-latch hotspots | Medium-High | `heap_file.c:28484-28510`; `oos_file.cpp:3463-3464`; `file_manager.c:5462`, `474-475` | H | – | – |
| S13 | Bestspace free-space hints are node-local memory keyed by VPID | Medium | `bestspace.hpp:520-607`; `heap_file.c:206-234` | H | – | – |
| S14 | Representation ids, CHN and OID-keyed caches are local, with local-only invalidation | Medium | `object_representation_constants.h:176`; `heap_file.c:415-485`, `16141-16144`; `log_manager.c:5526-5531` | H | M | L |
| S15 | Format ceilings: 4-byte slot (≤16 KiB page), 24-bit repid, 1 spare flag bit, 16-bit OOS stamp offset | Low-Medium | `slotted_page.h:85-91`; `object_representation_constants.h:159-176`; `oos_file.hpp:148-157` | M | L | – |
| S16 | The page's only version is a single-log LSA serving five roles; no checksum, no read validation | Critical | `file_io.h:144-154`; `log_recovery.c:553`; `tde.c:988-990`; `file_io.h:354` | B | – | – |
| S17 | The buffer hash is the only page directory; no coherence state; invalidation is best-effort | Critical | `page_buffer.c:8616-8629`, `3461-3465`, `9660-9662` | B | – | – |
| S18 | WAL, checkpoint redo point and discard intervals are bound to one local log | Critical | `page_buffer.c:11861-11866`, `3575-3657`; `log_page_buffer.c:12770-12781` | B | – | – |
| S19 | DWB is node-local, asynchronous, and on the read path | High | `double_write_buffer.cpp:307`, `2788-2816`; `page_buffer.c:9328` | H | – | – |
| S20 | Latch deadlocks are avoided by local ordering and broken by a 300 s timeout | High (for (a)) | `page_buffer.c:109`, `8118`, `8162-8168`, `13290-13340` | H | L | L |
| S21 | Page reuse and page removal are decided from local state (prevent-dealloc counter, hint caches) | High (for (a)) | `vacuum.c:1980-1981`; `page_buffer.c:15905`, `16502`; `file_manager.c:6323-6365`, `4340-4345` | H | – | – |
| S22 | The free-sector authority is an unlogged in-memory cache in front of the logged bitmap | Critical for (a) | `disk_manager.c:159-214`, `4264-4270`, `5025` | B | – | – |
| S23 | Volume extension, volume ids, temp volumes and the mount fence assume one instance | High (for (a)) | `disk_manager.c:1727`, `2862-2866`; `boot_sr.c:6288`; `file_io.c:978-989` | B | – | – |
| S24 | The lock table and deadlock detector live in one process; lock names are physical OIDs | Critical for (a) | `lock_manager.h:115-117`, `186-209`; `lock_manager.c:641`, `1319-1340`, `11053` | B | H | M |
| S25 | The TDE page nonce is the page LSA (CTR mode); nonce uniqueness depends on single-log LSAs | Medium (High in AA) | `tde.c:988-990`, `1155-1158` | H | L | – |

Totals: Critical 7 (S09, S10, S16, S17, S18, S22, S24); High 9 (S01, S02, S04, S05, S06, S19, S20, S21, S23); Medium-High 2 (S07, S12); Medium 6 (S03, S08, S11, S13, S14, S25); Low-Medium 1 (S15).

---

## 3. Findings in detail

### Family I — "Undo must put the row back in the same physical slot" (S01–S03)

CUBRID rows are named by `(volid, pageid, slotid)` (S04). Rollback of a delete or shrinking update must therefore re-insert the old image **at the same slot of the same page**. Three mechanisms, none of them durable or cluster-wide, enforce this today: an in-memory reservation table (S01), a debug-only assertion (S02), and a held page latch (S03). Any AA model with more than one writer per page must replace all three together. `../oos/design-contradictions.md` §4 proves the same problem for OOS (reserving the slot number alone cannot guarantee undo).

#### S01. Saved space for undo is in-memory only, keyed by VPID, never logged — **High** (Blocker for (a))

- **Where:** `slotted_page.c:90-118` (`SPAGE_SAVE_ENTRY`, `SPAGE_SAVE_HEAD` with `vpid`, `mutex`), `slotted_page.c:160` (`static spage_saving_hashmap_type spage_Saving_hashmap`), `spage_save_space` `494-528`, `spage_get_saved_spaces` `833-898`, free-space checks `4785-4814`. Release: `log_manager.c:5644-5651`, `5744-5748`. **[re-verified]**
- **Code (log_2pc.c:1693-1697):**
  ```c
  * Note: Other transactions cannot take the space a transaction freed on a page until it ends, so that its rollback
  *       can put the old records back (spage_save_space). The saved space lives only in memory. A prepared transaction
  *       may be rolled back after a restart, so restart recovery reads the space back from this record
  ```
- **Mechanism:**
  1. A delete or shrinking update on a heap or catalog page calls `spage_save_space`. It adds `(tranid, VPID, bytes)` to a lock-free hashmap with a mutex per page entry.
  2. Every later free-space check on that page (`spage_max_space_for_new_record`, `spage_get_free_space_without_saving`; `4785-4814`) looks up the hash and takes the per-page mutex. That is one more global structure on the insert hot path.
  3. Nothing is logged. During crash recovery `spage_get_saved_spaces` returns 0 because "If we are recovering, no other transaction should exist" (`846-854`). Restart is safe only because restart undo runs before any new transaction starts.
  4. The cost of the design is visible in history. CBRD-28305 (`cd9645e5c7`) found a prepared XA branch whose reservation was lost on restart, so its rollback "failed its heap undo yet reported success". The fix needed a new log record type `RVSP_2PC_SAVED_SPACES`. CBRD-27936 (`17eb1f6f2b`) fixed an ordering race between releasing the reservation and the commit record.
- **AA impact:**
  - (a) Blocker. Node B's insert cannot see node A's reservation. B fills the space, and A's rollback then cannot re-insert (S02 decides what happens next). A reservation table keyed by VPID would have to be global, or travel with the page.
  - (b) None. Each node owns its pages.
  - (c) None. applylogdb replays logically.
- **Remediation:**
  - **A:** assert and diagnose reservation consistency. Expose saved bytes per page in a debug or check routine (`spage_check`).
  - **B:** move the reservation onto the page. Use an ITL-like per-slot "reserved for undo by tran X" marker in a v2 slot or header, so any node that reads the page sees it. Or make undo slot-independent: logical undo that re-inserts anywhere and relinks a logical row id (needs S04).
  - **C:** under (a), the reservation travels with the page image through the global cache directory (S17).

#### S02. `spage_insert_for_recovery` silently overwrites an occupied slot in release builds — **High**

- **Where:** `slotted_page.c:2108-2175`, decisive lines `2137-2147`; `spage_find_empty_slot_at` `1820` and its `REC_DELETED_WILL_REUSE` reuse branch `1768-1776`; `spage_compact` fatal at `1364-1377`. **[re-verified]**
- **Code:**
  ```c
  /* If there is a record located at the given slot, the record is removed */
  if (slot_id < page_header_p->num_slots)
    { slot_p = spage_find_slot (page_p, page_header_p, slot_id, false);
      assert (page_header_p->anchor_type == ANCHORED || page_header_p->anchor_type == ANCHORED_DONT_REUSE_SLOTS);
      assert (slot_p->offset_to_record == SPAGE_EMPTY_OFFSET);
      slot_p->record_type = REC_DELETED_WILL_REUSE; }
  ```
- **Mechanism** (path read, not executed: INFERRED consequence chain):
  1. Undo of `RVHF_DELETE`, undo of a vacuum record (`vacuum.c:8476-8481` → `heap_rv_redo_insert`), and the OOS, catalog and extendible-hash recovery inserts (`oos_file.cpp:5054`, `system_catalog.c:5334`, `extendible_hash.c:5100`) all call `spage_insert_for_recovery`.
  2. If S01 or S03 ever fails to keep the slot free, the debug build asserts. The release build relabels the live slot `REC_DELETED_WILL_REUSE`, and `spage_find_empty_slot_at` then takes it as free space. The committed row of the other transaction is silently replaced, and its bytes are orphaned in the page.
  3. The header's `num_records` is incremented again, so it no longer matches the non-empty slots. The next `spage_compact` notices, sets `ER_SP_WRONG_NUM_SLOTS` and calls `logpb_fatal_error_exit_immediately_wo_flush` (`1364-1377`). Silent data loss turns into a delayed server crash, possibly during redo, when the page is compacted again.
- **AA impact:** (a) H. Every gap in a distributed replacement of S01 or S03 lands here as silent corruption. (b) and (c) none.
- **Remediation:**
  - **A (starter):** replace the assert with a release-mode check that raises a recoverable or fatal error *before* modifying the page, plus a perfmon counter. Fully compatible; no format change.
  - **B:** identity-stamped slots. OOS already stamps chunks with a packed LSA (`oos_file.hpp:148-151`); generalize that so undo verifies "this slot still holds what I deleted".
  - **C:** undo records idempotent and identity-checked, so replay on another node is safe.

#### S03. Vacuum's slot-undo safety rests on an exclusive local latch held until sysop commit — **Medium** (correct today; implicit invariant)

- **Where:** `vacuum.c:2643-2648` (sysop start), `2659` and `2689` (slots freed; the forward slot is marked reusable), `2699-2702` and `2733-2734` (`log_sysop_commit`, then unfix). `slotted_page.c:509-513`: vacuum never reserves space. `spage_vacuum_slot` `5002-5036`. **[re-verified]**
- **Code (vacuum.c:2699-2701):**
  ```c
  /* Keep the forward page fixed until no abort can roll the sysop back (LOG_SYSOP_START_POSTPONE). Until then, an
   * abort puts REC_NEWHOME back into the vacuumed slot, so no other transaction may reuse the slot; ...
  ```
- **Mechanism:** vacuum frees `REC_RELOCATION` and `REC_NEWHOME` slots inside a system operation that can be undone, and records no saved space (`509-513`). The only thing that stops another inserter from reusing the slot before the sysop commits is that vacuum still holds the page write latch. This was the cause of defect #775, now fixed. The invariant lives in a comment, not in a type or an assertion.
- **AA impact:** (a) H. A local latch does not exclude another node; the page would need a global X grant held across the sysop (S17, S24). (b) and (c) none.
- **Remediation:**
  - **A:** add a debug assertion in `spage_insert` that no open vacuum sysop on this thread or page has freed this slot.
  - **B:** make vacuum's slot free a commit-postponed action that is never undone, as the OOS reclaim design does (ADR-0008, `cubrid-verify-vacuum-slot-undo` model).
  - **C:** page exclusivity comes from the global lock or cache directory.

### Family II — Physical OID as the universal identity (S04–S08)

#### S04. OID is a raw 8-byte physical address, with flags stolen from its spare bits — **High**

- **Where:** `dbtype_def.h:1055-1060` **[re-verified]**; `object_representation_constants.h:67-70` (`OR_OID_SIZE 8`); `page_buffer.h:46-47` (`VPID_GET_FROM_OID`, a plain copy with no lookup); `storage_common.h:1201-1210` (relocation stubs).
- **Code:**
  ```c
  struct db_identifier { int pageid; short slotid; short volid; };
  /* btree.c:121-128: */
  #define BTREE_LEAF_RECORD_FENCE ((short) 0x1000)  ... BTREE_LEAF_RECORD_CLASS_OID ((short) 0x8000)
  #define BTREE_OID_HAS_MVCC_INSID ((short) 0x4000)  /* in volid */
  ```
- **Mechanism:**
  1. An OID resolves directly to a page and slot. The only indirection is the heap relocation stub (`REC_RELOCATION` → `REC_NEWHOME`), which exists so the OID survives a growing update.
  2. Flags are packed into the "unused" high bits of the OID:
     - B-tree record flags in `slotid` bits 12–15, and MVCC flags in `volid` bits 14–15 (`btree.c:121-136`, `144-149`) **[re-verified]**.
     - The heap log address uses `slotid` bit 15 (`heap_file.c:666`, `24270`).
     - The virtual class-directory OID sets `slotid` bit 15 (`oid.h:38`, `151-163`).
     - Temp OIDs use negative `pageid` with `slotid = -tran_index` (`oid.h:53-55`, `84`).
  3. These tricks are valid only while `slotid < 0x1000`, that is 4-byte slots and pages of at most 16 KiB (S15). That bound comes from arithmetic and is not enforced by any static assert (INFERRED).
- **Size of the surface** (grep over `src/**/*.{c,cpp,h,hpp,y,i}`, from `track1-raw-oid.md` F9):

  | Pattern | Hits | Files |
  |---|---|---|
  | `OID_EQ` | 222 | 48 |
  | `OID_ISNULL` | 412 | 54 |
  | `COPY_OID` | 339 | 46 |
  | `OR_OID_SIZE` | 243 | 27 |
  | `or_pack_oid` / `or_unpack_oid` | 213 | 14 |
  | `OID` declarations | 3721 | 239 |

  44 of 209 server request handlers in `network.h` pack or unpack OIDs directly.
- **AA impact:**
  - (a) M. The OID is globally meaningful on shared storage, but slot reuse needs cluster-wide MVCC horizons (S10).
  - (b) Blocker. The same OID names different rows on different nodes, so every OID-keyed structure must switch to a logical key.
  - (c) L. HA already keys by PK (S08).
- **Remediation:**
  - **A (starter):** static asserts for the bit budget; one `oid_to_vpid()` accessor replacing open-coded `VPID_GET_FROM_OID`; an inventory of on-disk OID storage (S05, S07).
  - **B:** keep 8 bytes but change their meaning to a logical row id with a mapping file (page-fill math unchanged). Or widen to a versioned 12–16-byte locator (major version: CCI/JDBC/CDC/protocol). Move the B-tree flags into explicit header bytes.
  - **C:** route and lock by `(table id, PK)` or by logical row id.

#### S05. B-tree entries store physical OIDs, are OID-ordered, and vacuum deletes by (key, OID) — **High**

- **Where:**
  - `btree.h:648-653` (`BTREE_OBJECT_INFO {OID oid; OID class_oid; BTREE_MVCC_INFO mvcc_info;}`).
  - Unique indexes store the class OID per object (`btree.c:2919`; `topclass_oid`, `btree_load.h:263`).
  - Overflow OID pages are kept OID-ordered (`btree.c:13495-13497`) and binary-searched with `OID_LT` (`17243`, `17281`).
  - Vacuum rebuilds the OID from the log address (`vacuum.c:3852-3854`) and calls `btree_vacuum_object (..., &key_buf, &oid, &class_oid, ...)` (`vacuum.c:3907`, `3941`).
- **Mechanism:** every secondary index entry points at a physical slot. If a row's physical location changes without a forwarding stub, every index must be rewritten. Index entries are ordered and located by OID, so OID ordering is part of the index layout. Vacuum finds index garbage by `(key, physical OID)`.
- **AA impact:**
  - (a) M. Works on shared storage, but every index leaf write is a cross-node page transfer (S17).
  - (b) Blocker for global secondary indexes: they must carry the PK or a logical id (the InnoDB/TiDB/CockroachDB pattern).
  - (c) None. Indexes are rebuilt logically on the slave.
- **Remediation:**
  - **A:** none format-wise. Keep the OID-in-index contract documented in `btree-indexes.md`.
  - **B:** a logical row id in index entries, same 8 bytes, plus a row-id → location map. Or a clustered-by-PK primary with PK-carrying secondaries. Either way, vacuum's `(key, OID)` addressing changes in step (track 2).
  - **C:** global index partitioning by key.

#### S06. The client workspace, server protocol, CAS and CCI/JDBC all exchange raw OIDs — **High** (API compatibility)

- **Where:**
  - Workspace MOP table hashed by `OID_PSEUDO_KEY` (`work_space.c:656`, `1193`).
  - Permanent OID assigned before insert via a round trip: `locator_assign_oid` (`locator_cl.c:6048`) → `heap_assign_address` (`locator_sr.c:2185`), which writes `REC_ASSIGN_ADDRESS` → `ws_update_oid` (`locator_cl.c:6059`).
  - `LC_COPYAREA_ONEOBJ` carries `class_oid`/`oid` (`locator.h:258-267`).
  - CHN check keyed by OID (`locator_sr.c:2372`, `2498`).
  - CAS returns every single-row INSERT's OID (`cas_execute.c:3075-3082`, `3454`; wire format `cas_net_buf.c:246-248`). Updatable result sets force row OIDs (`cas_execute.c:1717-1725`).
  - Public APIs `cci_oid_get` / `cci_oid_put` / `T_CCI_OID_CMD` (`cas_cci.h:713-722`, `853-854`); JDBC `CUBRIDOIDImpl`.
- **Mechanism:** the physical address is an application-visible handle. A driver can hold an OID across statements and dereference it later. With `create_table_reuseoid = true` by default (`system_parameter.c:4743-4749` **[re-verified]**), a slot can be vacuumed and reused, so a stale handle can silently name a different row (INFERRED, standard REUSE_OID semantics).
- **AA impact:**
  - (a) M. Works until slot reuse.
  - (b) H. Handles don't survive routing or failover between masters.
  - (c) M. After failover the slave's OIDs differ from the master's, so driver-held OIDs are invalid (INFERRED).
- **Remediation:**
  - **A:** document OID handles as session-scoped. Switch updatable result sets to PK-based positioning where a PK exists. Treat the OID as an opaque 8-byte row handle in drivers.
  - **B:** a 16-byte logical handle after a protocol version bump.
  - **C:** handles resolved through the routing layer.

#### S07. OIDs persist as user data, catalog links and the bootstrap root — **Medium-High**

- **Where:**
  - Reading an object column turns the stored OID straight into a live reference: `db_make_object (value, ws_mop (&oid))` (`object_primitive.c:5353-5361`).
  - Catalog columns `class_of`, `sub_classes`, `super_classes`, `groups` are object/set-of-object typed (`schema_system_catalog_install.cpp:597`, `611-612`, `500-501`).
  - Catalog hash keyed by `DB_TYPE_OBJECT` (`system_catalog.c:2674`; `CATALOG_KEY` `183-189`).
  - Bootstrap chain: volume-0 header → boot heap (`boot_sr.c:2371`) → `rootclass_oid` in dbparm (`boot_sr.c:134`) → `oid_set_root` (`boot_sr.c:2461`). It is sent to clients in the server credential (`boot_sr.c:3488`).
  - Every heap page stores `heap_chain.class_oid` (`heap_file.c:288-292`); file descriptors store class OIDs (`file_manager.h:107-111`, `131-135`).
- **Mechanism:** physical OIDs live in user rows, in catalog rows and in the boot parameter record. The engine already knows recycled OIDs break references: REUSE_OID tables cannot be referenced (`semantic_check.c:4824-4827`), and compactdb nulls dangling references (`compactdb.c:605-611`).
- **AA impact:**
  - (a) L.
  - (b) Blocker for object-typed columns and catalog identity: class OIDs differ per node once DDL is replayed as SQL (INFERRED).
  - (c) M. Object-typed columns replicate as master OIDs (S08).
- **Remediation:**
  - **A:** forbid object-typed columns on tables marked for AA; add a persistent class UUID in the catalog (additive column).
  - **B:** a logical object id inside `DB_TYPE_OBJECT`, and a catalog keyed by class id. unloaddb's `@class|instance` encoding (`unload_object.c:3130-3135`) is precedent for a logical reference form.
  - **C:** a global class-id registry.

#### S08. HA replication is PK-keyed but ships raw heap images; CDC names tables by class OID — **Medium** (High as the AA base)

- **Where:**
  - Replication payload = class name + packed PK + digest (`replication.c:544-551` **[re-verified]**). The row OID is kept in memory only (`replication.c:467`).
  - The applier parses the master's raw heap record image (`log_applier.c:4390`, `4570`) and looks up OOS values by the master's OOS OID (`log_applier.c:4158`, `4446`; INFERRED no remapping).
  - CDC table id = raw class OID as `uint64` (`log_manager.c:13472-13474` **[re-verified]**; `cubrid_log.h:83-86`, `139`).
- **Mechanism:** HA already identifies rows by primary key, which is the right shape for logical replication. But the row body is the master's physical record format, including representation id, OOS stubs pointing into the master's OOS file, and object-typed column OIDs. CDC consumers see a physical class OID as the table identity, and it changes across unload/reload or on another node.
- **AA impact:**
  - (a) None.
  - (b) H. This is the best starting point for multi-master change capture. It lacks an origin-node tag, conflict detection, a stable table id, and a self-describing row image.
  - (c) H. Any multi-writer extension of HA inherits these gaps.
- **Remediation:**
  - **A:** add the class UUID (S07) to replication and CDC records as an additive field; resolve OOS values into the record before shipping.
  - **B:** logical row images (column id → value) instead of raw heap images.
  - **C:** origin tags plus conflict resolution (LWW / HLC / certification) (track 3, track 4).

### Family III — MVCC state tied to one node (S09–S10)

#### S09. Old MVCC versions live only in the local log, and rows point to them by an unlogged local LSA — **Critical**

- **Where:**
  - `mvcc.h:38-46` (`mvcc_rec_header.prev_version_lsa`) **[re-verified]**.
  - `heap_update_set_prev_version` `heap_file.c:34448-34477`: it writes the LSA into the row and calls `pgbuf_set_dirty` with no log record **[re-verified]**. Callers are at `heap_file.c:31594`, `31608-31616`.
  - Readers walk `heap_get_visible_version_from_log` `heap_file.c:33969`, loop `34003-34005` **[re-verified]**.
  - Big records log the whole old image as undo (`RVHF_MVCC_UPDATE_OVERFLOW`, `heap_file.c:30904`).
  - `log_recovery.c:3484-3487` **[re-verified]**.
- **Code (log_recovery.c:3486-3487):**
  ```c
  * Note: An update stores that lsa without logging it, so redo leaves it null. Only a reader of an active
  *       transaction's row follows it, and after restart the in-doubt transactions are the active ones.
  ```
- **Mechanism:**
  1. MVCC UPDATE overwrites the heap record in place. The previous version exists only as the undo image in the WAL.
  2. After logging, the heap stamps the new record with `prev_version_lsa`, the local log address of that undo record. The stamp itself is not logged.
  3. A snapshot reader that finds the newest version invisible follows `prev_version_lsa`, reading one log page per hop through the log page buffer (track 3).
  4. Redo rebuilds the page without the stamp. CBRD-28166 (`ea2a214587`) had to add `log_recovery_2pc_restore_prev_versions` to repair it for in-doubt 2PC.
  5. Consequences:
     - Version reads compete with the log for I/O.
     - Long-running snapshots pin the log (track 2/3).
     - A redo-built page is not byte-identical to the primary's page.
- **AA impact:**
  - (a) Blocker. Node B reading a row node A updated must read A's log by A's LSA. Pages B rebuilds by redo lack the pointer. Every node would need random-access reads of every other node's log.
  - (b) H. Versions cannot be shipped physically, and each node keeps its own chain (acceptable but non-portable).
  - (c) L. The standby reads only its own log (INFERRED).
- **Remediation:**
  - **A (starter):** log the `prev_version_lsa` stamp (redo-only record or folded into the update record) so redo produces the same page as the primary. Appending a recovery index is additive; old logs stay readable (compatibility: track 3 to confirm).
  - **B:** an in-page or undo-segment version store (Oracle/InnoDB-style undo tablespace in data pages), so versions are reachable through the page buffer and therefore shareable (S17).
  - **C:** a global SCN/LSN so version pointers are cluster-wide.

#### S10. MVCCIDs in every record and page, and the MVCCID self-lock, come from one node-local counter — **Critical for (a)**

- **Where:**
  - `mvcc.h:43-44` (`mvcc_ins_id`, `mvcc_del_id` in every record) **[re-verified]**; `heap_file.c:295` (`HEAP_CHAIN.max_mvccid`); snapshot check `heap_file.c:34041`.
  - Allocator `mvcctable::get_new_mvccid` `mvcc_table.cpp:624`.
  - Self-lock: `log_tran_table.c:4898-4911` (writer takes X on its own MVCCID at assignment) **[re-verified]**.
  - Waiters: `lock_wait_transaction_mvccid` (`lock_manager.c:8547`) → `lock_find_self_lock_owner` (`8575-8598`), a local hash lookup.
- **Mechanism:**
  1. The on-disk heap and B-tree visibility state is an MVCCID from a single in-process counter.
  2. Uniqueness and FK checks that meet an in-progress inserter wait on that inserter's MVCCID self-lock in the local lock table.
- **AA impact:**
  - (a) Blocker. A global MVCCID/snapshot service is needed (or node-prefixed ids with a global horizon), and vacuum's oldest-visible computation must become cluster-wide (track 2). On the positive side, the MVCCID is the one lock name that is already location-independent, so it is the easiest resource to master globally.
  - (b) H. Unique constraints cannot be enforced across masters by local self-locks; this needs key ownership or commit-time certification. Without it, duplicate keys commit (INFERRED for AA).
  - (c) None today.
- **Remediation:**
  - **A:** put the allocator behind an interface. Audit vacuum's assumptions about MVCCID density and ordering (track 2).
  - **B:** 64-bit global MVCCID or timestamp (HLC/TSO) semantics; snapshot = global timestamp.
  - **C:** self-lock resources mastered at the owning node, reachable through a DLM (S24).

### Family IV — Heap access paths and hotspots (S11–S15)

#### S11. One row read fixes many pages, and the ordered fix aborts after one retry — **Medium**

- **Where:** `heap_file.c:8329` (`int try_max = 1;` **[re-verified]**). `8389-8427`: a relocated row needs `pgbuf_ordered_fix` on the forward page, otherwise `ER_PAGE_LATCH_ABORTED`. `8430-8446`: a big row walks the overflow chain (`overflow_file.c:929`). OOS chunk reads: `oos_file.cpp:3066-3201`.
- **Mechanism:** a single logical read can touch the home page, the forward page, N overflow pages, M OOS chunk pages, and K log pages for old versions (S09). Ordered fix may release the home page to acquire a lower VPID first. If the record changes during that window twice, the read fails instead of retrying.
- **AA impact:** (a) H. Each extra page is a potential cross-node block transfer, and the release-and-reacquire pattern lengthens under remote grants. (b) and (c) none.
- **Remediation:**
  - **A:** perfmon counters for relocation hops. Opportunistically move `REC_NEWHOME` back home when space allows. Bound retries by policy instead of a hard `1`.
  - **B:** remove the separate forward hop, either with logical row ids (S04) or with a page format that allows in-place growth.

#### S12. Heap header, OOS header, file header and file tracker are write-latch hotspots — **Medium-High** (hotspot INFERRED, not benchmarked)

- **Where:**
  - `heap_fix_header_page` `heap_file.c:28484-28510`. Called by relocated/big-row deletes (`29833`, `29994`), updates (`30864`, `31108`), `heap_update_home` (`31462`, `31503`), and `heap_alloc_new_pages` (`35219`).
  - OOS insert: unconditional header write latch in `oos_find_best_page` (`oos_file.cpp:3463-3464` **[re-verified]**) before any hint check, plus a process-wide `oos_Bestspace` mutex (`oos_file.cpp:158-167`).
  - `file_alloc` write-latches the file header (`file_manager.c:5462`) under a sysop (`5488`).
  - File tracker: `file_Tracker_vfid`/`vpid` statics (`file_manager.c:474-475`), write-latched by every permanent create (`3881` → `10394`) and destroy (`4146` → `10532`).
- **Mechanism:**
  - A relocating update holds the heap header latch across `heap_insert_newhome`.
  - Every OOS insert serializes on its file's header page.
  - Every page allocation serializes on the file header.
  - Every permanent create or destroy serializes on one tracker page.
- **AA impact:** (a) H. Header pages ping-pong between nodes, the classic RAC segment-header contention (INFERRED analogy). (b) and (c) none.
- **Remediation:**
  - **A (starter):** in `oos_find_best_page`, check in-memory hints first and latch the header only when a new page is needed. Take the heap header latch only on the paths that change `last_vpid`. Use `file_alloc_multiple` (`file_manager.c:5650`) in bulk paths.
  - **B:** space headers per extent (freelist groups). Shard the tracker.
  - **C:** extents owned per node.

#### S13. Bestspace free-space hints are node-local memory keyed by VPID — **Medium**

- **Where:** `bestspace.hpp:49-61`, `245-251`, `472`, `520-607` (registry with a single `std::mutex`). The persistent map lives in the heap header and is changed only by redo-only `RVHF_BESTSPACE_MAP_*` records (`heap_file.c:206-234`), written lazily (`22679`, `23894`).
- **Mechanism:**
  1. Inserts pick target pages from in-memory shards refilled from the map.
  2. Candidates are revalidated after fix, so stale hints are safe but wasteful on one node.
  3. Hints are never told about other writers.
- **AA impact:** (a) H. Two nodes send inserts to the same pages (page ping-pong) and both write the same map/header pages. (b) and (c) none.
- **Remediation:**
  - **B:** per-node extent ownership recorded in the map.
  - **C:** a single writer per heap map, or per-node insert extents.

#### S14. Representation ids, CHN and OID-keyed caches are local, with local-only invalidation — **Medium**

- **Where:**
  - 24-bit repid in every record (`OR_MVCC_REPID_MASK`, `object_representation_constants.h:176`). Old-repr rows are transformed on read (`heap_file.c:13554`, `13696`, `2250-2280`).
  - `heap_Classrepr_cache` with pthread mutexes (`heap_file.c:415-485`).
  - Invalidation only from the local transaction (`transaction_transient.cpp:127-136` → `heap_file.c:1792`; commit-time `log_manager.c:5526-5531`).
  - CHN `inst_chn++` (`heap_file.c:16141-16144`); the replication apply path sets `old_chn + 1` (`locator_sr.c:9232-9234`).
  - Other OID-keyed caches:
    - XASL cache (`xasl_cache.h:45-50`)
    - partition cache (`partition.c:773`)
    - serial cache (`serial.c:110`)
    - per-transaction class hash (`log_tran_table.c:1975`)
    - HFID table (`heap_file.c:657`)
- **Mechanism:** schema evolution is lazy. Records keep their old repid and are converted on read, so correctness needs every node's representation cache to agree on what a repid means. CHN is a per-object counter, and clients use it to decide whether their cached copy is current.
- **AA impact:**
  - (a) H. After an ALTER on node A, node B serves stale representations or plans until something invalidates them. Two nodes can produce the same CHN N+1 with different contents, so a client accepts a stale object (INFERRED).
  - (b) M. The same repid can mean different layouts per node if DDL timing differs (INFERRED).
  - (c) L.
- **Remediation:**
  - **A (starter):** route every class-level invalidation (repr cache, XASL, filter-pred, partition, HFID) through one `schema_invalidate(class)` hook; later this is the broadcast point.
  - **B:** a global schema version stamped in records. Derive CHN from the commit version.
  - **C:** DDL through consensus plus an invalidation broadcast (track 4).

#### S15. Format ceilings constrain any redesign — **Low-Medium**

- **Where:**
  - `SPAGE_SLOT {offset:14, length:14, type:4}` (`slotted_page.h:85-91` **[re-verified]**) caps pages at 16 KiB and record types at 16.
  - Record header: one spare flag bit, 24-bit repid (`object_representation_constants.h:159-176`).
  - OOS stamp truncates the LSA offset to 16 bits (`oos_file.hpp:148-157`).
  - `HEAP_HDR_STATS_LOGGED_SIZE == 76` pinned by log format (`heap_file.c:302`).
  - Free fields usable for a format-version marker: `SPAGE_HEADER.reserved1`, `reserved_bits:31` (`slotted_page.h:74`, `81`); `FILEIO_PAGE_RESERVED.p_reserve_1/2` (`file_io.h:151-152`).
- **AA impact:** (a) M. Disaggregated stores favor larger pages and per-page metadata (version, owner, ITL), which do not fit. (b) L.
- **Remediation:**
  - **A:** reserve `reserved1` / `p_reserve_1` as an explicit page-format version now, so Phase B pages can coexist and be detected.
  - **B:** 8-byte slots, an ITL area, a page header v2.

### Family V — Page buffer assumes it is the only owner of every page (S16–S21)

All of S16–S21 affect only model (a). Under (b) and (c), each node's buffer pool is independent, because applylogdb replays logically through the client API (`log_applier.c:6056`).

#### S16. The page's only version is a single-log LSA serving five roles; no checksum and no read validation — **Critical**

- **Where:**
  - Page header `file_io.h:144-154` **[re-verified]**, torn-page check `file_io.h:208-214`.
  - `LOG_LSA` = 48-bit page + 16-bit offset, no node bits (`log_lsa.hpp:38-42`).
  - BCB `page_buffer.c:500-532`.
  - Redo skip `log_recovery.c:553` (`if (rcv_lsa <= *rcv_page_ptr)`); DWB copy choice `double_write_buffer.cpp:1403`; TDE nonce `tde.c:988-990` **[re-verified]**.
  - `fileio_set_page_checksum` is declared at `file_io.h:354` and defined nowhere **[re-verified]**. The spare header fields are asserted to be zero (`page_buffer.c:12362-12363`; `double_write_buffer.cpp:2086`, `2242`, `2622`).
  - Read path `pgbuf_claim_bcb_for_fix` `page_buffer.c:9225-9447`: only a debug identity check at `9398-9409`.
- **Mechanism:** `prv.lsa` is the only per-page version. It serves as:
  1. the WAL target (`page_buffer.c:11865`)
  2. the redo-applied test
  3. the torn-write check (header LSA must equal the tail copy)
  4. the newer-copy tie-breaker between DWB and the volume
  5. the TDE nonce

  No BCB field holds an owner node, a grant mode, a past image or an invalidation callback; the sub-analysis enumerated all of them. A read trusts whatever block it gets. There is no checksum, the torn-page check is not applied on normal reads, there is no "at least version X" parameter, and there is no hook to rebuild a page from the log.
- **AA impact:** (a) Blocker. With two nodes stamping LSAs from two logs onto the same page, all five comparisons lose meaning, and nothing can detect a stale or torn block read from shared storage. (b) and (c) none.
- **Remediation:**
  - **A (starter):** a single accessor for "page version" used by the five sites. Make `p_reserve_1` a header-v2 flag, relax the zero asserts, and implement CRC32C behind the flag (old pages remain valid). Enforce the torn-page check on read.
  - **B:** page header v2 with a 64-bit cluster-wide version, the writer node id and a checksum. Keep `lsa` only as a node-local redo pointer. Add a minimum-version argument to `pgbuf_fix`, with redo-on-read as a fallback.
  - **C:** a cluster LSN/SCN service. Recovery merges per-node logs by page version (RAC), or storage rebuilds pages from the log (Aurora).

#### S17. The buffer hash is the only page directory; no coherence state; invalidation is best-effort — **Critical**

- **Where:**
  - Pool/hash `page_buffer.c:307-312`, `564-571`, `880`.
  - Lock-free read fix `8542-8575` walks the chain with no lock in `pgbuf_search_hash_chain_no_bcb_lock` (`8616-8629` **[re-verified]**).
  - In-flight read lock `pgbuf_lock_page` `8817`: local threads only.
  - `pgbuf_invalidate` does nothing if the page is fixed by anyone else (`3461-3465`).
  - `pgbuf_invalidate_bcb` `9655-9662` **[re-verified]**.
- **Code (release build overwrites the latch of a page someone holds):**
  ```c
  else
    { /* todo: what to do? */
      assert (false);
      set_latch (&bufptr->atomic_latch, PGBUF_NO_LATCH);
      PGBUF_BCB_UNLOCK (bufptr); }
  ```
- **Mechanism:**
  1. A hash hit is trusted as the current page.
  2. The lock-free path even joins an existing reader without the BCB mutex.
  3. Nothing outside the process can tell this BCB "your copy is stale".
  4. The one invalidation primitive silently does nothing when the page is in use, and in its error branch the release build drops a held latch (a latent single-node defect too).
- **AA impact:** (a) Blocker. Cache coherence (GCS-style grants, past images, ownership transfer) has to be added to every hit path, including the lock-free fast path, which assumes the only writers are local threads. (b) and (c) none.
- **Remediation:**
  - **A (starter):**
    - Replace the `todo` branch with a wait-or-fail.
    - Make `pgbuf_invalidate` return whether it invalidated.
    - Add a coherence-state byte to the BCB (always LOCAL_X on a single node).
    - Route every hit, lock-free included, through one usability check.
  - **B:** split the directory (VPID → BCB + coherence state) from the frame pool. Revocation drains local fixers using the existing flush-wait machinery, then marks the frame stale.
  - **C:** a global cache directory. Ownership transfer either memory-to-memory or via forced write plus re-read.

#### S18. WAL, the checkpoint redo point and discard intervals are bound to one local log — **Critical**

- **Where:**
  - WAL before flush `page_buffer.c:11861-11866` → `logpb_flush_log_for_wal` (`log_page_buffer.c:4290-4305`).
  - `logpb_need_wal` compares against this node's append position (`log_page_buffer.c:12770-12781`).
  - Checkpoint `page_buffer.c:4784`, `4827-4848`, `5719-5745`.
  - New at this revision: discard intervals `page_buffer.c:756-763`, `3575-3657`, `3863-3900`, consumed by checkpoint at `log_page_buffer.c:7522`.
- **Code (`pgbuf_discard_page`):**
  ```c
  /* must never reach disk. its disk image misses the unflushed log, so record the log range for the checkpoints. */
  pgbuf_discard_interval_add (interval, &bufptr->oldest_unflush_lsa, &bufptr->iopage_buffer->iopage.prv.lsa);
  ```
- **Mechanism:**
  - WAL is enforced by comparing the page LSA with this process's flushed log position.
  - The checkpoint redo point is the minimum `oldest_unflush_lsa` over this process's BCBs, lowered further by an in-memory 256-slot table of discarded-dirty-page log ranges.
  - Recovery safety therefore assumes one log stream and one process that knows every dirty or discarded page.
- **AA impact:** (a) Blocker. A's WAL check proves nothing about B's changes on the same page, and A's checkpoint cannot see B's dirty or discarded pages, so no global redo point exists. (b) and (c) none.
- **Remediation:**
  - **A:** put WAL behind `wal_ensure_durable(page_version)`. Log discard intervals (or the resulting redo-point bound) instead of keeping them only in memory.
  - **B:** single-writer-per-page epochs, or per-page multi-log dependency tracking.
  - **C:** per-node redo threads with a merged recovery (RAC), or log-is-the-database (Aurora). Track 3 owns the log side.

#### S19. The DWB is node-local, asynchronous, and on the read path — **High**

- **Where:**
  - One global DWB per process (`double_write_buffer.cpp:307`); the file lives with the log (`boot_sr.c:5174`) and is replayed at restart (`boot_sr.c:2464`).
  - `dwb_add_page` returns before the block is written (`double_write_buffer.cpp:2788-2816`); block flush `2333-2357`.
  - The read path consults the DWB first (`page_buffer.c:9328`); "flushed" accounting `11888-11900`, `11938-11960`.
- **Mechanism:**
  1. A page counts as flushed once it is copied into a DWB slot. The BCB becomes clean and evictable before the home location is written.
  2. Local readers find the newer image through the DWB hash, but nothing else can.
  3. Single-node defect at the same site: the `dwb_read_page` error branch returns `NULL` while holding the BCB mutex and the VPID page lock (`9328-9333`), unlike the `fileio_read` error branch (`9338-9350`) **[re-verified]**.
- **AA impact:** (a) H. There is a window where shared storage holds an old image and only this process knows a newer one exists. Ownership transfer must force the page past the DWB, and peers cannot replay another node's DWB. (b) and (c) none.
- **Remediation:**
  - **A (starter):** fix the error-path leak. Add `dwb_force_page_durable(vpid)`.
  - **B:** atomic page writes or full-page-image-after-checkpoint logging, so the DWB is no longer needed for correctness.
  - **C:** no page writes from compute nodes (Aurora/PolarDB).

#### S20. Latch deadlocks are avoided by local ordering and broken by a 300 s timeout — **High** (for (a))

- **Where:**
  - Latch modes `page_buffer.h:191-198`; waiters queued on thread entries (`page_buffer.c:510`, `7845`).
  - Timeout default 300 s (`page_buffer.c:109`), applied at `8118`. Rollback/postpone waiters wait forever (`8162-8165`); timed-out threads are "deadlock victims" (`8168`).
  - Ordered fix: comparator `13290-13340`, watcher groups and ranks `page_buffer.h:97-109`, `229-236`.
- **Mechanism:** there is no latch deadlock detector. Heap paths avoid cycles with a fixed order (header group → rank → volid → pageid); B-tree relies on hand-written top-down ordering (INFERRED from the e6ed61e analysis). Any cycle that escapes the ordering stalls until the 300 s timeout, or forever for rollback threads.
- **AA impact:** (a) H. A global page grant adds a second wait layer. A cycle between a local latch and a remote grant is invisible to both layers. (b) and (c) L.
- **Remediation:**
  - **A:** holder diagnostics and per-call-site timeouts; make infinite rollback waits observable.
  - **B:** never wait on a remote grant while holding latches; acquire global grants before latches, in the same order.
  - **C:** a global wait-for graph across latch and grant layers (ties to S24).

#### S21. Page reuse and page removal are decided from local state — **High** (for (a))

- **Where:**
  - Prevent-dealloc counter in the BCB (`page_buffer.c:278-279`, `522`), `pgbuf_has_prevent_dealloc` `15905`.
  - Consumers: vacuum page removal (`vacuum.c:1980-1981` **[re-verified]**, `2002`), `btree.c:42836`, `file_manager.c:1010`.
  - Page dealloc is postponed to commit: `file_dealloc` appends `RVFL_DEALLOC` (`file_manager.c:6323-6365`); `pgbuf_dealloc_page` marks the local copy `PAGE_UNKNOWN` (`page_buffer.c:16502`).
  - OOS/heap hint caches must be dropped before sectors and VFIDs go to a new file (`file_manager.c:4340-4345`, CBRD-28578).
- **Code (vacuum.c:1980-1981):**
  ```c
  if (pgbuf_has_prevent_dealloc (helper.home_page) == false
      && heap_remove_page_on_vacuum (thread_p, &helper.home_page, &helper.hfid))
  ```
- **Mechanism:**
  - Whether vacuum may remove an empty heap page while a scanner is about to step onto it is decided by a 16-bit counter in the local BCB, and pgbuf P1 shows that counter is fragile even locally.
  - Whether a page or VFID can be reused by another file depends on dropping local hint caches first. CBRD-28578 was exactly such a stale-hint bug.
- **AA impact:** (a) H. A scanner or hint holder on another node is invisible, so pages can be removed under remote scans, and a VFID can be reused while remote hints still point at it. (b) and (c) none.
- **Remediation:**
  - **A (starter):** fix P1. Make scanners re-validate page type and version after re-fix, so the counter becomes an optimization. Add one "file destroyed" hook that every VFID/VPID-keyed cache registers with.
  - **B:** replace the counter with an existence lock in the lock manager. Add a file generation number in the file header's reserved fields (`file_manager.h:143-146`).
  - **C:** release sectors only after all nodes acknowledge dropping buffers and hints for that file.

### Family VI — Space and lock authority are single-process (S22–S25)

#### S22. The free-sector authority is an unlogged in-memory cache in front of the logged bitmap — **Critical for (a)**

- **Where:**
  - `DISK_CACHE` and `static DISK_CACHE *disk_Cache` (`disk_manager.c:159-214`).
  - `disk_reserve_sectors` `4415`: takes `CSECT_DISK_CHECK` as reader, decrements `nsect_free` first (`4829`), then scans the STAB bitmap (`4185-4282`, `disk_stab_unit_reserve` `3627-3727`).
  - Commit-postponed unreserve `RVDK_UNRESERVE_SECTORS` (`5025`); its recovery handlers update only the cache (`4045-4047`, `4163-4166`).
  - The cache is rebuilt only at boot (`disk_cache_load_all_volumes` `2785`) or by `disk_check` (`6672-6686`).
- **Code (`disk_manager.c:4264-4275`, re-verified):**
  ```c
  /* our logic must be flawed... the sectors are reserved ahead so we should have found enough free sectors */
  assert_release (false);
  error_code = ER_FAILED;
  ...
  /* we don't really need to set the page dirty or log the hint change. */
  ```
- **Mechanism:**
  1. The authority on "how many sectors are free" is a process-global cache under a pthread mutex.
  2. The bitmap is consulted afterwards, and any disagreement is treated as an impossible logic error.
  3. The free-count truth is split between the logged bitmap pages and the unlogged cache, and there is no runtime reconciliation.
- **AA impact:** (a) Blocker. Two nodes with independent caches both over-promise free space. With two writable images of one bitmap page, one sector can be given to two files (INFERRED). A failed node's postponed unreserves must be applied to a cluster-wide view during instance recovery. (b) and (c) none.
- **Remediation:**
  - **A (starter):** on a short scan, repair the cache from the bitmap and retry, reusing `disk_check` logic, instead of `assert_release`. Use one "space delta" function for both runtime and recovery paths, with a generation counter so drift is detectable.
  - **B:** keep logged free counts in bitmap pages so any node can rebuild them; record extent ownership (node, epoch) in the volume header's reserved fields (`disk_manager.c:100-102`).
  - **C:** a global space authority that leases sector extents to nodes.

#### S23. Volume extension, volume ids, temp volumes and the mount fence assume one instance — **High** (for (a))

- **Where:**
  - `disk_extend` `disk_manager.c:1677`, comment "only one expand running" `1727` **[re-verified]**; `disk_lock_extend` = `pthread_mutex_lock (&disk_Cache->mutex_extend)` `2862-2866` **[re-verified]**.
  - A new permanent volid = `boot_Db_parm->last_volid + 1` (`boot_sr.c:6288` **[re-verified]**).
  - Temp volids count down from `LOG_MAX_DBVOLID` in the same 16-bit space (`disk_manager.c:4777-4781`; `boot_sr.c:6290`).
  - Temp space unlogged and node-private (`file_Tempcache` `file_manager.c:443-468`).
  - Mount fence = whole-file `fcntl` write lock plus a host/pid lock file (`file_io.c:180-183`, `978-989` **[re-verified]**).
  - Side note: one `mutex_extend` serves both permanent and temporary extension, despite the comment that one of each may run.
- **Mechanism:**
  - Extension is serialized by an in-process mutex, and volume identity comes from a counter in this instance's boot parameters.
  - The volume-file lock is the only thing stopping a second server from opening the same files. This is a deliberate single-writer fence.
  - Temp and permanent pages share one VPID space with no node component.
- **AA impact:** (a) Blocker. Two nodes would pick the same next volid and file name and corrupt the volume chain and `boot_Db_parm`. Two nodes' temp pages would alias the same `(volid, pageid)`, and the fcntl fence must be replaced by membership epochs. (b) and (c) none.
- **Remediation:**
  - **A:** split `mutex_extend` to match its comment. Make the mount fence pluggable. Reserve a volid range for node-private temp.
  - **B:** volume ids allocated from a cluster registry, or node-prefixed ranges; temp pages in a separate address space.
  - **C:** cluster-serialized extension broadcast to every node's `disk_Cache` and page buffer; writes fenced by membership epoch.

#### S24. The lock table and deadlock detector live in one process; lock names are physical OIDs — **Critical for (a)**

- **Where:**
  - `lk_Gl` (`lock_manager.c:641`) is a lock-free hashmap of `LK_RES` with a per-resource pthread mutex. It depends on `lf_tran` entries in one address space (`1653`).
  - Waiter entries store `THREAD_ENTRY *thrd_entry` (`lock_manager.h:115-117` **[re-verified]**).
  - `LK_RES_KEY` = OID pair or MVCCID, with a 16-byte static assert (`lock_manager.h:186-209` **[re-verified]**).
  - `lock_get_hash_value` assumes OIDs cluster by page (`lock_manager.c:1319-1340` **[re-verified]**). B-tree "last key" pseudo-locks are named by the root page address (`1325-1328`).
  - Class intention locks `7601-7608`; escalation `4080`.
  - Deadlock daemon every 100 ms (`7367-7376`). `lock_detect_local_deadlock` (`11053` **[re-verified]**) takes `DL_detection_mutex` (`11098`) and builds the wait-for graph from the local hash only (`11101`, `11167-11192`). Victim policy `6328-6331`.
  - Locks are not logged, except the `LK_ACQ_LOCK` array in a 2PC prepare record (`log_2pc.c:1885`, reacquired `1978`).
- **Mechanism:**
  - Logical consistency (row/class locks), uniqueness waits (S10) and deadlock resolution are all resolved in one process's memory.
  - Waiters are woken through raw thread pointers.
  - Resource names are physical addresses whose hash assumes heap locality.
- **AA impact:**
  - (a) Blocker. A DLM is needed: resource mastering, remote grant/convert/wait, remastering on membership change, and global deadlock detection. Physical OIDs are usable as global names on shared storage only if slots are not reused while a lock or snapshot can still reference them (S04, S06). Cross-node cycles would otherwise end only by lock timeout, which is infinite by default (INFERRED).
  - (b) H. Row locks don't cross nodes. Conflicts must be detected by key at commit (certification) or prevented by key sharding.
  - (c) M. Two writable masters would never see each other's locks.
- **Remediation:**
  - **A:** a lock-provider interface in front of `lk_Gl`. Replace `thrd_entry` waiter identity with a `(node, tran_index, token)` handle. Add a `LOCK_RESOURCE_ROW_KEY` type inside the existing 16-byte union (no size change). Use a finite timeout by default in AA builds.
  - **B:** two-level locking, where the local table caches global grants at class or extent granularity. Export wait-for edges with HLC timestamps.
  - **C:** a full DLM plus a global deadlock detector (coordinator or edge-chasing).

#### S25. The TDE page nonce is the page LSA (CTR mode), so nonce uniqueness depends on single-log LSAs — **Medium** (High in AA)

- **Where:** `tde.c:988-990` **[re-verified]** (`memcpy (nonce, &iopage_plain->prv.lsa, ...)`, comment "permanent file: page lsa as nonce"). AES/ARIA-256 CTR at `tde.c:1155-1158`. Header field `tde_nonce` "lsa for perm pages" at `file_io.h:153` **[re-verified]**. DWB encrypt/decrypt at `double_write_buffer.cpp:1413-1418`.
- **Mechanism:**
  - All permanent pages share one data key, and the nonce is just the 8-byte LSA; the page id is not mixed in.
  - Two different plaintexts encrypted under the same LSA reuse the CTR keystream. That happens if:
    - several pages carry the same LSA;
    - a page is re-flushed with new content but an unchanged LSA (no-logging flush paths, `log_skip_logging_set_lsa`).

    How often this happens on one node is INFERRED, not measured.
  - With per-node LSA spaces under (a), collisions are guaranteed.
- **AA impact:** (a) H. (b) L, because each node encrypts its own pages. (c) none.
- **Remediation:**
  - **A (starter):** derive the nonce from `(volid, pageid, LSA, counter)` and store it in the existing `tde_nonce` field. Decrypt prefers the stored value, so old pages remain readable.
  - **B:** a key per file or tablespace.
  - **C:** include the cluster-wide version in the nonce.

---

## 4. Cross-track dependencies

| This track | Depends on / must change together with | Why |
|---|---|---|
| S09 (prev_version_lsa into local log) | **Track 3 (logging)**: log page buffer, log archive retention, physiological record format; **Track 2 (vacuum)**: version reachability and log retention for snapshots | Logging the stamp (Phase A) adds a recovery index. Moving versions into pages (Phase B) changes what vacuum reclaims and what the log must retain. |
| S10 (local MVCCID), S24 self-lock | **Track 2 (vacuum)**: oldest-visible MVCCID, vacuum data/blocks ordered by MVCCID; **Track 4**: global id/timestamp choice | A global MVCCID/HLC changes vacuum's horizon and its block ordering assumptions. Do not change the allocator without vacuum's sign-off. |
| S01–S03 (slot-undo family) | **Track 2 (vacuum)**: `vacuum_heap_record`, relocation vacuum sysop, OOS reclaim (ADR-0008); **Track 3**: sysop/postpone semantics, 2PC `RVSP_2PC_SAVED_SPACES` | Saved space, recovery insert and vacuum's latch invariant are one protocol. The TLA+ models `cubrid-verify-heap-slot-undo` and `cubrid-verify-vacuum-slot-undo` cover it and must be updated with any change. |
| S04–S07 (OID identity) | **Track 4 (aa-context)**: OID exposure to clients, catalog/schema identity, serial; **Track 2**: vacuum addresses B-tree entries by (key, OID); **Track 3**: log records carry VPID+slot (`LOG_DATA_ADDR`) | A logical row id changes heap, B-tree, vacuum, log addressing, lock names and the client protocol at once. This is the single largest Phase B item. |
| S08 (HA row images) | **Track 3**: `RVREPL_*` records, applylogdb, CDC | The class UUID and logical row image are produced in storage but consumed by replication. |
| S16–S19 (page version/WAL/DWB) | **Track 3**: LSA format (`log_lsa.hpp`), WAL flush API, checkpoint, DWB recovery ordering | A page version separate from the LSA, and WAL behind an interface, must be designed with the log owner. |
| S22, S23 (space authority) | **Track 3**: sysop/postpone for `RVDK_UNRESERVE_SECTORS`, `RVFL_DEALLOC`; instance recovery of a failed node | Space deltas must be replayed into a cluster-wide view. |
| S14 (schema caches) | **Track 4**: DDL replication, schema manager, broker/CAS caches | One invalidation hook is the prerequisite for any DDL broadcast. |

Ordering:
1. Land the Phase A hygiene first (S02, S17 `todo`, S19 leak, S21 P1, S22 self-repair). These are single-node correctness fixes that every AA model benefits from.
2. Then put the "seams" in: version accessor, WAL interface, lock-provider interface, invalidation hook.
3. Phase B format work (page header v2, logical row id, in-page versions) must follow the seams, not precede them.

---

## 5. Recommended Phase A starter projects and Phase B items

### Phase A — small, landable, compatibility-preserving (ordered by value ÷ risk)

| # | Project | Findings | Change | Compatibility | Size |
|---|---|---|---|---|---|
| A1 | Release-mode guard in `spage_insert_for_recovery` | S02 | Check `offset_to_record == SPAGE_EMPTY_OFFSET` before modifying the page; set an error or fatal-with-diagnostics plus a perfmon counter instead of silent overwrite | No format change | XS |
| A2 | Fix `pgbuf_invalidate_bcb` "todo" branch and the `dwb_read_page` error-path leak | S17, S19 | Wait-or-fail instead of overwriting a held latch; release BCB mutex + VPID lock on DWB read error | None | XS |
| A3 | Fix pgbuf P1 (lock-free path vs. prevent-dealloc) and make vacuum page removal re-validate | S21 | Register/unregister symmetry; scanners re-check page type/version after re-fix | None | S |
| A4 | `disk_reserve_sectors` self-repair + split `mutex_extend` | S22, S23 | Replace `assert_release(false)` with cache repair from bitmap and retry; separate perm/temp extend mutexes | None | S |
| A5 | OOS header latch only when needed; heap header latch narrowing | S12 | Hints before header latch in `oos_find_best_page` | None | S |
| A6 | TDE nonce from `(volid, pageid, LSA, counter)` stored in `tde_nonce` | S25 | Encrypt uses new nonce; decrypt prefers stored value | Old pages readable; downgrade needs care | S |
| A7 | Page-format version markers | S15, S16 | Define `SPAGE_HEADER.reserved1` and `FILEIO_PAGE_RESERVED.p_reserve_1` as format version, relax zero asserts; optional CRC32C behind the flag | Additive; old pages = v1 | M |
| A8 | Log the `prev_version_lsa` stamp | S09 | Redo-only record (or field in the update record) so redo reproduces the primary's page; removes the need for `log_recovery_2pc_restore_prev_versions` | New recovery index appended; old logs readable (confirm with track 3) | M |
| A9 | One schema/file invalidation hook | S14, S21 | `schema_invalidate(class)` and `file_destroyed(vfid)` that all class-, VFID- and VPID-keyed caches register with | None | M |
| A10 | Seams: page-version accessor, `wal_ensure_durable()`, lock-provider interface, waiter token | S16, S18, S24 | Pure refactors behind existing behavior | None | M–L |
| A11 | OID bit-budget static asserts, `oid_to_vpid()` accessor, on-disk OID inventory doc | S04, S07 | Assert `slotid < 0x1000` assumptions; inventory of every persisted OID | None | S |
| A12 | Class UUID (additive catalog column) carried in replication/CDC records | S07, S08 | Additive field; CDC exposes both class OID and UUID | Protocol-additive; needs CDC API versioning | M |

Suggested first wave: **A1, A2, A4, A11**. Each is a few dozen lines, removes a silent-corruption or assert-only failure mode, and ships on develop.

### Phase B — major-version breaking redesign

1. **Logical row identity** (S04–S07): an 8-byte logical row id plus a row-id → location map (or PK-clustered heap with PK-carrying secondaries); B-tree flags out of OID bits; logical object id in `DB_TYPE_OBJECT`; 16-byte client handle after a protocol bump.
2. **Versions in pages, not the log** (S09): an undo/version segment reachable through the page buffer; MVCC header without `prev_version_lsa` into WAL.
3. **Slot-independent undo / on-page reservations** (S01–S03): an ITL-style per-slot reservation or logical undo; vacuum slot free as a never-undone postponed action.
4. **Page header v2** (S15, S16, S25): 64-bit cluster version, writer node id, checksum, format version; 8-byte slots allowing pages larger than 16 KiB.
5. **Global MVCCID / timestamp semantics** (S10), co-designed with track 2.
6. **Space ownership** (S12, S13, S22, S23): per-node extents recorded on disk, a cluster volume-id registry, a separate temp address space, a sharded file tracker.
7. **Logical replication row images** (S08) with stable table ids.

### Storage-track view on the AA model choice (input to the Space Lead; not a final decision)

- **(a) Shared/disaggregated storage** hits 9 blockers (S01, S09, S10, S16, S17, S18, S22, S23, S24), plus the high-cost S19–S21. The page buffer, space manager, lock manager and MVCC/version layout would all need new cluster-coherent authorities (cache directory, space authority, DLM, global SCN). That amounts to a re-architecture, and it cannot be landed incrementally behind today's interfaces.
- **(b) Shared-nothing multi-master** leaves the single-node storage engine largely intact. Its storage-side blockers are about *identity at the boundaries*: OID → logical/PK keys in replication, client handles and object columns (S04–S08), and cross-node uniqueness (S10, S24 → certification). Existing PK-keyed HA replication (S08) is the natural seed.
- **(c) Extending HA** is barely affected by storage defects. Its ceiling is in log shipping, apply and conflict handling (track 3).
- From storage evidence alone, the cheapest credible path is: Phase A hygiene and seams → Phase B logical identity and logical row images → (b) built on an evolved (c) pipeline. (a) is justified only if a full storage rewrite is in scope anyway.

---

## 6. Open questions

1. **S02 reachability today:** is there any current single-node path (vacuum + undo, 2PC restart, OOS reclaim) where `spage_insert_for_recovery` meets an occupied slot? The TLA+ models say no for the modeled paths. An A1 counter in QA runs would answer it empirically.
2. **S09 compatibility:** does appending a redo-only record for the `prev_version_lsa` stamp break log readers (CDC, flashback, applylogdb), which may reject unknown record types? (Track 3.)
3. **S25 frequency:** how often do two different plaintexts of permanent pages get encrypted under the same LSA on one node? It needs instrumentation (count `log_skip_logging_set_lsa` and no-logging flush paths with TDE on).
4. **S12/S13 hotspots:** are the heap/OOS header latches measurable bottlenecks on one node? (Benchmark with perfmon latch-wait counters before prioritizing A5.)
5. **S06 slot reuse vs. client handles:** with `create_table_reuseoid = true` by default, is there a documented guarantee about how long a driver-held OID stays valid? If not, Phase A should document "session-scoped only".
6. **S24 default lock timeout:** confirm the default `lock_timeout` value and whether cross-node (2PC/XA) waits are bounded today.
7. **S16 checksum:** `fileio_set_page_checksum` is declared but has no definition. Was page checksumming removed on purpose (performance), or never finished? History check needed before reviving it in A7.
8. **Model choice input:** do the target workloads need single-row strong consistency across writers (favoring (a) or (b) with certification), or is per-partition ownership acceptable (favoring (b) with sharded ownership, where most storage blockers vanish)? This is for track 4 and the Space Lead.
