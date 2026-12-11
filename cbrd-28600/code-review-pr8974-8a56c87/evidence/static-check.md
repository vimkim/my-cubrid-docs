# cubrid-static-check `8af5558c64`..`8a56c87175`

Base is the merge base of `8af5558c64ae102e2148f75e33bfb8a44797ff01` and `8a56c8717501a89358cbd1e5dbd9b7a58d2a1818`. 1 changed C/C++ files under src/, 1 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 15 s |
| clang-tidy (bugprone-*) | 0 | 6 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 14 s |
| Function complexity (lizard) | 0 | 1 s |
| Total wall time | | 16 s |

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `catcls_get_or_value_from_buffer` | `src/storage/catalog_class.c:3343` | 21 → 20 (-1) | 159 → 161 (+2) |  |

- 1 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.

## Setup notes

- Compile database: `/home/vimkim/gh/cb/CBRD-28600/.lsp/debug_gcc/server/a5ddbb174750df464f85606a8b33852b13e4146e0db8b219d17eb92fc9ccc598/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-28600`.
