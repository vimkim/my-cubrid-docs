# cubrid-static-check `8a9da4defa`..`75fbefec84`

Base is the merge base of `8a9da4defad634c804dd87b15017e08552c6b355` and `75fbefec84c2e2496de67d57e728279e0c9c4162`. 3 changed C/C++ files under src/, 2 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 19 s |
| clang-tidy (bugprone-*) | 0, **incomplete** | 5 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 8 s |
| Function complexity (lizard) | 0 | 1 s |
| Total wall time | | 20 s |

## clang-tidy (bugprone-*)

Nothing new.

Not fully analyzed, so findings there can be missing:

- base `src/storage/file_manager.c`: clang-tidy exited 1: Error while processing /mnt/nvme/data-5/tmp/cubrid-static-check-6h9jki2u/base/src/storage/file_manager.c.
- base `src/storage/page_buffer.c`: clang-tidy exited 1: Error while processing /mnt/nvme/data-5/tmp/cubrid-static-check-6h9jki2u/base/src/storage/page_buffer.c.
- head `src/storage/file_manager.c`: clang-tidy exited 1: Error while processing /mnt/nvme/data-5/tmp/cubrid-static-check-6h9jki2u/head/src/storage/file_manager.c.
- head `src/storage/page_buffer.c`: clang-tidy exited 1: Error while processing /mnt/nvme/data-5/tmp/cubrid-static-check-6h9jki2u/head/src/storage/page_buffer.c.
- `src/storage/file_manager.c`: base side not comparable, 3 head findings not compared
- `src/storage/page_buffer.c`: base side not comparable, 8 head findings not compared

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `pgbuf_fix_release` | `src/storage/page_buffer.c:2267` | 77 | 448 |  |
| `pgbuf_claim_bcb_for_fix` | `src/storage/page_buffer.c:9051` | 36 → 35 (-1) | 226 |  |
| `file_destroy` | `src/storage/file_manager.c:4058` | 34 | 253 |  |
| `file_sector_map_dealloc_temp` | `src/storage/file_manager.c:3995` | 8 | 52 |  |
| `pgbuf_simple_fix` | `src/storage/page_buffer.c:2734` | 10 → 3 (-7) | 83 → 35 (-48) |  |

- 5 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.

## Setup notes

- Compile database: `/home/vimkim/gh/cb/CBRD-27630/build_preset_release_gcc_nounit/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-27630`.
- 1 changed headers. cppcheck and clang-tidy see them only through the changed .c/.cpp files that include them.
