# Re-review of CUBRID/cubrid#8539 ([CBRD-26086]) at `dd7866c743`

- **Review date (`Asia/Seoul`):** `2026-12-28`
- **PR:** [CUBRID/cubrid#8539](https://github.com/CUBRID/cubrid/pull/8539) (`[CBRD-26086] Remove temporary volumes by scanning their directory at server start and stop`, author `hornetmj`, `hornetmj/cubrid:CBRD-26086-temp-vol-remove` → `develop`)
- **Jira:** [CBRD-26086](https://jira.cubrid.org/browse/CBRD-26086)
- **Pinned Snapshot:**
  - `base_sha` = `6a31cab206a2fc33b36c22c1681801bff8e3308e`
  - `merge_base_sha` = `6a31cab206a2fc33b36c22c1681801bff8e3308e`
  - `head_sha` = `dd7866c74321808af1b3e78b033bf75f4b0ca98b`
  - Comparison: `git diff --no-ext-diff --binary --full-index 6a31cab206a2fc33b36c22c1681801bff8e3308e dd7866c74321808af1b3e78b033bf75f4b0ca98b --` (5 files, `+432/-162`; patch SHA-256 `f9ed3c770229c982fed9f956812d4ac35c66e6feae740cfb996deec774f7799a`)
- **Prior review snapshots (preserved separately):** [pr8539-review.md](pr8539-review.md) (`101106d2ee`, 2026-11-24, `changes-required` on `F1`) and GitHub `APPROVED` review at `68075f0bc6` (2026-11-25).
- **Most consequential result:** All prior review comments (`@InChiJun`'s move of directory traversal into `file_io.c` at `97a83094f0`; `@vimkim`'s `F1` and `SS-2` fixes) and the subsequent updates in `3c58bf72a0` / `93f181bf48` (allowing link unlinking inside `crash_left_volid..32766` without opening, `ENOLCK` fallthrough on `F_GETLK`, and restricting server shutdown cleanup to `crash_left_volid..32766` from lowest volid up) are verified on the pinned `debug_gcc` build (`CUBRID 11.5.0.3764-dd7866c`). Zero blocking defects (`P0`/`P1`/`P2`) remain.

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed blocking defects (`P0`/`P1`/`P2`) | `0` |
| Non-blocking minor notes (`P4`/informational) | `1` deduplicated edge case (`SS-R1`/`F-SR-1`: dangling symlink at `_t32766`), plus `2` documented/pre-existing link-boundary notes (`F-SR-2`, `F-SR-3`) |
| Follow-up review required | **no** |
| Formal GitHub review event | `APPROVE` |
| Coverage | Complete for assigned scope (`Systems/Storage`, `Storage/Recovery/Lifecycle`); HA is not applicable (reason below). See [pr8539-coverage-dd7866c7.md](pr8539-coverage-dd7866c7.md). |

## Delta since prior `APPROVED` snapshot (`68075f0bc6` → `dd7866c743`)

1. **`97a83094f0` (`fileio` refactoring per `@InChiJun`):** Moved `<dirent.h>` directory scanning and `<db>_t<N>` name parsing out of `src/transaction/boot_sr.c` into `src/storage/file_io.c` (`fileio_find_volume_temp_ids`, `fileio_get_volume_temp_id_from_name`) and `src/storage/file_io.h`. `boot_remove_temp_volumes` passes callback `boot_remove_temp_volume_found` and falls back to iterating `LOG_MAX_DBVOLID` down to `boot_Db_parm->last_volid + 1` on `ER_IO_MOUNT_FAIL`.
2. **`3c58bf72a0` & `93f181bf48` (links, `ENOLCK`, and shutdown-range restriction):**
   - `disk_read_volume_file_type` (`src/storage/disk_manager.c:7308-7427`) now accepts `S_ISLNK` via `lstat`, resolves target `(st_dev, st_ino)` via `stat` (falling back to `link_stat` on dangling symlinks), checks `disk_Cache->nvols_perm` **before** returning `NO_ERROR` (`false, false`) for `S_ISLNK || st_nlink != 1`, and never opens symlinks or multi-hard-link files. Inside `crash_left_volid..32766`, links (`cp -al` snapshots or symlinks) are unlinked by name without releasing `_lgat` locks; outside that range, links are preserved.
   - `fcntl(vol_fd, F_GETLK, &lock)` checks `== 0 && lock.l_type != F_UNLCK` (`disk_manager.c:7395`) so lockless filesystems (`ENOLCK`/`EOPNOTSUPP`) fall through to header inspection.
   - `boot_remove_temp_volumes` (`src/transaction/boot_sr.c:1178-1187`) handles `BO_IS_SERVER_RESTARTED()` (shutdown) by iterating only `crash_left_volid..LOG_MAX_DBVOLID` from lowest to highest without scanning the directory, protecting lower-volid temporary volumes of another cloned DB (same `db_creation`) sharing `temp_volume_path` and keeping leftover names contiguous from `32766` down if shutdown crashes mid-loop.

## Confirmed findings

None (`0` `P0`, `0` `P1`, `0` `P2`, `0` `P3`).

## Non-blocking minor findings & unverified/boundary notes

### `SS-R1` / `F-SR-1` (P4, non-blocking): Dangling symlink at `<db>_t32766` stops `boot_get_temp_volid_left_by_crash` (`stat()` → `ENOENT`)

- **Location:** [`src/transaction/boot_sr.c#L1060`](https://github.com/CUBRID/cubrid/blob/dd7866c74321808af1b3e78b033bf75f4b0ca98b/src/transaction/boot_sr.c#L1060) (`boot_get_temp_volid_left_by_crash`), interacting with `boot_remove_temp_volume_file` (`boot_sr.c:1096,1112`).
- **Mechanism:** `boot_get_temp_volid_left_by_crash` checks `stat (temp_vol_fullname, &stat_buffer) != 0 && errno == ENOENT`. On a dangling symlink at `<db>_t32766`, `stat()` follows the link and returns `ENOENT`, leaving `crash_left_volid = 32767`. Consequently, `boot_remove_temp_volume_file` leaves the dangling symlink (and any headerless/hard-linked temp file below it) untouched at startup.
- **Coordinator replay (Level 5, `debug_gcc` `dd7866c743`):** In `t9dang` (`TEST 9`), creating dangling symlink `t9dang_t32766 -> nonexistent_target` before crash-restart left `t9dang_t32766` in place after `cubrid server start t9dang`. Subsequent `cubrid addvoldb -t temp -p temp --db-volume-size=32M -C t9dang` returned `rc=0` when the target parent directory (`dbs/t9dang/`) existed, but left a `0`-byte orphan file `nonexistent_target` via `fileio_create` (`O_RDWR | O_CREAT`). Reviewer C probes (`link_probe.c`, `adversarial_links_probe.cpp`, Level 4) confirm that if the dangling symlink points into a nonexistent or unwritable directory, `addvoldb -t temp` fails with `ENOENT` / `EACCES` (`ER_BO_CANNOT_CREATE_VOL`).
- **Attribution & impact:** Non-blocking `P4`. Pre-existing `develop` (`fileio_is_volume_exist` opening with `O_RDONLY`) also stopped on `ENOENT` for dangling symlinks, and triggering requires an external dangling symlink named `<db>_t32766` in `temp_volume_path`. Optional cleanup: use `lstat` instead of `stat` at `boot_sr.c:1060`.

### Boundary / informational notes (pre-existing or documented trade-offs)

1. **`F-SR-2` (P4, informational):** An unmounted permanent volume of *another* DB named `<db>_t32766` inside `crash_left_volid..32766` that is a symlink (`S_ISLNK`) or hard link (`st_nlink >= 2`) bypasses header inspection in `disk_read_volume_file_type` (`disk_manager.c:7355`) and is unlinked from `<db>`'s directory at startup (target inode / snapshot copy survives). Base also deleted all `<db>_t32766` unconditionally; this PR protects regular `st_nlink == 1` permanent volumes and all links outside `crash_left_volid..32766`.
2. **`F-SR-3` (P4, informational):** Startup cleanup removes files in `readdir()` order (and top-down in the fallback loop at `boot_sr.c:1195`). A crash mid-startup after deleting `_t32766` above a `cp -al` hard-linked (`st_nlink >= 2`) or headerless `_t32765` leaves `_t32765` below a gap, blocking a second `addvoldb -t temp` (`ER_BO_VOLUME_EXISTS`). Base had the same top-down hazard for headerless files.
3. **`SR-N1` & `SR-I1` (informational):** In `deletedb` (`boot_remove_all_volumes`), `log_restart_emergency` returns `void`; if `_lgat` fails to mount, `db_creation` stays `0`, so gap temp volumes fail `is_own_temporary` while contiguous `crash_left_volid..32766` are still cleaned. `disk_read_volume_file_type:7344` assumes `disk_Cache != NULL` and contiguous permanent volids `0..nvols_perm - 1` (true at all 3 call sites).
4. **`SR-OLD-1` (pre-existing defect outside PR scope):** In `xboot_initialize_server` (`boot_sr.c:1738`), `createdb -r -F /new/dir mydb` passes `original_namebuf` to `boot_remove_all_volumes`, while `boot_remove_temp_volumes` reads `boot_Db_full_name` (`/new/dir/mydb`). Unchanged from `develop`.

## Safety facts and effects outside the diff

| Safety fact | Owner | Evidence | Level | Result |
|---|---|---|---|---|
| `fileio_get_volume_temp_id_from_name` accepts exact `fileio_make_volume_temp_name` (`%03d`) with `last_perm_volid < volid <= 32766` | Systems/Storage | `file_io.c:5715-5743`; `name_filter_probe.cpp` (32 boundary cases + `PATH_MAX` long dbname) | 4 | Holds |
| `fileio_find_volume_temp_ids` handles `"" -> "/"`, `ENOENT`, `chmod 0300`, `errno` clobbering in `fun`, and compiles in `cubridcs`/`cubridsa`/`cubrid` | Systems/Storage, Coordinator | `file_io.c:5760-5806`; `name_filter_probe.cpp`; full `debug_gcc` build (`build_rc=0`); `TEST 8` (`chmod 300` fallback) | 4–5 | Holds |
| Headerless `<db>_t<N>` outside `crash_left_volid..32766` (e.g. another DB formatting) & permanent `<db>_t500` survive stop and crash-restart (`F1` fix) | Storage/Recovery, Coordinator | `TEST 2` (`t2perm`: `_t500` + headerless `_t100` kept, `checkdb -S` rc=0, headerless `_t32766` removed on crash-restart) | 5 | Holds |
| Symlinks and `st_nlink != 1` hard links to `_lgat` never drop `_lgat`'s `fcntl` lock (`SS-2` fix + `3c58bf72a0`) | both, Coordinator | `TEST 4` (`t4lgat`: `_t100` symlink, `_t200` hard link, `_t32766` hard link -> `_lgat`; `/proc/locks` lock held after stop & crash-restart); `fcntl_probe.c` | 5 | Holds |
| `cp -al` hard links (`st_nlink == 2`) & symlinks inside `crash_left_volid..32766` unlink cleanly without touching target/snapshot, allowing `addvoldb -t temp` | Systems/Storage, Coordinator | `TEST 3` (`t3link`: hard link at stop & crash-restart, symlink at crash-restart; target preserved, `addvoldb -t temp` rc=0) | 5 | Holds |
| `fcntl(O_RDONLY, F_GETLK, F_WRLCK)` detects external locks (`F_WRLCK`/`F_RDLCK`) and falls through on `ENOLCK` (`LD_PRELOAD`) | Systems/Storage, Coordinator | `TEST 7` (`t7lock`: Python `LOCK_EX` kept `_t32766` with `ER_IO_MOUNT_FAIL`; `nolock.so` `ENOLCK` removed `_t32766` by header); `fcntl_probe.c` | 5 | Holds |
| Shutdown (`BO_IS_SERVER_RESTARTED()`) cleans only `temp_last_volid..32766` lowest-to-highest and preserves lower-volid cloned DB temp volumes (`db_creation` equal) | Storage/Recovery, Coordinator | `TEST 5` (`t5clone`: `_t32000` copy preserved on stop, cleaned on crash-restart); `TEST 6` (`t6order`: destroy order `32764 32765 32766`) | 5 | Holds |
| `VOLID` (`int16_t`) loop `volid <= LOG_MAX_DBVOLID (32766)` has no signed overflow under C++17 | Storage/Recovery | `include/system.h:127`, `storage_common.h:52,70`, `log_volids.hpp:34`; `volid_overflow_probe.cpp` | 4 | Holds |
| Gap cleanup & `deletedb` gap cleanup work end-to-end | Coordinator | `TEST 1` (`t1gap`: `_t32766` removed after SIGKILL, restart cleans `_t32765`, 2x `addvoldb -t temp` rc=0); `TEST 8` (`t8del`: `deletedb` removes `_t32765`) | 5 | Holds |
| HA: temp volume add/remove and `boot_Db_parm->temp_*` emit no WAL and are unreplicated | Storage/Recovery | `disk_manager.c:568-578,719-747,2524-2527`; `boot_sr.c:6694-6756` | 2–3 | Not applicable |

## Coverage and verification

See [pr8539-coverage-dd7866c7.md](pr8539-coverage-dd7866c7.md).

**Checks run on pinned `dd7866c743` (`debug_gcc`, `CUBRID 11.5.0.3764-dd7866c`, port `47319`, isolated `CUBRID` root):**

| Check | Result | Notes |
|---|---|---|
| `just configure-build-and-install` (`debug_gcc`) | **pass** (`rc=0`) | Builds `cubrid`, `cubridsa`, `cubridcs` (verified `file_io.c` builds in all 3 modes). |
| `cubrid-static-check 6a31cab206 dd7866c743` | **cleared** | `cppcheck`: 0, `CPD`: 0, `clang-tidy`: 3 leads (`disk_manager.c:7344`, `7414`; `file_io.c:5730`) all verified false positives; `disk_read_volume_file_type` CCN 28 is linear early-return guards. |
| Isolated 9-scenario runtime suite (`run_all.sh`) | **pass** (`rc=0`) | Tests 1–8 passed; Test 9 observed dangling symlink behavior matching `SS-R1`/`F-SR-1`. Note: `deletedb` uses pre-existing `sysprm_load_and_init(NULL, ...)` so `[@db]` sections are not read by `deletedb` (verified `deletedb` gap on default path `t8del`). |
| Specialist probes (`fcntl_probe`, `name_filter_probe`, `link_probe`, `volid_overflow_probe`, `adversarial_links_probe`) | **pass** (`rc=0`) | All executed independently by specialist reviewers. |

**Not run in this delta pass:** release `-Werror` build (reported passing by author in PR), TDE-encrypted permname run, Windows build (`file_io.c` uses existing `<dirent.h>` POSIX pattern).

**PR movement check:** Base (`6a31cab206a2fc33b36c22c1681801bff8e3308e`) and head (`dd7866c74321808af1b3e78b033bf75f4b0ca98b`) remained unchanged through finalization.

## Budget accounting

- **Mode:** Bounded default; no user-supplied absolute ceiling and no harness-enforced hard cap (overshoot possible, disclosed).
- **Agents:** 2 parallel specialist reviewers (`Systems Storage Reviewer` on `Gemini Hydrogen (High)` and `Storage Recovery Reviewer` on `Gemini Neon (High)`) + coordinator build, static check, and 9-scenario runtime suite. Both reviewers completed within their bounded <15-minute targets with 0 retries.
- **Usage telemetry:** Per-subagent token usage unavailable from harness telemetry (disclosed).

## Local run archive provenance

Raw logs, patch, static-check report, runtime scripts, and reviewer outputs are archived locally outside Git at `/tmp/cubrid-pr-8539-rereview-dd7866c7/`.
