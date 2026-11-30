# `storage-oos-recovery` Specialist Review — PR #8849 (CBRD-28268, Attempt 2)

## 1. Pinned Identity & Inspected Paths
- **Repository**: `CUBRID/cubrid` (`/home/vimkim/gh/cb/CBRD-28268-pr-8849`, clean working tree at `HEAD`)
- **Base / Merge-base (`origin/develop`)**: `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
- **Prior Reviewed Head (Attempt 1)**: `fbfea07d6c00227fa1d9d78ddbf675567862e697`
- **Current Pinned Head (Attempt 2)**: `4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`
- **Diff / Delta Inspected**:
  - `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-4d404dfcdf/diff.patch`
  - `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-4d404dfcdf/delta.patch`
- **Source & Test Paths Inspected**:
  - `src/transaction/boot_sr.c` (`xboot_initialize_server`, `boot_restart_server`, `xboot_shutdown_server`, `boot_server_all_finalize`, `xboot_copy`, `xboot_delete`, `boot_create_all_volumes`, `boot_remove_all_volumes`)
  - `src/transaction/boot_cl.c` (`boot_client_common`, `boot_initialize_client`)
  - `src/base/system_parameter.c` (`sysprm_load_and_init_internal`, `sysprm_load_and_init`, `prm_load_by_section`, `prm_read_and_parse_ini_file`, `prm_set_force`, `sysprm_final`)
  - `src/storage/file_io.c` (`fileio_get_base_file_name`)
  - `src/storage/heap_file.c` (`heap_oos_check_trigger_threshold`, `heap_oos_check_trigger_threshold_for_page_size`, `heap_oos_inline_target_size`)
  - `src/storage/catalog_class.c` (`catcls_compile_catalog_classes`)
  - `src/executables/util_sa.c` (`createdb`, `deletedb`, `copydb`), `src/executables/util_common.c` (`check_database_name_local`), `src/executables/util_admin.c`
  - `src/base/databases_file.c` (`cfg_find_db_list`), `src/compat/db_admin.c` (`db_init`)
  - `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`

---

## 2. Assessment of Attempt 1 `F-01` Resolution & Concurrency/Recovery/HA Reconfirmation

### `F-01` Resolution for `createdb -r` (`xboot_initialize_server`)
**`F-01` is resolved for `createdb -r`** (Evidence Level 4 — executed probes & test suite):
1. **Pre-removal check (`boot_sr.c:1604`)**: In `SA_MODE` (`createdb` is `SA_ONLY` per `src/executables/util_admin.c:996`), `boot_client_common()` (`boot_cl.c:341`) calls `sysprm_load_and_init_client(db_name, NULL)`, loading `[common]`, `[@db_name]`, `[standalone]`, `[service]`, and applying `force_value` entries (`pb_buffers=1024`, `xasl_cache_max_entries=-1`, `supplemental_log=0` from `util_sa.c:728-730`). In `SERVER_MODE` (`boot_sr.c:1599`), `sysprm_load_and_init(boot_Db_full_name, NULL, SYSPRM_LOAD_ALL)` loads `[@db_name]` before line 1604. `heap_oos_check_trigger_threshold_for_page_size(db_desired_pagesize)` (`boot_sr.c:1604`) validates `[@db_name]`'s threshold against the new page size before touching `databases.txt` or deleting the old database.
2. **Volume removal reload (`boot_sr.c:1713` -> `5334`)**: `cfg_find_db_list` (`databases_file.c:1012`) matches `db->name` with `strcmp`, and `check_new_database_name` (`util_common.c:142`) forbids `/`, `\`, `@`, and spaces. Thus `original_namebuf` (`%s%c%s`, `db->pathname`, `PATH_SEPARATOR`, `db->name`) yields `fileio_get_base_file_name(db_fullname) == db->name`. `sysprm_load_and_init(..., NULL, SYSPRM_LOAD_ALL)` (`boot_sr.c:5334`) now reloads `[common]` followed by `[@db_name]` (and `[standalone]`, `[service]`), and `sysprm_load_and_init_internal` (`system_parameter.c:6774-6780`) re-applies every `GET_PRM(i)->force_value`.
3. **Post-removal check & catalog creation (`boot_sr.c:1782` -> `5019`, `boot_cl.c:1080-1089`, `util_sa.c:784-805`)**: `boot_create_all_volumes` (`boot_sr.c:5019`) runs `heap_oos_check_trigger_threshold()` with `IO_PAGESIZE = db_desired_pagesize` and the preserved `[@db_name]` value. Subsequent `install_system_metadata()`, `catcls_compile_catalog_classes()`, and `sm_force_write_all_classes()` insert only system-class rows, where `heap_oos_inline_target_size()` (`heap_file.c:14350`) ignores `oos_trigger_threshold` when `oid_is_system_class(class_oid)` is true.
4. **Verification executed**: `test_oos_trigger_threshold.sh` (`startup`, `system`, `replace`) all passed (`exit=0`) against `/home/vimkim/.cub/install/CBRD-28268-pr-8849/debug_gcc`.

### Concurrency, Recovery, and HA Reconfirmation (`fbfea07d6c..4d404dfcdf`)
- **Concurrency — Not applicable**: `boot_sr.c:5334` executes only under `if (!BO_IS_SERVER_RESTARTED ())` during single-process offline deletion/replacement before transaction or vacuum threads exist.
- **Recovery — Not applicable**: The delta touches no WAL records, recovery functions (`rv_*`), DWB, checkpointing, or OOS slot-reuse/undo paths.
- **HA — Not applicable**: Offline `createdb -r` / `deletedb` / `copydb -r` paths do not ship or apply replication logs, and `sysprm_load_and_init(..., SYSPRM_LOAD_ALL)` does not alter HA replication protocol or applylogdb consumers.

---

## 3. Answer to the Shared Challenge Question
**No — the fix is complete for `createdb -r` and safe for `deletedb` and `boot_remove_all_volumes` path-handling, BUT it introduces a destructive regression in `xboot_copy` (`copydb -r src_db dst_db`) in `SA_MODE`.**

Specifically:
- **`createdb -r` (`xboot_initialize_server`)**: Fixed completely across both `[common]` and `[@db]` overrides (verified by `test_oos_trigger_threshold.sh replace`).
- **`deletedb` (`xboot_delete`)**: Safe (and arguably more accurate, since `deletedb` now loads `[@db_name]` instead of overwriting with `[common]`; verified by probe `deletedb dbdel` with `[@dbdel] oos_trigger_threshold=2000`, `rc=0`).
- **Unusual `db_fullname`**: `fileio_get_base_file_name(db_fullname)` (`file_io.c:5564`) strips directory prefixes before passing to `sysprm_load_and_init_internal`, which avoids `strncpy_bufsize(local_db_name, ...)` truncation (`DB_MAX_IDENTIFIER_LENGTH` = 255 in `system_parameter.c:6659`) on deep paths. A trailing `/` produces `""`, which `prm_read_and_parse_ini_file` (`system_parameter.c:7164`) ignores (`*db_name != '\0'`), falling back to `[common]`. (`db_fullname == NULL` would dereference `NULL` in `strrchr`, though `boot_remove_all_volumes` already requires non-NULL `db_fullname`.)
- **Error cleanup (`boot_sr.c:1864`)**: Passes `dirty_rem = true`, jumping to `error_rem_allvols:` at `boot_sr.c:5315` before line 5334.
- **Regression in `xboot_copy` (`copydb -r src_db dst_db`)**:
  In `SA_MODE` (`copydb` is `SA_ONLY`), `xboot_copy` (`boot_sr.c:4309-4317`) shuts down `src_db` (`BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES`, which does **not** call `sysprm_final()`), deletes `dst_db` via `xboot_delete(new_db_name, true, BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES)` (which now calls `boot_remove_all_volumes` -> `sysprm_load_and_init("dst_db", NULL, SYSPRM_LOAD_ALL)`), and then restarts `src_db` via `boot_restart_server(thread_p, false, from_dbname, ...)`. Because `boot_restart_server` only reloads `sysprm_load_and_init(db_name, ...)` under `#if defined(SERVER_MODE)` (`boot_sr.c:2040-2049`), `SA_MODE` skips the reload and checks `heap_oos_check_trigger_threshold()` (`boot_sr.c:2323`) against `src_db`'s page size using **`[@dst_db]`'s parameters**. Consequently, if `[@dst_db]` has an `oos_trigger_threshold` out of range for `src_db` (e.g., `8192` while `[common]` is `0` and `src_db` is 4K), `copydb -r src_db dst_db` **permanently deletes `dst_db` first and then fails to restart `src_db`**. On `fbfea07d6c`, `[@dst_db]` was not loaded (`NULL` was passed), so `[common]` (`0`) remained active and `copydb -r` succeeded.

