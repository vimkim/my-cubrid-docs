# cubrid-static-check `fc874e82ad`..`57c6925c23`

Base is the merge base of `fc874e82ad819596628c9503d260dfd7b7b0756a` and `57c6925c23650f72e720fca51b006c962d781fc1`. 6 changed C/C++ files under src/, 4 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 45 s |
| clang-tidy (bugprone-*) | 0 | 11 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 10 s |
| Function complexity (lizard) | 0 | 3 s |
| Total wall time | | 46 s |

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `heap_update_relocation` | `src/storage/heap_file.c:30167` | 43 | 337 → 339 (+2) |  |
| `heap_update_home` | `src/storage/heap_file.c:30515` | 36 | 251 → 253 (+2) |  |
| `compactdb_start` | `src/executables/compactdb.c:168` | 30 → 32 (+2) | 182 → 190 (+8) |  |
| `heap_update_bigone` | `src/storage/heap_file.c:29945` | 22 | 212 → 214 (+2) |  |
| `process_class` | `src/executables/compactdb.c:367` | 17 | 126 → 131 (+5) |  |
| `xboot_compact_rewrite_instance` | `src/storage/compactdb_sr.c:593` | new, 14 | new, 91 |  |
| `process_value` | `src/storage/compactdb_sr.c:88` | 11 | 71 → 73 (+2) |  |
| `process_object` | `src/executables/compactdb.c:508` | 7 → 8 (+1) | 42 → 46 (+4) |  |
| `heap_insert_handle_multipage_record` | `src/storage/heap_file.c:28078` | 5 | 34 → 36 (+2) |  |
| `compact_force_row` | `src/storage/compactdb_sr.c:535` | new, 4 | new, 36 |  |
| `compact_rewrite_needed` | `src/storage/compactdb_sr.c:520` | new, 4 | new, 6 |  |
| `disk_update_instance` | `src/executables/compactdb.c:705` | 8 → 3 (-5) | 58 → 27 (-31) |  |
| `heap_may_write_bigone` | `src/storage/heap_file.c:1242` | new, 2 | new, 4 |  |
| `boot_compact_rewrite_instance` | `src/communication/network_interface_cl.c:1935` | new, 1 | new, 12 |  |

- 14 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.

## Setup notes

- Compile database: `~/gh/cb/CBRD-27924/build_preset_debug_gcc/compile_commands.json`, generated for `~/gh/cb/CBRD-27924`.
- 2 changed headers. cppcheck and clang-tidy see them only through the changed .c/.cpp files that include them.
