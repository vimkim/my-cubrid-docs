# Coordinator probe P1 — startup-failure path after log_initialize, then clean stop/restart (head d360869c)

Raw files referenced below (gdb-run.log, start*.log, stop*.log, server-testdb*.err) are kept in the local review run directory; this file summarizes them.

Environment: debug_gcc build of head d360869c573f1b5f3d5bdcff511749d20fa62054 (build log ../build-debug.log, exit 0),
installed to /home/vimkim/.cub/install/CBRD-28341/debug_gcc, cub-workenv testdb (HA disabled, supplemental_log default).

## P1a forced boot failure with all daemons live (gdb-run.log, gdb-cmds.txt, run.sh)
Command: `direnv exec . bash run.sh <dir>` → `gdb -batch -x gdb-cmds.txt --args $CUBRID/bin/cub_server testdb`
- Breakpoint at `partition_cache_init` (boot_sr.c:2740, after log_initialize and pgbuf/log daemons init):
  `log_Checkpoint_daemon = 0x555567916e50`, `pgbuf_Page_flush_daemon = 0x5555678fef70`, `boot_Server_status = 2` (BOOT_SERVER_DOWN).
- Forced `return -1` → `goto error`.
- `log_checkpoint_daemon_destroy` reached from boot_restart_server boot_sr.c:2827 with live checkpoint daemon.
- At `pgbuf_daemons_destroy` (page_buffer.c:18395 assert line): `log_Checkpoint_daemon = 0x0`, page flush daemon still live → assert holds.
- `log_final` reached with `pgbuf_Page_flush_daemon = 0x0`.
- Process: "Unable to restart/initialize the database server." exit code 02; no SIGABRT/SIGSEGV; no assert in server log.
Expected = actual. Evidence level 4 (production binary, forced failure point).

## P1b next start / data / clean stop / restart (start*.log, stop1.log, stop2.log, server-testdb*.err)
- `cubrid server start testdb` rc 0; server log has no `RECOVERY: start` marker (log_recovery.c:800 er_log_debug, emitted only when restart recovery runs) → error path's log_final left a clean shutdown mark.
- Inserted 20000 rows, `cubrid server stop testdb` rc 0 in ~1 s; no cub_server of this install remained (the remaining `cub_server testdb` PID 156910 belongs to /home/vimkim/.cub/install/sidecar-poc1, untouched).
- Restart rc 0, `select count(*)` = 20000, no `RECOVERY: start` in either log (testdb_20261202_2040.err, testdb_20261202_2042.err), no `assert` text; second stop rc 0; this install's master stopped via `cubrid service stop`.

Limits: HA disabled, so the HA-delay daemon (PE-1) did not exist; the checkpoint daemon was idle on the error path (status DOWN gate);
no in-flight checkpoint at shutdown was forced (author's injection evidence covers that; not replayed).
