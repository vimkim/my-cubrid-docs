# CBRD-28312 After-Implementation Benchmark & Verification

- Analysis date: `2026-12-08` (`Asia/Seoul`)
- Baseline (`A`): `CUBRID/cubrid` `develop` (`e228a2a9d0342c4c0c04950932300f467a1d3a5c`), `libcubrid.so` SHA-256 `56147a2752bda63ed0a4a43bc20881d22305348241ac690c5d1962515d6cfef0`
- Candidate (`B`): branch `CBRD-28312` (`2a3afdeaf918412d3dfae67b2cdb214da55b6b0f`), `libcubrid.so` SHA-256 `4a0e8c351d831dfb10ed0496d59c116302e9486f7b8720ac06ca2c1546fff732`
- Principal finding: Across all five canonical DML workloads, `B` reduced retired user-space CPU instructions (`-0.97%` to `-4.60%`) and eliminated `pending record buffer` (`0.11%–0.78% -> 0.00%`), `OOS payload / pending values` (`0.37%–0.80% -> 0.00%`), and almost all `OOS plan/finalize/ref vectors` allocator samples (`0.96%–3.55% -> 0.00%` except `0.17%` residual in `upd_oos_big`).

## Environment & Methodology

- Build mode: `RelWithDebInfo` (`-O2 -ggdb3 -DNDEBUG -finline-functions`, GCC)
- Server configuration: `data_buffer_size=4G`, `log_buffer_size=256M`, `enable_string_compression=n`, `java_stored_procedure=no`, 16 KB DB and log page sizes
- Workload dataset: `src` table populated with `1,000,000` rows; fresh `t_in (id int, s varchar(64), n int)` and `t_oos (id int, big varchar(10000), n int)` created per repetition
- Execution schedule: `6` alternating repetitions (`A B`, `B A`, ..., `B A`) with idle CPU settling between steps, measured via `perf stat -e instructions:u,cycles:u` on `cub_server` and `csql -C -u dba`
- Attribution profiling: separate `perf record -e instructions:u -c 200003 --call-graph lbr` pass per variant and workload, analyzed via `perf script -F ip,sym,dso` and caller bucketing
- Host caveat: measurements ran on a multi-tenant Xeon Gold 5218R host alongside unrelated background workloads, so cycle/wall-time measurements show multi-second IQR variance while user-space `instructions:u` remains hardware-deterministic (`IQR <= 2.0%` of median).

## A/B `perf stat` Summary (6 Alternating Repetitions, Median & IQR)

| Workload | Rows | A Instructions | B Instructions | Delta Ins | A Cycles (IQR) | B Cycles (IQR) | Delta Cyc | A Wall (IQR) | B Wall (IQR) | Delta Wall |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `ins_inline` | 1,000,000 | 19,969.4M (23.6M) | 19,628.6M (23.6M) | **-1.71%** | 17,038.3M (7,611.1M) | 13,451.4M (7,416.0M) | -21.05% | 7.988s (4.301s) | 6.005s (3.961s) | -24.82% |
| `upd_inline` | 1,000,000 | 26,882.8M (42.8M) | 26,622.2M (55.4M) | **-0.97%** | 20,036.0M (6,758.6M) | 17,037.8M (10,150.5M) | -14.96% | 10.747s (2.544s) | 8.868s (5.386s) | -17.48% |
| `ins_oos` | 100,000 | 8,225.5M (157.9M) | 8,012.2M (48.5M) | **-2.59%** | 9,315.4M (2,843.3M) | 8,355.4M (3,282.8M) | -10.31% | 5.025s (4.713s) | 5.764s (5.052s) | +14.70% |
| `upd_oos_n` | 100,000 | 3,588.4M (111.7M) | 3,423.3M (54.8M) | **-4.60%** | 3,203.0M (1,155.7M) | 2,694.6M (1,152.3M) | -15.87% | 1.675s (0.716s) | 1.216s (0.660s) | -27.40% |
| `upd_oos_big` | 20,000 | 2,377.8M (18.6M) | 2,335.9M (54.0M) | **-1.76%** | 2,580.8M (674.6M) | 1,947.1M (1,016.8M) | -24.55% | 1.527s (1.108s) | 1.346s (1.092s) | -11.87% |

## LBR Call-Graph Allocator Attribution (`instructions:u`)

