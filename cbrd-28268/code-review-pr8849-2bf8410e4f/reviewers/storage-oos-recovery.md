# Specialist Review Report — `storage-oos-recovery` (PR #8849 / CBRD-28268, Attempt 3)

## 1. Pinned Identity & Inspected Paths
- **Repository**: `CUBRID/cubrid` (`/home/vimkim/gh/cb/CBRD-28268-pr-8849`, clean working tree)
- **Base / Merge-base SHA (`origin/develop`)**: `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
- **Prior Reviewed Head (Attempt 2)**: `4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`
- **Current Pinned Head (Attempt 3)**: `2bf8410e4f926b71293fc3af9af70ceccf0a95a3` (verified via `git rev-parse HEAD`)
- **Inspected Artifacts & Source Paths**:
  - `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-2bf8410e4f/diff.patch`
  - `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-2bf8410e4f/delta.patch`
  - `src/transaction/boot_sr.c` (`xboot_initialize_server`, `boot_restart_server`, `xboot_copy`, `xboot_delete`, `boot_create_all_volumes`, `boot_remove_all_volumes`)
  - `src/transaction/boot_cl.c` (`boot_client_common`, `boot_initialize_client`)
  - `src/transaction/log_manager.c` (`log_initialize`, `log_get_io_page_size`)
  - `src/transaction/log_page_buffer.c` (`logpb_initialize_pool`, `logpb_check_exist_any_volumes`)
  - `src/base/system_parameter.c` (`sysprm_load_and_init_internal`, `prm_read_and_parse_ini_file`, `prm_size_to_io_pages`, `prm_size_to_log_pages`, `prm_check_range`, `prm_tune_parameters`, `prm_Def[]`)
  - `src/storage/heap_file.c` (`heap_oos_check_trigger_threshold`, `heap_oos_check_trigger_threshold_for_page_size`)
  - `src/storage/storage_common.c`, `src/storage/storage_common.h`
  - `src/compat/db_admin.c` (`db_init_ex`), `src/executables/util_sa.c` (`createdb`, `copydb`)
  - `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`

---

## 2. Assessment of `F-01` & `F-02` Resolution and Concurrency/Recovery/HA Reconfirmation

### `F-01` (`createdb -r` with `[common]` + `[@dbname]`)
- **Status**: Resolved for `oos_trigger_threshold`, **with a residual page-size-dependent `sysprm` scaling/range-check defect (`F-03`)**.
- **Trace**:
  1. `boot_initialize_client` (`boot_cl.c:990-996`) loads `[common]` + `[@db_name]` via `boot_client_common` (`boot_cl.c:341`) and calls `db_set_page_size (db_desired_pagesize, db_desired_log_page_size)`.
  2. `xboot_initialize_server` (`boot_sr.c:1604`) runs `heap_oos_check_trigger_threshold_for_page_size (db_desired_pagesize)` before removing any existing DB.
  3. If `db_overwrite == true`, `boot_remove_all_volumes` (`boot_sr.c:1713`) deletes the old volumes and reloads `[common]` via `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)` (`boot_sr.c:5340`) and possibly `sysprm_reload_and_init (NULL, NULL)` inside `log_get_io_page_size` (`log_manager.c:9349`).
  4. `boot_sr.c:1721` then calls `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL)`, restoring `[@db_name]` overrides over `[common]`.
  5. `boot_sr.c:1771` sets `db_set_page_size (db_desired_pagesize, db_desired_log_page_size)`, and `boot_create_all_volumes` (`boot_sr.c:5027`) validates `heap_oos_check_trigger_threshold ()`. Because `PRM_ID_OOS_TRIGGER_THRESHOLD` (`system_parameter.c:5843-5854`) is a plain `PRM_BIGINT` without `PRM_DIFFERENT_UNIT`, `oos_trigger_threshold` itself is unaffected by `IO_PAGESIZE` at `boot_sr.c:1721` (see `F-03` for the parameters that are affected).

### `F-02` (`copydb -r` with `[@dst_db]`)
- **Status**: **Resolved.**
- **Trace**:
  1. `xboot_copy` (`boot_sr.c:4317-4325`) shuts down the source DB, calls `xboot_delete (new_db_name, true, BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES)`, and restarts `from_dbname` via `boot_restart_server`.
  2. `xboot_delete` (`boot_sr.c:4776, 4885`) calls `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)` and then `boot_remove_all_volumes`.
  3. Attempt 3 reverted `boot_remove_all_volumes` (`boot_sr.c:5340`) back to `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)`. Neither `xboot_delete` nor `boot_remove_all_volumes` loads `[@new_db_name]` anymore, so `[@dst_db]` can no longer overwrite `[common]`/`[@src_db]` before `boot_restart_server` restarts `from_dbname`.
  4. (Pre-existing note, unchanged from `origin/develop`: in `SA_MODE`, `boot_restart_server` at `boot_sr.c:2048` guards `sysprm_load_and_init (db_name, ...)` with `#if defined(SERVER_MODE)`, so `xboot_delete` at `boot_sr.c:4776` still leaves `[common]` active instead of `[@from_dbname]` when `copydb -r` restarts `from_dbname`.)

