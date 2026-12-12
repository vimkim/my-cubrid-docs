# Recovery reviewer report: CUBRID/cubrid#9103 (CBRD-28304)

**Bottom line:** After a successful `restoredb -u`, nothing replays the volume-creation records at the old path A. One gap remains. If restoredb dies abnormally after its media recovery has cleared the "restore incomplete" mark but before the next checkpoint, the next normal start replays `RVDK_NEWVOL` with relocation off. That replay deletes and recreates `A/<db>_x001` and switches the mapping for that volume id from B to A (R-1, proposed P2). It is shown by source reading only (evidence level 3); no probe was run. The only other candidate is a stricter error behaviour on ordinary restart (R-2, P3).

## Pinned identity
- Worktree `/home/vimkim/gh/cb/CBRD-28304`. `git rev-parse HEAD` = `01722a217c5c1566ffe5d3b76c603362090a7f1d`, which matches head.
- merge-base = `7ee2c5f87b558abecb5881f6192640bdbadf8ccc`, which matches base.
- Tree clean. Branch cubrid-role = `review`.
- Patch sha256 = `027711076f858fb040ace03e55b080ed8a7621c1675bdaf6ca067382543f630f` (matches).
- `gh-pr-info`: PR #9103 OPEN, head `CBRD-28304-restore-u-newvol`, base `develop`.

## Assigned and inspected paths
- **Assigned:** `src/transaction/log_recovery.c`, `log_recovery.h`, `recovery.c`, the disk RV functions in `src/storage/disk_manager.c`, and the `logpb_restore` hunk in `log_page_buffer.c`.
- **Also read to settle the questions:**
  - `log_recovery_redo.hpp` (redo dispatch, compensate uses undofun)
  - `log_manager.c` (`log_initialize` recovery decision, `log_final`, `log_rv_copy_char`)
  - `log_page_buffer.c` (`logpb_checkpoint`)
  - `boot_sr.c` (restart order, volume mounting with `newvolpath`)
  - `file_io.c` (`fileio_format`, `fileio_create`, `fileio_cache`, descriptor lookup)
  - `file_io_backup.c` (restore naming and `disk_set_creation`/`disk_set_link` for backup volumes)
  - `heap_file.c` (deferral of the end-of-recovery checkpoint)
  - `page_buffer.c` (checkpoint flush)
  - `util_sa.c` (restoredb flow)
- **Evidence file:** `<run>/reviewer-recovery/evidence/r1-source-path.txt` (source excerpts for R-1, written successfully).

## Invariants checked

**1. Lifetime of the relocation state — holds (level 3)**
- It is set in `logpb_restore` once per backup level, always to the same value (`log_page_buffer.c:10080-10084`).
- It is cleared in the `log_recovery` `scope_exit` (`log_recovery.c:796-803`).
- Restore runs only in SA mode (`network_interface_cl.c:4532`).
- If `logpb_restore` fails, `boot_restart_server` takes `goto error` (`boot_sr.c:2322-2326`) and restoredb exits with failure (`util_sa.c:1154-1160`). Between `logpb_restore` and `log_initialize` (`boot_sr.c:2484`) no redo or undo function runs, so a flag left set cannot leak into another recovery.
- Ordinary runtime rollback of addvol (sysop abort, `disk_manager.c:2478-2539`) sees the flag off and uses the logged label, as before.
- A point-in-time or partial restore (`-d` / `-p`):
  - `log_recovery_notpartof_volumes` builds names from `log_Db_fullname`, i.e. B (`log_recovery.c:5893-5935`).
  - `log_recovery_resetlog` sets `chkpt_lsa = append_lsa` (`log_recovery.c:6000-6001`), so later restarts do not replay the restored range.

**2. Replay safety of NEWVOL redo — holds (level 3)**
- **Relocated label already mounted for the same volume id** (fuzzy backup, where addvol ran during the backup): the label lookup succeeds and the descriptor matches the volume id, so no format runs (`disk_manager.c:1273-1295`).
  - B/x001 is mounted at boot through the link chain that restore rewrote (`file_io_backup.c:4357-4375`, `boot_sr.c:1072-1108`).
  - The two names are byte-identical: both are built as `fileio_get_directory_path(db_fullname)` + `/` + basename (`file_io_backup.c:2894, 3944-3945` and `log_recovery.c:3502-3536`).
