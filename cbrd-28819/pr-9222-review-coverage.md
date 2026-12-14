# Review Coverage: CUBRID/cubrid#9222 (CBRD-28819)

Snapshot: `CUBRID/cubrid#9222`, base `b983c7b38676e1e2191b2881a6f4a74aa8053345`, merge base `7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e`, head `90903b807b640a2394e4fb4e6b08704babc0f6c1`, patch SHA-256 `7f0285cdfb0f189e5d04d09f6a8fae582117315b82081150ab6f2fc9a0aea1d6`.

## File and Invariant Coverage Matrix

| Target / Invariant | Primary Owner | Secondary / Independent Check | Evidence Level | Result | Remaining Action |
|---|---|---|---|---|---|
| `src/query/vacuum_oos_retry_filter.hpp` (class contract, bounds `4096`/`256`, `noexcept`, OOM fallback, self-contained headers) | Systems + Storage | Concurrency + Recovery | Level 4 (compiled in `debug_gcc_unit` + `release_gcc` + `test_oos_vacuum_retry_filter` passed) | Pass (no blocking defects) | None |
| `src/query/vacuum.c` (`vacuum_Oos_retry_filter`, `vacuum_boot`, `vacuum_finalize`, `vacuum_oos_retry_filter_*`, `vacuum_process_log_record_should_skip`) | Systems + Storage | Concurrency + Recovery | Level 4 (`debug_gcc_unit` + `release_gcc` `-Werror` + `ctest` + static check) | Pass (`M-5`, `M-6` minor P3 notes) | None |
| `src/query/vacuum.c` (`vacuum_process_log_block`, `vacuum_process_log_record`, `vacuum_heap`, `vacuum_recover_lost_block_data`) | Concurrency + Recovery | Systems + Storage | Level 4 (full state-machine proof + `test_oos_real_vacuum_narrow_retry` passed) | Pass (no blocking defects) | None |
| Cross-domain: **Shared Adversarial Challenge #1(a)** — can narrowed reruns skip uncompleted B-tree, `RVES_NOTIFY_VACUUM`, non-deferred heap, or `RVOOS_NOTIFY_VACUUM` work? | Systems + Storage | Concurrency + Recovery (independent) | Level 3–4 (both independent analyses + `test_oos_real_vacuum_narrow_retry`) | Cleared (`es_delete_file` fire-and-forget & `NDEBUG` `vacuum_heap_page` error-swallow are pre-existing contracts; Greptile P1 rejected) | None |
| Cross-domain: **Shared Adversarial Challenge #1(b)** — can entries leak permanently or persist across blockid reset/reuse (`copydb`, `xvacuum`, restart)? | Concurrency + Recovery | Systems + Storage (independent) | Level 3–4 (both independent analyses + `bridge_vacuum_oos_retry_filter_tracked_count() == 0` assertions) | Cleared (all paths bounded and cleared on completion/boot/finalize) | None |
| Cross-domain: `DROP TABLE` concurrency (`worker->drop_files_version` sync before filter skip) | Concurrency + Recovery | Systems + Storage | Level 3–4 (`DroppedDeferredHeapCompletesBlockAndClearsFilter` passed; race observation noted in `M-1`) | Pass | None |
| Cross-domain: Crash/restart recovery, `was_interrupted`, `HEAP_PAGE_VACUUM_ONCE` (`CBRD-28194`), `SA_MODE` partial block, OOS slot-undo check | Concurrency + Recovery | — | Level 3 (slot-undo formal verification not triggered: `vacuum_heap_record` / `slotted_page.c` / OOS reclaim unchanged) | Pass | None |
| HA / Replication / Failover (`applylogdb`, WAL format, `VACUUM_DATA_ENTRY`, system parameters) | HA + Tests | Concurrency + Recovery | Level 3 (all WAL/on-disk/replication/param paths verified untouched) | Not Applicable | None |
| `unit_tests/oos/CMakeLists.txt` (`test_oos_vacuum_retry_filter`, `test_oos_real_vacuum_narrow_retry`, timeouts, filters, env) | HA + Tests | Systems + Storage | Level 4 (configured and run under `debug_gcc_unit`) | Pass (`M-3` minor P3 note) | None |
| `unit_tests/oos/test_oos_vacuum_retry_filter.cpp` (7 pure-logic tests) | HA + Tests | — | Level 4 (7/7 passed in `0.03 s`) | Pass (`M-4` minor P3 note) | None |
| `unit_tests/oos/test_oos_real_vacuum_server.cpp` (`insert_row_on_new_page_for` + 4 new `OosRealVacuumHeaderHeld` tests) | HA + Tests | Concurrency + Recovery | Level 4 (`test_oos_real_vacuum_narrow_retry` passed in `18.29 s`) | Pass (`M-1`, `M-2`, `M-3` minor P3 notes) | None |
| Linked TC PRs: `CUBRID/cubrid-testcases#5057` (`tc/pr-9222`) & `CUBRID/cubrid-testcases-private-ex#5804` (`tc/pr-9222`) | Coordinator | — | Level 4 (`gh pr view` + `gh pr diff` verified 0 changed files in both) | Not Applicable (0 changed files) | None |

