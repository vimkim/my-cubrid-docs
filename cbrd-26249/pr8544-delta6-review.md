# Sixth delta code review — CUBRID/cubrid#8544 (`[CBRD-26249]`) at `0972ac60b5`

- **Review date (`Asia/Seoul`):** 2026-12-28
- **Jira:** [CBRD-26249](https://jira.cubrid.org/browse/CBRD-26249)
- **Earlier report:** [pr8544-delta5-review.md](pr8544-delta5-review.md) (`ea95832f84`, GitHub `APPROVE`). It links the reports before it, which cover the rest of the PR.
- **Goal:** Review the four new author commits (`1e9762c891`, `c72e21353d`, `b59ce3ae87`, `0972ac60b5`) and six `develop` merge commits (`f893fea13b`, `c2d7db7a52`, `b5febcc9ef`, `09f11fe08c`, `cb56d10883`, `ab40ee0f2f`) added since `ea95832f84`, verify recovery/storage safety of the new `disk_rv_exclude_pending_delete_volume` and `pgbuf_flush_and_wait`/`dwb_synchronize` changes, and check whether merge-blocking defects exist.
- **Verdict:** **`changes-required`**. **Follow-up review required: `yes`** (must precede merge). GitHub review: **`REQUEST_CHANGES`**.

**Main result.** While the normal `restoredb` exclusion path, `util_print_usage` `DELVOLDB` fix, `logpb_recreate_volume_info(..., false)` updates, `boot_dbparm_delete_last_volume`/`disk_unlink_volume` flush-and-sync error checks, error/recovery numbering (`-1456`/`-1457`, `152`/`153`), and all 52 checks of `cbrd_26249.sh` (`ecc1a2f980`) pass on a debug build of `0972ac60b5`, this review confirmed **two new defects** introduced in the delta commits:
1. **`F5` (`P1`, blocking, Level 5 reproduced):** When an `addvoldb` (or auto-extend) for volume `N+1` aborts after `RVDK_FORMAT(offset=0)` and `delvoldb` later deletes volume `N`, `restoredb` redoes `RVDK_NEWVOL(N+1)` + `RVDK_FORMAT(N+1, offset=0)` (raising `disk_Cache->nvols_perm` to `N+2`), and `disk_rv_exclude_pending_delete_volume(N)` then hits `Assertion 'volid == disk_Cache->nvols_perm - 1' failed` (`SIGABRT`) at [`disk_manager.c:3134`](https://github.com/CUBRID/cubrid/blob/0972ac60b54fbd929f8819e4959853a0c0248417/src/storage/disk_manager.c#L3134) in debug builds and corrupts `disk_Cache` in release builds.
2. **`F6` (`P2`, blocking, Level 4 reproduced):** In [`disk_rv_exclude_pending_delete_volume`](https://github.com/CUBRID/cubrid/blob/0972ac60b54fbd929f8819e4959853a0c0248417/src/storage/disk_manager.c#L3474-L3489) (`0972ac60b5`), a `boot_reset_db_parm` failure after redo only logs `_er_log_debug` and continues with the stale pre-redo `boot_Db_parm->last_volid`. When the backup predated `addvoldb(1)` + a rolled-back `delvoldb(1)`, stale `last_volid == 0` causes recovery to evict the **live, in-use** volume `1` from `disk_Cache` (and if `last_volid` is stale-high, deleted volumes remain cached for postpone/undo allocations).

---

## Snapshot

| Field | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR [#8544](https://github.com/CUBRID/cubrid/pull/8544) (`hornetmj`, `CBRD-26249-delvoldb-last` → `develop`) |
| Comparison | `git diff 60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7 0972ac60b54fbd929f8819e4959853a0c0248417` (37 files, `+1598/-264`, sha256 `768d857ee6c0927395be9a1b5a7980132c5bbe7a9266c9ebddf2d0f0ddef1fe7`) |
| Base = merge base | `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7` |
| Head | `0972ac60b54fbd929f8819e4959853a0c0248417` |
| Previous approved snapshot | head `ea95832f840ef81573a00ca9f82bd755ee7173e2`, base `075eb7beb7b5dcd783d8fe1c84b5d7bac547896b` |
| Delta commits since `ea95832f84` | Author: `1e9762c891`, `c72e21353d`, `b59ce3ae87`, `0972ac60b5`; `develop` merges: `f893fea13b`, `c2d7db7a52`, `b5febcc9ef`, `09f11fe08c`, `cb56d10883`, `ab40ee0f2f` |
| Linked TC PR | [CUBRID/cubrid-testcases-private-ex#4918](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4918), open at `ecc1a2f9800cd074d6a2557bea238eab1ba75058`; `cbrd_26249.sh` executed here (52/52 OK) |

---

## Confirmed findings

### 1. `[P1]` `F5`: `disk_cache_remove_volume` aborts / corrupts `disk_Cache` when `restoredb` replays an aborted `addvoldb` before `delvoldb`

- **Location:** [`src/storage/disk_manager.c:3463-3489`](https://github.com/CUBRID/cubrid/blob/0972ac60b54fbd929f8819e4959853a0c0248417/src/storage/disk_manager.c#L3463-L3489) (`disk_rv_exclude_pending_delete_volume`, added in `1e9762c891` and revised in `c72e21353d`, `b59ce3ae87`, `0972ac60b5`), [`src/storage/disk_manager.c:3116-3187`](https://github.com/CUBRID/cubrid/blob/0972ac60b54fbd929f8819e4959853a0c0248417/src/storage/disk_manager.c#L3116-L3187) (`disk_cache_remove_volume`, `assert (volid == disk_Cache->nvols_perm - 1)` at line `3134`), and sibling callers `disk_rv_finish_pending_delete_volume` (`:3421-3447`) and `disk_rv_complete_delete_volume` (`:3512-3558`).
- **Preconditions & trigger:**
  1. Database has permanent volumes `0` and `1` (`last_volid = 1`); take a level-0 backup.
  2. Start `addvoldb` (or automatic `disk_extend`) for volume `2`; fail or crash after `RVDK_FORMAT(vol 2, offset=0)` (`disk_manager.c:779`) and before `log_sysop_commit`, then restart so `disk_rv_undo_format(2)` unformats volume `2` and logs `RVLOG_OUTSIDE_LOGICAL_REDO_NOOP` (`disk_manager.c:1473`). DB returns to volumes `0` and `1`.
  3. Delete empty volume `1` with `delvoldb -S -i 1`.
  4. Run `restoredb` from the step-1 backup.
- **Violated invariant & root cause:**
  - `disk_Cache` requires permanent volumes `[0 .. nvols_perm - 1]` to be contiguous without trailing gaps (`disk_manager.c:3134` and `disk_get_voltype`).
  - During `restoredb` redo, `RVDK_NEWVOL(2)` and `RVDK_FORMAT(2, offset=0)` are redone (`disk_rv_redo_dboutside_newvol` mounts vol `2`; `disk_rv_redo_format` increments `disk_Cache->nvols_perm` from `2` to `3`), while `RVLOG_OUTSIDE_LOGICAL_REDO_NOOP` leaves volume `2` mounted and cached. `RVDK_DELETE_VOLUME(1)` notes only `volid = 1`.
  - At the end of redo (`log_recovery.c:4518`), `disk_rv_exclude_pending_delete_volume` sees `last_volid == 0 < 1` and calls `disk_cache_remove_volume(1)` while `disk_Cache->nvols_perm == 3`.
- **Consequences:**
  - **Debug builds:** Immediate `SIGABRT` (`Assertion 'volid == disk_Cache->nvols_perm - 1' failed` at `disk_manager.c:3134`), making `restoredb` fail permanently.
  - **Release builds:** `disk_cache_remove_volume(1)` sets `vols[1].purpose = DISK_UNKNOWN_PURPOSE` and decrements `nvols_perm` from `3` to `2`, leaving a hole at `vols[1]` while aborted `vols[2]` remains at index `2` with its sectors counted in `perm_purpose_info.extend_info`. Subsequent `RVDK_NEWVOL(1)` + `RVDK_FORMAT(1)` in the same log fails to re-cache `vols[1]` (`nvols_perm == 2 != 1`), or postpone/undo `disk_add_volume(1)` increments `nvols_perm` back to `3` and exposes aborted `vols[2]` to `disk_reserve_from_cache_vols`.
- **Independent reproduction (Level 5, debug build of `0972ac60b5`):**
  - Created `rcv1db` (vols 0, 1), took level-0 backup, ran `addvoldb` killed via gdb at `boot_dbparm_save_volume(volid=2)`, restarted via `spacedb -S rcv1db` (rc=0, vols 0–1), ran `delvoldb -S -i 1 rcv1db` (rc=0), then ran `restoredb -B <bk> rcv1db`.
  - **Observed result:** `restoredb` aborted with `SIGABRT`:
    `cub_admin: ../src/storage/disk_manager.c:3134: void disk_cache_remove_volume(THREAD_ENTRY*, VOLID): Assertion 'volid == disk_Cache->nvols_perm - 1' failed.`
    Backtrace: `#5 disk_cache_remove_volume (volid=1) at disk_manager.c:3134` ← `#6 disk_rv_exclude_pending_delete_volume at disk_manager.c:3488` ← `#7 log_recovery_redo at log_recovery.c:4518`.
- **Fix direction:** When removing `target_volid` in `disk_rv_exclude_pending_delete_volume`, `disk_rv_finish_pending_delete_volume`, or `disk_rv_complete_delete_volume`, peel trailing cached permanent volumes from `disk_Cache->nvols_perm - 1` down to `target_volid` (and in `disk_rv_finish_pending_delete_volume` / `disk_rv_complete_delete_volume`, also dismount/unformat ghost aborted volumes above `last_volid` / `>= volid`, while keeping any uncommitted `addvoldb` at end of redo intact if no lower-id deletion is pending).

---

### 2. `[P2]` `F6`: `disk_rv_exclude_pending_delete_volume` falls back to stale `boot_Db_parm` when `boot_reset_db_parm` fails

- **Location:** [`src/storage/disk_manager.c:3474-3489`](https://github.com/CUBRID/cubrid/blob/0972ac60b54fbd929f8819e4959853a0c0248417/src/storage/disk_manager.c#L3474-L3489) (`disk_rv_exclude_pending_delete_volume`, added in `b59ce3ae87` and modified in `0972ac60b5`).
- **Preconditions & trigger:** `disk_Delvol_pending_count > 0` at the end of `log_recovery_redo` and `boot_reset_db_parm` returns an error (e.g., transient I/O or buffer error reading `boot_Db_parm` on volume 0 in a release build).
- **Violated invariant & root cause:**
  - `0972ac60b5` logs `_er_log_debug` and continues under the assumption `/* the copy from before redo may still count the noted volumes, and then they stay in disk cache */`.
  - However, `boot_Db_parm` before redo holds the **backup-time** `last_volid`, which can be either higher or lower than post-redo:
    - **Stale-high** (backup had the deleted volume): deleted volumes stay in `disk_Cache` and can receive postpone/undo allocations that `disk_rv_complete_delete_volume` later unformats.
    - **Stale-low** (backup predated `addvoldb(1)` + a rolled-back `delvoldb(1)`): `last_volid` is `0 < 1`, so `disk_rv_exclude_pending_delete_volume` removes **live, in-use** volume `1` from `disk_Cache`. In release builds, postpone/undo deallocations corrupt `temp_purpose_info` (`disk_get_voltype(1)` returns `DB_TEMPORARY_VOLTYPE`), and a postpone/undo `disk_add_volume` (`boot_get_new_volume_name_and_id` reads stale `last_volid == 0`) calls `disk_rv_finish_pending_delete_volume(1)` and unformats the live volume.
- **Independent reproduction (Level 4, debug build of `0972ac60b5`):**
  - Created `rcv2db` (vol 0 only), took level-0 backup, added vol 1, crashed `delvoldb -S -i 1` with `fault_injection_ids=100003`, restarted (`spacedb` kept vol 1), then ran `restoredb -B <bk> rcv2db` under `gdb` forcing `boot_reset_db_parm` to return `-1` (`ER_FAILED`) at entry to `disk_rv_exclude_pending_delete_volume`.
  - **Observed result:**
    `ENTER exclude: pre-redo boot_Db_parm->last_volid=0 pending=1 nvols_perm=2`
    `FORCE boot_reset_db_parm return -1`
    `CALLED disk_cache_remove_volume(volid=1) while nvols_perm=2 purpose=0`
    (`disk_Cache` dropped `nvols_perm` to `1` and marked live `vols[1].purpose = DISK_UNKNOWN_PURPOSE (2)`.)
- **Fix direction:** Fail closed on `boot_reset_db_parm (thread_p) != NO_ERROR` using `logpb_fatal_error (thread_p, true, ARG_FILE_LINE, ...)` and return, matching [`disk_manager.c:3551`](https://github.com/CUBRID/cubrid/blob/0972ac60b54fbd929f8819e4959853a0c0248417/src/storage/disk_manager.c#L3551).

---

## Safety facts and delta verification

| ID | Behavior / Invariant | Pinned Locations | Result & Evidence |
|---|---|---|---|
| S1 | `disk_rv_exclude_pending_delete_volume`, `disk_rv_finish_pending_delete_volume`, and `disk_rv_complete_delete_volume` preserve `volid == disk_Cache->nvols_perm - 1` when calling `disk_cache_remove_volume`. | `src/storage/disk_manager.c:3134,3421-3558` | **Refuted (F5, Level 5)**: fails when an aborted `addvoldb` (vol `N+1`) precedes `delvoldb` (vol `N`) in a `restoredb` log. |
| S2 | `boot_reset_db_parm` failure in `disk_rv_exclude_pending_delete_volume` only leaves deleted volumes in cache safely. | `src/storage/disk_manager.c:3474-3489` | **Refuted (F6, Level 4)**: stale-low `last_volid` evicts live volume `1` from `disk_Cache`. |
| S3 | Normal `restoredb` exclusion (`disk_rv_exclude_pending_delete_volume`), `FI 100003/100004/100005` crash recovery, and `restoredb -u` keep `boot_Db_parm` and `disk_Cache` consistent. | `src/storage/disk_manager.c:3069-3095,3463-3558`, `src/transaction/log_recovery.c:964,4518` | **Holds (Level 4–5)**: gdb probe on `restoredb` confirmed `nvols_perm: 2 -> 1`, `vols[1].purpose: 0 -> 2` before `log_recovery_abort_all_atomic_sysops`; `cbrd_26249.sh` passed 52/52 checks. |
| S4 | `boot_dbparm_delete_last_volume` (`pgbuf_fix(..., PGBUF_LATCH_READ)` + `pgbuf_flush_and_wait` + `dwb_synchronize == NULL_VOLDES`), in-place `boot_db_parm_update_heap`, and `disk_unlink_volume` (`dwb_synchronize == NULL_VOLDES`) propagate sync errors and abort cleanly. | `src/transaction/boot_sr.c:6732-6827`, `src/storage/disk_manager.c:2969-2995,3097-3101` | **Holds at source (Level 3)**: fixed `sizeof(*boot_Db_parm)` updates in place on `vpid_boot_bp_parm`; failure triggers `log_sysop_abort` + `boot_reset_db_parm`. |
| S5 | `logpb_recreate_volume_info(..., false)` at all 3 sites, `util_print_usage` `case DELVOLDB`, and `error_code.h`/`cubrid.msg`/`recovery.h`/`RV_fun` renumbering (`-1456`/`-1457`, `152`/`153`) match contracts. | `src/storage/disk_manager.c:3234,3322,3519`, `src/executables/util_common.c:142-144`, `src/base/error_code.h:1882-1884`, `src/transaction/recovery.h:224-227` | **Holds (Level 4)**: Python check confirmed 154 `RV_fun` indices and error catalogs with 0 mismatches/duplicates; `cubrid delvoldb -S --bad-option` and extra arg printed usage and exited `1`. |

---

## Pre-existing / non-blocking observations

- **`F4` (P3, tracked in [CBRD-28849](https://jira.cubrid.org/browse/CBRD-28849)):** Unchanged SA-mode `dwb_synchronize` behavior; not a blocker for this PR.
- **Pre-existing double decrement in `disk_add_volume` (`src/storage/disk_manager.c:2501,2566` vs `disk_rv_undo_format:1452`):** During recovery (`!LOG_ISRESTARTED()`), if `disk_add_volume` fails after logging `RVDK_FORMAT` undo, `log_sysop_abort` -> `disk_rv_undo_format` calls `disk_cache_remove_volume` (`nvols_perm--`) and `disk_add_volume`'s `exit:` block decrements `nvols_perm--` a second time. Verified identical in base `60f8fbe6a6`; pre-existing, not attributed to this PR.

---

## Checks run and coverage limits

- **Build & install:** `just build` (debug_gcc, 1661/1661 targets) + `cmake --install` into an isolated scratch prefix: PASS.
- **Static checks (`cubrid-static-check 60f8fbe6a6 0972ac60b5`):** `cppcheck` 0 new, `PMD CPD` 0 new, `lizard` 1 flagged (`delvoldb`, pre-existing in earlier snapshots), `clang-tidy` incomplete (exit 1 due to `writeset_types.hpp` missing from the `.lsp` compile database).
- **Mechanical index/catalog check:** Python check over `recovery.h`, `recovery.c`, `error_code.h`, `msg/{en_US,ko_KR}.utf8/cubrid.msg`: PASS (0 mismatches/duplicates).
- **CLI usage probe (`delvoldb -S --bad-option`, extra arg, `--help`):** PASS (prints `delvoldb` usage, exits `1`).
- **Gdb `restoredb` exclusion probe:** PASS (`nvols_perm: 2 -> 1`, `vols[1].purpose: 0 -> 2` before `log_recovery_abort_all_atomic_sysops`; `restoredb` rc=0, `checkdb` rc=0).
- **Author shell testcase (`cbrd_26249.sh` at `ecc1a2f980` with minimal `init.sh` shim):** **52 OK, 0 NOK** (exit `0`).
- **Defect probes:** `F5` (`RCV-1`) reproduced naturally to `SIGABRT` (`probe_rcv1.txt`, Level 5); `F6` (`RCV-2`) reproduced with gdb fault injection (`probe_rcv2.txt`, Level 4).
- **Limits:** No release build executed locally (`F5`/`F6` release impact is Level 3 source analysis); `gha-ci` at `0972ac60b5` passed `build (debug)`, `build (release)`, `test_medium`, `test_sql`, `test_sql_by_cci`, and lint checks (`test_shell` failed on unrelated `cbrd_29180`/`_06_partition_extend` per PR comments, not independently re-analyzed here). **HA** role marked Not Applicable (no HA/replication/restoreslave code changed since `ea95832f84`).

## Budget accounting

- **Mode:** Bounded (no hard cap enforced; usage attribution across parallel host sessions unavailable).
- **Agents:** 2 read-only specialist reviewers (`Recovery Concurrency Reviewer` on `Gemini Neon (High)`, `Storage Systems Reviewer` on `Gemini Hydrogen (High)`) + coordinator build/replay/probes. Both specialists completed within assigned scope; coordinator verified `F5` and `F6` directly against the debug build.
- **Handoff:** [pr8544-delta6-handoff.md](pr8544-delta6-handoff.md).
