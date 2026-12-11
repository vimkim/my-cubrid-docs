# Recovery + HA + SA-runtime specialist report: CUBRID/cubrid#9020 (CBRD-28199)

<!-- Saved verbatim by the coordinator from the in-process subagent's final report (model: sonnet, effort xhigh). -->

Coverage: complete for assigned items 1-6, by source inspection (evidence levels 2-3). Nothing was built or run (read-only, per the coordinator). No evidence file was written, so all results are inline here.
Budget: bounded, within the envelope. About 70 tool calls, no nested agents.
Verdict: no defect found. The change is correct for the assigned scope. Two non-blocking notes are in section 6.

## 0. Pinned identity (re-verified after the host restart)

Engine commits are read from the engine worktree `/home/vimkim/gh/cb/CBRD-28199`, not from the session's original cwd `/home/vimkim/gh/cb/CBRD-28199-pr-5543`. That second worktree is the TC worktree, with HEAD 7109d164d0.

```
$ cd /home/vimkim/gh/cb/CBRD-28199 && git rev-parse HEAD
9b435e8933974c874f24b163752711a3b8e26d27
$ git merge-base d4aef363ca9d83a841cbebee210405b77a050a8e HEAD
d4aef363ca9d83a841cbebee210405b77a050a8e
$ git status --short        # clean (empty)
$ git diff d4aef363ca9d 9b435e8933 --stat -- src
 src/base/perf_monitor.c   | 10 +++++-----
 src/base/perf_monitor.h   | 32 ++++++++++++++++++++++++++------
 src/transaction/boot_sr.c |  2 +-
 3 files changed, 32 insertions(+), 12 deletions(-)
$ gh-pr-info   # run per AGENTS.override.md
{"baseRefName":"develop","headRefName":"CBRD-28199","headRefOid":"9b435e89...","number":9020,"state":"OPEN","title":"[CBRD-28199] Keep the standalone client in perf stats row 1 ...","url":"https://github.com/CUBRID/cubrid/pull/9020"}
```

- The head OID in the `gh-pr-info` output matches the pinned head.
- Instruction sources read: worktree AGENTS.md; `/home/vimkim/my-cubrid/CUBRID.md` was skimmed and has no rule that changes a read-only review.

## 1. Paths inspected

- `src/base/perf_monitor.{c,h}`
- `src/base/perf_monitor_trackers.cpp`
- `src/transaction/boot_cl.c`, `boot_sr.c`, `log_tran_table.c`, `log_recovery.c`, `log_2pc.c`, `log_impl.h`, `log_global.c`, `log_manager.c`
- `src/thread/thread_entry*.cpp`
- `src/communication/network_interface_cl.c`, `network_sr.c`
- `src/compat/db_admin.c`, `src/transaction/transaction_cl.c`
- `src/query/execute_statement.c`, `query_manager.c`
- `src/executables/util_cs.c`, `util_sa.c`
- `sa/CMakeLists.txt`, `cs/CMakeLists.txt`
- The coordinator's `evidence/` directory (build and static-check logs).

## 2. Invariants checked

- **I1.** In SA_MODE (non-createdb), the perf arrays have exactly rows 0 and 1. After the fix, every per-tran perfmon access in SA maps to row 0 or 1, or stays negative.
- **I2.** `perfmon_tran_slot` is identity in SERVER_MODE and CS_MODE, so server behaviour is unchanged.
- **I3.** The SA client's start_watch/stop_watch/memset all use the same row, so `is_watching` and `n_watchers` stay balanced.
- **I4.** Recovery, 2PC and in-doubt handling are not harmed by attribution to row 1.
- **I5.** There is no log, WAL, replication, protocol or on-disk change.

## 3. Findings per assigned item (safety facts with file:line)

### Item 1: SA boot order and recovery

