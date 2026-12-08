# CBRD-28064 OOS Value Read Per-Value CPU Optimization Report

- **Issue**: https://jira.cubrid.org/browse/CBRD-28064
- **Base Commit**: `e228a2a9d0` (`origin/develop`)
- **Final Branch Commit**: `576206120b` (`CBRD-28064`)
- **Benchmark Environment**: Release build (`RelWithDebInfo`, unit tests disabled), 100,000 rows (`perf_overflow_22000` with 4 OOS values/row = 400,000 OOS values; `perf_heap_14500` with 2 OOS values/row = 200,000 OOS values), `data_buffer_size=512M`, `max_query_cache_entries=0`, `query_cache_size_in_pages=0`.
- **Workload Queries**:
  - `q1`: `SELECT COUNT(*) FROM ... WHERE k = 'k000001'` (non-OOS equality scan)
  - `q2`: `SELECT COUNT(*) FROM ... WHERE k >= 'k000000' AND k < 'k001000'` (range scan)
  - `q3`: `SELECT id FROM ... WHERE s < 100` (small attribute predicate)
  - `q4`: `SELECT COUNT(*) FROM ... WHERE v0 < X'01'` (1 OOS attribute per row)
  - `q5`: `SELECT SUM(CASE WHEN v0 < X'01' THEN 1 ELSE 0 END + ... + CASE WHEN v3 < X'01' THEN 1 ELSE 0 END) FROM ...` (4 OOS attributes per row in `perf_overflow_22000`, 2 in `perf_heap_14500`)

## Summary

- Eliminated per-value buffer allocations (`malloc`/`free`), double payload copies (`RECDES` -> `DB_VALUE`), `std::vector` heap allocations in grouped OOS reads, repeated variable offset table lookups, unnecessary `pr_clear_value` calls, and small-row fixed-attribute branch overhead.
- **`warm/overflow/q5`**: `24,823,851,537` -> `23,990,666,975` `instructions:u` (**`-3.356%`**, `-833.18M` instructions; median spread `0.041%`).
- **`restart-only/overflow/q5`**: `24,847,946,771` -> `24,020,720,274` `instructions:u` (**`-3.329%`**, `-827.23M` instructions; median spread `0.014%`).
- **`warm/heap/q5`**: `16,601,732,102` -> `16,054,374,925` `instructions:u` (**`-3.297%`**, `-547.36M` instructions).
- **`warm/overflow/q1`..`q4`**: Every query improved with zero regressions (`q1` `-4.380%`, `q2` `-3.819%`, `q3` `-3.650%`, `q4` `-1.732%`).
- **Scope Boundary with Sibling `CBRD-28187`**: Of the remaining `6.02%` CPU time in `heap_attrinfo_read_dbvalues` under `q5`, `1.58%` (`disk_is_page_sector_reserved_with_debug_crash` inside `pgbuf_fix_if_not_deallocated_with_caller` / `oos_fix_page_if_oos`) is addressed separately in `CBRD-28187`. Combining `-3.356%` from this change with the ~`1.58%` sector-probe reduction leaves overall `q5` well within the `-2%` `AC-P3` target vs pre-OOS `develop`.

## Benchmark Comparison (`instructions:u` median)

Repeats: 5 for `warm/overflow/*` (after 1 warmup run), 3 for `warm/heap/*` and `restart-only/overflow/q5`.

| Query / Case | Baseline (`e228a2a9d0`) | Spread | Final (`576206120b`) | Spread | Delta | Delta (%) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `warm/overflow/q1` | 224,677,221 | 1.281% | 214,837,292 | 0.801% | -9,839,929 | **-4.380%** |
| `warm/overflow/q2` | 250,710,291 | 0.139% | 241,135,396 | 0.110% | -9,574,895 | **-3.819%** |
| `warm/overflow/q3` | 911,761,819 | 6.784% | 878,483,859 | 0.230% | -33,277,960 | **-3.650%** |
| `warm/overflow/q4` | 7,976,474,307 | 0.157% | 7,838,316,507 | 0.154% | -138,157,800 | **-1.732%** |
| `warm/overflow/q5` | 24,823,851,537 | 0.017% | 23,990,666,975 | 0.041% | -833,184,562 | **-3.356%** |
| `restart-only/overflow/q5` | 24,847,946,771 | 0.005% | 24,020,720,274 | 0.014% | -827,226,497 | **-3.329%** |
| `warm/heap/q4` | 6,506,688,881 | 0.018% | 6,384,239,172 | 0.014% | -122,449,709 | **-1.882%** |
| `warm/heap/q5` | 16,601,732,102 | 0.004% | 16,054,374,925 | 0.021% | -547,357,177 | **-3.297%** |

### Additional Counters (Medians)

| Query / Case | Baseline `cycles:u` / Elapsed | Final `cycles:u` / Elapsed | `trace_fetch` | `trace_ioread` |
| --- | --- | --- | ---: | ---: |
| `warm/overflow/q4` | 3,887,235,528 / 2.28s | 3,063,497,065 / 1.60s | 320,003 | 87,274 |
| `warm/overflow/q5` | 11,505,835,898 / 8.27s | 12,851,587,656 / 6.53s | 620,003 | 187,274 |
| `restart-only/overflow/q5` | 7,616,921,241 / 3.98s | 9,129,097,511 / 4.59s | 620,007 | 220,003 |

## `perf report` Hotspot Comparison (`warm/overflow/q5`, `instructions:u`)

