# CUBRID/cubrid#9103 third delta review (CBRD-28304)

Goal: re-review what changed after vimkim's APPROVE at `1ac2341bd8`, on the author's re-request.

**Result:** no confirmed defect introduced by this PR. The new code closes the crash window that the first review recorded as U-1. A debug run shows that the window was real and that the fix refuses the start and leaves the original volume untouched. Two older debug aborts turned up near the changed code. Both also happen on a build without this PR.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/9103 (author hornetmj) |
| Base = merge base | `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7` (develop) |
| Head | `7dfcf87ce8c8e268c058cdb5dba8b5000e66d2f0` |
| Previously approved head | `1ac2341bd8627584d5e5654950a7d5c80af96238`, merge base `89c0e7a6e231a33a5b7469ef7a01f58ef52d5ead` |
| PR patch | 5 files, +254/-13, sha256 `bd7fcdc6e54201f50294d5b2d1d3ad13fb9a3db8b3720f0b90e253dff0db461e` |
| Date | 2026-12-30 |

The delta has two parts that change behaviour:

- `a95cc939b8` (comment fixed in `9aed27914d`): keeps the restore mark until the redo point moves, and grows a volume whose id and name are reused.
- `cc0e0e457b`: resolves the conflict with develop #8995 (CBRD-25244).

The other four develop merges have no conflict resolution (`--remerge-diff` is empty). `d740fd7a38` restores a submodule pointer. The PR has no submodule change against the base.

The approval applies to the whole PR at the new head. The [first review](code-review-pr9103-01722a2/report.md), the [first delta review](code-review-pr9103-ae1bbd0/report.md) and the [second delta review](pr-9103-delta-review-2.md) cover the parts that did not change.

## Verdict

- **Verdict:** `no-confirmed-findings`. Blocking count 0 (P0 0, P1 0, P2 0, P3 0).
- **Follow-up review required:** no. No material risk from this PR is open.

## What the delta relies on

