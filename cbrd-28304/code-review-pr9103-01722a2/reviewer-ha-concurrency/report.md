# HA, concurrency and utility-boundary review of CUBRID/cubrid#9103

**Verdict:** no HA or concurrency blocker. I found one P2/P3 gap: the relocation is not durable, so a later replay without the flag is unsafe. The reasoning is source-only (evidence level 3), with no execution.

## 1. Identity and inputs

- **Identity verified.** `git rev-parse HEAD` returned `01722a217c5c1566ffe5d3b76c603362090a7f1d`, and merge-base with `7ee2c5f87b55…` returned `7ee2c5f87b558abecb5881f6192640bdbadf8ccc`. The tree is clean.
- **Branch and PR.** `gh-pr-info` shows branch `CBRD-28304`, PR 9103, base `develop`, head ref `CBRD-28304-restore-u-newvol`. The author is hornetmj and this is a review checkout, so I did not push, build or run anything.
- **Instruction sources read.** `AGENTS.md`, `src/AGENTS.md`, `src/transaction/AGENTS.md`, `/home/vimkim/my-cubrid/CUBRID.md` and `reviewers.md`. `AGENTS.user.md` is absent.
- **Evidence file.** The mechanical grep output is saved at `<run>/reviewer-ha-concurrency/evidence/source-facts.txt`.
- **Paths inspected:**
  - `src/executables/util_sa.c`, `util_admin.c`
  - `src/transaction/boot_sr.c`, `log_manager.c`, `log_page_buffer.c`, `log_recovery.c`, `log_recovery_redo_parallel.hpp`, `recovery.c`, `log_applier.c`
  - `src/storage/disk_manager.c`, `file_io.c`, `file_io_backup.c`, `heap_file.c`, `page_buffer.c`
  - `contrib/scripts/ha/ha_make_slavedb.sh`, `contrib/scripts/restore_to_newdb.sh`
  - `sa/CMakeLists.txt`, `cubrid/CMakeLists.txt`

## 2. A. Entry points

| Producer or path | Result | Evidence |
|---|---|---|
| `restoredb -u` (`util_sa.c:1085`) | Sets `newvolpath`. `RESTOREDB` is `SA_ONLY` (`util_admin.c:1052`). Relocation applies as intended. | 2 |
| `restoreslave -u` (`util_sa.c:4991`, `RESTORESLAVE` is `SA_ONLY`, `util_admin.c:1083`) | Same `boot_restart_from_backup`, so the same relocation applies. For HA this is the realistic beneficiary. Before the PR, redo created added volumes at the master's logged path on the slave host. | 2 |
| `ha_make_slavedb.sh:862` | Passes `$restore_option`, which is empty by default (line 36). `-u` applies only if the operator sets it. | 2 |
| `restore_to_newdb.sh:314` | Always passes `-u`, and is meant to clone onto a new path, possibly on the same host as the original. This is the highest-exposure user of both the fix and finding H-1. | 2 |
| `restoredb -l -u` (`print_backup_info`, `util_sa.c:1048`) | Only calls `fileio_list_restore`. It never reaches `logpb_restore` or `log_recovery`. | 2 |
| `boot_restart_from_backup` | Defined only under `SA_MODE` (`network_interface_cl.c:4537-4549`). Its only callers are `util_sa.c:1154` and `:5041`. No server request handler reaches `xboot_restart_from_backup`, so `logpb_restore` cannot run inside `cub_server`. | 2 |
| Multi-level restore | `log_recovery_set_volume_relocation(db_fullname)` is called on every loop iteration (`log_page_buffer.c:10080-10084`) with identical inputs. It is idempotent, so there is no issue. | 2 |
| Point-in-time (`-d`) and partial (`-p`) restore | Undo of an incomplete add-volume goes through the relocated undo. `log_recovery_notpartof_volumes` works on mounted labels and on the directory of `log_Db_fullname` (`log_recovery.c:5862-5934`), which is the B directory. Neither touches A. | 2 |
| `logpb_restore` sets the global but `log_recovery` never runs | Reachable only when `PRM_ID_FORCE_RESTART_TO_SKIP_RECOVERY` forces `init_emergency` (`log_manager.c:1532`), or on error exits. All error exits end the utility process. The one exception is `restoreslave`, which calls `db_restart` in the same process (`util_sa.c:5041` onward). See H-3. | 2 |
| CMS (cubridmanager) | The submodule checkout is empty, so I could not inspect it. The CLI option set and semantics are unchanged. | unresolved |

