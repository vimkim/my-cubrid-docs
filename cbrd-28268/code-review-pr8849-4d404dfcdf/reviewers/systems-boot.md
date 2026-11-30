# `systems-boot` Specialist Review Report — CUBRID PR #8849 (CBRD-28268, Attempt 2)

## 1. Pinned Identity, Commands & Inspected Paths

- **Repository**: `CUBRID/cubrid` at `/home/vimkim/gh/cb/CBRD-28268-pr-8849` (verified clean working tree)
- **Pinned Head (Attempt 2)**: `4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`
- **Prior Reviewed Head (Attempt 1)**: `fbfea07d6c00227fa1d9d78ddbf675567862e697`
- **Base / Merge-base (`origin/develop`)**: `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
- **Patches inspected**:
  - `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-4d404dfcdf/diff.patch`
  - `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-4d404dfcdf/delta.patch`
- **Source files inspected**:
  - `src/transaction/boot_sr.c`
  - `src/transaction/boot_cl.c`
  - `src/transaction/log_manager.c`
  - `src/transaction/log_page_buffer.c`
  - `src/transaction/AGENTS.md`
  - `src/storage/file_io.c`
  - `src/storage/heap_file.c`
  - `src/storage/slotted_page.c`
  - `src/storage/storage_common.c`
  - `src/storage/storage_common.h`
  - `src/storage/tde.c`
  - `src/storage/disk_manager.c`
  - `src/base/system_parameter.c`
  - `src/base/system_parameter.h`
  - `src/base/databases_file.c`
  - `src/compat/db_admin.c`
  - `src/communication/network_interface_cl.c`
  - `src/communication/network_interface_sr.cpp`
  - `src/executables/util_sa.c`
  - `src/executables/util_common.c`
  - `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`
- **Read-only verification commands executed** (all exit 0 except `src/storage/dbdef.h` nonexistent-path lookup):
  - `git rev-parse HEAD && git status --short && git log -n 3 --oneline && git merge-base HEAD origin/develop` -> verified `4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`, clean tree, merge-base `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`.
  - `git grep -n` queries for `boot_remove_all_volumes`, `xboot_copy`, `xboot_delete`, `xboot_initialize_server`, `sysprm_load_and_init`, `PRM_ID_OOS_TRIGGER_THRESHOLD`, `PRM_RELOADABLE`, `cfg_find_db_list`, `heap_oos_check_trigger_threshold`, `PRM_ID_DBFILES_PROTECT`.
  - `git log -n 5 -L 5320,5345:src/transaction/boot_sr.c`, `git log -n 3 -L 2040,2050:src/transaction/boot_sr.c`, `git log -n 3 -L 4308,4322:src/transaction/boot_sr.c`.
  - **Execution status**: Read-only `research` subagent — no build, `ctest`, or database-mutating utilities (`createdb`, `deletedb`, `copydb`) were executed. All findings and cleared-risk conclusions are `source-only` (Evidence Level 3).

---

## 2. Assessment of Attempt 1 `F-01` Resolution

**Verdict: `F-01` is RESOLVED for `createdb -r` (`xboot_initialize_server` -> `boot_remove_all_volumes` -> `boot_create_all_volumes`) — Evidence Level 3 (`source-only`).**

- **Safety facts & path trace**:
  1. In `createdb`, `util_sa.c:486` and `boot_client_common()` (`boot_cl.c:341`) load `[common]` + `[@<db_name>]` (+ `[standalone]` + `[service]` + env vars + `force_value`, e.g. `util_sa.c:728-730`). (`xboot_initialize_server()` in `SERVER_MODE` is unreachable — `sboot_initialize_server()` at `network_interface_sr.cpp:4517` sends abort and `boot_initialize_server()` at `network_interface_cl.c:3950` asserts false in `CS_MODE`, though `boot_sr.c:1599` also passes `boot_Db_full_name`.)
  2. `xboot_initialize_server()` (`boot_sr.c:1604`) checks `heap_oos_check_trigger_threshold_for_page_size (db_desired_pagesize)` against those loaded parameters before modifying `databases.txt` or touching existing volumes.
  3. On `-r` (`db_overwrite == true`), `boot_sr.c:1689` locates `db = cfg_find_db_list (dir, client_credential->get_db_name ())` using exact `strcmp (db_info_p->name, name) == 0` (`databases_file.c:1012`), builds `original_namebuf` as `"%s%c%s"` with `db->pathname` and `db->name` (`boot_sr.c:1711`), and calls `boot_remove_all_volumes (thread_p, original_namebuf, db->logpath, log_prefix, false, true)` (`boot_sr.c:1713`).
  4. Inside `boot_remove_all_volumes()` (`boot_sr.c:5334`), `fileio_get_base_file_name (db_fullname)` (`file_io.c:5564-5588`) returns `db->name` (matching `client_credential->get_db_name ()`), and `sysprm_load_and_init(..., NULL, SYSPRM_LOAD_ALL)` loads `[common]`, then `[@<db->name>]`, then `[standalone]` (in `SA_MODE`), then `[service]` (`system_parameter.c:7163-7180`), followed by `prm_check_environment()` (`6762`), `prm_tune_parameters()` (`6763`), and re-applying `prm->force_value` (`6774-6780`).
  5. Note on directory-length safety: passing `fileio_get_base_file_name (db_fullname)` strips directory components before `sysprm_load_and_init_internal()` copies into `local_db_name[DB_MAX_IDENTIFIER_LENGTH]` (`system_parameter.c:6624,6659`), preventing path-length truncation.
  6. Note on page-size mismatch during replace: if the replaced DB had a different page size than `db_desired_pagesize`, `log_get_io_page_size()` (`boot_sr.c:5352` -> `log_manager.c:9349`) calls `sysprm_reload_and_init (NULL, NULL)` (`reload=true`), which only resets/reloads `PRM_RELOADABLE` parameters (`system_parameter.c:6638,6989`). Because `PRM_ID_OOS_TRIGGER_THRESHOLD` is not `PRM_RELOADABLE` (`system_parameter.c:5843-5845`), `[@db_name]`'s threshold survives `log_get_io_page_size()` and is preserved when `boot_sr.c:1763` restores `db_set_page_size (db_desired_pagesize, db_desired_log_page_size)` and `boot_create_all_volumes()` checks `heap_oos_check_trigger_threshold ()` (`boot_sr.c:5019`).
  7. In `xboot_initialize_server()`'s failure cleanup caller (`boot_sr.c:1864`), `dirty_rem == true`, so `boot_sr.c:5313` jumps to `error_rem_allvols:` (`5418`) and skips line `5334`.

---

## 3. Answer to the Shared Challenge Question

> *"Does changing `boot_remove_all_volumes()` (`src/transaction/boot_sr.c:5332`) from `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)` to `sysprm_load_and_init (fileio_get_base_file_name (db_fullname), NULL, SYSPRM_LOAD_ALL)` completely fix `F-01` for `createdb -r` without introducing a regression in any other caller (`xboot_delete` / `deletedb`, `xboot_copy` / `copydb -r` restarting `from_dbname` in `SA_MODE`, or `boot_remove_all_volumes` with unusual `db_fullname`)?"*

**Answer: No.**

- **For `createdb -r`**: It **does** completely fix `F-01`.
- **For `deletedb` (`xboot_delete` at `boot_sr.c:4877`) and unusual `db_fullname`**: It introduces **no regression** for valid configurations (`oos_trigger_threshold` in `[@db]` is not checked during `deletedb`, and all non-`dirty_rem` callers guarantee non-NULL, non-empty `db_fullname` ending with the DB name).
- **For `copydb -r` (`xboot_copy` -> `xboot_delete` -> `boot_remove_all_volumes` -> `boot_restart_server` in `SA_MODE`)**: It **introduces a destructive regression** (see Candidate Finding `SB-F2` below).
  - Specifically, `xboot_copy()` (`boot_sr.c:4311`) calls `xboot_delete (new_db_name, true, BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES)` to delete the destination DB (`dst_db`), and then immediately calls `boot_restart_server (thread_p, false, from_dbname, ...)` (`boot_sr.c:4317`) to reopen the source DB (`src_db`).
  - Because `copydb` runs in `SA_MODE` (`network_interface_cl.c:5818-5820`) and `boot_sr.c:2040-2049` guards `sysprm_load_and_init (db_name, NULL, SYSPRM_LOAD_ALL)` with `#if defined(SERVER_MODE)`, `boot_restart_server()` does **not** reload `from_dbname`'s parameters.
  - Because `boot_sr.c:4311` passes `BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES`, `xboot_delete()` (`boot_sr.c:4935` -> `4004-4020`) does **not** call `sysprm_final()`.
  - Consequently, `boot_remove_all_volumes()` (`boot_sr.c:5334`) now loads `[@dst_db]` into the process-wide `prm_Def[]` array and leaves it active for `boot_restart_server(from_dbname)`. In a valid configuration where `[common]` sets `oos_trigger_threshold=0` (or omits it, with optional `[@src_db] oos_trigger_threshold=2000` for a 4K `src_db`) and `[@dst_db]` sets `oos_trigger_threshold=8192` (for a 16K `dst_db` being replaced), `copydb -r src_db dst_db` worked prior to `4d404dfcdf`, but now **deletes `dst_db` from disk and `databases.txt` and then aborts `boot_restart_server(src_db)` at `boot_sr.c:2323` (`ER_PRM_BAD_VALUE`)**. More generally, any `[@dst_db]` setting pollutes `src_db`'s restart and `logpb_copy_database()` execution.

