# Coverage — CUBRID/cubrid#8847 (head d360869c573f1b5f3d5bdcff511749d20fa62054, merge base 26c69b7c6962fc56f69a7273a6b2fb225e1a030e)

| Path / invariant | Primary | Also | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| boot_sr.c `xboot_shutdown_server` reorder: waker stopped before wakee | shutdown-concurrency (opus) | recovery-checkpoint (sonnet) | wake graph + Q1, level 3; P1b runtime stop/restart, level 4 | holds | none |
| boot_sr.c `boot_restart_server` error path: NULL/live daemons, moved PQ destroy, order before `BO_DISABLE_FLUSH_DAEMONS` | recovery-checkpoint | shutdown-concurrency, coordinator | level 3; P1a gdb fault injection, level 4 | holds; PE-1 pre-existing (HA-delay daemon) | PE-1 optional fix; no HA run |
| log_manager.c `log_checkpoint_daemon_destroy`, `log_is_checkpoint_daemon_available` | systems-ha (sonnet) | shutdown-concurrency | destroy semantics, level 3; P1a | holds | none |
| log_manager.c `log_daemons_destroy` reorder (remove-archive last) | recovery-checkpoint | systems-ha (HA archives), shutdown-concurrency | waker list, level 3 | holds; closes a pre-existing window | none |
| log_manager.h declarations | systems-ha | coordinator | variant table, level 2; debug build, level 4 | holds | release/SA build covered only by PR CI |
| page_buffer.c assert in `pgbuf_daemons_destroy` | systems-ha | recovery-checkpoint | callers + NDEBUG semantics, level 3; assert held in P1a | holds | none |
| Durability of clean shutdown (`log_final`, header mark) | recovery-checkpoint | coordinator | level 3; P1b no restart recovery | holds | none |
| In-flight checkpoint at shutdown (the bug scenario) | shutdown-concurrency | recovery-checkpoint | level 3 source; author's injection repro, level 5, not replayed | holds | optional replay of t28341-inject.patch |
| HA (HA-delay daemon, archive consumers, final checkpoint) | systems-ha | — | producer/consumer trace, level 2-3 | not affected | none |
| Standards (GNU indent, naming, comments) | systems-ha + coordinator | — | indent 0-line diff (level 4) | ok; nits N-1, N-2 | none |

## Shared challenge
Q1 went to shutdown-concurrency (opus) and recovery-checkpoint (sonnet), who answered independently. Both say no surviving waker on the normal path. On the error path, the concurrency reviewer named the HA-delay daemon (PE-1, pre-existing), and the systems-ha reviewer found it independently too.

## Not applicable or not covered
- Storage I/O / performance as a separate role: not applicable. The change only reorders destroys at shutdown, with no runtime-path code. Shutdown wall-clock time base vs head was not measured.
- atexit shutdown path: out of scope per the PR.
- Deadlock-detect / session-control transitive closure: checked by grep only.
