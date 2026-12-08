# cubrid-static-check `e228a2a9d0`..`2a3afdeaf9`

Base is the merge base of `e228a2a9d0342c4c0c04950932300f467a1d3a5c` and `2a3afdeaf918412d3dfae67b2cdb214da55b6b0f`. 16 changed C/C++ files under src/, 9 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 50 s |
| clang-tidy (bugprone-*) | 0 | 10 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 11 s |
| Function complexity (lizard) | 3 | 4 s |
| Total wall time | | 51 s |

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `heap_attrinfo_transform_to_disk_internal` | `src/storage/heap_file.c:16065` | 30 → 38 (+8) | 156 → 181 (+25) | **large increase** |
| `heap_recdes_get_oos_refs_impl` | `src/storage/heap_file.c:35605` | new, 15 | new, 79 | **large increase** |
| `heap_attrinfo_serialize_oos_value` | `src/storage/heap_file.c:15274` | 5 → 12 (+7) | 21 → 44 (+23) | **large increase** |
| `locator_update_force` | `src/transaction/locator_sr.c:7387` | 113 | 738 |  |
| `locator_insert_force` | `src/transaction/locator_sr.c:6841` | 44 → 47 (+3) | 353 → 359 (+6) |  |
| `redistribute_partition_data` | `src/transaction/locator_sr.c:15426` | 38 | 254 |  |
| `locator_attribute_info_force` | `src/transaction/locator_sr.c:10028` | 37 | 221 → 222 (+1) |  |
| `heap_oos_finalize_record` | `src/storage/heap_oos.cpp:208` | 29 | 135 → 133 (-2) |  |
| `qexec_remove_duplicates_for_replace` | `src/query/query_executor.c:21793` | 29 | 206 |  |
| `qexec_oid_of_duplicate_key_update` | `src/query/query_executor.c:22023` | 28 | 187 |  |
| `heap_attrinfo_determine_disk_layout` | `src/storage/heap_file.c:14889` | 26 | 141 |  |
| `xlocator_upgrade_instances_domain` | `src/transaction/locator_sr.c:14946` | 24 | 165 → 167 (+2) |  |
| `cubthread::entry::clear_resources` | `src/thread/thread_entry.cpp:265` | 14 | 76 → 83 (+7) |  |
| `heap_attrinfo_transform_columns_to_disk` | `src/storage/heap_file.c:15976` | 12 | 73 |  |
| `heap_pending_record::reserve_payload_scratch` | `src/storage/heap_pending_record.cpp:111` | new, 12 | new, 41 |  |
| `heap_attrinfo_keep_column_form` | `src/storage/heap_file.c:14820` | 10 | 51 |  |
| `heap_oos_collect_dropped_refs` | `src/storage/heap_oos.cpp:990` | 10 | 67 |  |
| `heap_attrinfo_plan_reused_oos_stubs` | `src/storage/heap_file.c:14499` | 9 | 35 |  |
| `heap_attrinfo_prepare_record` | `src/storage/heap_file.c:15443` | 7 → 8 (+1) | 33 → 34 (+1) |  |
| `heap_oos_publish_reused_in_order` | `src/storage/heap_oos.cpp:167` | 5 → 8 (+3) | 23 → 39 (+16) |  |
| `heap_pending_record::try_alloc_payload` | `src/storage/heap_pending_record.cpp:154` | new, 8 | new, 27 |  |
| `cubthread::entry::entry` | `src/thread/thread_entry.cpp:86` | 7 | 149 → 150 (+1) |  |
| `heap_attrinfo_insert_to_oos` | `src/storage/heap_file.c:15381` | 7 | 55 → 52 (-3) |  |
| `heap_pending_record::heap_pending_record` | `src/storage/heap_pending_record.cpp:51` | new, 6 | new, 25 |  |
| `heap_attrinfo_prepare_oos_insert_requests` | `src/storage/heap_file.c:15320` | 5 | 34 → 33 (-1) |  |
| `heap_pending_record::resolve` | `src/storage/heap_pending_record.cpp:207` | 5 | 8 |  |
| `oos_insert_record_in_fixed_page` | `src/storage/oos_file.cpp:2550` | 3 → 5 (+2) | 62 → 82 (+20) |  |
| `oos_small_vector::resize` | `src/storage/oos_small_vector.hpp:168` | new, 5 | new, 27 |  |
| `heap_pending_record::~heap_pending_record` | `src/storage/heap_pending_record.cpp:92` | 2 → 4 (+2) | 8 → 17 (+9) |  |
| `oos_log_update_drop_intent` | `src/storage/oos_file.cpp:4120` | new, 4 | new, 30 |  |

- 75 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.
- 45 more changed functions not shown

## Setup notes

- Compile database: `/home/vimkim/gh/cb/CBRD-28312-pr-9033/.lsp/debug_gcc/server/485434a40a0f722cc4a788f57c6902b54cdb8f02536bfc42ac0ed0bb66362a76/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-28312-pr-9033`.
- 7 changed headers. cppcheck and clang-tidy see them only through the changed .c/.cpp files that include them.
