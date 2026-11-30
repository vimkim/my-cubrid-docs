# `storage-oos-recovery` Specialist Review Report — CUBRID PR #8849 (`CBRD-28268`)

## 1. Pinned Identity & Inspected Paths

- **Repository / Checkout**: `CUBRID/cubrid` at `/home/vimkim/gh/cb/CBRD-28268-pr-8849` (clean working tree)
- **Head SHA**: `fbfea07d6c00227fa1d9d78ddbf675567862e697` (verified via `git rev-parse HEAD`)
- **Base / Merge-base SHA (`origin/develop`)**: `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` (verified via `git merge-base origin/develop HEAD`)
- **Reviewed Patch**: `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-fbfea07d6c/diff.patch`
- **Review Mode**: `source-only` (read-only research subagent; no build or tests executed)

**Inspected Paths**:
- Changed files:
  - `src/storage/heap_file.c`, `src/storage/heap_file.h`
  - `src/storage/slotted_page.c`, `src/storage/slotted_page.h`
  - `src/storage/storage_common.c`, `src/storage/storage_common.h`
  - `src/transaction/boot_sr.c`
  - `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`
- Callers, siblings, and utilities inspected:
  - `src/transaction/boot_cl.c`, `src/compat/db_admin.c`, `src/compat/dbtype_def.h`
  - `src/executables/util_sa.c`, `src/executables/util_admin.c`
  - `src/communication/network_interface_cl.c`, `src/communication/network_interface_sr.cpp`
  - `src/base/system_parameter.c`, `src/base/error_manager.c`, `src/base/error_context.hpp`, `src/base/error_context.cpp`
  - `src/base/lock_free.c`, `src/base/lockfree_hashmap.hpp`, `src/base/lockfree_bitmap.cpp`, `src/base/memory_alloc.h`, `src/base/perf_monitor.c`
  - `src/thread/thread_manager.hpp`, `src/thread/thread_manager.cpp`, `src/thread/critical_section.h`, `src/thread/critical_section.c`
  - `src/storage/file_io.h`, `src/storage/file_io.c`, `src/storage/disk_manager.c`, `src/storage/system_catalog.c`, `src/storage/catalog_class.c`, `src/storage/heap_oos.cpp`, `src/storage/oos_file.cpp`
  - `src/transaction/locator_sr.c`, `src/transaction/log_tran_table.c`, `src/transaction/log_page_buffer.c`, `src/transaction/log_lsa.hpp`
  - `src/query/vacuum_oos.cpp`, `src/query/query_manager.c`, `src/query/scan_manager.c`, `src/query/list_file.c`, `src/query/partition.c`, `src/query/serial.c`

---

## 2. Checked Invariants & Safety Facts

### Invariant 1: Mathematical & Type Equivalence Across Page Sizes (Evidence Level 3)
- **Struct layout and page overhead constants**:
  - `FILEIO_PAGE_RESERVED` (`src/storage/file_io.h:166-176`) = `LOG_LSA` (8B, `src/transaction/log_lsa.hpp:38-44`) + `INT32` (4B) + `INT16` (2B) + 2×`unsigned char` (2B) + 2×`INT32` (8B) + `INT64` (8B) = **32 bytes**.
  - `FILEIO_PAGE_WATERMARK` (`src/storage/file_io.h:179-182`) = `LOG_LSA` = **8 bytes**.
  - `RESERVED_SIZE_IN_PAGE` (`src/storage/storage_common.c:44`) = `32 + 8` = **40 bytes**.
  - `SPAGE_HEADER` (`src/storage/slotted_page.h:64-82`) = 4×2B + 6×4B = **32 bytes** (asserted `sizeof (SPAGE_HEADER) % DOUBLE_ALIGNMENT == 0` at `src/storage/slotted_page.c:813`).
  - `SPAGE_SLOT` (`src/storage/slotted_page.h:86-91`) = 32 bits = **4 bytes** (asserted `sizeof (SPAGE_SLOT) == INT_ALIGNMENT` at `src/storage/slotted_page.c:814`).
  - `HEAP_CHAIN` (`src/storage/heap_file.c:288-296`) = `OID` (8B, `src/compat/dbtype_def.h:1046-1051`) + 2×`VPID` (2×8B, `src/compat/dbtype_def.h:957-961`) + `MVCCID` (`UINT64`, 8B) + `INT32` (4B) + 4B tail padding (8B alignment) = **40 bytes**; `HEAP_MAX_ALIGN` = `INT_ALIGNMENT` = **4 bytes** (`src/storage/heap_file.h:71`, `src/base/memory_alloc.h:68`), so `DB_ALIGN(sizeof(HEAP_CHAIN), HEAP_MAX_ALIGN)` = **40 bytes**.
