# Code review: CUBRID/cubrid#8754 — [CBRD-28378] Keep OOS bestspace hints off latched pages

- **Goal:** author's self-review before merge (requested by the author, published with the author's authorization).
- **Verdict:** `no-confirmed-findings`
- **Follow-up review required:** no. Three low-priority (P3) source-only risks remain as optional improvements; none affects data, recovery or correctness, and none blocks merge.
- **Reviewed snapshot:** base `d8ba77aa36211b2315eb82c9906a3bed9a8c37aa` = merge base, head `84804133e7f412d570e297b2e3dd40b2c9c264b1`. Comparison: `git diff d8ba77aa36211b2315eb82c9906a3bed9a8c37aa 84804133e7f412d570e297b2e3dd40b2c9c264b1` (patch sha256 `a50e6a62f1f4b4aa276a546e0a335def1a421684a75c4115c7ce2784c738b7ea`). Snapshot taken 2026-12-01 01:48 KST.
- **Changed paths (3):** `src/storage/oos_file.cpp`, `src/storage/oos_file.hpp`, `unit_tests/oos/test_oos_bestspace.cpp`.

## Most consequential result

The fix does what the PR claims. A page an inserter is filling is no longer advertised: a new page is not published (`oos_find_best_page`), and a reused page's hints are withdrawn from both the hash and header `best[]` under the header WRITE latch (`oos_stats_withdraw_hints`). Inserts and deletes publish only after the unfix. The busy-candidate skip removes the "retry one busy page up to 100 times" pattern. The four new unit tests each fail when the production code is reverted to the base logic, and pass at head.

The only residual weakness is that the new code comment overstates the guarantee: a delete that empties a page publishes the page's hint after its unfix, so for a few microseconds a hint can again name a page that a growth reclaim deallocated and re-handed to an inserter (R-1). Lookups re-check every hint under the latch, so this costs at most one failed conditional fix, not correctness.

## Confirmed findings

None. No candidate reached a reproduction that demonstrates wrong behavior against the stated intent.

## Unverified risks (P3, non-blocking, source-only)

### R-1 (P3): A delete that empties a page publishes its hint after the unfix; the hint can name a page that was reclaimed and handed to an inserter
- **Location:** `src/storage/oos_file.cpp` `oos_delete_chain` 3770 (`oos_reclaim_add_if_emptied` under the latch), 3792 (`pgbuf_unfix_and_init`), 3793 (`oos_stats_update`); comments at 3253–3262 and 1164–1165 ("no hint names a page an inserter holds").
- **Schedule:** deleter D empties P, adds it to the emptied set and unfixes it → inserter R's `oos_alloc_page_with_reclaim` reclaims P (`file_dealloc`, sysop commit, hint eviction at 1756–1782) and may get P back from `oos_file_alloc_new`, write-latched → D publishes a full-page hint for P to the hash and (if the conditional header fix succeeds) to `best[]`.
- **Change attribution:** base published at base line 3685 under P's latch and before adding P to the emptied set, so the reclaim's eviction always followed the publish. The window is new. A second, related window: a deleter can publish a too-high `best[]` value for a page an inserter just withdrew (corrected lazily by Phase B at 842–844).
- **Impact:** every consumer re-checks under its own latch (`ER_PB_BAD_PAGEID` via `OLD_PAGE_MAYBE_DEALLOCATED`, page-type check, `file_is_vpid_in_file`, `actual_free`). Cost is one failed conditional fix per lookup that meets the stale hint; until CBRD-28379 lands such a failure can strand one VOID-zone frame. No wrong data, crash or hang. The window needs a whole growth reclaim to fit between two adjacent statements.
- **Evidence:** level 3 (complete source path), found independently by all three reviewers (concurrency C1, storage SR-1, systems O2). Not executed.
- **Suggested direction:** skip the hint publish (at least the `best[]` publish) when this delete emptied the page — the emptied set and reclaim already own it — and/or reword the two comments to "normally"/"best effort".
- **Cheapest decisive check:** unit test with a seam between 3792 and 3793 that runs `oos_test_reclaim_sweep_step`, then asserts `oos_test_bestspace_hint_freespace (P) != -1` while P is deallocated.