---

## 4. Candidate Findings

### `F-01` (Attempt 2) — `P1` — `copydb -r src_db dst_db` (`xboot_copy`) deletes `dst_db` and then fails restarting `src_db` with `[@dst_db]`'s `oos_trigger_threshold`
- **Pinned Location**: `src/transaction/boot_sr.c:5334` (`boot_remove_all_volumes`), interacting with `src/transaction/boot_sr.c:4311-4317` (`xboot_copy`) and `src/transaction/boot_sr.c:2040-2049, 2323` (`boot_restart_server`).
- **Changed Hunk & Symbol**:
  - `boot_remove_all_volumes`: `sysprm_load_and_init (fileio_get_base_file_name (db_fullname), NULL, SYSPRM_LOAD_ALL)`
- **Reachable Preconditions, Configuration, Actors, Input**:
  - Utility: `cubrid copydb -r <src_db> <dst_db>` (`SA_ONLY`, `SA_MODE`).
  - `src_db` (4K page size) and `dst_db` (existing DB in `databases.txt`, e.g., 4K or 16K).
  - `cubrid.conf` has `[common] oos_trigger_threshold=0` (valid for `src_db`) and `[@dst_db] oos_trigger_threshold=8192` (valid for 16K, out of range `[988..3948]` for 4K `src_db`).