1. SA client startup order, all level 2:
   - `boot_restart_client` (`boot_cl.c:1421`) calls `boot_client_common` at `boot_cl.c:1431`.
   - `boot_client_common` calls `perfmon_initialize` at `boot_cl.c:372-382`:
     - createdb (`is_createdb`) gets `perfmon_initialize (MAX_NTRANS)`.
     - Every other SA utility gets `perfmon_initialize (1)`. The `MAX_NTRANS` variant for `CS_MODE && MULTI_CONN_TO_A_SERVER` has no effect on arrays in CS.
   - `boot_register_and_init_client` follows (`boot_cl.c:1475`), then `boot_register_client`, then `xboot_register_client`.
   - Only inside `xboot_register_client` does SA call `boot_restart_server` (`boot_sr.c:3406-3409`). That runs `log_initialize` (`boot_sr.c:2482`) and therefore restart recovery.
   - Only after that does `logtb_assign_tran_index` run (`boot_sr.c:~3440`).
   - So in SA, `perfmon_initialize` always precedes recovery, and the client index is assigned after recovery.
   - `perfmon_initialize (MAX_NTRANS)` at `boot_sr.c:2200` is inside `#if defined(SERVER_MODE)`, so it does not apply to SA.
2. SA utilities that never call `boot_client_common` (all level 2):
   - `restoredb` and `restoreslave` call `boot_restart_from_backup` (`util_sa.c:1154`, `5041`) → `xboot_restart_from_backup` (`boot_sr.c:2904`) → `boot_restart_server`.
   - `boot_emergency_patch` (`xboot_emergency_patch`, `boot_sr.c:5582`) also skips `boot_client_common`.
   - `xboot_delete` calls `perfmon_initialize (1)` itself (`boot_sr.c:4906`).
   - For restoredb, `pstat_Global` stays zero-initialised (`initialized=false`, `n_trans=0`).
   - These paths end with `boot_shutdown_server`. They never reach `xboot_unregister_client` or `perfmon_start_watch`.
   - Per-tran indexing is gated by `perfmon_is_perf_tracking()`, which needs `initialized && n_watchers > 0`. So these paths are unaffected, before and after the PR.
3. Recovery switches the current tran index to recovered transactions (all level 2):
   - SA: `log_rv_simulate_runtime_worker` sets `thread_p->tran_index` and calls `LOG_SET_CURRENT_TRAN_INDEX` (`log_recovery.c:6905-6913`). It is used by undo (`:198`, `:428`) and by finish-postpone and abort-atomic-sysop (`:4723`, `:4759`).
   - `log_2pc_recovery` sets the index to each 2PC tdes (`log_2pc.c:2710`).
   - In SA, `LOG_FIND_THREAD_TRAN_INDEX(thrd)` ignores the thread and reads the process-global `log_Tran_index` (`log_impl.h:138-141`, `perf_monitor.h:159-160`, `log_global.c:45`).
4. Is perfmon collection reachable during recovery? Practically no (level 3):
   - In SA, `perfmon_initialize` resets `n_watchers=0` and sets `n_watchers>0` only on `perfmon_start_watch`. The always-watching `STATS_ON` increment is `#if defined (SERVER_MODE)` only (`perf_monitor.c:3194-3199`).
   - The recovery phases run before the client exists, so `n_watchers==0` throughout.
   - Every writer that touches per-tran rows is gated by that flag:
     - `perfmon_add_stat` returns early on `!perfmon_is_perf_tracking()` (`perf_monitor.h:~947`).
     - The time-stat callers go through `perfmon_counter_timer_tracker`, which latches `m_is_perf_tracking = perfmon_is_perf_tracking()` at `start()` (`perf_monitor_trackers.cpp:34-40`, `track()` at `:42-58`).
     - The pgbuf flush tracker gates on `perf_tracker->is_perf_tracking` (`page_buffer.c:4508-4513`, `4605-4611`).
     - `perfmon_set_stat(..., always_collect=true)` has only two callers, both `#if defined(SERVER_MODE)` (`log_manager.c:11021`, `:11073`).
   - So no per-tran row is touched during SA recovery, with or without the fix.
