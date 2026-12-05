# cubrid-static-check `7c02f03bcb`..`e6775d8697`

Base is the merge base of `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` and `e6775d8697e72bedbc393f240af7ce20b2a68d2a`. 1 changed C/C++ files under src/, 1 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 64 s |
| clang-tidy (bugprone-*) | 0 | 8 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 8 s |
| Function complexity (lizard) | 0 | 1 s |
| Total wall time | | 65 s |

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `heap_attrinfo_transform_variable_to_disk` | `src/storage/heap_file.c:15788` | 29 → 26 (-3) | 174 → 137 (-37) |  |
| `heap_attrinfo_dbvalue_to_recdes` | `src/storage/heap_file.c:15239` | 15 → 12 (-3) | 91 → 57 (-34) |  |
| `heap_attrvalue_copy_lob` | `src/storage/heap_file.c:15189` | new, 5 | new, 48 |  |

- 3 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.

## Setup notes

- Compile database: `build_preset_debug_gcc/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-27884-pr-8369`.