- **File exists but is not mounted** (leftover from an earlier failed attempt): `fileio_format` deletes it and recreates it (`file_io.c:1995-2010`). That is correct.
- **Relocated name belongs to another volume id:** the code returns `ER_BO_VOLUME_EXISTS` before formatting. Redo stops fatally and no file is touched.

**3. NEWVOL redo now returns an error on ordinary restart — behaviour change, acceptable (level 3)**
- Any redo error becomes `logpb_fatal_error(log_exit=true)`: see `log_recovery.c:482-500` (outside-the-database records) and `log_recovery_redo.hpp:673-680` (page records).
- When relocation is off, the only new error source is a failing `fileio_format`. Before the PR, `disk_manager.c:1265` at base ignored it, and the release build skipped the page redo (`log_recovery.c:7153-7158` returns NULL).
- For a committed addvol, the new error is better: before, the volume was silently lost.
- For an addvol whose transaction was still in flight at the crash, it is stricter (see R-2).
- The new redo errors in LINK and CHANGE_CREATION cannot fire when relocation is off: `disk_set_link`/`disk_set_creation` check the size before logging (`disk_manager.c:906-911, 1059-1064`).

**4. Undo and compensation records (CLRs) — cannot recreate or delete A (level 3)**
- LINK and CHANGE_CREATION undo write a page CLR carrying the original undo image, i.e. the logged names (`log_recovery.c:362-366`).
  - Replaying that CLR calls the undo function (`log_recovery_redo.hpp:396-401`). That function relocates when the flag is on, and is otherwise gated by the page LSA.
  - The undo image of LINK is the previous "next" name, which is empty (`disk_manager.c:1080-1081`), so relocating it does nothing.
  - These undo functions never return an error, so replaying a CLR cannot be fatal.
- FORMAT undo is logical: a system operation with logical compensation plus `RVLOG_OUTSIDE_LOGICAL_REDO_NOOP` (`log_recovery.c:368-407`, `disk_manager.c:1409-1411`).
  - No replay re-runs the file removal, so no replay can delete A.
  - During restoredb it removes only the relocated file at B.

**5. Header-image relocation in FORMAT redo — safe (level 3)**
- Every later writer of the header page works on struct fields or through the name setters, not on raw byte ranges:
  - `RVDK_RESET_BOOT_HFID` (`disk_manager.c:1781-1795`)
  - `RVDK_VOLHEAD_EXPAND`, which changes `nsect_total` (`disk_manager.c:2262-2346`)
  - LINK and CHANGE_CREATION, through the setters, which recompute offsets with `memmove`
  - The log appends that touch the header are listed at `disk_manager.c:585, 693, 708, 740, 946, 1091, 1172`.
- No redo writes physical bytes into the variable-length name area, so a name of a different length cannot cause a later redo to corrupt the header.
- The same length shift already happens, unlogged, for backup volumes (`file_io_backup.c:4357-4375`).
- Relocation runs after `log_rv_copy_char` has marked the page dirty (`log_manager.c:9603-9605`). The page is still latched, and the caller sets the page LSA afterwards (`log_recovery_redo.hpp:690`).
- Both the first and the second FORMAT call are relocated. `rcv->data` is only read, never written.

**6. Parallel redo — not affected (level 3)**
- The flag is set only in SA mode, and SA mode has no parallel redo (`log_recovery.c:3990-3996` builds workers only under `SERVER_MODE`).
- NEWVOL and FORMAT are redone synchronously anyway (`log_rv_need_sync_redo`).
- In server mode the globals are never written, so readers always see the constant `false`.