5. Was the code range-checked before the fix? Mixed, which is why the bug existed:
   - Range-checked, so the release build silently skips (all still `assert (tran_index >= 0)`): `perfmon_add_at_offset` (`perf_monitor.h:1057`), `perfmon_add_values_to_local` (`perf_monitor.c:3553`), `perfmon_server_is_stats_on` (`:991`), `perfmon_server_get_stats` (`:1011`), `perfmon_get_from_statistic` (`perf_monitor.h:1465`).
   - Assert-only, so release indexes out of bounds: `perfmon_start_watch` (`perf_monitor.c:3360`), `perfmon_stop_watch` (`:3394`), `perfmon_add_at_offset_to_local` (`perf_monitor.h:1104`), `perfmon_set_at_offset` (`:1198`), `perfmon_time_at_offset` (`:1307`), `perfmon_time_bulk_at_offset` (`:1407`), and the raw memset (`boot_sr.c:3633`).
   - This fits the PR's description: debug asserts, release SIGSEGV.
6. Is the row-1 mapping safe (level 3)?
   - After the fix, SA rows are only {-1 if negative, 0, 1}. `n_trans` is 2 (or `MAX_NTRANS+1` for createdb), so row 1 always exists.
   - Recovery attribution is moot because of point 4.
   - createdb: the client is the first non-system tran and gets index 1, which is identical to the old behaviour. Rows ≥2 (allocated for `MAX_NTRANS`) are just unused.

### Item 2: SA client tran index assignment

- `logtb_define_trantable_log_latch` creates a table of `MAX(.., MAX_NTRANS)` entries (`log_tran_table.c:409-445`). `logtb_initialize_system_tdes` sets index 0 to `trid = LOG_SYSTEM_TRANID (0)` (`:542-570`, `transaction_global.hpp:28-29`).
- `logtb_allocate_tran_index` takes the first entry with `trid == NULL_TRANID` (-1), scanning from `hint_free_index` (`:1023-1036`). So index 0 can never go to the client, and `NULL_TRAN_INDEX` is returned only on failure.
- `logtb_assign_tran_index` resets the current index to 0 on failure (`:868-880`). Registration then fails, and no client exists with index 0 or -1.
- `logtb_rv_find_allocate_tran_index` calls the same allocator for every in-flight trid in the analysis phase (`:1113-1140`), moving the hint forward (`:1038`). After undo, losers are freed and the hint drops to the lowest freed index (`:1328-1330`). A kept in-doubt tran holds an index of its own, so the client can legitimately get 2, 3, and so on. The author's own run shows indices 2 and 3.
- In SA the table is not capped at `MAX_NTRANS`: `logtb_expand_trantable` is uncapped outside `SERVER_MODE` (`:297-300`). So the raw client index can exceed 1, and the old code was out of bounds. The fix covers this.

### Item 3: `xboot_unregister_client` (SA)

- The whole block is guarded by `BO_IS_SERVER_RESTARTED() && tran_index != NULL_TRAN_INDEX` (`boot_sr.c:3562`). The memset can never see -1.
- The `tdes == NULL` early return (`:3611-3618`, `#else` branch) precedes it.
- `LOG_SET_CURRENT_TRAN_INDEX(thread_p, tran_index)` is set at `:3566`. So in SA, `perfmon_stop_watch`'s `log_Tran_index` is the same value as the `tran_index` argument. Both map through `perfmon_tran_slot` to the same row, so start and stop are consistent (I3).
- The SA caller is `boot_unregister_client (tm_Tran_index)` (`network_interface_cl.c:4065-4113`), from `boot_finish_client_transaction` (`boot_cl.c:1735`). `tm_Tran_index` is updated on a 2PC attach (`transaction_cl.c`: `tm_Tran_index = new_tran_index`). The SERVER_MODE caller is `network_sr.c:1164`.
- `boot_sr.c` is compiled into the server lib (SERVER_MODE, identity) and `cubridsa` (SA_MODE, mapped), not `cubridcs`. `sa/CMakeLists.txt:795` defines `SA_MODE`.
- The memset size `n_stat_values * sizeof(UINT64)` equals `PERFMON_VALUES_MEMSIZE`, so it zeroes exactly row 1.
- The SA tail of `xboot_unregister_client` is `xboot_shutdown_server` (`:3647-3649`) → `log_final` → `boot_server_all_finalize` → `perfmon_finalize` (`:4116`). So `tran_stats` is freed right after the memset, and the memset cannot erase anything a utility could print later. After the memset, no reader exists.
- `perfmon_stop_watch` runs before the memset, so `n_watchers` is back to 0 before shutdown calls `log_abort_all_active_transaction`. That function sets `log_Tran_index = i` for ACTIVE tdes only (`log_manager.c:1880-1884`).

