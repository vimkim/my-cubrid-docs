cubrid-static-check: analyzing 1 files in /mnt/nvme/data-5/tmp/cubrid-static-check-oa5bmqm2
# cubrid-static-check `171a4991d1`..`492c574637`

Base is the merge base of `171a4991d1b545c5a80eea324c19f763251ed2cc` and `492c57463761a38f95fed392c5645e379675d479`. 1 changed C/C++ files under src/, 1 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 15 s |
| clang-tidy (bugprone-*) | 0 | 4 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 7 s |
| Function complexity (lizard) | 0 | 1 s |
| Total wall time | | 16 s |

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `do_alter_one_clause_with_template` | `src/query/execute_schema.c:460` | 197 → 198 (+1) | 1092 → 1102 (+10) |  |
| `do_alter_may_widen_instance_attributes` | `src/query/execute_schema.c:15461` | 8 | 19 → 22 (+3) |  |

- 2 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.

## Setup notes

- Compile database: `/home/vimkim/gh/cb/CBRD-28051-pr-8844/.lsp/debug_gcc/server/4a2052881a001a861d7a278ccd21186146fec050b399492f86eba86d72ab42a1/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-28051-pr-8844`.
