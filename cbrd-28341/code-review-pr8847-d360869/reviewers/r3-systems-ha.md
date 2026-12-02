# Systems (C/C++) + HA review — CUBRID/cubrid PR #8847

(Returned by in-process subagent, model sonnet, effort xhigh; saved by the coordinator; list formatting lightly condensed, findings and evidence unchanged. 64 tool uses, ~172k subagent tokens, ~6.1 min.)

**Verdict:** no defect found in this change (no P0–P2). One low-priority, pre-existing residual is listed as C-1. HA is not affected.

## 1. Pinned identity
- `git rev-parse HEAD` is `d360869c573f1b5f3d5bdcff511749d20fa62054` and `git status --short` is empty (0 lines). This matches the pinned head.
- The merge base is `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`.
- `git diff <base> <head>` is byte-identical to `review-run/pr.patch` (`diff` printed "patch identical to git diff").

## 2. Inspected paths
Changed files, read in full around each hunk: `src/storage/page_buffer.c`, `src/transaction/boot_sr.c`, `src/transaction/log_manager.c`, `src/transaction/log_manager.h`.

Unchanged code that determines correctness: `src/storage/page_buffer.h`; `src/thread/thread_manager.hpp`/`.cpp` (`destroy_daemon`, `destroy_and_untrack_resource`); `src/thread/thread_daemon.cpp` (daemon loop, `stop_execution`); `src/query/parallel/px_worker_manager_global.cpp`; `src/sp/pl_sr.cpp` (`pl_server_destroy`); `src/connection/server_support.c` (`css_change_ha_server_state`); `src/communication/network_sr.c` (shutdown call site); `src/transaction/log_page_buffer.c` (`logpb_archive_active_log`, `logpb_remove_archive_logs_exceed_limit`, `logpb_checkpoint`); `src/transaction/log_writer.c` (`logwr_get_min_copied_fpageid`, `last_chkpt_pageid`); `src/transaction/log_applier.c` (`LOG_END_CHKPT`); `src/base/error_manager.h`; `CMakeLists.txt`, `cs/CMakeLists.txt`, `sa/CMakeLists.txt`, `cubrid/CMakeLists.txt`; `.github/workflows/gha-ci.yml`; `docs/build.md`; `AGENTS.md`, `src/AGENTS.md`, `src/transaction/AGENTS.md`; the PR body (`pr.json`).

## 3. Compile-variant table

| file / hunk | SERVER (libcubrid / cub_server) | SA (libcubridsa) | CS | evidence |
|---|---|---|---|---|
| `page_buffer.c` `pgbuf_daemons_destroy` (new `assert`) | compiled; inside `#if defined (SERVER_MODE)` (~18386–18401); assert active only without `NDEBUG` | not compiled (definition and declaration `page_buffer.h:534-537` are SERVER_MODE-only) | not built | grep; read |
| `page_buffer.c` include of `log_manager.h` | yes, `page_buffer.c:43` (already uses `log_is_log_flush_daemon_available`) | same | n/a | read |
| `boot_sr.c` startup-failure `error:` hunk | inside `#if defined(SERVER_MODE)` (~2815) | skipped | not built | read |
| `boot_sr.c` `xboot_shutdown_server` hunk | inside `#if defined(SERVER_MODE)` (~3159) | skipped (SA has its own block) | not built | read |
| `log_manager.c` `log_checkpoint_daemon_destroy` | body under SERVER_MODE; `log_Checkpoint_daemon` declared only under SERVER_MODE (394–397) | empty no-op, never called from SA code | not built | read |
| `log_manager.c` `log_is_checkpoint_daemon_available` | `log_Checkpoint_daemon != NULL` | `return false` | not built | read |
| `log_manager.c` `log_daemons_destroy` reorder | SERVER_MODE-only static | not compiled | not built | read |
| `log_manager.h` two new declarations | unguarded, like neighbours | same; defined in both variants | header `#error` unless SERVER/SA | `log_manager.h:25-27`, `:83-84`, `:240-241` |

