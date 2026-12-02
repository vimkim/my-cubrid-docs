# Coverage — CUBRID/cubrid#8850 @ 647a0db69ea0 (base/merge-base 26c69b7c6962)

| Path / invariant | Primary | Secondary | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| network_sr.c `net_server_active_workers`: close waits on `has_working_task()` except during shutdown | concurrency (opus) | systems-cdc (sonnet) | L3 source path (F1–F5, F8; SQ1 both) | No defect. Closes the reuse window. Liveness only depends on tasks ending. | none |
| server_support.c `css_server_task::execute` reorder (CLOSING check + request before decrement; no m_conn access after) | concurrency | systems-cdc | L3 (Q-B, Q-C, SQ1 point 3) | No defect. No lost wake-up (each CLOSING setter retries or is the same thread). P3 C-2/S-5: every task ending while CLOSING posts a SHUTDOWN_CLIENT (extra retry chains end when ctx removed). | optional |
| connection_support.cpp `end_working_task` assert | concurrency | systems-cdc | L3 (Q-D, §4.6) | Unreachable on correct pairing; diagnostic only; compiled out in release | none |
| log_manager.c `cdc_make_loginfo` early return on `conn_entry->status != CONN_OPEN` | systems-cdc | concurrency (CDC waits) | L2–3 caller trace (only caller scdc_get_loginfo_metadata; no state mutated, no lock held) | No defect. P3 S-1 comment wording ("no reply can reach the client" — CLOSING still sends; coordinator re-checked server_support.c:791). P3 S-2 client sees FAILED_EXTRACT for -4. | optional |
| CDC residual waits now pinning the connection (cdc_pause_producer, consumed_queue spin, LOG_CS) | systems-cdc | concurrency | L2 (C-3/S-3) | Unverified risk (pre-existing hang mechanism; PR turns it into a held conn slot). Partly acknowledged in PR Remarks. | optional gdb check |
| CDC takeover close does not set CLOSING (old task waits for extraction_timeout) | concurrency | systems-cdc | L2 (C-1/S-4) | Pre-existing, acknowledged in PR Remarks | none for this PR |
| SA/CS compile variants, GNU indent, C++ markers | systems-cdc | — | L2 + CI | SERVER_MODE guarded; inside INDENT-OFF region for C++ file part; CI debug/release build + code-style + cppcheck pass at head (commit statuses) | none |

## Shared challenge question SQ1
"Feasible schedule where (a) a conn entry is freed/reused while a css_server_task can still touch it, or (b) a close with a running/queued task never completes?"
- opus (concurrency): (a) not feasible outside shutdown; freeable-but-not-reusable during shutdown, pre-existing. (b) only if the task itself never ends (slock_dump stalled peer — pre-existing; cdc_pause_producer race C-3; takeover C-1).
- sonnet (systems-cdc): same conclusion, independently derived (same-thread push/close, seq_cst count, reuse only via connector after free).
- Agreement on root facts; both are source-level (L3). No execution.

## Not applicable
- Recovery: no WAL/log record/undo-redo change; `cdc_make_loginfo` only reads log.
- Storage I/O: no page/disk path touched.
- HA: no replication protocol change; `ha_close_all_connections` only requests the retrying close (concurrency Q-A). Not examined in depth (noted gap).

## Checks not run
- Local build / compile: not run (review worktree has no build dir). CI `gha-ci: build (debug|release)` commit statuses pass at head.
- cubrid-static-check: exit 2, no compile_commands.json (static-check output: "no compile_commands.json", exit 2). CI cppcheck/code-style pass.
- Runtime repro / TC run: not run locally. PR author evidence: base core 3/4 vs head 0/3; TC base NOK / head OK 2/2.
