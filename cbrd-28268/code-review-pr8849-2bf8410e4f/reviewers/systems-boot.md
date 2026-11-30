# `systems-boot` Specialist Review Report — PR #8849 (CBRD-28268), Attempt 3

## 1. Pinned Identity & Inspected Paths

- **Repository / Worktree**: `CUBRID/cubrid` at `/home/vimkim/gh/cb/CBRD-28268-pr-8849` (clean working tree)
- **Merge-base (`origin/develop`)**: `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
- **Prior Reviewed Head (Attempt 2)**: `4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`
- **Current Pinned Head (Attempt 3)**: `2bf8410e4f926b71293fc3af9af70ceccf0a95a3`
- **Execution Mode**: `source-only` (read-only research subagent; no build or runtime execution performed)
- **Inspected Diffs & Source Paths**:
  - `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-2bf8410e4f/diff.patch`
  - `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-2bf8410e4f/delta.patch`
  - `src/transaction/boot_sr.c` (`xboot_initialize_server`, `boot_restart_server`, `xboot_shutdown_server`, `boot_server_all_finalize`, `xboot_copy`, `xboot_delete`, `boot_create_all_volumes`, `boot_remove_all_volumes`)
  - `src/transaction/boot_cl.c` (`boot_client_common`, `boot_restart_failure_cleanup`, `boot_initialize_client`)
  - `src/base/system_parameter.c` (`prm_Def[]`, `PARAM_VALUE_SHARE[]`, `sysprm_load_and_init_internal`, `sysprm_load_and_init`, `sysprm_reload_and_init`, `prm_load_by_section`, `prm_read_and_parse_ini_file`, `prm_size_to_io_pages`, `prm_size_to_log_pages`, `prm_check_range`, `sysprm_set_force`, `prm_tune_parameters`, `sysprm_set_er_log_file`)
  - `src/transaction/log_manager.c` (`log_final`, `log_get_io_page_size`)
  - `src/transaction/log_page_buffer.c` (`logpb_delete`, `logpb_check_exist_any_volumes`)
  - `src/storage/storage_common.c`, `src/storage/storage_common.h`, `src/storage/heap_file.c`, `src/storage/slotted_page.c`
  - `src/storage/file_io.c` (`fileio_mount`, `fileio_dismount`, `fileio_dismount_all`, `fileio_decache`)
  - `src/storage/double_write_buffer.cpp` (`dwb_synchronize`)
  - `src/base/databases_file.c` (`cfg_find_db_list`), `src/base/error_manager.c` (`er_set`, `er_stack_push`, `er_stack_pop`)
  - `src/executables/util_sa.c` (`createdb`, `copydb`), `src/compat/db_admin.c` (`db_init`), `src/communication/network_interface_cl.c`, `src/communication/network_interface_sr.cpp`
  - `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`

---

## 2. Assessment of `F-01` and `F-02` Resolution

### Attempt 1 `F-01` (`createdb -r` with `[common]` + `[@dbname]`) — **Partially Resolved (Evidence Level 3 — source path argument; see Finding `SB-01`)**
- **Fail-early validation (`[@dbname]` out-of-range vs `[common]` in-range)**:
  - `createdb` (`src/executables/util_sa.c:486`) and `boot_client_common` (`src/transaction/boot_cl.c:341`) load `[common]` + `[@dbname]` before entering `xboot_initialize_server()`.
  - `xboot_initialize_server()` checks `heap_oos_check_trigger_threshold_for_page_size (db_desired_pagesize)` (`src/transaction/boot_sr.c:1604`) before `cfg_maycreate_get_directory_filename` (`boot_sr.c:1664`) or `boot_remove_all_volumes()` (`boot_sr.c:1713`).
  - `heap_oos_check_trigger_threshold_for_page_size()` (`src/storage/heap_file.c:14313-14325`) derives `db_page_size` via `db_user_page_size_for_io_page_size()` (`src/storage/storage_common.c:191-194`) without mutating global `db_Io_page_size`, so an out-of-range `oos_trigger_threshold` in `[@dbname]` is rejected before any volume or `databases.txt` mutation.
- **Post-removal `[@dbname]` restoration (`[common]` out-of-range vs `[@dbname]` in-range)**:
  - `boot_sr.c:1713` calls `boot_remove_all_volumes()`, which loads `[common]` (`sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)` at `boot_sr.c:5340`).
  - Immediately after `boot_remove_all_volumes()` returns `NO_ERROR`, `boot_sr.c:1721` calls `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL)`, restoring `[@dbname]`'s `oos_trigger_threshold` (along with `[common]`, `[standalone]`, `[service]`, `CUBRID_*` env vars, `prm_tune_parameters()`, and `force_value` entries like `PB_NBUFFERS=1024`) before `boot_create_all_volumes()` (`boot_sr.c:1790` -> `boot_sr.c:5027`) calls `heap_oos_check_trigger_threshold()`.
- **Remaining defect (`SB-01`, P2)**: `boot_sr.c:1721` runs **before** `(void) db_set_page_size (db_desired_pagesize, db_desired_log_page_size)` at `boot_sr.c:1771`. When `boot_remove_all_volumes()` replaces a database of a different page size, `log_get_io_page_size()` (`boot_sr.c:5358` -> `src/transaction/log_manager.c:9340-9354`) switches global `IO_PAGESIZE`/`LOG_PAGESIZE` to the **old** database's page sizes and calls `sysprm_reload_and_init (NULL, NULL)`. Thus `boot_sr.c:1721` validates and scales `[@dbname]` against the **old** DB's page size instead of `(db_desired_pagesize, db_desired_log_page_size)`.

### Attempt 2 `F-02` (`copydb -r` with `[@dst_db]`) — **Resolved for `[@dst_db]` poisoning (Evidence Level 3 — source path argument; note pre-existing `[common]`-overwrites-`[@src_db]` defect `SB-PRE-01`)**
- `boot_sr.c:5340` is reverted back to `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)` inside `boot_remove_all_volumes()`.
- During `copydb -r src_db dst_db` (`src/executables/util_sa.c:1448-1473` -> `xboot_copy()` `src/transaction/boot_sr.c:4317-4325`), `xboot_delete (new_db_name, true, BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES)` (`boot_sr.c:4776` and `boot_sr.c:4885` -> `5340`) only loads `NULL` (`[common]`/`[standalone]`/`[service]`); `log_get_io_page_size()` (`boot_sr.c:5358` -> `log_manager.c:9349`) also only reloads `NULL`.
- Consequently, `[@dst_db]` is never loaded into global `prm_Def[]`, eliminating `F-02`.
- **Pre-existing caveat (`SB-PRE-01`, outside PR #8849's delta)**: Because `xboot_delete()` (`boot_sr.c:4776`) and `boot_remove_all_volumes()` (`boot_sr.c:5340`) both load `[common]`, any `[@src_db]` override of a parameter also set in `[common]` is overwritten before `xboot_copy()` (`boot_sr.c:4325`) restarts `from_dbname` in `SA_MODE` (where `boot_restart_server()` at `boot_sr.c:2048` skips `sysprm_load_and_init (db_name, ...)` under `#if defined(SERVER_MODE)`).