- **Exact boundary values verified for 4K, 8K, 16K** (matching `unit_tests/oos/scripts/test_oos_trigger_threshold.sh:62-93` and `unit_tests/oos/sql/test_oos_sql_boundary.cpp:326`):
  - **4K (`io_page_size = 4096`)**:
    - `db_user_page_size_for_io_page_size(4096)` = `4096 - 40` = **`4056`**
    - `spage_max_record_size_for_page_size(4056)` = `4056 - 32 - 4` = **`4020`**
    - `heap_nonheader_page_capacity_for_page_size(4056)` = `4020 - 40` = **`3980`**
    - `heap_oos_auto_inline_target_size_for_page_size(4056)` = `DB_ALIGN_BELOW((3980 - 16) / 4, 4)` = `DB_ALIGN_BELOW(991, 4)` = **`988`** (`packed_size = 4*(988+4) = 3968 <= 3980`; `next_packed_size = 4*(992+4) = 3984 > 3980`)
    - `heap_max_slotted_reclength_for_page_size(4056)` = `DB_ALIGN_BELOW(4020 - 40 - 32, 4)` = **`3948`**
  - **8K (`io_page_size = 8192`)**:
    - `db_user_page_size_for_io_page_size(8192)` = `8192 - 40` = **`8152`**
    - `spage_max_record_size_for_page_size(8152)` = `8152 - 36` = **`8116`**
    - `heap_nonheader_page_capacity_for_page_size(8152)` = `8116 - 40` = **`8076`**
    - `heap_oos_auto_inline_target_size_for_page_size(8152)` = `DB_ALIGN_BELOW((8076 - 16) / 4, 4)` = `DB_ALIGN_BELOW(2015, 4)` = **`2012`** (`packed_size = 8064 <= 8076`; `next_packed_size = 8080 > 8076`)
    - `heap_max_slotted_reclength_for_page_size(8152)` = `DB_ALIGN_BELOW(8116 - 72, 4)` = **`8044`**
  - **16K (`io_page_size = 16384`)**:
    - `db_user_page_size_for_io_page_size(16384)` = `16384 - 40` = **`16344`**
    - `spage_max_record_size_for_page_size(16344)` = `16344 - 36` = **`16308`**
    - `heap_nonheader_page_capacity_for_page_size(16344)` = `16308 - 40` = **`16268`**
    - `heap_oos_auto_inline_target_size_for_page_size(16344)` = `DB_ALIGN_BELOW((16268 - 16) / 4, 4)` = `DB_ALIGN_BELOW(4063, 4)` = **`4060`** (`packed_size = 16256 <= 16268`; `next_packed_size = 16272 > 16268`)
    - `heap_max_slotted_reclength_for_page_size(16344)` = `DB_ALIGN_BELOW(16308 - 72, 4)` = **`16236`**