**7. After a successful `restoredb -u` — nothing points to A (level 3)**
- The volume header chain and the volume info file (`_vinf`) both point to B:
  - `_vinf` is rebuilt from the chain at restore boot (`boot_sr.c:1072-1108`).
  - On the next boot the volume count does not match, so `_vinf` is rebuilt from the chain again (`boot_sr.c:1113-1131`).
- `log_final` sets `is_shutdown` and `chkpt_lsa = append_lsa` (`log_manager.c:2026-2031`). Later restarts never reach the restore's log records.
- The `boot_restart_server` error path also calls `log_final` (`boot_sr.c:2869`).

## Shared question Q1
Yes, but only in one window that needs a crash.

**Paths that are safe:**
- **Crash during restoredb's redo or undo:** `is_restore_incomplete` is set, so a normal start is refused (`log_manager.c:1519-1527`).
- **Rerun with `-u`:** relocates consistently. Replayed CLRs relocate through the undo functions.
- **Rerun without `-u`:** restores everything to the backup's recorded paths (A) by design. This is existing restoredb behaviour, not something the PR changes.
- **After a successful restore:** pages are flushed and `log_final` closes the log. Point-in-time and partial restores reset the checkpoint to the end of the log.

**The feasible sequence (R-1):**
1. `restoredb -u` reaches the end of `log_recovery`. The end-of-recovery checkpoint is deferred whenever heap free-space feedback is pending (`heap_file.c:23071-23087`), so `hdr.chkpt_lsa` stays at the original database's last checkpoint.
2. `log_recovery` then flushes pages, clears `is_restore_incomplete` and flushes the header (`log_recovery.c:1017-1044`).
3. The deferred checkpoint runs only later in boot, after `vacuum_boot` (`boot_sr.c:2484-2510`).
4. The process dies abnormally inside that window (SIGKILL, OOM, power loss).
5. The user starts the database normally. If the copied log header had `is_shutdown=false` (the original server crashed or was running when its logs were copied), crash recovery starts at the old checkpoint, which can precede `RVDK_NEWVOL` (`log_manager.c:1532-1563`).
6. NEWVOL redo runs with relocation off and uses label A/x001. B/x001 is mounted, but A/x001 is not.
7. `fileio_format(A/x001)` deletes any existing A/x001, without locking, and creates a new one (`file_io.c:1995-2010`). `fileio_cache` then rewrites the volume-id slot to A (`file_io.c:5578-5592`, `fileio_create` at `1937`).
8. Redo then writes that volume's pages into the new A file, while the header chain still points to B. The result is the original volume at A destroyed (if A exists) and a split, corrupted restored database. If A is absent, the restart fails fatally because of the PR's new error return; rerunning `restoredb -u` recovers from that.

Page records and CLRs are not reapplied in this window because pages were flushed before the mark was cleared. Only the outside-the-database NEWVOL record replays.

## Candidate findings

### R-1 — proposed P2
**Failure:** A crash after restoredb media recovery leads the next normal restart to replay NEWVOL at the logged path A.
- **Location:** `src/storage/disk_manager.c:1257-1295` (`disk_rv_redo_dboutside_newvol`) together with process-local relocation (`log_recovery.c:62-69, 796-803`). The window comes from `log_recovery.c:1017-1044` and `boot_sr.c:2484-2510`.
- **Preconditions:**
  - The copied active log's header has `is_shutdown=false`.
  - The end-of-recovery checkpoint is deferred (heap redo present).
  - The original's last checkpoint redo point precedes NEWVOL.
  - restoredb terminates abnormally inside the window.
  - The user then starts the database normally rather than rerunning restoredb.
- **Violated invariant:** once the restore mark is cleared, any replay of the restore's log must give the same volume placement as the restore did.
- **Attribution:** an incomplete fix, not a regression of the main path. Before the PR the restore itself wrote A, so A was already mounted and a later replay skipped the format. The relocation is process-local and not durable.
- **Impact:** narrow window, but it can unlink and replace another live database's x001 on the same host, and corrupt the restored database.
- **Fix direction (either):**
  - (a) In NEWVOL redo, skip the format when `fileio_get_volume_descriptor(vhdr->volid) != NULL_VOLDES`, whatever the label.
  - (b) Keep `is_restore_incomplete` set, or force a non-deferred checkpoint, until a checkpoint past the restore's redo range is durable.
