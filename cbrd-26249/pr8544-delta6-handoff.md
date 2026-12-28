# Delta 6 Review Handoff — CUBRID/cubrid#8544 (`[CBRD-26249]`) at `0972ac60b5`

## 1. Goal and reason review stops here

Sixth delta re-review of [CUBRID/cubrid#8544](https://github.com/CUBRID/cubrid/pull/8544) at head `0972ac60b5` is complete with verdict **`changes-required`** and formal GitHub review **`REQUEST_CHANGES`**. Follow-up delta review is required after the author fixes `F5` (P1) and `F6` (P2). See [pr8544-delta6-review.md](pr8544-delta6-review.md).

## 2. Identity

- **Repository / PR:** `CUBRID/cubrid#8544` (author `hornetmj`, `CBRD-26249-delvoldb-last` → `develop`)
- **Comparison:** `git diff 60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7 0972ac60b54fbd929f8819e4959853a0c0248417`
- **Base = merge-base SHA:** `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7`
- **Head SHA:** `0972ac60b54fbd929f8819e4959853a0c0248417`
- **Patch SHA-256:** `768d857ee6c0927395be9a1b5a7980132c5bbe7a9266c9ebddf2d0f0ddef1fe7`

## 3. Published documents and policies

- Published report: [pr8544-delta6-review.md](pr8544-delta6-review.md)
- Earlier approved report: [pr8544-delta5-review.md](pr8544-delta5-review.md)
- Policies: `/home/vimkim/my-cubrid/CUBRID.md`, `/home/vimkim/.agents/skills/cubrid-code-review/`

## 4. Confirmed findings requiring fix

- **`F5` (P1, confirmed Level 5):** `disk_rv_exclude_pending_delete_volume` (and `disk_rv_finish_pending_delete_volume` / `disk_rv_complete_delete_volume`) hits `Assertion 'volid == disk_Cache->nvols_perm - 1' failed` (`src/storage/disk_manager.c:3134`) in debug builds and corrupts `disk_Cache` in release builds during `restoredb` if an aborted `addvoldb` (`vol N+1`, after `RVDK_FORMAT(offset=0)`) precedes `delvoldb` (`vol N`).
- **`F6` (P2, confirmed Level 4):** `disk_rv_exclude_pending_delete_volume` (`src/storage/disk_manager.c:3474-3489`) logs `_er_log_debug` on `boot_reset_db_parm` failure and proceeds with pre-redo `boot_Db_parm`, which evicts live volume `1` when stale `last_volid` is smaller than post-redo (or leaves deleted volumes cached when stale `last_volid` is larger).

## 5. Remaining delta scope for next review

- Re-review the next head's fixes for `F5` and `F6`, including:
  - Handling trailing cached/mounted aborted volumes in `disk_rv_exclude_pending_delete_volume`, `disk_rv_finish_pending_delete_volume`, and `disk_rv_complete_delete_volume` (making sure an uncommitted `addvoldb` at the end of redo is NOT stripped before `log_recovery_abort_all_atomic_sysops` runs `disk_rv_undo_format` unless a lower-id pending deletion actually removes it).
  - Fail-closed handling (`logpb_fatal_error`) if `boot_reset_db_parm` fails in `disk_rv_exclude_pending_delete_volume`.
  - Any new `develop` merge conflict resolutions.

## 6. Verification commands for next head

1. Build `debug_gcc` via `just build` and install to an isolated prefix via `cmake --install ... --prefix <scratch>`.
2. Re-run the `F5` scenario (`backupdb` vols 0–1 -> `addvoldb` vol 2 killed at `boot_dbparm_save_volume` -> `spacedb` -> `delvoldb -S -i 1` -> `restoredb`, plus variant with another `addvoldb` vol 1 before `restoredb` and `checkdb`).
3. Verify `boot_reset_db_parm` failure path in `disk_rv_exclude_pending_delete_volume` fails closed cleanly (`restoredb` aborts without evicting live volumes).
4. Re-run `cbrd_26249.sh` (expect 52/52 OK).

## 7. Budget & assignment

- This delta review used 2 specialist subagents + coordinator build/probes (bounded mode, no hard cap enforced).
- Next delta review needs 1 Recovery/Storage reviewer seat (plus coordinator replay of `F5` and `F6`).

## 8. Conditions to finish

- New head pinned and verified clean against `develop`.
- `F5` and `F6` fixed and verified by coordinator probes.
- Resume with `cubrid-code-review` on the new head SHA referencing this handoff and `F5`/`F6`.