- **Equivalence of old vs. new `heap_oos_check_trigger_threshold()`** (Evidence Level 3):
  - `db_set_page_size` (`src/storage/storage_common.c:73-74`) sets `db_Io_page_size = find_valid_page_size(io_page_size)` and `db_User_page_size = db_user_page_size_for_io_page_size(db_Io_page_size)`.
  - `spage_boot` (`src/storage/slotted_page.c:816`) sets `spage_User_page_size = DB_PAGESIZE`. `SPAGE_DB_PAGESIZE` (`src/storage/slotted_page.c:70-71`) asserts `spage_User_page_size == DB_PAGESIZE` whenever `spage_User_page_size != 0`, and evaluates to `DB_PAGESIZE`.
  - Every caller of `spage_max_record_size()` / `heap_manager_initialize()` / `heap_oos_check_trigger_threshold()` (`boot_sr.c:2309-2323`, `5009-5019`, `5593-5603`) executes `log_get_io_page_size` or `db_set_page_size` -> `spage_boot` -> `heap_manager_initialize` -> `heap_oos_check_trigger_threshold` in sequence, so `SPAGE_DB_PAGESIZE == DB_PAGESIZE == db_user_page_size_for_io_page_size(IO_PAGESIZE)` and `heap_Maxslotted_reclength == heap_max_slotted_reclength_for_page_size(DB_PAGESIZE)`.
- **Integer underflow / signed-to-`(UINT64)` cast safety** (Evidence Level 3):
  - `heap_oos_check_trigger_threshold_for_page_size(io_page_size)` (`src/storage/heap_file.c:14324-14336`) passes `io_page_size` through `db_user_page_size_for_io_page_size(io_page_size)` -> `find_valid_page_size(io_page_size)` (`src/storage/storage_common.c:125-177`). Any `PGLENGTH` (`INT16`) `<= 0` or `< IO_MIN_PAGE_SIZE (4096)` is clamped to `4096`, and any `> IO_MAX_PAGE_SIZE (16384)` is clamped to `16384`. Thus `db_page_size` inside `heap_oos_check_trigger_threshold_for_page_size` is strictly one of `{4056, 8152, 16344}`, and the bounds returned by `heap_oos_auto_inline_target_size_for_page_size` (`>= 988`) and `heap_max_slotted_reclength_for_page_size` (`>= 3948`) are strictly positive, making the `(UINT64)` casts safe.
  - Note on `spage_max_record_size_for_page_size(PGLENGTH db_page_size)` (`src/storage/slotted_page.c:854-857`): `db_page_size - sizeof(SPAGE_HEADER) - sizeof(SPAGE_SLOT)` subtracts `size_t` from `PGLENGTH`. All existing callers pass `DB_PAGESIZE` or `db_user_page_size_for_io_page_size(...)` (`>= 4056 > 36`), so no underflow occurs on any reachable path. (If a future direct caller passed `db_page_size < 36`, `size_t` wraparound + narrowing to `int` would yield a negative `int`.)

### Invariant 2: Other Destructive Utilities & Threshold Check Call Sites (Evidence Level 2-3)
- **`copydb -r`** (`src/executables/util_sa.c:1386-1481`, `src/transaction/boot_sr.c:4090-4332`):
  - `copydb` first calls `db_restart(..., src_db_name)` (`util_sa.c:1454`), which runs `boot_restart_server(..., from_backup=false)` and validates `heap_oos_check_trigger_threshold()` (`boot_sr.c:2323`) for `src_db_name`'s IO page size before entering `xboot_copy`.
  - When `overwrite == true` (`copydb -r`), `xboot_copy` (`boot_sr.c:4309-4321`) shuts down, deletes `new_db_name` (`xboot_delete`), and restarts `from_dbname` (`boot_restart_server`). Because `copydb` preserves `from_dbname`'s IO page size (no `--db-page-size` option exists) and `from_dbname`'s threshold was already validated at `util_sa.c:1454`, `copydb -r` will not fail on `oos_trigger_threshold` after deleting `new_db_name` (unless `cubrid.conf` was externally modified mid-command).
- **`restoredb`** (`src/executables/util_sa.c:1062-1163`, `src/transaction/boot_sr.c:2319-2328`):
  - Calls `boot_restart_from_backup` -> `boot_restart_server(..., from_backup=true)`. Line `2321` (`if (from_backup == false)`) skips `heap_oos_check_trigger_threshold()`, preventing `restoredb` from failing after `logpb_restore` has overwritten volumes.