- `page_buffer.c`, `boot_sr.c`, `log_manager.c` are only in `cubrid/CMakeLists.txt` and `sa/CMakeLists.txt` (LANGUAGE CXX). Level 2.
- No `unit_tests/` file lists or stubs these symbols. Level 2.
- `release` is `-DNDEBUG` (`CMakeLists.txt:244,246`): assert compiles out; new externs still defined. Level 3.
- No build run by this reviewer.

## 4. Safety facts

**F1. Double destroy of `log_Checkpoint_daemon` is a no-op.** Level 2–3. `destroy_daemon (daemon *&)` returns at once on NULL (`thread_manager.cpp:208-211`). Otherwise `destroy_and_untrack_resource` untracks, `stop_execution ()` (joins), `delete res; res = NULL` (`thread_manager.hpp:453-478`). Later destroy in `log_daemons_destroy` sees NULL. Same for `log_Check_ha_delay_info_daemon`.

**F2. The new assert fires only on a real ordering error.** Level 2–3. `pgbuf_daemons_destroy` has exactly two callers (`boot_sr.c:2830`, `:3174`), both now preceded by `log_checkpoint_daemon_destroy ()`. `log_daemons_init` is the last step of `log_initialize`, so a failed boot before that leaves the pointer NULL. SERVER_MODE-only.

**F3. `assert` aborts only in debug builds; CI runs debug.** Level 2. Standard `<assert.h>` (`page_buffer.c:30`). `gha-ci.yml` shell/sql/medium use `"build_mode": "debug"`.

**F4. Daemon behaviour after the move.** Level 2–3. After `log_checkpoint_daemon_destroy ()` the pointer is NULL; wakers (`log_sysop_end_final`, `log_complete` ×3, `slog_checkpoint`) call NULL-safe `log_wakeup_checkpoint_daemon`. Nothing waits for checkpoint completion. While the checkpoint daemon is joined, page flush / post-flush / maintenance / DWB / log flush daemons are alive, so an in-flight `logpb_checkpoint` completes. `pgbuf_wakeup_page_flush_daemon` falls back to local flush when the daemon is gone (`page_buffer.c:12569-12585`). The new order also removes a debug assert hazard in `pgbuf_get_victim` (`assert (pgbuf_is_page_flush_daemon_available ())`, ~10282).

**F5. The destroy join cannot deadlock.** Level 3. Shutdown thread holds no CS/latch at the join; runs after `log_abort_all_active_transaction`, `vacuum_stop_*`, CDC/PL/parallel destroys. Main call site `network_sr.c:1280-1284`, after `css_init` returns.

**F6. Moving parallel-query destroy and `pl_server_destroy` earlier is safe.** Level 2. `destroy ()` returns early if never created (`px_worker_manager_global.cpp:80-86`).

**F7. `BO_DISABLE_FLUSH_DAEMONS ()` still precedes `pgbuf_daemons_destroy` in `error:` path.** Level 2.

## 5. Candidate findings

**C-1 (P3, pre-existing, not reproduced): HA-delay daemon is not stopped before `pgbuf_daemons_destroy` in the startup-failure path.**
- Location: `src/transaction/boot_sr.c` `error:` hunk (~2817–2833).
- Mechanism: `log_check_ha_delay_info_execute` gates on `BO_IS_SERVER_RESTARTED ()`. Normal shutdown stops it via `log_stop_ha_delay_registration ()` before `pgbuf_daemons_destroy`; the `error:` path does not (destroyed later in `log_daemons_destroy`). The gate can open early: `css_change_ha_server_state (... HA_SERVER_STATE_MAINTENANCE ...)` (`boot_sr.c:2737`) → `boot_server_status (BOOT_SERVER_MAINTENANCE)` (`server_support.c:~1770`); a later failure (e.g. `partition_cache_init`) jumps to `error:`. The daemon may then run `catcls_get_apply_info_log_record_time` (catalog heap read → page fix → `pgbuf_wakeup_page_flush_daemon`).
- Preconditions: HA/supplemental log, maintenance state at boot, failure after that point, daemon task executing in the window.
- Evidence: level 2–3, no probe.
- Fix direction: call `log_stop_ha_delay_registration ()` in `error:` before `pgbuf_daemons_destroy`, or accept the narrow window.