---

## 3. Answer to the Shared Challenge Question

> "Does moving the `[@db_name]` reload out of `boot_remove_all_volumes()` (`boot_sr.c:5340`) to immediately after `boot_remove_all_volumes()` inside `xboot_initialize_server()` (`boot_sr.c:1721`) cleanly resolve BOTH Attempt 1 `F-01` (`createdb -r` with `[common]` + `[@dbname]`) and Attempt 2 `F-02` (`copydb -r` with `[@dst_db]`), without introducing any error-handling/cleanup leak (`dir`, `dbtxt_vdes`), page-size-dependent `sysprm` scaling hazard, or `CMakeLists.txt` / shell test defect?"

**No — it resolves `F-02` (`[@dst_db]` poisoning) and introduces no `dir` / `dbtxt_vdes` cleanup leak, `force_value` regression, or `CMakeLists.txt` defect, BUT it introduces a page-size-dependent `sysprm` scaling and range-check hazard (`SB-01`) when `createdb -r` replaces a database of a different page size, and leaves a pre-existing `copydb -r` gap (`SB-PRE-01`) when `[common]` conflicts with `[@src_db]`:**

1. **Page-size-dependent `sysprm` scaling & post-deletion failure hazard (`SB-01`)**:
   `boot_sr.c:1721` executes **before** `(void) db_set_page_size (db_desired_pagesize, db_desired_log_page_size);` at `boot_sr.c:1771`. When `boot_remove_all_volumes()` (`boot_sr.c:5358` -> `src/transaction/log_manager.c:9340-9354`) detects that the old DB's page size differs from `db_desired_pagesize`/`db_desired_log_page_size`, it calls `db_set_page_size (old_io_page_size, old_log_pagesize)` and `sysprm_reload_and_init (NULL, NULL)`. Thus `boot_sr.c:1721` runs while `IO_PAGESIZE`/`LOG_PAGESIZE` still hold the **old** DB's page sizes, and `boot_sr.c:1771` does not reload `sysprm` afterward.
   - Replacing a `4K` DB with a `16K` DB (`createdb -r --db-page-size=16K`) when `[@db_name]` sets `index_scan_oid_buffer_size=256K` (`PRM_ID_BT_OID_BUFFER_SIZE`, `upper_limit=16.0f` IO pages, `src/base/system_parameter.c:1296-1306`) passes initial checks (`IO_PAGESIZE=16K`), deletes the old `4K` DB, and then **fails at `boot_sr.c:1721` with `ER_BO_CANT_LOAD_SYSPRM`** (`256K / 4K = 64.0 > 16.0`, `PRM_ERR_BAD_RANGE`).
   - All `PRM_DIFFER_UNIT | PRM_SIZE_UNIT` parameters set in `[common]` (reloaded at `log_manager.c:9349`) or `[@db_name]` (loaded at `boot_sr.c:1721`) — `log_buffer_size`, `checkpoint_every_size`, `sort_buffer_size`, `max_flush_size_per_second`, `sync_on_flush_size`, `index_scan_key_buffer_size`, `index_build_buffer_size`, `index_scan_oid_buffer_size` — are scaled into page counts using the old page size and remain mis-scaled after `boot_sr.c:1771` (e.g., 4× too large in pages on `4K -> 16K`, 4× too small on `16K -> 4K`).
   - **Clean fix**: Move `(void) db_set_page_size (db_desired_pagesize, db_desired_log_page_size);` ahead of `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL)` immediately after `boot_remove_all_volumes()` returns.

