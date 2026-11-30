# Coverage — CUBRID/cubrid#8761 delta re-review (`6f5ac7a9f9..9bee33929d`)

Changed path: `src/transaction/log_applier.c` (only path). Report: [pr8761-delta-review.md](pr8761-delta-review.md).

| Hunk group / invariant | Primary owner | Second owner | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| Pool accounting `num_assigned`, `LA_RECDES_EXTRA` assign/free, `la_return_recdes_to_pool`, `la_release_recdes_pool` (`2394-2660`) | Systems (opus) | HA (sonnet) via Q1 | both source traces; Probe 1 + Valgrind at head | safe (S1–S3) | none |
| Release points in `la_flush_repl_items` (`5893-5898`, `6006-6009`) and shutdown/init ordering | HA (sonnet) | Systems (opus) via Q1 | source traces, both "no" on Q1 | safe | none |
| `db_find_class()` error-code change (update/oos_insert/insert) | Systems | HA | base vs head source; attribution probe `mode=1` | fixes inverted base check (S8) | none |
| Failed-item recdes return in `end:` blocks | Systems | HA | source; Probe 1 | safe; closes second base wrap (S7) | none |
| `LA_IS_RESTART_ERROR` OOM restart (`182-185`, `7287-7298`, `7715`, `10067`) | HA | coordinator | source trace to `util_cs.c`, `boot_cl.c`, `master_heartbeat.c` | no LSA advance (S4); fail-stop scope note N1 | live OOM not run |
| Remaining `LA_IS_FLUSH_ERROR` sites (`9861`, `10110`, `10136`) | HA | — | source trace | no data loss (S5); U1 dismissed | none |
| Retry state `need_oos_rebuild` / `pending_oos_flush` (F-01, F-02) | coordinator | Systems, HA | probe replay at head; base-vs-head attribution probe | pre-existing, reproduced at base | separate issue recommended |
| Compatibility: ws_repl protocol, `locator_repl_mflush`, `xlocator_repl_force` | HA | — | source | unchanged (S6) | none |
| Concurrency | HA (folded) | — | thread inventory | N/A: single apply thread | none |
| Release `-Werror` build of changed TU | coordinator | — | single-TU compile `EXIT=0` | clean | full release build not run |

**Shared question Q1:** can a `RECDES` still referenced by an unflushed repl object be reassigned or freed? Systems (opus) said no, level 3. HA (sonnet) said no, level 3. Their investigations were independent, and Probe 1 under Valgrind supports the answer at level 4.

**Not applicable:** storage I/O, WAL, and recovery records (no server-side or log-format change). Recovery was limited to applylogdb's restart and replay boundary, which the HA role covered.

**Coverage gaps:** no live two-node HA run, no real OOM restart, `commit_on_shutdown=yes` not tested.