The relocation directory matches the backup-volume rule. `fileio_get_next_restore_file` (`file_io_backup.c:3932-3948`) uses `dirname(loc_db_fullname)` plus the base name, and `loc_db_fullname` is the same `db_fullname`. The PR text and code agree.

## 3. B. HA, replication and log consumers: not applicable

- **No consumer reads these records.** `RVDK_NEWVOL`, `RVDK_FORMAT`, `RVDK_LINK_PERM_VOLEXT` and `RVDK_CHANGE_CREATION` are referenced only in `recovery.c`, `disk_manager.c`, `log_recovery.c:593-595` (the sync-redo list) and `log_manager.c:162/183` (the skip and page-LSA macros). I grepped `log_applier.c`, `log_applier_sql_log.c`, `log_writer.c`, `flashback.c` and `replication.c` and found zero hits on `RVDK`. Apply (applylogdb) filters on `LOG_REPLICATION_*` and heap indexes (`RVHF_*`, `RVOOS_INSERT`). copylogdb moves log pages without reading rcvindex. CDC and flashback read DML and supplemental records. Evidence level 2.
- **Log format is unchanged.** The PR adds no `RVxx` index and keeps the `RV_fun[]` positions; it only swaps the undo and redo function pointers for `RVDK_LINK_PERM_VOLEXT` and `RVDK_CHANGE_CREATION` (`recovery.c:77-92`). The dump functions are untouched. The relocated names go into local `relocated_label` buffers, and the log buffer is never written, so the redo unzip buffer is not corrupted. An older or newer binary reads the same bytes. Evidence level 2.
- **No dangling references.** A grep for `disk_rv_undoredo_link`, `disk_rv_undoredo_set_creation_time` and `disk_rv_` under `win/`, `unit_tests/` and `contrib/` finds nothing stale.
- **Role verdict.** HA is not affected by the change. Only `restoreslave -u` and `ha_make_slavedb.sh` consume the behavior, and they benefit.

## 4. C. Concurrency

| Question | Answer | Evidence |
|---|---|---|
| Is redo parallel for restoredb? | No. `restoredb` and `restoreslave` run `libcubridsa` (`SA_ONLY`). Parallel redo is compiled only under `SERVER_MODE`: `log_recovery_redo_parallel.cpp` is in `cubrid/CMakeLists.txt:489` but not in `sa/CMakeLists.txt`. In SA, `redo_parallel` and `reusable_jobs_stack` are empty stubs (`log_recovery_redo_parallel.hpp:351-356`), and `log_rv_redo_record_sync_or_dispatch_async` runs `log_rv_redo_record_sync` unconditionally (`:415-417`). | 2-3 |
| Are the new globals read from worker threads? | Never with the flag set. In `SERVER_MODE`, workers could run the page-bound `disk_rv_redo_link` and `disk_rv_redo_set_creation_time` (they are not in `log_rv_need_sync_redo`, `log_recovery.c:583-607`) and would read `log_Rcv_is_volume_relocation`. But only `logpb_restore` writes `true`, and it is unreachable from `cub_server`. So the value is constant `false` there. `RVDK_NEWVOL` is a DBEXTERN record and `RVDK_FORMAT` is on the sync list, so both run on the main thread. | 2-3 |
| Published before workers start, cleared after they join? | In SA there are no workers. In the server, the only store is the `scope_exit` store of `false`, after `wait_for_termination_and_stop_execution` on the normal path (`log_recovery.c:4594-4603`). The error paths call `logpb_fatal_error(..., true, ...)`, which calls `exit` (`log_page_buffer.c:12253-12260`), so `scope_exit` never races live workers. It is the same pattern as the existing `log_Rcv_is_media_crash` and `log_Rcv_backup_num_levels`. | 2-3 |
| Is undo multithreaded? | No. `log_recovery_undo` runs on the recovery thread. | 2 |
| Can the `disk_rv_*` functions run concurrently at runtime while a restore sets the global? | No. `logpb_restore` mounts and locks the active log (`log_page_buffer.c:9905-9913`; failure returns `ER_FAILED`). The restore process is SA only. At runtime in `cub_server`, rollback of an add-volume (case 1 in `disk_rv_undo_format`) calls the relocator with the flag `false`, which returns `logged_label` unchanged, so behavior equals the old `disk_unformat(rcv->data)`. | 2-3 |
| Does the SA process have other threads that run rv functions? | No. Flush daemons and `parallel_recovery_redo` are `SERVER_MODE` only. | 2 |