- **Evidence:** level 3. `<run>/reviewer-recovery/evidence/r1-source-path.txt`. Coordinator replay: not run.
- **Unproven safety facts:** how often the checkpoint is deferred in practice, and the `is_shutdown` value in the copied header.
- **Probe for the coordinator** (debug install; reviewer did not run it):
  1. Create the database at A. Set `checkpoint_interval` to its maximum.
  2. Start the server, then `backupdb -C`, `addvoldb`, and insert about 30,000 rows.
  3. `kill -9` the `cub_server`.
  4. Copy A's logs to B. Record the sentinel with `stat -c '%i %Y' A/<db>_x001; md5sum`.
  5. Point `databases.txt` at B.
  6. Run the restoredb utility binary (`cub_admin restoredb -u -B <bk> <db>` or equivalent) under gdb:
     - `break log_run_deferred_restart_checkpoint`
     - `run`
     - `p log_Restart_chkpt_deferred`
     - `p log_Gl.hdr.chkpt_lsa`
     - `p log_Gl.hdr.is_shutdown`
     - `call (void)_exit(9)`
  7. Find the NEWVOL LSA by dumping the log.
  8. Start normally (`csql -S -u dba <db> -c 'select count(*) from t'`) with gdb `break disk_rv_redo_dboutside_newvol`, and print the label and the found descriptor.
  - **Safe result:** the breakpoint is not hit, or the descriptor matches. The A inode, mtime and md5 are unchanged, and `/proc/<pid>/fd` shows only B.
  - **Failure result:** "Created volume …/A/<db>_x001" in the error log, the A inode changes, or the count / `checkdb` fails. With A removed, failure shows as a fatal "Error applying redo record … RVDK_NEWVOL".

### R-2 — proposed P3
**Behaviour change:** on an ordinary restart, a failing `fileio_format` in NEWVOL redo is now fatal.
- **Location:** `disk_manager.c:1282-1291`. Base `disk_manager.c:1265` used `(void)`.
- **Preconditions:** a crash during addvol, then at restart the partition can no longer hold the volume (ENOSPC/EACCES) or its directory is gone.
- **Change:** before, the release build completed the restart (page redo skipped, the in-flight addvol undone, a clean state). Now the restart aborts until the operator frees space.
- **Assessment:** for a committed addvol the new behaviour is strictly better, because before the volume's data was silently lost. The PR description states this change; it is acceptable. It is worth noting in release notes, or limiting the fatal error to restore.
- **Evidence:** level 3.
- **Probe:** crash during addvol (gdb kill after `RVDK_NEWVOL` is appended). On restart, use gdb `break fileio_format if vol_id==1` and `return -1`. Base release completes the restart; head ends in `logpb_fatal_error`.

## Rejected hypotheses
- **Stale state leaking into a later recovery:** not possible (invariant 1).
- **Header byte-range corruption from shifted names:** none (invariant 5).
- **CLR replay rewriting the chain to A:** prevented by the page-LSA gate, and the LINK undo image is empty.
- **FORMAT-undo replay deleting A:** it is a logical compensation plus a redo no-op.
- **Data race from parallel redo workers:** none (invariant 6).
- **`_vinf` left pointing to A after success:** rebuilt from the B chain (invariant 7).
- **Collision check falsely refusing a fuzzy-backup volume:** the two names are byte-identical.

## Unresolved questions
- U-1: Is the end-of-recovery checkpoint deferred in typical restores? Probe R-1, step 6.
- U-2: What `is_shutdown` value does the active log of a crashed original carry when copied?
- U-3: Does `logpb_fatal_error` in SA mode leave the header unshut? That decides whether fatal errors inside the window also open it.

## Coverage and budget
- **Coverage:** complete for the assigned paths and questions 1–6 and Q1. R-1 and R-2 are proven by source only (level 3); no probe or test was run.
- **Budget:** about 40 minutes, within target. No builds, servers or databases were touched.