---

## 4. Candidate Findings (All `source-only`)

### Candidate Finding `SB-F2` (Regression introduced by `4d404dfcdf`)

- **Local ID / Priority / Summary**: `SB-F2` | `P2` | `copydb -r src_db dst_db` loads `[@dst_db]` in `boot_remove_all_volumes()`, deletes `dst_db`, and then fails or misconfigures `boot_restart_server(src_db)` in `SA_MODE`. (`source-only`)
- **Pinned location, changed hunk, and symbol**:
  - `src/transaction/boot_sr.c:5334` inside `boot_remove_all_volumes()` (changed hunk: `sysprm_load_and_init (fileio_get_base_file_name (db_fullname), NULL, SYSPRM_LOAD_ALL)`).
  - Consumer path: `xboot_copy()` (`src/transaction/boot_sr.c:4309-4320`), `xboot_delete()` (`src/transaction/boot_sr.c:4746-4953`), `boot_restart_server()` (`src/transaction/boot_sr.c:2040-2049, 2323`).
- **Reachable preconditions, affected configuration, actors, and input**:
  - Actor: standalone utility `cubrid copydb -r <src_db> <dst_db>` (`util_sa.c:1386-1474` -> `boot_copy()` -> `xboot_copy()`, `SA_MODE`).
  - Preconditions: `<dst_db>` already exists in `databases.txt` (so `xboot_copy()` enters `boot_sr.c:4293`), and `cubrid.conf` has a `[@dst_db]` section whose settings are incompatible with `<src_db>` (e.g., `src_db` uses 4K pages with `[common] oos_trigger_threshold=0` or unset / `[@src_db] 2000`, while `dst_db` uses 16K pages with `[@dst_db] oos_trigger_threshold=8192`).
