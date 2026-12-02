# Concurrency / daemon-lifetime review — CUBRID/cubrid PR #8847

(Returned by in-process subagent, model opus, effort xhigh; saved by the coordinator; wording lightly condensed, findings, line refs and evidence unchanged. Harness: 58 tool uses, ~191k subagent tokens, ~10.5 min.)

I found no defect introduced by the PR, and the new shutdown order adds no hang or deadlock path. Under the new order, every waker of a daemon is stopped before that daemon is destroyed, on both shutdown paths, with one pre-existing exception on the startup-failure path (PE-1). All evidence is source reading (levels 2–3); nothing built or run.

## Pinned identity check
- `rev-parse HEAD` = `d360869c573f1b5f3d5bdcff511749d20fa62054`, clean. Diff `26c69b7c..d360869c`: 4 files, +46/-5. PR body read from `pr.json`.

## Inspected paths
boot_sr.c (`xboot_shutdown_server` 3114–3200, `error:` 2790–2850, daemon init 2435–2470, HA state change 2737); log_manager.c (`log_final` 1847–1962, `log_stop_ha_delay_registration` 1990, `log_checkpoint_daemon_destroy` 2006, wakeups 10757–10816, daemon tasks/init/destroy 10836–11205, checkpoint wake sites 4034, 6060, 6226, 6363, `log_append_ha_server_state` ~3413–3445); page_buffer.c (wake sites 8967–9075, 10263–10330, 10471, 11826, 12569–12584; daemons 18150–18445; log-flush wakes 4537, 4616); log_page_buffer.c (2670–2715, 5922–6262, 6265–6530, 7343–7720, 4152, 4176); thread_manager.cpp 205–230, thread_manager.hpp 452–501; thread_daemon.cpp; thread_looper.cpp 119–182; thread_waiter.cpp 77–222; double_write_buffer.cpp (2116, 2149, 2816, 4034–4165, 3443); server_support.c (697–735, 1648, 1746–1770); network_sr.c 1266–1284; network_interface_sr.cpp:2827; px_worker_manager_global.cpp 53–95; pl_sr.cpp; dblink_2pc_daemon.c 588–600; `cdc_daemons_destroy` (14983); vacuum.c 1442; session.c 622–693; load_worker_manager.cpp 169–186; catalog_class.c 5508–5590; all `create_daemon`/`create_worker_pool` sites.