### R-2 (P3): With the global hash full, withdraw-then-republish can lose a reused page's slot to another publisher
- **Location:** withdraw at 829 → `oos_stats_withdraw_hints` 601–618; republish at 2367 / 2723; capacity check in `oos_stats_add_bestspace` 398–402 (`OOS_BESTSPACE_CACHE_CAPACITY` 1000, process-wide, no eviction).
- **Mechanism:** base updated an existing entry in place (cannot fail on capacity). Head deletes the entry at claim time and re-adds it after the unfix; if a concurrent publisher (e.g. vacuum deletes) refills the freed slot, the republish fails and the file's inserts fall back to allocating a new page per insert while the hash stays full.
- **Attribution:** the starvation itself is pre-existing (a file with no entry when the hash is full already behaves this way in base); the PR adds a slot-loss window to every reusing insert.
- **Impact:** space amplification only, bounded by page size / value size for the affected file until entries are freed.
- **Evidence:** level 3 (storage SR-3, systems O3). A probe (`reviewer-storage-recovery/evidence/probe_sr2_sr3.cpp`, `SaturatedHashReuseLosesSlot`) was written but not run.
- **Suggested direction:** mark the entry "claimed" instead of deleting it; Phase A skips claimed entries, and the republish clears the mark in place.

### R-3 (P3, informational): Header `best[]` entries consumed by an insert are not republished, so after a restart up to 10 pages per file lose their only persistent hint
- **Location:** withdraw at 829 clears `best[]`; inserts republish to the hash only (2367, 2723); `best[]` is otherwise written only by deletes (`oos_stats_update_internal`).
- **Impact:** after a restart the hash is empty and the header sync scan is unreachable in production (see pre-existing O-1), so such a page's remaining space is reused only after another delete touches it. Bounded by `OOS_NUM_BEST_SPACESTATS` (10) per file per restart; reuse efficiency only.
- **Evidence:** level 3 (storage SR-2, systems O1).
- **Suggested direction:** accept and document; republishing to `best[]` would add conditional fixes on the busy header page (the CBRD-28379 exposure).

## Non-blocking observations
- **Failed insert after find drops the reused page's hints (H1).** Executed probe (level 4, `reviewer-systems/evidence/probe-h1.txt`): with the `oos_test_throw_bad_alloc_on_next_oid_publication` seam and no rollback, head leaves `hint_after_failed_insert=-1` and the next insert allocates a new page, while base logic keeps the hint and reuses the page. In the real abort flow `oos_rv_undo_insert` → `oos_rv_delete_chunk` evicts the hint in base too, so the extra loss is limited to failures before the first chunk lands (OOM, `spage_insert` failure). Suboptimal reuse only.
- **PR text:** the body says three tests were added; the diff adds four (`BestspaceDeletedPageHintsAllWithdrawnWhileLatched` came with the second commit) and also modifies `BestspaceFindBestPageConsecutiveCalls`.
- **Asserts not executed:** the `release_gcc_unit` preset defines `NDEBUG`; the new `assert (num_busy < OOS_BESTSPACE_MAX_BUSY_SKIPS)` was checked by path argument (level 3) and by assert-on compiles. gha-ci `build (debug)` passed at head `84804133e7`, which compiles but does not run unit tests.

## Safety facts and effects outside the diff