### Concurrency, Recovery, and HA Reconfirmation (`4d404dfcdf..2bf8410e4f`)
- **Concurrency**: **Not applicable.** `boot_sr.c:1721-1725` and `boot_sr.c:5340` execute only during offline/single-process bootstrap/deletion (`createdb`, `deletedb`, `copydb`) before `BOOT_SERVER_UP`. No locks, latches, atomics, MVCC visibility, or concurrent workers are added or changed.
- **Recovery**: **Not applicable.** The incremental delta touches no WAL records, `rcvindex` handlers, undo/redo/postpone paths, checkpoints, or vacuum/OOS recovery. (`boot_sr.c:1721` runs after `boot_remove_all_volumes` has already unlinked the old DB's volumes/logs and before `boot_create_all_volumes` creates the new DB's log; `F-03` notes a `createdb -r` abort hazard right at that point.)
- **HA**: **Not applicable.** No HA log shipping, `ha_mode`, replication records, or failover transitions are touched.

---

## 3. Answer to the Shared Challenge Question
> **No — it cleanly resolves `F-02` (`copydb -r` with `[@dst_db]`), avoids `dir`/`dbtxt_vdes` leaks and `CMakeLists.txt`/shell-test defects, and fixes `F-01` for `oos_trigger_threshold`, but placing `sysprm_load_and_init (client_credential->get_db_name (), ...)` at `boot_sr.c:1721` leaves a page-size-dependent `sysprm` scaling and range-check hazard (`F-03`).**

Specifically:
1. **`F-01` & `F-02`**: `F-02` is completely fixed by reverting `boot_sr.c:5340` to `NULL`. `F-01` is fixed for `oos_trigger_threshold` itself (`PRM_ID_OOS_TRIGGER_THRESHOLD` has no `PRM_DIFFERENT_UNIT`).
2. **Error handling & cleanup (`dir`, `dbtxt_vdes`)**: Clean. `dir` (`boot_sr.c:1395`) and `dbtxt_vdes` (`boot_sr.c:1396`) are freed/dismounted on both the normal path (`boot_sr.c:1729-1735`) and `exit_on_error` (`boot_sr.c:1929-1937`).
3. **Page-size-dependent `sysprm` scaling hazard (`F-03`, source-only)**: Inside `boot_remove_all_volumes` (`boot_sr.c:5358`), `log_get_io_page_size` reads the **old** database's log header and, whenever the old database's IO or log page size differs from the new database's (`db_desired_pagesize`, `db_desired_log_page_size`), calls `db_set_page_size (old_io_pagesize, old_log_pagesize)` (`log_manager.c:9342`). Because `boot_sr.c:1721` runs **before** `db_set_page_size (db_desired_pagesize, db_desired_log_page_size)` (`boot_sr.c:1771`) — and no `sysprm_reload_and_init` follows line `1771` — `sysprm_load_and_init` at `boot_sr.c:1721` parses and range-checks `[@db_name]`'s `PRM_SIZE_UNIT | PRM_DIFFERENT_UNIT` parameters against the **old** database's `IO_PAGESIZE`/`LOG_PAGESIZE`, then creates the new database at the **new** page sizes without reloading.
4. **`CMakeLists.txt` / shell test**: Clean. `unit_tests/oos/CMakeLists.txt:146-160` sets `RUN_SERIAL TRUE` and `TIMEOUT 60` (satisfying `oos_check_test_timeouts` at lines `20-30`), and `unit_tests/oos/scripts/test_oos_trigger_threshold.sh:142-221` uses an isolated `mktemp -d` sandbox with `EXIT` cleanup and covers both `replace` and `copy`.

