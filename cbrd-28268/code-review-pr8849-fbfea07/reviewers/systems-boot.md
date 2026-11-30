# `systems-boot` Specialist Review — PR #8849 (CBRD-28268)

## 1. Pinned Identity & Inspected Paths
- **Repository**: `CUBRID/cubrid` (`/home/vimkim/gh/cb/CBRD-28268-pr-8849`)
- **Base SHA (`origin/develop`)**: `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
- **Head SHA**: `fbfea07d6c00227fa1d9d78ddbf675567862e697`
- **Merge-base SHA**: `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
- **Diff inspected**: `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8849-fbfea07d6c/diff.patch`
- **Coverage status**: `partial` — source, CMake build-mode boundaries, and GNU indent formatting (`indent -l120 -lc120`) were checked on the pinned snapshot; runtime execution was not performed (read-only `research` subagent).
- **Inspected paths**:
  - Primary: `src/transaction/boot_sr.c`, `src/storage/storage_common.c`, `src/storage/storage_common.h`, `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`
  - Additional diff files: `src/storage/heap_file.c`, `src/storage/heap_file.h`, `src/storage/slotted_page.c`, `src/storage/slotted_page.h`
  - Callers & infrastructure: `src/executables/util_sa.c`, `src/compat/db_admin.c`, `src/transaction/boot_cl.c`, `src/communication/network_interface_cl.c`, `src/communication/network_interface_sr.cpp`, `src/base/system_parameter.c`, `src/base/error_manager.c`, `src/base/error_context.hpp`, `src/base/error_context.cpp`, `src/base/environment_variable.c`, `src/base/perf_monitor.c`, `src/base/lock_free.c`, `src/base/lock_free.h`, `src/base/lockfree_hashmap.hpp`, `src/thread/thread_manager.cpp`, `src/thread/thread_manager.hpp`, `src/thread/critical_section.c`, `src/thread/critical_section.h`, `src/storage/file_io.c`, `src/storage/file_io.h`, `src/storage/disk_manager.c`, `src/storage/catalog_class.c`, `src/storage/system_catalog.c`, `src/storage/oos_file.cpp`, `src/transaction/locator_sr.c`, `src/transaction/log_tran_table.c`, `src/query/query_manager.c`, `src/query/scan_manager.c`, `src/query/list_file.c`, `src/query/partition.c`, `src/query/serial.c`, `cs/CMakeLists.txt`, `sa/CMakeLists.txt`, `cubrid/CMakeLists.txt`, `.github/workflows/check.yml`, `.github/workflows/codestyle.sh`, `src/AGENTS.md`, `src/transaction/AGENTS.md`, `unit_tests/oos/AGENTS.md`

## 2. Checked Invariants & Safety Facts

1. **Build modes & C++17 compilation boundaries** — **Evidence Level 3 (complete path/build-config argument)**
   - `src/storage/storage_common.c` compiles as C++17 (`PROPERTIES LANGUAGE CXX`) in all three engine libraries: `cs/CMakeLists.txt:397,562` (`CS_MODE`), `sa/CMakeLists.txt:566,729` (`SA_MODE`), and `cubrid/CMakeLists.txt:578,693` (`SERVER_MODE`). `db_user_page_size_for_io_page_size()` (`src/storage/storage_common.c:95-98`, `src/storage/storage_common.h:649`) uses only `PGLENGTH`, `find_valid_page_size()`, and `RESERVED_SIZE_IN_PAGE` (`file_io.h`), with no `SERVER_MODE`/`SA_MODE`-only symbols.
   - `src/transaction/boot_sr.c` compiles as C++17 in `sa/CMakeLists.txt:464,729` and `cubrid/CMakeLists.txt:479,693` (excluded from `cubridcs`). `heap_oos_check_trigger_threshold_for_page_size()` is declared in `src/storage/heap_file.h:846`, which `boot_sr.c:56` already includes.
   - `memory_wrapper.hpp` include order (`.github/workflows/check.yml:250-290`): verified exact `// XXX: SHOULD BE THE LAST INCLUDE HEADER` + `#include "memory_wrapper.hpp"` in `src/storage/storage_common.c:40-41`, `src/transaction/boot_sr.c:111-112`, `src/storage/slotted_page.c:53-54`, `src/storage/heap_file.c:104-105`.
   - GNU `indent 2.2.11` (`indent -l120 -lc120`): verified locally against all 7 modified `.c`/`.h` files — zero formatting diffs.

