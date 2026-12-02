# Recovery / checkpoint / flush review — CUBRID/cubrid PR #8847

(Returned by in-process subagent, model sonnet, effort xhigh; saved by the coordinator; wording lightly condensed, findings, line refs and evidence unchanged. Harness: 65 tool uses, ~211k subagent tokens, ~8.5 min.)

I found no defect in the invariant I own: shutdown and restart atomicity and durability are unchanged. I only read source and ran no builds or servers, so every claim below is evidence level 2-3. The author's FAIL-to-PASS reproduction in the PR body is level 5, but I did not replay it.

## 1. Pinned identity check
- `git -C /home/vimkim/gh/cb/CBRD-28341 rev-parse HEAD` returns `d360869c573f1b5f3d5bdcff511749d20fa62054`, which equals the stated head. The tree is clean.
- Merge base is `26c69b7c69`. `git diff --stat` shows only the 4 files in the patch.
- Commits on top of the base: f8391d4108, 079e6bf5a1, and the merge d360869c57.

## 2. Paths inspected
- boot_sr.c: `boot_restart_server` (2380-2860, error path 2791-2845), `xboot_shutdown_server` (3114-3195), `boot_shutdown_server_at_exit` caller (263), other `xboot_shutdown_server`/`log_final` callers.
- log_manager.c: `log_final` (1847-1983), `log_stop_ha_delay_registration` (1990), `log_checkpoint_daemon_destroy` (2006), `log_initialize` (1109-1125), wakeup functions (10750-10830), `log_checkpoint_execute` (10838), daemon init/destroy (11075-11205), `log_complete` (5976), `log_sysop_end_final` (4004), `cdc_daemons_destroy` (14983).
- log_page_buffer.c: `logpb_checkpoint` (7343-7870), `logpb_archive_active_log` (5922), `logpb_next_append_page` (2713), `logpb_remove_archive_logs_exceed_limit` (6265-6500), `logpb_flush_log_for_wal` (4090-4180).
- page_buffer.c: `pgbuf_flush_checkpoint` (4725), `pgbuf_flush_chkpt_seq_list` (4867), page-flush wake sites, `pgbuf_daemons_*` (18290-18450), daemon task bodies.
- thread_daemon.cpp, thread_looper.cpp, thread_manager.hpp/cpp, thread_entry_task.cpp, server_support.c `css_init` (634-760), double_write_buffer.cpp, px_worker_manager_global.cpp, session.c, log_writer.c; PR body in pr.json.

## 3. Safety facts

