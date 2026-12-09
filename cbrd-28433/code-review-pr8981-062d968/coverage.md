# Coverage — CUBRID/cubrid#8981 (CBRD-28433)

Pinned: base/merge base `cc83b86d2a7d1d26cd5fdabea453c4a4ab5ca536`, head `062d9689d33e087306d83a1caf3af9b94d14ee71`. Changed paths: 1 (`src/transaction/locator_sr.c`, +2/-0).

## Per-path and per-invariant coverage

| Path / invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `locator_sr.c:15443-15444` added `PGBUF_INIT_WATCHER (&scan_cache.page_watcher, …)` | Seat A (opus) primary, Seat B (sonnet) | Level 3 source path argument; CI debug and release builds pass at head | Compiles in both macro variants; writes only watcher fields | None |
| Every path into `exit:` before the first `heap_scancache_start` (parent HFID, parent scancache, pruning context, NULL `oid_list[0]`, first partition HFID, `heap_scancache_start` early return, SA `no_oids == 0`) | A + B (shared question) | Level 3 from both seats independently; author's gdb repro (level 5, author-run, not replayed) | Watcher is clean (`pgptr == NULL`) on head on every one of these paths | Optional: coordinator replay of the author's gdb script |
| Watcher state on exits in iteration i≥1 and inside the scan loop | A + B (shared question) | Level 3; coordinator spot check of `pgbuf_remove_watcher` (`page_buffer.c:14708-14710`) | Clean, or holds a page this function fixed itself | None |
| `heap_scancache_start_internal` re-init on success (`heap_file.c:7161`) and `exit_on_error` (`:7197`) | A, B | Level 2-3; coordinator read | Holds; successful path unchanged | None |
| `heap_scancache_end` clean-watcher assert, `cache_last_fix_page=false` | A, B | Level 2-3; coordinator read (`heap_file.c:7566`) | Holds | None |
| Ordered-fix rank/group semantics | B | Level 3 | Init registers nothing in holder lists; overwritten before first `pgbuf_ordered_fix` | None |
| MVCC `lock_global_oldest_visible_mvccid` pairing, `no_supplemental_log`, `heap_oos_begin_insert_publication` | B | Level 3 | Unchanged by the PR; transaction-scoped release | None |
| Recovery / WAL on early-exit paths | A | Level 3 | No page fixed or logged before the first scan; DDL rolls back on error | None |
| HA / replication / supplemental log | B | Level 3 | Not applicable: two stack stores, no log/catalog/network call | None |
| Normal ALTER … REMOVE/COALESCE/REORGANIZE behaviour | Coordinator | CI `test_sql`, `test_sql_by_cci`, `test_medium` pass at head (gha-ci run 48167151625); author: CTP `_09_partition/_002_alteration` 32/32 OK base and head | Unchanged | None |

## Shared challenge

Question: "On head, can any path reach `exit:` of `redistribute_partition_data()` with `scan_cache.page_watcher` holding a non-NULL `pgptr` that this function does not own (or an uninitialized/stale watcher), and does the added init change any successful-path behavior?"

| Seat | Model | Independent answer |
|---|---|---|
| A (systems / recovery / storage) | opus, xhigh | No and no (C1–C4, C6) |
| B (concurrency / HA / storage) | sonnet, xhigh | No and no (exit-path table, ownership, points 1–6) |

## Not applicable / not run

- HA: not applicable (no log, replication, or protocol change).
- `cubrid-static-check`: not run. The worktree has no `compile_commands.json` (no local build). CI `cppcheck` passed at head.
- Local build, runtime, gdb replay: not run by the coordinator. The author's level-5 gdb reproduction is cited, not replayed.