2. **`exit_on_error:` cleanup (`dir`, `dbtxt_vdes`) — Cleared**:
   `boot_sr.c:1721-1725` is positioned **before** lines `1729-1735` (`fileio_dismount`/`cfg_free_directory`). On error at `1724`, `goto exit_on_error` (`boot_sr.c:1921-1953`) frees `dir` (`1929-1932`), unlocks/closes/decaches `dbtxt_vdes` via `fileio_dismount (thread_p, dbtxt_vdes)` (`1934-1937` -> `src/storage/file_io.c:3125-3157`, `fileio_decache` at `6100-6157` removes the `LOG_DBTXT_VOLID` entry so `boot_server_all_finalize()` -> `fileio_dismount_all()` at `3993` does not double-close it), preserves `ER_BO_CANT_LOAD_SYSPRM` across `boot_server_all_finalize()` via `er_stack_push()`/`er_stack_pop()` (`1945-1947`), and calls `cubthread::finalize()` (`1950`).

3. **`copydb -r` residual `[common]` vs `[@src_db]` gap (pre-existing, `SB-PRE-01`)**:
   While `F-02` (`[@dst_db]` leak) is resolved, `xboot_copy()` (`boot_sr.c:4325`) restarts `from_dbname` in `SA_MODE` without reloading `[@from_dbname]` after `xboot_delete()` (`4776`, `5340`) loaded `[common]`. Under `[common] oos_trigger_threshold=8192` + `[@src_db] oos_trigger_threshold=2000` (4K `src_db`), `copydb -r` deletes `dst_db` and then fails restarting `src_db` at `boot_sr.c:2331`. `test_oos_trigger_threshold.sh:213` uses `[common] oos_trigger_threshold=0`, so this case is untested.

