# Code Review Report: CUBRID/cubrid#8849 (CBRD-28268, Attempt 3)

- **Repository:** `CUBRID/cubrid`
- **Pull Request:** [#8849 — `[CBRD-28268] Check OOS threshold before createdb -r removes the old DB`](https://github.com/CUBRID/cubrid/pull/8849)
- **JIRA Issue:** [CBRD-28268](https://jira.cubrid.org/browse/CBRD-28268)
- **Review Goal:** End-to-end `cubrid-code-review` (attempt 3) at pinned head commit `2bf8410e4f926b71293fc3af9af70ceccf0a95a3`, verifying the fixes for Attempt 1 (`F-01`) and Attempt 2 (`F-02`), inspecting the incremental delta `4d404dfcdf..2bf8410e4f`, and checking affected callers.
- **Prior Attempt Reports:**
  - [Attempt 1 report (`fbfea07d6c`)](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-fbfea07/report.md) (`changes-required`, `F-01` P2)
  - [Attempt 2 report (`4d404dfcdf`)](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-4d404dfcdf/report.md) (`changes-required`, `F-01` resolved, `F-02` P2 regression in `copydb -r`)
- **Snapshot:**
  - **Base / Merge-base (`develop`):** `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
  - **Prior Head (Attempt 2):** `4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`
  - **Current Head (Attempt 3):** `2bf8410e4f926b71293fc3af9af70ceccf0a95a3`
  - **Full Diff (`26c69b7c69..2bf8410e4f`):** 9 files changed, 199 insertions(+), 11 deletions(-)
  - **Incremental Delta (`4d404dfcdf..2bf8410e4f`):** 3 files (`src/transaction/boot_sr.c`, `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`)
  - **Review Date:** `2026-11-30` (`Asia/Seoul`)

---

## Verdict and Follow-up

- **Verdict:** `changes-required` (1 confirmed `P2` defect `F-03`; prior blocking findings `F-01` and `F-02` are **resolved**; 3 non-blocking minor notes)
- **Follow-up review required:** `no` — all planned specialist coverage, static checks, `debug_gcc` build/install, test script runs, and coordinator replays at `2bf8410e4f` are complete, with no unresolved material risks remaining for this snapshot. A new review will run on the next commit once `F-03` is fixed.

---

## Prior Attempt Resolution

- **Attempt 1 `F-01` (`P2`) — RESOLVED for `oos_trigger_threshold`:** Moving the `[@db_name]` reload out of `boot_remove_all_volumes()` (`src/transaction/boot_sr.c:5340`) to immediately after `boot_remove_all_volumes()` inside `xboot_initialize_server()` ([`src/transaction/boot_sr.c:1721`](https://github.com/CUBRID/cubrid/blob/2bf8410e4f926b71293fc3af9af70ceccf0a95a3/src/transaction/boot_sr.c#L1721)) preserves `[@db_name]` `oos_trigger_threshold` overrides across `boot_remove_all_volumes()` into `boot_create_all_volumes()` (`boot_sr.c:5027`) during `createdb -r`. Verified at Level 5 via [evidence/replay_a3_probes.log](evidence/replay_a3_probes.log) (`[common]=8192` + `[@db4k]=2000` `createdb -r` exits `0`, `count(*) = 1`) and [evidence/script-oos-threshold.log](evidence/script-oos-threshold.log) (`test_oos_trigger_threshold.sh replace` exits `0`). *(See `F-03` below for page-size-dependent parameters loaded at `boot_sr.c:1721`.)*
- **Attempt 2 `F-02` (`P2`) — RESOLVED:** Reverting [`src/transaction/boot_sr.c:5340`](https://github.com/CUBRID/cubrid/blob/2bf8410e4f926b71293fc3af9af70ceccf0a95a3/src/transaction/boot_sr.c#L5340) inside `boot_remove_all_volumes()` back to `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)` ensures neither `xboot_delete()` (`boot_sr.c:4776, 4885`) nor `boot_remove_all_volumes()` (`boot_sr.c:5340`) loads `[@dst_db]` during `copydb -r src_db dst_db`. Thus `[@dst_db]` no longer overwrites process-wide parameters before `xboot_copy()` restarts `from_dbname`. Verified at Level 5 via [evidence/replay_a3_probes.log](evidence/replay_a3_probes.log) (both 16K and 4K `copydb -r` cases exit `0` and query rows `55` / `66`) and [evidence/script-oos-threshold.log](evidence/script-oos-threshold.log) (`test_oos_trigger_threshold.sh copy` exits `0`).

---

## Confirmed Findings

### [P2] `F-03`: `xboot_initialize_server()` reloads `[@db_name]` at `boot_sr.c:1721` before restoring `db_desired_pagesize`, deleting the old DB and failing or mis-scaling on cross-page-size `createdb -r`

- **Stable ID:** `F-03` (specialist IDs: `SB-01` from `systems-boot`, `F-03` from `storage-oos-recovery`, adjudicated `P2`)
- **Priority:** `P2`
- **Pinned Locations & Symbols:**
  - [`src/transaction/boot_sr.c:1711-1725`](https://github.com/CUBRID/cubrid/blob/2bf8410e4f926b71293fc3af9af70ceccf0a95a3/src/transaction/boot_sr.c#L1711-L1725) (`xboot_initialize_server` — newly added `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL)` at line `1721`)
  - [`src/transaction/boot_sr.c:1771`](https://github.com/CUBRID/cubrid/blob/2bf8410e4f926b71293fc3af9af70ceccf0a95a3/src/transaction/boot_sr.c#L1771) (`(void) db_set_page_size (db_desired_pagesize, db_desired_log_page_size)`)
  - [`src/transaction/boot_sr.c:5358`](https://github.com/CUBRID/cubrid/blob/2bf8410e4f926b71293fc3af9af70ceccf0a95a3/src/transaction/boot_sr.c#L5358) (`boot_remove_all_volumes` -> `log_get_io_page_size`)
  - [`src/transaction/log_manager.c:9340-9354`](https://github.com/CUBRID/cubrid/blob/2bf8410e4f926b71293fc3af9af70ceccf0a95a3/src/transaction/log_manager.c#L9340-L9354) (`log_get_io_page_size`)
  - [`src/base/system_parameter.c:1296-1306, 7205-7351`](https://github.com/CUBRID/cubrid/blob/2bf8410e4f926b71293fc3af9af70ceccf0a95a3/src/base/system_parameter.c#L1296-L1306) (`PRM_ID_BT_OID_BUFFER_SIZE`, `prm_size_to_io_pages`, `prm_size_to_log_pages`)
- **Preconditions, Configuration, and Actors:**
  - Actor: `cubrid createdb -r --db-page-size=16K --log-page-size=16K ... <dbname> en_US.utf8` (`SA_MODE`) replacing an existing database whose page size differs (e.g., `4K` replaced by `16K`, or `16K` replaced by `4K`).
  - Configuration (`cubrid.conf`): `[@<dbname>]` sets `index_scan_oid_buffer_size=256K` (`PRM_ID_BT_OID_BUFFER_SIZE`, `upper_limit=16.0` IO pages: valid at `16K` where `256K / 16K = 16.0`, out of range at `4K` where `256K / 4K = 64.0 > 16.0`) or any `PRM_DIFFER_UNIT | PRM_SIZE_UNIT` parameter (`log_buffer_size`, `checkpoint_every_size`, `sort_buffer_size`, `index_scan_key_buffer_size`, `max_flush_size_per_second`, `sync_on_flush_size`, `index_build_buffer_size`).
- **Violated Invariant:** System parameters loaded for the replacement database (`[@<dbname>]`) must be validated and converted to page counts using the target database's `(db_desired_pagesize, db_desired_log_page_size)`, not the deleted database's `IO_PAGESIZE` / `LOG_PAGESIZE`.
- **Root Cause & Change Attribution:**
  1. `createdb` (`util_sa.c:486`) / `boot_client_common()` (`boot_cl.c:341`) initially load `[common]` + `[@<dbname>]` at `IO_DEFAULT_PAGE_SIZE (16K)`, accepting `index_scan_oid_buffer_size=256K`, and `boot_initialize_client()` (`boot_cl.c:996`) sets `db_set_page_size (db_desired_pagesize, db_desired_log_page_size)`.
  2. `xboot_initialize_server()` calls `boot_remove_all_volumes()` (`boot_sr.c:1713`), which invokes `log_get_io_page_size()` (`boot_sr.c:5358` -> `log_manager.c:9340-9354`) on the old database's log header. Because the old DB has `4K` pages (`4096 != 16384`), `log_get_io_page_size()` calls `db_set_page_size (4096, 4096)` and `sysprm_reload_and_init (NULL, NULL)`. `boot_remove_all_volumes()` then deletes all volumes of the old `4K` database (`boot_sr.c:5421`).
  3. Immediately after `boot_remove_all_volumes()`, Attempt 3 adds `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL)` at `boot_sr.c:1721` **before** `(void) db_set_page_size (db_desired_pagesize, db_desired_log_page_size);` at `boot_sr.c:1771` (with no parameter reload afterward).
  4. Because `IO_PAGESIZE` / `LOG_PAGESIZE` are still `4K`, `boot_sr.c:1721` rejects `[@<dbname>] index_scan_oid_buffer_size=256K` (`64.0 > 16.0`), emits `ER_BO_CANT_LOAD_SYSPRM`, and jumps to `exit_on_error` **after the old database has been deleted**. For other valid `PRM_SIZE_UNIT | PRM_DIFFER_UNIT` parameters, byte values are converted into page counts at the old page size (`4x` on `4K->16K`, `0.25x` on `16K->4K`) and remain mis-scaled after `boot_sr.c:1771`.
  - On `origin/develop` (`26c69b7c69`), `boot_sr.c:1721` did not exist, so `[@<dbname>] index_scan_oid_buffer_size=256K` did not fail post-deletion there.
- **Coordinator Replay Evidence (Level 5):**
  - **Script & Log:** [evidence/replay_f03.sh](evidence/replay_f03.sh), [evidence/replay_f03.log](evidence/replay_f03.log)
  - **Command:** Created a `4K` DB `mydb` with `[common] oos_trigger_threshold=0`, added `[@mydb]\nindex_scan_oid_buffer_size=256K` to `cubrid.conf`, and ran `cubrid createdb -r --db-volume-size=20M --log-volume-size=20M --db-page-size=16K --log-page-size=16K -F ... mydb en_US.utf8`.
  - **Expected:** `createdb -r` replaces the `4K` DB with a `16K` DB and exits `0`.
  - **Actual (`rc=1`):**
    ```text
    The 'index_scan_oid_buffer_size' parameter at line 4 in file '.../cubrid.conf' : Value is out of range.
    Couldn't create database.
    Could not load system parameter.
    ```
    After failure, `ls -la` on the DB directory shows `total 0` (only `lob/` remains; all old `4K` volumes were deleted).
- **Suggested Fix Direction:**
  1. Call `(void) db_set_page_size (db_desired_pagesize, db_desired_log_page_size);` immediately after `boot_remove_all_volumes()` and **before** `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL);` at `boot_sr.c:1721` (or move the reload immediately after `boot_sr.c:1771`), so `[common]` and `[@<dbname>]` parameters are evaluated with the new database's page sizes.
  2. Add a cross-page-size `createdb -r` (`4K -> 16K`) test case with `[@db_name] index_scan_oid_buffer_size=256K` to `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`.

---

## Safety Facts and Effects Outside the Diff

| Area / Caller | Safety Fact | Owner & Location | Evidence Level |
|---|---|---|---|
| `createdb -r` (`xboot_initialize_server`) for `oos_trigger_threshold` | Preserves `[@db_name]` `oos_trigger_threshold` across `boot_remove_all_volumes` -> `boot_create_all_volumes`; `PRM_ID_OOS_TRIGGER_THRESHOLD` is a plain `PRM_BIGINT` without `PRM_DIFFER_UNIT`, and `heap_oos_check_trigger_threshold()` runs after `boot_sr.c:1771`. | `systems-boot`, `storage-oos-recovery` (`boot_sr.c:1721, 5027`, `system_parameter.c:5843-5854`) | **Level 5** (`replay_a3_probes.log`, `script-oos-threshold.log`) |
| `copydb -r` (`xboot_copy`) target isolation | `boot_remove_all_volumes()` (`boot_sr.c:5340`) and `xboot_delete()` (`4776, 4885`) pass `NULL`, so `[@dst_db]` never poisons `from_dbname`. | `systems-boot`, `storage-oos-recovery` (`boot_sr.c:4317-4325, 4776, 5340`) | **Level 5** (`replay_a3_probes.log`: 16K & 4K `rc=0`; `script-oos-threshold.log` `copy`: `PASS`) |
| `deletedb` (`xboot_delete`) | Still succeeds (`rc=0`) even when `[@db]` sets out-of-range `oos_trigger_threshold=3949` on 4K. | `storage-oos-recovery` (`boot_sr.c:4746-4953, 5340`) | **Level 5** (`replay_a3_probes.log` Probe 3: `deletedb rc=0`) |
| `exit_on_error` cleanup (`dir`, `dbtxt_vdes`, error stack) | `boot_sr.c:1721-1725` executes before lines `1729-1735` dismount `dbtxt_vdes` and free `dir`; `exit_on_error` (`1929-1953`) frees `dir`, dismounts/decaches `dbtxt_vdes`, preserves `ER_BO_CANT_LOAD_SYSPRM` across `boot_server_all_finalize()`, and finalizes `cubthread`. | `systems-boot`, `storage-oos-recovery` (`boot_sr.c:1395-1396, 1721-1735, 1929-1953`) | **Level 3** — source trace |
| `force_value` preservation (`PB_NBUFFERS=1024`, etc.) | `sysprm_load_and_init_internal()` re-applies `GET_PRM(i)->force_value` after INI/env/tuning passes. | `systems-boot` (`system_parameter.c:6774-6780`) | **Level 3** — source trace |
| `unit_tests/oos/CMakeLists.txt` & `test_oos_trigger_threshold.sh copy` | `test_oos_trigger_threshold_copy` uses `TIMEOUT 60`, `RUN_SERIAL TRUE`, and isolated temp config/DB dirs. | `systems-boot`, `storage-oos-recovery` (`CMakeLists.txt:154-160`, `test_oos_trigger_threshold.sh:199-221`) | **Level 5** (`script-oos-threshold.log`) |
| Storage math, Concurrency, Recovery, HA | `storage_common.c`, `slotted_page.c`, `heap_file.c` unchanged since Attempt 1; delta runs only offline in `SA_MODE` before `BOOT_SERVER_UP` (no locks, WAL, recovery, or HA touched). | `storage-oos-recovery` | **Level 3-5** |

---

## Coverage and Verification

Full file-by-file and challenge-question matrix: [coverage.md](coverage.md).

### Checks Run
| Check | Exact Command / Mode | Result | Artifact |
|---|---|---|---|
| `debug_gcc` incremental build & install (`2bf8410e4f`) | `direnv exec . just build-and-install` | **Passed** (`exit 0`) | — |
| Static analysis | `cubrid-static-check 26c69b7c6962fc56f69a7273a6b2fb225e1a030e 2bf8410e4f926b71293fc3af9af70ceccf0a95a3 --compile-db build_preset_debug_gcc/compile_commands.json` | **Passed** (`exit 0`, 0 new findings across 7 C/C++ files) | [evidence/static-check.md](evidence/static-check.md) |
| Formatting & `memory_wrapper.hpp` | `.github/workflows/codestyle.sh` (`GNU indent 2.2.11`) + include-order check on `src/transaction/boot_sr.c` | **Passed** (`0` diff lines; `memory_wrapper.hpp` last) | — |
| Direct OOS threshold script | `CUBRID=<install> PATH="<install>/bin:$PATH" bash unit_tests/oos/scripts/test_oos_trigger_threshold.sh {startup,system,replace,copy}` | **Passed** (`exit 0`, all 4 modes `PASS`) | [evidence/script-oos-threshold.log](evidence/script-oos-threshold.log) |
| Attempt 3 probe suite (`F-01`, `F-02` 16K/4K, `deletedb`, cross-page `oos_trigger_threshold`) | `bash evidence/replay_a3_probes.sh` | **Passed** (`exit 0`, all probes `rc=0`) | [evidence/replay_a3_probes.sh](evidence/replay_a3_probes.sh), [evidence/replay_a3_probes.log](evidence/replay_a3_probes.log) |
| `F-03` reproduction (`4K->16K` `createdb -r` with `[@mydb] index_scan_oid_buffer_size=256K`) | `bash evidence/replay_f03.sh` | **Confirmed `F-03`** (`rc=1`, `ER_BO_CANT_LOAD_SYSPRM` after old DB deleted) | [evidence/replay_f03.sh](evidence/replay_f03.sh), [evidence/replay_f03.log](evidence/replay_f03.log) |

### Coverage Limits
- Local `release` (`-Werror` / `-DNDEBUG`) build was not run locally (relying on GitHub Actions CI).
- `ctest` fixture invocation requires `$CUBRID/bin` in configure-time `PATH` (`cub-workenv init`); `test_oos_trigger_threshold.sh` was run directly against the installed `debug_gcc` binaries.
- Specialist reviewers ran as two in-process Gemini `research` subagents (`pro` and `inherit`, no Claude arm).

---

## Unverified Risks, Pre-existing Notes, and Minor Findings

### Unverified Risks
None for the `4d404dfcdf..2bf8410e4f` delta and `createdb -r` / `copydb -r` call paths.

### Pre-existing Defect Outside PR #8849 (Not Counted in `findings_count`)
- **`SB-PRE-01` (pre-existing on `origin/develop`, not introduced by PR #8849):** In `SA_MODE`, `copydb -r src dst` (`xboot_copy()`, `boot_sr.c:4317-4325`) calls `xboot_delete()` (`4776`), which loads `[common]` (`NULL`) and deletes `dst`, then calls `boot_restart_server()` (`4325`), where `sysprm_load_and_init (db_name, ...)` at `boot_sr.c:2048` is `#if defined(SERVER_MODE)` only. If `[common] oos_trigger_threshold=8192` and `[@src] oos_trigger_threshold=2000` (4K `src`), restarting `src` checks `[common]`'s `8192` against `4K` at `boot_sr.c:2331` and fails after deleting `dst`.