- **`renamedb`** (`src/executables/util_sa.c:1179-1253`, `src/transaction/boot_sr.c:4485-4720`):
  - Calls `db_restart(..., src_db_name)` (`util_sa.c:1232`) -> checks `heap_oos_check_trigger_threshold()` before `boot_soft_rename` (`util_sa.c:1239`) renames volumes or edits `databases.txt`.
- **`deletedb`** (`src/executables/util_sa.c:863`, `src/transaction/boot_sr.c:4746`):
  - Does not call `heap_oos_check_trigger_threshold*`; deletion succeeds regardless of `oos_trigger_threshold`.
- **`boot_restart_server`** (`src/transaction/boot_sr.c:2321-2328`) and **`xboot_emergency_patch`** (`src/transaction/boot_sr.c:5603`):
  - Both check `heap_oos_check_trigger_threshold()` after `log_get_io_page_size` (or `db_set_page_size(IO_DEFAULT_PAGE_SIZE, IO_DEFAULT_PAGE_SIZE)` at `boot_sr.c:5581` if `recreate_log != 0`), `spage_boot`, and `heap_manager_initialize`, before `boot_mount` or modifying any volume/log.
- **`heap_oos.cpp`, `oos_file.cpp`, `vacuum_oos.cpp`**:
  - `src/storage/heap_oos.cpp:129` calls `heap_oos_inline_target_size(class_oid)`, which reads `PRM_ID_OOS_TRIGGER_THRESHOLD` directly for non-system classes (`src/storage/heap_file.c:14347-14356`) or falls back to `heap_oos_auto_inline_target_size()` (system classes / `threshold == 0`), relying on boot/create-time validation to keep `oos_trigger_threshold` within `[auto_inline_target, max_slotted_reclength]`.
  - `src/storage/oos_file.cpp` and `src/query/vacuum_oos.cpp` do not read `PRM_ID_OOS_TRIGGER_THRESHOLD` or call `heap_oos_check_trigger_threshold*`; `oos_file.cpp:2337,2624,4557` only use `spage_max_record_size()`.

---

## 3. Answer to the Shared Challenge Question

> "Does the early `heap_oos_check_trigger_threshold_for_page_size (db_desired_pagesize)` check in `xboot_initialize_server ()` (`src/transaction/boot_sr.c:1604`) leave any partial side effect (...) or diverge from the later post-`db_set_page_size` check in `boot_create_all_volumes ()` across `createdb`, `createdb -r`, `SA_MODE`, `SERVER_MODE`, `[@dbname]` vs `[common]` config sections, or non-standard `--db-page-size` values?"

1. **Filesystem side effect (`mkdir(lob_path)` vs. `databases.txt` & existing volumes)** (Evidence Level 2-3):
   - **`databases.txt` and existing DB volumes**: **No side effect.** Volume removal (`boot_remove_all_volumes` at `boot_sr.c:1713`), `databases.txt` locking/reading (`boot_sr.c:1664-1689`), symlinking (`boot_sr.c:1753-1758`), and `databases.txt` updates (`boot_sr.c:1789-1858`) all occur *after* line `1604`.
   - **`mkdir(lob_path)`**: **Yes, a minor directory-creation side effect exists.** In `xboot_initialize_server`, `es_get_type(lob_pathbuf) == ES_POSIX` runs at `boot_sr.c:1560-1582`, calling `er_set(ER_NOTIFICATION_SEVERITY, ... ER_BO_DIRECTORY_DOESNOT_EXIST)` (`1573`) and `mkdir(lob_path, 0700)` (`1574`) *before* line `1604`. (When `-L` is omitted, `boot_check_and_fill_db_path_info` at `boot_cl.c:415-421` sets `lob_path` to `file:<db_path>/lob`.) On `createdb` in a fresh directory or `createdb -r` with a new `-F`/`-L` path where `lob_path` does not yet exist, failing at line `1604` leaves the newly created empty `lob_path` directory on disk (not removed by `exit_on_error`), whereas in `createdb -r` over an existing DB whose `lob` directory already exists, `realpath` succeeds at `1566` and `mkdir` is skipped.
   - Outside `xboot_initialize_server`, `createdb` (`util_sa.c:626, 720, 725`) has already opened `-o` output file, printed the `"Creating database..."` banner, and initialized `<db>_createdb.err` via `er_init` (identical to any early failure in `db_init`).
