# Code review: PR #8845 at `57c6925c23` (CBRD-27924)

**Goal.** Self-review gate (`cubrid-pr-flow`, attempt 1 for this head) of [CUBRID/cubrid#8845](https://github.com/CUBRID/cubrid/pull/8845), "Apply OOS placement to rows that compactdb -S rewrites". This head adds commit `8e14ba8252`, the fix for F1 from the [review of `495191f6e1`](../code-review-pr8845-495191f/report.md), and merges `develop` (`fc874e82ad`).

**Most consequential result.** F1 is fixed.
- After a rejected row, pass 3 now keeps the heap files of dropped `DONT_REUSE_OID` classes.
- The rejected row's references stay NULL after a new table is created. The same fixture at `495191f6e1` repointed them to a row of the new table.
- A full run that succeeds later reclaims the files.
- The `develop` merge changes how the OOS reclaim for the PR's per-row rewrite runs: CBRD-28012 resolves the OOS file at commit. That path was checked under crashes at four points of the commit postpone, a crash before commit, and aborted rows. The reclaim was correct in every case.
- No defect introduced by this PR was found. One more pre-existing crash (PE5) was found and is listed separately.

| | |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Follow-up review required | No. The unexecuted items below are optional evidence, not merge blockers. |
| Repository / PR | `CUBRID/cubrid` #8845, base `develop`, author vimkim |
| Comparison | `git diff fc874e82ad819596628c9503d260dfd7b7b0756a 57c6925c23650f72e720fca51b006c962d781fc1` |
| Base = merge base | `fc874e82ad819596628c9503d260dfd7b7b0756a` |
| Head | `57c6925c23650f72e720fca51b006c962d781fc1` (merge of `develop` into `8e14ba8252`; no conflicts) |
| Patch sha256 | `f787f2c77507417fd125e08296908064d9c7e20c4e69e44b8285872cfd007f63` |
| PR-only delta since the last review | `git diff 495191f6e1 8e14ba8252` (`compactdb.c`, +11 −6), sha256 `6970a9a0c9ad314dd8d743008e37d2b75eb618996b2b16ef6d0c337596c51e5a` |
| Snapshot | 2026-12-02 22:40 KST; base and head rechecked unchanged before publication |
| Changed paths | `src/base/xserver_interface.h`, `src/communication/network_interface_cl.{c,h}`, `src/executables/compactdb.c`, `src/storage/compactdb_sr.c`, `src/storage/heap_file.c` |

## What changed since the last review

- **The PR's net diff.** Against its base, it differs from the reviewed `495191f6e1` diff only in the F1 hunk ([`compactdb.c:319-333`](https://github.com/CUBRID/cubrid/blob/57c6925c23650f72e720fca51b006c962d781fc1/src/executables/compactdb.c#L319-L333)). Pass 3 calls `file_tracker_reclaim_marked_deleted` and its commit only when `failed_objects == 0`. Two reviewers compared the diffs independently (coordinator interdiff; R1).
- **The `develop` merge.** Two changes under the PR's code paths were merged in:
  - `9ed79ff45c` (CBRD-28268) splits the `heap_file.c` record-size helpers by page size. The values for the running page size are unchanged (`SPAGE_DB_PAGESIZE == DB_PAGESIZE` is asserted), so `heap_is_big_length`, `heap_may_write_bigone` and the PR's asserts behave as before (R1, level 2–3; no assert in any debug run).
  - `db2840352a` (CBRD-28012) changes the eager reclaim that the PR's `compact_force_row` reaches through `heap_oos_delete_unreferenced`. Its intent now names only the heap file, and the commit postpone resolves the OOS file from the heap header. This is the material new interaction; see the safety facts.

## Verification of F1 at this head

Coordinator replay of the F1 fixture from the last review ([`evidence/replay-c1.sh`](evidence/replay-c1.sh); debug build `11.5.0.3204-57c6925`):

| Case | compactdb | Heap files before → after | `b.o` and set element after `z` is created | `b.o = z` join |
|---|---|---|---|---|
| Rejected row (`bigone`) | rc=1: `Couldn't update object` / `oid: 0\|4737\|1,` / `Reclaiming of OIDs and pages skipped.` / `Pass 3` | **35 → 35** | NULL, NULL | no rows |
| No rejected row (`plain`) | rc=0, `Pass 2`, `Pass 3` | 35 → 34 | NULL, NULL | no rows |
| Same `bigone` fixture at `495191f6e1` (last review) | rc=1 | 35 → 34 | k=1 `dba.z` | k=1, zid=2 |

Reviewer runs at this head extend it:

- **Convergence (R1 `conv`, `conv2`).**
  - A second run with the row still failing gives rc=1, 36 → 36.
  - After the row is shrunk with an `UPDATE`, a full run gives rc=0, runs passes 2 and 3, and 36 → 35. After 3000 inserts into new and existing tables, no reference names a new row, and checkdb rc=0.
  - When a new `DONT_REUSE_OID` table takes over the dropped file between runs (`file_tracker_reuse_heap`), `heap_reuse` keeps the old slots marked deleted. The references still name no row.
- **Live-class address (R2 `p7`).**
  - A failed run skips pass 2. After 3000 new rows of the referenced live class, the references are NULL.
  - Positive control: gdb forces `failed_objects = 0`, pass 2 runs, and both references then name `p.id=101`. So the probe can detect reuse.
- **Testcase.** TC PR [cubrid-testcases-private-ex#5284](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5284) adds check 7 to `cbrd_27924.sh` (commit `8255e9f7c6`) with the same shape: a rejected row, `drop table pd`, 3000 rows of `z`, then `t8.o = z` must be empty. Read, not run locally (see coverage).

## Safety facts and effects outside the diff

| # | Behavior and dependency | Fact that makes it safe | Owner, evidence | Level |
|---|---|---|---|---|
| S1 | After a failed row, no address a failed row references becomes reusable during the run | Pass 2 is skipped (`compactdb.c:250-268`). `spage_reclaim`, the only conversion of REC_MARKDELETED to reusable, is reached only through `heap_reclaim_addresses`, which only pass 2 and CS compactdb call. The only destroyer of marked-deleted heap files is `file_tracker_reclaim_marked_deleted`, with one call site, now guarded (`compactdb.c:324`). | R1, R2, coordinator: replay-c1, conv, p6, p7 with control | 5 |
| S2 | Later ordinary operations before the next successful run do not reuse those addresses | Heap pages of `DONT_REUSE_OID` classes are `ANCHORED_DONT_REUSE_SLOTS`; vacuum marks slots MARKDELETED and removes pages only for reusable heaps (`vacuum.c:1957`, `2863`). `heap_reuse` of a dropped file keeps old slots MARKDELETED (`heap_file.c:5743-5750`). CS `compactdb -C` pass 2 and TRUNCATE-destroy are gated on domain referenceability; a dropped domain becomes generic OBJECT. | R1 (level 5 for SA DML and heap reuse; CS and TRUNCATE are source only), R2 | 3–5 |
| S3 | The CBRD-28012 commit postpone never waits for the heap header while holding a heap page | The SA client commits through `db_commit_transaction` → `log_tran_do_postpone`; nothing is fixed between the row sysop's end and the commit | R2 `p4`: `pgbuf_get_hold_count` = 0 at 40 of 40 postpones, before and after the lookup | 5 |
| S4 | The heap-header lookup resolves the OOS file for every rewritten heap | The intent carries the heap hfid; `heap_oos_find_vfid` reads the header | R2 `p4`, `p5`: 40/40 lookups `err=0`; 3 hash partitions and a parent/child hierarchy each resolved their own OOS file | 5 |
| S5 | An aborted row's intent never runs, at runtime or after restart | `log_sysop_abort` → `log_rollback` resets the postpone cache. The aborted sysop's range is skipped by `log_do_postpone` and by `log_recovery_find_first_postpone`, including when it holds the first postpone in the log. | R2 CP6a/CP6b: gdb injects a failure after the real update, OOS insert and intent; restart ran 39 postpones, 40 live OOS records, data 40/40, checkdb 0 | 5 |
| S6 | Crash recovery completes or rolls back the reclaim | A durable `COMMIT_WITH_POSTPONE` rolls forward from the first unfinished postpone; without it, pass 1 rolls back | R2 CP1–CP5: kills at a row's attach, at the 1st and 21st resolve (log flushed), real `oos_reclaim_fail_stop` after an injected error, and the 21st resolve unflushed; restart hit counts 0/40/20/35/0 match the unfinished postpones; live records exact; checkdb 0 | 5 |
| S7 | OOS chains dropped by rewrites are reclaimed exactly once | Chains are not shared between rows; `oos_delete` converges on rerun | R2 `p1`: kept OOS column 40 → 40 live records, dropped OOS column 80 → 40, inline-to-OOS 0 → 40; second run rewrote 0 rows; R1 `oos-rewrite`: values identical, checkdb 0 | 5 |
| S8 | Pass 3 after a failure leaves no uncommitted work | `catalog_reclaim_space` is followed by its commit; the skipped call writes no log records; the caller only shuts down | R1, R2 (source), plus the observed file counts | 3 + 5 |
| S9 | HA and concurrency are not affected | `log_does_allow_replication ()` is false under `SA_MODE` (`log_comm.c:272-276`); `compact_force_row` and `xboot_compact_rewrite_instance` are `SA_MODE` only; the database is offline | R2 | 3 |

## Coverage and verification

[`coverage.md`](coverage.md) has the per-path table.

**Shared question, answered independently by R1 (opus) and R2 (sonnet).** In a full-database `compactdb -S` run where a row fails in pass 1, can an address the failed row references become reusable by the end of the run, or by a later ordinary operation before the next successful compactdb? This covers a deleted instance of a live `DONT_REUSE_OID` class and an object of a dropped `DONT_REUSE_OID` class.
- Both reviewers answered **no** for both address kinds, with level-5 evidence. R2 also ran a positive control.
- Both name the same remaining paths. All of them predate this PR: a later class-list run (PE2), SHARED attributes (PE1), the early returns in `process_class` (PE4), and the `compactdb_page_reclaim_only` modes (PE5).

**Checks run** (debug build of the head unless noted; all standalone):

| Check | Result | Artifact |
|---|---|---|
| Coordinator F1 replay, `bigone` and `plain` | Pass (table above) | [`evidence/replay-c1-bigone.txt`](evidence/replay-c1-bigone.txt), [`plain`](evidence/replay-c1-plain.txt) |
| Coordinator PE5 replay on a fresh DB, `compactdb_page_reclaim_only=2` and `=1` | rc=139 both (segfault); pre-existing | [`evidence/replay-pe5-head.txt`](evidence/replay-pe5-head.txt) |
| `cubrid-static-check fc874e82ad 57c6925c23` | 0 new cppcheck, clang-tidy or clone findings; `compactdb_start` CCN 30 → 32 | [`evidence/static-check.md`](evidence/static-check.md) |
| R1 convergence, heap reuse, class-list, page-reclaim modes, OOS rewrite; base comparison for PE5 | As described; PE5 identical at base `7249e2e` | local; excerpts [`evidence/r1-conv.txt`](evidence/r1-conv.txt), [`evidence/r1-pe5-base-mode12.txt`](evidence/r1-pe5-base-mode12.txt) |
| R2 OOS placement changes, hold count, partitions and inheritance, crash points CP1–CP6, live-class control | As described | local; excerpts [`evidence/r2-p4-holdcount.txt`](evidence/r2-p4-holdcount.txt), [`evidence/r2-p7-liveclass-fail.txt`](evidence/r2-p7-liveclass-fail.txt), [`evidence/r2-p7-liveclass-ctl.txt`](evidence/r2-p7-liveclass-ctl.txt) |

**Not run.**
- **Release build.** Not compiled. The new asserts compile out there.
- **TC case.** `cbrd_27924.sh` was not run through testkit; it was read and compared against the replay.
- **Paths checked from source only.** CS `compactdb -C` against the failed row, the TRUNCATE force-destroy gate, and the hidden `no_logging` parameter, under which the postpone runs inside the caller's latches as before CBRD-28012.
- **Permanent lookup failure.** "Heap has no OOS file" is covered by CBRD-28012's unit tests only.

## Unverified risks and dropped candidates

- **No material unverified risk remains.** The items in "Not run" are source-checked and outside the PR's new behavior.
- **Dropped candidate counts.**
  - R1: 0 introduced. N1 is the PE2 mechanism; see the next section. PE5 is pre-existing.
  - R2: 0 candidates. O1 and O2 are cost observations.
- **Rejected hypotheses.**
  - The commit postpone cannot run under a held heap page (S3).
  - An aborted row's intent cannot run (S5).
  - Restart neither reruns a finished postpone nor misses a pending one (S6).
  - The F1 skip leaves no uncommitted work (S8).
  - REUSE_OID instances cannot be referenced, so they are out of scope (R1, level 4).

## Pre-existing defects (not attributed to this PR; separate tickets)

| ID | Defect | Evidence |
|---|---|---|
| PE1 | `compactdb -S` never processes shared or class attribute values, so a SHARED reference to a deleted object is repointed after pass 2 | Last review: reproduced at base and head |
| PE2 | A class-list run (`compactdb -S db dba.q`) reclaims the named class's addresses without processing the classes that reference it. **N1:** after a failed full run, the rejected row keeps its old reference, so a later class-list run on the referenced class repoints it (`b.oq = q` returns `k=1, id=11`). Base would have rewritten that row and nulled the reference. The PR body accepts this property. | R1 `reuse.txt` |
| PE3 | `compactdb -S` asserts at `catalog_class.c:3375` after `DROP TABLE` of a column-domain class | Last review: base and head |
| PE4 | Silent failure paths in `process_class` and `desc_disk_to_obj` | Last review: source |
| **PE5 (new)** | `compactdb_page_reclaim_only=1` or `2` crashes: `thread_p` is set at `compactdb.c:235`, after the `goto phase2/phase3` at L223-227, so `catalog_reclaim_space (NULL)` segfaults in `pgbuf_fix_debug`. Mode 1 runs pass 2 over every class first. The code dates from `616b1341a3` (CBRD-21796). Fix direction: get the thread entry before the gotos. | R1: backtrace at head and base `7249e2e`. Coordinator: rc=139 for both modes on a fresh DB at head. Release builds not run. |

## Minor notes (non-blocking)

- **Silent skip without `-v`.** The user sees only the per-row failure, `Only N out of M objects processed successfully.` and rc=1. `Reclaiming of OIDs and pages skipped.` is printed only with `-v`. Printing it, or naming the skipped reclaim in the failure message, would explain why space was not returned. Its wording is now accurate for the new pass-3 behavior.
- **OOS growth on rewrite.** A rewritten row re-inserts its OOS chains. Old chains are reclaimed only at the single pass-1 commit, so OOS pages roughly double (21 → 41) and stay allocated for reuse. A plain `UPDATE` behaves the same.
- **Space held after a failure.** Until a full run succeeds, a rejected row keeps all dropped-class files and deleted addresses unreclaimed. This is the intended safety trade-off.

## Budget accounting

- **Mode.** Bounded, no explicit user limit, no hard cap enforced.
- **Envelope.** Two reviewers and the coordinator.
- **R1 (opus, xhigh).** About 13 minutes wall time and 60 tool uses, against a 25-minute target.
- **R2 (sonnet, xhigh).** About 27 minutes wall time and 76 tool uses, against a 30-minute target. It reports finishing planned crash runs after its checkpoint.
- **Usage.** Per-agent token telemetry is not attributable while other sessions run.
- **Coordinator.** Interdiff, install, F1 and PE5 replays, static check, TC read, adjudication and publication. Usage was not measured.
- **Retries and agents.** No reviewer was retried or added.

## Artifacts

Local run directory: `~/.local/state/cubrid-code-review/runs/pr-8845-57c6925c23/`. It holds:
- `manifest.md` and `coverage.md`;
- `reviewer-systems/report.md` and `reviewer-recovery/report.md`;
- probe scripts and raw output under `coordinator/` and `reviewer-*/evidence/`.

The published evidence next to this report contains the coordinator replays.
