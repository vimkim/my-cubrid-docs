# Reviewer report: Systems, Concurrency, and Storage/performance — CUBRID/cubrid#9020 (CBRD-28199)

<!-- Saved verbatim by the coordinator from the in-process subagent's final report (model: opus, effort xhigh). -->

**Verdict for this role: no defect found.** The change is correct and complete for its stated scope. All 12 per-transaction perfmon index sites in the tree route through `perfmon_tran_slot`. The SA mapping cannot create a new out-of-range index, and SERVER_MODE behavior is unchanged (identity). Separately, I record one pre-existing SERVER_MODE edge that is unrelated to this PR (see OLD-1 below).

## Pinned identity (verified twice: before and after the host restart)
```
$ cd /home/vimkim/gh/cb/CBRD-28199 && git rev-parse HEAD
9b435e8933974c874f24b163752711a3b8e26d27
$ git merge-base HEAD d4aef363ca9d83a841cbebee210405b77a050a8e
d4aef363ca9d83a841cbebee210405b77a050a8e
$ git status --short          -> (empty, clean)
$ git diff --stat d4aef363.. 9b435e89..
 src/base/perf_monitor.c   | 10 +++++-----
 src/base/perf_monitor.h   | 32 ++++++++++++++++++++++++------
 src/transaction/boot_sr.c |  2 +-
$ cmp <(git diff d4aef363 9b435e89) .../runs/pr-9020-5543-9b435e8933/engine.patch && echo PATCH_MATCH
PATCH_MATCH
```
- The head commit is a merge (`9b435e89` merges upstream/develop into `aee23af97f`). All findings below are against the merged HEAD tree, so any site that develop brought in is covered too.

## Assigned and inspected paths
- **Changed files:**
  - src/base/perf_monitor.h:145-182 (macros and the new helper), 874-916 (inline declarations), 942-1512 (inline stat paths)
  - src/base/perf_monitor.c:979-1115, 3170-3330 (`perfmon_initialize`/`perfmon_finalize`), 3347-3411 (start/stop watch), 3440-3560
  - src/transaction/boot_sr.c:3553-3650 (`xboot_unregister_client`)
- **Unchanged code that determines correctness:**
  - src/transaction/log_impl.h:127-141, 951-957
  - src/base/porting_inline.hpp:25-50
  - src/transaction/log_global.c:45
  - src/transaction/log_tran_table.c:338-450, 553-563, 853-880, 980-1060, 1113-1160, 6613-6632
  - src/transaction/boot_cl.c:264, 372-386, 1421-1431
  - src/transaction/boot_sr.c:2176-2200, 2247-2253, 2482, 3400-3470, 4865-4910
  - src/transaction/log_manager.c:1860-1990, 9600-9627, 10999-11077
  - src/transaction/log_2pc.c:1255-1286
  - src/thread/thread_manager.cpp:80-235 and thread_manager.hpp:80-90, 370-407
  - src/query/parallel/px_worker_manager_global.cpp:55-80
  - src/transaction/log_recovery_redo_parallel.cpp:470-495
  - src/monitor/monitor_transaction.cpp:44-200
  - src/session/session.c:1230-1250
  - src/communication/network_interface_cl.c:8880-8940
  - src/storage/page_buffer.c:2625-2700, 4495-4612
  - src/base/perf_monitor_trackers.cpp:30-70
  - src/query/query_manager.c:683-691
- **Build configuration:** CMakeLists.txt:230-260 and 643-647; sa/CMakeLists.txt:725-745; cs/CMakeLists.txt:66-68 and 560-572; cm_common/CMakeLists.txt:25-54
- **Read-only binary check:** `nm` and `objdump` on the coordinator's fresh debug objects under build_preset_debug_gcc/. I did not build or modify anything.

## Invoked guidance
I read the reviewer contract at /home/vimkim/.agents/skills/cubrid-code-review/references/reviewers.md, plus AGENTS.md, src/AGENTS.md and /home/vimkim/my-cubrid/CUBRID.md. src/AGENTS.md confirms most `.c` files compile as C++17 and that `release` is the only `-Werror` mode.

---

