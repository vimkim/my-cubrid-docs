# cubrid-static-check `7ccb5bc867`..`5897202a99`

Base is the merge base of `7ccb5bc867707a637f8bd82ea8dbf30522b3466f` and `5897202a99cb747c0396562c57eb3431c3aa41f0`. 1 changed C/C++ files under src/, 1 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 44 s |
| clang-tidy (bugprone-*) | 0 | 10 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 17 s |
| Function complexity (lizard) | 0 | 2 s |
| Total wall time | | 45 s |

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `log_repl_data_dump` | `src/transaction/log_manager.c:6469` | 1 → 2 (+1) | 16 → 22 (+6) |  |

- 1 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.

## Setup notes

- Compile database: `/home/vimkim/gh/cb/CBRD-28496/.lsp/debug_gcc/server/a5ccdfe2e7911e0fde644ee6fd81667451a15acaefeba19f3a74c95bd491e8df/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-28496`.
exit=0