| Fact | Owner | Source | Level | Result |
|---|---|---|---|---|
| Phase A `mht_get2` cursor walk with `cursor = prev_cursor` after `mht_rem2` never skips, revisits or dangles; the walk is bounded (≤100 removals + ≤16 busy skips + header entry) | concurrency | `memory_hash.c:1587-1626`, `2083-2209`; `oos_file.cpp:655-711` | 4 | Probe compiled the real `memory_hash.c` with project flags: 5 seeds × 20,000 walks, 0 failures; two mutants of the rule fail (11,200 / 3,438). Coordinator replay: same result (`evidence/coord-replay/mht_replay.out`). Limit: loop body transcribed, not linked from `oos_file.cpp`. |
| `assert (num_busy < 16)` holds; lookup terminates | concurrency, systems | `oos_file.cpp:649, 653, 697, 783-784` | 3 | `found_in_hash` is set only when Phase A runs, which requires `num_busy < 16`. |
| Header `best[]` is changed only under the header WRITE latch and marked dirty on the found path | concurrency, systems (shared H2) | `oos_file.cpp:3279-3280, 3349-3350, 3301, 829, 3375` | 3 (+4 via test 3) | Both reviewers independently agree. |
| Lock order: page latch → `bestspace_mutex` (leaf); delete path now fixes the header conditionally with no data page held | concurrency, storage | `oos_file.cpp:1186-1187`, mutex-section scan `reviewer-concurrency/evidence/source_anchors.txt` | 3 | No new wait-for edge; the delete path's nesting is reduced. |
| Early unfix in `oos_delete_chain` and `auto_page_ptr.reset()` in inserts: no use-after-unfix, no double unfix, dirty set before release | systems | `page_buffer.h:64-77`, `page_buffer_util.hpp:27-40`, `oos_file.cpp:3734, 3792, 2365, 2721`; `page_buffer.c:5632-5650` | 3 (+4 OOS delete/reclaim/vacuum suites pass) | Cleared. |
| Inserter publish after unfix cannot name a page about to be deallocated (page holds the inserter's own uncommitted chunk) | concurrency | `oos_file.cpp:1617, 1735` | 3 | Cleared. |
| Recovery does not read hints for correctness; no log record, `RVOOS_*`, or replication item changed | storage-recovery | `oos_file.cpp:3421-3460, 4595-4670`; grep in `reviewer-storage-recovery/evidence/signature_and_wal_check.txt` | 3 | Recovery and HA not affected. |
| Test seam compiles out of product builds | systems | `oos_file.cpp:741-756`; `reviewer-systems/evidence/preprocessed-phaseC.txt` | 4 | 8-variant syntax matrix and 4 real compiles clean; astyle 0 diffs. |
| New tests discriminate | systems | `reviewer-systems/evidence/test-on-base-logic-pertest.txt`, `test-on-hashonly-variant.txt`, control `test-control-relinked-head.txt` | 4 | All 4 new tests fail on base logic; test 3 fails when only the `best[]` withdrawal is removed; control 27/27 pass. |

## Pre-existing issues (not introduced by this PR)
- **O-1:** the header sync scan is unreachable in production: the gate reads `estimates.num_pages` of the real header, which only a sync on a stack `tmp_hdr` writes (3327–3346). Pages with free space but no hint are never rediscovered by a scan.
- **O-2:** the global 1000-entry bestspace hash has no eviction; when full, a file without an entry places one value per page.
- **O-3:** undo of `RVOOS_INSERT` evicts the hint of a page that is still non-empty (4616).
- **O-4:** the not-found path of `oos_find_best_page` changes `best[]` (stale evictions, free-space corrections) but unfixes the header without marking it dirty (3384–3385).
- **O-5:** Phase C reads `er_errid ()` without `er_stack_push` (757); a stale error could misclassify a busy page.

## Coverage and verification

Coverage table: see [Appendix: coverage](#appendix-coverage). Every changed path and identified boundary has an owner and a result. HA was assigned to the storage-recovery reviewer and judged not applicable (no log, replication or protocol change).

Checks actually run (all at pinned head `84804133e7` unless noted; evidence under `reviewer-*/evidence/`):

| Check | Command / method | Result |
|---|---|---|
| Static check | `cubrid-static-check d8ba77aa… 84804133…` | cppcheck 0 new, CPD 0, lizard: `oos_stats_find_page_in_bestspace` CCN 34→41; clang-tidy incomplete in the tool, completed by systems reviewer: 20 findings in the file, none in changed hunks |
| Build | `just build` (release_gcc_unit) | exit 0 |
| `test_oos_bestspace` | `ctest -R '^test_oos_bestspace$'`; plus `--gtest_repeat=100` from a pinned checkout | 27/27; 100 × 27 pass |
| OOS SA suites | ctest, 16 tests | 16/16 |
| OOS in-process server suites | ctest, 9 tests (incl. real vacuum rows/snapshots) | 9/9 |
| OOS misc suites | ctest, 16 tests | 15/16; `test_oos_real_vacuum_latch_timeout_retry` timeout — attributed below |
| Base-logic relink | head tests vs `oos_file.o` with bestspace hunks reverted | 4 new tests fail as intended |
| H1 probe | `oos_insert_many` with bad_alloc seam | head drops hint; base keeps it (see above) |
| mht cursor probe | real `memory_hash.c`, 100,000 walks + 2 mutants | 0 failures; mutants fail; coordinator replay identical |
| Compile matrix | SA/SERVER × unit on/off × NDEBUG on/off | all clean |
| CI (existing) | `cubrid-ci status 8754` at head `84804133e7` | build debug/release, test_medium, test_sql, test_shell, test_sql_by_cci pass; `Check TC PRs` fails (see below) |

**`test_oos_real_vacuum_latch_timeout_retry` hang — not caused by this PR.** The systems reviewer captured the hang with gdb: the test's `flush_log` waits in `logpb_flush_pages` with `flush_lsa == nxio_lsa == prior_lsa`, so it waits for another log append that never comes; no OOS frame is on any stack. This is exactly CBRD-28436, fixed on develop by `0a979baeaf` "[CBRD-28436] Flush the OOS vacuum test log through its last record (#8801)", a test-only change that is **not** an ancestor of this PR's base `d8ba77aa` (it is in the locally rebased branch). The same timeout was recorded in an unrelated PR's verification ([cbrd-28386/verification-report.md](../cbrd-28386/verification-report.md)).

**`Check TC PRs` (TC Merge Gate) failure — stale, not a code issue.** The run on 2026-11-30 failed with "TC changes are not on TC develop yet". Now `compare develop...tc/pr-8754` shows 0 changed files in both `cubrid-testcases` (#4463) and `cubrid-testcases-private-ex` (#5164), which the gate treats as "holds nothing develop lacks". A re-run of the check should pass; the TC PRs follow the testcase lifecycle (closure at final merge).

**Limitations**
- R-1, R-2 and R-3 are source-only (level 3); their probes were not run.
- No debug-preset execution of the new asserts.
- SQL, concurrent-insert, crash-recovery and update-reuse OOS tests that need a database service were not run locally; gha-ci suites passed at the pinned head.
- **Environment drift during the review:** at 02:09 KST another actor rebased the local `CBRD-28378` worktree onto `origin/develop` (now `5af9abbeaa`, not pushed) and rebuilt the build directory. Evidence was classified: pinned-consistent runs finished before 02:12:56 KST; later runs are labeled and excluded. The PR's +/- lines are unchanged by that rebase (context-free patch-id `80dcd849714ca9f47b9689d6f941ab33e5f12455` matches), but the PR is currently `CONFLICTING`, so the pushed rebased head will be a new snapshot. A short delta check of `oos_delete_chain` against develop's new fault-injection hooks is advisable when it is pushed.

## Dropped candidates
- Concurrency: 7 hypotheses rejected with evidence (cursor dangling, assert overflow, header latch, deadlock via condition wait, inserter publish vs reclaim, double unfix, test seam in production).
- Storage-recovery: 6 rejected (deadlock from `oos_stats_update` signature change, early unfix, cursor walk, multi-chunk/batch publish gaps, header I/O, performance regression).
- Systems: 0 product defects; O4–O7 folded into observations above. The hang was re-attributed to CBRD-28436 by the coordinator.
- Duplicates merged: C1 = SR-1 = O2 → R-1; SR-3 = O3 → R-2; SR-2 = O1 → R-3.

## Budget accounting
- Mode: bounded (no user absolute budget); pstack budget `large (xhigh)`. No hard cap enforced; per-reviewer targets were prompt-level.
- Agents: 3 (concurrency: opus xhigh, ~12 min wall, ~211k subagent tokens; storage-recovery: opus xhigh, ~11 min, ~198k tokens; systems: sonnet xhigh, ~38 min, ~476k tokens). No retries or continuations.
- Coordinator: scope pinning, CI and TC gate inspection, probe replay, hang attribution, adjudication and publication; usage not measured.
- Targets met (all reviewers within their wall-time targets). Account-level usage attribution unavailable.

## Artifacts
- Reviewer reports, probes and raw logs stay in the local run directory (not published): `/home/vimkim/gh/cb/.reviews/pr-8754-20261201-0148/` — `manifest.md`, `coverage.md`, `report.md`, `patch.diff`, `static-check.md`, `reviewer-*/report.md`, `reviewer-*/evidence/`, `evidence/coord-replay/`.

## Appendix: coverage

| Hunk / invariant | Primary | Secondary | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `oos_stats_find_page_in_bestspace` Phase A: `mht_get2` cursor walk + `prev_cursor` restore (H3) | concurrency | systems | Real `memory_hash.c` probe, 100k walks + 2 mutants; coordinator replay | Correct (level 4) | none |
| `busy_vpids` skip, Phase A disable at 16, `assert` (H5) | concurrency | systems | Path argument; unit test `BestspaceBusyHintTriedOncePerLookup` | Holds (level 3–4) | optional debug-preset run |
| Phase C test seam (`#if CUBRID_UNIT_TEST_ENABLED`) | systems | concurrency | Preprocessed output; 8-variant syntax + 4 real compiles; astyle | Clean (level 4) | none |
| `oos_stats_withdraw_hints` header `best[]` latch + dirty (H2) — SHARED | concurrency (opus) | systems (sonnet) | Independent source traces; test 3 reads header back | Both: holds (level 3–4) | none |
| Hint withdrawn on reuse, lost if insert fails (H1) — SHARED | storage-recovery (opus) | systems (sonnet) | Path tables from both; executed probe (systems) | Suboptimal reuse only (level 4 for no-rollback case) | none |
| Insert publish after unfix (`auto_page_ptr.reset()`) | systems | concurrency | `page_buffer_util.hpp`; compiles; suites | Cleared (level 3–4) | none |
| `oos_delete_chain` early unfix + `oos_stats_update` signature (H4) | systems | storage-recovery | Exit-path enumeration; delete/reclaim/vacuum suites | Cleared (level 3–4) | none |
| Delete publish after unfix vs growth reclaim | concurrency | storage-recovery, systems | Schedules from all three | R-1 (P3, level 3, not run) | optional seam test |
| Hash capacity + withdraw-then-republish | storage-recovery | systems | Source + unrun probe | R-2 (P3, level 3) | optional probe run |
| Header `best[]` not republished by inserts | storage-recovery | systems | Source | R-3 (P3, informational) | document |
| New page not published in `oos_find_best_page`; packing of concurrent inserts | storage-recovery | concurrency | S1/S3 path argument; author measurement (1501 pages) | Holds (level 3) | none |
| Latch order (header/data/mutex) | storage-recovery | concurrency | Acquisition table; mutex-section scan | No new edge (level 3) | none |
| Recovery / WAL / vacuum interaction | storage-recovery | — | `oos_rv_*` and logging grep | Not affected (level 3) | none |
| HA | storage-recovery | — | No log/replication/protocol change | Not applicable | none |
| `unit_tests/oos/test_oos_bestspace.cpp`, `oos_file.hpp` test hooks | systems | — | ctest 27/27, ×100; base-logic relink | Tests discriminate (level 4) | none |
| OOS test suites | systems | coordinator | ctest SA 16/16, server 9/9, misc 15/16 | `latch_timeout_retry` timeout = CBRD-28436 (fixed on develop by 0a979baeaf, not in base) | none for this PR |
| TC Merge Gate failure | coordinator | — | gate log; `compare develop...tc/pr-8754` = 0 files in both TC repos | Stale; re-run should pass | re-run check (author action) |

Shared challenges: H2 (concurrency/opus vs systems/sonnet) — independent agreement. H1 (storage-recovery/opus vs systems/sonnet) — independent agreement; systems added execution evidence.

Not covered: debug-assert execution; DB-service OOS tests locally (gha-ci suites passed at head); R-1/R-2/R-3 execution.
