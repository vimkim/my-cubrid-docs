# Code review — CUBRID/cubrid#8493 (CBRD-28281)

**PR:** [CUBRID/cubrid#8493](https://github.com/CUBRID/cubrid/pull/8493) — "[CBRD-28281] Reuse emptied OOS pages in place instead of deallocating" (author vimkim, Draft)
**Snapshot:** base `12fd5458b2aa95d60090e956c0f1249b7809070e` (develop) · head `0d362998e88e9039fd36fde51ed9199cf1a6efb9` · merge base `12fd5458b2aa95d60090e956c0f1249b7809070e` · reviewed 2026-11-30 (KST). Head and base were rechecked unchanged before finalizing.
**Comparison:** `git diff 12fd5458b2aa95d60090e956c0f1249b7809070e 0d362998e88e9039fd36fde51ed9199cf1a6efb9` covers 19 files, +1225/−1210, patch sha256 `06868af7cd272159353853d6d2b2732a5a94a1779078033f7d46c116101e803a`. The head is a merge of develop `12fd5458b2` into the PR branch, so this diff contains only the PR's own 7 CBRD-28281 commits (`c2b4224abe` … `1b0fe8d0e3`).
**Request:** a manual `cubrid-code-review` run for `cubrid-pr-flow`'s self-review gate. Note that `origin/develop` moved to `d8ba77aa36` during the review; the PR's base OID did not move.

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
