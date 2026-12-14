# Reviewer report: cubrid#9103 delta (614ad776 plus the develop merge)

## Pinned identity
- Repo objects: `/home/vimkim/gh/cb/develop`. Head `ae1bbd04e09f5015e975e8e8b2d73c0a9461b174` is a merge commit with parents `614ad77648dc` and `6ec6ac955c53`. The merge-base is `6ec6ac955c53`. The previously approved head was `01722a217c5c`, on merge-base `7ee2c5f87b55`.
- The author's delta is one commit: `614ad776` "[CBRD-28304] Keep another volume with the relocated name when the volume creation is undone". It changes `src/storage/disk_manager.c` only (+10/-1).
- Run dir: `/home/vimkim/.local/state/cubrid-code-review/runs/cubrid-9103-ae1bbd04e09f`. In `interdiff.txt`, the only content change is the `disk_rv_undo_format` hunk. The other hunks differ only in index hashes and line offsets.
- Read-only. Nothing was built or executed.

## Inspected paths and commands (key outputs inline, file:line at ae1bbd04e09f)
- `git show 614ad776`: inside `disk_rv_undo_format`, it adds `owner_volid = (vol_label == relocated_label) ? fileio_find_volume_id_with_label (thread_p, vol_label) : NULL_VOLID;`. If `owner_volid != NULL_VOLID && owner_volid != volid`, the code only writes a `disk_log` line and skips `disk_unformat`. Otherwise it does what 01722a2 did.
- `git show --remerge-diff ae1bbd04e09f`: empty. The merge is clean.
- `git diff 01722a2 ae1bbd04e09f -- disk_manager.c`: only the 11 lines from 614ad776.
- `git log 7ee2c5f8..6ec6ac95 -- <PR files and deps>`: three commits touch the PR files or their dependencies.
  - `cd9645e5` (CBRD-28305) touches `log_recovery.c` and `recovery.c`.
  - `d3a6f5d8` (CBRD-28286) touches `boot_sr.c` and `log_manager.c`.
  - `9d502d5a` (CBRD-28280) touches `boot_sr.c`.
- `file_io.c`, `file_io_backup.c`, `util_func.c`, `log_page_buffer.c` and `disk_manager.h` are unchanged between 01722a2 and head.
- Key source locations:
  - `disk_manager.c:1257-1295` `disk_rv_redo_dboutside_newvol`: guard `vdes != NULL_VOLDES && vol_label == relocated_label && vdes != fileio_get_volume_descriptor (vhdr->volid)` → `ER_BO_VOLUME_EXISTS` at :1278.
  - `disk_manager.c:1304-1423` `disk_rv_undo_format`: new guard at :1400-1406. `logpb_recreate_volume_info` and the NOOP CLR at :1419-1420 still run on every branch.
  - `disk_manager.c:854-868` `disk_unformat`: it looks up the volid by label, runs `pgbuf_flush_all`/`pgbuf_invalidate_all` on that volid, then calls `fileio_unformat`, which dismounts the volume and deletes the file.
  - `disk_manager.c:585` (FORMAT undo log) → about :597 (`fileio_format` creates the file) → :693 (NEWVOL log). This is the order in `disk_format`.
  - `file_io.c:5922` `fileio_is_volume_label_equal` (`util_compare_filepath`, which is `strcmp` on Linux). `fileio_find_volume_id_with_label` (:5934) and `fileio_find_volume_descriptor_with_label` (:6159) both search the mounted system, permanent and temporary volumes with this same comparator.
  - `log_volids.hpp:37-57`: no system volid equals `NULL_VOLID` (-1). The system volids are -2..-6, -19..-22 and `SHRT_MIN+1`.
  - `log_recovery.c:3506-3545`: the relocation setter, and the relocate function that returns `buf` whenever the flag is on and the label is not empty. The flag is set only at `log_page_buffer.c:10083` (`logpb_restore`, when `newvolpath` is set) and cleared at `log_recovery.c:804`.
  - `util_sa.c:1091,5100`: both `restoredb -u` and `restoreslave -u` reach that setter.
  - `recovery.c:57-92`: the `RV_fun` RVDK entries still point to the PR's functions after the merge.

## Delta summary
614ad776 closes the prior report's U-2 (systems reviewer S-2). Two permanent volumes have the same basename in different directories. During `restoredb -u` or `restoreslave -u`, the undo of an interrupted addvol (RVDK_FORMAT) for volume Y relocates Y's name to R = dir(db_fullname)/basename. At 01722a2 the undo would call `disk_unformat(R)`. If another restored volume X is mounted at R, that flushes and invalidates X's pages, dismounts X and deletes X's file. The delta asks which volume is mounted at R and skips the removal when it is a different volid.

