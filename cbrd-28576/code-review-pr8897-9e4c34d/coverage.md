# Coverage: CUBRID/cubrid#8897 at `9e4c34d1cc6e`

Snapshot: base and merge base `09a34bf50ca317cba348ee11144a18094b6ddddf`, head `9e4c34d1cc6e8edde2979c372040a94436624394`. Date: 2026-12-03 (Asia/Seoul).

| Path or invariant | Owner | Evidence | Result | Remaining |
| --- | --- | --- | --- | --- |
| `src/object/work_space.c` declarations: `ws_Defer_free`, `ws_Deferred_instances`, `ws_Deferred_classes` become `CUB_THREAD_LOCAL` | Coordinator (systems and concurrency) | Macro definition; all uses (grep); `readelf` of the base and head libraries | Correct; affects only the MULTI_CONN build | — |
| `src/object/work_space.c` `ws_final()` comment | Coordinator | Read against `boot_finalize_client_sub` | Accurate | — |
| `src/transaction/transaction_cl.c` comment in `tran_abort_only_client` | Coordinator | Read against `boot_shutdown_client_sub` and `db_restart_sub` | Accurate. `db_restart_sub` reaches `db_shutdown_sub` too, so it is covered. | — |
| Invariant: the deferral window and its drain stay on one thread (push, pop, flag) | Coordinator and challenger (shared question) | S1–S3, level 3, both models independent; TC replay, level 5 | Safe | — |
| Invariant: alloc and free use the same allocator per object | Coordinator and challenger | S4, `quick_fit.c` | Safe after the fix; the base had a cross-allocator path | — |
| Invariant: instances are freed before their class, and the drain comes before area finalization | Coordinator and challenger | S3, S5 | Safe | — |
| Process-wide areas reached by the free | Coordinator | S6, `area_mutex` | Safe (mutex) | — |
| Main client (`db_restart`/`db_shutdown`) with TLS lists | Challenger (d) | `gv_main_client_thread`; sub-client registration guard | Safe; leak only when restarting from another thread (informational) | — |
| Single-connection, server, and SA builds | Coordinator | The macro is empty outside `CS_MODE && MULTI_CONN_TO_A_SERVER` | Unchanged | — |
| Recovery (WAL, undo, redo) | Not applicable | No log, page, or recovery code touched | — | — |
| HA (replication, applylogdb) | Recheck needed when #8052 merges | No develop binary links `libcubridcs_mc` today. #8052 (parallel applylogdb) is OPEN as of 2026-12-03 (head `ba46f59afb6b`), not yet merged into develop, and loads `libcubridcs_mc` for `applylogdb` on Linux | Not exercised on develop; the same failure pattern is covered by TC #5366 | When #8052 merges: rerun its HA slave kill and applylogdb SIGTERM scenario with this fix (the author plans the same) |
| Storage and performance | Coordinator | 3 TLS accesses on the abort path only | No material cost | — |
| Paired TC #5366 | Coordinator | [TC report](../code-review-tc-pr5366-604cd96/report.md) | Tells base from head: base 2 of 2 NOK, head 2 of 2 OK | — |

Shared challenge question: "After the change, can a deferred node, the flag, or the drain cross threads, or run while a caller still holds the objects or after their allocator or area is finalized?" Claude Opus 5.5 (coordinator) and Claude Sonnet 5.5 (subagent) answered independently: safe for (a)–(e), no defect.

Coverage limits: release build, helgrind, and the HA scenario were not run by this review (the PR body reports release and helgrind runs). The debug_gcc preset's OOS unit tests do not compile at base `09a34bf50`, a problem outside this PR, so they were turned off for the build.