## 5. Q1: later or interrupted replay creating, overwriting or deleting a file at the old path A

I treat it as five separate cases.

- **(a) Crash during restoredb's own redo or undo.** A later server restart is refused.
  - `logpb_mark_restore_incomplete` marks the active log before the first volume file is written (`log_page_buffer.c:10195`) and again at the start of media recovery (`log_manager.c:1538-1541`).
  - Restart refuses with `ER_LOG_RESTORE_INCOMPLETE` while the mark is set (`log_manager.c:1519-1527`), unless `FORCE_RESTART_TO_SKIP_RECOVERY` is on.
  - A `logpb_fatal_error` in redo, for example the new `fileio_format` or `ER_BO_VOLUME_EXISTS` returns, exits the process with the mark still set.
  - Recovery can proceed only by re-running restoredb. Rerun with `-u` is the same path again, so A is untouched. Rerun without `-u` restores backup volumes to the backup-recorded paths (`file_io_backup.c:3949-3950`), so it writes A. That is by design, not a PR defect.
- **(b) CLRs written by restoredb's undo.**
  - The `RVDK_FORMAT` undo logs only `RVLOG_OUTSIDE_LOGICAL_REDO_NOOP` (`disk_manager.c:1411`), so there is no path in it.
  - The `LINK` CLR carries the undo data: the previous next-volume name, normally empty. Empty labels are returned unchanged.
  - Redoing a `LINK` or `CHANGE_CREATION` CLR is gated by page LSA, so it is skipped after the restore flushed the pages.
  - Safe. Evidence level 2.
- **(c) A later replay of `RVDK_NEWVOL` without the flag.** This is the only unsafe case, and it is finding H-1.
- **(d) Re-running restoredb without `-u`.** Covered in (a). It writes A by design.
- **(e) `_vinf` and the header chain pointing to A.**
  - Before recovery, `-u` forces a chain walk and `_vinf` is recreated from the headers (`boot_sr.c:1072`, `:1108`).
  - Redo of `LINK` and `FORMAT` writes relocated names into the header (`disk_manager.c:1439`, `:1701-1735`).
  - `NEWVOL` redo never updates `_vinf`, so it is stale after restoredb. The next boot sees the count mismatch against `boot_Db_parm->nvols` and recreates `_vinf` from the relocated chain (`boot_sr.c:1121-1131`).
  - No path leaves A in the chain.
  - Residual case: a volume whose header page was backed up already linked to a volume absent from the backup. Backup enumerates volumes dynamically (`log_page_buffer.c:8797-8806`), so this is practically impossible. Not a PR defect.

**Why a normal restart does not hit (c).**
- At the end of `log_recovery`, `logpb_checkpoint` moves `chkpt_lsa` past the new-volume records (`log_recovery.c:1023`).
- The clean shutdown that follows sets `chkpt_lsa = append_lsa` and `is_shutdown = true` (`log_manager.c:2025-2031`). A later crash recovery then starts after the NEWVOL record.

## 6. Candidate findings

### H-1: relocation is not durable; an unflagged later replay of RVDK_NEWVOL destroys the file at A (propose P2, may be P3 if the kill window is out of scope)

- **Location.**
  - Redo lookup: `disk_manager.c:1257-1296`.
  - Flag and header state: `log_recovery.c:1023-1044`.
  - Deferral source: `heap_file.c:23050-23085`.
  - Boot order: `boot_sr.c:2417` (mount chain), `:2484` (`log_initialize`), `:2510` (`log_run_deferred_restart_checkpoint`).
  - Destructive primitives: `file_io.c:1994-2008` (`fileio_format` unlinks an existing file at the label), `file_io.c:5596-5601` (`fileio_cache` overwrites the slot for the volid with no check).