2. **Integer types & arithmetic** — **Evidence Level 3 (complete source path argument)**
   - `PGLENGTH` is `INT16` (`src/storage/storage_common.h:84`). `db_user_page_size_for_io_page_size(io_page_size)` (`src/storage/storage_common.c:97`) calls `find_valid_page_size(io_page_size)`, which clamps to `[IO_MIN_PAGE_SIZE, IO_MAX_PAGE_SIZE]` (`[4096, 16384]`, `storage_common.h:92-93`) and rounds up to a power of 2, then subtracts `RESERVED_SIZE_IN_PAGE` (`sizeof(FILEIO_PAGE_RESERVED) + sizeof(FILEIO_PAGE_WATERMARK)`). Because `find_valid_page_size(...) >= 4096 > RESERVED_SIZE_IN_PAGE`, subtraction cannot underflow `size_t` or overflow `INT16`.
   - `spage_max_record_size_for_page_size(PGLENGTH db_page_size)` (`src/storage/slotted_page.c:146-149`), `heap_max_slotted_reclength_for_page_size()`, `heap_nonheader_page_capacity_for_page_size()`, and `heap_oos_auto_inline_target_size_for_page_size()` (`src/storage/heap_file.c:3968-3973, 14283-14299, 30424`) are exact parameterized extractions of the existing `DB_PAGESIZE` formulas. `heap_oos_check_trigger_threshold_for_page_size()` (`heap_file.c:14324-14336`) compares `UINT64 oos_trigger_threshold` (`prm_Def[]` enforces `[0, IO_MAX_PAGE_SIZE]` in `system_parameter.c:5843-5854`) against positive `int` bounds cast to `UINT64`.

3. **Early `goto exit_on_error;` cleanup & error propagation in `SA_MODE`** — **Evidence Level 3 (complete path argument)**
   - In production, `xboot_initialize_server()` is only invoked in `SA_MODE`: `createdb()` (`util_sa.c:758`) -> `db_init()` (`db_admin.c:427`) -> `boot_initialize_client()` (`boot_cl.c:1055`) -> `boot_initialize_server()` (`network_interface_cl.c:3960`, compiled out in `CS_MODE`, absent from `cubrid/CMakeLists.txt`). `sboot_initialize_server()` (`network_interface_sr.cpp:4517-4520`) immediately sends abort to the client.
   - When `boot_sr.c:1604` fails (`ER_PRM_BAD_VALUE` set at `heap_file.c:14332`) and jumps to `exit_on_error:` (`boot_sr.c:1913-1945`):
     - `cubthread::initialize(thread_p)` (`boot_sr.c:1651`) has not run yet (`thread_p == NULL`, `Main_entry_p == NULL`, `Manager == NULL`).
     - In `SA_MODE`, `csect_enter` / `csect_exit` compile out (`critical_section.h:202,204`), so `locator_finalize(NULL)`, `qmgr_finalize(NULL)`, `catcls_finalize_class_oid_to_oid_hash_table(NULL)`, and `partition_cache_finalize(NULL)` do not call `thread_get_thread_entry_info()`.
     - All remaining finalizers inside `boot_server_all_finalize(NULL, ER_THREAD_FINAL, BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES)` (`boot_sr.c:3976-4027`) guard against uninitialized state (`spage_Saving_hashmap`, `catalog_Hashmap`, `qfile_sort_list_Freelist`, `scan_Iscan_oid_buf_list`, `heap_Classrepr`, `heap_Guesschn`, `oos_Bestspace`, `heap_Hfid_table`, `disk_Cache`, `serial_Cache_initialized`, `log_Gl.unique_stats_table.initialized`, `cubthread::return_lock_free_transaction_entries()`, `lf_destroy_transaction_systems()`).
     - `er_stack_push()` (`boot_sr.c:1937`) saves `ER_PRM_BAD_VALUE` before `boot_server_status(BOOT_SERVER_DOWN)` logs `ER_BO_SERVER_STATUS`, and `er_stack_pop()` (`boot_sr.c:1939`) restores `ER_PRM_BAD_VALUE`.
     - `cubthread::finalize()` (`boot_sr.c:1942`, `thread_manager.cpp:362-377`) deletes `NULL` pointers safely.
     - `perfmon_finalize()` (`perf_monitor.c:3307-3336`) uses `free_and_init`, so the subsequent call in `boot_restart_failure_cleanup()` (`boot_cl.c:703`) does not double-free pointers.
     - `exit_server_no_thread_entry()` (`network_interface_cl.c:170-178`) calls `er_restore_last_error()` (`error_manager.c:2357`) with an empty error stack (since `boot_cl.c:1012` called `er_clear()` before `enter_server_no_thread_entry()`), preserving `ER_PRM_BAD_VALUE` through `boot_initialize_client()` (`boot_cl.c:1062`) and `createdb()` (`util_sa.c:765` `db_error_string(3)`).

