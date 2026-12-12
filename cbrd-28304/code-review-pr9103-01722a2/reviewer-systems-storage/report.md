# Systems + Storage review of CUBRID/cubrid#9103 (reviewer-systems-storage)

I found no P0, P1 or P2 defect in the assigned scope. There are four low-priority items, S-1 to S-4, and none is a regression introduced by this PR. Release-mode `-Werror` compilation is the one check I did not run.

## 1. Pinned identity (verified)
- `git -C /home/vimkim/gh/cb/CBRD-28304 rev-parse HEAD` returns `01722a217c5c1566ffe5d3b76c603362090a7f1d`, which matches the head. `git status` is clean and the worktree was never modified.
- The base 7ee2c5f87b is the merge-base given in the assignment. The diff covers 6 files, +279/-27, matching the brief.
- I read the root `AGENTS.md`, `src/AGENTS.md`, `src/storage/AGENTS.md` and `src/transaction/AGENTS.md`, plus `reviewers.md`.
- The build commands in `build_preset_debug_gcc/compile_commands.json` compile `disk_manager.c`, `log_recovery.c`, `log_page_buffer.c` and `recovery.c` with `-x c++ -std=c++17` in both `-DSERVER_MODE` and `-DSA_MODE`. `build.log` shows no warning for these files.

## 2. Inspected paths
- **Diff hunks:**
  - `src/storage/disk_manager.c`: `disk_rv_redo_dboutside_newvol`, `disk_rv_undo_format`, `disk_rv_redo_format`, `disk_rv_relocate_vhdr_names`, `disk_rv_set_creation_time`, `disk_rv_link` and their redo/undo wrappers.
  - `src/storage/disk_manager.h`.
  - `src/transaction/log_recovery.c` (statics, `scope_exit`, `log_recovery_set_volume_relocation`, `log_recovery_relocate_volume_label`).
  - `src/transaction/log_page_buffer.c` (`logpb_restore` hunk).
  - `src/transaction/recovery.c` (`RV_fun` entries).
- **Unchanged code I traced:**
  - `fileio_get_next_restore_file`, `fileio_get_directory_path`, `fileio_get_base_file_name`, `fileio_format`, `fileio_create`, `fileio_cache`, `fileio_unformat`, `fileio_find_volume_descriptor_with_label`, `fileio_get_volume_descriptor`, `util_compare_filepath`.
  - `disk_vhdr_*` var-area setters, `disk_format`, `disk_set_link`, `disk_set_creation`, `disk_add_volume`.
  - `log_rv_redo_record`, `log_rv_undo_record`, `log_recovery`, `logpb_fatal_error_internal`.
  - `boot_find_rest_permanent_volumes`, `boot_restart_server`, `logpb_recreate_volume_info`, `logpb_add_volume`, `logpb_scan_volume_info`, `logpb_backup`'s volume loop.

## 3. Invariants and safety facts
Evidence levels: 2 means pinned source, 3 means a path argument, 4 means a probe or tool run against the actual implementation.

**I-1. Added volumes land in the same directory as backup volumes.** Level 4.
- The backup volume path is `fileio_get_directory_path(loc_db_fullname)` + `PATH_SEPARATOR` + `fileio_get_base_file_name(vlabel)` (`file_io_backup.c:3944-3945`).
- The relocated path is the same formula built from the same two helpers: `log_recovery.c:3505` (set) and `log_recovery.c:3531-3532` (use).
- `loc_db_fullname` is the same `db_fullname` string. `logpb_restore` passes it to `fileio_start_restore` (`log_page_buffer.c:9957`). That reaches `fileio_initialize_restore`, which does `strncpy_bufsize(loc_db_fullname, is_new_vol_path ? db_full_name_p : "")` (`file_io_backup.c:2894`). The relocation call at `log_page_buffer.c:10083` receives the same pointer.
- Probe: I linked a small program against the coordinator's `libcubridsa.so` (debug). It calls the production `log_recovery_set_volume_relocation` and `log_recovery_relocate_volume_label` and compares the result with the backup formula. Raw output is in `reloc_probe.out`. All of these cases gave identical strings:

| `db_fullname` | Logged label | Result |
|---|---|---|
| `/b/data/demo` | `/a/data/demo_x001` | same |
| `/b/data//demo` (doubled slash) | `/a/data/demo_x001` | same |
| `/demo` (root, directory `""`) | `/a/data/demo_x001` | `/demo_x001` |
| `b/data/demo` (relative) | `/a/data/demo_x001` | same |
| `demo` (no directory, `getcwd`) | `/a/data/demo_x001` | same |
| `/b/data/demo` | `demo_x001` | same |
| `/b/data/demo` | `/a/x/` | same |