- **Failure.** Once restore finishes, the log still names A, the volumes live at B, and the relocation flag is gone. Any later replay of the `RVDK_NEWVOL` record without the flag, in a non-media crash recovery that starts before that record, formats the volume at A. The redo checks `fileio_find_volume_descriptor_with_label(A/x001)`. The mounted volume carries label B, so the lookup misses. `fileio_format` then deletes the existing file at A, which may be the original database's live volume, and recreates it. `fileio_cache` rebinds the volid slot from B to A. Before the PR, the ordinary case worked because logged path equaled mounted path, so the label hit and the redo was skipped.
- **Feasible sequence** (source argument, evidence level 3, not executed):
  1. A `restoredb -u` run on a log whose active header has `is_shutdown == false` (a log from a running or crashed server, the normal media-recovery input). A is still present, which is the `restore_to_newdb.sh` clone case.
  2. `log_recovery` finishes redo and undo. The end-of-recovery checkpoint is deferred: `heap_bestspace_checkpoint` returns `ER_FAILED` during restart recovery while bestspace groups are pending (`heap_file.c:23050-23085`). Heap redo can produce such groups.
  3. `log_recovery` clears `is_restore_incomplete` regardless (`:1042`) and flushes a header with the old backup `chkpt_lsa` (`:1044`). That `chkpt_lsa` precedes the NEWVOL record. The header keeps its restored `is_shutdown` value.
  4. The restoredb process is killed abruptly between that point and `log_final`, which is seconds of boot (the deferred checkpoint at `boot_sr.c:2510` is not guaranteed to finish before the kill). A clean error exit runs `log_final`, which moves `chkpt_lsa = append_lsa` (`log_manager.c:2025-2031`), so only an abrupt kill, power loss or OOM counts.
  5. The next normal start has `is_restore_incomplete == 0` and `is_shutdown == false`, so it runs crash recovery from the old `chkpt_lsa` with the relocation flag off. Before `log_initialize`, `boot_find_rest_volumes` has already mounted B/x001 as volid 1, through the relocated header chain.
  6. The NEWVOL redo then runs `fileio_format(A/x001, volid 1)` as described above.
- **Attribution.** Not a regression: before the PR the same replay also wrote A. It is a gap in the fix's completeness: the relocation lives in a process-local flag, while the durable log keeps the old path.
- **Impact.** Data loss in another database's volume file (the clone-on-same-host case), plus a corrupted volume table in the restored database. It needs the double fault above.
- **Fix directions.**
  - Make `disk_rv_redo_dboutside_newvol` idempotent by volid: skip the format when `fileio_get_volume_descriptor(vhdr->volid) != NULL_VOLDES`, regardless of the label. This also protects every unflagged replay.
  - Or keep `is_restore_incomplete` set until the deferred checkpoint completes, or force `chkpt_lsa = append_lsa` at the end of media recovery, as `log_final` does.
- **Probe.** The command line and observations are in section 9.
- **Evidence level 3.** I did not verify how often the deferral triggers for a typical restore workload, or whether the END_CHKPT redo bound can be lowered by `pgbuf_discard_redo_bound_apply` (`page_buffer.c:3863`). That second path would widen the window even after a completed checkpoint. Its code comment says the lowering "cannot happen" for intervals before the last redo point, so I treat it as unresolved, not as a finding.

### H-2: ordinary crash recovery changes behavior outside `-u` (P3, note for the recovery reviewer)