4. **`unit_tests/oos/CMakeLists.txt` & `test_oos_trigger_threshold.sh` hygiene** — **Evidence Level 2-3**
   - `test_oos_trigger_threshold_replace` (`unit_tests/oos/CMakeLists.txt:146-152`) sets `RUN_SERIAL TRUE` and `TIMEOUT 60`, satisfying `oos_check_test_timeouts` (`CMakeLists.txt:20-30`, positive timeout `<= 60`).
   - `test_oos_trigger_threshold.sh:21-27` isolates `CUBRID_DATABASES`, `CUBRID_CONF_FILE`, `CUBRID_TMP` in a `mktemp -d` directory with `trap` cleanup and `unset CUBRID_OOS_TRIGGER_THRESHOLD`, and passes `CUBRID` and `PATH` cleanly.

## 3. Answer to the Shared Challenge Question

**No — the early check at `src/transaction/boot_sr.c:1604` is NOT completely side-effect-free and DOES diverge from the later check in `boot_create_all_volumes()` (`src/transaction/boot_sr.c:5019`) under `createdb -r` with `[common]` + `[@dbname]` configuration:**

1. **Config-section divergence & database destruction on `createdb -r` (Candidate Finding `SB-F1`)**:
   - Before `xboot_initialize_server()`, `SA_MODE` `boot_client_common()` (`boot_cl.c:341`) calls `sysprm_load_and_init_client(db_name, NULL)`, which loads `[common]` and then `[@dbname]` (`system_parameter.c:7163-7168`). Thus `boot_sr.c:1604` validates the **`[@dbname]`** value of `oos_trigger_threshold`.
   - If `boot_sr.c:1604` passes, `xboot_initialize_server()` proceeds to `boot_sr.c:1713` and calls `boot_remove_all_volumes()`, which deletes the old database's volumes and logs and then executes **`sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)`** (`boot_sr.c:5332`). Because `db_name == NULL`, `prm_read_and_parse_ini_file()` (`system_parameter.c:7163-7168`) reloads `[common]` and skips `[@dbname]`, overwriting `PRM_ID_OOS_TRIGGER_THRESHOLD` with the `[common]` value whenever `[common]` specifies `oos_trigger_threshold`.
   - Immediately afterward, `boot_create_all_volumes()` (`boot_sr.c:1782` -> `5019`) runs `heap_oos_check_trigger_threshold()` against `[common]`'s value instead of `[@dbname]`'s. If `[common]` has a value out of range for the new page size (e.g., `[common] oos_trigger_threshold=8192` for 16K DBs while `[@db4k] oos_trigger_threshold=2000`, or vice versa), `createdb -r` passes line 1604, **deletes the existing database at line 1713**, and **fails at line 5019**.

2. **Filesystem side effect before line 1604 (`mkdir(lob_path)`, Candidate Finding `SB-F2`)**:
   - `boot_sr.c:1560-1582` creates the POSIX `lob_path` directory (`mkdir(lob_path, 0700)` at line 1574; default `"file:<db_path>/lob"` from `boot_cl.c:418-420`) and logs `ER_BO_DIRECTORY_DOESNOT_EXIST` notification before line 1604 runs. `exit_on_error` does not remove that directory. `databases.txt`, volumes, logs, DWB, and `vol_path` symlinks are untouched before line 1604.

