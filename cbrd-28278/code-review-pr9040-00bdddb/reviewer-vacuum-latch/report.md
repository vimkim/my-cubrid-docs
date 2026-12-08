# Vacuum and heap-header latch review: CUBRID PR #9040 (CBRD-28278)

(Saved verbatim by the coordinator from the reviewer's final text. Reviewer: opus, effort xhigh.)

I found no defects in either assigned area. Both invariants hold by complete path arguments at the pinned head (evidence level 3). Nothing has been run yet: you own the build and tests, so level-4 evidence is pending your replay of R1 below.

## Pinned identity
- Repo `/home/vimkim/gh/cb/CBRD-28278-pr-9040`. `git rev-parse HEAD` = `00bdddbcacdda69da8f566e5176abf3104e8acd6`, which matches the pin. The tree was clean.
- Comparison: `e228a2a9d0..00bdddbcac`.
- `gh-pr-info` returned PR #9040, OPEN, head `CBRD-28278`, base `develop`, headRefOid equal to the pinned head.
- Instructions loaded: worktree `AGENTS.md` and `/home/vimkim/my-cubrid/CUBRID.md`. There is no `AGENTS.user.md`.
- I wrote no source files, built nothing, ran no tests and spawned no agents.
- Evidence saved in `/home/vimkim/.local/state/cubrid-code-review/runs/pr-9040-00bdddbcac-a1/reviewer-vacuum-latch/evidence/`:
  - `a-can_vacuum-oos_vfid-readers.txt`
  - `b-heap_oos_find_vfid-callers.txt`
  - `c-base-test-arity.txt`

## Inspected paths
- **`src/query/vacuum.c` (head):**
  - `vacuum_heap_page`: 1679-2030
  - `vacuum_heap_prepare_record`: 2048-2344
  - `vacuum_heap_prepare_oos_vfid`: 2360-2410
  - `vacuum_heap_record_insid_and_prev_version`: 2421-2585
  - `vacuum_heap_record`: 2596-2800
  - `vacuum_rv_redo_vacuum_heap_page`: 3024-3125
  - Base versions of the same functions via `git show e228a2a9d0:`
- **`src/query/vacuum_oos.cpp`:** 80-150 (`vacuum_oos_find_vfid_for_heap_record`, `vacuum_oos_report_missing_oos_file`)
- **`src/transaction/mvcc.c`:** 321-374 (`mvcc_satisfies_vacuum`)
- **`src/storage/heap_file.c`:**
  - 15037-15198 (`heap_oos_find_vfid_internal` and its two wrappers)
  - 6000-6035 and 6125-6150 (writers that reset the header's `oos_vfid`)
- **`src/storage/page_buffer.c`:** 6964-7135 (`pgbuf_latch_bcb_upon_fix` grant rules)
- **Callers of `heap_oos_find_vfid*`:**
  - `src/transaction/locator_sr.c`: 7216
  - `src/storage/heap_oos.cpp`: 923-945 and 297
  - `heap_file.c`: 15380-15421
  - `src/storage/file_manager.c`: 12796-12815
  - `oos_file.cpp`, `btree_sort.c`, `vacuum_oos.cpp`
- **Unit tests:**
  - `unit_tests/oos/test_oos_real_vacuum_server.cpp`: 1024-1140, 1270-1500, 1634-1850, 2288-2310
  - `unit_tests/oos/test_oos_server.cpp`: 1896-1961
  - `unit_tests/oos/CMakeLists.txt`: 387-465

## Invariants and safety facts

### A1. `vacuum_heap_page` reads `helper.can_vacuum` only when it equals what the base code would compute from the same `mvcc_header`
Evidence level 3.
- `mvcc_satisfies_vacuum` depends only on `(rec_header, oldest_mvccid)`; its only side effect is a perfmon counter (mvcc.c:321-374).
- `vacuum_heap_page` reads `can_vacuum` only in the `REC_RELOCATION`/`REC_HOME`/`REC_BIGONE` arm (vacuum.c:1837-1856), and only after `prepare` returned `NO_ERROR`. Error returns go to `end` without reading it (1817-1832).
- Every pass through `retry_prepare` resets it to `CANNOT_VACUUM` (2066). Each return of `vacuum_heap_prepare_record`:
  - **Slot is NULL** (2074): returns `REC_MARKDELETED`. The default arm does not read `can_vacuum`.
  - **`REC_RELOCATION`:**
    - Error returns at 2092, 2128, 2147, 2157, 2173, 2181 and 2191.
    - Reversed-order forward fix: `goto retry` (2163), which resets and recomputes.
    - Otherwise it computes from the NEWHOME header right after `or_mvcc_get_header` (2185).
    - If the result is `REMOVE`, the OOS lookup either returns without releasing pages (header unchanged), returns an error, or releases pages and does `goto retry` (2195).
    - The `NO_ERROR` return at 2198 therefore carries f(final header).
  - **`REC_BIGONE`:**
    - The `goto retry` for the overflow-VFID lookup (2240) happens before the header is read.
    - Error returns at 2226, 2236, 2253, 2267 and 2277.
    - It computes at 2279 from the header just read, then breaks to 2343.
  - **`REC_HOME`:** same structure as `REC_RELOCATION`. It computes at 2310; `goto retry` at 2320; break.
  - **Default** (`REC_MARKDELETED`, `REC_DELETED_WILL_REUSE`, `REC_ASSIGN_ADDRESS`, `REC_MVCC_NEXT_VERSION`, …): `CANNOT_VACUUM`, which is never read.
- Nothing writes `helper.mvcc_header` between `prepare` returning and the switch.
- Base computed f(`helper.mvcc_header`) at base vacuum.c:1843 from the same final header, so the values are identical.

### A2. No missed `REMOVE` and no `REMOVE` without the OOS VFID
Evidence level 3.
- The lookup is skipped for a `REMOVE` record only when `oos_header_waited` is true. That flag is set only by an earlier authoritative, waited lookup in the same call (2360-2400), so `helper.oos_vfid` is already final.
- When `vacuum_heap_record` runs, `has_oos` (2628) sees the same `oos_vfid` that base would have seen.
- `threshold_mvccid` is fixed for the job. A deleter that commits while pages are released gets `delid >= threshold`, so a record cannot become `REMOVE` across a retry. Even if it did, the recompute would run the lookup, because `waited` is still false.

### A3. `DELETE_INSID_PREV_VER` and `CANNOT_VACUUM` never need the OOS VFID
Evidence level 2-3.
- All readers of `oos_vfid` in `vacuum.c` (saved in `a-can_vacuum-oos_vfid-readers.txt`):
  - 2366-2406: the `prepare_oos_vfid` lookup itself.
  - 2628, 2696, 2768: inside `vacuum_heap_record`, which asserts `REMOVE` at 2601.
  - 2020-2021: the end-of-page reclaim. It runs only if `oos_emptied_pages` is non-empty, and only `vacuum_heap_record` fills that.
- `vacuum_heap_record_insid_and_prev_version` (2421-2585) rewrites only the MVCC header, then logs `RVVAC_HEAP_PAGE_VACUUM` or `RVVAC_REMOVE_OVF_INSID`.
- The insert-ID redo (3090-3125) rebuilds only the header. No OOS is touched in either direction.

### A4. A stale `helper.oos_vfid` cannot be used
Evidence level 3.
- `oos_vfid` is reset per `vacuum_heap_page` call (1723). All objects on a page belong to one heap (debug assert at 1706-1711).
- The header's `oos_vfid` is reset only by heap reuse (heap_file.c:6026) and removed only with the heap file (6136). Both need exclusive class locks.
- The PR caches the same per-heap value as base, and now from fewer records.

### A5. The latch-order rule (wait for the heap header only with no heap page held) is preserved and still tested
Evidence level 3; the test needs execution.
- The only wait remains in `prepare_oos_vfid`: a nowait lookup, then unfix forward and home (2375-2379), then an unconditional lookup.
- The PR only removes calls to it.
- `VacuumWaitsForHeapHeaderWithoutHoldingLastPage` now deletes the OOS row (1068-1075) and keeps an anchor row so the page is not removed. It still asserts:
  - vacuum queues on the header
  - `last_page_free`
  - the real allocator finishes
  - the row is removed and its OOS value reclaimed
- The live-row case, which no longer waits at all, is covered by the new `LiveOosRowInsidVacuumDoesNotWaitForHeldHeapHeader` (2288-2310). It also keeps the "live OOS value not lost" check.
- In debug builds with fault injection 800000, base would produce a deferral for that test, so it tells base and head apart.
- **Conclusion:** coverage is not weakened. Only the `REC_HOME` variant waits in that test, as in base; the relocation variant is covered through deferral by `RelocatedRowOosReclaimedAfterHeaderLookupFailure`.

### B1. `heap_oos_find_vfid_internal`: the path without create and the conditional path are unchanged
Evidence level 2.
- Base: `mode = docreate ? WRITE : READ` (base heap_file.c:15064). The only docreate=true entry is `heap_oos_find_vfid` with `UNCONDITIONAL` (15182).
- `_nowait` passes docreate=false with `CONDITIONAL` (15197): a conditional READ in both base and head.
- No caller can reach a conditional WRITE (saved in `b-heap_oos_find_vfid-callers.txt`). The docreate=true callers are `locator_sr.c:7216` and `heap_oos.cpp:940`.

### B2. No new deadlock exposure
Evidence level 3.
- Grant rules at page_buffer.c:7046-7135:
  - A non-holder requesting READ blocks only if the page is WRITE-latched or has waiters.
  - A non-holder requesting WRITE always blocks unless the page is idle.
- So the set of holders that can block a READ request is a subset of those that can block a WRITE request, with the same held page set H.
- The second (WRITE) wait happens only when the OOS file is absent and is exactly the base wait.
- Re-entrant holders: if the thread already holds the header READ, base's WRITE request hit `assert_release` (7006-7013). Head grants the READ, which is strictly better.

### B3. The window between unfix and refix is safe
Evidence level 3.
- After `pgbuf_unfix_and_init` (15088), `pgptr` is NULL, so a failed refix (15089-15092) exits with no double unfix and with `er` set (unconditional).
- Under WRITE the code re-peeks `heap_hdr` (15098-15103) and rechecks (15104-15109) before `log_sysop_start` (15112), so it never uses the stale pointer.
- Two creators T1 and T2: both see NULL under READ. T1 gets WRITE and creates the file in a sysop. T2 gets WRITE, sees non-NULL and copies it. Exactly one file is created.
- No log record is written between unfix and refix.
- The `RVHF_STATS` undo/redo inside the sysop is identical to base (15131-15140).
- Every path, including exits after `log_sysop_abort`, unfixes at `end` (15158-15161).

### B4. No caller relied on WRITE for extra serialization
Evidence level 2.
- Both docreate=true callers drop the latch on return before `oos_insert` / `oos_insert_many`.
- Concurrent removal of the OOS file needs exclusive class locks, which inserters' IX locks exclude.
- The TDE apply path (file_manager.c:12796-12815) uses docreate=false.

### Recovery
- Item A adds, removes and reorders no log records.
- Item B's crash-atomicity is the unchanged sysop.
- Abort and restart behaviour equals base for both.

## Actor schedules tried (all rejected)
- **S1. Missed `REMOVE` through `REC_RELOCATION` reversed fix:** the vacuum worker releases home, a deleter commits, then the retry. The deleter's ID is at or above the threshold, so the result is `CANNOT_VACUUM` as in base. If it were `REMOVE`, the recompute would run the lookup, since `waited` is false.
- **S2. Wrong `REMOVE`:** the vacuum worker waits on the header with pages released. Another worker removes the row and an inserter reuses the slot. The retry recomputes on the new record and gets `CANNOT_VACUUM`.
- **S3. Stale VFID across objects on one page:** same heap means same immutable VFID (A4).
- **S4. Double OOS file creation from two inserters:** prevented by the WRITE recheck (B3).
- **S5. Inserter holding a heap page waits for the header READ while an allocator holds the header and waits for that page:** the same cycle already exists with base's WRITE request. Head adds no new cycle (B2).
- **S6. Vacuum worker against an inserter that is creating the file:** the header is now WRITE-latched only during creation, so the nowait lookup fails less often. Creation never needs the vacuum worker's heap page.
- **S7. Perf counters:** `mvcc_satisfies_vacuum` now runs once per retry pass, so `PERF_SNAPSHOT_SATISFIES_VACUUM` counters can count a record more than once. This is statistics only, not a defect.

## Candidate findings
None at P0-P2.

Observations, not defects:
- **O1 (P3, diagnostic coverage):** `vacuum_oos_report_missing_oos_file` (vacuum_oos.cpp:139, `assert(false)` in debug) no longer fires for records that are not `REMOVE` but carry the OOS flag on a heap with no OOS file. A wrongly set flag on a live row is now caught only when it is removed or read. This is a side effect of skipping the lookup on purpose. No action needed unless the debug-time detection should be kept.
- **O2 (unrelated old defect, fixed by the PR):**
  - At the merge base, `test_oos_real_vacuum_server.cpp` calls `heap_alloc_new_pages` with 5 arguments (base lines 1048, 1096, 1431).
  - Base `heap_file.h:886` declares 6 parameters with no default, introduced by f4c1a82107/CBRD-27761. So that test file did not compile at base.
  - The PR fixes it by adding `NULL`. A base run that tells base and head apart therefore needs the head test file.
  - Saved in `c-base-test-arity.txt`.
- **O3 (latent, unreachable):** a future docreate=true call with `CONDITIONAL` could fail the second, WRITE fix after the READ succeeded, without setting `er`. The function is static and no wrapper makes that call.

## Unverified risks and the cheapest decisive check
- **R1. Execution evidence for A5, B1 and B2 (raises evidence to level 4).** Run against the coordinator's build, with installed artifacts and the `OOS_DB` fixture prepared as your workflow requires:
  ```
  cd /home/vimkim/gh/cb/CBRD-28278-pr-9040 && direnv exec . ctest --test-dir build_preset_debug_gcc --no-tests=error --output-on-failure \
    -R '^(test_oos_server|test_oos_real_vacuum_snapshots|test_oos_real_vacuum_latch_timeout|test_oos_real_vacuum_latch_timeout_retry|test_oos_real_vacuum_rows)$' \
    2>&1 | tee /home/vimkim/.local/state/cubrid-code-review/runs/pr-9040-00bdddbcac-a1/reviewer-vacuum-latch/evidence/ctest-vacuum-latch.txt; echo "exit=${PIPESTATUS[0]}"
  ```
  Expected: all pass, specifically:
  - `VacuumWaitsForHeapHeaderWithoutHoldingLastPage`
  - `LiveOosRowInsidVacuumDoesNotWaitForHeldHeapHeader`
  - `FindVfidWithCreateDoesNotBlockOnReadLatchedHeaderWhenOosExists`
- **R2 (optional). Show the new tests tell base and head apart.** In a scratch worktree at `e228a2a9d0`, check out these three files from `00bdddbcac`:
  - `unit_tests/oos/test_oos_real_vacuum_server.cpp`
  - `unit_tests/oos/test_oos_server.cpp`
  - `unit_tests/oos/CMakeLists.txt`

  Then build and run `test_oos_real_vacuum_latch_timeout`. Expect `LiveOosRowInsidVacuumDoesNotWaitForHeldHeapHeader` to fail on base with deferrals > 0. Also expect `test_oos_server` `FindVfidWithCreate...` to time out on base.
- **R3. Test time limit.** `test_oos_real_vacuum_latch_timeout` now runs 5 cases under `TIMEOUT 60` (CMakeLists.txt:439-465). The decisive check is the elapsed time in the R1 output; a value near 60 s means a flaky-timeout risk.

## Coverage and budget
- Coverage: **complete** for items A and B at source level (evidence level 3). Execution (level 4) is pending your replay of R1.
- Budget: within the bounded envelope, one pass, no subagents, no build or test runs. I stopped once every assigned invariant had a complete path argument.
