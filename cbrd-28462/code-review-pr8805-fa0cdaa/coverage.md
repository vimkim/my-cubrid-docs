# Coverage — PR #8805
| Path / invariant | Owner | Evidence | Result | Remaining |
|---|---|---|---|---|
| double_write_buffer.cpp:1223 log2 == exact log2(num_block_pages) for all reachable configs | reviewer (sonnet) + coordinator | bit.c:321-361; dwb_power2_ceil 733-757; DWB_MIN/MAX_SIZE/BLOCKS 52-55; probe evidence/float_log2_probe.out | pass (range 1..8192, all powers of 2; 0 unreachable — load fns return false) | none |
| Consumers of log2_num_block_pages (block_no from position) vs DWB_GET_POSITION_IN_BLOCK mask | reviewer | macro :103, users dwb_add_page :2532, dwb_flush_force :3596/:3705; mask :157 | pass — both now agree | none |
| Restart/recovery: positions persisted or recomputed differently? | reviewer | dwb_load_and_recover_pages 3203+, dwb_create_blocks(1, n); dwb_recreate :2974 | pass — in-memory only, recomputed every create | none |
| `<math.h>` removal / `bit.h` include and linkage (server + SA targets) | reviewer + coordinator | grep no remaining math calls; bit.c in cubrid/CMakeLists.txt:80, sa/CMakeLists.txt:70; CI gha-ci build debug+release pass at fa0cdaa520 | pass (local compile not run; CI build at pinned head covers it) | none |
| Concurrency | N/A | value set once in dwb_create_internal under create path before DWB is usable; no new shared state | n/a | — |
| HA / replication | N/A | DWB is local page-write protection; no log record / replication format touched | n/a | — |
| Shared challenge (two seats) | not run | single reviewer due to tiny diff + quota; coordinator independently replayed the root-cause probe | missing independent second seat (accepted, low risk) | — |
