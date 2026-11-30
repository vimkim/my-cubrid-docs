# `storage-oos-recovery` Specialist Delta Review — PR #8849 (Attempt 4)

## 1. Pinned Identity & Inspected Paths

- **Repository / Worktree**: `/home/vimkim/gh/cb/CBRD-28268-pr-8849`
- **Base / Merge-base SHA (`origin/develop`)**: `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
- **Prior Head SHA (Attempt 3)**: `2bf8410e4f926b71293fc3af9af70ceccf0a95a3`
- **Pinned Head SHA (Attempt 4)**: `cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e` (verified via `git rev-parse HEAD`)
- **Patches Inspected**:
  - `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-cedfa7b46f/delta.patch` (`2bf8410e4f..cedfa7b46f`)
  - `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-cedfa7b46f/diff.patch` (`26c69b7c69..cedfa7b46f`)
- **Source Files Inspected at `cedfa7b46f`**:
  - `src/transaction/boot_sr.c`
  - `src/transaction/boot_cl.c`
  - `src/transaction/log_manager.c`
  - `src/storage/storage_common.c`
  - `src/storage/heap_file.c`
  - `src/storage/slotted_page.c`
  - `src/base/system_parameter.c`
  - `src/executables/util_sa.c`
  - `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`
  - `unit_tests/oos/CMakeLists.txt` (via `diff.patch`)

---

## 2. Assessment of `F-01`/`F-02`/`F-03` Resolution & Concurrency/Recovery/HA Reconfirmation

### `F-01` & `F-02` Preservation
- **`F-01` (pre-destructive `oos_trigger_threshold` check against new page size)**: Preserved. `xboot_initialize_server()` still calls `heap_oos_check_trigger_threshold_for_page_size (db_desired_pagesize)` at `src/transaction/boot_sr.c:1606` before checking `databases.txt` or deleting any replaced database, backed by `db_user_page_size_for_io_page_size()` (`src/storage/storage_common.c:95-98`), `spage_max_record_size_for_page_size()` (`src/storage/slotted_page.c:854-857`), and `heap_max_slotted_reclength_for_page_size()` / `heap_oos_auto_inline_target_size_for_page_size()` (`src/storage/heap_file.c:3968-3973, 14283-14299, 14324-14336`). `heap_oos_inline_target_size()` (`src/storage/heap_file.c:14347-14356`) still forces system classes to use `heap_oos_auto_inline_target_size()`, and `boot_restart_server()` (`src/transaction/boot_sr.c:2338-2345`) still skips `heap_oos_check_trigger_threshold()` when `from_backup != false` (`restoredb`).
- **`F-02` (`[@db_name]` reload after `boot_remove_all_volumes()` and `copydb -r` / `deletedb` isolation)**: Preserved. `boot_remove_all_volumes()` (`src/transaction/boot_sr.c:5373, 5391`) continues to load `[common]` (`db_name == NULL`) and switch to the old DB's page size via `log_get_io_page_size()`. `xboot_initialize_server()` now calls `boot_load_new_db_parameters (client_credential, db_desired_pagesize, db_desired_log_page_size)` after `boot_remove_all_volumes()` (`src/transaction/boot_sr.c:1730`), reloading `[common]` + `[@db_name]` at the new DB's page sizes. `xboot_copy()` (`src/transaction/boot_sr.c:4328-4334`) and `xboot_delete()` (`src/transaction/boot_sr.c:4763-4894`) are untouched and continue to reload `from_dbname` during `boot_restart_server()`.

### `F-03` Resolution (Attempt 3 -> Attempt 4)
- `boot_load_new_db_parameters()` (`src/transaction/boot_sr.c:5315-5328`) calls `(void) db_set_page_size (db_pagesize, log_pagesize);` followed by `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL)`.
- Calling it **before** `boot_remove_all_volumes()` (`src/transaction/boot_sr.c:1716-1720`) validates all size/unit-scaled `cubrid.conf` parameters (such as `index_scan_oid_buffer_size=256K` on `4K` pages) against `db_desired_pagesize` and `db_desired_log_page_size` before removing the old database.
- Calling it **after** `boot_remove_all_volumes()` (`src/transaction/boot_sr.c:1730-1734`) restores `(db_desired_pagesize, db_desired_log_page_size)` and recalculates all `cubrid.conf` parameters (both `[common]` and `[@db_name]`, and both `IO_PAGESIZE`- and `LOG_PAGESIZE`-scaled parameters) after `boot_remove_all_volumes()` / `log_get_io_page_size()` switched page sizes to the old DB and reloaded `[common]` only.

### Concurrency, Recovery, and HA Reconfirmation (`2bf8410e4f..cedfa7b46f`)
- **Concurrency**: Non-applicable. `xboot_initialize_server()` runs offline/single-threaded while holding the write lock on `databases.txt` (`src/transaction/boot_sr.c:1669`).
- **Recovery**: Non-applicable. No WAL, redo/undo/postpone, checkpoint, or OOS reclaim logic changed. The only interaction is `boot_remove_all_volumes()` calling `log_get_io_page_size()` and `log_restart_emergency()` (`src/transaction/boot_sr.c:5391, 5439`) to tear down the replaced database before `boot_load_new_db_parameters()` restores the new DB's page sizes and parameters for `boot_create_all_volumes()`.
- **HA**: Non-applicable. No HA protocol, log applier, or replication state changed; `SA_MODE` `prm_tune_parameters()` (`src/base/system_parameter.c:10640-10646`) remains idempotent across reloads.

---

## 3. Answer to Shared Challenge Question

**Yes.** Adding `boot_load_new_db_parameters()` (`src/transaction/boot_sr.c:5315-5328`) and calling it both before (`boot_sr.c:1716`) and after (`boot_sr.c:1730`) `boot_remove_all_volumes()` cleanly resolves Attempt 3 `F-03` while preserving `F-01` and `F-02`, with none of the suspected hazards:

1. **`sysprm_load_and_init` vs `sysprm_reload_and_init` (stale-parameter / `log_get_io_page_size()` interaction)**:
   - Using `sysprm_load_and_init (..., NULL, SYSPRM_LOAD_ALL)` (`reload = false`, `src/base/system_parameter.c:6858-6861`) rather than `sysprm_reload_and_init` (`reload = true`, `system_parameter.c:6885-6888`) is **required** because `prm_load_by_section()` (`system_parameter.c:6989-6992`) skips non-reloadable parameters when `reload == true` (`if (reload && !PRM_IS_RELOADABLE (prm)) continue;`). `PRM_ID_OOS_TRIGGER_THRESHOLD` lacks `PRM_RELOADABLE` (`system_parameter.c:5843-5845`), so `sysprm_reload_and_init` would fail to restore `[@db_name]`'s `oos_trigger_threshold` after `boot_remove_all_volumes()` (`boot_sr.c:5373`) overwrote it from `[common]`.
   - For `[common]`-only `PRM_DIFFER_UNIT | PRM_SIZE_UNIT` parameters (all 9 in `prm_Def[]`: `PRM_ID_SORT_BUFFER_SIZE`, `PRM_ID_PAGE_BUFFER_SIZE`, `PRM_ID_BT_OID_BUFFER_SIZE`, `PRM_ID_LOG_BUFFER_SIZE`, `PRM_ID_LOG_CHECKPOINT_SIZE`, `PRM_ID_INDEX_SCAN_KEY_BUFFER_SIZE`, `PRM_ID_MAX_FLUSH_SIZE_PER_SECOND`, `PRM_ID_PB_SYNC_ON_FLUSH_SIZE`, `PRM_ID_INDEX_BUILD_BUFFER_SIZE` at `system_parameter.c:1209, 1242, 1298, 1409, 1431, 1772, 1916, 1940, 5237`), every one has `PRM_RELOADABLE`. Inside `log_get_io_page_size()` (`src/transaction/log_manager.c:9340-9353`), `sysprm_reload_and_init (NULL, NULL)` resets them to defaults and re-parses `[common]` at the old DB's page size; any parameter *present* in `[common]` is then re-parsed by `prm_load_by_section (ini, "common", ...)` (`system_parameter.c:7163`) inside `boot_load_new_db_parameters()` (`boot_sr.c:1730`) and recalculated via `prm_set()` -> `PRM_ADJUST_FOR_SET_*` at the new `(db_pagesize, log_pagesize)` (updating both the parameter and its `PARAM_VALUE_SHARE` page-count partner at `system_parameter.c:5896-5906, 9932-9948`). Any parameter *absent* from `cubrid.conf` was reset to its page-independent `default_value` during `sysprm_reload_and_init` (`system_parameter.c:6638-6644`) and remains at default.
2. **`db_set_page_size` edge case**:
   - `createdb` (`src/executables/util_sa.c:529, 587`) normalizes both `db_page_size` and `log_page_size` via `make_valid_page_size()` (`util_sa.c:366-391`) to powers of two in `[IO_MIN_PAGE_SIZE, IO_MAX_PAGE_SIZE]` (`4K..16K`), and `boot_initialize_client()` (`src/transaction/boot_cl.c:996`) as well as `boot_sr.c:1780` already invoke `(void) db_set_page_size (db_desired_pagesize, db_desired_log_page_size)`. Ignoring the return value in `boot_load_new_db_parameters()` (`boot_sr.c:5319`) matches `boot_sr.c:1780` and `boot_cl.c:996`, and `db_set_page_size()` (`src/storage/storage_common.c:64-83`) sets `db_Io_page_size`, `db_User_page_size` (via `db_user_page_size_for_io_page_size()`), and `db_Log_page_size` identically.
3. **`exit_on_error` cleanup (`dir`, `dbtxt_vdes`)**:
   - Both `goto exit_on_error;` paths (`boot_sr.c:1719` before `boot_remove_all_volumes` and `boot_sr.c:1733` after `boot_remove_all_volumes`) occur before `dir` is freed and `dbtxt_vdes` is dismounted at `boot_sr.c:1738-1744`. At `exit_on_error:` (`boot_sr.c:1938-1946`), `if (dir) cfg_free_directory (dir);` and `if (dbtxt_vdes != NULL_VOLDES) fileio_dismount (thread_p, dbtxt_vdes);` release both cleanly. `boot_load_new_db_parameters()` sets `ER_BO_CANT_LOAD_SYSPRM` (`boot_sr.c:5323`), satisfying `boot_initialize_client()`'s `assert (er_errid () != NO_ERROR)` (`src/transaction/boot_cl.c:1061`).
4. **`force_value` loss**:
   - `createdb` calls `sysprm_set_force()` for `PRM_ID_PB_NBUFFERS` (`"1024"`), `PRM_ID_XASL_CACHE_MAX_ENTRIES` (`"-1"`), and `PRM_ID_SUPPLEMENTAL_LOG` (`"0"`) (`src/executables/util_sa.c:728-730`). Neither `sysprm_load_and_init_internal()` nor `prm_set_default()` frees `prm->force_value`, and `sysprm_load_and_init_internal()` re-applies `GET_PRM (i)->force_value` via `prm_set(..., false)` at `src/base/system_parameter.c:6774-6780` on every call. Thus `force_value` overrides are preserved after both `boot_load_new_db_parameters()` calls.
5. **`test_oos_trigger_threshold.sh` correctness**:
   - In `unit_tests/oos/scripts/test_oos_trigger_threshold.sh:190-215`:
     - Replacing 4K -> 16K with `[common] oos_trigger_threshold=8192` and `[@oos_threshold_4k] index_scan_oid_buffer_size=256K` (`256K / 16K = 16.0f`, valid upper bound of `PRM_ID_BT_OID_BUFFER_SIZE` at `system_parameter.c:1303`) succeeds, verifies `t_keep` is gone (`^ +0 *$`), and creates `t_keep` with row `16`.
     - Replacing 16K -> 4K with `[@oos_threshold_4k] index_scan_oid_buffer_size=256K` (`256K / 4K = 64.0f > 16.0f`) fails cleanly (`0 < rc < 128`), prints `index_scan_oid_buffer_size` to stderr (`prm_report_bad_entry` at `system_parameter.c:10330, 10360`), and leaves the 16K database intact so `query oos_threshold_4k 'select a from t_keep'` still opens under `index_scan_oid_buffer_size=256K` (valid for 16K) and returns `16`.

---

## 4. Candidate Findings

None (no new confirmed `P0`–`P3` defect in `2bf8410e4f..cedfa7b46f` or regressed in `26c69b7c69..cedfa7b46f`).

---

## 5. Cleared Risks & Rejected Hypotheses

- **Hypothesis: `sysprm_load_and_init(..., SYSPRM_LOAD_ALL)` after `log_get_io_page_size()` leaves `[common]`-only `PRM_DIFFER_UNIT | PRM_SIZE_UNIT` parameters scaled to the old DB's page size.**
  - *Cleared*: Every parameter defined in `[common]` (or `[standalone]`/`[service]`/`[@db_name]`) is re-parsed and converted via `prm_set()` at the new `(db_pagesize, log_pagesize)` (`system_parameter.c:6708, 7163-7180`), and any parameter absent from `cubrid.conf` was already reset to its page-independent default by `sysprm_reload_and_init()` inside `log_get_io_page_size()` (`log_manager.c:9349`, `system_parameter.c:6634-6646`) because all 9 `PRM_DIFFER_UNIT | PRM_SIZE_UNIT` parameters have `PRM_RELOADABLE`.
- **Hypothesis: `boot_load_new_db_parameters()` should have used `sysprm_reload_and_init()`.**
  - *Rejected*: `sysprm_reload_and_init()` sets `reload = true`, which causes `prm_load_by_section()` (`system_parameter.c:6989-6992`) to skip non-reloadable parameters like `PRM_ID_OOS_TRIGGER_THRESHOLD`, breaking `[@db_name]` override restoration after `boot_remove_all_volumes()`.
- **Hypothesis: `query oos_threshold_4k 'select a from t_keep'` at `test_oos_trigger_threshold.sh:214` fails because `index_scan_oid_buffer_size=256K` is still in `$CUBRID_CONF_FILE`.**
  - *Cleared*: Because the 16K -> 4K `createdb -r` stopped before removing the 16K database, `oos_threshold_4k` remains a 16K database for which `256K` (`16.0f` pages) is valid.
- **Note on pre-existing non-`-r` `createdb` (`origin/develop` baseline, out of scope)**: In `createdb` without `-r` when the DB does not exist in `databases.txt`, `boot_cl.c:990` validates `cubrid.conf` at default `16K` before `boot_cl.c:996` calls `db_set_page_size()`, and `boot_sr.c:1716` is only entered when `db != NULL && db_overwrite`. This is pre-existing `origin/develop` behavior and involves no destructive overwrite.

---

## 6. Coverage Status

- **Mode**: `source-only` (read-only static inspection of `delta.patch`, `diff.patch`, and all named source/script files at pinned commit `cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e`).
- **Build / Runtime execution**: Skipped (`source-only` specialist review; no binaries built or `ctest` / `test_oos_trigger_threshold.sh` executed in this agent).