2. **Error stack / warning state** (Evidence Level 2-3):
   - On **failure** at `boot_sr.c:1604`, `heap_oos_check_trigger_threshold_for_page_size` sets `ER_ERROR_SEVERITY` / `ER_PRM_BAD_VALUE` (`heap_file.c:14332`). `exit_on_error` executes `er_stack_push()` (`1937`), `boot_server_all_finalize(...)` (`1938`), and `er_stack_pop()` (`1939`), preserving `ER_PRM_BAD_VALUE` as `er_errid()` for `boot_initialize_client` (`boot_cl.c:1061-1068`).
   - On **success** at `boot_sr.c:1604` with a non-power-of-2 `db_desired_pagesize` (only reachable via direct `db_init` API, not `createdb` CLI), `find_valid_page_size` (`storage_common.c:172`) calls `er_set(ER_WARNING_SEVERITY, ... ER_DTSR_BAD_PAGESIZE)` a second time (after `boot_cl.c:996`, and before `boot_sr.c:1763`), writing an extra warning to the error log and leaving `ER_DTSR_BAD_PAGESIZE` (`ER_WARNING_SEVERITY`) in `crt_error` until overwritten or cleared (already pre-existing at `boot_sr.c:1763`).
3. **Uninitialized `boot_server_all_finalize` / `cubthread::finalize` crash or leak** (Evidence Level 3):
   - **In `SA_MODE` (the only reachable execution mode)**: **Safe — no crash and no double-free/leak.**
     - `CREATEDB` is `SA_ONLY` (`src/executables/util_admin.c:996`), `boot_initialize_client` is `#if defined(SA_MODE)` (`boot_cl.c:929-1119`), and `sboot_initialize_server` in `SERVER_MODE` immediately aborts (`src/communication/network_interface_sr.cpp:4517-4520`).
     - In `SA_MODE`, `csect_enter` and `csect_exit` are compiled-out no-ops (`src/thread/critical_section.h:202,204`), so `locator_finalize(NULL)`, `catcls_finalize_class_oid_to_oid_hash_table(NULL)`, `partition_cache_finalize(NULL)`, and `qmgr_finalize(NULL)` never call `thread_get_thread_entry_info()`.
     - All other `boot_server_all_finalize` callees (`logtb_finalize_global_unique_stats_table`, `spage_finalize` -> `spage_Saving_hashmap.destroy()`, `catalog_finalize` -> `catalog_Hashmap.destroy()`, `qmgr_finalize`, `heap_manager_finalize`, `fileio_dismount_all`, `disk_manager_final`, `serial_finalize_cache_pool`, `thread_return_lock_free_transaction_entries`, `lf_destroy_transaction_systems`, `perfmon_finalize`) safely handle uninitialized/NULL state. `perfmon_finalize()` uses `free_and_init` (`src/base/perf_monitor.c:3307-3325`), so calling it in both `boot_server_all_finalize` and `boot_restart_failure_cleanup` (`boot_cl.c:703`) is idempotent. `cubthread::finalize()` (`src/thread/thread_manager.cpp:362-377`) deletes `NULL` `Main_entry_p` / `Manager`.
   - **In `SERVER_MODE` (if ever invoked directly — currently unreachable)**: Pre-existing hazard (shared with `boot_sr.c:1493, 1517, 1534, 1578`) because `locator_finalize(NULL)` calls `csect_enter(NULL, ...)` -> `csect_enter_critical_section` (`src/thread/critical_section.c:487`) -> `thread_get_thread_entry_info()` -> `cubthread::get_entry()` (`src/thread/thread_manager.cpp:446`), which asserts/dereferences `tl_Entry_p` (`NULL` prior to `cubthread::initialize` at `boot_sr.c:1651`).