- **Violated invariant**:
  - Reopening `from_dbname` (`src_db`) in `xboot_copy()` after removing the target `new_db_name` (`dst_db`) must run with `from_dbname`'s own system parameters (`[common]` + `[@from_dbname]`), not the deleted target database's `[@new_db_name]` overrides. Destructive `-r` replacement must not leave the target deleted while failing on the deleted target's configuration.
- **Source argument & missing execution**:
  1. `copydb()` (`util_sa.c:1454`) calls `db_restart(..., src_db)` -> `boot_client_common()` (`boot_cl.c:341`) loads `src_db` parameters -> `boot_restart_server()` (`boot_sr.c:2323`) passes with `src_db`'s 4K page size.
  2. `boot_copy()` (`network_interface_cl.c:5827`) -> `xboot_copy()` (`boot_sr.c:4282, 4309-4311`) shuts down `src_db` (`BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES`, leaving `prm_Def[]` intact) and calls `xboot_delete (new_db_name, true, BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES)`.
  3. Inside `xboot_delete()`, `boot_sr.c:4860` sets `boot_Db_full_name` to `<dst_path>/<dst_db>`, and `boot_sr.c:4877` calls `boot_remove_all_volumes (thread_p, boot_Db_full_name, ...)`.
  4. `boot_remove_all_volumes()` (`boot_sr.c:5334`) calls `sysprm_load_and_init (fileio_get_base_file_name (db_fullname), NULL, SYSPRM_LOAD_ALL)`, which parses `[common]` + `[@dst_db]`, overwriting process-wide `prm_Def[PRM_ID_OOS_TRIGGER_THRESHOLD]` with `8192`.
  5. `boot_remove_all_volumes()` (`5415`) deletes `dst_db`'s volumes/logs, and `xboot_delete()` (`4905-4923`) deletes `dst_db` from `databases.txt`, then finalizes with `BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES` (`4935` -> `4004`), leaving `[@dst_db]` loaded in `prm_Def[]`.
  6. `xboot_copy()` (`4317`) calls `boot_restart_server (thread_p, false, from_dbname, ...)`. Because `boot_sr.c:2040-2049` is `#if defined(SERVER_MODE)`, `SA_MODE` does **not** reload `from_dbname`. `log_get_io_page_size()` (`boot_sr.c:2276` -> `log_manager.c:9349`) sets `IO_PAGESIZE = 4096` and calls `sysprm_reload_and_init (NULL, NULL)` (`reload=true`), which skips non-reloadable `PRM_ID_OOS_TRIGGER_THRESHOLD` (`system_parameter.c:5845`).
  7. `boot_sr.c:2323` calls `heap_oos_check_trigger_threshold ()` (`heap_file.c:14309-14336`), which checks `8192` against 4K bounds `[988, 3948]` and returns `ER_PRM_BAD_VALUE`. `xboot_copy()` (`4320`) aborts and `copydb` returns `EXIT_FAILURE` with `dst_db` already destroyed.
  - **Missing execution**: No binary run was performed (read-only research subagent).
  - **Cheapest decisive reproduction command** (in an isolated temp environment with `CUBRID_DATABASES`, `CUBRID_CONF_FILE`, `CUBRID_TMP`):
    ```sh
    printf '[common]\noos_trigger_threshold=0\n' > "$CUBRID_CONF_FILE"
    cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=4K -F "$work/src" src_db en_US.utf8
    cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=16K -F "$work/dst" dst_db en_US.utf8
    printf '[common]\noos_trigger_threshold=0\n[@dst_db]\noos_trigger_threshold=8192\n' > "$CUBRID_CONF_FILE"
    cubrid copydb -r src_db dst_db
    ```
    - **Expected**: `dst_db` is replaced by a copy of `src_db` (exit 0).
    - **Predicted actual (`source-only`)**: `copydb -r` exits non-zero (`ER_PRM_BAD_VALUE` naming `oos_trigger_threshold`) after deleting `dst_db` and removing `dst_db` from `databases.txt`.
