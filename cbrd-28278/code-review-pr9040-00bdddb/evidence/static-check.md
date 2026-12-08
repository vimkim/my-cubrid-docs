# cubrid-static-check `e228a2a9d0`..`00bdddbcac`

Base is the merge base of `e228a2a9d0342c4c0c04950932300f467a1d3a5c` and `00bdddbcacdda69da8f566e5176abf3104e8acd6`. 10 changed C/C++ files under src/, 7 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 139 s |
| clang-tidy (bugprone-*) | 1 | 10 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 9 s |
| Function complexity (lizard) | 4 | 3 s |
| Total wall time | | 140 s |

## clang-tidy (bugprone-*)

- `src/storage/oos_file.cpp:1173` **bugprone-empty-catch**: empty catch statements hide issues; to handle exceptions appropriately, consider re-throwing, handling, or avoiding catch altogether

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `oos_delete_chain` | `src/storage/oos_file.cpp:3783` | 19 → 36 (+17) | 134 → 215 (+81) | **large increase** |
| `oos_reclaim_notified_chains` | `src/storage/oos_file.cpp:4908` | 21 → 30 (+9) | 102 → 139 (+37) | **large increase** |
| `oos_rv_reclaim_on_postpone` | `src/storage/oos_file.cpp:4659` | 17 → 24 (+7) | 100 → 134 (+34) | **large increase** |
| `oos_reclaim_batch_context::delete_ref` | `src/storage/oos_file.cpp:4531` | new, 15 | new, 100 | **large increase** |
| `locator_update_force` | `src/transaction/locator_sr.c:7382` | 113 → 114 (+1) | 738 → 743 (+5) |  |
| `or_get_current_representation` | `src/base/object_representation_sr.c:2409` | 59 → 60 (+1) | 525 → 530 (+5) |  |
| `vacuum_heap_page` | `src/query/vacuum.c:1679` | 48 | 352 → 351 (-1) |  |
| `locator_insert_force` | `src/transaction/locator_sr.c:6842` | 44 | 353 |  |
| `locator_delete_force_internal` | `src/transaction/locator_sr.c:8360` | 40 → 41 (+1) | 287 → 291 (+4) |  |
| `vacuum_heap_prepare_record` | `src/query/vacuum.c:2048` | 35 → 37 (+2) | 290 → 297 (+7) |  |
| `heap_attrinfo_determine_disk_layout` | `src/storage/heap_file.c:14894` | 26 | 141 → 133 (-8) |  |
| `or_get_all_representation` | `src/base/object_representation_sr.c:3168` | 18 | 199 → 200 (+1) |  |
| `or_get_old_representation` | `src/base/object_representation_sr.c:2961` | 15 → 16 (+1) | 191 → 196 (+5) |  |
| `heap_oos_find_vfid_internal` | `src/storage/heap_file.c:15043` | 11 → 14 (+3) | 98 → 122 (+24) |  |
| `heap_scancache_start_internal` | `src/storage/heap_file.c:7091` | 14 | 120 → 122 (+2) |  |
| `oos_stats_record_delete` | `src/storage/oos_file.cpp:1142` | new, 14 | new, 80 |  |
| `cubload::server_object_loader::finish_line` | `src/loaddb/load_server_loader.cpp:884` | 13 | 80 |  |
| `locator_finalize_oos_record` | `src/transaction/locator_sr.c:6769` | 12 | 31 → 32 (+1) |  |
| `heap_oos_needs_record_preparation` | `src/storage/heap_oos.cpp:119` | 10 → 11 (+1) | 35 → 43 (+8) |  |
| `heap_scancache_switch_class` | `src/storage/heap_file.c:7633` | 9 | 36 → 37 (+1) |  |
| `heap_scancache_reset_modify` | `src/storage/heap_file.c:7357` | 8 | 57 → 59 (+2) |  |
| `oos_stats_flush_header_updates` | `src/storage/oos_file.cpp:1101` | new, 8 | new, 39 |  |
| `oos_stats_update_internal` | `src/storage/oos_file.cpp:1054` | 8 | 43 |  |
| `heap_scancache_quick_end` | `src/storage/heap_file.c:7520` | 6 | 58 → 59 (+1) |  |
| `oos_consume_test_reclaim_failure` | `src/storage/oos_file.cpp:3721` | new, 6 | new, 29 |  |
| `oos_fix_expected_chunk` | `src/storage/oos_file.cpp:3564` | 7 → 6 (-1) | 54 → 33 (-21) |  |
| `oos_probe_chunk_on_fixed_page` | `src/storage/oos_file.cpp:3531` | new, 4 | new, 16 |  |
| `oos_read_chunk_header_on_fixed_page` | `src/storage/oos_file.cpp:3498` | new, 4 | new, 31 |  |
| `oos_reclaim_finish_page` | `src/storage/oos_file.cpp:3752` | new, 4 | new, 29 |  |
| `oos_reclaim_batch_context::release_held_page` | `src/storage/oos_file.cpp:4510` | new, 3 | new, 14 |  |

- 36 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.
- 6 more changed functions not shown

## Setup notes

- Compile database: `/home/vimkim/gh/cb/CBRD-28278-pr-9040/.lsp/debug_gcc/server/4451f2f560990f4edbbe77c1eeb611080e3ccdcb9aa915a2bc8caf75fc8d24ca/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-28278-pr-9040`.
- 3 changed headers. cppcheck and clang-tidy see them only through the changed .c/.cpp files that include them.
exit=1