## Item 1 — Completeness: site table
Search used: `rg -n "pstat_Global\s*\.\s*(tran_stats|is_watching|n_trans)|pstat_Global\.\w+\s*\[" src`. I also searched every caller of the per-transaction perfmon APIs, plus `MAX_NTRANS`/`n_trans`-sized arrays.

The helper is used 14 times in total: 5 in perf_monitor.c; 8 in perf_monitor.h (comment, definition, 6 calls); 1 in boot_sr.c. That gives the 12 call sites the PR claims.

**Direct index sites in pstat_Global.tran_stats / is_watching**

| # | Site (HEAD) | Function | Index source | Guard after mapping | Status |
|---|---|---|---|---|---|
| 1 | perf_monitor.c:988 → 991, 996 | perfmon_server_is_stats_on | slot(LOG_FIND…) | `>= n_trans` → false | mapped |
| 2 | perf_monitor.c:1008 → 1011, 1016-1017 | perfmon_server_get_stats | slot(LOG_FIND…) | `>= n_trans` → NULL | mapped |
| 3 | perf_monitor.c:3359 → 3362, 3376-3377 | perfmon_start_watch | slot(LOG_FIND…) | assert only | mapped |
| 4 | perf_monitor.c:3393 → 3396, 3410 | perfmon_stop_watch | slot(LOG_FIND…) | assert only | mapped |
| 5 | perf_monitor.c:3552 → 3553-3557 | perfmon_add_values_to_local | slot(LOG_FIND…) | `0 <= i < n_trans` | mapped |
| 6 | perf_monitor.h:1056 → 1057-1077 | perfmon_add_at_offset | slot(LOG_FIND…) | `0 <= i < n_trans` | mapped |
| 7 | perf_monitor.h:1103 → 1104-1125 | perfmon_add_at_offset_to_local | slot(LOG_FIND…) | assert only | mapped |
| 8 | perf_monitor.h:1197 → 1198-1202 | perfmon_set_at_offset | slot(LOG_FIND…) | assert only | mapped |
| 9 | perf_monitor.h:1306 → 1307-1322 | perfmon_time_at_offset | slot(LOG_FIND…) | assert only | mapped |
| 10 | perf_monitor.h:1406 → 1407-1422 | perfmon_time_bulk_at_offset | slot(LOG_FIND…) | assert only | mapped |
| 11 | perf_monitor.h:1462 → 1465, 1482, 1501 | perfmon_get_from_statistic | slot(LOG_FIND…) | `>= n_trans` → 0 | mapped |
| 12 | boot_sr.c:3633 | xboot_unregister_client memset | slot(tran_index param) | none | mapped |
| – | perf_monitor.c:3187-3289, 3312-3322 | initialize/finalize | loops `0..n_trans-1` | n/a | safe (not tran-indexed) |
| – | heap_file.c:10701, btree.c:10572-10584 | comments only | – | – | n/a |

**Indirect consumers.** These reach the arrays only through the mapped functions above:
- `xperfmon_server_copy_stats`, `xperfmon_server_copy_stats_for_trace`, `perfmon_get_stats_and_clear` (perf_monitor.c:1027-1103) go through `perfmon_server_get_stats`.
- The `xperfmon_server_copy_global_stats` path reads `global_stats` only.
- network_interface_sr.cpp:6493/6503/6507/6771/6776/6793/6917/8004/8027/8070 (server) and network_interface_cl.c:8896/8933/8986 (SA) go through start/stop watch or copy_stats.
- session.c:1245/1249 (`collect_exec_stats`) and query_manager.c:1372/1383/1746/1914/1922/2054 go through start/stop watch or is_stats_on.
- Trace readers fetch.c:1864-1905, scan_manager.c:5678-5779/6790-6802/8435-8626, oos_file.cpp:2904-2922, external_sort.c:1605/1679-1714/4829/5209, query_hash_join.c:721 go through `perfmon_get_from_statistic`, `perfmon_add_at_offset_to_local` or `perfmon_add_values_to_local`.
- page_buffer.c:2681/2687/2694 use `perfmon_add_at_offset_to_local`.
- `perfmon_add_stat_at_offset` (perf_monitor.c:3573-3579) goes through `perfmon_add_at_offset`.