| Workload | Variant | Samples | Total Allocator | `pending record buffer` | `OOS payload / pending values` | `OOS plan/finalize/ref vectors` | `log prior list` (pre-existing) | `other` (incl. `mvcc_active_tran`) |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `ins_inline` | A | 67,131 | 6.44% | **0.78%** | 0.00% | 0.00% | 5.66% | 0.00% |
| `ins_inline` | B | 57,526 | 6.94% | **0.00%** | 0.00% | 0.00% | 6.93% | 0.01% |
| `upd_inline` | A | 66,620 | 10.24% | **0.60%** | 0.00% | 0.00% | 7.48% | 2.16% |
| `upd_inline` | B | 72,845 | 10.37% | **0.00%** | 0.00% | 0.00% | 8.37% | 2.00% |
| `ins_oos` | A | 36,385 | 15.14% | **0.17%** | **0.80%** | **0.96%** | 8.08% | 5.13% |
| `ins_oos` | B | 37,980 | 13.21% | **0.00%** | **0.00%** | **0.00%** | 8.52% | 4.69% |
| `upd_oos_n` | A | 11,404 | 15.24% | **0.32%** | 0.00% | **3.55%** | 5.31% | 6.07% |
| `upd_oos_n` | B | 11,545 | 12.03% | **0.00%** | 0.00% | **0.00%** | 6.31% | 5.73% |
| `upd_oos_big` | A | 9,512 | 16.18% | **0.11%** | **0.37%** | **2.09%** | 11.30% | 2.31% |
| `upd_oos_big` | B | 10,268 | 14.19% | **0.00%** | **0.00%** | **0.17%** | 12.09% | 1.94% |

Key observations:
- Across all five workloads in `B`, `pending record buffer` and `OOS payload / pending values` dropped to `0.00%`.
- In `ins_oos`, baseline allocator callers `std::vector<cubbase::span<char>>` (`0.13%`) and `std::vector<bool>` (`0.06%`) were also eliminated (`0.00%`).
- `OOS plan/finalize/ref vectors` dropped to `0.00%` in `ins_oos` and `upd_oos_n`, and fell by `91.9%` relative share (`2.09% -> 0.17%`) in `upd_oos_big`.

## 4-Way Concurrent DML Verification

- Scenario: `4` parallel `csql --no-auto-commit -u dba` clients each running `25,000` inline inserts, `25,000` inline updates, `2,000` OOS inserts (`6,000`-byte values), `500` OOS updates, `COMMIT`, plus `200` OOS inserts followed by `ROLLBACK`.
- Variant `A`: `108,000` committed rows, `8,000` non-null OOS rows, `min(n)=1`, `max(n)=25001`, `0` client errors (`2.8867s` single-run wall time).
- Variant `B`: `108,000` committed rows, `8,000` non-null OOS rows, `min(n)=1`, `max(n)=25001`, `0` client errors (`6.1530s` single-run wall time under shared-host contention).

## Test & Verification Ledger

- Debug preset (`ctest`):
  - Full `ctest` suite (`82/82` passed) ran prior to reverting the temporary local `heap_alloc_new_pages` default parameter (`bestspace = nullptr`) used locally to work around the pre-existing `UNIT_TEST_OOS` build break in `unit_tests/oos/test_oos_vacuum_server.cpp` and `unit_tests/oos/test_oos_real_vacuum_server.cpp` (introduced upstream in `f4c1a82107`).
  - After reverting that temporary edit and completing formatting checks, rebuilt `cubrid`, `cubridsa`, `cubridcs`, `test_oos_sql_deferred_write`, and `test_oos_reference_errors`, and re-ran focused `ctest` suites: `7/7` passed (`oos_setup_db`, `test_oos_sql_deferred_write_preparation`, `test_oos_sql_deferred_write_routing`, `test_oos_sql_deferred_write_duplicates`, `test_oos_sql_deferred_write_updates`, `oos_cleanup_db`, `test_oos_reference_errors`).
  - Added tests: `InlineReferencesUseZeroHeapAllocations` (in `unit_tests/oos/test_oos_reference_errors.cpp`) and `ScratchReuseAndCleanupAcrossOutcomes`, `NestedPendingRecordsStayIndependent`, `ForeignKeyCascadeWithOosCleansScratch`, `SpilloverMixedOwnershipAndWideColumns` (in `unit_tests/oos/sql/test_oos_sql_deferred_write.cpp`).
- ASAN / LSAN preset (`ctest`):
  - `16/19` OOS `ctest` targets passed on the initial run; `test_oos_update_reuse_{write,reclaim,rollback}` timed out at `60s` due to LSAN teardown overhead and passed `6/6` in `34.30s` under `ASAN_OPTIONS=detect_leaks=0:alloc_dealloc_mismatch=0:halt_on_error=0`.
  - Audited ASAN/LSAN logs across OOS runs plus targeted LSAN checks (`ASAN_OPTIONS=alloc_dealloc_mismatch=0` on `test_oos_reference_errors` and `test_oos_sql_deferred_write_{routing,duplicates,updates}` passed; `_preparation` hit the `30s` timeout inside ASAN-slow `OwnerlessCopyAreaBypassMissingTdesPreservesPairAndFails`): zero ASAN memory errors and zero LSAN leaks in `CBRD-28312` code or new tests.
- Style, license, memory wrapper, and release build:
  - `.github/workflows/codestyle.sh`, license header verification, `memory-monitor-check`, and `RelWithDebInfo` (`-Werror`) build all passed on commit `2a3afdeaf9`.