## Destroy semantics (level 2)
- `destroy_daemon(daemon*&)` returns early on NULL (`thread_manager.cpp:209-212`); otherwise `destroy_and_untrack_resource` (`thread_manager.hpp:453-481`): untrack under mutex → `stop_execution()` → `delete res` → `res = NULL`.
- `daemon::stop_execution` (`thread_daemon.cpp:89-104`): `m_looper.stop()` (atomic exchange), `wakeup()`, `m_thread.join()`. The loop checks `is_stopped()` only between executions (228–237), so an in-flight checkpoint finishes before destroy returns (author's 8 s stop).
- Pointer cleared only after `delete`; wakers read a plain non-atomic pointer with check-then-call (`log_manager.c:10759-10761, 10773-10775, 10786-10790`; `page_buffer.c:12572-12574, 11826-11830`; `double_write_buffer.cpp:2112-2116, 2145-2149, 2814-2816`). A concurrent waker can call `wakeup()` during join (harmless), after `delete` (UAF), or after NULL store (the `this=0x0` crash). Safe only if every concurrent waker is joined before destroy, or the waker is the destroying thread. The PR relies on ordering.

## Wake graph (new order)
| Daemon | Wakers | Destroyed | Wakers stopped first? |
|---|---|---|---|
| Page flush | `pgbuf_wakeup_page_flush_daemon` (12569) from page-fixing threads via `pgbuf_allocate_bcb` (9024, 9075), `pgbuf_get_victim_from_lru_list` (10266, 10326): request workers, vacuum, CDC, PL, PQ, loaddb, checkpoint, HA delay (`catalog_class.c:5544-5583`), shutdown thread; maintenance daemon (10471) | 18398, from 3174 / 2830 | Normal: yes (css_init 700-732; vacuum 3130/3161; HA delay 3156; session 3137; 2PC 3165; CDC 3170; PL 3171; PQ 3172; checkpoint 3173 new; maintenance 18397). Error: yes except HA delay (PE-1) |
| Post-flush | only `pgbuf_bcb_flush_with_wal(is_page_flush_thread=true)` (11826–11830) | 18399 | Yes |
| Maintenance | none | 18397 | n/a |
| Flush-control | none (token producer) | 18400 | Yes |
| Checkpoint | `log_wakeup_checkpoint_daemon` (10771) from `log_sysop_end_final` (4034), `log_complete` (6060), `log_complete_for_2pc` (6226, 6363), `slog_checkpoint` | 2009 (new) from 3173 / 2827; 11199 NULL no-op | Yes on both paths; remaining daemons neither end sysops nor complete transactions; self-wake during join is before delete |
| Log flush | `log_wakeup_log_flush_daemon` (10784) from page flush (4537, 4616), commit wait (4152, 4176), prior-list (`log_append.cpp:1606`), HA delay (`log_append_ha_server_state` ~3443) | 11202 in `log_final` | Yes on both paths |
| Remove-log-archive | `logpb_archive_active_log` (5944) via `logpb_next_append_page` (2713): log flush, checkpoint, HA delay, shutdown thread | 11203, now last | Yes on both paths. Before the PR it was destroyed first while flush/checkpoint were alive — pre-existing window closed by the PR |
| HA delay | none | normal 1993 (from 3156); error only in `log_final` (11200) | it is a waker of page flush/log flush; outlives `pgbuf_daemons_destroy` on error path (PE-1) |
| Clock | none | 11201 | n/a |
| DWB flush-block | `dwb_add_page` (2816) | normal in `dwb_destroy` after `log_final`; error 2831 | Yes |
| DWB file-sync | `dwb_flush_block` (2116, 2149) | 4138 after 4137 | Yes |
| Others (vacuum, session, CDC, PL monitor, 2PC, PQ pool, loaddb, request/connection workers, concurrency slot) | — | before checkpoint destroy on both paths | — |

## Q1 answer (independent)
Normal path: no live thread other than the shutdown thread itself can wake a pgbuf daemon after `pgbuf_daemons_destroy`, the checkpoint after `log_checkpoint_daemon_destroy`, or `log_Flush_daemon` / `log_Remove_log_archive_daemon` after their destroys. (1) `css_init` joins request/connection/loaddb/log-writer threads before `xboot_shutdown_server` (`network_sr.c:1280/1284`). (2) Every other page-fixing/sysop thread is joined before 3174; HA delay at 3156. (3) Survivors after 3174 (dwb, log flush, archive, clock, deadlock-detect) have no path to the two wake functions (dwb's only `pgbuf_` call is `pgbuf_invalidate_all` at 3345 on the shutdown thread). (4) Shutdown thread's later calls follow its own NULL stores. (5) `log_daemons_destroy` new order destroys each waker before its wakee.

Error path: one pre-existing exception — `log_Check_ha_delay_info_daemon` is not stopped before `pgbuf_daemons_destroy` (2830); see PE-1.

Atexit path (`boot_shutdown_server_at_exit`, 256–263): request workers still running; pre-existing, declared out of scope.

## Candidate findings
### Introduced by the PR
None.

### PE-1 (P3, pre-existing): HA delay daemon can fix pages after pgbuf daemons are gone on the startup-failure path
- Location: `boot_sr.c:2811-2834` (error label hunk edited by this PR). `log_stop_ha_delay_registration` (`log_manager.c:1990`) is called only on the normal path (3156).
- Preconditions: daemon exists (HA enabled or `supplemental_log > 0`, `log_manager.c:11139-11145`); `boot_Server_status` not DOWN on the error path, requiring `css_change_ha_server_state` (2737) to set MAINTENANCE/UP (`server_support.c:1746-1770`) followed by `partition_cache_init` failure (2742–2745); daemon inside `catcls_get_apply_info_log_record_time` failing to find a victim while `pgbuf_daemons_destroy` runs. Very narrow.
- Not introduced or widened by the PR, but the PR makes this block the place where wakers are stopped and this one is missing.
- Fix: call `log_stop_ha_delay_registration ();` in the error path before `log_checkpoint_daemon_destroy ()` (NULL-safe).
- Evidence level 2–3, not executed. U2 open.

### PE-2 (P4 / informational, pre-existing): pointer cleared after `delete`, read without synchronization
- `thread_manager.hpp:466-469`. Waker loads non-NULL → D joins and deletes → waker calls `wakeup()` on freed object (UAF), or NULL if reloaded. New assert guards only checkpoint→pgbuf; other orders are comment-only (PR Remarks admit). Cheap partial improvement (out of scope): swap the global to NULL before `stop_execution`.

### PE-3 (P4 / informational, pre-existing): stop request can be lost, delaying shutdown by up to one daemon period
- `thread_waiter.cpp:81-86`, `thread_looper.cpp:121`. Daemon passes `is_stopped()` check but has not entered `goto_sleep` (status RUNNING); D's `wakeup()` returns without waking; daemon sleeps a full period (checkpoint: `checkpoint_interval`, default 360 s, min 60 s, `system_parameter.c:1456-1458`). `m_status` read without mutex. Exposure unchanged by the PR. Level 2, not executed.

## Cleared risks
- C1 NULL / double destroy safe (`thread_manager.cpp:209-212`). Level 2.
- C2 waiting for in-flight checkpoint cannot hang more than before: between new and old join points only destroys occur; all helpers alive at old join are alive at new; shutdown thread holds no `LOG_CS`, `TR_TABLE_CS`, `chkpt_lsa_lock` or page latch (`log_manager.c:1856-1862`). Error path puts checkpoint stop (2827) before `BO_DISABLE_FLUSH_DAEMONS` (2829), so a checkpoint waiting for direct victims (`page_buffer.c:8967-9030`) is still served. Level 3.
- C3 archive daemon can safely go last. Level 2–3.
- C4 new assert cannot fire falsely (two callers, SA false). Level 2.
- C5 PL / PQ moved earlier safe (`px_worker_manager_global.cpp:83-95`, `pl_sr.cpp:239-251`). Level 2–3.
- C6 order inside `pgbuf_daemons_destroy` correct (unchanged). Level 2.
- C7 dwb destroy order correct. Level 2.

## Rejected hypotheses
- H1 log flush / archive wake checkpoint: rejected.
- H2 dwb wakes page flush: rejected.
- H3 archive daemon fixes data pages: rejected (`vacuum_min_log_pageid_to_keep` in-memory, `vacuum.c:~6175`).
- H4 session-control / deadlock-detect survives as waker: rejected (deadlock path by grep only, medium confidence).
- H5 `log_abort` in `log_final` races checkpoint destroy: rejected (same thread).

## Unresolved
- U1 no execution evidence. Cheapest: replay author's `t28341-inject.patch` + `ck3.sh` on head debug; PE-1 fault injection with HA/supplemental log + maintenance.
- U2 can boot enter MAINTENANCE/UP at 2737 before a later `goto error`? Trace `PRM_ID_HA_SERVER_STATE` from `cubrid heartbeat` / `cub_server -m`.

## Coverage / budget
Complete for assigned invariant (levels 2–3); partial only for missing execution and grep-level deadlock-detect check. ~48 tool calls (harness: 58), within 40–60.