| # | Safety fact | Evidence |
|---|---|---|
| F1 | A crash between the end of media recovery and the deferred checkpoint of `restoredb -u` no longer leads to a redo at the old path. The mark stays, so the next start stops with `ER_LOG_RESTORE_INCOMPLETE` (-1423). Running `restoredb -u` again works. | Executed: D1 fixed |
| F2 | The window was real. With the mark cleared as the earlier code did, the next start succeeds and rewrites A's `x001`. | Executed: D1 counterfactual |
| F3 | The mark does not outlive a successful restore. It is cleared by the deferred checkpoint. If that checkpoint fails, `log_final ()` clears it. | Executed: D1 completed, D1 chkpt-fails |
| F4 | Only a `-u` media restore can set `log_Restore_mark_until_chkpt`. A restore without `-u` clears the mark at the end of recovery, as before. | Executed: D1 no-u. Source: `log_manager.c:1585`, `:1630`; `log_recovery.c:1041` |
| F5 | After a successful checkpoint or a clean `log_final ()`, a restart does not reach the relocated volume records again. Restore is single-threaded, so the checkpoint leaves no older dirty page, and each volume addition commits its own system operation. | Source argument, coordinator and reviewer |
| F6 | An undone volume followed by a larger one with the same id and name gets the size it needs. The base leaves a 64 MB file under a 128 MB header. | Executed: D2 up on the head and on the comparison build |
| F7 | `redo_created_volid` needs only one slot. A volume id is reused only when its last addition was undone, so no later volume id can exist in between. `RVDK_NEWVOL` is redone serially. | Source: `log_recovery.c:570-600` |
| F8 | `fileio_expand_to ()` is safe here. `RVDK_EXPAND_VOLUME` redo already calls it in the same context. The checks for temporary purposes that CBRD-27626 (#8961) added are off until the restart ends. | Source: `disk_manager.c:2010`, develop diff |
| F9 | The conflict resolution keeps the #8995 rule: set the name first, and change nothing if it does not fit. Undo and redo both relocate. For a link, the old next name is empty, so the changed undo policy cannot apply. | Source: `disk_manager.c:1793-1945` |

## Runtime checks

Head debug build (`debug_gcc`, 11.5.0.3769-7dfcf87), stand-alone mode. The crashed source is an `addvoldb` session killed in `log_final ()` with its log and header on disk, so `is_shutdown` is 0 and the header checkpoint precedes `RVDK_NEWVOL`. The first review could not build this state, because its probes did not write the log header. Scripts: [lib.sh](pr-9103-delta-review-3/probe/lib.sh), [d1](pr-9103-delta-review-3/probe/d1_window.sh), [d2](pr-9103-delta-review-3/probe/d2_readd.sh), [d3](pr-9103-delta-review-3/probe/d3_partial.sh), [d4](pr-9103-delta-review-3/probe/d4_temp_purpose.sh).

| Case | Result |
|---|---|
| D1 fixed: kill `restoredb -u` at the deferred checkpoint, then start | `deferred=1`, `is_shutdown=0`, mark 1. The start is refused with -1423. A `x001` keeps inode, mtime and md5. A second `restoredb -u` returns 0, 31000 rows, checkdb 0, `x001` in B. |
| D1 counterfactual: same kill, mark cleared in gdb | The start succeeds with 31000 rows. A `x001` mtime and md5 change. |
| D1 completed `restoredb -u` | rc 0, then a normal start, 31000 rows |
| D1 deferred checkpoint forced to fail | `log_final ()` clears the mark; normal start, 31000 rows |
| D1 without `-u`, same kill | Mark 0 at the end of recovery; the start recovers, 31000 rows |
| D2 up: 20M add undone, then 128M add | `EXPAND ... to 8192 pages`, file 128 MB, 401000 rows, checkdb 0, A unchanged |
| D2 down: 128M add undone, then 20M add | Aborts in debug, see PE-2. With the debug-only header check skipped: rc 0, 101000 rows, checkdb 0, A unchanged |
| D3 `-u -d <time>` | rc 0, checkdb 0, `x001` in B, 31000 rows, A unchanged |
| D3 `-u -d backuptime` | rc 0, 1000 rows, A unchanged |
| D3 `-u -p` without the logs | rc 0, 1000 rows, A unchanged |

The PR description says that `-u` with `-p` was not run. D3 covers it for a full backup. Incremental backup levels were not run.

Some starts on this host failed because the PL server's JVM did not start (-901). The host load average was above 180. The same databases opened with the right row counts on a retry, so these failures are not counted as results.

## Older defects near this change

Neither comes from this PR. The comparison build is a debug build of develop `6626f31b3b`. Its `disk_manager.c`, `log_recovery.c`, `log_manager.c`, `boot_sr.c` and `file_io.c` are the same as in the base. It was run without `-u`.

### PE-1: media recovery of an added volume with temporary purpose aborts in debug

- **Trigger:** `backupdb`, then `addvoldb -p temp --db-volume-size=64M`, then `restoredb`, with or without `-u`.
- **Actual:** `xdisk_get_purpose: Assertion 'false'`, called from `disk_stab_cache_load_all_volumes ()` after recovery. The volume is mounted, but `disk_Cache->nvols_perm` is still 1, because no `RVDK_FORMAT` redo ran for it.
- **Attribution:** same assertion on the comparison build without `-u`.
- **Impact on this PR:** `restoredb -u` does not reach its goal for such a volume. A in the original directory was not touched. A release build was not tested.
- **Tracking:** no matching CBRD issue was found with `cubrid-jira-dup`. It needs its own issue.

### PE-2: a larger undone volume followed by a smaller one aborts in debug

- **Trigger:** D2 down.
- **Actual:** `disk_verify_volume_header: Assertion ... nsect_free <= vhdr->nsect_total`. The disk cache keeps the free sector count of the undone volume.
- **Attribution:** same assertion on the comparison build without `-u`. `a95cc939b8` handles only the opposite order, where the second volume is larger.
- **Tracking:** already reported in a comment of [CBRD-29493](https://jira.cubrid.org/browse/CBRD-29493).

## Earlier notes

| Note | State |
|---|---|
| U-1, relocation not durable in a crash window | **Resolved** by `a95cc939b8`; confirmed by D1 |
| U-2, undo could remove another volume with the same file name | Resolved earlier by `614ad77648` |
| N-1, a failed `fileio_format ()` now stops every recovery | Stated in the PR description |
| N-2, relocation flag stays set when recovery is skipped | Unchanged; optional |
| N-4, no unit test for `log_recovery_relocate_volume_label ()` | Unchanged; optional |

The delta has one accepted cost: when `-u` restores to the unchanged location, a crash in the window is now refused, although a restart would have worked. Running `restoredb` again fixes it.

## CI

Run [52190300950](https://github.com/CUBRID/cubrid/actions/runs/52190300950) at this head: builds, `test_medium`, `test_sql` and `test_sql_by_cci` pass. `test_shell` fails with one testcase, `_06_partition_extend`. `cubrid-tc-health` classes it as flaky (it failed in 166 PRs in 14 days) and lists no failure that is likely to be new. The new TC `cbrd_28304` is not among the failures.

## Coverage and limits

| Path | Owner | Result |
|---|---|---|
| `log_manager.c`, `log_recovery.c` (mark lifetime) | Coordinator and recovery reviewer, independently | Complete, executed |
| `disk_manager.c` (`RVDK_NEWVOL` growth, link and creation redo) | Coordinator and recovery reviewer, independently | Complete; growth executed, link and creation conflict paths by source |
| `log_page_buffer.c`, `log_recovery.h` | Coordinator | Unchanged since the last approval |
| Develop changes between the two bases | Coordinator and reviewer | Diffs of the boot, log, recovery, disk and backup files. Not every commit was read. |
| HA | Coordinator | Not affected: no log format change, and the new state is set only by a restore |

- **Reviewer:** one independent recovery reviewer (opus, source only): [report](pr-9103-delta-review-3/reviewer-recovery.md). Its candidate R1 became PE-1. The run showed a different assertion from the one it predicted.
- **Static check:** `cubrid-static-check` found nothing new from clang-tidy or the clone check. cppcheck timed out on the base side of `log_manager.c`, so that file was not compared. `disk_rv_redo_dboutside_newvol ()` grew from complexity 2 to 10.
- **Not run:** a release build, `restoreslave -u`, incremental backup levels, and a name that does not fit the header.
- **Comparison build limits:** its `csql` could not start because of a socket path that was too long. Its results rely on the `restoredb` exit, the assertion and the file size, not on row counts.
- **Budget:** bounded, with no hard cap. One reviewer, about 354k tokens as reported by the harness. Coordinator usage is not known.