3. **Cleared dimensions**:
   - `SA_MODE` `boot_server_all_finalize()` / `cubthread::finalize()` crash/leak: **cleared** (all finalizers guard uninitialized globals and `csect_enter` is compiled out in `SA_MODE`).
   - Error stack / reporting of `ER_PRM_BAD_VALUE`: **cleared** (`er_stack_push`/`er_stack_pop` and `er_restore_last_error` preserve `ER_PRM_BAD_VALUE` back to `createdb`).
   - Page-size calculation equivalence for `--db-page-size` / `db_init`: **cleared** (`createdb` normalizes via `make_valid_page_size` to `{4096, 8192, 16384}`; `db_init` clamps to `[4096, 16384]`, and `db_user_page_size_for_io_page_size` uses the identical `find_valid_page_size(io) - RESERVED_SIZE_IN_PAGE` formula as `db_set_page_size`). Direct `db_init()` with a non-power-of-2 value in `(4096, 16384)` emits one extra `ER_DTSR_BAD_PAGESIZE` warning at line 1604 without altering pass/fail or error reporting.

## 4. Candidate Findings

### Candidate `SB-F1` (Proposed Priority: `P2` — `source-only`)
- **Failure statement**: When `cubrid.conf` sets `oos_trigger_threshold` in `[common]` (out of range for the target DB's new page size) and overrides it in `[@dbname]` (in range for the target DB's new page size), `createdb -r` passes the early check at `boot_sr.c:1604`, deletes the existing database in `boot_remove_all_volumes()`, and then fails in `boot_create_all_volumes()` (`boot_sr.c:5019`) because `boot_remove_all_volumes()` overwrote `[@dbname]` with `[common]`.
- **Pinned location & symbols**:
  - `src/transaction/boot_sr.c:1604-1608` (`xboot_initialize_server`, new hunk)
  - `src/transaction/boot_sr.c:1713` -> `src/transaction/boot_sr.c:5332` (`boot_remove_all_volumes` calling `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)`)
  - `src/transaction/boot_sr.c:1782` -> `src/transaction/boot_sr.c:5019` (`boot_create_all_volumes` calling `heap_oos_check_trigger_threshold ()`)
  - `src/base/system_parameter.c:6648-6656, 7163-7168` (`prm_read_and_parse_ini_file`)
- **Reachable preconditions**:
  - Existing database `db4k` in `databases.txt`, user runs `cubrid createdb -r --db-page-size=4K db4k en_US.utf8` (`SA_MODE`).
  - `cubrid.conf` contains `[common]` `oos_trigger_threshold=8192` (valid for 16K DBs on the host) and `[@db4k]` `oos_trigger_threshold=2000` (valid for 4K, `[988, 3948]`). (Or `[common] oos_trigger_threshold=2000` and `[@db16k] oos_trigger_threshold=8192` with `createdb -r --db-page-size=16K db16k`.)
  - `CUBRID_OOS_TRIGGER_THRESHOLD` env var is unset.
- **Violated invariant**: `createdb -r` must validate `oos_trigger_threshold` consistently before removing the existing database (`boot_sr.c:1602-1603`), and must not delete the existing database only to fail on the threshold check afterward.
- **Source argument & missing execution**:
  1. `boot_cl.c:341` calls `sysprm_load_and_init_client ("db4k", NULL)`, loading `[common]` (`8192`) then `[@db4k]` (`2000`).
  2. `boot_sr.c:1604` checks `2000` against 4K bounds `[988, 3948]` -> returns `NO_ERROR`.
  3. `boot_sr.c:1713` calls `boot_remove_all_volumes (thread_p, original_namebuf, db->logpath, log_prefix, false, true)`. At `boot_sr.c:5323`, `!BO_IS_SERVER_RESTARTED()` is true, so `boot_sr.c:5332` calls `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)`.
  4. `system_parameter.c:7163-7168` reloads `[common]` (`8192`) and skips `[@db4k]` (`db_name == NULL`), overwriting `PRM_ID_OOS_TRIGGER_THRESHOLD` to `8192`.
  5. `boot_remove_all_volumes()` deletes all old volumes and active/archive logs via `logpb_delete()` (`boot_sr.c:5413`).
  6. `boot_create_all_volumes()` runs `boot_sr.c:5019` `heap_oos_check_trigger_threshold()`, sees `8192 > 3948`, sets `ER_PRM_BAD_VALUE`, returns `NULL_TRAN_INDEX`, and fails `createdb -r` after the old DB was deleted (leaving `databases.txt` pointing to deleted files).
  - **Execution status**: Not run (read-only subagent). **Cheapest decisive check**: create a 4K `db4k` with `threshold=0`, write `[common]\noos_trigger_threshold=8192\n[@db4k]\noos_trigger_threshold=2000\n` to `cubrid.conf`, run `cubrid createdb -r --db-page-size=4K db4k en_US.utf8`; expected: succeeds and replaces `db4k`; predicted actual: fails with `ER_PRM_BAD_VALUE` (`oos_trigger_threshold`) and destroys `db4k`.
