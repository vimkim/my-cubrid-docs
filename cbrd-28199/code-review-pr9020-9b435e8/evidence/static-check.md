# cubrid-static-check `d4aef363ca`..`9b435e8933`

Base is the merge base of `d4aef363ca9d83a841cbebee210405b77a050a8e` and `9b435e8933974c874f24b163752711a3b8e26d27`. 3 changed C/C++ files under src/, 2 of them .c/.cpp.

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 24 s |
| clang-tidy (bugprone-*) | 0 | 9 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of src) | 0 | 10 s |
| Function complexity (lizard) | 0 | 1 s |
| Total wall time | | 25 s |

## Function complexity (lizard)

| Function | Location | CCN | Length | |
| --- | --- | --- | --- | --- |
| `xboot_unregister_client` | `src/transaction/boot_sr.c:3553` | 21 | 102 |  |
| `perfmon_add_values_to_local` | `src/base/perf_monitor.c:3532` | 10 | 28 |  |
| `perfmon_start_watch` | `src/base/perf_monitor.c:3353` | 4 | 26 |  |
| `perfmon_stop_watch` | `src/base/perf_monitor.c:3387` | 4 | 25 |  |
| `perfmon_server_get_stats` | `src/base/perf_monitor.c:1004` | 2 | 15 |  |
| `perfmon_server_is_stats_on` | `src/base/perf_monitor.c:984` | 2 | 14 |  |

- 6 changed functions. Flag: CCN +5, length +100 lines, or a new function with CCN ≥ 15.

## Setup notes

- Compile database: `/home/vimkim/gh/cb/CBRD-28199/.lsp/debug_gcc/server/d525786fdf57c905f0d8410a55084a5aec16354dd0108d598b715741358973a7/compile_commands.json`, generated for `/home/vimkim/gh/cb/CBRD-28199`.
- 1 changed headers. cppcheck and clang-tidy see them only through the changed .c/.cpp files that include them.
