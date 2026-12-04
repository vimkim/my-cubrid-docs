# cubrid-static-check `a76b0c0f68`..`1c88c9da61`

Base is the merge base of `a76b0c0f689b3148eb70d63901817872bfbdd3ce` and `1c88c9da614efc872aef03eac48c43f8a2e58639`. 1 changed C/C++ files under src/, 1 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 72 s |
| clang-tidy (bugprone-*) | 0 | 9 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 8 s |
| Function complexity (lizard) | 0 | 1 s |
| Total wall time | | 73 s |

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `heap_attrinfo_transform_variable_to_disk` | `src/storage/heap_file.c:15787` | 29 → 26 (-3) | 174 → 137 (-37) |  |
| `heap_attrinfo_dbvalue_to_recdes` | `src/storage/heap_file.c:15238` | 15 → 12 (-3) | 91 → 57 (-34) |  |
| `heap_attrvalue_copy_lob` | `src/storage/heap_file.c:15189` | new, 5 | new, 47 |  |

- 3 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.

## Setup notes

- Compile database: `build_preset_debug_gcc/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-27884-pr-8369`.