## 6. Standards and style notes
Material: none.

GNU indent (level 4): copies of head and base files run through CI-pinned `indent -l120 -lc120` (GNU indent 2.2.11, `/usr/local/bin/indent`) differ by 0 lines. No added line > 120 cols. New functions outside INDENT-OFF regions correctly; `log_daemons_destroy` remains inside its INDENT-OFF/ON region (10835–11206). Naming consistent.

Nits:
1. `log_checkpoint_daemon_destroy` comment says "the other log daemons stop in log_final"; the HA-delay daemon stops earlier via `log_stop_ha_delay_registration`.
2. `log_is_checkpoint_daemon_available ()` has a single caller inside `assert` (unused in release) — acceptable, mirrors neighbour.
3. `cdc_daemons_destroy` is declared under SERVER_MODE while `log_checkpoint_daemon_destroy` is unguarded with an SA no-op body — follows `log_stop_ha_delay_registration`.
4. `error:`-path comment describes page-fix-driven failure; in practice checkpoint is usually gated off there.

## 7. HA conclusion: not affected
- Checkpoint daemon: only the join moves earlier; `log_final` unchanged (final header `is_shutdown`, `chkpt_lsa`). `applylogdb` treats `LOG_END_CHKPT` as no-op (`log_applier.c:7604`); `copylogdb` reads `last_chkpt_pageid` from header (`log_writer.c:1269`).
- HA-delay daemon: stop position unchanged.
- Remove-log-archive daemon: same inputs (`logwr_get_min_copied_fpageid`, `log_max_archives`); destroyed last but still at top of `log_final` before `LOG_CS_ENTER`. Loop re-checks `is_stopped` after pause (`thread_daemon.cpp:227-236`). Only difference: a wake from checkpoint/log flush daemon during their final stop window now takes effect (at most one extra removal pass, same rules).
- No new log records/fields, protocol, on-disk or config change.

## 8. Cleared risks and rejected hypotheses
- Rejected: early destroy deadlocks on a gone daemon (F4, F5).
- Rejected: other `pgbuf_daemons_destroy` caller with live checkpoint (F2).
- Rejected: SA build break; CS/unit-test link break.
- Rejected: remove-log-archive daemon depends on something torn down before its new position.
- Pre-existing, not introduced: check-then-use wake pattern (`if (log_Checkpoint_daemon) log_Checkpoint_daemon->wakeup ()`, `pgbuf_is_page_flush_daemon_available` then `->wakeup`). The PR closes it for checkpoint→pgbuf by ordering.
- Out of scope per PR: `boot_shutdown_server_at_exit` atexit path (`boot_sr.c:256-264`).

## 9. Unresolved questions
1. Release `-Werror` / SA compile not executed by reviewer (PR CI reports release+debug pass).
2. C-1: gdb/fault-injection run with HA maintenance + forced failure at `partition_cache_init`. Not needed for merge.
3. Archive removal at shutdown with `log_max_archives` and copylogdb entry: code-evidence only.

## 10. Coverage and budget
- Coverage: complete for assigned scope. Execution evidence limited to indent run (level 4); rest level 2–3.
- Budget: ~48 counted tool calls (harness: 64 tool uses), top of the 30–50 target. No agents spawned, no source changes.
- Scratch: indent copies in `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-28341/348d5eb8-6071-439d-b15a-fe3417bbfe34/scratchpad/head` and `.../scratchpad/base`.