- **How the reviewed change exposes the failure**: `boot_remove_all_volumes()` (`boot_sr.c:5332`) pre-existed, but before PR #8849 both `createdb` checks were at `boot_sr.c:5019` (always seeing `[common]`). Adding the early check at `boot_sr.c:1604` before `boot_remove_all_volumes()` creates a divergence where `boot_sr.c:1604` passes on `[@dbname]` and permits `boot_sr.c:1713` to destroy the database before `boot_sr.c:5019` rejects `[common]`.
- **User impact & fix direction**: Data loss on `createdb -r` when per-DB `[@dbname]` overrides a `[common]` threshold. Fix direction: pass `db_fullname` (e.g., `sysprm_load_and_init (db_fullname, NULL, SYSPRM_LOAD_ALL)`, matching `boot_sr.c:1599`) in `boot_remove_all_volumes()` (`boot_sr.c:5332`), or avoid reloading `sysprm` with `NULL` when already loaded for the target DB.
- **Evidence level & status**: Level 3 (`source-only`; no local execution performed).

### Candidate `SB-F2` (Proposed Priority: `P4` — `source-only`)
- **Failure statement**: `xboot_initialize_server()` calls `mkdir (lob_path, 0700)` (`src/transaction/boot_sr.c:1574`) before the early `heap_oos_check_trigger_threshold_for_page_size()` check (`src/transaction/boot_sr.c:1604`), leaving an empty `lob` directory on disk when `createdb` (or `createdb -r` with a new `-F`/`--lob-path` path) fails the threshold check.
- **Pinned location & symbols**: `src/transaction/boot_sr.c:1560-1582` (`mkdir (lob_path, 0700)` at line 1574) vs `src/transaction/boot_sr.c:1604-1608` (`xboot_initialize_server`); default `lob_path` at `src/transaction/boot_cl.c:415-421`.
- **Reachable preconditions**: `createdb` (without `-r`) on a new `-F <dir>` or `createdb -r` targeting a new `-F <new_dir>` / `--lob-path <new_lob>` whose `lob` directory does not yet exist, with an out-of-range `oos_trigger_threshold`.
- **Violated invariant**: Failed database creation/replacement should reject configuration errors before creating filesystem directories.
- **Source argument & missing execution**: `lob_path` resolution/`mkdir` runs at lines 1560-1582, while `boot_Db_full_name` (line 1587) only uses `db_pathbuf` (lines 1509-1520). `exit_on_error` (lines 1913-1945) does not `rmdir(lob_path)`. Not run (read-only subagent). **Cheapest decisive check**: run `createdb --db-page-size=4K -F "$work_dir/fresh" db4k en_US.utf8` with `oos_trigger_threshold=3949` and check `[ ! -e "$work_dir/fresh/lob" ]`.
- **How the reviewed change exposes the failure**: The new check was placed at line 1604 after `mkdir(lob_path, 0700)` rather than before it (note: `ER_BO_DATABASE_EXISTS` at line 1695 also sits after line 1574).
- **User impact & fix direction**: Minor empty directory residue (`lob/`). Fix direction: check `heap_oos_check_trigger_threshold_for_page_size()` before `lob_path` creation (move `boot_Db_full_name` + `#if defined(SERVER_MODE) sysprm_load_and_init` + threshold check above line 1560).
- **Evidence level & status**: Level 2-3 (`source-only`).