4. **`CMakeLists.txt` / shell test (`test_oos_trigger_threshold_copy`) — No defect**:
   `unit_tests/oos/CMakeLists.txt:154-160` complies with `oos_check_test_timeouts` (`TIMEOUT 60 <= 60`), sets `RUN_SERIAL TRUE`, isolates env via `CUBRID`/`PATH` and private `mktemp -d` (`CUBRID_DATABASES`, `CUBRID_CONF_FILE`, `CUBRID_TMP`, `unset CUBRID_OOS_TRIGGER_THRESHOLD`, `trap` cleanup), and accurately tests `[@src]` vs `[@dst]` isolation under `[common]=0`.

---

## 4. Candidate Findings (`source-only`)

### Candidate Finding `SB-01`

- **ID / Proposed Priority / Summary**: `SB-01` — **`P2`** — `xboot_initialize_server()` reloads `[@db_name]` parameters at `boot_sr.c:1721` before restoring `db_set_page_size(db_desired_pagesize, db_desired_log_page_size)` (`boot_sr.c:1771`), causing post-deletion `ER_BO_CANT_LOAD_SYSPRM` failure and silent page-count mis-scaling when `createdb -r` changes page size.
- **Pinned Location & Symbol**:
  - `src/transaction/boot_sr.c:1719-1725` (`xboot_initialize_server`), interacting with `src/transaction/boot_sr.c:5358` (`boot_remove_all_volumes`), `src/transaction/log_manager.c:9340-9354` (`log_get_io_page_size`), `src/transaction/boot_sr.c:1771`, and `src/base/system_parameter.c:1296-1306, 6619-6848, 7205-7351, 9060-9109`
  - Changed hunk in Attempt 3 (`2bf8410e4f`):
    ```c
    if (sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL) != NO_ERROR)
      {
        er_set (ER_ERROR_SEVERITY, ARG_FILE_LINE, ER_BO_CANT_LOAD_SYSPRM, 0);
        goto exit_on_error;
      }
    ```
- **Reachable Preconditions, Configuration, Actors, Input**:
  - Actor: `cubrid createdb -r --db-page-size=16K ... mydb en_US.utf8` (`SA_MODE`) replacing an existing `4K` database `mydb` (or replacing `16K` with `4K`).
  - Config (`cubrid.conf`): either `[@mydb]` sets `index_scan_oid_buffer_size=256K` (`PRM_ID_BT_OID_BUFFER_SIZE`, valid 16.0 pages at `16K`, invalid 64.0 pages > 16.0 at `4K`), or `[common]` / `[@mydb]` sets any `PRM_DIFFER_UNIT | PRM_SIZE_UNIT` parameter (`log_buffer_size`, `checkpoint_every_size`, `sort_buffer_size`, `max_flush_size_per_second`, `sync_on_flush_size`, `index_scan_key_buffer_size`, `index_build_buffer_size`).
- **Violated Invariant & Authoritative Source**:
  - System parameter unit conversion and range checking (`prm_size_to_io_pages()` / `prm_size_to_log_pages()` at `src/base/system_parameter.c:7205-7351`) require `IO_PAGESIZE` and `LOG_PAGESIZE` to match the target database's page sizes when loading and validating `[@db_name]` and `[common]` parameters for database creation (`src/transaction/boot_cl.c:996`, `src/transaction/boot_sr.c:1771`).