- An empty logged label is returned unchanged. This is intended, and the backup rule never sees an empty label.
- Too-long case: with a directory of 4086 characters, a result of 4096 characters or more returns NULL and sets error -117, and a result of 4095 characters fits. That is the exact `snprintf` boundary, and `er_set` formats correctly with its 4 arguments (`reloc_probe2.out`).
- Boundaries I also checked: the root and relative cases above, plus `COMPOSE_FULL_NAME` (`boot.h:198`). Its trailing-separator rule does not break equality, because both sides derive from the same `db_fullname`.

**I-2. The in-place header edit stays inside the page, and the aliasing guard is correct.** Level 3.
- `disk_rv_relocate_vhdr_names` (`disk_manager.c:1510-1548`) only copies when the result pointer equals `relocated_label`. The pointer otherwise points into the header (`:1516-1520`, `:1532-1537`), so the function never copies a string over itself.
- `disk_vhdr_set_vol_fullname` and `disk_vhdr_set_next_vol_fullname` call `disk_vhdr_check_vol_names_size` first (`:5658`). That check guarantees names plus the remarks terminator fit in `DISK_VHDR_VAR_FIELDS_SIZE`. The remarks trim then yields a length of at least 0. The `memmove` stays within the image.
- On Linux, `DB_MAX_PATH_LENGTH == PATH_MAX` (4096), so the `snprintf` bound and the `memcpy` clamp `MIN(strlen+1, DB_MAX_PATH_LENGTH)` agree. Windows is out of scope for the 256 definition at `porting.h:116`.
- The second call reuses `relocated_label`, but the first name is already copied into the page, so that is safe.

**I-3. Error handling is sound and the PATH_MAX stack buffers are fine.** Level 3.
- Every `ASSERT_ERROR_AND_SET` is preceded by an `er_set` in the callee (`log_recovery_relocate_volume_label`, or a `fileio_format` failure). A missing directory goes through `fileio_get_number_of_partition_free_pages` (`file_io.c:4664`), which sets an error.
- Redo errors reach `log_rv_redo_record` (`log_recovery.c:484-503`) and become `logpb_fatal_error(..., true, ...)`. That function flushes and exits, so a partially edited header page is never left silently valid.
- The undo wrappers return `NO_ERROR`, which matters because the page-level undo path treats an error as fatal (`log_recovery.c:342-358`). The `er_clear()` calls run only when a relocation or name-size failure is swallowed in undo.
- The 4 KB stack buffers (`disk_rv_redo_dboutside_newvol`, `disk_rv_undo_format`, `disk_rv_set_creation_time`, `disk_rv_link`, `disk_rv_relocate_vhdr_names`) are leaf frames. In `SA_MODE` redo is strictly synchronous (`log_recovery_redo_parallel.hpp:394-413`). In `SERVER_MODE` the volume records are forced sync by `log_rv_need_sync_redo` (`log_recovery.c:593-600`). The globals are written only before `log_recovery` and cleared after it.

**I-4. The NEWVOL descriptor check is correct.** Level 3.
- Label lookup is a plain `strcmp` on Linux (`util_compare_filepath`, `util_func.c:132-134`), with no `realpath`. Relocated labels are built from the same `dirstring/base` as the labels the backup restore gives volumes, via `disk_set_link`/`disk_set_creation` (`file_io_backup.c:4357-4376`). Volume 0 is mounted with `boot_Db_full_name`.
- The normal cases hold:
  - A backup volume already mounted under the same volid matches `fileio_get_volume_descriptor(volid)`, so there is no false `ER_BO_VOLUME_EXISTS` (the add-during-backup case).
  - A same-volid retry after an undone add has the same label, so it also passes.
  - A basename collision with a mounted volume, including volume 0, raises the intended -124.
- `fileio_format` deletes only the exact relocated name, and only if it is not a symlink (`file_io.c:1991-2007`). A pre-created symlink to a raw device is kept. Pre-PR the deleted file was A's original, so the PR strictly narrows the damage.

**I-5. The restored DB finds its volumes through the header chain, not the vinf file.** Level 3.
- With `-u`, `boot_find_rest_volumes` sets `check = r_args->newvolpath` (`boot_sr.c:1029-1033`). That skips the vinf, follows `disk_get_link`, and rewrites the vinf (`boot_sr.c:1072-1109`).
- The backup restore rewrites header names and links with `disk_set_creation`/`disk_set_link` (`file_io_backup.c:4357-4376`).
- The LINK redo relocation puts `B/x00N` into the previous volume's header. Nothing persists A names except the log records themselves; see S-1.
- The next normal boot notices `num_vols != nvols` and rebuilds the vinf from the chain (`boot_sr.c:1120-1130`).

