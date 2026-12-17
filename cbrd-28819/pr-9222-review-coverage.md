# Review Coverage: CUBRID/cubrid#9222 (CBRD-28819)

## Current snapshot (`a2b8179de87c59a7eaa8df9285384fa0e32c4d62`)

Base and merge base `42aec946738449b72535292a5a1ce6c4aed3ed21`, previous head `87d756399565912bfcd980aaafac31e340ccaa6b`, patch SHA-256 `5a64c373e7ae63010edbc877da7300730ba99c3e30c63a73f3201c19fe6b60b7`.

| Path or invariant | Reviewer | Second check | Level | Result | Remaining action |
|---|---|---|---|---|---|
| `src/query/vacuum.c` (`had_ignored_error`, `C1` fix) | Core (Opus) | Core and tests (Sonnet), coordinator probe | 3-4 | Pass; `C1` fixed | None |
| `src/query/vacuum.c` (test hook and bridge) | Core and tests (Sonnet) | Core (Opus) | 3-4 | Pass | None |
| `src/query/vacuum.h`, `src/storage/heap_file.c` (signature, `NULL` caller) | Core (Opus) | Core and tests (Sonnet) | 3-4 | Pass | None |
| `unit_tests/oos/test_oos_real_vacuum_server.cpp` (`T1` fix) | Core and tests (Sonnet) | Coordinator (delay replay) | 4 | Pass; `T1` fixed | None |
| `src/query/vacuum_oos_retry_filter.hpp`, `unit_tests/oos/CMakeLists.txt`, `test_oos_vacuum_retry_filter.cpp` | Both | Coordinator (ctest) | 4 | Unchanged since `87d7563995`; tests pass | None |
| Shared question: every skipped record was already vacuumed | Core (Opus) | Core and tests (Sonnet), independent | 4 | Holds; no exception left | None |
| Crash recovery | Core (Opus) | - | 3 | Not affected (no new log record) | None |
| HA and replication | Coordinator | - | 2 | Not applicable | None |
| TC PRs #5057 and #5804 | Coordinator | - | 4 | 0 changed files | None |
| Merge with current `develop` `1d194dc695` | Coordinator | - | 4 | Conflicts | Review the merged head |

### Commands

| Command | Exit | Result |
|---|---|---|
| `just build-and-install` (`debug_gcc_unit`, clean review worktree at head) | 0 | Built and installed |
| `ctest -R "^(oos_setup_db\|oos_cleanup_db\|test_oos_.*vacuum.*\|test_oos_identity_stamp)$"` (`debug_gcc_unit`) | 0 | 25/25 passed (`144.05 s`) |
| `ctest --repeat until-fail:30 -R "^(oos_setup_db\|oos_cleanup_db\|test_oos_real_vacuum_narrow_retry_dropped_heap)$"` (`debug_gcc_unit`) | 0 | 30/30 passed |
| Same test with `-V` (`debug_gcc_unit`) | 0 | `[ OK ] ...DroppedDeferredHeapCompletesBlockAndClearsFilter (1849 ms)`, not skipped |
| `cubrid-static-check --compile-db build_preset_debug_gcc_unit/compile_commands.json 42aec94673 a2b8179de8` | 0 | 0 cppcheck, 0 clang-tidy, 0 clones, 0 complexity flags |
| `cubrid-tc-rules-check --repo <cubrid-testcases checkout> --pr 9222 --base origin/develop --fetch` | 0 | 0 TC files |
| `just configure-build-and-install` (`release_gcc_unit`, detached probe worktree at head plus [pr-9222-c1-probe.patch](pr-9222-c1-probe.patch) and a 3 s sleep before `xheap_destroy` in the DROP test) | 0 | Built and installed |
| `ctest -V --repeat until-fail:2 -R "^(oos_setup_db\|oos_cleanup_db\|probe_c1)$"` (`release_gcc_unit`) | 0 | Passed 2/2: `narrowed_reruns=3 big_type_after_reruns=6 big_type_final=6` |
| `ctest -V --repeat until-fail:3 -R "^(oos_setup_db\|oos_cleanup_db\|test_oos_real_vacuum_narrow_retry_dropped_heap)$"` (`release_gcc_unit`, 3 s delay) | 0 | Passed 3/3 |
| Vacuum-related OOS `ctest` (`release_gcc_unit`, probe build) | 0 | 25/25 passed |
| `git merge-tree --write-tree --name-only origin/develop a2b8179de8` (`develop` `1d194dc695`) | 1 | Conflicts in `vacuum.c`, `vacuum.h` and `heap_file.c` |

Discarded run: the first release probe run failed in `oos_setup_db` with `CUBRID_DATABASES must be set`, because the probe worktree's runtime environment was not initialized. The release build was reconfigured after `cub-workenv init`. That run is not evidence.