- **How the reviewed change introduces the failure**:
  - Prior to `4d404dfcdf`, `boot_sr.c:5332` passed `NULL` (loading `[common]`, `0`), so `boot_restart_server (from_dbname)` saw `0` and succeeded when `[common]` was `0` (or kept `[@src_db]` if `[common]` omitted the parameter). Commit `4d404dfcdf` makes `boot_remove_all_volumes()` load `[@dst_db]` into global `prm_Def[]`, breaking this case.
- **User impact, scope, and suggested fix direction**:
  - Impact: Permanent data loss of `dst_db` on `copydb -r` when `[@dst_db]` specifies a threshold invalid for `src_db`, plus silent misconfiguration of `src_db` from `[@dst_db]` for any other parameter (e.g., `enable_string_compression`, `dbfiles_protect`, non-reloadable log/storage settings, or reloadable settings when `src_db` and `dst_db` have the same page size).
  - Fix direction: In `xboot_copy()` (`boot_sr.c:4316`, between `xboot_delete()` and `boot_restart_server()`), reset and reload `from_dbname`'s system parameters — specifically `sysprm_final ();` followed by `sysprm_load_and_init (from_dbname, NULL, SYSPRM_LOAD_ALL);` (note: calling `sysprm_final ()` first is essential so parameters set only in `[@dst_db]` and omitted in `[common]`/`[@src_db]` reset to defaults rather than persisting under `reload=false`, while `sysprm_final ()` preserves `force_value` such as `PB_NBUFFERS=1024` from `util_sa.c:1448`). Alternatively, avoid overwriting caller-loaded `sysprm` in `boot_remove_all_volumes()` when parameters are already loaded, or also load `db_name` in `boot_restart_server()` for `SA_MODE` after `xboot_delete`.