**I-6. Build variants and removed symbols are clean.** Level 3.
- `disk_manager.c` is in `sa/CMakeLists.txt:546` and `cubrid/CMakeLists.txt:547` only, not in `cs/`.
- A whole-tree grep for `disk_rv_undoredo_link` and `disk_rv_undoredo_set_creation_time`, excluding build and .git, finds no remaining reference. That includes `unit_tests` and the three CMake files. The only users of the new names are `recovery.c:77-90` and `disk_manager.h:156-162`.
- `log_recovery.h` pulls in C++ types, which is fine in C++-compiled `.c` files, and `btree.c` and `log_page_buffer.c` already include it. The static prototype at `disk_manager.c:380` matches its definition at `:1510`.

**I-7. Formatting is clean.** Level 4.
- I ran the CI-pinned GNU indent 2.2.11 as `indent -l120 -lc120` on copies of all 6 changed files. There was no diff (`indent/result.txt`).
- The `scope_exit` lambda reuses the repo's existing `// *INDENT-OFF*` / `// *INDENT-ON*` markers at `log_recovery.c:795-803`. The personal policy text says `/* */`, but the marker pair is the one already in the file and indent accepts it.

## 4. Candidate findings

**S-1 (P3, unproven, pre-existing, not a regression). Relocation covers only the media-recovery run, and the log keeps A paths.**
- *Location:* `log_recovery.c:794-803` (flags cleared on exit) and `disk_manager.c:1267`, `:1398`, `:1439` (relocation applies only while the flag is set).
- *Preconditions:* the restored DB hits a plain crash recovery before a clean shutdown, with redo starting before the replayed NEWVOL, FORMAT or LINK records. The realistic window is `restoredb -u` killed after `log_recovery()` returns and before shutdown, or while the end-of-recovery checkpoint is deferred (`log_Restart_chkpt_deferred`, `log_manager.c:1563`).
- *Source argument:* relocation is off in that restart, so NEWVOL redo uses the logged A path. The lookup for that path returns no descriptor, because the volume is mounted as `B/x001`. `fileio_format(A/x001, volid 1)` then creates or fails on A and overwrites the volid-1 cache slot (`fileio_cache`, `file_io.c:5597-5601`).
- *Why it is low:* `log_recovery` ends with `logpb_checkpoint` and `pgbuf_flush_all`, and restoredb shuts down cleanly, so the usual redo start is after these records.
- *Attribution:* pre-existing; the same A paths were used before the PR. Worth a PR note or a known-limitation line. Evidence level 2.
- *Probe (coordinator):* run the PR's purpose scenario with A removed. Under `gdb -batch` on the restoredb utility (`cub_admin restoredb -u`), break at `locator_initialize` (called right after the recovery-end flush, `log_recovery.c:1049`), then `kill`. Start `csql -S` or `cub_server` on the DB. Expect no A file and no -124 or mount error.

**S-2 (P3, theoretical). A relocated undo of FORMAT can `remove()` a different mounted volume that shares the basename.**
- *Location:* `disk_manager.c:1398-1401` calls `disk_unformat` (`:854-868`), which calls `fileio_unformat`; that dismounts and removes whatever is mounted under that label.
- *Preconditions:* all three must hold:
  - restoredb `-u`;
  - two permanent volumes with the same basename in different directories (for example `/p1/vol` and `/p2/vol`);
  - an interrupted `addvoldb` that logged the FORMAT undo record but not the NEWVOL record. If NEWVOL was logged, the redo guard stops recovery first.
- *Source argument:* only NEWVOL redo has the `ER_BO_VOLUME_EXISTS` guard. Undo has none, so it can delete the other volume's restored file.
- *Attribution:* introduced by relocation, but extremely contrived. Not reproduced; the missing environment is a custom dir-collision DB. Evidence level 2.

**S-3 (P3, behaviour note, intended). New fatal behaviours apply to every recovery, not only `-u`.**
- *Location:* `disk_manager.c:1286-1294` (NEWVOL `fileio_format` failure now returned), `disk_rv_redo_set_creation_time` and `disk_rv_redo_link` (`:1661`, `:1743`, name-too-long now returned), and `disk_rv_redo_format` (`:1439-1444`).
- *Argument:* `log_rv_redo_record` turns any non-zero redo return into `logpb_fatal_error` (exit). Previously `(void)` ignored these failures.
- *Safety fact:* a logged name always fit the header at logging time (check before logging in `disk_set_link` and `disk_set_creation`), so redo on the same state does not fail without relocation. A NEWVOL format failure in ordinary crash recovery (disk full, missing directory) now stops instead of continuing and silently dropping later page redo.
- *Request:* the PR text should say this applies to all crash recovery.