---

## 4. Candidate Findings (`source-only`)

### `F-03` (`P2`) — `sysprm_load_and_init` at `boot_sr.c:1721` evaluates `[@db_name]` against the replaced DB's `IO_PAGESIZE`/`LOG_PAGESIZE`, causing post-deletion aborts or 4x/0.25x buffer mis-scaling
- **Pinned location & symbol**: `src/transaction/boot_sr.c:1713-1771`, `xboot_initialize_server()` (specifically added hunk `1719-1725`: `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL)`).
- **Reachable preconditions**:
  - Utility: `cubrid createdb -r` replacing an existing database whose IO or log page size differs from the new database's `--db-page-size` / `--log-page-size` (e.g., `4K` replaced by `16K`, or `16K` replaced by `4K`).
  - Configuration: `cubrid.conf` contains a `[@db_name]` (or `[common]`) `PRM_SIZE_UNIT | PRM_DIFFERENT_UNIT` parameter scaled by `IO_PAGESIZE` (`prm_size_to_io_pages`, `system_parameter.c:7205-7257`) or `LOG_PAGESIZE` (`prm_size_to_log_pages`, `system_parameter.c:7299-7351`), such as `bt_oid_buffer_size` (`upper_limit = 16.0` pages, `system_parameter.c:1296-1306`), `log_buffer_size` (`1407-1417`), `log_checkpoint_size` (`1429-1439`), `sort_buffer_size` (`1207-1217`), `index_scan_key_buffer_size` (`1770-1781`), `max_flush_size_per_second` (`1914-1925`), `pb_sync_on_flush_size` (`1938-1949`), or `index_build_buffer_size` (`5235-5245`).
- **Violated invariant**: System parameters for database creation must be validated and converted to page counts using the **new** database's `IO_PAGESIZE` and `LOG_PAGESIZE`, not the deleted database's page sizes.
- **Source argument**:
  1. `boot_initialize_client` (`boot_cl.c:341, 996`) initially loads `[@db_name]` at `IO_DEFAULT_PAGE_SIZE` (`16K`) and sets `db_set_page_size (db_desired_pagesize, db_desired_log_page_size)`.
  2. `xboot_initialize_server` calls `boot_remove_all_volumes` (`boot_sr.c:1713`), which calls `log_get_io_page_size` (`boot_sr.c:5358`) on the old DB. When the old DB's page size differs (`log_manager.c:9340-9349`), `log_get_io_page_size` mutates global `IO_PAGESIZE` and `LOG_PAGESIZE` to the **old** DB's page sizes, and `boot_remove_all_volumes` deletes the old DB's volumes (`boot_sr.c:5421`).
  3. At `boot_sr.c:1721`, Attempt 3 calls `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL)` **before** `db_set_page_size (db_desired_pagesize, db_desired_log_page_size)` at `boot_sr.c:1771`, and never reloads `sysprm` after `1771`:
     - **Failure mode A (post-deletion abort)**: When replacing a `4K` DB with a `16K` DB (`--db-page-size=16K`) and `[@db_name]` sets `bt_oid_buffer_size = 256K` (valid for `16K`: `256K / 16K = 16.0 <= 16.0`, so `boot_client_common` accepts it; not in `[common]`, so `boot_remove_all_volumes` succeeds and deletes the `4K` DB), `boot_sr.c:1721` evaluates `256K / 4K = 64.0 > 16.0`, fails `prm_check_range` (`PRM_ERR_BAD_RANGE`), emits `ER_BO_CANT_LOAD_SYSPRM`, and jumps to `exit_on_error` after the old database has already been deleted.
     - **Failure mode B (4x / 0.25x mis-scaling)**: When replacing a `4K` DB with a `16K` DB and `[@db_name]` sets `log_buffer_size = 64M`, `boot_sr.c:1721` computes `PRM_ID_LOG_NBUFFERS = 64M / 4K = 16384`; `boot_sr.c:1771` then sets `LOG_PAGESIZE = 16K`; `boot_create_all_volumes` -> `log_initialize` -> `logpb_initialize_pool` (`log_page_buffer.c:594-606`) then allocates `16384 * 16K = 256M` (4x configured size). Conversely, replacing a `16K` DB with a `4K` DB yields `1/4` of the configured buffer/checkpoint page counts.