### Item 4: 2PC decision paths in SA

- Restart: `log_2pc_recovery` runs before the client registers, with `n_watchers==0` (see item 1.4).
- A path that does run while the watch is on: SQL `ATTACH <gtrid>` (`csql_grammar.y:2109-2114` → `do_attach` at `execute_statement.c:5782` → `db_2pc_attach_transaction` → `tran_2pc_attach_global_tran` → SA `xtran_server_2pc_attach_global_tran` → `log_2pc_attach_global_tran` → `log_2pc_attach_client`, `log_2pc.c:1251-1285`).
  - `log_2pc_attach_client` frees the client index and calls `LOG_SET_CURRENT_TRAN_INDEX(thread_p, tdes->tran_index)`.
  - The current index becomes the in-doubt tran's index, which can be 1 or higher.
  - The client library follows with `tm_Tran_index = new_tran_index`.
  - Before the fix, `;.hist on` followed by `ATTACH` would start the watch on one row and stop it on another. That leaves `is_watching` stuck and `n_watchers` unbalanced, or goes out of bounds.
  - After the fix, all indices ≥1 are row 1 and the pair stays balanced.
  - Attribution to row 1 is correct here: SA has exactly one user, and the attached transaction is that user's transaction.
- No other SA thread sets the tran index to an in-doubt transaction while a watch is on. Vacuum does not switch the tran index (grep of `vacuum.c`).
- The author's claim that the in-doubt transaction is untouched also holds for this path. The fix only changes which stats row is indexed. Vacuum cleaning of in-doubt changes (CBRD-28198) is out of scope.

### Item 5: SHARED CHALLENGE Q1 (answered independently)

Q1: after this change, does any SA or SERVER path still index `pstat_Global.tran_stats` / `is_watching` (or other per-tran perfmon arrays) with a raw tran index that can be ≥ `n_trans`, or does the SA row-1 mapping produce unsafe or wrong behaviour?

Answer: for SA, no raw index ≥ `n_trans` remains, and the row-1 mapping is safe. For SERVER_MODE and CS_MODE the code is unchanged (identity), so its residual risks pre-date the PR (see list below).

Method:
- `grep -rn "tran_stats\|is_watching\|n_trans\b" src/` and `grep -rn pstat_Global src/` outside `perf_monitor.[ch]` return only `boot_sr.c:3633`, which the PR wraps. Other hits are unrelated `LOG_UNIQUE_STATS` fields and comments.
- Inside `perf_monitor.[ch]` the per-tran indexing sites are exactly the 12 the PR wraps: `perf_monitor.c:988, 1008, 3359, 3393, 3552` and `perf_monitor.h:1056, 1103, 1197, 1306, 1406, 1462`. The 6 header sites sit at `perf_monitor.h:1045-1062` (`perfmon_add_at_offset`), `:1095-1126` (`add_at_offset_to_local`), `:1186-1203` (`set_at_offset`), `:1282-1325` (`time_at_offset`), `:1376-1425` (`time_bulk_at_offset`) and `:1460-1503` (`get_from_statistic`).
- Other consumers go through those wrappers: `xperfmon_server_copy_stats[_for_trace]` and `perfmon_server_is_stats_on` / `perfmon_server_get_stats` (`query_manager.c:1372, 1914`, `scan_manager.c`, `px_query_executor.cpp`).
- `grep "perfmon_[a-z_]*.*tran_index"` outside `perf_monitor.[ch]` has no other per-tran accessors. The other per-thread array, `m_px_stats`, is thread-indexed (`thread_entry.hpp:359-362`).

