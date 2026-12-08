# cubrid-static-check `2a3afdeaf9`..`1cc8b9c104`

Base is the merge base of `2a3afdeaf918412d3dfae67b2cdb214da55b6b0f` and `1cc8b9c104e47c9c5537e2429130c3b66d2d0ee9`. 1 changed C/C++ files under src/, 1 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 78 s |
| clang-tidy (bugprone-*) | 0 | 11 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 11 s |
| Function complexity (lizard) | 1 | 3 s |
| Total wall time | | 79 s |

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `heap_attrinfo_prepare_oos_insert_requests` | `src/storage/heap_file.c:15320` | 5 → 10 (+5) | 33 → 57 (+24) | **large increase** |

- 1 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.

## Setup notes

- Compile database: `/home/vimkim/gh/cb/CBRD-28312-pr-9033/.lsp/debug_gcc/server/485434a40a0f722cc4a788f57c6902b54cdb8f02536bfc42ac0ed0bb66362a76/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-28312-pr-9033`.