| # | Fact | Source | Level | Status |
|---|---|---|---|---|
| F1 | `log_final` does not use the checkpoint daemon: aborts transactions, `logpb_flush_pages_direct`, `pgbuf_flush_all(NULL_VOLID)`, `fileio_synchronize_all`; with no loose ends sets `is_shutdown=true`, `chkpt_lsa=append_lsa`, else calls `logpb_checkpoint` directly; then `logpb_flush_header`. | log_manager.c:1937-1964 | 2 | holds |
| F2 | No checkpoint needed between `log_checkpoint_daemon_destroy` and `log_final`; the clean-shutdown header mark is the durable commit point. | log_manager.c:1540, 1955 | 2-3 | holds |
| F3 | A dropped `log_wakeup_checkpoint_daemon` is harmless (NULL-checked, 10771-10776); covered by F1. | log_manager.c:126-129, 10771 | 2 | holds |
| F4 | Daemon stop never interrupts an in-flight checkpoint: `stop_execution` sets looper flag, wakes, joins (thread_daemon.cpp:90-105); `context.shutdown=true` only after the loop exits (thread_daemon.cpp:213-238, thread_entry_task.cpp:118-121), so `thread_p->shutdown` early exits in `pgbuf_flush_checkpoint` (page_buffer.c:4821, 4904) cannot fire. Join waits for the whole `logpb_checkpoint` (matches author's 8s stop). One extra checkpoint can start after the flag is set if the loop check passed first. | thread_daemon.cpp, thread_looper.cpp:119-176 | 3 | holds |
| F5 | Mid-way failed checkpoint is consistent: `hdr.chkpt_lsa` changes only after END_CHKPT appended and flushed (log_page_buffer.c:7678, 7695). | log_page_buffer.c:7343-7870 | 2-3 | holds |
| F6 | `destroy_daemon(NULL)` returns (thread_manager.cpp:206-211); `worker_manager_global::destroy()` returns when pool NULL (px_worker_manager_global.cpp:79-84); `log_is_checkpoint_daemon_available()` false in SA. New assert holds on both paths. | | 2-3 | holds |
| F7 | On the error path `BO_IS_SERVER_RESTARTED()` is normally false; `log_checkpoint_execute`/`log_flush_execute` return immediately (log_manager.c:10840-10842, 11020); joining stops an idle thread. | boot_sr.h:84, boot_sr.c:2780 | 3 | holds, edge case CF-1 |
| F8 | Error path keeps checkpoint stop before `BO_DISABLE_FLUSH_DAEMONS`; otherwise a real checkpoint could wait on disabled page-flush tasks (page_buffer.c:18160-18175). | boot_sr.c:2827-2830 | 2 | holds; order matters |
| F9 | Archive removal respects `last_arv_num_for_syscrashes`, vacuum, CDC, flashback, backup, `logwr_get_min_copied_fpageid`, `log_max_archives`, under LOG_CS. | log_page_buffer.c:6287-6465 | 2 | holds |
| F10 | Only `logpb_archive_active_log` wakes the remove-archive daemon (log_page_buffer.c:5944), reached from `logpb_next_append_page` (2713). Wake is not durable; daemon position affects only use-after-free/dropped wakes. | | 2-3 | holds |
| F11 | DWB daemons independent: in `xboot_shutdown_server` they stop inside `dwb_destroy` after `log_final` (boot_sr.c:3183, double_write_buffer.cpp:3443); error path unchanged. DWB code makes no pgbuf/log wake calls. | | 2 | holds |

## 4. Q1 answer (independent)
Under normal shutdown through `css_init`, no. `destroy_and_untrack_resource` joins then deletes (thread_manager.hpp:469-471); pointer cleared only after `delete`. Wake sites `if (p) p->wakeup()` read the global twice, so safety rests on every waker being joined before the target is destroyed, not on the NULL check.

Threads gone before the checkpoint stop: request workers (server_support.c:709), log writers (733), vacuum (715; boot_sr.c:3133, 3154), load sessions (718), CDC (boot_sr.c:3170), PL (3171), parallel-query (3172), HA delay daemon (3151), 2PC daemon (3160).

Checkpoint wakers: `log_sysop_end_final` (log_manager.c:4034), `log_complete` (6060, 6226, 6363), `slog_checkpoint` (network_interface_sr.cpp:2827). Callers all gone; shutdown thread's `log_abort_all_active_transaction` (boot_sr.c:3130) runs before the stop, its `log_final` abort loop (1906) sees NULL written by itself.

Daemons alive at checkpoint stop: dwb-flush-block, dwb-file-sync, log-flush, log-rm-archive, log-clock, session-control, lock-deadlock-detect, 4 pgbuf daemons. DWB: no pgbuf/log wake. `log_flush_execute` only `logpb_flush_pages_direct`. rm-archive (10905-10925) and session-control (session.c:605-614) contain no sysop/commit/checkpoint; session-control and deadlock-detect not traced transitively.

pgbuf wakers: `pgbuf_wakeup_page_flush_daemon` (page_buffer.c:12569-12583) from `pgbuf_allocate_bcb` (9024, 9075), `pgbuf_get_victim_from_lru_list` (10266, 10326), `pgbuf_direct_victims_maintenance` (10471); post-flush wake (11830) from flush thread. After checkpoint stop only the shutdown thread fixes pages and takes the fallback (12574-12583). Order inside `pgbuf_daemons_destroy` matches wake direction.

`log_Flush_daemon` wakers: log_append.cpp:1606, log_page_buffer.c:4152, 4176, page_buffer.c:4537, 4616 — all gone or shutdown-thread-only when cleared.

`log_Remove_log_archive_daemon` waker: only `logpb_archive_active_log`; reachable from checkpoint (destroyed), log flush (destroyed just before in new order, 11198-11203), shutdown thread (NULL). Base order destroyed rm-archive first, so a live checkpoint/flush daemon could wake it during the delete-then-NULL window; head closes it.

Surviving exposure, pre-existing: `boot_shutdown_server_at_exit` (boot_sr.c:257-265) atexit path without `css_init` worker join (PR states out of scope); double read of the global in each wake site.

Error path: same argument; only the booting thread exists (`css_init` runs after `boot_restart_server` returns); parallel-query, CDC, PL, vacuum stopped before the checkpoint stop.

## 5. Durable-state sequences (clean shutdown at head)
- S0 running: `is_shutdown=false`, `chkpt_lsa` last completed checkpoint.
- S1-S2 workers/vacuum/CDC/PL/PQ stopped; transactions aborted.
- S3 checkpoint daemon joined: idle, or in-flight checkpoint finished. Crash during it → old `chkpt_lsa`, START without END → normal crash recovery (F5).
- S4 pgbuf daemons joined; durable state unchanged.
- S5 `log_final`: join other log daemons, flush log, flush data (WAL first), sync. Crash before S6 → `is_shutdown=false`, crash recovery.
- S6 `is_shutdown=true`, `chkpt_lsa=append_lsa`, header flushed (commit point). Base differs only S3-S5 (checkpoint could run concurrently with pgbuf teardown). Durable result after S6 identical.

## 6. Candidate findings
**CF-1** (P3 / documentation accuracy of PR text, not code): Remarks say error-path calls "return immediately from daemons or managers not yet created" — true only for failures before `pgbuf_daemons_init` (boot_sr.c:2447) and `log_initialize` (2459). Later `goto error` (e.g. `boot_after_copydb`, `vacuum_boot`, `locator_initialize`, `pl_server_wait_for_ready`, `partition_cache_init`) join a live idle checkpoint thread — still correct. With `BOOT_SERVER_MAINTENANCE` set during boot (server_support.c:1770) a real checkpoint can run; new order waits for it with flush daemons still enabled — better than base. Impact none; reword Remark. Not replayed.

**CF-2** (informational, pre-existing, partly reduced): non-atomic `if (p) p->wakeup()`, pointer cleared after `delete` (thread_manager.hpp:469-471). Atexit path remains exposed. Fix direction: separate change (atomic exchange before delete, or hold/release).

**CF-3** (nit): new comment in `log_daemons_destroy` (log_manager.c:11196) reads as if the checkpoint daemon is stopped there; it is now a fallback no-op on both normal paths. Only checkpoint→pgbuf is enforced by assert; other orders are comment-only (stated in PR).

## 7. Cleared risks and rejected hypotheses
- Dropped checkpoint loses data/log: rejected (F1-F3).
- Checkpoint interrupted by daemon stop: rejected (F4; F5 as backup).
- Skipped final loose-end checkpoint via `run_nxchkpt_atpageid==NULL` early return (log_page_buffer.c:7385): rejected; unchanged vs base.
- Archives removed early: rejected (F9). Writers stopped, `logwr_get_min_copied_fpageid` returns NULL and blocks removal unless `force_remove_log_archives`. Only new behaviour: final archive wake from flush daemon now honoured (possible extra removal pass).
- rm-archive last position: needed and sufficient.
- Stale CDC state for longer-lived rm-archive: static globals (log_manager.c:14774, 14940), no UAF.
- Pre-existing, unchanged: checkpoint concurrent with shutdown-thread sysop logging; DWB destroyed before `log_final` on error path.
- Debug assert on error path: cannot fire (F6).
- SA build: no-op / false / SERVER_MODE-guarded.

## 8. Unresolved questions
- U1 error path after `log_initialize` not executed. Check: debug server, mismatched timezone library so `check_timezone_compat` fails; expect exit with error, no assert, no crash recovery on next good start.
- U2 rm-archive wake honoured at shutdown: small active log, write load, `cubrid server stop`; expect no crash, archives ≤ `log_max_archives`.
- U3 shutdown wall-clock base vs head with `checkpoint_interval=1min` + heavy writes (expected similar).
- U4 session-control and lock-deadlock-detect transitive closure for `pgbuf_fix`/`log_sysop_start` (low risk).

## 9. Coverage
Partial: primary recovery invariants complete at source level (2-3), no execution; U1, U3, U4 open.

## 10. Budget
About 55 tool calls (harness: 65), within 40-60. No agents, no source/build changes.