SA safety (level 3):
- `perfmon_tran_slot` returns 0 for 0, 1 for any index above 0, and the negative value unchanged.
- Rows 0 and 1 always exist.

Multi-threaded SA writers:
- The race profile is unchanged. All SA threads read the same global `log_Tran_index`. `tran_stats[1][off] += x` is unsynchronised, but it was already the same row in the author's no-in-doubt case where the client is index 1.
- Parallel workers use per-thread `m_px_stats`, not the shared row. This is the documented isolation: `heap_file.c:10701`, `btree.c:10572`, `px_query_task.cpp`.
- The PR adds no new writer and no new row.

Recovery and in-doubt attribution:
- Moot during recovery (item 1.4).
- Harmless after recovery (item 4).

createdb `n_trans`: `MAX_NTRANS+1`. Mapping touches rows 0 and 1 only. Index 1 is the client, so there is no change.

Residual items (unchanged by the PR, source-only, level 2-3):
- **NULL_TRAN_INDEX (-1):** the assert-only accessors would still assert in debug, or read `is_watching[-1]` in release, if called with -1. SA sets `log_Tran_index = 0` at `logtb_define_trantable_log_latch` before the client exists, and the tracker gating (`n_watchers==0`) prevents the calls. SERVER_MODE worker contexts reset `tran_index` to -1 when idle (`thread_entry_task.cpp:73, 95`), and tasks set it before use. Not introduced or worsened by the PR.
- **SERVER_MODE raw index vs `n_trans`:** perfmon rows are `MAX_NTRANS+1`, and the tran table is nominally `MAX_NTRANS`. During recovery (`rcv_phase != LOG_RESTARTED`), `logtb_expand_trantable` may grow the table beyond `MAX_NTRANS` (`log_tran_table.c:297-300`), for example if `max_clients` was lowered across a crash. Normal operation then refuses to expand (`:1000-1007`). The lock manager also assumes `config.num_trans = MAX_NTRANS` (`lock_manager.c:1427`). So the bound is an engine-wide assumption, not a perfmon-specific bug. Reaching it needs `stats_on=yes` plus an unusual recovery, and I could not reproduce it. Severity: informational.

### Item 6: HA

Not applicable. Source-based reasons (level 2-3):
- The diff changes only `perfmon_tran_slot`, process-local stats row selection and one memset (`git diff d4aef363ca9d 9b435e8933 -- src`: no `log_append`, `LOG_*` record, `or_pack` or `NET_SERVER_` additions).
- `pstat_Global` is process-local memory. Perfmon rows are never written to the log, replication items, catalog or protocol. The only network use is `perfmon_pack_stats`, which packs per-tran stats on SERVER_MODE, where `perfmon_tran_slot` is the identity.
- `perfmon_tran_slot` is identity unless `SA_MODE` is defined. Log production, `copylogdb`, `applylogdb` and `cub_server` run in SERVER_MODE or CS_MODE:
  - The `copylogdb` and `applylogdb` bodies are `#if defined(CS_MODE)` (`util_cs.c:3469`, `:3719`).
  - The SA branch prints `COPYLOGDB_MSG_NOT_IN_STANDALONE` and fails (`util_cs.c:3698-3701`).
  - `log_applier.c` is only in `cs/CMakeLists.txt`.