- `disk_rv_redo_dboutside_newvol` now returns the `fileio_format` error (`disk_manager.c:1286-1291`), where it used to be ignored. The same applies to the other redo functions: `disk_rv_redo_link` and `disk_rv_redo_set_creation_time` now return `disk_vhdr_set_*` errors that were previously dropped.
- Any redo error ends in `logpb_fatal_error(log_exit=true)` (`log_recovery.c`, `log_rv_redo_record`), so the process exits. This applies to ordinary server and HA replica crash recovery, not only restoredb.
- Plausible trigger: a full partition during NEWVOL redo now fails restart immediately. The old code continued and failed or asserted later.
- Source argument: `disk_vhdr_set_*` should not fail without relocation, because the sizes were checked before logging (`disk_set_link`'s "check before logging" at `disk_manager.c:1042-1048`). That is an argument, not a proof.
- Evidence level 2.

### H-3: flag lifetime hardening (P3)

- The globals are set in `logpb_restore` but cleared only by `log_recovery`'s `scope_exit` (`log_recovery.c:797-802`).
- If recovery is skipped (`FORCE_RESTART_TO_SKIP_RECOVERY`), a stale flag stays set for the rest of the process. In `restoreslave` the process then calls `db_restart`, which could run an unrelated recovery with the flag still on.
- Very unlikely. Suggest also clearing in the boot error path or in `logpb_restore`'s exit, or passing the relocation from `r_args` into `log_initialize_internal` right before `log_recovery`.
- Evidence level 2.

## 7. Safety facts and cleared risks

- **Single-thread safety.** Redo and undo are single-threaded in SA, so the plain global bool and char array are race-free (level 3). Server workers read an invariant `false` (level 2-3).
- **Idempotent per level.** Calling set-relocation per backup level yields the same state (level 2).
- **No runtime effect.** In SERVER_MODE rollback the flag is `false` and the relocator returns its input pointer, identical to the old `disk_unformat(rcv->data)` (level 2).
- **er_clear reachability.** The new `er_clear()` calls in the undo variants (`disk_manager.c:1642-1647`, `:1722-1727`) run only if relocation returns NULL (needs the flag, so SA only) or if `disk_vhdr_set_*` fails on undo. Undo restores shorter or equal names, so that failure is not feasible. I judged this not reachable at runtime, but I did not prove it by execution (level 2).
- **Stack use.** The 4 KiB `PATH_MAX` locals now sit in `disk_rv_link`, which server redo workers can execute. I did not look up the worker stack size. It is negligible next to typical sizes.
- **Not touched by the PR.** `log_recovery_notpartof_volumes` and `log_unformat_ahead_volumes` use B or mounted labels only. The `fileio_create` truncation hazard applies to unflagged replays only (H-1).
- **Link-only builds.** `log_recovery.c` and `disk_manager.c` are in `cubrid` and `sa` only, not `cs`. `unit_tests/log_recovery` links `cubridsa`, so the new `log_recovery_relocate_volume_label` is unit-testable. The PR adds no unit test for it (coverage gap, not a defect).

## 8. Unresolved questions

1. Whether the CMS submodule (empty here) invokes `restoredb -u` or `restoreslave -u`, which changes the user base but not the code analysis.
2. Whether the deferred end-of-recovery checkpoint is common for ordinary restore workloads. This decides the real size of the H-1 window and needs the runtime probe.
3. Whether the END_CHKPT redo bound can be lowered at the end of media recovery, which would widen H-1 beyond the deferral case.

## 9. Probe steps for the coordinator (not run)

**Environment.** Set `CUBRID` and `CUBRID_DATABASES` to scratch paths first, per `AGENTS.md` hazards. Use a debug or release build; none was built here.

**H-1.**
1. `cubrid createdb` the database at directory A. Run `cubrid backupdb -C -l 0 -D $BK db`.
2. Start the server. In CS mode run `addvoldb` and insert rows (heap redo, for the bestspace deferral). Then `kill -9` the `cub_server` process so the log header keeps `is_shutdown == false`.
3. Copy the backup, the active log, the archives and `_lginf` into B. Point `databases.txt` at B. Leave A intact.
4. Record `stat -c '%i %s %Z %n'` and `sha256sum` of `A/db_x001` and `B/db_x001`.
5. Run:
   `gdb -batch -ex 'set breakpoint pending on' -ex 'break log_run_deferred_restart_checkpoint' -ex 'run' -ex 'print log_Restart_chkpt_deferred' -ex 'kill' --args $CUBRID/bin/cub_admin restoredb -B $BK -u db`
   If `log_Restart_chkpt_deferred` is 0 at the break, record it. That workload has no window, so try one with more heap changes.
6. Confirm the log-header state with `cubrid diagdb -d 8 db`: `is_restore_incomplete` false, `is_shutdown` false, `chkpt_lsa` older than the NEWVOL record.
7. Start the server on B. Repeat the stat and sha256 of A and B, and read the error log.
8. Expected from the source argument: `A/db_x001` has a new inode or content, or the log shows a redo error. If A is unchanged and B is mounted normally, H-1 is refuted for that workload.
9. Control: repeat with `restoredb` without `-u` on a non-relocated copy to confirm the baseline is clean.

**Unit-testable check.** A Catch2 test against `cubridsa` for `log_recovery_relocate_volume_label` with the flag on and off, root-directory case, and a path longer than `PATH_MAX`.

## 10. Coverage and budget

- **Coverage:** complete for the assigned scope (A, B, C and Q1), partial on execution. Nothing was run, so every conclusion is level 2-3 source evidence; no level 4-5 results.
- **Budget:** about 35 minutes of the bounded target was used; no overrun.