- **Evidence level & verification state**: Evidence Level 3 (`source-only`); disproof attempts checked (`log_get_io_page_size()` reload only resets `PRM_RELOADABLE` params; `boot_restart_server()` `sysprm_load_and_init()` is `#if defined(SERVER_MODE)` only; `xboot_delete()` with `BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES` skips `sysprm_final()`). Coordinator replay needed to run reproduction.

### Separate Pre-Existing Old Defect (Out-of-PR Scope, `reviewers.md:7`)

- **`xboot_delete()` (`src/transaction/boot_sr.c:4768`)**: Even on `origin/develop` (`26c69b7c69`), `xboot_delete()` calls `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)` when `!BO_IS_SERVER_RESTARTED ()`. In `copydb -r`, this already overwrote `[@src_db]` parameters with `[common]` before `boot_restart_server (from_dbname)` at `boot_sr.c:4317` (for example, if `[common]` had `oos_trigger_threshold=8192` and `[@src_db]` had `2000` for 4K `src_db`, `copydb -r` would already delete `dst_db` and fail). Suggest fixing `xboot_copy()` (`boot_sr.c:4316`) with `sysprm_final ()` + `sysprm_load_and_init (from_dbname, ...)` covers both the `4d404dfcdf` regression and this pre-existing defect in `copydb -r`.

---

## 5. Cleared Risks & Rejected Hypotheses (`source-only`, Evidence Level 3)

1. **`deletedb` (`xboot_delete` -> `boot_remove_all_volumes`) with `[@mydb]` setting valid or out-of-range `oos_trigger_threshold` or other valid parameters — CLEARED**:
   - `xboot_delete()` (`boot_sr.c:4746-4953`) and `boot_remove_all_volumes()` (`boot_sr.c:5308-5423`) never call `heap_oos_check_trigger_threshold()` or `heap_oos_check_trigger_threshold_for_page_size()`.
   - `deletedb` (`util_sa.c:888, 914`) already initialized `er_init("%s_%s.err", ...)` before `boot_delete()`, and forces `PRM_ID_PB_NBUFFERS="1024"` via `sysprm_set_force()`, which `sysprm_load_and_init_internal()` (`system_parameter.c:6774-6780`) re-applies after `[@mydb]`.
   - `ha_mode` in `[@mydb]` is reset to `HA_MODE_OFF` by `prm_tune_parameters()` in `SA_MODE` (`system_parameter.c:10640-10651`).
   - `dbfiles_protect=yes` in `[@mydb]` only runs `fileio_set_permission` / `fileio_get_lock` (`file_io.c:1985, 3109`) on mounted volumes; `logpb_delete()` subsequently dismounts and unlinks them.
   - *(Boundary limit)*: Only an invalid/malformed entry inside `[@mydb]` itself (syntax error or unknown parameter name) causes `sysprm_load_and_init` at `boot_sr.c:5334` to fail with `ER_BO_CANT_LOAD_SYSPRM` before deletion, whereas previously `deletedb` ignored `[@mydb]`. This is consistent with other utilities accessing `mydb`.
