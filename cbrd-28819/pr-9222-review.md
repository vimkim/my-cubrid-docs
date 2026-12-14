# Code review: CUBRID/cubrid#9222 (CBRD-28819)

Review goal: independent `cubrid-code-review` of [CUBRID/cubrid#9222](https://github.com/CUBRID/cubrid/pull/9222) at pinned head `90903b807b640a2394e4fb4e6b08704babc0f6c1` (ticket [CBRD-28819](https://jira.cubrid.org/browse/CBRD-28819)), including any changed files in linked testcase PRs (`tc/pr-9222`).

**Most consequential result:** no confirmed `P0`, `P1`, or `P2` defects in the engine or test changes. The new in-memory `vacuum_oos_retry_filter` strictly preserves block completion invariants, adds zero mutex/allocation overhead on non-interrupted blocks, clears cleanly on boot/finalize/block completion, and passes both `debug_gcc_unit` focused OOS vacuum tests (`6/6` in `43.80 s`) and a full `release_gcc` (`-DNDEBUG -Werror`) build across `SERVER_MODE` and `SA_MODE`. Six non-blocking `P3` improvements (four test-hardening items and two minor engine hygiene items) are recorded. Greptile's `P1` comment regarding `es_delete_file` failures was adjudicated and rejected as a false positive. Both linked `tc/pr-9222` PRs (`#5057`, `#5804`) carry zero changed files.

## Verdict and follow-up

| Item | Engine #9222 | TC #5057 (`cubrid-testcases`) | TC #5804 (`cubrid-testcases-private-ex`) |
|---|---|---|---|
| Verdict | `no-confirmed-findings` | Not applicable (0 changed files) | Not applicable (0 changed files) |
| Confirmed findings (`P0`–`P2`) | 0 | 0 | 0 |
| Non-blocking minor notes (`P3`) | 6 (`M-1`–`M-6`) | 0 | 0 |
| Follow-up review required | **no** | **no** | **no** |
| Formal GitHub review | Not submitted (self-review: PR author is `vimkim`) | — | — |

Follow-up is **not** required: all engine invariants were verified across three independent specialist passes (`Systems + Storage & Performance`, `Concurrency + Recovery`, `HA + Unit Tests & Contracts`), both independent checks of Shared Adversarial Challenge #1 cleared the design, `cubrid-static-check` reported zero new issues, `debug_gcc_unit` focused `ctest` passed `6/6`, and `release_gcc` (`-Werror`) built all 1,698 targets cleanly.

## Pinned identity

| Field | Engine | Public TC | Private TC |
|---|---|---|---|
| Repository | `CUBRID/cubrid` | `CUBRID/cubrid-testcases` | `CUBRID/cubrid-testcases-private-ex` |
| PR | [#9222](https://github.com/CUBRID/cubrid/pull/9222) (`Draft`, author `vimkim`) | [#5057](https://github.com/CUBRID/cubrid-testcases/pull/5057) (`Draft`, `tc/pr-9222`) | [#5804](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5804) (`Draft`, `tc/pr-9222`) |
| Base (`develop`) | `b983c7b38676e1e2191b2881a6f4a74aa8053345` | `246605241ebcfc8fbd72559ee00b09be52584eae` | `776043e8333b671d060cb21371b1e93ea149a525` |
| Merge base | `7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e` | — | — |
| Head | `90903b807b640a2394e4fb4e6b08704babc0f6c1` | `2777216dba6036d749aaccaa4680b0a5374937f2` | `ae3c728a66504edf4707ef1e5d18bebd0a4354d6` |
| Comparison | `git diff 7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e 90903b807b640a2394e4fb4e6b08704babc0f6c1` | `gh pr diff 5057` (`0` bytes) | `gh pr diff 5804` (`0` bytes) |
| Patch SHA-256 | `7f0285cdfb0f189e5d04d09f6a8fae582117315b82081150ab6f2fc9a0aea1d6` | empty | empty |
| Files changed | 5 files (`+910 / -34`) | 0 | 0 |

Snapshot time: 2026-12-14 (Asia/Seoul). Neither diff contains renames, binaries, or submodule pointer changes.

## What changed

1. **[`src/query/vacuum_oos_retry_filter.hpp`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/src/query/vacuum_oos_retry_filter.hpp)** (`+185`, new header-only class):
   - Introduces `vacuum_oos_retry_filter` storing `std::map<blockid_type, std::vector<VFID>>` protected by a leaf `std::mutex` (`MAX_TRACKED_BLOCKS = 4096`, `MAX_HEAPS_PER_BLOCK = 256`).
   - All mutator/query operations (`get_heaps`, `on_deferred`, `on_vacuumed`, `clear`, `tracked_block_count`, `add_heap`, `contains`) are `noexcept`; OOM (`std::bad_alloc`), null `VFID`, or capacity overflow cleanly leave the block untracked so reruns fall back to full-block execution. In-place narrowing (`on_deferred` for an existing key) uses `std::vector::swap` (`noexcept`) and frees the replaced vector outside `m_mutex`.
2. **[`src/query/vacuum.c`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/src/query/vacuum.c)** (`+177 / -27`):
   - Adds process-local `static vacuum_oos_retry_filter vacuum_Oos_retry_filter;` ([`vacuum.c:485`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/src/query/vacuum.c#L485)), cleared in [`vacuum_boot`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/src/query/vacuum.c#L1376) and [`vacuum_finalize`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/src/query/vacuum.c#L1521).
   - [`vacuum_oos_retry_filter_prepare_block`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/src/query/vacuum.c#L9712-L9727): only consults the filter when `was_interrupted && !sa_mode_partial_block`.
   - [`vacuum_process_log_record`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/src/query/vacuum.c#L4463-L4610): resets `*is_file_dropped = false` and `*is_skipped = false` at entry, synchronizes `worker->drop_files_version` before filtering (so concurrent `DROP TABLE` never stalls waiting on skipped records), and uses [`vacuum_process_log_record_should_skip`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/src/query/vacuum.c#L9766-L9786) to retain only `(LOG_IS_MVCC_HEAP_OPERATION || RVOOS_NOTIFY_VACUUM)` records matching `retry_heaps`.
   - [`vacuum_process_log_block`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/src/query/vacuum.c#L3815-L4143), [`vacuum_heap`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/src/query/vacuum.c#L1590-L1704), and [`vacuum_oos_retry_filter_finish_block`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/src/query/vacuum.c#L9730-L9752): track deferred heap `VFID`s across `RVOOS_NOTIFY_VACUUM` and `vacuum_heap`, clear `can_narrow` on any non-deferral error/overflow/null VFID, erase the block on `vacuum_complete`, and store/narrow the filter only when `log_loop_complete && can_narrow && vacuum_is_oos_deferral(error_code) && !run_deferred_heaps.empty()`.
   - Adds `bridge_vacuum_oos_retry_filter_tracked_count` under `#if defined (CUBRID_UNIT_TEST_ENABLED)`.
3. **`unit_tests/oos/`** ([`CMakeLists.txt`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/unit_tests/oos/CMakeLists.txt), [`test_oos_vacuum_retry_filter.cpp`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/unit_tests/oos/test_oos_vacuum_retry_filter.cpp), [`test_oos_real_vacuum_server.cpp`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/unit_tests/oos/test_oos_real_vacuum_server.cpp)):
   - Adds 7 pure-logic unit tests (`test_oos_vacuum_retry_filter`) and 4 `SERVER_MODE` integration tests (`test_oos_real_vacuum_narrow_retry`) under `OosRealVacuumHeaderHeld`.

## Confirmed findings

None (`P0`: 0, `P1`: 0, `P2`: 0).

## Non-blocking minor findings (`P3`)

1. **`[P3]` `M-1` — `DroppedDeferredHeapCompletesBlockAndClearsFilter` does not prove dropped-file skip** ([`test_oos_real_vacuum_server.cpp:2439-2486`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/unit_tests/oos/test_oos_real_vacuum_server.cpp#L2439-L2486))
   - *Observation:* The test unfixes `header_watcher` at line 2476 before calling `xheap_destroy` + `commit_current_tran ()` (line 2479), where `VACUUM_LOG_ADD_DROPPED_FILE_POSTPONE` actually runs, and never checks the server log for `"rerun block ... for 1 deferred heap(s)."` or `"Skip vacuuming based on ... in file <vol>|<file>."` (`vacuum.c:3877-3880`). If the vacuum worker runs in the window between unfix and commit, the test passes via normal vacuum without exercising the dropped-file skip path.
   - *Suggested fix:* Capture `log_before`, synchronize `unfix` + `xheap_destroy` + `commit_current_tran` immediately after a fresh `interrupted_runs` increment, and assert both the narrowed rerun tag and dropped-file skip log line.
2. **`[P3]` `M-2` — Missing `scope_exit` guards on latches and auxiliary heaps/indexes in new `OosRealVacuumHeaderHeld` tests** ([`test_oos_real_vacuum_server.cpp:2385-2394,2468-2470`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/unit_tests/oos/test_oos_real_vacuum_server.cpp#L2385-L2394))
   - *Observation:* If an early `ASSERT_*` fires after `pgbuf_ordered_fix` in `TwoDeferredHeapsNarrowToRemainingHeapThenFinish` or `DroppedDeferredHeapCompletesBlockAndClearsFilter`, returning without unfixing `w1`/`w2`/`header_watcher` causes `OosRealVacuum::TearDown ()` to destroy/commit with held write latches; earlier `ASSERT_*` exits also leak `other`, `btid`, `h2_hfid`, or `tmp_hfid` in `unittestdb`.
   - *Suggested fix:* Guard latches, scan caches, and auxiliary heaps/indexes with `scope_exit`.
3. **`[P3]` `M-3` — Missing `CUBRID_ER_LOG_VACUUM` precondition guard, missing `ER_VACUUM_OOS_RECLAIM_DEFERRED` end-to-end test, and `TIMEOUT 60` Release margin** ([`CMakeLists.txt:496-509`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/unit_tests/oos/CMakeLists.txt#L496-L509), [`test_oos_real_vacuum_server.cpp:2161-2486`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/unit_tests/oos/test_oos_real_vacuum_server.cpp#L2161-L2486))
   - *Observation:* Running `test_oos_real_vacuum_server` directly without `CUBRID_ER_LOG_VACUUM=4249` hangs up to `120 s` in `TwoDeferredHeapsNarrowToRemainingHeapThenFinish` instead of skipping cleanly; `ER_VACUUM_OOS_RECLAIM_DEFERRED` narrowing (via `OosRealVacuumReclaimFault`) has no end-to-end test yet; and in Release (`NDEBUG`) builds where fault injection is compiled out (`2 s` latch timeout per deferral + `1 s` retry backoff), bundling all 4 tests under one `TIMEOUT 60` leaves a tight margin (addresses Greptile's `P2` note on `CMakeLists.txt:508`; in `debug_gcc_unit` it finished in `18.29 s`).
   - *Suggested fix:* Add a `GTEST_SKIP ()` precondition check on `(prm_get_integer_value (PRM_ID_ER_LOG_VACUUM) & 4249) == 4249`, add one `OosRealVacuumReclaimFault` narrowing test, and split `test_oos_real_vacuum_narrow_retry` into two `TIMEOUT 60` CTest targets if Release `ctest` runs are targeted.
4. **`[P3]` `M-4` — Boundary test gaps in `test_oos_vacuum_retry_filter.cpp`** ([`test_oos_vacuum_retry_filter.cpp:117-132`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/unit_tests/oos/test_oos_vacuum_retry_filter.cpp#L117-L132))
   - *Observation:* Direct unit tests do not yet assert `on_deferred` rejecting `> MAX_HEAPS_PER_BLOCK`, invalid `on_deferred` on an untracked block leaving `tracked_block_count() == 0`, `on_vacuumed` on an untracked block as a no-op, and `get_heaps` overwriting a pre-populated `out` vector when returning `true`.
   - *Suggested fix:* Add these 4 boundary assertions.
5. **`[P3]` `M-5` — Strengthen `blockid_type` `static_assert` from `sizeof` to `std::is_same`** ([`vacuum.c:486`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/src/query/vacuum.c#L486))
   - *Observation:* `sizeof (VACUUM_LOG_BLOCKID) == sizeof (vacuum_oos_retry_filter::blockid_type)` checks width (`8` bytes) but would allow signed/unsigned divergence on future refactors.
   - *Suggested fix:* Use `std::is_same<VACUUM_LOG_BLOCKID, vacuum_oos_retry_filter::blockid_type>::value`.
6. **`[P3]` `M-6` — Optional `SA_MODE` `vacuum_stop_master` symmetry** ([`vacuum.c:1473-1501`](https://github.com/CUBRID/cubrid/blob/90903b807b640a2394e4fb4e6b08704babc0f6c1/src/query/vacuum.c#L1473-L1501))
   - *Observation:* If `xvacuum()` in `SA_MODE` aborts early after an OOS deferral and `xboot_shutdown_server()` runs without exiting the process, `vacuum_Master_daemon` is `NULL`, so `vacuum_finalize()` is skipped and entries remain until process exit or the next `vacuum_boot()` (where line 1376 clears the filter unconditionally).
   - *Suggested fix:* Optionally clear `vacuum_Oos_retry_filter` in `vacuum_stop_master()`.

## Safety facts and effects outside the diff

| # | Safety fact | Owners | Pinned evidence | Level |
|---|---|---|---|---|
| S1 | **Shared Challenge #1(a) — No uncompleted work skipped on reruns:** `vacuum_process_log_record` unpacks `prev_mvcc_op_log_lsa` and `vacuum_info->vfid` before `should_skip` (`vacuum.c:4504-4610`), keeping the backward MVCC chain intact. `on_deferred` runs only if `log_loop_complete && can_narrow && vacuum_is_oos_deferral(error_code) && !run_deferred_heaps.empty()` (`vacuum.c:9746`). Every B-tree error (`4024`) and non-OOS `vacuum_heap` / `vacuum_collect_heap_objects` error (`1662`, `3911`) clears `can_narrow`. `RVOOS_NOTIFY_VACUUM` populates `vacuum_info.vfid = header.heap_hfid.vfid` (`oos_file.cpp:4738`), so even OOM unpack deferrals record `log_vacuum.vfid` (`vacuum.c:4065`). | Systems + Storage; Concurrency + Recovery (independent) | `vacuum.c:1640,1660-1663,3911,4024,4065,4504-4610,9746-9761`, `oos_file.cpp:4738,4805-4828` | 4 |
| S2 | **Shared Challenge #1(b) — No permanent entry leak or cross-reset persistence:** Entries are added only when `vacuum_complete == false`, immediately followed by `VACUUM_BLOCK_FLAG_INTERRUPTED` persistence (`vacuum.c:4312,5260`). Flag bits are masked out by `get_blockid()` (`9299`) and cleared only on `set_vacuumed()` (`9330`), guaranteeing every rerun sees `was_interrupted == true` and evicts via `on_vacuumed()` on completion (`9742`). `vacuum_boot()` (`1376`, before `PRM_ID_DISABLE_VACUUM`) and `vacuum_finalize()` (`1521`) clear the map across `copydb`, restart, and shutdown. Worst-case footprint is capped at `4096 * 256` (~8.3 MiB). | Concurrency + Recovery; Systems + Storage (independent) | `vacuum.c:1376,1521,4312,5260,9109,9299,9330,9742`, `boot_sr.c:2486-2500,6490` | 4 |
| S3 | **Per-block single writer & leaf lock ordering:** `m_mutex` only wraps `std::map`/`std::vector` operations and never calls into CUBRID or allocates inside `swap` during narrowing (`vacuum_oos_retry_filter.hpp:142`). `vacuum_Master_daemon` marks a block `IN_PROGRESS` before dispatch (`vacuum.c:3627-3629`), and `finish_block` runs strictly before `vacuum_Finished_job_queue->produce()` (`4141 -> 4149 -> 4330`), preventing concurrent same-block worker races. | Concurrency + Recovery | `vacuum_oos_retry_filter.hpp:100-178`, `vacuum.c:3609-3632,4141-4330,5212-5260,9461` | 4 |
| S4 | **`DROP TABLE` synchronization & stale-flag fix:** Updating `worker->drop_files_version` before `should_skip` (`vacuum.c:4592-4605`) ensures `vacuum_notify_all_workers_dropped_file` cannot stall while a worker skips records; resetting `*is_file_dropped = false` at entry (`4491`) prevents stale `is_file_dropped` carry-over across records. | Concurrency + Recovery; Systems + Storage | `vacuum.c:4491-4625,7328-7352` | 4 |
| S5 | **HA / WAL / Disk-Format:** Strictly process-local in-memory filter; zero changes to WAL records, `VACUUM_DATA_ENTRY`, `log_applier.c`, `boot_sr.c`, or system parameters. | HA + Tests | `vacuum.c`, `log_applier.c`, `system_parameter.c` | 3 |
| S6 | **Zero hot-path overhead:** Non-interrupted blocks (`!was_interrupted`) perform 0 mutex locks, 0 map lookups, and 0 allocations (`vacuum.c:9715,9736-9743`). | Systems + Storage | `vacuum.c:9715,9736,9770` | 4 |

## Coverage and verification

Full per-file matrix and command log: [pr-9222-review-coverage.md](pr-9222-review-coverage.md).

Summary of executed checks at `90903b807b`:
- **`cubrid-static-check` (`7f707af0ce..90903b807b`)**: exit `0` — `0` new cppcheck findings, `0` new clang-tidy findings, `0` new code clones, `0` complexity flags (`16 s`).
- **Format & static lint**: GNU `indent 2.2.11` (`0` diff on `src/query/vacuum.c`), `astyle` (`0` diff on `src/query/vacuum_oos_retry_filter.hpp`), `cppcheck 2.22.0` (`0` warnings/errors); GitHub lint checks (`code-style`, `cppcheck`, `license`, `memory-monitor-check`, `pr-style`) all green.
- **`debug_gcc_unit` build, install & focused OOS vacuum `ctest`**: exit `0` — **6/6 passed (100%)** in `43.80 s` (`test_oos_vacuum_retry_filter` `0.03 s`, `test_oos_real_vacuum_narrow_retry` `18.29 s`, `test_oos_real_vacuum_latch_timeout` `17.35 s`, `test_oos_real_vacuum_reclaim_fault` `5.29 s`).
- **`release_gcc` (`-DNDEBUG -Werror`) full build**: exit `0` — `[1698/1698]` targets compiled cleanly, including both `sa/.../vacuum.c.o` (`SA_MODE`) and `cubrid/.../vacuum.c.o` (`SERVER_MODE`).

## Unverified risks and rejected candidates

- **Rejected — Greptile `P1` (`es_delete_file` failure in `RVES_NOTIFY_VACUUM` at `vacuum.c:4044-4047`):** Greptile flagged that `es_delete_file` errors leave `can_narrow = true`, dropping retries of failed LOB deletes on OOS-deferred blocks. **Rejected:** `vacuum_process_log_block` already ignores `es_delete_file` errors via `er_clear ()` without interrupting or retrying normal blocks (intentional fire-and-forget cleanup). Moreover, `xes_posix_delete_file` (`src/storage/es_posix.c:619-624`) returns `ER_ES_GENERAL` on `ENOENT` (for example, an already-deleted LOB file during post-crash rerun). Setting `can_narrow = false` on `es_delete_file != NO_ERROR` would permanently disable narrowing for that block whenever an already-deleted LOB exists alongside a deferred OOS heap.
- **Pre-existing `NDEBUG` edge case (not introduced by this PR):** Inside `vacuum_heap_page` (`vacuum.c:1912-1929`), an unexpected `assert_release (false)` error in `NDEBUG` continues to the next object on the same page and overwrites `error_code` if later objects succeed; on an OOS-deferred block, that object will no longer be incidentally retried.
- **Verification limits:** Coordinator executed the 6 focused OOS vacuum CTest targets (`debug_gcc_unit`) and full `release_gcc` compilation rather than all 93 OOS tests or full SQL/medium/shell CI suites.

## Budget accounting

- **Mode:** Bounded (default; no hard spending cap enforced by the harness).
- **Agents:** 3 combined specialist reviewers (`Systems + Storage & Performance`, `Concurrency + Recovery`, `HA + Unit Tests & Contracts`), all run on `inherit` (`Gemini 4 Neon High`), plus coordinator static checks, build, and `ctest` verification. Reduced cross-vendor model diversity is disclosed.
- **Targets & status:** All 3 specialist assignments completed within scope and returned complete reports; no retries or escalations needed. Token/credit consumption per subagent is not separately metered by the harness.
