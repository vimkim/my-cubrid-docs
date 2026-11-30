# Code review — CUBRID/cubrid#8493 (CBRD-28281)

**PR:** [CUBRID/cubrid#8493](https://github.com/CUBRID/cubrid/pull/8493) — "[CBRD-28281] Reuse emptied OOS pages in place instead of deallocating" (author vimkim, Draft)
**Snapshot:** base `12fd5458b2aa95d60090e956c0f1249b7809070e` (develop) · head `0d362998e88e9039fd36fde51ed9199cf1a6efb9` · merge base `12fd5458b2aa95d60090e956c0f1249b7809070e` · reviewed 2026-11-30 (KST). Head and base were rechecked unchanged before finalizing.
**Comparison:** `git diff 12fd5458b2aa95d60090e956c0f1249b7809070e 0d362998e88e9039fd36fde51ed9199cf1a6efb9` covers 19 files, +1225/−1210, patch sha256 `06868af7cd272159353853d6d2b2732a5a94a1779078033f7d46c116101e803a`. The head is a merge of develop `12fd5458b2` into the PR branch, so this diff contains only the PR's own 7 CBRD-28281 commits (`c2b4224abe` … `1b0fe8d0e3`).
**Request:** a manual `cubrid-code-review` run for `cubrid-pr-flow`'s self-review gate. Note that `origin/develop` moved to `d8ba77aa36` during the review; the PR's base OID did not move.

## Delta review: `0d362998e8` → `5ab9901540` (current result)

**Pinned delta:** `git diff 0d362998e88e9039fd36fde51ed9199cf1a6efb9 5ab99015408e2c1f026b62f9f673bc6612686f35`. It covers 3 files, +203/−47, patch sha256 `31f2c050108a0ba85da949bd09e33ca3705b8a00388a9f12306b9c5874d4ee68`. The 5 commits are:

| Commit | Change |
|---|---|
| `51c9de52fc` | The lap hands empty pages to the set (U-1) |
| `e255bd9e46` | `oos_reclaim_check_emptied` resumes after the last pick (the Greptile O(B²) rescan) |
| `05da3d1ad5` | Registers the update-notify tests with ctest (SYS-1) |
| `f84fe5f936` | Corrects the deadlock-rule comment (CC-N1) and adds the HA invariant comment (R-1) |
| `5ab9901540` | Asserts on the stats record in the growth-sweep test (SYS-2) |

Reviewed 2026-11-30 (KST) by the coordinator. No reviewer agents ran for this delta; see the limits below.

### Verdict (delta)

- **Verdict:** `no-confirmed-findings` at head `5ab9901540`. There are no confirmed P0–P3 defects, and U-1 is **resolved**.
- **Follow-up review required:** **no** for the reviewed snapshot. See "PR movement after the pin" below for the live head.
- **Approval:** none submitted, because the authenticated account is the PR author.

### U-1: resolved

The new `oos_reclaim_lap` ([`oos_file.cpp:1833`](https://github.com/CUBRID/cubrid/blob/5ab99015408e2c1f026b62f9f673bc6612686f35/src/storage/oos_file.cpp#L1833)) works as follows:
- It READ-fixes each page after the cursor. While the READ latch still proves a page empty, it adds the page to the emptied set.
- When the set refuses a page because it is full (or on `bad_alloc`), the lap takes that page itself through `oos_try_reuse_page`, saves it as the cursor, and stops ([L1942-L1950](https://github.com/CUBRID/cubrid/blob/5ab99015408e2c1f026b62f9f673bc6612686f35/src/storage/oos_file.cpp#L1942-L1950)).
- Later growths drain the set at O(log n) each. The next lap runs only after the set drains, and it resumes after the cursor.
- So E empty pages cost about ⌈(E − L)/(L + 1)⌉ + 1 laps (L = 4,096), instead of one lap per growth.

**Evidence (L4)**

| Run | N pages | Laps | µs/insert | Source |
|---|---|---|---|---|
| Implementer, old lap | 12,000 | 7,904 | — | `probe-lapscaling-before.txt` |
| Implementer, new lap | 12,000 | 2 | — | `probe-lapscaling-after2.txt` |
| **Coordinator replay at `5ab9901540`** (load 40–67) | 12,000 | 2 | 411.0 | `delta-5ab9901540/probe-lapscaling-delta.txt` |
| **Coordinator replay at `5ab9901540`** | 24,000 | 5 | 415.0 | same |

- In the first snapshot's lap mode, the per-insert overhead grew with file size: +18% at 12k pages and +27% at 24k. After the fix the per-insert cost stays flat. With limit 1, laps = N/2, which matches the design formula.
- Test evidence:
  - The new tests `SetOverflowLapsOncePerSetRefill` and `RestartWithMoreEmptyPagesThanTheSetLapsOncePerSetRefill` assert the bound, with limit 4 and 22 pages.
  - On the old lap they fail with **18 laps against a bound of 4** (implementer, `ctest-growth-newtests-on-old-lap.log`).
  - On this head they pass: `test_oos_growth_sweep` 20/20 (coordinator replay).

**Does the lap-count evidence suffice?** Yes, for this review. U-1 was a structural cost: a whole-file lap on every growth, so O(E·N) work after an overflow or a restart.
- The fix bounds the number of laps, and the replay shows per-insert cost no longer rises with file size.
- What remains per lap is the same O(N) skip loop and sector collection the base also runs. Spread over about 4,097 growths, that is about N/4,097 × 3 ns per insert: under 1 µs per insert at 1M pages. This uses the standalone model from the first snapshot, so it is an extrapolation.
- A release-build base-vs-head measurement on a file of about 100k pages is still **optional evidence for adopting ADR-0011 (decision 8). It does not block the code review.**

**Behaviour change: the first lap after a restart now walks until the set is full.** Before, it stopped at the first empty page. This is **acceptable**, for three reasons:
- The worst single-growth latency does not change. A lap that finds no empty page already walked the whole file in the base and in the first snapshot.
- The total work is not larger. The pages it hands over are later taken at O(log n) each, and they would otherwise cost a lap each.
- The extra work is bounded by L empty-page READ fixes, plus the non-empty pages passed on the way.

The cost does land in one growth, under that file's growth lock, so that file's other growers wait for it. Cold pages also mean disk reads during that wait. If this ever shows up in production latency, capping the number of pages handed over per lap would be a straightforward refinement.

### Invariants rechecked

All of these are at level 3 from source, plus level 4 from the tests rerun at `5ab9901540`.

| Invariant | Holds? | Why |
|---|---|---|
| Latch-only ownership | Yes | The set holds only VPIDs. Every take still goes through `oos_try_reuse_page`, which takes a conditional WRITE fix and re-validates `PAGE_OOS`, the owner and `num_records == 0`. A page handed over and then refilled before the pick is SKIPPED and leaves the set. A page taken by an inserter in between leaves the set under that inserter's latch. |
| Add under the READ latch | Yes | The add happens while the page is proved empty, so no insert can refill the page and drop its set entry before the add lands. Lock order is page latch → `bestspace_mutex`, the same as the delete path (`oos_delete_chain` adds under the WRITE latch). `bestspace_mutex` stays a leaf lock. |
| Busy pages enter the set | Yes | A failed conditional READ fix that is not a GONE result adds the page. If the set is full, the add marks the file unknown instead. |
| The set-loss mark survives | Yes | `oos_reclaim_add_emptied_locked` sets `unknown = true` on overflow or `bad_alloc`. The lap clears the mark only at its start. `unknown_restorer` only ever sets it. A completed lap does not clear a mark set during the walk. |
| Pages examined before the lap | Yes | A page this growth found busy in the set before the lap is now taken by the lap itself (`examined.count (vpid) != 0`), so it is not skipped. |
| ER_INTERRUPTED propagation | Yes | Both the READ pre-fix and `oos_try_reuse_page` return their error unchanged. `oos_grow` turns ER_INTERRUPTED into `nullptr`; other errors are absorbed. |
| Cursor | Yes | It is saved only when the lap takes a page, under the mutex, and a later lap resumes after it. |

### `oos_reclaim_check_emptied` cursor and wrap

- The scan resumes at `upper_bound (last_pick)` and wraps to `begin ()` at most once per call.
- No iterator is kept after the mutex is released. `upper_bound` works even when `last_pick` has since left the set.
- An examined member is passed at most twice per call: once on the wrap, and once while picks move forward. So one call costs O(n log n) in the set size. The quadratic rescan is gone.
- Before the first pick, the scan starts at `begin ()` within one mutex hold, so it sees every member.
- The post-lap call starts with a fresh `last_pick`, so pages handed over or emptied during the lap are all visible to it.
- **Only gap (documented in the code, not a finding):** a member added below the current pick *after* the wrap waits for the next growth. That is the same as a page emptied just after the check. The emptiness check was never atomic against concurrent deletes, so this does not break ADR-0009. At most one growth allocates where the next one would have reused that page.

### First-snapshot items

| ID | Status at `5ab9901540` |
|---|---|
| U-1 | **Resolved** (above) |
| SYS-1 | **Fixed.** `test_oos_real_vacuum_update_notify` is registered with `FIXTURES_REQUIRED OOS_DB RUN_SERIAL` (`CMakeLists.txt:377`). The implementer's full ctest run passed 74/74, including this test. The coordinator's direct run passed 3/3. |
| CC-N1 | **Fixed.** The `oos_grow` precondition comment now names the header page and the file-manager waits, and states the real rule. |
| R-1 | **Fixed.** An invariant comment at `oos_reinit_empty_page` covers the HA, CDC and flashback overflow readers. It matches the recovery reviewer's analysis. |
| SYS-2 | **Fixed.** The test asserts that the header page holds exactly one record of `sizeof (OOS_HDR_STATS)` that names this file. |
| SYS-3 | Unchanged test-seam note. |
| R-2 | Open and unverified: the 40 s filler deadline under heavy load. Not touched by the delta. |
| SP-2, SP-3, CC-N2 | Unchanged. They pre-date this PR. |

### Checks run on the delta (head `5ab9901540`, `debug_gcc`)

- `just build`: exit 0, 0 warnings.
- `cubrid-static-check 0d362998e8 5ab9901540`: no new cppcheck, clang-tidy or clone findings. CCN rose by +2 (`oos_reclaim_lap`) and +4 (`oos_reclaim_check_emptied`); neither crosses the flag threshold.
- Private runtime, binaries run directly (exit 0):

  | Binary or filter | Result |
  |---|---|
  | `test_oos_growth_sweep` | 20/20 |
  | `test_oos_reclaim` | 8/8 |
  | `test_oos_bestspace` | 24/24 |
  | `test_oos_vacuum_server` | 17/17 |
  | `test_oos_real_vacuum_server --gtest_filter=OosRealVacuumUpdateNotify.*` | 3/3 |
  | `Probe.LapScaling` at N = 12,000 and 24,000 | see the evidence table above |

- Cited, not rerun: the implementer's full OOS ctest run at `5ab9901540` (74/74, under load 85–147), and the new tests failing against the old lap.

**Limits**
- There was no independent second reviewer for the delta, and no stress run.
- Release-build performance was not measured.
- Lap-versus-inserter interleavings are covered by source analysis and unit tests only.

### PR movement after the pin

After the pin, the PR head moved to `8f698e77464c9ccffeb09dafbb9ddeda1b503e1d`, a merge of develop `6576b556d5` into `5ab9901540`. The PR base is now `6576b556d5`.
- Against the new base, the PR's own diff differs from the reviewed one only in `unit_tests/oos/test_oos_real_vacuum_server.cpp`. The merge resolved a conflict in favour of develop's `flush_log_through_last_record` from CBRD-28436 (#8801). That replaces the PR's earlier change to use `logpb_force_flush_pages` for the same flush.
- I inspected this at source level (L2). No engine source differs.
- CI should run at the live head. A formal re-pin of `8f698e7746` is the lead's decision.

## First snapshot (head `0d362998e8`)

The sections below record the original review of head `0d362998e8`. They are kept unchanged as that snapshot's result. The delta review above supersedes its verdict.

## Verdict

- **Verdict:** `incomplete`. No defect was confirmed. One material performance risk remains unresolved: U-1 (SP-1).
- **Follow-up review required:** **yes, before merge or before ADR-0011 is accepted.**
  - U-1 is a performance risk. When a file's emptied-page set overflows its 4,096-page limit after a mass DELETE, or after a restart, every following growth of that file runs a whole-file lap. Each lap costs CPU in proportion to the file's page count, and it runs under the file's growth lock, which serializes that file's growers. The base implementation's vacuum fast path deallocated vacuum-emptied pages, so the base ran the lap about once per overflow and then cleared the file's unknown mark.
  - The per-growth lap is reproduced on this head, and the coordinator replayed it. Attribution to the PR rests on source analysis (level 3); no base-versus-head measurement was made at a file size where the cost matters.
  - ADR-0011 decision 8 makes "INSERT time after churn must not be worse" an adoption condition. Its measurement stopped at 6,000 rows, where the lap is cheap.
- **Recommendation:** run the decisive check in [Handoff](#handoff): a release build, base vs head, with a vacuum-driven mass DELETE of more than 4,096 page-sized OOS values on a large OOS file. Then either confirm U-1 and fix the lap (fix directions below), or clear it.

Everything else the four reviewers checked holds:
- The page-latch-only ownership of empty pages.
- The redo-only reinitialization and its crash and restart behaviour.
- The identity stamps across slot reuse.
- Deadlock freedom.
- Latch ownership on every return path.
- The removal of the old API.
- HA, CDC and flashback, which are not affected.

All of these were checked against the pinned head, including a 16-session server stress run with md5 verification.

## Confirmed findings

None. No defect was demonstrated by a replayed run with attribution to this PR.

## Unresolved material risk

### U-1 (from SP-1): whole-file lap on every growth after overflow or restart — candidate P2 (performance)

**Where the cost comes from**

- [`oos_reclaim_lap`](https://github.com/CUBRID/cubrid/blob/0d362998e88e9039fd36fde51ed9199cf1a6efb9/src/storage/oos_file.cpp#L1792-L1951) does all of the following on every call:
  - collects and `qsort`s the file's whole sector table;
  - walks every sector and bit, comparing each page with the cursor ([L1859-L1885](https://github.com/CUBRID/cubrid/blob/0d362998e88e9039fd36fde51ed9199cf1a6efb9/src/storage/oos_file.cpp#L1859-L1885));
  - stops at the first page it takes.
- `unknown_restorer` ([L1817](https://github.com/CUBRID/cubrid/blob/0d362998e88e9039fd36fde51ed9199cf1a6efb9/src/storage/oos_file.cpp#L1817)) sets the file back to unknown unless the lap completed. So a lap that takes a page re-arms the next growth's lap.
- The file is marked unknown when the set reaches its limit ([L1364](https://github.com/CUBRID/cubrid/blob/0d362998e88e9039fd36fde51ed9199cf1a6efb9/src/storage/oos_file.cpp#L1364)) and after a restart.

**Base versus head**

- **Base:** `vacuum_heap_page` and `vacuum_oos_reclaim_notified_chains` deallocated the pages each vacuum batch emptied, independently of the 4,096-page limit. After a mass vacuum DELETE, the next lap therefore found no empty page, completed, and cleared the mark, and later growths used `file_alloc`. That is one whole-file lap.
- **Head:** the PR removes the fast path, so those pages stay allocated and empty. Once the 4,096 set entries are used, each growth laps again: about (emptied pages − 4,096) laps, each costing on the order of the file's page count.
- Emptying that does not come from vacuum (eager cleanup, rollback) behaved the same way in the base, so the regression is limited to vacuum-driven bursts and to empties that survive a restart.

**Evidence**

The probe is the storage reviewer's `Probe.LapScaling`. It calls production `oos_file.cpp` through `libcubridsa` on a debug `-O0` build in SA_MODE, with all pages buffer-resident and one file.

| Run | N pages | Mode | µs/insert | laps | Source |
|---|---|---|---|---|---|
| Reviewer | 6,000 | set limit N+100 / limit 1 | 315.8 / 351.3 | — / N−1 | `probe-p3-bigset-vs-lap.txt` |
| Reviewer | 12,000 | same | 335.8 / 397.7 (+18%) | — / N−1 | same |
| Reviewer | 24,000 | same | 360.0 / 457.5 (+27%) | — / 23,999 | same |
| Reviewer | 6,000 | default limit 4,096 | 345.3 | 1,904 | `probe-p3-n6000.txt` |
| **Coordinator replay** (load avg 345) | 3,000 | default / limit 1 | 487.7 / 498.8 | 0 / 2,999 | `coordinator/replay-sp1/probe-lapscaling-replay.txt` |
| **Coordinator replay** | 12,000 | default / limit 1 | 597.3 / 681.4 (+14%) | 7,904 / 11,999 | same |

- With the default limit at N=12,000, 7,904 of the 12,000 growths ran a lap. That matches (N − 4,096) laps after the set drains.
- A standalone model of the skip loop (not production code) estimates about 2.5–3 ns per page at `-O2`. That is about 2.6 ms per growth with the cursor at the end of a 1M-page file. This is an extrapolation, not a measurement.

**Evidence levels**

| Claim | Level |
|---|---|
| A lap runs on every growth on the head | 4, replayed |
| Overhead grows linearly with file size | 4, debug build, up to 24k pages |
| Attribution to the PR versus base | 3, source; the SA probe uses eager deletes that the base did not drain either, so it does not demonstrate the regression by itself |
| Release-build magnitude | unproven |

**Impact if confirmed:** every OOS INSERT that needs a new page, after a bulk DELETE of large OOS values or a restart, pays extra CPU that grows with file size. The same file's concurrent growers queue behind the lap. The first lap after the set drains also READ-fixes every refilled page it passes, which may mean disk reads while the growth lock is held. ADR-0010 Consequence 1 ("the whole-file lap remains once per file after a restart or overflow") no longer describes the behaviour.

**Fix directions:** any one of these would do.
- Have one lap harvest up to the set limit of empty pages into the set.
- Clear unknown once a lap has handed out every empty page it saw.
- Start the walk at the cursor's sector in the sorted sector table instead of sector 0.
- Cache the sector snapshot across growths until the file changes.

## Minor and non-blocking findings (P3 / notes)

| ID | Location (head) | Item | Evidence |
|---|---|---|---|
| SYS-1 | [`test_oos_real_vacuum_server.cpp:2059`](https://github.com/CUBRID/cubrid/blob/0d362998e88e9039fd36fde51ed9199cf1a6efb9/unit_tests/oos/test_oos_real_vacuum_server.cpp#L2059), `unit_tests/oos/CMakeLists.txt:356-413` | The rewritten `OosRealVacuumUpdateNotify.CommittedUpdateLeavesThePageItsDroppedChainEmptiedToTheNextInsert` is not in any ctest filter, so CI never runs it. It is now the only end-to-end check that a page emptied by vacuum's notification consumer is reused, since the fast path is gone. 8 of the 26 cases in that binary are unregistered; the gap predates the PR. | Run directly: 3/3 pass (systems reviewer, L4). Fix: add an `OosRealVacuumUpdateNotify.*` ctest entry with `FIXTURES_REQUIRED OOS_DB RUN_SERIAL`. |
| CC-N1 | [`oos_file.cpp:3117-3118`](https://github.com/CUBRID/cubrid/blob/0d362998e88e9039fd36fde51ed9199cf1a6efb9/src/storage/oos_file.cpp#L3117-L3118) | The `oos_grow` precondition comment says the growth-lock holder "fixes data pages only without waiting". In fact it waits unconditionally on the OOS stats header page (`oos_find_page_in_hints`) and on file-manager pages inside `file_alloc`. Deadlock freedom still holds, because nobody holds those while claiming the growth lock. State that rule instead. | Source (L2–3) |
| R-1 | `oos_reinit_empty_page` | Its redo-only `RVPGBUF_NEW_PAGE` is a new user-transaction `LOG_REDO_DATA` source. The HA and CDC overflow readers (`la_get_overflow_recdes`, `cdc_get_overflow_recdes`) take every `LOG_REDO_DATA` back to `LOG_DUMMY_OVF_RECORD` as overflow pages. This is safe today: no OOS insert can occur inside that window, because OOS inserts run before the heap record. Add an invariant comment or a guard test. | Source (L2–3) |
| SYS-2 | `test_oos_growth_sweep.cpp:549-553` | `SweepSkipsRefilledPageAndNeverReclaimsHeader` checks only that the header page is still allocated. Nothing deallocates pages any more, so that assertion can no longer fail. Assert that the stats record is intact instead. | Source |
| R-2 | `test_oos_server_crash_recovery` | `CrashInUpdateCommitPostponesThenRestartReclaimsOnlyTheDroppedChains` failed twice at about 43 s against its 40 s filler deadline, at load average 85–115. It passed in 9.8 s on rerun, and the systems reviewer's run also passed. The PR's own note says vacuum drain is slower without the fast path. Attribution to the PR versus host load is unproven; consider a deadline relative to measured commit latency. | Recovery reviewer runs (L4, inconclusive) |
| SYS-3 | test seams | Phase C now consumes `oos_test_fail_next_reclaim_write_fix` too. No current test is affected. | Source |

## Pre-existing items (not introduced by this PR)

| ID | Item |
|---|---|
| SP-2 | `OOS_HDR_STATS.estimates.num_pages` has no production writer: `oos_stats_sync_bestspace` writes only a discarded `tmp_hdr`. So `should_sync` is always false and the sync tier is dead code in production. This matches the base. ADR-0011 decision 5 and Consequence 3 describe a sync that cannot run. (L3 plus probe L4: the header stayed all-zero in 12 runs.) |
| SP-3 | A busy hash hint is re-picked up to 100 times in Phase C, because `mht_get2 (…, NULL)` always returns the first match. Same in the base. (L2) |
| CC-N2 | A theoretical deadlock exists between a hint-led inserter and `file_alloc`. It needs a stale bestspace hint to a freed page of a reused VFID: `oos_create_file_internal` does not purge hints. The path existed in the base, and the PR's growth path cannot reach it. (L2) |

## Safety facts and effects outside the diff

| Effect | Safety fact | Owner / evidence |
|---|---|---|
| An empty page is written without the header latch. | Only a page WRITE-latch holder writes chunk data, and it re-validates type, owner and `num_records == 0` under that latch (`oos_fix_hinted_page`, `oos_try_reuse_page`). No live OOS data page is deallocated; only `file_destroy` deallocates. | Concurrency L4: 16-session server stress, 6,516 inserts, 3,296 updates, 3,135 deletes, 1,254 rollbacks, 4,977 growth reuses, md5 verify `wrong=0`. Unit tests pass. |
| No undo targets an empty page. | `RVOOS_DELETE` is redo-only. The only OOS undo is `RVOOS_INSERT`'s, and it deletes its own chunk, so its page is non-empty until that undo runs (ADR-0008). | Recovery and Concurrency L3 (independent) |
| Emptied-set membership. | Drop and re-add are ordered by the page latch. A busy page, for example one a rollback is emptying (Work818), stays in the set. | Concurrency L3 plus tests L4 |
| Reinit of an empty page. | `spage_initialize (ANCHORED, OOS_ALIGNMENT, false)` writes only the header, and redo-only `RVPGBUF_NEW_PAGE` with `SPAGE_HEADER_SIZE` restores exactly those bytes. The page LSA advances, so later stamps are distinct. This is the same pattern as `oos_vpid_init_new` and vacuum's dropped-files page. | Recovery L3; crash tests L4: crash after reinit before insert (with and without active undo), crash after reinit before commit |
| Identity stamps after slot reuse. | A new occupant's stamp (page LSA at its insert) is greater than every earlier occupant's. Reclaim reruns and reads check stamps. | Recovery and Concurrency L3; `test_oos_identity_stamp` 33/33 and `test_oos_reclaim` 8/8 |
| Deadlock freedom. | The growth-lock holder fixes data pages conditionally and holds none while waiting on the header. No path holds the OOS header, the file header, or a heap page while claiming the growth lock. This is the same edge kind as the base. | Concurrency L3; the stress run did not hang |
| Vacuum sysop and reclaim postpones. | Only the thread-local sink wrapper was removed; plain `log_sysop_commit` runs the same postpones. The error branches of `vacuum_oos_reclaim_notified_chains` are byte-identical. | Systems and Recovery L2–4. The `cubrid-verify-vacuum-slot-undo` model, with an extractor patched for the removed wrapper, passes 5/5 properties, as on the base. |
| HA, CDC, flashback, TDE. | No new record type or format. HA and CDC filter on `rcvindex` and never branch on `RVPGBUF_NEW_PAGE`. Old and new binaries replay each other. `RVPGBUF_NEW_PAGE` is already TDE-gated. | Recovery L2–3; see R-1 |
| API removal. | No reference remains to `oos_reclaim_empty_pages`, the sink, `emptied_vpids`, or `oos_vfid_out`. Every `oos_delete` call binds its fourth argument correctly. SA, SERVER and NDEBUG syntax builds pass. | Systems L4 |
| `oos_find_best_page` returns `nullptr` when `file_get_sticky_first_page` fails. | That call fails only when the file header fix fails, which `file_alloc` would also hit, or on corruption. This is not a regression (ADR-0011 Consequence 6). | Systems L3 |
| Space math on reuse. | `spage_max_space_for_new_record` matches `spage_insert`'s admission for ANCHORED pages with dead slots, including compaction and alignment. | Storage L4: 840 insert attempts at 1–9 dead slots, 0 failures, 144 reinitialized |

## Coverage and verification

| Area | Reviewer (model) | Result |
|---|---|---|
| Growth-path rewrite (latch and error paths), API removal, tests | Systems (opus) | complete; no defect; SYS-1/2/3 |
| Latch-only ownership, emptied set, bestspace, deadlock | Concurrency (opus) | complete; no defect; CC-N1, CC-N2 |
| Reinit WAL and redo, crash and abort sequences, stamps, restart, HA | Recovery and HA (sonnet) | complete; no defect; R-1, R-2; HA not affected |
| Space math, bestspace accounting, resource growth, I/O and log volume | Storage and performance (sonnet) | complete; SP-1 (left as U-1), SP-2, SP-3 |

**Shared challenge.** The question: can `oos_try_reuse_page` take or reinitialize an empty page while another actor still expects its slots? It went to Concurrency (opus) and Recovery/HA (sonnet), who answered independently. Both said **no**, with the same excluding facts: no undo restores a chunk, latch ordering, and stamps. Both answers are at level 3. A crash after a CLR, followed by reuse and a data-page flush, is not tested.

**Checks run**

All checks ran on the head `0d362998e8`, `debug_gcc` (UNIT_TEST_OOS on).
- **Build:** `just configure-build` exited 0.
- **ctest was not usable.** Registered entries bake in an empty `CUBRID_DATABASES` for this build-only runtime, so `ctest` exited 8 with a fixture failure. Reviewers instead installed private scratch runtimes and ran the same fixtures and binaries directly.
- **Unit tests (all exit 0):**
  - growth_sweep 18/18, bestspace 24/24, reclaim 8/8, remove_file 5/5, delete 9/9
  - identity_stamp 33/33, eager_diagnostics 10/10
  - vacuum_server 17/17, delete_server 9/9, remove_file_server 5/5
  - real_vacuum rows 6/6 plus the unregistered UpdateNotify 3/3
  - server_crash_recovery 4/4, including the 3 new reinit crash tests. The R-2 flake is noted above.
- **Probes and stress:**
  - Storage probes P1, P2 and P3 against production code.
  - A 16-session concurrency stress run against the real server, with md5 verification.
  - The `cubrid-verify-vacuum-slot-undo` model. It is out of sync on the head because it expects the removed wrapper; a one-line patched extractor copy passes 5/5.
- **Static check:** `cubrid-static-check` found no new cppcheck, clang-tidy or clone findings. Lizard flags `oos_reclaim_lap` (CCN 24), which is the renamed `oos_reclaim_sweep_step`, not new code.

**Not covered**
- Release-build performance.
- A base build for comparison.
- Multi-file concurrent churn.
- A crash after a CLR followed by reuse with a page flush.
- Lap-versus-inserter races under stress: laps were 0 in the stress run, so these were covered by unit tests and source only.
- Injected error and interrupt paths in `oos_grow`: no seam exists for them.

**Process note:** a reviewer's leftover `cub_master` inherited the shared test-lock descriptor and blocked other runs. The coordinator stopped it, and the runs completed.

## Budget

- **Mode:** bounded. No user limit was given, and no hard cap was enforced; targets were set by prompt only.
- **Agents:** 4 reviewers (2 opus, 2 sonnet, effort xhigh) plus the coordinator. No retries.
- **Measured subagent tokens:** about 304k (systems), 345k (concurrency), 395k (recovery/HA) and 401k (storage). Coordinator usage is unknown.
- **Overshoot:** not measurable against a cap.

## Handoff

The **goal** is to resolve U-1 so the gate can move to `no-confirmed-findings` or `changes-required`.

**Decisive check** (owner: storage and performance)
1. Use release builds of base `12fd5458b2` and of the head, or the next head.
2. Use a server-mode OOS table whose file holds at least about 100k pages.
3. Run a vacuum-driven mass DELETE of more than 4,096 rows, each filling a page, and let vacuum finish.
4. Re-insert the same number of rows. Measure per-INSERT time and the `reclaim_growth_laps` counter, and also measure after a restart.
5. Pass criterion (ADR-0011 decision 8): the head is not worse than the base.

If the head is worse, apply one of the fix directions in U-1 and re-review `oos_reclaim_lap` and its callers.

**Resume:** `cubrid-code-review` with manifest `~/.local/state/cubrid-code-review/runs/pr-8493-0d362998e8/manifest.md`, pinned scope `12fd5458b2..0d362998e8`, unresolved ID U-1. If the PR moves, review the delta and keep the finding IDs.