**S-4 (P3, cosmetic). Cleanup and API nits.**
- A. `disk_rv_undo_format` (`disk_manager.c:1403-1408`): when relocation fails, `ret` takes the error and the thread's error code stays set. The function returns non-zero, which the logical-undo caller ignores (`log_recovery.c:392-395`). Debug code that later assumes no error could trip on the leftover error. Reachable only when a relocated name is 4096 characters or more.
- B. `log_recovery_relocate_volume_label` returns `logged_label` when it is NULL, and callers treat a NULL result as an error. No caller passes NULL today; it is unreachable.
- C. `disk_rv_relocate_vhdr_names` renames the volume name, then the next name. If the second fails, the page is left half-edited. Fatal anyway, and replay overwrites with the log image, so it is idempotent (`log_rv_copy_char`, `log_manager.c:9597-9606`).
- D. `log_recovery_set_volume_relocation` ignores `fileio_get_directory_path`'s `ER_BO_CWD_FAIL` when `getcwd` fails and the path has no directory. The backup rule behaves the same way.

## 5. Cleared risks and rejected hypotheses
- **Backup volumes land in directory X but added volumes in Y.** Rejected: identical formula, identical `db_fullname` string, and `getcwd` called with no intervening `chdir`.
- **Header link to an unbacked volume cannot be relocated by redo.** Rejected. The backup walks volumes with `fileio_find_next_perm_volume` (`log_page_buffer.c:8799-8804`), so a volume linked in a copied header was already cached (`fileio_format` runs before `disk_set_link`, `disk_manager.c:611` against `:731`) and is therefore in the backup. The restore itself repairs links with `disk_set_link`.
- **Aliasing and `memmove` over a self-pointer, or overflow of header bounds.** Rejected (I-2).
- **A stale volume-descriptor cache slot caused by NEWVOL redo of an already mounted volid.** Rejected. If a mounted volid carries a different label there is a leak, but that needs a volid reused under a different basename, which requires a contrived add/undo history.
- **vinf persists the A path.** Rejected (I-5).
- **Redo error leaves a partial page committed.** Rejected. The partial header is flushed with the old LSA, replay is idempotent, and the process exits.
- **Redo or undo of other header-affecting records reverts relocated names.** Rejected. `RVDK_VOLHEAD_EXPAND` is applied through the page pointer and `RVDK_EXPAND_VOLUME` by volid (`disk_manager.c:1820-1827`). `RVDK_RESET_BOOT_HFID` and `RVDK_INITMAP` do not touch names.
- **CS_MODE (client library) compile.** Not applicable: `disk_manager.c` is not in `cs/CMakeLists.txt`.
- **Stale statics beyond restoredb.** `logpb_restore` and `log_recovery` run only for restore in the SA utility. A stale flag from an early error exits with the process, and `log_recovery`'s `scope_exit` clears them on every exit path.

## 6. Unresolved questions
- Release `-Werror` (`CMakeLists.txt:643-644`, the only `-Werror` mode) was not compiled. Static reasoning says it is fine: the `snprintf` result is used, so `-Wformat-truncation=1` stays quiet, and `-Wno-unused` covers locals. The cheapest decisive check is to rerun the two `compile_commands.json` entries for `log_recovery.c` and `disk_manager.c` with `-O2 -DNDEBUG -Werror -c -o /dev/null` for `SA_MODE` and `SERVER_MODE`. I did not do this because of your "no builds" rule.
- S-1 and S-2 have no execution evidence; the missing environment and probe are above.
- Platform note: Windows `PATH_MAX` of 256 affects `DB_MAX_PATH_LENGTH`. Not evaluated.

## 7. Coverage and budget
- **Coverage:** complete for the assigned hunks in `disk_manager.c`, `disk_manager.h`, the `log_recovery.c` helpers, and the `logpb_restore` hunk. Items 1 to 7 of the assignment are addressed. The runtime checks beyond I-1 and I-7 are source-only.
- **Budget:** about 30 minutes used of the 35-minute target. No servers, databases or builds were started, and the worktree is unchanged.
- **Evidence files** under `<run>/reviewer-systems-storage/`:
  - `probe/reloc_probe.cpp`, `probe/reloc_probe.out`
  - `probe/reloc_probe2.cpp`, `probe/reloc_probe2.out`
  - `indent/result.txt`