4. **Page-size / config-section evaluation & parity with `boot_create_all_volumes ()`** (Evidence Level 3):
   - **`createdb` and `createdb -r` (`SA_MODE`)**:
     - `createdb` loads `[common]`, `[@<database_name>]`, `[standalone]`, `[service]` via `sysprm_load_and_init(database_name, NULL, SYSPRM_LOAD_ALL)` (`util_sa.c:486`), then `boot_client_common` reloads them via `sysprm_load_and_init_client(client_credential->get_db_name(), conf_file)` (`boot_cl.c:341`, using `SYSPRM_LOAD_ALL`, `system_parameter.c:6872`). Note `createdb` sets `db_page_size = IO_PAGESIZE` at `util_sa.c:512` *after* `sysprm_load_and_init(database_name, ...)`, so `[@dbname]` `io_page_size` and `oos_trigger_threshold` are both honored.
     - In `SA_MODE`, `boot_sr.c:1599` is `#if defined(SERVER_MODE)` (compiled out), and nothing reloads `sysprm` between `boot_sr.c:1604` and `boot_sr.c:5019`.
   - **`SERVER_MODE` (if reached)**: `boot_sr.c:1599` calls `sysprm_load_and_init(boot_Db_full_name, NULL, SYSPRM_LOAD_ALL)`. `sysprm_load_and_init_internal` (`src/base/system_parameter.c:6659-6665`) runs `basename(local_db_name)` to extract `<dbname>`, loading `[common]`, `[@<dbname>]`, `[service]` before line `1604`.
   - **Non-standard `--db-page-size` values**:
     - CLI `createdb` normalizes `db_page_size` via `make_valid_page_size` (`util_sa.c:366-391, 529`) to `{4096, 8192, 16384}` before `db_init`.
     - Direct `db_init` API (`src/compat/db_admin.c:383-397`) clamps to `[4096, 16384]` without power-of-2 rounding, passing e.g. `5000` into `boot_initialize_client` -> `xboot_initialize_server`. Both `db_user_page_size_for_io_page_size(db_desired_pagesize)` (`boot_sr.c:1604` via `heap_oos_check_trigger_threshold_for_page_size`) and `db_set_page_size(db_desired_pagesize, ...)` (`boot_sr.c:1763`) call the exact same `find_valid_page_size(db_desired_pagesize) - RESERVED_SIZE_IN_PAGE` (`storage_common.c:73-74, 95-98`).
   - **Parity conclusion**: Across `createdb`, `createdb -r`, `SA_MODE`, `SERVER_MODE`, `[@dbname]` vs `[common]`, and non-standard `--db-page-size` values, `heap_oos_check_trigger_threshold_for_page_size(db_desired_pagesize)` at `boot_sr.c:1604` computes the **exact same threshold range and result** as `heap_oos_check_trigger_threshold()` in `boot_create_all_volumes()` (`boot_sr.c:5019`). (Even though `boot_remove_all_volumes` at `boot_sr.c:1713` may temporarily set `db_Io_page_size`/`db_User_page_size` to the replaced DB's page size via `log_get_io_page_size` at `5350`, `boot_sr.c:1763` resets them to `db_desired_pagesize` before `boot_create_all_volumes` runs.)

---

## 4. Concurrency, Recovery, and HA Applicability Assessment

- **Concurrency — Not Applicable**:
  - All added helper functions (`db_user_page_size_for_io_page_size` in `src/storage/storage_common.c:95`, `spage_max_record_size_for_page_size` in `src/storage/slotted_page.c:854`, `heap_max_slotted_reclength_for_page_size` in `src/storage/heap_file.c:3968`, `heap_oos_auto_inline_target_size_for_page_size` in `src/storage/heap_file.c:14283`, `heap_oos_check_trigger_threshold_for_page_size` in `src/storage/heap_file.c:14324`, `heap_nonheader_page_capacity_for_page_size` in `src/storage/heap_file.c:30424`) are pure functions of their `PGLENGTH` argument and immutable-during-boot `PRM_ID_OOS_TRIGGER_THRESHOLD` (`PRM_CLEAR_DYNAMIC_FLAG`, `src/base/system_parameter.c:5847`). They mutate no globals, take no locks/latches/atomics, and touch no lock-free structures.
  - The new check in `xboot_initialize_server` (`src/transaction/boot_sr.c:1604`) runs single-threaded during `createdb` (`SA_MODE`) before `cubthread::initialize` (`boot_sr.c:1651`) or any worker/daemon threads exist.
- **Recovery — Not Applicable**:
  - No WAL log records (`LOG_RCVINDEX`, `RV_fun[]`, `LOG_RECTYPE`), LSA ordering, checkpointing, DWB, crash undo/redo, `spage_insert_for_recovery` / `spage_delete_for_recovery`, or vacuum/OOS reclamation paths are modified.
  - `xboot_initialize_server` check (`boot_sr.c:1604`) runs before `log_create`/`log_initialize` (`boot_sr.c:5026-5031`) and before `boot_remove_all_volumes` (`boot_sr.c:1713`), so on failure no database log or recovery state is created or damaged. `boot_restart_server` (`boot_sr.c:2321`) still skips the threshold check during `restoredb` (`from_backup == true`).
- **HA — Not Applicable**:
  - No replication log production, shipping, `log_applier.c` replay, failover/fencing, or on-disk/protocol record layouts are changed. `PRM_ID_OOS_TRIGGER_THRESHOLD` validation semantics on server startup (`boot_sr.c:2323`) are unchanged.

---

## 5. Candidate Findings

- **Stable Local ID**: `STOR-OOS-REC-1`
- **Proposed Priority**: P3 (Low)
- **Failure Statement**: `xboot_initialize_server()` creates `lob_path` on disk (`mkdir(lob_path, 0700)`) before running the early `heap_oos_check_trigger_threshold_for_page_size(db_desired_pagesize)` check, leaving behind an empty `lob` directory if the threshold check fails.
- **Location**: `src/transaction/boot_sr.c:1560-1582` (`mkdir(lob_path, 0700)` at `:1574`) relative to `src/transaction/boot_sr.c:1604-1608` (`xboot_initialize_server()`).
- **Preconditions / Configuration / Actors / Input**:
  - `cubrid createdb` (or `cubrid createdb -r` when `-F <new_db_path>` or `-L <new_lob_path>` points to a non-existent `lob` directory) with an out-of-range `oos_trigger_threshold` in `cubrid.conf`.
- **Violated Invariant**: Failing validation before side-effecting filesystem creation during `createdb` / `createdb -r` (`xboot_initialize_server()`).
- **Source Argument & Missing Execution**:
  - In `boot_check_and_fill_db_path_info()` (`src/transaction/boot_cl.c:415-421`), omitting `-L` defaults `lob_path` to `file:<db_path>/lob`. In `xboot_initialize_server()`, lines `1560-1582` run `realpath(lob_path, ...)` and, if missing, `mkdir(lob_path, 0700)` (`:1574`) before line `1604` checks `heap_oos_check_trigger_threshold_for_page_size(db_desired_pagesize)`. The `exit_on_error` handler (`:1913-1944`) does not `rmdir(lob_path)`.
  - `source-only`: read-only review; not executed. Cheapest check: run `cubrid createdb` with `-F "$tmp_empty_dir"` and `oos_trigger_threshold=3949` (`--db-page-size=4K`) and verify whether `"$tmp_empty_dir/lob"` exists after `createdb` exits non-zero.
- **How Reviewed Change Introduces/Exposes Failure**:
  - Previously `createdb` failed inside `boot_create_all_volumes()` (`boot_sr.c:5019`), after `mkdir(lob_path)` and (for `-r`) after deleting the replaced DB. Moving the check to `boot_sr.c:1604` protects the replaced DB and `databases.txt`, but stops just *after* `mkdir(lob_path, 0700)`.
- **User Impact & Suggested Fix Direction**:
  - Impact is minor (an empty `lob` directory left in `-F` or `-L`, no data loss or `databases.txt` corruption; `createdb -r` in-place at an existing DB path whose `lob` dir already exists is unaffected).
  - Fix direction: Move `heap_oos_check_trigger_threshold_for_page_size(db_desired_pagesize)` before the `lob_path` `mkdir` block (either immediately after `boot_Db_full_name` is composed and `sysprm_load_and_init` runs in `SERVER_MODE`, or compose `boot_Db_full_name` and check the threshold before `mkdir(lob_path, 0700)`).
- **Evidence Level**: Level 3 (complete path argument in `source-only` mode).

---

## 6. Cleared Risks & Rejected Hypotheses

1. **Threshold range mismatch between `boot_sr.c:1604` and `boot_sr.c:5019` (`boot_create_all_volumes`)**: **Cleared** (Evidence Level 3). Both paths resolve the exact same `find_valid_page_size(db_desired_pagesize) - RESERVED_SIZE_IN_PAGE` and read the same `PRM_ID_OOS_TRIGGER_THRESHOLD`.
2. **4K / 8K / 16K rounding or alignment divergence between old and new helpers**: **Cleared** (Evidence Level 3). Exact values (`[988, 3948]` for 4K, `[2012, 8044]` for 8K, `[4060, 16236]` for 16K) match the pre-PR `heap_oos_auto_inline_target_size()` and `heap_Maxslotted_reclength` calculations bit-for-bit.
3. **Crash or leak in `boot_server_all_finalize` / `cubthread::finalize` on early `exit_on_error` in `SA_MODE`**: **Cleared** (Evidence Level 3). Verified all 16 finalizer callees in `boot_server_all_finalize` (`boot_sr.c:3976-4027`) and `cubthread::finalize` (`thread_manager.cpp:362-377`), plus `SA_MODE` `csect_enter` macro (`critical_section.h:202`) and idempotency of `perfmon_finalize()` (`perf_monitor.c:3307-3325`) with `boot_restart_failure_cleanup()` (`boot_cl.c:703`).
4. **Destructive threshold failure in `copydb -r`, `restoredb`, `renamedb`, `deletedb`, `xboot_emergency_patch`**: **Cleared** (Evidence Level 2-3). `copydb -r` validates `from_dbname` before `xboot_delete(new_db_name)` (`util_sa.c:1454`, `boot_sr.c:4311`); `restoredb` skips the check (`boot_sr.c:2321`); `renamedb` validates before rename (`util_sa.c:1232`); `deletedb` skips the check; `xboot_emergency_patch` checks before `boot_mount` (`boot_sr.c:5603`).
5. **Latent `SERVER_MODE` `exit_on_error` crash (`locator_finalize(NULL)` -> `csect_enter(NULL, ...)` before `cubthread::initialize`)**: **Rejected as a reachable regression** (Evidence Level 2-3). `sboot_initialize_server` aborts immediately (`network_interface_sr.cpp:4517-4520`) and `CREATEDB` is `SA_ONLY` (`util_admin.c:996`); no `SERVER_MODE` caller invokes `xboot_initialize_server` (and lines `1493, 1517, 1534, 1578` already share the same pre-existing pattern).
6. **Signed/unsigned underflow in `spage_max_record_size_for_page_size(db_page_size)`**: **Cleared for all reachable callers** (Evidence Level 3). All callers pass `DB_PAGESIZE` or `db_user_page_size_for_io_page_size(...)` (`>= 4056`).

---

## 7. Open Questions / Coverage Gaps & Coverage Status

- **Coverage Status**: `partial` (complete static/source trace across all assigned files, callers, and utilities at Level 2-3; runtime execution Level 4-5 not performed because this is a read-only `research` subagent).
- **Open Execution Checks for Coordinator**:
  - Run `ctest --test-dir <build_dir> -R test_oos_trigger_threshold --output-on-failure` (including `test_oos_trigger_threshold_replace`) to obtain Level 4-5 execution evidence.
  - Optional cheap probe for `STOR-OOS-REC-1`: run `createdb --db-page-size=4K -F <fresh_dir>` with `oos_trigger_threshold=3949` and check whether `<fresh_dir>/lob` is created despite failure.
