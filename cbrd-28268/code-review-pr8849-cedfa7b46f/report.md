# Code Review Report: CUBRID/cubrid#8849 (CBRD-28268, Attempt 4)

- **Repository:** `CUBRID/cubrid`
- **Pull Request:** [#8849 — `[CBRD-28268] Check OOS threshold before createdb -r removes the old DB`](https://github.com/CUBRID/cubrid/pull/8849)
- **JIRA Issue:** [CBRD-28268](https://jira.cubrid.org/browse/CBRD-28268)
- **Review Goal:** End-to-end `cubrid-code-review` (attempt 4) at pinned head commit `cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e`, verifying the fix for Attempt 3 (`F-03`), preservation of Attempt 1 (`F-01`) and Attempt 2 (`F-02`) fixes, and inspecting the incremental delta `2bf8410e4f..cedfa7b46f` plus callers.
- **Prior Attempt Reports:**
  - [Attempt 1 report (`fbfea07d6c`)](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-fbfea07/report.md) (`changes-required`, `F-01` P2)
  - [Attempt 2 report (`4d404dfcdf`)](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-4d404dfcdf/report.md) (`changes-required`, `F-01` resolved, `F-02` P2 regression in `copydb -r`)
  - [Attempt 3 report (`2bf8410e4f`)](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-2bf8410e4f/report.md) (`changes-required`, `F-01`/`F-02` resolved, `F-03` P2 cross-page-size `createdb -r` `sysprm` reload ordering defect)
- **Snapshot:**
  - **Base / Merge-base (`develop`):** `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
  - **Prior Head (Attempt 3):** `2bf8410e4f926b71293fc3af9af70ceccf0a95a3`
  - **Current Head (Attempt 4):** `cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e`
  - **Full Diff (`26c69b7c69..cedfa7b46f`):** 9 files changed, 248 insertions(+), 11 deletions(-)
  - **Incremental Delta (`2bf8410e4f..cedfa7b46f`):** 2 files (`src/transaction/boot_sr.c` `+37/-4`, `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` `+20/-4`)
  - **Review Date:** `2026-11-30` (`Asia/Seoul`)

---

## Verdict and Follow-up

- **Verdict:** `no-confirmed-findings` (0 confirmed `P0`–`P3` findings; `F-01`, `F-02`, and `F-03` are all resolved; 3 non-blocking minor notes)
- **Follow-up review required:** `no` — all planned specialist coverage, static checks, formatting checks, `debug_gcc` build/install, 4-mode threshold tests, and Attempt 4 coordinator replays at `cedfa7b46f` passed with no unresolved material risks.

---

## Prior Finding Resolution

- **Attempt 1 `F-01` (`P2`) — RESOLVED & PRESERVED:** Calling `boot_load_new_db_parameters()` after `boot_remove_all_volumes()` ([`src/transaction/boot_sr.c:1730-1734`](https://github.com/CUBRID/cubrid/blob/cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e/src/transaction/boot_sr.c#L1730-L1734)) invokes `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL)` (`reload = false`), restoring non-reloadable `[@db_name]` overrides such as `oos_trigger_threshold` before `boot_create_all_volumes()`. Verified at Level 5 via [evidence/replay_a4_probes.log](evidence/replay_a4_probes.log) (Probe 3: `[common]=8192` + `[@db4k]=2000` `createdb -r` exits `0`, `count(*) = 1`) and [evidence/script-oos-threshold.log](evidence/script-oos-threshold.log) (`replace`: `PASS`).
- **Attempt 2 `F-02` (`P2`) — RESOLVED & PRESERVED:** `boot_remove_all_volumes()` ([`src/transaction/boot_sr.c:5373`](https://github.com/CUBRID/cubrid/blob/cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e/src/transaction/boot_sr.c#L5373)) keeps `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)`, so `copydb -r src_db dst_db` (`xboot_copy` -> `xboot_delete`) never loads `[@dst_db]` into global `prm_Def[]`. Verified at Level 5 via [evidence/replay_a4_probes.log](evidence/replay_a4_probes.log) (Probes 4a/4b: both 16K and 4K `copydb -r` exit `0` and preserve rows `55` / `66`) and [evidence/script-oos-threshold.log](evidence/script-oos-threshold.log) (`copy`: `PASS`).
- **Attempt 3 `F-03` (`P2`) — RESOLVED:** Added [`boot_load_new_db_parameters()` (`src/transaction/boot_sr.c:5316-5328`)](https://github.com/CUBRID/cubrid/blob/cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e/src/transaction/boot_sr.c#L5316-L5328), which calls `(void) db_set_page_size (db_pagesize, log_pagesize);` before `sysprm_load_and_init (client_credential->get_db_name (), NULL, SYSPRM_LOAD_ALL);`. `xboot_initialize_server()` calls it both:
  1. **Before `boot_remove_all_volumes()`** ([`src/transaction/boot_sr.c:1716-1720`](https://github.com/CUBRID/cubrid/blob/cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e/src/transaction/boot_sr.c#L1716-L1720)), stopping `createdb -r` with `ER_BO_CANT_LOAD_SYSPRM` before any volume deletion if `[@db_name]` contains a parameter invalid for the new page size (e.g., `16K -> 4K` with `index_scan_oid_buffer_size=256K`); and
  2. **After `boot_remove_all_volumes()`** ([`src/transaction/boot_sr.c:1730-1734`](https://github.com/CUBRID/cubrid/blob/cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e/src/transaction/boot_sr.c#L1730-L1734)), restoring `(db_desired_pagesize, db_desired_log_page_size)` after `log_get_io_page_size()` (`boot_sr.c:5391`, `log_manager.c:9340-9353`) switched page sizes to the old DB, and re-evaluating `[common]` and `[@db_name]` at the new page sizes.
  Verified at Level 5 via [evidence/replay_a4_probes.log](evidence/replay_a4_probes.log) (Probe 1: `4K -> 16K` `createdb -r` with `[@mydb] index_scan_oid_buffer_size=256K` exits `0`, `count(*) = 1`; Probe 2: `16K -> 4K` exits `1` naming `index_scan_oid_buffer_size`, keeping the 16K DB and row `16` intact) and [evidence/script-oos-threshold.log](evidence/script-oos-threshold.log) (`replace`: `PASS`).

---

## Confirmed Findings

None.

---

## Safety Facts and Effects Outside the Diff

| Area / Caller | Safety Fact | Owner & Location | Evidence Level |
|---|---|---|---|
| Cross-page-size `createdb -r` (`4K->16K` & `16K->4K`) | Validates `[@db_name]`/`[common]` at `(db_desired_pagesize, db_desired_log_page_size)` before `boot_remove_all_volumes` (`1716`) and restores page sizes + reloads both reloadable and non-reloadable parameters after `log_get_io_page_size()` (`1730`). | `systems-boot`, `storage-oos-recovery` (`boot_sr.c:1716-1734, 5316-5328`) | **Level 5** (`replay_a4_probes.log` Probes 1-2, `script-oos-threshold.log` `replace`) |
| `sysprm_load_and_init` vs `sysprm_reload_and_init` & stale `[common]` defaults | All 9 `PRM_DIFFER_UNIT \| PRM_SIZE_UNIT` parameters carry `PRM_RELOADABLE`: `log_get_io_page_size()` (`log_manager.c:9349`) resets absent ones to default, and `sysprm_load_and_init(..., false, SYSPRM_LOAD_ALL)` re-scales all configured entries at the new page size while restoring non-reloadable `[@db_name]` entries like `oos_trigger_threshold`. | `systems-boot`, `storage-oos-recovery` (`system_parameter.c:6634-6646, 6989-6992, 7163-7180`) | **Level 3** — source trace |
| `force_value` preservation (`PB_NBUFFERS=1024`, etc.) | `sysprm_load_and_init_internal()` re-applies `GET_PRM(i)->force_value` after INI/env/tuning passes and updates `PARAM_VALUE_SHARE` peers. | `systems-boot`, `storage-oos-recovery` (`system_parameter.c:6774-6780, 9932-9949`) | **Level 3** — source trace |
| `exit_on_error` cleanup (`dir`, `dbtxt_vdes`, error stack) | Both error jumps (`boot_sr.c:1719, 1733`) occur before `1738-1744`; `boot_load_new_db_parameters()` sets `ER_BO_CANT_LOAD_SYSPRM` (`5323`) and `exit_on_error:` (`1938-1946`) frees `dir`, dismounts `dbtxt_vdes`, and finalizes `cubthread`. | `systems-boot`, `storage-oos-recovery` (`boot_sr.c:1719, 1733, 1938-1959, 5323`) | **Level 3** — source trace |
| `copydb -r` & `deletedb` isolation | `boot_remove_all_volumes()` (`boot_sr.c:5373`) keeps `db_name == NULL`, preserving `[@dst_db]` isolation during `copydb -r` and normal `deletedb` behavior. | `systems-boot`, `storage-oos-recovery` (`boot_sr.c:4328-4334, 4763-4894, 5373`) | **Level 5** (`replay_a4_probes.log` Probes 4a/4b/5, `script-oos-threshold.log` `copy`) |
| Storage math, Concurrency, Recovery, HA | `storage_common.c`, `slotted_page.c`, `heap_file.c` unchanged since Attempt 1; delta runs offline in `SA_MODE` before `BOOT_SERVER_UP` (no locks, WAL, recovery, or HA touched). | `storage-oos-recovery` (`boot_sr.c:1669, 5391, 5439`) | **Level 3-5** |

---

## Coverage and Verification

Full file-by-file and challenge-question matrix: [coverage.md](coverage.md).

### Checks Run
| Check | Exact Command / Mode | Result | Artifact |
|---|---|---|---|
| `debug_gcc` incremental build & install (`cedfa7b46f`) | `direnv exec . just build-and-install` | **Passed** (`exit 0`) | — |
| Static analysis | `cubrid-static-check 26c69b7c6962fc56f69a7273a6b2fb225e1a030e cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e --compile-db build_preset_debug_gcc/compile_commands.json` | **Passed** (`exit 0`, 0 new findings across 7 C/C++ files) | [evidence/static-check.md](evidence/static-check.md) |
| Formatting & `memory_wrapper.hpp` | GNU `indent 2.2.11` (`-l120 -lc120`) + include-order check on `src/transaction/boot_sr.c` | **Passed** (`0` diff lines; `memory_wrapper.hpp` last at line 112) | — |
| Direct OOS threshold script | `CUBRID=<install> PATH="<install>/bin:$PATH" bash unit_tests/oos/scripts/test_oos_trigger_threshold.sh {startup,system,replace,copy}` | **Passed** (`exit 0`, all 4 modes `PASS`) | [evidence/script-oos-threshold.log](evidence/script-oos-threshold.log) |
| Attempt 4 probe suite (`F-03` 4K->16K & 16K->4K, `F-01`, `F-02` 16K/4K, `deletedb`) | `bash evidence/replay_a4_probes.sh` | **Passed** (`exit 0`, all probes passed) | [evidence/replay_a4_probes.sh](evidence/replay_a4_probes.sh), [evidence/replay_a4_probes.log](evidence/replay_a4_probes.log) |

### Coverage Limits
- Local `release` (`-Werror` / `-DNDEBUG`) build was not run locally (relying on GitHub Actions CI).
- `ctest` fixture invocation requires `$CUBRID/bin` in configure-time `PATH` (`cub-workenv init`); `test_oos_trigger_threshold.sh` was run directly against the installed `debug_gcc` binaries.
- Specialist reviewers ran as two in-process Gemini `research` subagents (`pro` and `inherit`, no Claude arm).

---

## Unverified Risks, Pre-existing Notes, and Minor Findings

### Unverified Risks
None for the `2bf8410e4f..cedfa7b46f` delta and `26c69b7c69..cedfa7b46f` cumulative PR scope.

### Pre-existing Observations Outside PR #8849 (Not Counted in `findings_count`)
- **`SB-PRE-01` (pre-existing on `origin/develop`):** In `SA_MODE`, `copydb -r src dst` (`xboot_copy()`, `boot_sr.c:4328-4334`) calls `xboot_delete()` (`4776` / `boot_remove_all_volumes` `5373`), which loads `[common]` (`NULL`) and deletes `dst`, then calls `boot_restart_server()` (`4334`), where `sysprm_load_and_init (db_name, ...)` (`boot_sr.c:2057`) is `#if defined(SERVER_MODE)` only. Under `[common] oos_trigger_threshold=8192` and `[@src] oos_trigger_threshold=2000` (4K `src`), restarting `src` checks `8192` against `4K` and fails after deleting `dst`.
- **Non-`-r` fresh `createdb` & `[common]` fallback on `origin/develop`:** When `db == NULL` in `databases.txt`, `boot_load_new_db_parameters()` is not run (`boot_cl.c:990-996` retains `IO_DEFAULT_PAGE_SIZE=16K` scaling from `boot_client_common`), and if `[common]` holds a `16K`-only `PRM_DIFFER_UNIT` parameter during `boot_remove_all_volumes()` over a `4K` DB, `log_get_io_page_size()` (`boot_sr.c:5391`) falls back to `error_rem_allvols:` before `boot_sr.c:1730` reloads `[common]` at `16K`. Both behaviors match `origin/develop` (`26c69b7c69`).

