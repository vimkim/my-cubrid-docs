# Recovery reviewer report (independent, source only)

**Recovery review: CUBRID/cubrid#9103 delta. No defect introduced by the delta (P0-P3: none). One pre-existing candidate (R1, proposed P2) needs a runtime check.**

Pinned: base `60f8fbe6a6`, head `7dfcf87ce8` (worktree clean at start and end), previously approved `1ac2341bd8`. Everything below is source evidence, level 2-3. I executed nothing.

## Candidate

### R1 (P2, pre-existing, unexecuted): media recovery of an added volume with temporary purpose stops the restore

**Failure:** `restoredb`, with or without `-u`, fails when the replayed log contains a completed `addvoldb -p temp`.

**Source path:**
1. `disk_rv_redo_dboutside_newvol` (`disk_manager.c:1398`) calls `fileio_format` with `is_sweep_clean = (purpose != DB_TEMPORARY_DATA_PURPOSE)`. For a temp-purpose volume only page 0 and the last page are written (`file_io.c:2307-2311`). Page 1, the sector table, stays a zero-filled hole.
2. `disk_stab_init` logs `RVDK_INITMAP` only for non-temp purposes, so redo never fills page 1.
3. `disk_format` still logs the second `RVDK_FORMAT` (`disk_manager.c:779`). Its redo reads the sector table through `disk_stab_iterate_units_all` (`disk_manager.c:1652`).
4. The hole has `prv.pageid = 0, volid = 0`, not `-1/-1`, so `pgbuf_set_bcb_page_vpid` takes the else branch and asserts (`page_buffer.c:6346-6350`).
5. In release, `pgbuf_check_bcb_page_vpid` returns false (`page_buffer.c:2529`) and the fix returns NULL. The redo function returns an error, and `log_rv_redo_record` raises a fatal error.

**Link to change (b):** if the undone volume was temp-purpose and a data volume then reuses its id and name, `fileio_expand_to` starts at the current file size. The hole stays, and the restore fails the same way.

**Attribution:** the base redo function makes the same `fileio_format` call. The PR neither causes nor fixes this. It does mean the `-u` contract is not met for temp-purpose volumes.

**Impact:** a loud failure with the restore mark still set, not silent corruption.

**Fix direction:** sweep the volume in redo regardless of purpose, or at least initialize pages up to `sys_lastpage`. For (b), reformatting the file instead of expanding it would also cover this case.

**Decisive check:**
1. `backupdb`, then `addvoldb -S -p temp --db-volume-size=64M`, then `restoredb -u`.
2. Expected if R1 is real: debug aborts in `pgbuf_set_bcb_page_vpid` for page (N|1). Release prints "Error applying redo record".
3. Repeat on the base without `-u` to confirm attribution.

If the check passes, reject R1.

## Q1: restore mark — cleared

| Path | Result | Evidence |
|---|---|---|
| Who can set `log_Restore_mark_until_chkpt` | Only a `-u` media restore. A non-media start with the mark is refused first, and a non-`-u` restore clears the mark unconditionally. Early `return false` exits follow a fatal error that does not return. | `log_manager.c:1585`, `:1630`; `log_recovery.c:1041` |
| Fatal error during redo or undo | The static is still false, so nothing clears the mark. | `log_manager.c:1286` |
| Boot error between recovery and the deferred checkpoint | Goes to `log_final`, which flushes and syncs, sets `chkpt_lsa = append_lsa` and `is_shutdown`, then clears the mark. The database is complete. | `log_manager.c:2106-2125` |
| 2PC loose ends | `log_final` runs a checkpoint. In the analysis phase `heap_bestspace_checkpoint` returns success, so pending bestspace cannot block it. | `heap_file.c:25422` |
| Deferred checkpoint fails | The mark stays. A clean `log_final` clears it. | `log_manager.c:1230-1258` |
| Page-size re-entry | Statics are reset on entry. The relocation flag survives, because only `log_recovery` clears it. The early `log_final` returns before the clearing code since no log is mounted. | `log_manager.c:1285-1309` |
| `-d` and `-p` | `log_recovery_resetlog` writes the header with the in-memory mark still 1 and moves `chkpt_lsa` to the append point. The later clear is safe. | `log_recovery.c:5953` |
| `force_restart_to_skip_recovery`, emergency init | Recovery is skipped and the static stays false, so the mark is left as found. Same as base. | `log_manager.c:1580-1585` |
| `restoreslave` | The second boot in the process sees the mark already cleared. | `util_sa.c`, `boot_shutdown_server` then `db_restart` |