## Verification Commands Executed

| Check | Revision / Scope | Configuration | Exit Status | Duration / Notes |
|---|---|---|---|---|
| `cubrid-static-check --compile-db ... 7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e 90903b807b640a2394e4fb4e6b08704babc0f6c1` | `src/query/vacuum.c`, `src/query/vacuum_oos_retry_filter.hpp` | `debug_gcc_unit` compile DB | `0` | 0 new cppcheck, 0 new clang-tidy, 0 clones, 0 complexity flags (16 s) |
| GNU `indent 2.2.11 -l120 -lc120 -st src/query/vacuum.c` & `astyle` dry-run on `src/query/vacuum_oos_retry_filter.hpp` & `cppcheck 2.22.0` | Engine C/C++ diff | Read-only dry-run | `0` | 0 formatting diff; 0 cppcheck warnings/errors |
| `just preset debug_gcc_unit` + `CMAKE_BUILD_PARALLEL_LEVEL=8 direnv exec . just configure-build-and-install` | Full `CUBRID` + `UNIT_TEST_OOS=ON` | `Debug` (`SERVER_MODE`, `SA_MODE`, `CS_MODE`) | `0` | Clean configure, build, and scratch install (1 m 26 s) |
| `ctest --output-on-failure --no-tests=error -R "^(oos_setup_db\|oos_cleanup_db\|test_oos_vacuum_retry_filter\|test_oos_real_vacuum_narrow_retry\|test_oos_real_vacuum_latch_timeout\|test_oos_real_vacuum_reclaim_fault)$"` | Focused OOS vacuum tests | `debug_gcc_unit` with isolated `cub-workenv` DB (`CUBRID_VACUUM_WORKER_COUNT=1`, `CUBRID_FAULT_INJECTION_IDS=800000`, `CUBRID_ER_LOG_VACUUM=4249`) | `0` | 6/6 passed (100%) in `43.80 s`: `oos_setup_db` `2.59 s`, `test_oos_real_vacuum_latch_timeout` `17.35 s`, `test_oos_real_vacuum_narrow_retry` `18.29 s`, `test_oos_real_vacuum_reclaim_fault` `5.29 s`, `oos_cleanup_db` `0.26 s`, `test_oos_vacuum_retry_filter` `0.03 s` |
| `just preset release_gcc` + `CMAKE_BUILD_PARALLEL_LEVEL=8 direnv exec . just configure-build` | Full `CUBRID` (`libcubrid` `SERVER_MODE` + `libcubridsa` `SA_MODE`) | `RelWithDebInfo` (`-O2 -g -DNDEBUG -Werror`) | `0` | `[1698/1698]` targets built cleanly (`sa/.../vacuum.c.o` and `cubrid/.../vacuum.c.o` zero warnings) in 7 m 33 s |
| `gh pr diff 5057 --repo CUBRID/cubrid-testcases` & `gh pr diff 5804 --repo CUBRID/cubrid-testcases-private-ex` | Linked `tc/pr-9222` PRs | Live GitHub API | `0` | Both PRs have 0 changed files (`0` bytes diff); `cubrid-tc-rules-check` not applicable |

## Coverage Limits and Skipped Checks

- Full `ctest` across all 93 OOS tests was not re-run by the coordinator (the PR author reported 93/93 passing; coordinator focused execution directly on all retry-filter and OOS-deferral vacuum tests).
- `release_gcc` unit-test execution (`release_gcc_unit`) was not run; `release_gcc` was verified at compile/link level (`-DNDEBUG -Werror`).
- Full regression suites (`test_sql`, `test_medium`, `test_shell`) remain for CI (`gha-ci` has not been triggered on this Draft PR).
- All three specialist reviewers ran on the same parent model family (`Gemini 4 Neon High`), limiting cross-vendor model diversity.