## 5. Cleared Risks & Rejected Hypotheses
- **`SA_MODE` `boot_server_all_finalize()` / `cubthread::finalize()` crash or leak when `cubthread::initialize()` has not run**: **Cleared (Level 3)**. Every finalize routine in `boot_sr.c:3976-4027` guards uninitialized globals, `csect_enter` is a no-op in `SA_MODE` (`critical_section.h:202`), `cubthread::finalize()` deletes `NULL` safely (`thread_manager.cpp:362-377`), and `perfmon_finalize()` nulls freed pointers (`perf_monitor.c:3307-3336`) so the second call in `boot_restart_failure_cleanup()` (`boot_cl.c:703`) does not double-free.
  - *Latent note (unreached)*: If `xboot_initialize_server()` were ever compiled/invoked in `SERVER_MODE`, any `exit_on_error` before `boot_sr.c:1651` (both line 1607 and pre-existing lines 1425-1578) would trigger `assert(tl_Entry_p != NULL)` inside `csect_enter` -> `thread_get_thread_entry_info()` (`thread_manager.cpp:446`), and `boot_server_all_finalize()` would tear down common modules (`boot_sr.c:4001`). Rejected as a PR defect because `xboot_initialize_server()` has no `SERVER_MODE` caller (`sboot_initialize_server` aborts at `network_interface_sr.cpp:4517`, and `network_interface_cl.c` is not in `cubrid/CMakeLists.txt`).
- **Error propagation lost or overwritten on `exit_on_error`**: **Cleared (Level 3)**. `er_stack_push()` / `er_stack_pop()` (`boot_sr.c:1937-1939`) + `er_restore_last_error()` (`network_interface_cl.c:176`) preserve `ER_PRM_BAD_VALUE` through `boot_initialize_client()` (`boot_cl.c:1062`) and `createdb()` (`util_sa.c:765`).
- **`databases.txt` or existing volume corruption on `createdb -r` failure at `boot_sr.c:1604`**: **Cleared (Level 3)** (except under the `SB-F1` `[common]`+`[@dbname]` scenario where line 1604 passes and line 5019 later fails). `databases.txt` is first touched at `boot_sr.c:1664`, `boot_remove_all_volumes()` at `1713`, `symlink()` at `1754`.
- **`find_valid_page_size()` warning side effect**: **Cleared (Level 3)**. `createdb` normalizes `db_page_size` to `{4096, 8192, 16384}` via `make_valid_page_size()` (`util_sa.c:529`), and `db_init()` clamps to `[4096, 16384]` (`db_admin.c:383-397`). Only a direct `db_init()` call passing a non-power-of-2 value in `(4096, 16384)` emits an extra `ER_WARNING_SEVERITY` `ER_DTSR_BAD_PAGESIZE` log entry (`storage_common.c:172`) without affecting `ER_PRM_BAD_VALUE` or `NO_ERROR` return behavior.
- **`db_set_page_size` vs `db_user_page_size_for_io_page_size` divergence on `< IO_MIN_PAGE_SIZE`**: **Rejected (Level 3)**. Both `createdb` (`util_sa.c:529`) and `db_init` (`db_admin.c:385-397`) enforce `>= IO_MIN_PAGE_SIZE` (`4096`), and no other caller reaches `xboot_initialize_server()`.

## 6. Open Questions & Test Coverage Gaps
1. **Unrun test execution**: `ctest` / `test_oos_trigger_threshold_replace` was not executed by this read-only subagent (Level 4/5 verification pending coordinator/builder run).
2. **Test gaps in `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`**:
   - **`[@dbname]` vs `[common]` config sections**: `configure()` (`test_oos_trigger_threshold.sh:38`) only writes `[common]`; neither `startup` nor `replace` tests `[@dbname]` overriding `[common]` (which directly catches `SB-F1`!).
   - **Lower-bound rejection on `createdb` / `createdb -r`**: `replace` tests upper-bound rejection (`3949` on 4K), not lower-bound rejection (`987` on 4K or `4059` on 16K).
   - **Non-`-r` `createdb` rejection**: `startup` only runs `createdb` with valid thresholds (`3948`, `0`), never testing that a failing non-`-r` `createdb` leaves no DB entry or partial files (and checks `SB-F2` empty `lob/` dir).
   - **8K page size (`--db-page-size=8K`)**: Neither `startup` nor `replace` tests 8K pages.
   - **Default page size on `createdb -r` without `--db-page-size`** (defaults to 16K `IO_PAGESIZE`, replacing a 4K DB).