- **How the reviewed change introduces/exposes it**: On `origin/develop`, `xboot_initialize_server` did not call `sysprm_load_and_init (db_name, ...)` after `boot_remove_all_volumes`; Attempt 3 newly adds this load at `boot_sr.c:1721` in the window where `boot_remove_all_volumes` has left `IO_PAGESIZE`/`LOG_PAGESIZE` set to the old DB's page sizes. (Note: for `16K -> 4K`, `boot_client_common` at `boot_cl.c:341` also pre-existed with `IO_DEFAULT_PAGE_SIZE = 16K`, whereas Attempt 3 newly introduces the `4K -> 16K` `[@db_name]` post-deletion failure and `[@db_name]` mis-scaling.)
- **Reproduction command (not executed; `source-only`)**:
  Create a `4K` DB `mydb`, set `[common] oos_trigger_threshold=0` and `[@mydb] bt_oid_buffer_size=256K` (or `[@mydb] log_buffer_size=64M`), and run `cubrid createdb -r --db-page-size=16K --log-page-size=16K mydb en_US.utf8`.
- **Suggested fix direction**: Call `(void) db_set_page_size (db_desired_pagesize, db_desired_log_page_size);` before reloading parameters (or move `sysprm_reload_and_init (client_credential->get_db_name (), NULL)` to immediately after `db_set_page_size` at `boot_sr.c:1771` before `boot_create_all_volumes`), so `[@db_name]` and `[common]` `PRM_RELOADABLE` / `PRM_DIFFERENT_UNIT` parameters are reset and scaled using the new database's page sizes.
- **Evidence level**: Level 3 (pinned source locations and complete path argument; not executed because subagent is read-only).

---

## 5. Cleared Risks & Rejected Hypotheses
1. **Rejected: `dir` or `dbtxt_vdes` resource leak on error at `boot_sr.c:1721-1725`**.
   - Cleared by `boot_sr.c:1395-1396`, `1729-1735`, and `1929-1937`: `exit_on_error` unconditionally frees non-NULL `dir` and dismounts `dbtxt_vdes != NULL_VOLDES`. (Level 3)
2. **Rejected: `F-02` (`[@dst_db]` contaminating `copydb -r`) persists in Attempt 3**.
   - Cleared by `boot_sr.c:4319, 4776, 4885, 5340`: both `xboot_delete` and `boot_remove_all_volumes` pass `NULL` as `db_name` to `sysprm_load_and_init`, so `[@dst_db]` is never loaded during `copydb -r`. (Level 3)
3. **Rejected: `boot_sr.c:1721` mis-scales `PRM_ID_OOS_TRIGGER_THRESHOLD` itself when `IO_PAGESIZE` is stale**.
   - Cleared by `system_parameter.c:5843-5854` and `heap_file.c:14324-14336`: `PRM_ID_OOS_TRIGGER_THRESHOLD` is a raw byte `PRM_BIGINT` without `PRM_DIFFERENT_UNIT`, and its page-size check runs via `heap_oos_check_trigger_threshold_for_page_size (db_desired_pagesize)` (`1604`) and `heap_oos_check_trigger_threshold ()` (`5027`, after `1771`). (Level 3)
4. **Rejected: `client_credential->get_db_name ()` vs `boot_Db_full_name` mismatch in `sysprm_load_and_init`**.
   - Cleared by `system_parameter.c:6658-6666`: `sysprm_load_and_init_internal` applies `basename()` and strips `@host`, so passing `client_credential->get_db_name ()` resolves the exact `[@db_name]` section (and avoids `strchr(..., '@')` truncating a directory path containing `@`). (Level 2)
5. **Rejected: `CMakeLists.txt` timeout/concurrency or shell-script sandbox defect in `test_oos_trigger_threshold_copy`**.
   - Cleared by `unit_tests/oos/CMakeLists.txt:20-30, 146-160` (`TIMEOUT 60`, `RUN_SERIAL TRUE`) and `unit_tests/oos/scripts/test_oos_trigger_threshold.sh:21-27, 202-221`. (Level 2)

---

## 6. Coverage Status
- **`partial`** — All assigned source paths, callers, callees, and test scripts were inspected at pinned head `2bf8410e4f` (`source-only`, Level 2–3); runtime reproduction/CTest execution was not performed (read-only `research` subagent).