**Parallel/px stats.** `thread_p->m_px_stats` is per-thread and sized by `n_stat_values`, not by transaction. The `perfmon_initialize_parallel_stats` sites are: query_executor.c:8360, px_query_task.cpp:147, px_query_executor.cpp:359, px_scan_task.cpp:106, heap_file.c:10704, btree.c:10576, btree_sort.c:2218, external_sort.c:1642/4815/5159, query_hash_join.c:7863/10944. They gate on `perfmon_parallel_stats_needed` → `perfmon_server_is_stats_on`, which is mapped. Status: safe.

**Other per-transaction stat arrays.** Both are in range by construction:
- `cubmonitor::transaction_sheet_manager` (monitor_transaction.cpp:44-200) is sized `NUM_NORMAL_TRANS`. Every access bounds-checks `transaction <= LOG_SYSTEM_TRAN_INDEX || transaction >= s_transaction_count`, and `start_watch`/`end_watch` have no callers outside the file. Status: safe.
- qmgr transaction entries are sized from the trantable itself (log_tran_table.c:338 `qmgr_allocate_tran_entries (thread_p, total_indices)`). Status: safe.

**Conclusion for item 1:** no remaining raw-index site into a perfmon per-transaction array.

## Item 2 — Shared challenge Q1 (independent answer)

**(a) Can any site still index with a raw tran index ≥ n_trans after this change?**
- **SA_MODE: no**, whenever perfmon is initialized.
  - Monotonic argument (level 3): f(x) = 1 for x ≥ 1, else x. So f(x) ≤ x always. Any bounds check that passed before still passes, so the mapping cannot create a new out-of-range index.
  - For x ≥ 1, f(x) = 1 < n_trans, because `n_trans = num_trans + 1` with `assert (num_trans > 0)` (perf_monitor.c:3258-3260).
  - Every SA `perfmon_initialize` call passes `num_trans ≥ 1`: boot_cl.c:381 (1), boot_cl.c:374 (createdb, MAX_NTRANS), boot_sr.c:4906 (xboot_delete, 1). So `n_trans ≥ 2` and row 1 exists.
  - If perfmon is not initialized, `n_trans = 0` and `tran_stats`/`is_watching` are NULL. That case is unchanged from base and is gated by `pstat_Global.initialized`/`n_watchers`.
- **SERVER_MODE:** behavior is unchanged (identity). The only route to an index ≥ n_trans is OLD-1 below, which this PR neither introduces nor touches.

**(b) Multiple SA threads sharing row 1.** This hypothesis is rejected; SA runs this work on one thread.
- In SA, `LOG_FIND_THREAD_TRAN_INDEX(thrd)` is the process-global `log_Tran_index` (log_impl.h:136-138, perf_monitor.h:159-160). Every SA thread therefore already read one index in base.
- SA also creates no worker threads for this work:
  - `manager::create_worker_pool` returns NULL in SA (thread_manager.hpp:380-382).
  - `push_task` executes inline when the pool is NULL (thread_manager.cpp:155-176).
  - `create_daemon` asserts false in SA (thread_manager.cpp:129-141).
  - The px global pool (px_worker_manager_global.cpp:69), the loaddb pool (load_worker_manager.cpp:124) and the online-index pool (btree_load.c:7885) are all NULL in SA.
  - log_recovery_redo_parallel.cpp, which holds the only `std::thread`, is not in the SA source list. Only its header is (sa/CMakeLists.txt:520).
- With no in-doubt transaction, the client index is already 1 in base, so all SA engine work already used row 1. The mapping makes index k ≥ 2 behave exactly like that case. No new concurrency is introduced (level 3).