2. **Unusual `db_fullname` (`NULL`, empty, long directory path, or mismatched `db->name`) at `boot_sr.c:5334` — CLEARED**:
   - Only 3 call sites exist for `boot_remove_all_volumes()` (`boot_sr.c:1713, 1864, 4877`).
   - Call site `1864` passes `dirty_rem == true`, bypassing `5334` via `boot_sr.c:5313`.
   - Call site `1713` passes `original_namebuf` (`char[PATH_MAX]`), composed from `db->pathname` and `db->name` returned by `cfg_find_db_list (dir, client_credential->get_db_name ())` (`databases_file.c:1012`, exact `strcmp` match, with `db->name != NULL && db->pathname != NULL` enforced by `cfg_read_directory[_ex]` at `databases_file.c:461, 560`).
   - Call site `4877` passes `boot_Db_full_name` (`char[PATH_MAX]`), composed via `COMPOSE_FULL_NAME` at `4860` after `cfg_find_db_list` validates `db != NULL`.
   - `fileio_get_base_file_name()` (`file_io.c:5564`) yields `db->name`, so a directory path exceeding `DB_MAX_IDENTIFIER_LENGTH` does not truncate the database name in `sysprm_load_and_init_internal()` (`system_parameter.c:6624, 6659`).
3. **`unit_tests/oos/scripts/test_oos_trigger_threshold.sh` (lines 152-189) — CLEARED**:
   - `printf "$conf"` (`line 155`): iterates strictly over two literal strings (`[common]\noos_trigger_threshold=3949\n` and `[common]\noos_trigger_threshold=0\n[@oos_threshold_4k]\noos_trigger_threshold=3949\n`) containing no `%` directives; no format-string hazard.
   - `[@oos_threshold_4k]` `3949` (`153-166`), non-`-r` `createdb` (`168-177`), and `[@oos_threshold_4k]` `2000` overriding `[common]` `8192` (`179-189`): assertions accurately test refusal before removing `oos_threshold_4k`, unchanged `databases.txt`, preserved `t_keep` row `(7)`, and successful replacement keeping `[@oos_threshold_4k]=2000`.
4. **Page-size arithmetic and bounds in `storage_common.c`, `slotted_page.c`, `heap_file.c` — CLEARED**:
   - `find_valid_page_size()` (`storage_common.c:125`) clamps `PGLENGTH` (`INT16`) to `[IO_MIN_PAGE_SIZE (4096), IO_MAX_PAGE_SIZE (16384)]`, matching `db_set_page_size()` (`storage_common.c:64`). `spage_max_record_size_for_page_size()`, `heap_nonheader_page_capacity_for_page_size()`, and `heap_max_slotted_reclength_for_page_size()` stay positive without underflow or overflow.

---

## 6. Coverage Status

- **Coverage**: `partial` — full source inspection of the diff, incremental delta, `boot_remove_all_volumes()` and all its callers (`xboot_initialize_server`, `xboot_delete`, `xboot_copy`), `sysprm_load_and_init*()`, `log_get_io_page_size()`, and `test_oos_trigger_threshold.sh` is complete, while live compilation and runtime execution of the reproduction probe were not performed due to read-only subagent constraints.