- **Source Argument & Missing Execution**:
  1. `createdb` (`src/executables/util_sa.c:486`) and `boot_client_common()` (`src/transaction/boot_cl.c:341`) load `[@mydb]` when `IO_PAGESIZE == IO_DEFAULT_PAGE_SIZE (16384)`. `index_scan_oid_buffer_size=256K` converts to `16.0f <= 16.0f` and passes (`src/base/system_parameter.c:1303, 7233-7248, 9066-9109`).
  2. `boot_initialize_client()` (`boot_cl.c:996`) sets `db_set_page_size(16384, 16384)`.
  3. `xboot_initialize_server()` (`boot_sr.c:1713`) calls `boot_remove_all_volumes()` on the old `4K` `mydb`.
  4. `boot_remove_all_volumes()` (`boot_sr.c:5340`) loads `[common]` (which does not set `index_scan_oid_buffer_size`), then (`boot_sr.c:5358`) calls `log_get_io_page_size()` (`src/transaction/log_manager.c:9340-9354`). Because `IO_PAGESIZE (16384) != 4096`, `log_get_io_page_size()` calls `db_set_page_size(4096, 4096)` and `sysprm_reload_and_init(NULL, NULL)` (resetting all `PRM_RELOADABLE` parameters to defaults and re-parsing `[common]` using `IO_PAGESIZE = 4096`, `LOG_PAGESIZE = 4096`). `boot_remove_all_volumes()` then deletes all volumes of the old `4K` database (`boot_sr.c:5421`).
  5. Returning to `xboot_initialize_server()`, `boot_sr.c:1721` executes `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL)` **before** `db_set_page_size(db_desired_pagesize, db_desired_log_page_size)` at `boot_sr.c:1771`:
     - `index_scan_oid_buffer_size=256K` in `[@mydb]` is converted using `IO_PAGESIZE == 4096` -> `64.0f > 16.0f` -> `PRM_ERR_BAD_RANGE` -> `boot_sr.c:1721` fails with `ER_BO_CANT_LOAD_SYSPRM` **after the old database has been destroyed**.
     - For `log_buffer_size=64M`, `checkpoint_every_size`, `sort_buffer_size`, etc. (in `[common]` reloaded at `log_manager.c:9349` or `[@mydb]` loaded at `boot_sr.c:1721`), byte sizes are converted at `4096` (4× too many pages) and never recalculated when `boot_sr.c:1771` sets `16384`, causing `boot_create_all_volumes()` -> `log_initialize()` to allocate 4× the configured memory (e.g. `16384 * 16K = 256 MiB` for `log_buffer_size=64M`).
  - **Execution**: Not run (`source-only` subagent; cheapest decisive check: extend `test_oos_trigger_threshold.sh replace` with a `4K -> 16K` `createdb -r` case having `[@oos_threshold_4k]\nindex_scan_oid_buffer_size=256K`).
- **How the Reviewed Change Introduces / Exposes the Failure**:
  - On `origin/develop` (`26c69b7c69`), `boot_sr.c:1721` did not exist, so `[@mydb]\nindex_scan_oid_buffer_size=256K` did not fail post-deletion at `1721`. Attempt 3 newly introduces `sysprm_load_and_init(client_credential->get_db_name(), ...)` at `boot_sr.c:1721` ahead of `db_set_page_size()` at `boot_sr.c:1771`. (Wrong page-count scaling for `[common]` via `log_get_io_page_size` existed in `boot_remove_all_volumes`, and Attempt 3 extends it to `[@mydb]` without restoring `db_desired_pagesize` first.)