**Redo point after a successful checkpoint:** it is past the relocated records.
- `restoredb` is single-threaded, so `pgbuf_flush_checkpoint` leaves no older dirty page. `redo_lsa` then becomes the new checkpoint LSA.
- `pgbuf_discard_redo_bound_apply` lowers it only when a discard interval spans it. Intervals from recovery end before it.
- `disk_add_volume` commits its own system operation (`disk_manager.c:2718`), so a prepared transaction holds no undo with old paths.

**Accepted costs, not findings:**
- A crash between the checkpoint's header flush and the mark clear refuses a usable database. Rerunning `restoredb` fixes it.
- With `-u` and an unchanged location, a crash in the window is now refused where the base would have recovered.
- If the final flush and checkpoint both fail, `restoredb` can still exit 0 with the mark set. Refusal is correct there; the exit code is old behaviour.

## Q2: reused volume — cleared, except R1

- **Several volumes:** one static is enough. Volume ids come from `last_volid + 1`, so id N+1 exists only after N is committed. N cannot be re-added later.
- **Different name, same id:** the label is not found, so the file is formatted again and the static is set again. The first file is left orphaned, as at base.
- **Second restart in one process:** a stale value matters only if that restart replays an undone creation over an existing volume. I found no such path.
- **Volume present before redo:** the static does not match, so its size is untouched.
- **Serial or parallel redo:** `RVDK_NEWVOL` runs only on the main redo thread. `RVDK_EXPAND_VOLUME` already calls `fileio_expand_to` in the same context.
- **Double write buffer:** the file size can lag, so `start_pageid` may be too low and pages may be initialized twice. The buffer keeps the copy with the higher LSA (`dwb_slots_hash_insert`). The new volume's full-image redo has higher LSAs than anything left over.
- **Stale contents:** an aborted add never held user pages. Only the header and sector table were written, and both are fully rewritten.
- **Undone volume larger than the new one:** the file stays oversized. A later extension skips the expand, and the extra pages are initialized.
- **Out of space:** the error is returned and recovery stops with the mark set.
- **CBRD-27626 (`2c7a23d0fa`):** its new checks return false until `LOG_RESTARTED`, so redo is unchanged. The sync at the end of `log_recovery` still covers temp-purpose volumes.

## Q3: conflict resolution — correct

- Both redo functions relocate first, then set the name, then change the other fields. A failure leaves the header unchanged and stops recovery.
- `recovery.c` pairs the undo wrappers with the shared redo functions. Compensation redo uses the undo function, so it relocates too.
- The policy did change. The approved head fell back to the logged name; now the header is left as it is.
- For links this is unreachable. The previous last volume has an empty next name, and relocation returns empty names unchanged.
- For `RVDK_CHANGE_CREATION` it needs an aborted `renamedb` in the replayed log plus a relocated name that does not fit. The header then keeps the redone name. I accept this.

## Q4: develop between the bases — nothing breaks the PR

I checked these commits against the PR's assumptions:
- #8995, CBRD-27626
- the `logpb_recreate_volume_info` signature change
- the checkpoint `LOG_CS` and flush changes
- the 2PC prepare change
- stand-alone boot-failure vacuum handling
- removal of the no-logging index code

I found no new recovery record that carries a volume path. I did not read all 300 commits, only the diffs and hunk lists of the boot, log, recovery, disk and backup files.

## Unresolved

1. R1 needs the runtime check above.
2. Pre-existing, not traced further: an undone creation with no successor leaves its file mounted after media recovery. The in-process disk cache may also keep that volume's counts until shutdown.

**Commands:** `git show`, `git show --remerge-diff`, `git diff`, `git log`, `grep`, `sed`, `gh-pr-info`. No build, run, edit or post.

**Coverage:** complete for Q1 and Q3. Complete at source level for Q2, with R1 unproven. Q4 is partial, as stated.