**(c) Recovery and in-doubt work attributed to row 1: benign.**
- SA order (level 3): `boot_restart_client` → `boot_client_common` → `perfmon_initialize (1)` (boot_cl.c:1431, 381). Then `xboot_register_client` → `boot_restart_server` (recovery; boot_sr.c:3409) → `logtb_assign_tran_index` (boot_sr.c:~3458).
- During SA restart recovery, `is_watching[]` is all zero (perf_monitor.c:3289) and SA has no stats_on "always watching" (that is SERVER_MODE only, perf_monitor.c:3192-3198). `on_trace` is false. So the local-row writes are skipped and only `global_stats` changes.
- The only `always_collect=true` writer, log_manager.c:11021/11073, is SERVER_MODE-only (guard at log_manager.c:10997-11077).
- After registration, in-doubt work happens on the client's behalf, for example `log_2pc_attach_client` switching `log_Tran_index` to the in-doubt index (log_2pc.c:1272-1274). Row 1 is the correct attribution.
- This is an improvement over base: in base an attach changes the index between `start_watch` and `stop_watch` (k → k'), which leaves `is_watching[k]` true and leaks `n_watchers`. In SA both indices now map to row 1.

**(d) createdb's different `perfmon_initialize` argument: safe.**
- `n_trans = MAX_NTRANS + 1`, and the mapping uses only rows 0 and 1, so rows 2 and above sit unused (harmless).
- createdb has no in-doubt transaction, so its client index is 1, the same as in base.

**(e) NULL_TRAN_INDEX (−1): unchanged.**
- The helper returns negatives unchanged, so the existing `>= 0` guards at sites 5 and 6 still reject them.
- The assert-only sites behave exactly as in base when the index is −1. That is pre-existing and gated by tracking or `on_trace`.
- The only explicit `LOG_SET_CURRENT_TRAN_INDEX (…, NULL_TRAN_INDEX)` (log_manager.c:9626) is inside `ENABLE_UNUSED_FUNCTION`, i.e. dead code.

## Item 3 — Compile variants
- **Placement.** The helper (perf_monitor.h:174-182) sits after the `LOG_FIND_THREAD_TRAN_INDEX` macros (152-162) and outside both `#ifdef __cplusplus` (927-1554) and the SERVER/SA guards. It is therefore defined in every mode and in both C and C++ translation units. It does not use the macros.
- **Definition.** `STATIC_INLINE` expands to `static inline` under C++ or GNUC (porting_inline.hpp:36-38).
  - An unused `static inline` function does not trigger GCC's `-Wunused-function`.
  - The release `-Werror` flags also carry `-Wno-unused` (CMakeLists.txt:643-644).
  - The body `(tran_index > 0) ? 1 : tran_index` is valid C99 and C++.
- **C-compiled sources.** The only `.c` sources set to LANGUAGE C are the grammar/lexer outputs, `dbtype_function.c` (sa/cs CMakeLists) and `cm_broker_jni.c`. None includes perf_monitor.h directly, and a C compile would be valid anyway.
- **Binary evidence (level 4, debug preset only).** I inspected the coordinator's debug objects. Their mtimes (20:54-20:58) are newer than the sources (19:32), and the tree is clean.
  ```
  sa  perf_monitor.c.o : 0000000000000191 t perfmon_tran_slot(int)
     191: push %rbp; mov %rsp,%rbp; mov %edi,-0x4(%rbp); mov -0x4(%rbp),%eax
     19b: mov $0x1,%edx; 1a0: test %eax,%eax; 1a2: cmovg %edx,%eax; pop %rbp; ret
  sa  boot_sr.c.o      : 00000000000002fb t perfmon_tran_slot(int)
  srv perf_monitor.c.o : 000000000000020e t perfmon_tran_slot(int)  -> mov %edi..; mov ..,%eax; pop; ret (identity)
  srv boot_sr.c.o      : 00000000000003f6 t perfmon_tran_slot(int)  -> identity (same 6 instructions)
  cs  perf_monitor.c.o : no symbol (grep exit 1) - unused static inline, object built
  ```
  - The demangled `(int)` confirms the files compile as C++.
  - My first `nm` on srv boot_sr.c.o raced the coordinator's build: the file was rewritten at 20:58:04, so the first read showed no symbol. The re-run is shown above.
- **Not verified:** release and optdebug objects (`-Werror` and `-O2` inlining). The source argument above covers them.

## Item 4 — Server mode unchanged: confirmed
- Source: the `#else` branch returns `tran_index` (perf_monitor.h:179-181).
- Binary: the server objects compile the helper to an identity function (item 3).
- The macro argument is evaluated exactly once, as before. `LOG_FIND_THREAD_TRAN_INDEX(NULL)` still calls `logtb_get_current_tran_index ()` once.
- The boot_sr.c:3633 memset in server mode uses the same `tran_index` as before.
- Evidence: level 3 from source, level 4 from the debug disassembly.

## Item 5 — SA tran-index resolution
- **Resolution.** In SA, `LOG_FIND_THREAD_TRAN_INDEX` resolves to the global `log_Tran_index` (initially −1, log_global.c:45). Thread entries are ignored, and `LOG_SET_CURRENT_TRAN_INDEX` writes the global (log_impl.h:140-141).
- **The client never gets index 0.** Index 0 is the system tdes with `trid = LOG_SYSTEM_TRANID` (log_tran_table.c:562-563). Allocation picks only slots with `trid == NULL_TRANID` (log_tran_table.c:1023-1033).
- **Client stats can land in row 0, but this is pre-existing and identical to base.** That happens only while code temporarily sets `log_Tran_index = LOG_SYSTEM_TRAN_INDEX`. Examples: `heap_bestspace_checkpoint` (heap_file.c:22507), `serial_flush_cache_pool_replicated` (serial.c:2067), the logtb define and free paths, and `log_final`. Row 0 is not watched, so those increments are not shown to the client in base either.
- **Rows never cross between client and system.** An index > 0 never maps to 0, and 0 never maps to 1.

## Item 6 — perfmon_initialize and row 1
- **SA (normal):** boot_cl.c:381 → n_trans = 2.
- **SA (createdb):** boot_cl.c:374 → n_trans = MAX_NTRANS + 1.
- **SA (xboot_delete):** boot_sr.c:4906 → n_trans = 2.
- **CS with MULTI_CONN_TO_A_SERVER:** boot_cl.c:379; the arrays are not allocated outside SERVER/SA (perf_monitor.c:3250-3297).
- **Server:** boot_sr.c:2200, SERVER_MODE only (guard 2176) → n_trans = MAX_NTRANS + 1.
- **Conclusion:** row 1 exists whenever perfmon is initialized in SA, and SA has no second initializer in the server path.

## Item 7 — Performance (source argument only; no measurement claimed)
- **Server:** the helper is an identity `static inline`. Release uses `-O2 -DNDEBUG -finline-functions` (CMakeLists.txt:244-246), so I expect zero cost after inlining.
- **SA:** one `test` plus one `cmov`, on paths already gated by `perfmon_is_perf_tracking()`, `on_trace` or `always_collect`.
- The helper lacks `ALWAYS_INLINE` while its callers have it (perf_monitor.h:885-915). It is trivially small, so `-O2` early inlining is expected.
- Debug (`-fno-inline`) adds one call per tracked stat update, which is debug-only and negligible.
- Unproven by execution: release inlining. Cheapest check: `nm -C` on a release libcubrid.so / libcubridsa.so for a `perfmon_tran_slot` local symbol (expect none).

---

## Candidate findings
- **Reproduced:** none.
- **Source-only defects in this PR:** none.

### OLD-1 (pre-existing, unrelated to this PR; suggested priority P4/informational)
- **Statement.** In SERVER_MODE, the pstat arrays are sized once from `MAX_NTRANS`. Restart recovery can then grow the transaction table past that size. A transaction index ≥ n_trans can therefore reach the assert-only sites.
- **Location.**
  - boot_sr.c:2200 `perfmon_initialize (MAX_NTRANS)` runs before boot_sr.c:2482 `log_initialize`.
  - log_tran_table.c:997-1016: `logtb_allocate_tran_index` blocks expansion only when `rcv_phase == LOG_RESTARTED`, so during recovery it expands the table by 25% (`logtb_expand_trantable`).
  - Recovery runs loser undo under `LOG_SET_CURRENT_TRAN_INDEX (thread_p, rcv_tran_index)`. With `stats_on=yes`, `n_watchers` starts at 1 (perf_monitor.c:3192-3198).
  - Assert-only sites 7-10 then read `is_watching[k]` with k ≥ MAX_NTRANS+1. An in-doubt transaction kept at such an index and later attached (log_2pc.c:1274) does the same during normal operation.
- **Preconditions.** The log at crash time holds more unfinished transactions than the restarted server's `MAX_NTRANS − 1`, for example because `max_clients` was lowered between the crash and the restart. That is contrived.
- **Relation to this PR.** Not introduced or exposed by it: server mapping is identity. The PR's "server mode unchanged" claim holds.
- **Evidence.** Level 2-3, source only, unproven.
- **Cheapest check.** Debug server with `stats_on=yes`. Crash with N prepared XA branches, restart with `max_clients` below N, attach to the highest-index branch, then run `;.hist on`. Expect the `perfmon_start_watch` assert.
- **Fix direction, if wanted (separate ticket).** Bound-check in the assert-only sites, or size pstat arrays from the trantable after recovery.

### Non-defect documentation nit (not a finding)
The helper comment (perf_monitor.h:171-173) says SA keeps "every other index in row 1". The code deliberately leaves negatives unchanged so the `>= 0` guards still work. Suggested wording: "every positive index in row 1; a negative index (NULL_TRAN_INDEX) is returned unchanged."

## Cleared risks and rejected hypotheses
1. **A missed raw-index site, including one added by the develop merge.** Rejected: the HEAD-wide search shows all 12 sites mapped (item 1 table).
2. **The mapping turns a previously in-range index out of range.** Rejected by the monotonic argument f(x) ≤ x (level 3).
3. **SA multithreaded races on row 1.** Rejected: SA has no worker pools or daemons, parallel redo is not in SA, and base already funneled all SA work through one global index (item 2b, level 3).
4. **Client and system rows cross.** Rejected: index 0 is reserved and allocation skips non-NULL trids (item 5).
5. **CS or release `-Werror` unused-function warning.** Rejected: `static inline`, `-Wno-unused`, and the CS object compiled with no emitted symbol (level 3, plus level 4 in debug).
6. **Header compiled as C breaks.** Rejected: the body is valid C99, and no LANGUAGE C source includes the header.
7. **The memset in `xboot_unregister_client` zeroes the wrong row in SA.** Rejected: `LOG_SET_CURRENT_TRAN_INDEX (thread_p, tran_index)` precedes `perfmon_stop_watch` and the memset, so both use `slot(tran_index)` = row 1 (boot_sr.c:3566, 3631-3633).
8. **Unguarded `perfmon_time_stat` (it has no tracking gate itself).** Cleared: all callers gate on `is_perf_tracking` (page_buffer.c:4505, 4598-4608; perf_monitor_trackers.cpp:37, 46). The SA index is mapped in any case.
9. **`always_collect` writes in SA recovery.** Rejected: the only writer is SERVER_MODE-only.

## Unresolved questions (with cheapest decisive check)
- Release and optdebug compile and inlining are not executed here. Check: CI release build, then `nm -C libcubridsa.so | grep perfmon_tran_slot` (expect no symbol, i.e. inlined).
- OLD-1 reachability is unproven (pre-existing; see the check above).

## Commands run (key outputs inline above)
- git: `rev-parse`, `merge-base`, `status`, `diff --stat`, `diff` with `cmp` against the patch copy (PATCH_MATCH), `log -S` (the memset line originates in 6663cd8944 CBRD-27604; the PR commits are aee23af97f and the 9b435e89 merge).
- `rg` over src for the pstat arrays, the per-transaction perfmon APIs, `LOG_FIND_THREAD_TRAN_INDEX`/`LOG_SET_CURRENT_TRAN_INDEX` writers, `MAX_NTRANS`/`n_trans`, `STATIC_INLINE`, the CMake LANGUAGE settings and the warning flags.
- `sed`/`awk` reads of every path listed under assigned and inspected paths.
- `stat` mtimes of sources versus the build_preset_debug_gcc objects (objects newer).
- `nm -C` and `objdump -d -C` on the sa, cubrid and cs perf_monitor.c.o and boot_sr.c.o objects (read-only).
- I could not write evidence files (Claude Code in-process subagent). The raw outputs are inline above.

## Coverage and budget
- **Coverage:** complete for items 1-7 and shared Q1. Release and optdebug binaries are not inspected; the source argument stands in for them.
- **Budget:** bounded target respected. Read-only throughout: no build, no server, no file changes.