- **User Impact, Scope, Suggested Fix Direction**:
  - Impact: `createdb -r` changing page size (`4K -> 16K`) destroys the old DB and aborts if `[@dbname]` sets `index_scan_oid_buffer_size` > `64K` (up to `256K`), or silently mis-scales all size-unit parameters (`4×` over-allocation on `4K -> 16K`, `4×` under-allocation on `16K -> 4K`).
  - Fix direction: Call `(void) db_set_page_size (db_desired_pagesize, db_desired_log_page_size);` immediately after `boot_remove_all_volumes()` and **before** `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL);` at `boot_sr.c:1721` (and keep or move `boot_sr.c:1771`).
- **Evidence Level & Status**: Level 3 (complete path argument from pinned sources; `source-only`, coordinator verification pending).

---

### Unrelated / Pre-existing Defect in Unchanged Code (Reported Separately per Contract)

- **ID / Proposed Priority / Summary**: `SB-PRE-01` — **`P2`** (pre-existing on `origin/develop`, exposed by `CBRD-28062`, left unresolved in `xboot_copy()`) — `copydb -r` (`xboot_copy()`) overwrites `[@from_dbname]` parameters with `[common]` during `xboot_delete()` and restarts `from_dbname` in `SA_MODE` without reloading `[@from_dbname]`.
- **Pinned Location**: `src/transaction/boot_sr.c:4317-4329` (`xboot_copy`), `src/transaction/boot_sr.c:4776` (`xboot_delete`), `src/transaction/boot_sr.c:5340` (`boot_remove_all_volumes`), `src/transaction/boot_sr.c:2048-2057, 2331` (`boot_restart_server`).
- **Source Argument**:
  1. `copydb -r src dst` (`util_sa.c:1454-1469`) runs in `SA_MODE`. Initial `db_restart(src)` (`boot_cl.c:341`) loads `[@src]` (e.g., `oos_trigger_threshold=2000` for a 4K `src`), overriding `[common]` (`oos_trigger_threshold=8192`).
  2. `xboot_copy()` shuts down `src` (`4317`) and calls `xboot_delete(dst, true, BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES)` (`4319`).
  3. `xboot_delete()` (`4776`) and `boot_remove_all_volumes()` (`5340`) both call `sysprm_load_and_init(NULL, NULL, SYSPRM_LOAD_ALL)`, overwriting `prm_Def[PRM_ID_OOS_TRIGGER_THRESHOLD]` with `[common]`'s `8192` and deleting `dst`.
  4. `xboot_copy()` (`4325`) calls `boot_restart_server(thread_p, false, from_dbname, ...)` to restart `src`. Because `boot_sr.c:2048` guards `sysprm_load_and_init(db_name, ...)` with `#if defined(SERVER_MODE)`, `SA_MODE` never reloads `[@src]`, so `boot_sr.c:2331` (`heap_oos_check_trigger_threshold()`) checks `8192` against `4K` and **fails after `dst` was deleted**.
- **Suggested Fix Direction**: Call `sysprm_load_and_init (from_dbname, NULL, SYSPRM_LOAD_ALL)` in `xboot_copy()` before `boot_restart_server()` (`boot_sr.c:4325`), and add a `copydb -r` test with `[common] oos_trigger_threshold=8192`, `[@src] 2000`, `[@dst] 8192`.

---

## 5. Cleared Risks & Rejected Hypotheses

1. **`exit_on_error:` resource leak (`dir`, `dbtxt_vdes`) if `boot_sr.c:1721` fails — CLEARED (Level 3)**:
   - `boot_sr.c:1721-1725` sits inside `if (dir != NULL && db != NULL) { ... }`, **before** lines `1729-1735` dismount `dbtxt_vdes` and free `dir`.
   - `goto exit_on_error` reaches `boot_sr.c:1929-1937` (`cfg_free_directory(dir)`, `fileio_dismount(thread_p, dbtxt_vdes)`), unlocking, closing, and decaching `LOG_DBTXT_VOLID` via `fileio_decache()` (`src/storage/file_io.c:6100-6157`) before `boot_server_all_finalize()` -> `fileio_dismount_all()` (`boot_sr.c:3993`, `file_io.c:3373-3449`).
   - `er_set(ER_ERROR_SEVERITY, ARG_FILE_LINE, ER_BO_CANT_LOAD_SYSPRM, 0)` at `1723` is preserved across `boot_server_all_finalize()` by `er_stack_push()` / `er_stack_pop()` (`1945-1947`), so `boot_initialize_client()` (`boot_cl.c:1061-1068`) receives a non-`NO_ERROR` `er_errid()` and runs `boot_restart_failure_cleanup()` (`boot_cl.c:1112`). `cubthread::finalize()` (`1950`) balances `cubthread::initialize()` (`1651`).