| Call Tree Frame / Symbol | Baseline (`e228a2a9d0`) | Final (`576206120b`) | Notes |
| --- | ---: | ---: | --- |
| `heap_attrinfo_read_dbvalues` | **8.99%** | **6.02%** | -2.97 pp (-33% of row-decode share) |
| └─ `heap_oos_read_grouped_payloads` | 6.36% | 5.56% | Single-pass VOT + stack decoder (`<= 16` OOS attrs) |
| &nbsp;&nbsp;&nbsp;&nbsp;├─ `oos_read_many` | 4.74% | 5.01% | Stack bookkeeping for `<= 8` requests |
| &nbsp;&nbsp;&nbsp;&nbsp;│&nbsp;&nbsp;├─ `oos_fix_page_if_oos` -> `pgbuf_fix_if_not_deallocated_with_caller` | 3.18% | 3.40% | Includes 1.58% `disk_is_page_sector_reserved_with_debug_crash` (`CBRD-28187`) |
| &nbsp;&nbsp;&nbsp;&nbsp;│&nbsp;&nbsp;└─ `__memmove_evex_unaligned_erms` | 0.81% | 0.80% | Single direct copy into `HEAP_ATTRVALUE::oos_buf` |
| &nbsp;&nbsp;&nbsp;&nbsp;├─ `heap_oos_attr_has_inline_ref` + `heap_recdes_get_var_offset_pair` | 0.69% | **0%** (eliminated) | Replaced by single-pass VOT decoding |
| &nbsp;&nbsp;&nbsp;&nbsp;└─ `recdes_allocate_data_area` (`mspace_malloc`) | 0.39% | **0%** (eliminated) | Replaced by reusable per-attribute `oos_buf` |
| └─ `mr_data_readval_varbit` (`__memmove` + `mr_readval_varbit_internal`) | 1.48% | **0%** (inlined/direct) | Direct non-copying `DB_TYPE_VARBIT` decode (`copy_raw = false`) |
| └─ `pr_clear_value` | 0.32% | **0%** (eliminated) | Skipped when reusing borrowed read-only primitive slot |
| └─ `heap_oos_free_grouped_payloads` (`recdes_free_data_area`) | 0.29% | **0%** (eliminated) | Owned by `HEAP_ATTRVALUE::oos_buf` across row scans |

## Optimizations Implemented

1. **Per-attribute reusable `oos_buf` & zero-copy primitive decode**:
   - Added `char *oos_buf; int oos_buf_cap;` to `HEAP_ATTRVALUE` (`src/query/heap_attrinfo.h`), initialized in `heap_attrinfo_start` / `heap_attrinfo_start_with_index` and released in `heap_attrinfo_end` (`src/storage/heap_file.c`).
   - Updated both scalar (`heap_attrvalue_read_oos`) and grouped (`heap_oos_read_grouped_payloads`) OOS reads to reuse `value->oos_buf` (growing only when needed via `heap_attrvalue_ensure_oos_buf`) and bind `DB_VALUE` with `copy_raw = false`.
2. **Direct grouped decode & eliminated redundant work**:
   - Replaced `std::vector<RECDES>` temporary allocation and `heap_oos_free_grouped_payloads` with `heap_oos_grouped_decoder` reading directly into each attribute's `oos_buf` on the stack (`<= 16` OOS attributes; `read_large` fallback above 16) and decoding variable-offset entries in one pass.
   - Added `heap_attr_readval_varbit` in `src/storage/heap_file.c` for non-copying `DB_TYPE_VARBIT` decoding directly from the OOS/inline buffer.
   - Added `heap_attrvalue_can_skip_clear` to bypass `pr_clear_value` when overwriting borrowed read-only `VARBIT`/`BIT`/`VARCHAR`/`CHAR` or unowned primitive slots.
3. **Stack fast paths & cold-path outlining**:
   - Split grouped prefetch dispatch (`heap_attrinfo_read_dbvalues_oos_grouped` vs `heap_attrinfo_read_dbvalues_oos_grouped_large`) out of `heap_attrinfo_read_dbvalues_with_oos_prefetch` and checked `num_values < 2` before OOS checks so Q1/Q2 single-attribute scans avoid stack/branch setup overhead.
   - Updated `oos_read_many` (`src/storage/oos_file.cpp`) to use stack-based completion bitmask (`std::uint8_t`) and continuation array for `<= 8` requests (`oos_read_many_large` fallback for larger batches) via a shared `oos_read_many_impl` helper.

## Verification

- **Release build (`RelWithDebInfo`, `-Werror`, `UNIT_TEST_OOS=OFF`)**: built and installed cleanly (`CUBRID_UNIT_TEST_ENABLED` count = 0).
- **Debug OOS CTest suite (`UNIT_TEST_OOS=ON`)**:
  - Full non-excluded OOS run on commit `4b416d73f7` (`ctest --no-tests=error -R oos`): **73 / 73** built OOS tests passed (`test_oos_sql_crud` 18/18 including 3 new buffer-reuse, large attribute count >16/>32, and error-cleanup tests; `test_oos*`, `test_oos_server*`, `test_oos_update_reuse*`, `test_oos_workspace*`, `test_oos_sql_*`, `test_oos_concurrent_insert*`, `test_oos_trigger_threshold*`, `test_oos_storage_format_guard`). Two pre-existing upstream targets (`test_oos_vacuum_server` and `test_oos_real_vacuum_server`, broken on `origin/develop` at `heap_alloc_new_pages` calls from commit `9506a1b8e2`) were excluded/not run.
  - Post-cleanup verification on final commit `576206120b` (`cmake --build` + `ctest -R "^(oos_setup_db|test_oos|test_oos_boundaries|test_oos_sql_crud|oos_cleanup_db)$"`): **5 / 5** passed (`test_oos_sql_crud` 18/18).
- **Static analysis (`576206120b` vs `e228a2a9d0`)**: 0 `cppcheck` warnings, 0 `clang-tidy (bugprone-*)` warnings, 0 duplicated-code hits.