---

## Previous snapshot (`87d756399565912bfcd980aaafac31e340ccaa6b`)

Base and merge base `42aec946738449b72535292a5a1ce6c4aed3ed21`, previous head `bc6b9834446963ff63fe3f3e5194c760ed9038b3`, patch SHA-256 `2f11dd8b66b5d2358cd0f528d732ea6cb3e0f0a263b7d6eae3cd6039d6797fc7`.

| Path or invariant | Reviewer | Second check | Level | Result | Remaining action |
|---|---|---|---|---|---|
| `src/query/vacuum.c` | Core (Opus) | Core (Sonnet) | 3-5 | `C1` (`P3`) | Fix or accept `C1` |
| `src/query/vacuum_oos_retry_filter.hpp` | Core (Sonnet) | Core (Opus) | 3-4 | Pass | None |
| `unit_tests/oos/CMakeLists.txt` | Integration (Opus) | Coordinator (`ctest -N`) | 4 | Pass | None |
| `unit_tests/oos/test_oos_vacuum_retry_filter.cpp` | Core (Sonnet) | Coordinator (run) | 4 | Pass | None |
| `unit_tests/oos/test_oos_real_vacuum_server.cpp` | Integration (Opus) | Coordinator (run) | 4-5 | `T1` (`P3`) | Fix or accept `T1` |
| Shared question: every skipped record was already vacuumed | Core (Opus) | Core (Sonnet), independent | 5 | Holds except for `C1` | None |
| `develop` changes since `7f707af0ce` that vacuum depends on | Integration (Opus) | Coordinator (25 tests) | 3-4 | Pass | None |
| Crash recovery and restart | Core (Opus) | Core (Sonnet) | 3 | Pass | None |
| HA and replication | Coordinator | - | 2 | Not applicable | None |
| TC PRs #5057 and #5804 | Coordinator | - | 4 | 0 changed files | None |

### Commands

| Command | Exit | Result |
|---|---|---|
| `just configure-build-and-install` (`debug_gcc_unit`) | 0 | Built and installed |
| `ctest -R "^(oos_setup_db\|oos_cleanup_db\|test_oos_.*vacuum.*\|test_oos_identity_stamp)$"` (`debug_gcc_unit`) | 0 | 25/25 passed in `116.26 s` |
| `ctest --repeat until-fail:40 -R "^test_oos_real_vacuum_narrow_retry_dropped_heap$"` (`debug_gcc_unit`) | 0 | 40/40 passed |
| `cubrid-static-check 42aec946738449b72535292a5a1ce6c4aed3ed21 87d756399565912bfcd980aaafac31e340ccaa6b` | 0 | 0 cppcheck, 0 clang-tidy, 0 clones, 0 complexity flags |
| `cubrid-tc-rules-check --repo <checkout> --pr 9222 --base origin/develop --fetch` | 0 | 0 TC files |
| `just configure-build-and-install` (`release_gcc_unit`) | 1 | `test_oos_sql_visible_version.cpp:567` sign-compare error, outside the PR |
| `ctest -V -R "^probe_c1$"` (`release_gcc_unit`, PR head) | 8 | `C1` reproduced 2/2 |
| `ctest -V -R "^probe_c1$"` (`release_gcc_unit`, base `vacuum.c`) | 0 | Passed 2/2 |
| DROP test with a 3 s delay (`release_gcc_unit`, PR head) | not recorded | `T1` reproduced 2/2 |

Discarded runs: the first probe runs failed in the probe's own setup, and one control run loaded a library that had not been reinstalled. None of them counts as evidence.

---

## Previous snapshot (`bc6b9834446963ff63fe3f3e5194c760ed9038b3`)

Snapshot: `CUBRID/cubrid#9222`, base `b983c7b38676e1e2191b2881a6f4a74aa8053345`, merge base `7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e`, previous head `90903b807b640a2394e4fb4e6b08704babc0f6c1`, current head `bc6b9834446963ff63fe3f3e5194c760ed9038b3`, full patch SHA-256 `1d23e77829e1e63129b29016b93e160c182a1b000885fa4f3ae60949aaaa680e`, delta patch SHA-256 `be53faa42c050373e22a63e950cd678a0135b9e38df537bc671fe3b48eabca55`.

## Incremental File and Invariant Coverage Matrix (`90903b807b..bc6b983444`)