2. **`force_value` lost after `boot_sr.c:1721` (`PB_NBUFFERS=1024`, `XASL_CACHE_MAX_ENTRIES=-1`, `SUPPLEMENTAL_LOG=0`) — CLEARED (Level 3)**:
   - `sysprm_load_and_init_internal()` (`src/base/system_parameter.c:6774-6780`) iterates all `MAX_SYSTEM_PARAMS` and re-applies `prm_set(GET_PRM(i), GET_PRM(i)->force_value, false)` after parsing INI sections, environment variables, and `prm_tune_parameters()`. `PARAM_VALUE_SHARE` (`system_parameter.c:5897, 9932-9949`) keeps `PRM_ID_PAGE_BUFFER_SIZE` synced with `PRM_ID_PB_NBUFFERS=1024`.
3. **Stale `[@old_db]` or missing `[common]` fallback on parameters absent from `[@dbname]` — CLEARED (Level 3)**:
   - `boot_sr.c:1689` locates `db` via `cfg_find_db_list()` (`src/base/databases_file.c:1012`, exact `strcmp`), so `db->name` equals `client_credential->get_db_name()`.
   - `sysprm_load_and_init()` passes `reload=false`, unconditionally parsing `[common]` first (`system_parameter.c:7163`), then `[@db_name]` (`7167`), `[standalone]` (`7173`), `[service]` (`7179`), then env vars (`6762`). Any parameter set in `[common]` (absent from `[@db_name]`) takes `[common]`'s value; any parameter in `[@db_name]` overrides `[common]`; no foreign `[@other_db]` section is ever read.
4. **`SA_MODE` vs `SERVER_MODE` divergence at `boot_sr.c:1721` — CLEARED (Level 2)**:
   - `sboot_initialize_server()` (`src/communication/network_interface_sr.cpp:4517`) immediately aborts client requests, so `xboot_initialize_server()` only runs in `SA_MODE`. Both `cubrid/CMakeLists.txt:479` and `sa/CMakeLists.txt:464` compile `boot_sr.c`; `client_credential->get_db_name()` is already used in unguarded code in `xboot_initialize_server()` (`boot_sr.c:1492, 1588, 1689, 1777, 1884`).
   - Also `sysprm_set_er_log_file()` (`system_parameter.c:6500-6503`) is a no-op at `1721` because `PRM_ID_ER_LOG_FILE` already has `PRM_SET` from `util_sa.c:486` / `boot_cl.c:341`.
5. **`unit_tests/oos/CMakeLists.txt:154-160` / `test_oos_trigger_threshold.sh:202-221` defects — CLEARED (Level 2)**:
   - Timeout (`60` <= `60`) satisfies `oos_check_test_timeouts()` (`CMakeLists.txt:20-30`); `RUN_SERIAL TRUE` matches sibling tests; private `work_dir` isolates `CUBRID_DATABASES`, `CUBRID_CONF_FILE`, and `CUBRID_TMP` and cleans up on `EXIT`.

---

## 6. Coverage Status

- **Status**: `complete` (for bounded `source-only` review of all `systems-boot` scope items at `2bf8410e4f`).
- **Limits**: No binaries were built or tests executed (`source-only` subagent); runtime confirmation of `SB-01` and `SB-PRE-01` is deferred to the coordinator.
