# Code review: PR #8845 at `495191f6e1` (CBRD-27924)

**Goal.** Self-review gate (`cubrid-pr-flow`, attempt 1 for this head) of [CUBRID/cubrid#8845](https://github.com/CUBRID/cubrid/pull/8845), "Apply OOS placement to rows that compactdb -S rewrites". This head adds commit `2e55885ff7`, which answers the human review by H2SU and hornetmj at `2ce36e1707`.

**Most consequential result.** The fixes for the human review work: references to deleted objects inside SET/MULTISET/SEQUENCE are nulled, pass 2 is skipped after a rejected row, unchanged rows are not rewritten, and failures are logged with their reason. One gap remains, and it breaks the invariant the pass-2 skip protects. After a rejected row, **pass 3 still destroys the heap files of dropped `DONT_REUSE_OID` classes**. The rejected row's reference then points at a row of an unrelated new table (**F1, P2**). Base rewrote that row as REC_BIGONE and nulled the reference, so the PR introduces this behavior. The coordinator reproduced it at the head and at base.

| | |
|---|---|
| Verdict | `changes-required` |
| Confirmed findings | P0 0, P1 0, **P2 1**, P3 0 |
| Follow-up review required | No further investigation is open. The fix for F1 needs the normal delta review on the new head. |
| Repository / PR | `CUBRID/cubrid` #8845, base `develop`, author vimkim |
| Comparison | `git diff 7249e2e4b4f41bb097d56529e5eadab95ef66cdd 495191f6e1634496f2b01f7323f01decf0dcac10` |
| Base = merge base | `7249e2e4b4f41bb097d56529e5eadab95ef66cdd` |
| Head | `495191f6e1634496f2b01f7323f01decf0dcac10` |
| Patch sha256 | `6a57f75dbf9eb5dd5fdc024220323f1a518f2d77fb48e42ba8c0bd505a34f759` |
| Snapshot | 2026-12-02 19:02 KST; base and head rechecked unchanged before publication |
| Changed paths | `src/base/xserver_interface.h`, `src/communication/network_interface_cl.{c,h}`, `src/executables/compactdb.c`, `src/storage/compactdb_sr.c`, `src/storage/heap_file.c` |

## Confirmed findings

### F1 [P2]: after a rejected row, pass 3 reclaims dropped-class heap files, so the rejected row's reference is repointed to an unrelated row

- **Location.** [`compactdb.c:267`](https://github.com/CUBRID/cubrid/blob/495191f6e1634496f2b01f7323f01decf0dcac10/src/executables/compactdb.c#L250-L267): `goto phase3`, then [`compactdb.c:322`](https://github.com/CUBRID/cubrid/blob/495191f6e1634496f2b01f7323f01decf0dcac10/src/executables/compactdb.c#L319-L328) `file_tracker_reclaim_marked_deleted (thread_p)`.
- **What happens.**
  - When pass 1 leaves a row unrewritten, the new branch skips pass 2 (`heap_reclaim_addresses`), as the code comment explains: "Pass 2 would make the address of that object reusable, so that the reference would point to the next object stored there."
  - Phase 3 still runs, and its `file_tracker_reclaim_marked_deleted` destroys the heap files of dropped `DONT_REUSE_OID` classes. Those files stay marked deleted until compactdb reclaims them.
  - A later `CREATE TABLE` and inserts reuse those pages. The reference that the rejected row keeps then names a row of the new table.
  - The utility prints `Reclaiming of OIDs and pages skipped.` but pages are still reclaimed.
- **Preconditions.**
  - A full-database `compactdb -S`; with a class list, phase 3 is skipped.
  - A `DONT_REUSE_OID` class was dropped.
  - A row still references one of its instances and is not rewritten. This PR adds a deterministic cause for that: a row that would need REC_BIGONE, for example STORAGE FORCE_INLINE columns grown by `ALTER ... ADD COLUMN ... DEFAULT`.
  - Later DDL and inserts reuse the freed pages.
- **Violated invariant.** A reference that pass 1 could not set to NULL must never come to name a newly stored object. The PR's own comment at `compactdb.c:257-261` states this invariant for pass 2.
- **Change attribution.**
  - At base, the same fixture rewrites the row as REC_BIGONE and nulls the reference (`compactdb` rc=0, two `Updating object.` lines).
  - At the head, the row is rejected (rc=1), and pass 3 destroys the dropped class's file.
  - Before this PR, other failure kinds (`desc_disk_to_obj` or `process_value` errors) also left references while pass 2 and pass 3 ran; that part is pre-existing. The rejected-row case is new.
- **Reproduction (coordinator replay, debug builds of the head and base).** Script [`evidence/replay-c1.sh`](evidence/replay-c1.sh) `<db> bigone`, adapted from reviewer R2's `probe-dropclass.sh`. Raw output: [head](evidence/replay-c1-bigone.txt), [head without a rejected row](evidence/replay-c1-plain.txt), [base](evidence/replay-c1-base-bigone.txt).

  ```sql
  create table p (id int) dont_reuse_oid; insert into p values (1),(2),(3);
  create table b (k int, o object, s set(object),
                  v1 bit varying storage force_inline, v2 bit varying storage force_inline) dont_reuse_oid;
  insert into b (k,o,s,v1,v2) select 1, p, set{p}, cast(repeat('AA',7000) as bit varying), cast(repeat('BB',7000) as bit varying) from p where id=2;
  insert into b (k,o,s,v1,v2) select 2, p, set{p}, cast('AA' as bit varying), cast('BB' as bit varying) from p where id=3;
  alter table b add column pad bit varying storage force_inline default cast(repeat('CC', 5000) as bit varying);
  drop table p;
  -- cubrid compactdb -S -v <db>
  create table z (id int, pad varchar(100)) dont_reuse_oid;
  insert into z select rownum, 'zzz' from db_class a, db_class b limit 3000;
  select k, o from b order by k;
  select b.k, z.id zid, z.pad from b, z where b.o = z;
  ```

  | Build | compactdb | Heap files before → after | `b.o` after `z` is created | `b.o = z` join |
  |---|---|---|---|---|
  | Head `495191f6e1` | rc=1: `Couldn't update object` / `oid: 0\|4737\|1,` / `Reclaiming of OIDs and pages skipped.` / `Pass 3` | 35 → 34 | k=1 **`dba.z`**, k=2 NULL; set element k=1 **`dba.z`** | **k=1, zid=2, 'zzz'** |
  | Head, no rejected row (`plain`) | rc=0, pass 2 ran | 35 → 34 | NULL, NULL | no rows |
  | Base `7249e2e4b4` | rc=0, `Updating object.` ×2 | 35 → 34 | NULL, NULL | no rows |
  | Head, R2 causal control: gdb makes `file_tracker_reclaim_marked_deleted` return without reclaiming | rc=1 | 35 → 35 | NULL, NULL | no rows |

  `checkdb -S` exits 0 in every case. It does not validate references, so the wrong reference goes unnoticed.
- **Impact.** A silently wrong object reference (data integrity), reachable with the preconditions above.
- **Fix direction.** When `failed_objects != 0`, also skip `file_tracker_reclaim_marked_deleted`, by guarding that call or by going to `clean` for the failing case. `catalog_reclaim_space` touches only catalog pages and can stay. Add the dropped-class case to TC `cbrd_27924`.

## Verification of the human-review items at this head

| Item (H2SU at `2ce36e1707`) | Result at `495191f6e1` | Evidence |
|---|---|---|
| 1. Deleted references in SET/MULTISET/SEQUENCE not nulled | **Fixed.** The SA stub `boot_compact_rewrite_instance` calls `enter_server`, so the server reads collection elements as `DB_TYPE_OID`. | Coordinator: three rows with plain/S/M/Q references to deleted p#2 were all rewritten, and after inserting p 4–6 no element names a new row. R1 P1: 8 rows including duplicates in one MULTISET/SEQUENCE; slot 2 was reused and nothing points to it. R1 P3: 300 rows, wrong=0. Coordinator: a 1500-element SEQUENCE stored in OOS gave 15 NULLs, 0 wrong, and the OOS record count stayed at 2 (old chain reclaimed). |
| 2. Pass 2 runs after a REC_BIGONE rejection | **Fixed for pass 2.** Pass 3 still leaves a gap (F1). | Coordinator and R2: rc=1, `Reclaiming of OIDs and pages skipped.`, and the reference does not name new rows. R2 control: gdb sets `failed_objects=0` and the top-level and S/M/Q references are repointed to p#4, which shows the skip is the safety fact. |
| 3. Unchanged rows rewritten, OOS file growth | **Fixed.** `compact_rewrite_needed` and a per-row `updated_flag = 0`. | R1 P5: 20 OOS rows in the current representation, two runs, 0 updates, OOS pages 21 → 21. R2: 40 rows, 0 updates, 21 → 21. Old-representation rows grow 21 → 41 pages, the same as a plain `UPDATE` (live records stay at 40). |
| 4. Failure output and utility log | **Fixed.** The OID goes through `COMPACTDB_MSG_OID`, and `util_log_write_errstr` runs before `er_clear`. | `cubrid_utility.log`: `FAILURE: 0\|4737\|1: The record cannot be stored because its size (18072 bytes) exceeds the maximum record size (16236 bytes) after moving …` |

## Safety facts and effects outside the diff

| Effect | Safety fact | Owner | Evidence (level) |
|---|---|---|---|
| The client and the server agree on whether a row needs a rewrite | Both read references as `DB_TYPE_OID`: the client because `desc_disk_to_obj` sets `pr_Inhibit_oid_promotion`, the server because `enter_server` sets `db_on_server`. Both use the same `heap_get_visible_version` probe and the same repr-id rule. | R1 | P1/P2/P3 runs (5) |
| Error state across `enter_server`/`exit_server` | `er_restore_last_error` keeps a newly set error (`error_manager.c:2305-2370`); a failed row's reason reaches the client and log; no stale error affects the next row | R1, R2 | P2 run: rows after the failure were still rewritten (5) |
| Per-row sysop abort and attach, postpone OOS reclaim | `compact_force_row` body is the same as at `24d9de4fde`, where fault injection was tested; at this head R2 crashed at attach and inside commit postpone (log flushed and not flushed) | R2 | Restart gave the baseline or completed postpones, live OOS records 40, checkdb 0 (5) |
| `heap_may_write_bigone` debug asserts | User-class rows reach the heap only through `heap_attrinfo_transform_to_disk_internal` (rejects REC_BIGONE) or `locator_finalize_oos_record` (prepares OOS); system and NULL-class writers are exempt | R2 | Source of all callers, plus debug runs with no assert (2–4) |
| HA | `log_does_allow_replication ()` returns false under `SA_MODE` (`log_comm.c:272-276`); every replication site on this path is gated by it | R2 | Source (3), so not applicable |
| Concurrency | `compactdb -S` is a standalone process; vacuum runs inline at shutdown | R2 | Source (2) |
| CS and server builds | The stub and declarations are only under `SA_MODE`; the static helpers are inside the SA block | R1 | Debug SA, CS and server objects built at the head (4) |

## Coverage and verification

See [coverage.md](coverage.md). Every changed path has an owner and a terminal result.

**Shared challenge question (R1 opus, R2 sonnet, answered independently).** Can a reference to a deleted object survive pass 1 while a reclaim step makes its address reusable?
- **Pass 2:** both answered no, with execution evidence.
- **Other reclaim steps:**
  - R2 found F1 (pass 3).
  - Both found the pre-existing class-list exposure.
  - R1 found the pre-existing shared-attribute exposure (PE1).

**Checks run** (debug builds; head = author worktree `build_preset_debug_gcc` at `495191f6e1`, installed privately; base = scratch worktree at `7249e2e4b4`, preset `debug_gcc_nounit`, `cubrid_rel` `11.5.0.3186-7249e2e`):

| Check | Result |
|---|---|
| `cubrid-static-check 7249e2e4b4 495191f6e1` | No new cppcheck, clang-tidy or duplicated-code findings. Complexity grows only a little. |
| H2SU #1 replay (coordinator) | pass |
| H2SU #2 replay with random BIT VARYING (coordinator) | pass for pass 2 |
| OOS-stored SEQUENCE of 1500 references (coordinator) | pass |
| F1 at head, head control, base (coordinator) | Fails at head; head control and base are clean |
| R1 probes P1–P5 | pass, except P4 = PE1 (pre-existing) |
| R2 probes: h2su2 and its control, plain collections, dropped class ×3, class list, OOS growth ×4, crash ×3, catalog assertion | Described above |
| PE1 at head and base (coordinator) | Same result on both (`so_id=4`), so pre-existing |
| R2-C2 catalog assertion at head and base (coordinator) | Same assertion on both, so pre-existing |

**Not covered:**
- No release build was compiled or run. The asserts compile out in release.
- SA exclusivity against a running server was not executed.
- Nested collections were checked from source only.
- The per-row cost of `enter_server` was not measured.

## Unverified risks and dropped candidates

- **Unverified, low.** The hidden server parameter `oos_trigger_threshold` set near `IO_MAX_PAGE_SIZE` could let a 16237–16344 B client record skip OOS preparation. That record would reach REC_BIGONE (a debug assert, or BIGONE in release). Source only (R2). It matters only if the parameter is supported.
- **Rejected.**
  - The client `OID_SET_NULL (WS_OID (mop))` cannot reach a MOP in compactdb, because the client gets `DB_TYPE_OID` (R1).
  - OOS stub reuse cannot skip a nulled collection: it needs `HEAP_UNINIT_ATTRVALUE` and an MVCC update (R1).
  - `goto phase3` does not skip the pass-1 commit (R2).
  - Old OOS chains do not leak (R2).
- **Dropped candidate counts.** R1: 0 introduced, 3 pre-existing. R2: 1 accepted (F1); R2-C2 reclassified as pre-existing after the base replay.

## Pre-existing defects (not attributed to this PR; separate tickets)

| ID | Defect | Evidence |
|---|---|---|
| PE1 | `compactdb -S` never processes shared or class attribute values, which are stored in the class object, so a SHARED reference to a deleted object is repointed after pass 2 | `create class sh (id int, so ps shared null)`, delete the referenced ps row, compactdb, insert ps 4–7, then `so.id = 4`, at both base and head (coordinator; [script](evidence/replay-pe1.sh), [base](evidence/replay-pe1-base.txt), [head](evidence/replay-pe1-head.txt)) |
| PE2 | A class-list run (`compactdb -S db dba.p`) reclaims the referenced class's slots without processing the referencing classes | R2 `probe-subset.sh` at the head; the loops are unchanged from base |
| PE3 | `compactdb -S` asserts in `catcls_get_or_value_from_buffer` (`catalog_class.c:3375`) at the pass-1 commit after `DROP TABLE` of a class that is a column domain of a table with a `bit varying` column | rc=254 with the same assertion at base and head (coordinator) |
| PE4 | Some failure paths are silent: `process_class` returns early on `ws_find`/`locator_flush_all_instances` failure without counting a failure; a `desc_disk_to_obj` error is not cleared and fails later rows | Source (R1, R2) |

## Minor notes (non-blocking)

- A row that needs a rewrite re-inserts its unchanged OOS columns as new chains (OOS pages 21 → 41 for 40 rows). A plain `UPDATE` behaves the same; reusing the stub is an optional improvement.
- Carried over: one scan cache, attrinfo and sysop per row (model only, not measured).

## Budget accounting

- **Mode.** Bounded, no explicit user limit, no hard cap enforced.
- **Envelope.** Two reviewers and the coordinator.
- **R1 (opus).** About 15 minutes wall time, 76 tool uses, within its 40-minute target.
- **R2 (sonnet).** About 34 minutes wall time, 111 tool uses. It reports running past its 30-minute checkpoint to finish the F1 controls. Token telemetry per agent was not available.
- **Coordinator.** Replays, a base build in a scratch worktree (one failed attempt before setting JDK 8), adjudication and publication. Usage was not measured.
- **Retries and agents.** No reviewer was retried or added.

## Artifacts

Run directory (local): `~/.local/state/cubrid-code-review/runs/pr-8845-495191f6e1/`. It holds `manifest.md`, `coverage.md`, `reviewer-systems/report.md`, `reviewer-recovery/report.md`, and the probe scripts and raw output under `coordinator/` and `reviewer-*/evidence/`.
