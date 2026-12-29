# cubrid-static-check `d0f62c4400`..`361b4c1203`

Base is the merge base of `d0f62c4400d4cb86b3452bd186981f89012cc2de` and `361b4c120330a66f9a0d7b0462ef992e47e3186b`. 20 changed C/C++ files under src/, 12 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 112 s |
| clang-tidy (bugprone-*) | 0 | 29 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 33 s |
| Function complexity (lizard) | 6 | 13 s |
| Total wall time | | 114 s |

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `obt_apply_assignments` | `src/object/object_template.c:2501` | 85 → 91 (+6) | 380 → 392 (+12) | **large increase** |
| `do_promote_partition_list` | `src/query/execute_schema.c:8301` | 22 → 28 (+6) | 148 → 179 (+31) | **large increase** |
| `heap_relocate_workspace_lob_values` | `src/storage/heap_file.c:18031` | new, 24 | new, 97 | **large increase** |
| `xlocator_relocate_lobs` | `src/transaction/locator_sr.c:17181` | new, 21 | new, 149 | **large increase** |
| `heap_object_relocate_lobs` | `src/storage/heap_file.c:28987` | new, 18 | new, 97 | **large increase** |
| `locator_finalize_oos_record` | `src/transaction/locator_sr.c:7257` | 11 → 17 (+6) | 32 → 49 (+17) | **large increase** |
| `locator_mflush` | `src/transaction/locator_cl.c:4677` | 69 → 72 (+3) | 454 → 459 (+5) |  |
| `locator_resolve_internal_lob_dml_slots` | `src/transaction/locator_sr.c:9789` | 31 → 34 (+3) | 166 → 179 (+13) |  |
| `heap_attrinfo_transform_variable_to_disk` | `src/storage/heap_file.c:18453` | 31 | 154 |  |
| `heap_attrinfo_set_uninitialized` | `src/storage/heap_file.c:15901` | 27 → 28 (+1) | 133 → 140 (+7) |  |
| `elo_copy` | `src/object/elo.c:233` | 22 → 26 (+4) | 142 → 152 (+10) |  |
| `xlocator_upgrade_instances_domain` | `src/transaction/locator_sr.c:16995` | 24 | 167 |  |
| `elo_copy_with_prefix` | `src/object/elo.c:402` | 18 → 21 (+3) | 136 → 143 (+7) |  |
| `locator_internal_flush_instance` | `src/transaction/locator_cl.c:5217` | 20 → 21 (+1) | 87 → 90 (+3) |  |
| `heap_lob_copy_to_column_dir` | `src/storage/heap_file.c:16663` | new, 14 | new, 64 |  |
| `heap_attrinfo_dbvalue_to_recdes` | `src/storage/heap_file.c:17411` | 12 | 57 |  |
| `es_os_move_file_noreplace_abs` | `src/storage/es_posix.c:974` | new, 11 | new, 39 |  |
| `heap_relocate_workspace_lobs` | `src/storage/heap_file.c:18132` | new, 11 | new, 49 |  |
| `heap_lob_owner_class` | `src/storage/heap_file.c:17976` | new, 10 | new, 42 |  |
| `heap_lob_is_same_top_level` | `src/storage/heap_file.c:17958` | new, 9 | new, 11 |  |
| `heap_lob_path_relative` | `src/storage/heap_file.c:17895` | new, 7 | new, 22 |  |
| `heap_lob_file_is_missing` | `src/storage/heap_file.c:17930` | new, 6 | new, 16 |  |
| `heap_prepare_record_keep_header` | `src/storage/heap_file.c:17822` | new, 6 | new, 27 |  |
| `xes_posix_move_file_with_prefix` | `src/storage/es_posix.c:924` | 5 → 6 (+1) | 33 → 40 (+7) |  |
| `locator_relocate_lobs` | `src/communication/network_interface_cl.c:11890` | new, 5 | new, 38 |  |
| `locator_class_has_lobfile_attribute` | `src/transaction/locator_cl.c:4618` | new, 4 | new, 20 |  |
| `locator_mflush_set_dirty` | `src/transaction/locator_cl.c:4096` | 2 → 4 (+2) | 11 → 18 (+7) |  |
| `heap_lob_path_is_under` | `src/storage/heap_file.c:17920` | new, 3 | new, 6 |  |
| `heap_prepare_oos_record` | `src/storage/heap_file.c:17873` | 9 → 3 (-6) | 39 → 17 (-22) |  |
| `heap_attrvalue_copy_lob` | `src/storage/heap_file.c:17391` | 6 → 2 (-4) | 48 → 18 (-30) |  |

- 38 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.
- 8 more changed functions not shown

## Setup notes

- Compile database: `/home/vimkim/gh/cb/CBRD-27892/.lsp/debug_gcc/server/b686d5693be6097db5d1995c052ac5f478858f63a0f131f8e8385670aca7276c/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-27892`.
- 8 changed headers. cppcheck and clang-tidy see them only through the changed .c/.cpp files that include them.
