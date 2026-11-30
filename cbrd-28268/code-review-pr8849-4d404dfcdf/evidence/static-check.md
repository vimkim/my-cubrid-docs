cubrid-static-check: analyzing 7 files in /mnt/nvme/data-5/tmp/cubrid-static-check-ssniqqel
# cubrid-static-check `26c69b7c69`..`4d404dfcdf`

Base is the merge base of `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` and `4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`. 7 changed C/C++ files under src/, 4 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 36 s |
| clang-tidy (bugprone-*) | 0 | 8 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 9 s |
| Function complexity (lizard) | 0 | 2 s |
| Total wall time | | 37 s |

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `xboot_initialize_server` | `src/transaction/boot_sr.c:1386` | 88 → 89 (+1) | 552 → 560 (+8) |  |
| `boot_remove_all_volumes` | `src/transaction/boot_sr.c:5308` | 15 | 114 → 116 (+2) |  |
| `db_set_page_size` | `src/storage/storage_common.c:64` | 6 | 20 |  |
| `heap_manager_initialize` | `src/storage/heap_file.c:3984` | 4 | 33 → 31 (-2) |  |
| `heap_oos_check_trigger_threshold_for_page_size` | `src/storage/heap_file.c:14324` | new, 4 | new, 13 |  |
| `db_user_page_size_for_io_page_size` | `src/storage/storage_common.c:95` | new, 1 | new, 4 |  |
| `heap_max_slotted_reclength_for_page_size` | `src/storage/heap_file.c:3968` | new, 1 | new, 6 |  |
| `heap_nonheader_page_capacity_for_page_size` | `src/storage/heap_file.c:30424` | new, 1 | new, 4 |  |
| `heap_nonheader_page_capacity` | `src/storage/heap_file.c:30418` | 1 | 4 |  |
| `heap_oos_auto_inline_target_size_for_page_size` | `src/storage/heap_file.c:14283` | new, 1 | new, 17 |  |
| `heap_oos_auto_inline_target_size` | `src/storage/heap_file.c:14273` | 1 | 17 → 4 (-13) |  |
| `heap_oos_check_trigger_threshold` | `src/storage/heap_file.c:14309` | 4 → 1 (-3) | 12 → 4 (-8) |  |
| `spage_max_record_size_for_page_size` | `src/storage/slotted_page.c:854` | new, 1 | new, 4 |  |
| `spage_max_record_size` | `src/storage/slotted_page.c:842` | 1 | 4 |  |

- 14 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.

## Setup notes

- Compile database: `/home/vimkim/gh/cb/CBRD-28268-pr-8849/build_preset_debug_gcc/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-28268-pr-8849`.
- 3 changed headers. cppcheck and clang-tidy see them only through the changed .c/.cpp files that include them.