### Non-Blocking Minor Findings (Not Counted in `findings_count`)
1. Pre-existing `mkdir(lob_path, 0700)` (`src/transaction/boot_sr.c:1574`) runs before `boot_sr.c:1606` (same as `1694`), leaving an empty `lob` directory on fresh `-F`/`-L` paths when `createdb` fails on `oos_trigger_threshold`.
2. `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` (`replace` mode) lacks `8K` (`2012..8044`) and lower-bound rejection (`987` on 4K, `4059` on 16K) cases.
3. Direct `db_init()` callers passing a non-power-of-2 `io_page_size` in `(4096, 16384)` log one extra `ER_DTSR_BAD_PAGESIZE` warning via `db_user_page_size_for_io_page_size()` -> `find_valid_page_size()` (`src/storage/storage_common.c:97,172`).

---

## Budget Accounting

- **Budget Mode:** `bounded` (no hard cumulative cap enforced by harness; overshoot is possible; token attribution unavailable).
- **Actual Agent Count & Allocation:** 2 specialist delta reviewers (`systems-boot` on `pro`, `storage-oos-recovery` on `inherit`, 0 retries) + 1 coordinator (incremental `debug_gcc` build/install, `cubrid-static-check`, `codestyle.sh`, `test_oos_trigger_threshold.sh` all 4 modes, Attempt 4 replay probes, adjudication, publication, and `verdict.json`).
