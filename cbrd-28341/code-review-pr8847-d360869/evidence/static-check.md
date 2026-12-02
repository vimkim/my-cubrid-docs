# cubrid-static-check `26c69b7c69`..`d360869c57`

Base is the merge base of `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` and `d360869c573f1b5f3d5bdcff511749d20fa62054`. 4 changed C/C++ files under src/, 3 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 41 s |
| clang-tidy (bugprone-*) | 0 | 6 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 8 s |
| Function complexity (lizard) | 0 | 1 s |
| Total wall time | | 42 s |

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `boot_restart_server` | `src/transaction/boot_sr.c:1978` | 129 | 872 → 875 (+3) |  |
| `xboot_shutdown_server` | `src/transaction/boot_sr.c:3114` | 9 | 88 → 90 (+2) |  |
| `log_checkpoint_daemon_destroy` | `src/transaction/log_manager.c:2006` | new, 2 | new, 6 |  |
| `log_is_checkpoint_daemon_available` | `src/transaction/log_manager.c:10799` | new, 2 | new, 8 |  |
| `log_daemons_destroy` | `src/transaction/log_manager.c:11195` | 1 | 8 → 10 (+2) |  |
| `pgbuf_daemons_destroy` | `src/storage/page_buffer.c:18392` | 1 | 7 → 10 (+3) |  |

- 6 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.

## Setup notes

- Compile database: `/home/vimkim/gh/cb/CBRD-28341/.lsp/debug_gcc/server/17b4656c75e6c2e9c2349a2d184bacbea516db769495603cce7c1b71e42d76fb/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-28341`.
- 1 changed headers. cppcheck and clang-tidy see them only through the changed .c/.cpp files that include them.