- **Violated Invariant**:
  - `boot_restart_server(..., from_dbname, ...)` must validate and execute using `from_dbname`'s effective system parameters (`[common]` + `[@from_dbname]`), not stale parameters left in process memory from a deleted target database (`[@new_db_name]`).
- **How the Delta Introduces / Exposes the Failure**:
  - At `fbfea07d6c`, `boot_remove_all_volumes` called `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)`, loading only `[common]`. When `[common]` was `0` and `[@dst_db]` was `8192`, `[@dst_db]` was never loaded, so `boot_restart_server(..., src_db, ...)` at `boot_sr.c:4317` validated `0` and succeeded.
  - At `4d404dfcdf`, `boot_remove_all_volumes` loads `[@dst_db]` (`8192`) during `xboot_delete(dst_db, ...)` (`boot_sr.c:4311`), which has already unlinked `dst_db`'s volumes and removed `dst_db` from `databases.txt`. Because `boot_server_all_finalize` receives `BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES` (skipping `sysprm_final()`) and `boot_restart_server` skips `sysprm_load_and_init(db_name, ...)` in `SA_MODE` (`boot_sr.c:2040`), `boot_restart_server` validates `8192` against `src_db`'s 4K page size (`boot_sr.c:2323`), fails with `ER_PRM_BAD_VALUE`, and leaves `dst_db` deleted.
  - *(Note: Even pre-delta, if `[common]` had `8192` and `[@src_db]` had `2000`, `xboot_delete` + `boot_restart_server` in `SA_MODE` failed similarly; the delta newly breaks the valid case where `[common]` is `0` and `[@dst_db]` overrides it.)*
- **Reproduction Command & Observed Output** (reproduced in `/tmp/copydb-repro2.m6Sk3o` against installed debug build `/home/vimkim/.cub/install/CBRD-28268-pr-8849/debug_gcc`):
  ```bash
  export CUBRID=/home/vimkim/.cub/install/CBRD-28268-pr-8849/debug_gcc
  export PATH="$CUBRID/bin:$PATH"
  work_dir=$(mktemp -d /tmp/copydb-repro2.XXXXXX)
  cd "$work_dir"
  export CUBRID_DATABASES="$work_dir/registry"
  export CUBRID_CONF_FILE="$work_dir/cubrid.conf"
  export CUBRID_TMP="$work_dir/tmp"
  unset CUBRID_OOS_TRIGGER_THRESHOLD
  mkdir -p "$CUBRID_DATABASES" "$CUBRID_TMP" "$work_dir/src_db" "$work_dir/dst_db"

  printf "[common]\noos_trigger_threshold=0\n" > "$CUBRID_CONF_FILE"
  cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=4K -F "$work_dir/src_db" src_db en_US.utf8 < /dev/null
  cubrid createdb --db-volume-size=20M --log-volume-size=20M --db-page-size=4K -F "$work_dir/dst_db" dst_db en_US.utf8 < /dev/null
  csql -S -u dba -c "create table t_dst_keep (a int); insert into t_dst_keep values (42);" dst_db < /dev/null

  printf "[common]\noos_trigger_threshold=0\n[@dst_db]\noos_trigger_threshold=8192\n" > "$CUBRID_CONF_FILE"
  cubrid copydb -r -F "$work_dir/dst_db" -L "$work_dir/dst_db" src_db dst_db < /dev/null
  ```
  - **Expected**: `copydb -r` replaces `dst_db` with a copy of `src_db` (exit `0`), or fails before deleting `dst_db`.
  - **Actual (`exit=1`)**:
    ```
    Unable to restart/initialize the database server. "oos_trigger_threshold": Unknown system parameter or bad value.
    ```
    And after failure, `databases.txt` no longer contains `dst_db` and `$work_dir/dst_db` has all volume/log files removed (`total 0` except `lob/`).
