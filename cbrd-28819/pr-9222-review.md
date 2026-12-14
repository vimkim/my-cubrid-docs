# Code review: CUBRID/cubrid#9222 (CBRD-28819)

Review goal: Option-A minor/Greptile cleanup verification of [CUBRID/cubrid#9222](https://github.com/CUBRID/cubrid/pull/9222) at pinned head `bc6b9834446963ff63fe3f3e5194c760ed9038b3` (ticket [CBRD-28819](https://jira.cubrid.org/browse/CBRD-28819)), inspecting the incremental delta `90903b807b640a2394e4fb4e6b08704babc0f6c1..bc6b9834446963ff63fe3f3e5194c760ed9038b3` on top of the prior full review at `90903b807b`, plus any changed files in linked testcase PRs (`tc/pr-9222`).

**Most consequential result:** no confirmed `P0`, `P1`, `P2`, or new `P3` defects in the incremental delta or the full PR at `bc6b9834446963ff63fe3f3e5194c760ed9038b3`. All six non-blocking `P3` items (`M-1`–`M-6`) from the `90903b807b` review and both Greptile review comments (`P1` on `RVES_NOTIFY_VACUUM` / `es_delete_file`, `P2` on CTest timeout splitting) were cleanly addressed. The rebuilt `debug_gcc_unit` focused OOS vacuum `ctest` suite passed **10/10 (100%) in `77.09 s`** (each individual `narrow_retry` target finished in `4.30`–`16.31 s` under `TIMEOUT 60`), `cubrid-static-check` (`7f707af0ce..bc6b983444`) reported `0` new issues, and `release_gcc` (`-DNDEBUG -Werror`) compiled both `SA_MODE` and `SERVER_MODE` cleanly. Both linked `tc/pr-9222` PRs (`#5057`, `#5804`) remain empty (`0` changed files).

## Verdict and follow-up

| Item | Engine #9222 | TC #5057 (`cubrid-testcases`) | TC #5804 (`cubrid-testcases-private-ex`) |
|---|---|---|---|
| Verdict | `no-confirmed-findings` | Not applicable (0 changed files) | Not applicable (0 changed files) |
| Confirmed findings (`P0`–`P2`) | 0 | 0 | 0 |
| Non-blocking minor notes (`P3`) | 0 remaining (`M-1`–`M-6` resolved) | 0 | 0 |
| Follow-up review required | **no** | **no** | **no** |
| Formal GitHub review | Not submitted (self-review: PR author is `vimkim`) | — | — |

Follow-up is **not** required: every engine, concurrency, recovery, and test-harness change in `90903b807b..bc6b983444` was verified by the `Delta Verification Specialist` and coordinator build/test execution, all 5 `github-checks/*` lint checks and `Greptile Review` passed on `bc6b983444`, and no unverified material risk remains.

## Pinned identity

| Field | Engine | Public TC | Private TC |
|---|---|---|---|
| Repository | `CUBRID/cubrid` | `CUBRID/cubrid-testcases` | `CUBRID/cubrid-testcases-private-ex` |
| PR | [#9222](https://github.com/CUBRID/cubrid/pull/9222) (`Draft`, author `vimkim`) | [#5057](https://github.com/CUBRID/cubrid-testcases/pull/5057) (`Draft`, `tc/pr-9222`) | [#5804](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5804) (`Draft`, `tc/pr-9222`) |
| Base (`develop`) | `b983c7b38676e1e2191b2881a6f4a74aa8053345` | `246605241ebcfc8fbd72559ee00b09be52584eae` | `776043e8333b671d060cb21371b1e93ea149a525` |
| Merge base | `7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e` | — | — |
| Previous head | `90903b807b640a2394e4fb4e6b08704babc0f6c1` | — | — |
| Current head | `bc6b9834446963ff63fe3f3e5194c760ed9038b3` | `2777216dba6036d749aaccaa4680b0a5374937f2` | `ae3c728a66504edf4707ef1e5d18bebd0a4354d6` |
| Full comparison | `git diff 7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e bc6b9834446963ff63fe3f3e5194c760ed9038b3` | `gh pr diff 5057` (`0` bytes) | `gh pr diff 5804` (`0` bytes) |
| Delta comparison | `git diff 90903b807b640a2394e4fb4e6b08704babc0f6c1 bc6b9834446963ff63fe3f3e5194c760ed9038b3` | — | — |
| Patch SHA-256 | Full: `1d23e77829e1e63129b29016b93e160c182a1b000885fa4f3ae60949aaaa680e` / Delta: `be53faa42c050373e22a63e950cd678a0135b9e38df537bc671fe3b48eabca55` | empty | empty |
| Files changed | Full: 5 files (`+1280 / -38`) / Delta: 4 files (`+425 / -59`) | 0 | 0 |

Snapshot time: 2026-12-15 (Asia/Seoul). Neither diff contains renames, binaries, or submodule pointer changes.

## What changed in `90903b807b..bc6b983444`

1. **[`src/query/vacuum.c`](https://github.com/CUBRID/cubrid/blob/bc6b9834446963ff63fe3f3e5194c760ed9038b3/src/query/vacuum.c)** (`+4 / -1`):
   - Strengthens the `VACUUM_LOG_BLOCKID` compile-time check to `static_assert (std::is_same<VACUUM_LOG_BLOCKID, vacuum_oos_retry_filter::blockid_type>::value, "blockid type");` with `#include <type_traits>` (`vacuum.c:71, 487`, resolving `M-5`).
   - Calls `vacuum_Oos_retry_filter.clear ();` in `vacuum_stop_master ()` after worker threads and `vacuum_Master_daemon` have stopped and before `vacuum_Is_booted = false;` (`vacuum.c:1501`, resolving `M-6` for `SA_MODE` early-abort symmetry).
   - Sets `can_narrow = false;` when `es_delete_file (es_uri) != NO_ERROR` in `RVES_NOTIFY_VACUUM` (`vacuum.c:4048`, addressing Greptile `P1`): if a LOB deletion failure coincides with an OOS deferral in the same block, the block falls back to a full-block rerun so `RVES_NOTIFY_VACUUM` is retried; on a normal block without OOS deferral, `vacuum_complete = true` completes the block in one pass (including post-crash `ENOENT`).
2. **[`unit_tests/oos/CMakeLists.txt`](https://github.com/CUBRID/cubrid/blob/bc6b9834446963ff63fe3f3e5194c760ed9038b3/unit_tests/oos/CMakeLists.txt)** (`+29 / -9`):
   - Splits `test_oos_real_vacuum_narrow_retry` into 5 individual `TIMEOUT 60` CTest targets (`test_oos_real_vacuum_narrow_retry_heap`, `_notify`, `_two_heaps`, `_dropped_heap`, and `_reclaim_fault`, `CMakeLists.txt:496-529`, addressing `M-3` and Greptile `P2`), each registered with `FIXTURES_REQUIRED OOS_DB`, `RUN_SERIAL TRUE`, and `CUBRID_ER_LOG_VACUUM=4249`.
3. **[`unit_tests/oos/test_oos_vacuum_retry_filter.cpp`](https://github.com/CUBRID/cubrid/blob/bc6b9834446963ff63fe3f3e5194c760ed9038b3/unit_tests/oos/test_oos_vacuum_retry_filter.cpp)** (`+26 / -3`):
   - Adds the `M-4` boundary assertions: `get_heaps` overwriting a pre-populated `out` vector (`lines 89-92`), `on_vacuumed(777)` as a no-op on an untracked block (`lines 113-115`), and `InvalidOnDeferredDoesNotOverwriteExistingOrTrackNewBlock` verifying empty, null-VFID, and `> MAX_HEAPS_PER_BLOCK` rejections on both untracked and already-tracked blocks (`lines 122-155`).
4. **[`unit_tests/oos/test_oos_real_vacuum_server.cpp`](https://github.com/CUBRID/cubrid/blob/bc6b9834446963ff63fe3f3e5194c760ed9038b3/unit_tests/oos/test_oos_real_vacuum_server.cpp)** (`+366 / -46`):
   - Adds `has_narrow_retry_vacuum_logs ()` `GTEST_SKIP ()` guard (`lines 1395-1403`) across all 5 narrow-retry tests (`M-3`).
   - Adds `scope_exit` cleanup guards for `PGBUF_WATCHER` latches, scan caches, auxiliary heaps/indexes, and `xtran_server_commit` across all 5 tests (`M-2`).
   - Tightens per-test `wait_for_vacuum` upper bounds to `45`–`50 s` inside `TIMEOUT 60` (`M-3`, Greptile `P2`).
   - Updates `DroppedDeferredHeapCompletesBlockAndClearsFilter` (`lines 2626-2652`) to end the scan cache before releasing the header latch and assert both `"rerun block ... for 1 deferred heap(s)."` and `"Skip vacuuming based on ... in file ..."` (`M-1`).
   - Adds `OosRealVacuumReclaimFaultNarrow.ReclaimDeferralRerunSkipsUnrelatedHeapAndBtree` (`lines 2969-3120`) verifying `ER_VACUUM_OOS_RECLAIM_DEFERRED` narrowing end-to-end (`M-3`).

## Confirmed findings

None (`P0`: 0, `P1`: 0, `P2`: 0).

## Disposition of prior `P3` notes (`90903b807b`) and Greptile comments

| ID | Origin | Resolution at `bc6b983444` | Verification |
|---|---|---|---|
| `M-1` | Prior review `P3` | Fixed in `test_oos_real_vacuum_server.cpp:2626-2652` | `test_oos_real_vacuum_narrow_retry_dropped_heap` passed in `4.30 s` |
| `M-2` | Prior review `P3` | Fixed via `scope_exit` guards in all 5 narrow-retry tests | Inspected latch-unfix order & `pgbuf_remove_watcher` nulling; 5/5 tests passed |
| `M-3` | Prior review `P3` | Fixed (`GTEST_SKIP()`, `OosRealVacuumReclaimFaultNarrow`, 5 split CTest entries) | `ctest` 5/5 new targets passed (`4.30`–`16.31 s` each) |
| `M-4` | Prior review `P3` | Fixed in `test_oos_vacuum_retry_filter.cpp:89-155` | `test_oos_vacuum_retry_filter` passed 7/7 (`0.02 s` CTest / `4 ms` GTest) |
| `M-5` | Prior review `P3` | Fixed via `std::is_same` `static_assert` in `vacuum.c:71, 487` | Compiled cleanly in `debug_gcc_unit` and `release_gcc` (`-Werror`) |
| `M-6` | Prior review `P3` | Fixed via `vacuum_Oos_retry_filter.clear ()` in `vacuum_stop_master()` (`vacuum.c:1501`) | Worker-shutdown ordering verified across `boot_sr.c` & `vacuum.c` |
| Greptile `P1` | `vacuum.c:9752` | Fixed via `can_narrow = false;` in `RVES_NOTIFY_VACUUM` (`vacuum.c:4048`) | Verified non-deferral completion & OOS-deferral fallback; no `ENOENT` loop |
| Greptile `P2` | `unit_tests/oos/CMakeLists.txt` | Fixed via 5 per-test `TIMEOUT 60` targets & `45`–`50 s` `wait_for_vacuum` caps | All 5 targets passed in `4.30`–`16.31 s` under `debug_gcc_unit` |

## Safety facts and effects outside the diff

The core safety facts `S1`–`S6` established at `90903b807b` remain unchanged and valid at `bc6b983444`, with two delta additions:

| # | Delta safety fact | Owner | Pinned evidence | Level |
|---|---|---|---|---|
| `S7` | **`es_delete_file` error fallback (`can_narrow = false`):** Setting `can_narrow = false` on `es_delete_file (es_uri) != NO_ERROR` (`vacuum.c:4048`) only prevents narrowing when an OOS deferral also interrupts the same block (`vacuum.c:9749`). On blocks with no OOS deferral, `vacuum_complete = true` finishes the block normally (`vacuum.c:4123, 4152`), so post-crash `ENOENT` never causes a retry loop and `es_uri` is unconditionally freed (`vacuum.c:4055`). | Delta Verification Specialist | `vacuum.c:4041-4056, 4123, 4152, 9733-9754`, `es_posix.c:606-627` | 3 |
| `S8` | **`vacuum_stop_master` clear ordering:** `vacuum_Oos_retry_filter.clear ()` (`vacuum.c:1501`) executes after `vacuum_stop_workers()` joins all worker threads (`boot_sr.c:2851, 3170`), after `vacuum_Master_daemon` destruction (`vacuum.c:1483-1488`), and before `vacuum_Is_booted = false;` (`vacuum.c:1502`), covering `SA_MODE` early aborts cleanly. | Delta Verification Specialist | `vacuum.c:1152, 1445-1503`, `boot_sr.c:2851-2856, 3170-3213` | 3 |

## Coverage and verification

Full per-file matrix and command log: [pr-9222-review-coverage.md](pr-9222-review-coverage.md).

Summary of executed checks at `bc6b983444`:
- **`cubrid-static-check` (`7f707af0ce..bc6b983444`)**: exit `0` — `0` new cppcheck findings, `0` new clang-tidy findings, `0` new code clones, `0` complexity flags (`15 s`).
- **`debug_gcc_unit` configure, build, install & focused OOS vacuum `ctest`**: exit `0` — **10/10 passed (100%)** in `77.09 s` (`oos_setup_db` `14.44 s`, `test_oos_real_vacuum_latch_timeout` `18.52 s`, `test_oos_real_vacuum_narrow_retry_heap` `16.31 s`, `test_oos_real_vacuum_narrow_retry_notify` `6.29 s`, `test_oos_real_vacuum_narrow_retry_two_heaps` `6.33 s`, `test_oos_real_vacuum_narrow_retry_dropped_heap` `4.30 s`, `test_oos_real_vacuum_narrow_retry_reclaim_fault` `4.31 s`, `test_oos_real_vacuum_reclaim_fault` `6.28 s`, `oos_cleanup_db` `0.29 s`, `test_oos_vacuum_retry_filter` `0.02 s`).
- **`release_gcc` (`-DNDEBUG -Werror`) incremental build**: exit `0` — `[69/69]` targets built cleanly, including both `sa/CMakeFiles/cubridsa.dir/__/src/query/vacuum.c.o` (`SA_MODE`) and `cubrid/CMakeFiles/cubrid.dir/__/src/query/vacuum.c.o` (`SERVER_MODE`).
- **GitHub PR lint & review checks**: `Greptile Review` and all 5 `github-checks/*` (`code-style`, `cppcheck`, `license`, `memory-monitor-check`, `pr-style`) passed on `bc6b983444`.

## Unverified risks and rejected candidates

- **Verification limits:** Coordinator executed the 10 focused OOS vacuum CTest targets (`debug_gcc_unit`) and `release_gcc` compilation (`-DNDEBUG -Werror`) rather than all 93 OOS tests or `release_gcc_unit` execution; full SQL/medium/shell regression suites remain for CI (`gha-ci`).
- **Pre-existing `NDEBUG` edge case (unchanged from `90903b807b`):** Inside `vacuum_heap_page` (`vacuum.c:1912-1929`), an unexpected `assert_release (false)` error in `NDEBUG` continues to the next object on the same page and overwrites `error_code` if later objects succeed; on an OOS-deferred block, that object is not incidentally retried.

## Budget accounting

- **Mode:** Bounded (delta verification round; no hard spending cap enforced by the harness).
- **Agents:** 1 `Delta Verification Specialist` subagent (`research`, `inherit` / `Gemini 4 Neon High`), plus coordinator static checks, `debug_gcc_unit` build/install/`ctest`, and `release_gcc` build verification.
- **Targets & status:** Completed within scope; zero retries or escalations needed. Token/credit consumption per subagent is not separately metered by the harness.

---

## Previous snapshot (`90903b807b640a2394e4fb4e6b08704babc0f6c1`)

The initial full review of PR #9222 at `90903b807b640a2394e4fb4e6b08704babc0f6c1` (base `b983c7b38676e1e2191b2881a6f4a74aa8053345`, merge base `7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e`, patch SHA-256 `7f0285cdfb0f189e5d04d09f6a8fae582117315b82081150ab6f2fc9a0aea1d6`, 2026-12-14) returned `no-confirmed-findings` (`0` `P0`/`P1`/`P2`, `6` non-blocking `P3` notes `M-1`–`M-6`), cleared Shared Adversarial Challenge #1 (`S1`–`S6`) across 3 specialist agents, and passed `debug_gcc_unit` `ctest` (`6/6` in `43.80 s`) and full `release_gcc` (`[1698/1698]`). All `M-1`–`M-6` items were subsequently fixed in `bc6b983444`.