| Target / Invariant | Primary Owner | Secondary / Independent Check | Evidence Level | Result | Remaining Action |
|---|---|---|---|---|---|
| `src/query/vacuum.c:71, 487` (`<type_traits>`, `std::is_same` `static_assert` for `M-5`) | Delta Verification Specialist | Coordinator (`debug_gcc_unit` + `release_gcc` `-Werror`) | Level 4 | Pass | None |
| `src/query/vacuum.c:1501` (`vacuum_Oos_retry_filter.clear ()` in `vacuum_stop_master` for `M-6`) | Delta Verification Specialist | Coordinator (`boot_sr.c` shutdown order + build) | Level 3–4 | Pass | None |
| `src/query/vacuum.c:4048` (`can_narrow = false;` on `es_delete_file` error for Greptile `P1`) | Delta Verification Specialist | Coordinator (`es_posix.c` `ENOENT` & block completion trace) | Level 3–4 | Pass | None |
| `unit_tests/oos/CMakeLists.txt:494-529` (5 split `TIMEOUT 60` targets for `M-3` / Greptile `P2`) | Delta Verification Specialist | Coordinator (`ctest -N` + full `ctest` run) | Level 4 | Pass (`5/5` passed in `4.30`–`16.31 s`) | None |
| `unit_tests/oos/test_oos_vacuum_retry_filter.cpp:89-155` (boundary tests for `M-4`) | Delta Verification Specialist | Coordinator (`ctest` target `test_oos_vacuum_retry_filter`) | Level 4 | Pass (`7/7` GTest in `4 ms`; `0.02 s` CTest) | None |
| `unit_tests/oos/test_oos_real_vacuum_server.cpp` (`has_narrow_retry_vacuum_logs` skip guard, `scope_exit` guards, tightened waits, dropped-heap skip assertions, `OosRealVacuumReclaimFaultNarrow` for `M-1`–`M-3` / Greptile `P2`) | Delta Verification Specialist | Coordinator (`ctest` live `OOS_DB` execution) | Level 4 | Pass (`5/5` narrow-retry + `latch_timeout` + `reclaim_fault` passed) | None |
| Linked TC PRs: `CUBRID/cubrid-testcases#5057` (`tc/pr-9222`) & `CUBRID/cubrid-testcases-private-ex#5804` (`tc/pr-9222`) | Coordinator | — | Level 4 (`gh pr view` verified `changedFiles: 0` in both) | Not Applicable (`0` changed files) | None |

## Verification Commands Executed at `bc6b983444`

| Check | Revision / Scope | Configuration | Exit Status | Duration / Notes |
|---|---|---|---|---|
| `just preset debug_gcc_unit && CMAKE_BUILD_PARALLEL_LEVEL=8 direnv exec . just configure-build-and-install` | Full `CUBRID` + `UNIT_TEST_OOS=ON` | `Debug` (`SERVER_MODE`, `SA_MODE`, `CS_MODE`) | `0` | Clean configure, build, and scratch install (`24 s`) |
| `direnv exec . ctest --test-dir build_preset_debug_gcc_unit --output-on-failure --no-tests=error -R "^(oos_setup_db\|oos_cleanup_db\|test_oos_vacuum_retry_filter\|test_oos_real_vacuum_narrow_retry_.*\|test_oos_real_vacuum_latch_timeout\|test_oos_real_vacuum_reclaim_fault)$"` | Focused OOS vacuum tests | `debug_gcc_unit` with `OOS_DB` (`CUBRID_VACUUM_WORKER_COUNT=1`, `CUBRID_FAULT_INJECTION_IDS=800000`, `CUBRID_ER_LOG_VACUUM=4249`) | `0` | **10/10 passed (100%)** in `77.09 s`: `oos_setup_db` `14.44 s`, `test_oos_real_vacuum_latch_timeout` `18.52 s`, `test_oos_real_vacuum_narrow_retry_heap` `16.31 s`, `test_oos_real_vacuum_narrow_retry_notify` `6.29 s`, `test_oos_real_vacuum_narrow_retry_two_heaps` `6.33 s`, `test_oos_real_vacuum_narrow_retry_dropped_heap` `4.30 s`, `test_oos_real_vacuum_narrow_retry_reclaim_fault` `4.31 s`, `test_oos_real_vacuum_reclaim_fault` `6.28 s`, `oos_cleanup_db` `0.29 s`, `test_oos_vacuum_retry_filter` `0.02 s` |
| `./build_preset_debug_gcc_unit/bin/test_oos_vacuum_retry_filter` | Pure-logic filter unit tests | `debug_gcc_unit` | `0` | `7/7` passed in `4 ms` |
| `cubrid-static-check --compile-db build_preset_debug_gcc_unit/compile_commands.json 7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e bc6b9834446963ff63fe3f3e5194c760ed9038b3` | `src/query/vacuum.c`, `src/query/vacuum_oos_retry_filter.hpp` | `debug_gcc_unit` compile DB | `0` | `0` new cppcheck, `0` new clang-tidy, `0` clones, `0` complexity flags (`15 s`) |
| `just preset release_gcc && CMAKE_BUILD_PARALLEL_LEVEL=8 direnv exec . just build` | Incremental `CUBRID` build (`libcubrid` `SERVER_MODE` + `libcubridsa` `SA_MODE`) | `RelWithDebInfo` (`-O2 -g -DNDEBUG -Werror`) | `0` | `[69/69]` targets built cleanly (`sa/.../vacuum.c.o` and `cubrid/.../vacuum.c.o` zero warnings) |
| `gh pr checks 9222 --repo CUBRID/cubrid` & `gh pr view` (`#5057`, `#5804`) | PR checks & TC PRs | Live GitHub API | `0` (checks) | `Greptile Review` & all 5 `github-checks/*` green; `#5057` & `#5804` have `changedFiles: 0` |

