# `systems-boot` Delta Review — CUBRID/cubrid PR #8849 (CBRD-28268, Attempt 4)

## 1. Pinned Identity & Inspected Paths

- **Worktree**: `/home/vimkim/gh/cb/CBRD-28268-pr-8849` (verified clean, `HEAD == cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e`)
- **Base / Merge-base SHA (`origin/develop`)**: `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
- **Prior Head SHA (Attempt 3)**: `2bf8410e4f926b71293fc3af9af70ceccf0a95a3`
- **Pinned Head SHA (Attempt 4)**: `cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e`
- **Inspected artifacts & files at `cedfa7b46f`** (source-only; no build/tests executed):
  - `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-cedfa7b46f/delta.patch`
  - `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-cedfa7b46f/diff.patch`
  - `src/transaction/boot_sr.c`
  - `src/transaction/boot_cl.c`
  - `src/base/system_parameter.c`, `src/base/system_parameter.h`
  - `src/storage/storage_common.c`, `src/storage/storage_common.h`
  - `src/storage/heap_file.c`, `src/storage/slotted_page.c`
  - `src/transaction/log_manager.c`, `src/transaction/log_page_buffer.c`
  - `src/executables/util_sa.c`, `src/compat/db_admin.c`, `src/communication/network_interface_sr.cpp`
  - `src/thread/thread_manager.cpp`
  - `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`

---

## 2. Assessment of `F-01` / `F-02` / `F-03` Resolution

| Prior Finding | Status at `cedfa7b46f` | Evidence |
|---|---|---|
| **Attempt 1 `F-01`** (`createdb -r` letting `[common]` overwrite `[@dbname]` for `oos_trigger_threshold` inside `boot_remove_all_volumes()`) | **Resolved & Preserved** | `xboot_initialize_server()` calls `boot_load_new_db_parameters()` after `boot_remove_all_volumes()` (`src/transaction/boot_sr.c:1730-1734`), loading `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL)` (`boot_sr.c:5321`) so `[@dbname]` overrides `[common]` for both reloadable and non-reloadable parameters (`system_parameter.c:7163-7168`). Verified by `test_oos_trigger_threshold.sh:181-188`. |
| **Attempt 2 `F-02`** (`copydb -r` loading `[@dst_db]` inside `boot_remove_all_volumes()` and breaking `src_db` restart) | **Resolved & Preserved** | `boot_remove_all_volumes()` keeps `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)` (`src/transaction/boot_sr.c:5373`), so `xboot_copy()` -> `xboot_delete()` (`boot_sr.c:4328, 4894`) does not load `[@dst_db]` before `boot_restart_server(..., from_dbname, ...)` (`boot_sr.c:4334`). Verified by `test_oos_trigger_threshold.sh:218-237`. |
| **Attempt 3 `F-03`** (cross-page-size `createdb -r` reloading `[@dbname]` at the deleted old DB's page size after `boot_remove_all_volumes()`) | **Resolved** | `boot_load_new_db_parameters()` sets `db_set_page_size(db_pagesize, log_pagesize)` before `sysprm_load_and_init(client_credential->get_db_name(), NULL, SYSPRM_LOAD_ALL)` (`boot_sr.c:5316-5328`). Calling it **before** `boot_remove_all_volumes()` (`boot_sr.c:1716-1720`) validates all parameters at the new DB's page sizes while the old DB still exists; calling it **after** `boot_remove_all_volumes()` (`boot_sr.c:1730-1734`) restores the new DB's page sizes and reloads `[common]` + `[@dbname]` after `log_get_io_page_size()` (`boot_sr.c:5391`, `log_manager.c:9342-9353`) switched page sizes to the old DB's and reloaded `[common]` only. Verified by `test_oos_trigger_threshold.sh:190-216` (`4K -> 16K` succeeds, `16K -> 4K` aborts before removal). |

---

## 3. Answer to Shared Challenge Question

**Yes.** Adding `boot_load_new_db_parameters()` (`src/transaction/boot_sr.c:5316-5328`) and calling it both before (`boot_sr.c:1716`) and after (`boot_sr.c:1730`) `boot_remove_all_volumes()` in `xboot_initialize_server()` cleanly resolves Attempt 3 `F-03` while preserving the `F-01` and `F-02` fixes, with no PR-introduced regressions across any of the challenge dimensions:

1. **Calling `boot_load_new_db_parameters()` BEFORE `boot_remove_all_volumes()` (`boot_sr.c:1716`)**:
   - **No harmful global mutation**: Before entering `xboot_initialize_server()`, `boot_initialize_client()` has already called `boot_client_common()` -> `sysprm_load_and_init_client(db_name, NULL)` (`boot_cl.c:341`) and `(void) db_set_page_size(db_desired_pagesize, db_desired_log_page_size)` (`boot_cl.c:996`). Thus `IO_PAGESIZE`/`LOG_PAGESIZE` at `boot_sr.c:1716` are already `db_desired_pagesize`/`db_desired_log_page_size`. `boot_load_new_db_parameters()` re-applies `db_set_page_size` and runs `sysprm_load_and_init(db_name, NULL, SYSPRM_LOAD_ALL)` (`boot_sr.c:5319-5321`) so `prm_Def[]` entries are checked and scaled against the new DB's page sizes before any volume is deleted.
   - **`boot_remove_all_volumes()` / `log_get_io_page_size()` / `logpb_check_exist_any_volumes()`**: `boot_remove_all_volumes()` immediately calls `sysprm_load_and_init(NULL, NULL, SYSPRM_LOAD_ALL)` (`boot_sr.c:5373`) and then `log_get_io_page_size()` (`boot_sr.c:5391`), which reads the old DB's log header and switches `db_set_page_size` + `sysprm_reload_and_init(NULL, NULL)` (`log_manager.c:9342-9353`) when the old DB's page size differs. `logpb_check_exist_any_volumes()` (`boot_sr.c:1747`, `log_page_buffer.c:11405-11435`) checks file existence only and does not depend on `IO_PAGESIZE` or `prm_Def[]`.
   - **`exit_on_error` cleanup (`dir`, `dbtxt_vdes`)**: If `boot_load_new_db_parameters()` fails at either `boot_sr.c:1717` (before deletion) or `boot_sr.c:1731` (after deletion), it calls `er_set(ER_ERROR_SEVERITY, ARG_FILE_LINE, ER_BO_CANT_LOAD_SYSPRM, 0)` (`boot_sr.c:5323`, satisfying `boot_cl.c:1061` `assert(er_errid() != NO_ERROR)`) and jumps to `exit_on_error:` (`boot_sr.c:1930-1961`). `exit_on_error:` checks `if (dir) cfg_free_directory(dir);` (`1938-1941`) and `if (dbtxt_vdes != NULL_VOLDES) fileio_dismount(thread_p, dbtxt_vdes);` (`1943-1946`) *before* `boot_server_all_finalize(..., BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES)` (`1955`) and `cubthread::finalize()` (`1959`). Neither `dir` nor `dbtxt_vdes` is leaked or left locked. (`tran_index` is still `NULL_TRAN_INDEX` at both points.)

2. **`sysprm_load_and_init(..., false, SYSPRM_LOAD_ALL)` (`reload = false`) vs `sysprm_reload_and_init` (`reload = true`) & `force_value` preservation**:
   - **Why `reload = false` is required**: In `sysprm_load_and_init_internal()` (`system_parameter.c:6634-6646`) and `prm_load_by_section()` (`system_parameter.c:6989-6992`), `reload = true` (`sysprm_reload_and_init`) skips every parameter without `PRM_RELOADABLE`. Because `boot_remove_all_volumes()` ran `sysprm_load_and_init(NULL, NULL, SYSPRM_LOAD_ALL)` (`boot_sr.c:5373`), `[common]` overwrote non-reloadable parameters (notably `oos_trigger_threshold` at `system_parameter.c:5845`, `vacuum_log_block_pages`, `db_volume_size`, etc.). Calling `sysprm_reload_and_init` after `boot_remove_all_volumes()` would fail to restore `[@dbname]` for non-reloadable parameters, re-breaking `F-01`.
   - **No stale parameters from `[common]` or old page size**: Calling `sysprm_load_and_init(db_name, NULL, SYSPRM_LOAD_ALL)` (`reload = false`, `system_parameter.c:6858-6861`) after `boot_remove_all_volumes()` re-parses `[common]`, `[@db_name]`, `[standalone]` (`SA_MODE`), `[service]`, HA conf (`ha_mode != off`), and `CUBRID_*` env vars (`system_parameter.c:6708-6762`), overwriting **both** `PRM_RELOADABLE` (including all 9 `PRM_SIZE_UNIT | PRM_DIFFER_UNIT` parameters, all of which carry `PRM_RELOADABLE`) and non-`PRM_RELOADABLE` parameters at the new DB's `IO_PAGESIZE`/`LOG_PAGESIZE`. For any `PRM_RELOADABLE` parameter absent from `cubrid.conf` that `log_get_io_page_size()` -> `sysprm_reload_and_init(NULL, NULL)` touched, `sysprm_reload_and_init` reset it to default (`system_parameter.c:6640`), so no old-page-size-scaled value can remain stale.
   - **`force_value` preservation**: `createdb` sets `force_value` on `PRM_ID_PB_NBUFFERS` (`"1024"`), `PRM_ID_XASL_CACHE_MAX_ENTRIES` (`"-1"`), and `PRM_ID_SUPPLEMENTAL_LOG` (`"0"`) (`util_sa.c:728-730`). `sysprm_load_and_init_internal()` re-applies every `GET_PRM(i)->force_value` at the end (`system_parameter.c:6774-6780`), and `sysprm_set_value()` propagates `PRM_ID_PB_NBUFFERS` to its `PARAM_VALUE_SHARE` peer `PRM_ID_PAGE_BUFFER_SIZE` (`system_parameter.c:5897, 9932-9949`). Neither `boot_server_all_finalize(..., BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES)` nor `sysprm_final()` frees `force_value` (`system_parameter.c:10381-10414`).

3. **`db_set_page_size` edge cases in `boot_load_new_db_parameters()`**:
   - `boot_load_new_db_parameters()` ignores the return value `(void) db_set_page_size (db_pagesize, log_pagesize)` (`boot_sr.c:5319`), matching `boot_cl.c:996` and `boot_sr.c:1780`.
   - `xboot_initialize_server()` is `SA_MODE`-only (`sboot_initialize_server` in `network_interface_sr.cpp:4517-4520` aborts the client), reachable only from `createdb` -> `db_init()` -> `boot_initialize_client()`. `createdb` normalizes both `db_page_size` and `log_page_size` to `{4096, 8192, 16384}` via `make_valid_page_size()` (`util_sa.c:366-391, 529, 587`), and `db_init()` clamps to `[IO_MIN_PAGE_SIZE, IO_MAX_PAGE_SIZE]` (`db_admin.c:383-413`). Even if a C caller of `db_init()` passed a non-power-of-2 value inside `[4096, 16384]`, `db_set_page_size()` updates `db_Io_page_size`/`db_Log_page_size` via `find_valid_page_size()` (`storage_common.c:73-80`), matching `db_user_page_size_for_io_page_size()` at `boot_sr.c:1606`.

4. **`test_oos_trigger_threshold.sh` (`replace` & `copy`)**:
   - The added `4K -> 16K` and `16K -> 4K` cases (`test_oos_trigger_threshold.sh:190-216`) correctly assert: (a) replacement of a `4K` DB by a `16K` DB with `[common] oos_trigger_threshold=8192` and `[@oos_threshold_4k] index_scan_oid_buffer_size=256K` succeeds, accepts queries, and drops `t_keep`; (b) replacement of the `16K` DB by a `4K` DB with `[@oos_threshold_4k] index_scan_oid_buffer_size=256K` exits non-zero (`< 128`), reports `index_scan_oid_buffer_size` via `prm_report_bad_entry()` (`system_parameter.c:10359-10360`) on stderr (captured in `$work_dir/output`), and leaves the `16K` DB and its row `(16)` intact. Safe `set -euo pipefail` and `${work_dir:?}` cleanup are preserved.

### Clearly Separated Pre-Existing `origin/develop` Observations (Not PR Regressions)

- **Non-`db_overwrite` / `db == NULL` `createdb` path (`boot_sr.c:1606` vs `1716, 1730` vs `1780`)**: On a brand-new database (`db == NULL` in `databases.txt`, with or without `-r`), `boot_load_new_db_parameters()` is not called (`boot_sr.c:1691-1736` is skipped). `boot_sr.c:1606` still validates `oos_trigger_threshold` against `db_desired_pagesize`, whereas other page-size-dependent parameters (e.g., `[@newdb] index_scan_oid_buffer_size=256K` or `log_buffer_size=32M` on `--db-page-size=4K`) remain loaded/scaled at `IO_DEFAULT_PAGE_SIZE` (`16K`) from `util_sa.c:486` / `boot_cl.c:341` because neither `boot_cl.c:996` nor `boot_sr.c:1780` reloads `sysprm` after `db_set_page_size()`. This matches pre-existing `origin/develop` (`26c69b7c69`) behavior and is not introduced or worsened by PR #8849.
- **`[common]` holding a 16K-only `PRM_DIFFER_UNIT` value while replacing a `4K` DB**: If `[common]` (rather than `[@db]`) specifies e.g. `index_scan_oid_buffer_size=256K` when running `createdb -r --db-page-size=16K` over an old `4K` DB, `boot_remove_all_volumes()` -> `log_get_io_page_size()` switches to `4K` and calls `sysprm_reload_and_init(NULL, NULL)` (`log_manager.c:9349`), which emits a range error to stderr and falls back to `error_rem_allvols:` -> `logpb_delete(-1, ...)` (`boot_sr.c:5391-5398, 5459`), skipping temp-volume/LOB-temp-dir cleanup (`5441, 5446`) before `boot_sr.c:1730` reloads `[common]` at `16K` and completes creation. This exact fallback also existed on `origin/develop` (`26c69b7c69`) and in `deletedb` (`xboot_delete`).
- **Reverse-direction pre-check in `createdb`/`boot_client_common`**: Parameters valid only at `4K` and out of range at `16K` (e.g., `log_buffer_size=1M`, 64 pages at `16K` < `LOGPB_BUFFER_NPAGES_LOWER=128`) are rejected pre-existing at `util_sa.c:486` and `boot_cl.c:341` before `db_set_page_size`.

---

## 4. Candidate Findings

**None.** No confirmed `P0`–`P3` defect introduced by Attempt 4 (`cedfa7b46f`) or the cumulative PR diff (`26c69b7c69..cedfa7b46f`).

---

## 5. Cleared Risks & Rejected Hypotheses

- **Risk: `boot_load_new_db_parameters()` mutates `IO_PAGESIZE`/`LOG_PAGESIZE` or `prm_Def[]` before `boot_remove_all_volumes()` and breaks old-DB teardown** -> **Cleared.** `boot_cl.c:996` already sets `db_desired_pagesize`/`db_desired_log_page_size` prior to `xboot_initialize_server()`, and `boot_remove_all_volumes()` explicitly re-loads `[common]` (`boot_sr.c:5373`) and probes/switches to the old DB's page size via `log_get_io_page_size()` (`boot_sr.c:5391`).
- **Risk: `sysprm_load_and_init` (`reload = false`) leaves stale `[common]` or old-page-size values after `boot_remove_all_volumes()`** -> **Cleared.** All `[common]`, `[@db_name]`, `[standalone]`, `[service]`, HA, and env-var entries are re-parsed and re-scaled at the newly restored `IO_PAGESIZE`/`LOG_PAGESIZE`, and `log_get_io_page_size()`'s `sysprm_reload_and_init(NULL, NULL)` already resets `PRM_RELOADABLE` parameters not present in `cubrid.conf` to defaults. Switching to `sysprm_reload_and_init` (`reload = true`) would instead regress `F-01` by skipping non-`PRM_RELOADABLE` parameters like `oos_trigger_threshold`.
- **Risk: `createdb`'s `sysprm_set_force()` overrides (`PRM_ID_PB_NBUFFERS`, `PRM_ID_XASL_CACHE_MAX_ENTRIES`, `PRM_ID_SUPPLEMENTAL_LOG`) are lost on reload** -> **Cleared.** `sysprm_load_and_init_internal()` re-applies `force_value` at `system_parameter.c:6774-6780` and propagates `PRM_ID_PB_NBUFFERS` to `PRM_ID_PAGE_BUFFER_SIZE` via `PARAM_VALUE_SHARE`.
- **Risk: Failure in `boot_load_new_db_parameters()` leaks `dir` or `dbtxt_vdes` lock, or fails `er_errid()` assertions** -> **Cleared.** `boot_load_new_db_parameters()` sets `ER_BO_CANT_LOAD_SYSPRM` (`boot_sr.c:5323`), and `exit_on_error:` frees `dir` (`1938-1941`) and dismounts `dbtxt_vdes` (`1943-1946`) before server finalization.
- **Risk: `boot_server_status(BOOT_SERVER_UP)` inside `boot_remove_all_volumes()` (`boot_sr.c:5442`) diverts `sysprm_load_and_init()` into session parameter writes** -> **Cleared.** The `PRM_IS_FOR_SESSION(prm) && BO_IS_SERVER_RESTARTED()` branch (`system_parameter.c:9810`) is `#if defined(SERVER_MODE)`-only, and `xboot_initialize_server()` runs only in `SA_MODE` (`network_interface_sr.cpp:4517`).

---

## 6. Coverage Status

- **Scope**: 100% of `delta.patch` (`2bf8410e4f..cedfa7b46f`) and `diff.patch` (`26c69b7c69..cedfa7b46f`), plus full call chains across `util_sa.c`, `db_admin.c`, `boot_cl.c`, `boot_sr.c`, `system_parameter.c`, `storage_common.c`, `heap_file.c`, `slotted_page.c`, `log_manager.c`, `log_page_buffer.c`, `thread_manager.cpp`, and `unit_tests/oos/`.
- **Verification mode**: `source-only` (read-only static inspection; no build or `ctest` execution performed by this specialist).