### Non-Blocking Minor Findings (Not Counted in `findings_count`)
1. Pre-existing `mkdir(lob_path, 0700)` (`src/transaction/boot_sr.c:1574`) runs before `boot_sr.c:1604` (same as `1694`), leaving an empty `lob` directory on fresh `-F`/`-L` paths when `createdb` fails on `oos_trigger_threshold`.
2. `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` (`replace` mode) lacks `8K` (`2012..8044`) and lower-bound rejection (`987` on 4K, `4059` on 16K) cases.
3. Direct `db_init()` callers passing a non-power-of-2 `io_page_size` in `(4096, 16384)` log one extra `ER_DTSR_BAD_PAGESIZE` warning via `db_user_page_size_for_io_page_size()` -> `find_valid_page_size()` (`src/storage/storage_common.c:97,172`).

---

## Budget Accounting

- **Budget Mode:** `bounded` (no hard cumulative cap enforced by harness; overshoot is possible; token attribution unavailable).
- **Actual Agent Count & Allocation:** 2 specialist delta reviewers (`systems-boot` on `pro`, `storage-oos-recovery` on `inherit`, 0 retries) + 1 coordinator (incremental `debug_gcc` build/install, `cubrid-static-check`, `codestyle.sh`, `test_oos_trigger_threshold.sh` all 4 modes, Attempt 3 probes + `F-03` replay, adjudication, publication, and `verdict.json`).