## Safety facts
| # | Fact | Owner | Location | Evidence |
|---|---|---|---|---|
| F1 | With relocation off (normal crash restart, runtime rollback, HA servers), the guard does no lookup and `owner_volid == NULL_VOLID`, so behavior matches 01722a2 and base. | recovery | `disk_manager.c:1400`, `log_recovery.c:3530` | 3 |
| F2 | The undo guard decides exactly as the NEWVOL redo guard does: same comparator, same mounted-volume set, same relocated string. Redo stops with -124 exactly when undo would keep. So the keep branch only runs when NEWVOL for Y was not replayed in this restore: either Y crashed before NEWVOL, or NEWVOL lies before the restore's redo start. | recovery/systems | `disk_manager.c:1275-1280` against `:1400-1401`, `file_io.c:5922-5970, 6159-6192` | 3 |
| F3 | When the keep branch runs, no file of Y exists at R. Media recovery creates a volume at R only through NEWVOL redo, or by restoring it from the backup. Restoring both X and Y to R is a collision that already exists before this PR (two volumes with the same basename under -u). At runtime the file is created before NEWVOL is logged (:597 before :693), but only at the logged path A, which the PR never touches under relocation. So keeping leaves no undone volume behind at R. | storage/recovery | `disk_manager.c:585, ~597, 693`; prior report F "NEWVOL redo collision check" | 3 |
| F4 | The keep branch never deletes another volid's file. A system volume (for example the active log) whose label equals R would also be kept, which is safer than 01722a2, where it would have been deleted. | systems | `log_volids.hpp:37-57`, `file_io.c:5940-5966` | 2-3 |
| F5 | The keep branch returns `NO_ERROR`, still rebuilds `_vinf`, and still appends the `RVLOG_OUTSIDE_LOGICAL_REDO_NOOP` CLR. Replay is unchanged. Rerunning `restoredb` gives the same decision, because the mounted set is rebuilt the same way. A later replay of the CLR is a no-op. | recovery | `disk_manager.c:1419-1420` | 3 |
| F6 | `disk_log` is `if (disk_Logging) _er_log_debug(...)`. It is used inside braces, so there is no dangling-else hazard. It works in both debug and release builds, with the same variadic form as the uses above it. `VOLID` types match. | systems | `disk_manager.c:326-329, 1401-1407` | 2 |
| F7 | HA: applylogdb and copylogdb do not run RVDK undo functions. `restoreslave -u` is an SA utility that builds the local slave database. The log stream it produces is the same CLR as before. Not applicable beyond F1. | HA | `util_sa.c:5100`; prior report, HA row | 2-3 |
| F8 | The develop merge does not change any function the PR depends on. `cd9645e5` adds 2PC saved-space restore (`log_recovery_2pc_*`), a call at the end of `log_recovery_redo`, and a new `RV_fun` entry 149 appended at the end. `d3a6f5d8` and `9d502d5a` change shutdown checkpoint-daemon order and the copydb vacuum check. None touch relocation, `log_recovery()` scope_exit, `logpb_restore`, `fileio_*` label lookup, or `disk_rv_*`. The merge is clean. | all | the commands above | 2-3 |

## Candidate findings
None (P0-P3: 0).

## Cleared risks
- **Deleting a volume that belongs to another volid:** cleared (F2, F4). The guard skips the delete exactly in that case.
- **Leaving the undone volume behind:** cleared (F3). No Y file can exist at R when the guard keeps. A Y file at the source path A is intentionally never touched under relocation (the 01722a2 design).
- **Path comparison:** this is the same exact-string comparator and the same relocation formula the backup-restore and redo guard use. The prior review verified it at Level 4 for doubled slash, root directory and relative paths. Symlinks or realpath differences cannot arise here, because both strings come from the same formula over the same `db_fullname`.
- **Repeated crash during recovery:** the decision is deterministic. The keep branch logs the same CLR as the other branches (F5).
- **Error handling:** the keep branch adds no `er_set`, and the caller ignores the return value anyway. Missing `ASSERT_ERROR` paths are not affected.

## Rejected hypotheses
- "A sysvol volid could be -1 and fail open": rejected, no system volid equals `NULL_VOLID` (F4).
- "The merge changed recovery.c RVDK entries": rejected, the entries are intact (`recovery.c:57-92`).

## Unresolved questions and notes (non-blocking)
- **N-a (comment precision):** the new comment says "the crash came before the redo of the volume creation". It is more exact to say "the NEWVOL record was not replayed by this media recovery" (crash before NEWVOL, or NEWVOL before the redo start). The conclusion still holds. Cosmetic only.
- **N-b (observability):** the keep branch writes only a `disk_log` line, which needs `disk_Logging`. Under a basename collision nothing reaches the error log. This is harmless, because nothing is lost.
- **N-c (coverage):** no test exercises the keep branch. TC #5657 does not cover a basename collision. The precondition is contrived: the U-2 preconditions plus an interrupted addvol in the restore range. Execution evidence for this branch is unproven (Level 3). It is not material, because the branch can only skip a deletion that F2 and F3 show would have been wrong.
- **Carried over, not introduced by the delta:** prior U-1 and N-2 (flag lifetime and durability) are unchanged. If a later replay runs with the flag off, the FORMAT undo would unformat the logged path A. That belongs to the same U-1 family and predates this commit.

## Recommended verdict
**no-confirmed-findings.** The delta is a narrow, monotonic safety improvement: it only adds a skip-delete condition on the relocation path. Behavior with relocation off is byte-for-byte unchanged, and the develop merge does not affect the PR's dependencies. No material unverified risk blocks APPROVE. Optionally suggest N-a (comment wording) as a non-blocking nit.

## Budget status
Within target: about 15-20 minutes, read-only source tracing at evidence level 2-3. No agents, builds or executions.