- **User Impact & Suggested Fix Direction**:
  - **Impact**: Destructive failure of `copydb -r` — target database `dst_db` is permanently deleted before `copydb -r` aborts restarting `src_db`.
  - **Fix direction**: In `xboot_copy` (`src/transaction/boot_sr.c:4316`), reload `from_dbname`'s system parameters via `sysprm_load_and_init (from_dbname, NULL, SYSPRM_LOAD_ALL)` (or check return status and handle error) before calling `boot_restart_server (thread_p, false, from_dbname, ...)`, or ensure `boot_restart_server` reloads `db_name` parameters in `SA_MODE` as well as `SERVER_MODE`. (Note: `sysprm_load_and_init_internal` automatically re-applies `force_value` such as `PB_NBUFFERS=1024`.)
- **Evidence Level**: Level 5 (reproduced in the affected `cubrid copydb -r` utility).
- **Coordinator Replay Status**: Ready for replay (self-contained command above; note `source-only` comparison against `fbfea07d6c`, executed on `4d404dfcdf`).

*(Unrelated pre-existing observation noted during probing: when `src_db` is 4K and `dst_db` is 16K, `cubrid copydb -r` hits a pre-existing debug assertion in `xboot_delete` -> `pgbuf_set_bcb_page_vpid` at `src/storage/page_buffer.c:6142`, exit `254`, due to reusing the 4K page buffer pool for a 16K database before `dst_db` is deleted.)*

---

## 5. Cleared Risks & Rejected Hypotheses
- **`createdb -r` losing `[@db]` overrides (`F-01` from Attempt 1)**: **Cleared** (Evidence Level 4). `boot_sr.c:5334` loads `[common]` + `[@db_name]` + `[standalone]` + `[service]` and re-applies `force_value`. Verified by `test_oos_trigger_threshold.sh replace` (`exit=0`), including `[common] oos_trigger_threshold=8192` + `[@oos_threshold_4k] oos_trigger_threshold=2000`.
- **Deep `db_fullname` truncation in `sysprm_load_and_init_internal`**: **Rejected** (Evidence Level 2/3). `boot_sr.c:5334` passes `fileio_get_base_file_name(db_fullname)` rather than the full path, so `strncpy_bufsize(local_db_name, db_name)` (`DB_MAX_IDENTIFIER_LENGTH` = 255) receives only the DB name.
- **`sysprm_set_force` (`PB_NBUFFERS`, `XASL_CACHE_MAX_ENTRIES`, `SUPPLEMENTAL_LOG`) wiped by `boot_remove_all_volumes`**: **Rejected** (Evidence Level 2/4). `sysprm_load_and_init_internal` (`system_parameter.c:6774-6780`) re-applies `GET_PRM(i)->force_value` after parsing `cubrid.conf`.
- **`createdb` catalog creation (`install_system_metadata`, `catcls_compile_catalog_classes`, `sm_force_write_all_classes`) affected by threshold reload**: **Cleared** (Evidence Level 2/4). `heap_oos_inline_target_size` (`heap_file.c:14350`) enforces the automatic inline target for system classes (`!oid_is_system_class(class_oid)`), and `createdb -r` with `[@db]` override completes cleanly.
- **`deletedb` (`xboot_delete`) regression with `[@db]`**: **Cleared** (Evidence Level 4). Probe `cubrid deletedb dbdel` with `[@dbdel] oos_trigger_threshold=2000` passed (`exit=0`) and cleanly removed volumes and `databases.txt` entry.

---

## 6. Coverage Status
- **`complete`** within assigned budget and scope. All `boot_remove_all_volumes` callers (`boot_sr.c:1713`, `1864`, `4877`), `xboot_initialize_server`, `xboot_copy`, `xboot_delete`, `boot_restart_server`, `sysprm_load_and_init_internal`, and `test_oos_trigger_threshold.sh` were inspected and probed against the built binaries.
