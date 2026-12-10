# cubrid-static-check `ce34603339`..`8dc82f6df2`

Base is the merge base of `ce346033393437f62ad6550c5ad7a3dff64c8203` and `8dc82f6df2b44ac9eb7c162ff3f7447a1eb41349`. 5 changed C/C++ files under src/, 4 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 86 s |
| clang-tidy (bugprone-*) | 0 | 9 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 8 s |
| Function complexity (lizard) | 0 | 3 s |
| Total wall time | | 87 s |

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `btsort_put_result_index_leaf` | `src/storage/btree_sort.c:4415` | 39 | 190 → 198 (+8) |  |
| `btree_sort` | `src/storage/btree_sort.c:1037` | 27 → 28 (+1) | 240 → 248 (+8) |  |
| `heap_get_capacity_parallel` | `src/storage/heap_file.c:10892` | 27 | 234 → 239 (+5) |  |
| `heap_capacity_parallel_worker` | `src/storage/heap_file.c:10693` | 18 → 17 (-1) | 129 → 135 (+6) |  |
| `btree_capacity_run_workers` | `src/storage/btree.c:10666` | 12 → 14 (+2) | 134 → 145 (+11) |  |
| `btsort_listfile_execute` | `src/storage/btree_sort.c:2269` | 15 → 13 (-2) | 107 → 106 (-1) |  |
| `btree_capacity_parallel_worker` | `src/storage/btree.c:10557` | 9 | 94 → 95 (+1) |  |
| `btsort_copy_sort_param` | `src/storage/btree_sort.c:2129` | 8 | 73 → 74 (+1) |  |
| `btsort_px_hand_over_stats` | `src/storage/btree_sort.c:2241` | new, 3 | new, 19 |  |
| `btsort_px_initialize_stats` | `src/storage/btree_sort.c:2213` | new, 3 | new, 17 |  |
| `heap_capacity_merge_worker_stats` | `src/storage/heap_file.c:10834` | new, 3 | new, 11 |  |
| `perfmon_take_parallel_stats` | `src/base/perf_monitor.c:3461` | new, 2 | new, 11 |  |

- 12 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.

## Setup notes

- Compile database: `/home/vimkim/gh/cb/CBRD-27460/build_preset_debug_gcc/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-27460`.
- 1 changed headers. cppcheck and clang-tidy see them only through the changed .c/.cpp files that include them.