- No on-disk, log-record or protocol format changes. The only sites that read the new function's result are the 12 perfmon accessors. The HA stat `PSTAT_HA_REPL_DELAY` is set from a SERVER_MODE-only daemon (`log_manager.c:10980-11077`) with the identity mapping.

## 4. Cleared risks and rejected hypotheses

| Hypothesis | Disposition | Evidence |
|---|---|---|
| Recovery undo or redo hits OOB perf rows in SA | Rejected: gated by `n_watchers==0` | `perf_monitor.c:3194-3199`, `perf_monitor.h:947`, `perf_monitor_trackers.cpp:34-40` |
| Client gets index 0 or negative | Rejected | `log_tran_table.c:542-570` (system tdes `trid=0`), `:1023-1036`, `:868-880` |
| memset sees `NULL_TRAN_INDEX` | Rejected | guard at `boot_sr.c:3562` |
| memset of row 1 erases stats needed later | Rejected: `perfmon_finalize` frees everything right after | `boot_sr.c:3647-3649`, `:3200-3236`, `:4116` |
| start_watch/stop_watch row mismatch after `ATTACH` | Fixed by the mapping | `log_2pc.c:1274`, `transaction_cl.c` |
| SERVER_MODE behaviour changes | Rejected: identity via `#else` | `perf_monitor.h:175-181` |
| CS_MODE is affected | Rejected: array code is `#if SERVER_MODE\|\|SA_MODE`, and `boot_sr.c` is not in `cubridcs` | `perf_monitor.c:3345`, `cs/CMakeLists.txt` |
| Site count mismatch (12) | Confirmed: 5 + 6 + 1 | greps in item 5 |
| `static inline` in a header causes a build or ABI problem | Rejected: all TUs are `Building CXX object`, and the evidence log shows `sa/.../cubridsa` objects building. The header function is not under `__cplusplus` guards but is plain C anyway, and it is not exported. | `build-head-debug.log`, `porting_inline.hpp:37` |
| HA/replication contract change | Rejected: see item 6 | |
| Coordinator static-check | cppcheck 0, clang-tidy 0, CPD 0 new (`evidence/static-check.md`) | |

## 5. Candidate findings

None reproduced, none source-only at proposed priority P0-P2.

## 6. Non-blocking notes (not defects)

- **N1 (P3, coverage).** `csql -S` with an in-doubt tran, followed by `ATTACH <gtrid>` while statistics are on, is a real SA path. It switches the current index to the in-doubt tran's index and is correct after the fix (item 4). It is not exercised by the author's TC cases 1-5 (the TC is in `cubrid-testcases-private-ex#5543`). An optional extra case would be `;.hist on`, `ATTACH`, `ROLLBACK`, exit with rc 0 on the in-doubt DB. Evidence is level 3.
- **N2 (informational, pre-existing).** The assert-only accessors in SERVER_MODE and SA rely on gating, not range checks. Section 3, item 5 describes this. Not caused by the PR.

## 7. Unresolved questions and cheapest decisive checks

All unresolved items are execution checks. This reviewer was read-only, so none was run.
1. optdebug and release builds are the author's unverified items. Check: CI builds, or one optdebug run of `cbrd_28199` case 2.
2. `checkdb -S` and other SA utilities on an in-doubt DB were not run by the author. The source is the same exit path, but I did not execute it. Check: `cubrid checkdb -S <db>` on the TC's in-doubt DB with the head debug build, expecting rc 0.
3. A replay of the N1 `ATTACH` scenario at level 5. Check: the case in N1 on the head debug build.
4. The coordinator's own replay of `cbrd_28199` on the head debug build supplies level 5 for cases 2-4. I did not duplicate it.

## 8. Stated assumptions and limits

- Execution evidence is the author's (PR description) and the coordinator's build, not mine.
- Line numbers are from HEAD 9b435e89.
- Counts of "no other callers" come from `grep` over `src/` with `.c .cpp .h .hpp`. Non-source files (docs, tests) were not searched.
