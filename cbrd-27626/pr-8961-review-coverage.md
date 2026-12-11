# Coverage: review of CUBRID/cubrid#8961 and CUBRID/cubrid-testcases-private-ex#5468

Snapshot:
- Engine: `45d07efdc822c120aa92317aee76dd18e059a409`..`7eeb0302f42b0d2f43a1415b9f7482581939133e`.
- TC: `29b785d6efb1e98adac44336148a9fccb67598fb`..`67accd8f76ad7c4b6f2e9c079d78a7a150bb6e1c`.
- Report: [pr-8961-review.md](pr-8961-review.md).

Reviewers (Claude Code subagents, effort xhigh): recovery and HA (opus); concurrency (sonnet); systems, storage and performance (sonnet); TC (opus). All four reported coverage `complete`. Their evidence is source tracing at level 2–3. The coordinator ran the build, the static check, the TCs and the E1 replay at level 4–5.

| Area / invariant | Paths | Primary (model) | Second | Evidence | Result | Remaining action |
| --- | --- | --- | --- | --- | --- | --- |
| Q1: every logged change on a ② page is fsynced before a checkpoint passes it (shared question) | `disk_manager.c` `disk_set_link`, `disk_sync_if_temporary_purpose`, `disk_format`; `page_buffer.c` `pgbuf_rv_flush_page`; `log_page_buffer.c` `logpb_checkpoint`; `file_io.c` `fileio_synchronize_volume` | recovery (opus) | storage (sonnet), independent | Level 3: the only logged ② change is the link and its CLR, both fsynced under the extend lock; restart rebuilds ② contents | Both reviewers: none, except the double-fault failure path N1 | N1 optional EIO probe |
| Q2: the checkpoint extend-lock barrier is sufficient and deadlock-free (shared question) | `log_page_buffer.c:7508-7516`; `disk_lock_extend` holders | concurrency (sonnet) | recovery (opus), independent | Level 3: lock-holding sets at the barrier and lock-holder wait graph | Both reviewers: sufficient, no cycle. Latency note N2 | none |
| `pgbuf_flush_and_wait` BCB and latch protocol | `page_buffer.c:4125-4157` and its 3 callers | concurrency | storage | Level 3 | Sound | none |
| Unlocked purpose reads; purpose clear on a failed add | `disk_is_temporary_purpose_volume`, `disk_add_volume` | concurrency | recovery (volid validity), storage | Level 3 | Safe direction; N4 is a formal race note | none |
| CBRD-27625 DWB bypass and final syncs at ② creation | `file_io.c` `fileio_write_or_add_to_dwb`, `fileio_reset_volume`; `disk_format` | storage | recovery | Level 3; TC cbrd_27625 at level 4 (DWB flush delta 3) | No defect | none |
| ① dismount and unformat without fsync | `file_io.c` `fileio_unformat_and_rename`, `fileio_dismount_all` | storage | recovery | Level 3 | No defect (① is removed at restart) | none |
| Compensating-sync accounting with DWB off | `pgbuf_bcb_flush_with_wal`, `fileio_write_or_add_to_dwb` | storage | — | Level 3; TC cbrd_27626 check1 at level 4 (sync_all 4 per 17,815 writes) | No defect | none |
| Skip of ② in backup | `logpb_backup_for_volume` | recovery | storage | Level 3 (backup reads through the page cache) | No defect | none |
| `LOG_ISRESTARTED` gate in recovery, SA utilities, restore and shutdown | `pgbuf_is_temporary_purpose_volume`; `log_manager.c` `log_final`; `log_recovery.c` | recovery | storage, coordinator recheck of `log_final` | Level 3 | Shutdown and recovery still sync ② | none |
| Error paths and fix/unfix bookkeeping | `disk_format`, `disk_set_link`, `pgbuf_rv_flush_page` | storage | concurrency | Level 3 | No defect; N1 for the swallowed undo failure | none |
| CS, SA and SERVER compile variants | `file_io.c` `#if` structure | storage | coordinator | Level 4 (debug build links all libraries) | No defect | Release build not run |
| Performance | link fsync under the lock, barrier, traversal per page | storage | concurrency | Level 3; the author's measurements | N2, N3 notes | none |
| HA | log records unchanged | recovery | — | Level 2 | Not applicable | none |
| TC #5468 rulebook and oracle strength | `shell/_40_guava/cbrd_27625`, `cbrd_27626` | tc (opus) | coordinator (tc-rules-check, contained runs) | Level 4 at the head (all 5 checks OK); base NOK cited from the author and xmilex-git | No defect; T1–T6 notes | T1 must be fixed before the TC merge |
| Documented standards (indent, comments, style) | all changed files | coordinator | storage | CI code-style passed; static check | N5 notes | none |

Not covered:
- The TCs were not run on a base build.
- No release build was run locally.
- Power loss was not emulated.
- The N1, N2 and N3 probes were not run.
