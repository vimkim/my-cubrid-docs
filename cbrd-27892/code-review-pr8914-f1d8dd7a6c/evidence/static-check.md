cubrid-static-check: analyzing 20 files in /mnt/nvme/data-5/tmp/cubrid-static-check-7egxylye
# cubrid-static-check `60f8fbe6a6`..`f1d8dd7a6c`

Base is the merge base of `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7` and `f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1`. 20 changed C/C++ files under src/, 12 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0, **incomplete** | 187 s |
| clang-tidy (bugprone-*) | 0 | 55 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 36 s |
| Function complexity (lizard) | 6 | 22 s |
| Total wall time | | 190 s |

## cppcheck (high-signal rules)

Nothing new.

Not fully analyzed, so findings there can be missing:

- base `src/storage/heap_file.c`: timed out after 180 s
- `src/storage/heap_file.c`: base side not comparable, 18 head findings not compared

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `obt_apply_assignments` | `src/object/object_template.c:2499` | 85 → 91 (+6) | 380 → 389 (+9) | **large increase** |
| `do_promote_partition_list` | `src/query/execute_schema.c:8282` | 22 → 28 (+6) | 148 → 179 (+31) | **large increase** |
| `heap_relocate_workspace_lob_values` | `src/storage/heap_file.c:17997` | new, 24 | new, 97 | **large increase** |
| `xlocator_relocate_lobs` | `src/transaction/locator_sr.c:17098` | new, 21 | new, 149 | **large increase** |
| `heap_object_relocate_lobs` | `src/storage/heap_file.c:28937` | new, 18 | new, 97 | **large increase** |
| `locator_finalize_oos_record` | `src/transaction/locator_sr.c:7226` | 11 → 17 (+6) | 32 → 49 (+17) | **large increase** |
| `locator_mflush` | `src/transaction/locator_cl.c:4670` | 69 → 73 (+4) | 454 → 458 (+4) |  |
| `locator_resolve_internal_lob_dml_slots` | `src/transaction/locator_sr.c:9753` | 31 → 34 (+3) | 166 → 179 (+13) |  |
| `heap_attrinfo_transform_variable_to_disk` | `src/storage/heap_file.c:18419` | 31 | 154 |  |
| `heap_attrinfo_set_uninitialized` | `src/storage/heap_file.c:15868` | 27 → 28 (+1) | 133 → 140 (+7) |  |
| `elo_copy` | `src/object/elo.c:233` | 22 → 26 (+4) | 142 → 152 (+10) |  |
| `xlocator_upgrade_instances_domain` | `src/transaction/locator_sr.c:16912` | 24 | 167 |  |
| `elo_copy_with_prefix` | `src/object/elo.c:402` | 18 → 21 (+3) | 136 → 143 (+7) |  |
| `locator_internal_flush_instance` | `src/transaction/locator_cl.c:5209` | 20 → 21 (+1) | 87 → 90 (+3) |  |
| `heap_lob_copy_to_column_dir` | `src/storage/heap_file.c:16630` | new, 14 | new, 64 |  |
| `heap_attrinfo_dbvalue_to_recdes` | `src/storage/heap_file.c:17378` | 12 | 57 |  |
| `es_os_move_file_noreplace_abs` | `src/storage/es_posix.c:953` | new, 11 | new, 39 |  |
| `heap_relocate_workspace_lobs` | `src/storage/heap_file.c:18098` | new, 11 | new, 49 |  |
| `heap_lob_owner_class` | `src/storage/heap_file.c:17942` | new, 10 | new, 42 |  |
| `heap_lob_is_same_top_level` | `src/storage/heap_file.c:17924` | new, 9 | new, 11 |  |
| `heap_lob_path_relative` | `src/storage/heap_file.c:17861` | new, 7 | new, 22 |  |
| `heap_lob_file_is_missing` | `src/storage/heap_file.c:17896` | new, 6 | new, 16 |  |
| `heap_prepare_record_keep_header` | `src/storage/heap_file.c:17788` | new, 6 | new, 27 |  |
| `xes_posix_move_file_with_prefix` | `src/storage/es_posix.c:903` | 5 → 6 (+1) | 33 → 40 (+7) |  |
| `locator_relocate_lobs` | `src/communication/network_interface_cl.c:11786` | new, 5 | new, 38 |  |
| `locator_class_has_lobfile_attribute` | `src/transaction/locator_cl.c:4611` | new, 4 | new, 20 |  |
| `heap_lob_path_is_under` | `src/storage/heap_file.c:17886` | new, 3 | new, 6 |  |
| `heap_prepare_oos_record` | `src/storage/heap_file.c:17839` | 9 → 3 (-6) | 39 → 17 (-22) |  |
| `heap_attrvalue_copy_lob` | `src/storage/heap_file.c:17358` | 6 → 2 (-4) | 48 → 18 (-30) |  |
| `heap_lob_path_is_top_level` | `src/storage/heap_file.c:17916` | new, 2 | new, 5 |  |

- 37 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.
- 7 more changed functions not shown

## Setup notes

- Compile database: `/home/vimkim/gh/cb/CBRD-27892/.lsp/debug_gcc/server/854d610e05300c5ca0d0fb4bc8ab2bb6208f00b0bb0d10fadc2e782e315b3e79/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-27892`.
- 8 changed headers. cppcheck and clang-tidy see them only through the changed .c/.cpp files that include them.