## Coverage Limits and Skipped Checks (`bc6b983444`)

- Full `ctest` across all 93 OOS tests was not re-run by the coordinator; focused verification covered all retry-filter and OOS-deferral vacuum tests (`10/10`).
- `release_gcc` unit-test execution (`release_gcc_unit`) was not run; `release_gcc` was verified at compile/link level (`-DNDEBUG -Werror`).
- Full regression suites (`test_sql`, `test_medium`, `test_shell`) remain for CI (`gha-ci` has not been triggered on this Draft PR).

---

## Previous Snapshot (`90903b807b640a2394e4fb4e6b08704babc0f6c1`)

Snapshot: `CUBRID/cubrid#9222`, base `b983c7b38676e1e2191b2881a6f4a74aa8053345`, merge base `7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e`, head `90903b807b640a2394e4fb4e6b08704babc0f6c1`, patch SHA-256 `7f0285cdfb0f189e5d04d09f6a8fae582117315b82081150ab6f2fc9a0aea1d6`.

| Target / Invariant | Primary Owner | Secondary / Independent Check | Evidence Level | Result | Remaining Action |
|---|---|---|---|---|---|
| `src/query/vacuum_oos_retry_filter.hpp` (class contract, bounds `4096`/`256`, `noexcept`, OOM fallback, self-contained headers) | Systems + Storage | Concurrency + Recovery | Level 4 | Pass (no blocking defects) | None |
| `src/query/vacuum.c` (`vacuum_Oos_retry_filter`, `vacuum_boot`, `vacuum_finalize`, `vacuum_oos_retry_filter_*`, `vacuum_process_log_record_should_skip`) | Systems + Storage | Concurrency + Recovery | Level 4 | Pass (`M-5`, `M-6` resolved at `bc6b983444`) | None |
| `src/query/vacuum.c` (`vacuum_process_log_block`, `vacuum_process_log_record`, `vacuum_heap`, `vacuum_recover_lost_block_data`) | Concurrency + Recovery | Systems + Storage | Level 4 | Pass (no blocking defects) | None |
| Cross-domain: **Shared Adversarial Challenge #1(a)** (no skipped uncompleted B-tree, `RVES_NOTIFY_VACUUM`, non-deferred heap, or `RVOOS_NOTIFY_VACUUM` work) | Systems + Storage | Concurrency + Recovery (independent) | Level 3–4 | Cleared (`es_delete_file` narrowed-fallback subsequently added at `bc6b983444`) | None |
| Cross-domain: **Shared Adversarial Challenge #1(b)** (no permanent entry leak or cross-reset persistence) | Concurrency + Recovery | Systems + Storage (independent) | Level 3–4 | Cleared | None |
| Cross-domain: `DROP TABLE` concurrency (`worker->drop_files_version` sync before filter skip) | Concurrency + Recovery | Systems + Storage | Level 3–4 | Pass (`M-1` resolved at `bc6b983444`) | None |
| Cross-domain: Crash/restart recovery, `was_interrupted`, `HEAP_PAGE_VACUUM_ONCE` (`CBRD-28194`), `SA_MODE` partial block, OOS slot-undo check | Concurrency + Recovery | — | Level 3 | Pass | None |
| HA / Replication / Failover (`applylogdb`, WAL format, `VACUUM_DATA_ENTRY`, system parameters) | HA + Tests | Concurrency + Recovery | Level 3 | Not Applicable | None |
| `unit_tests/oos/CMakeLists.txt`, `test_oos_vacuum_retry_filter.cpp`, `test_oos_real_vacuum_server.cpp` | HA + Tests | Systems + Storage / Concurrency + Recovery | Level 4 | Pass (`M-1`–`M-4` resolved at `bc6b983444`) | None |

Executed at `90903b807b`: `cubrid-static-check` (`0` new issues), GNU `indent` / `astyle` / `cppcheck` (`0` diffs/warnings), `debug_gcc_unit` focused `ctest` (`6/6` in `43.80 s`), `release_gcc` full build (`[1698/1698]`).
