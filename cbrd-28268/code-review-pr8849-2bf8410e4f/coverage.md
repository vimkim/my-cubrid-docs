# Coverage Matrix: CUBRID/cubrid#8849 (CBRD-28268, Attempt 3)

- **Snapshot:** base / merge-base `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`, prior head `4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`, current head `2bf8410e4f926b71293fc3af9af70ceccf0a95a3`
- **Specialist Reports:** [reviewers/systems-boot.md](reviewers/systems-boot.md), [reviewers/storage-oos-recovery.md](reviewers/storage-oos-recovery.md)

## Changed-File Coverage

| Changed Path | Primary Owner | Invariant Checked | Evidence | Result | Remaining Action |
|---|---|---|---|---|---|
| `src/transaction/boot_sr.c` (delta `1721, 5340`; full diff `1604, 1721, 5340`) | `systems-boot`, `storage-oos-recovery` | `F-01`/`F-02` resolution; `xboot_initialize_server` page size vs `sysprm` reload; `boot_remove_all_volumes` callers (`copydb -r`, `deletedb`); `exit_on_error` (`dir`, `dbtxt_vdes`) & `force_value` | Level 3 + Level 5 (`evidence/replay_a3_probes.log`, `evidence/replay_f03.log`) | **`F-01` & `F-02` resolved**; **Confirmed `F-03` (`P2`)** (`boot_sr.c:1721` before `1771`) | Fix `F-03` (`db_set_page_size` before reload) and re-review new commit |
| `unit_tests/oos/CMakeLists.txt` (delta `154-160`) | `systems-boot`, `storage-oos-recovery` | `oos_check_test_timeouts` (`TIMEOUT 60 <= 60`), `RUN_SERIAL TRUE`, env passthrough | Level 2 (`CMakeLists.txt` inspection) | **Clean** | None |
| `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` (delta `199-221`, `copy` mode) | `systems-boot`, `storage-oos-recovery` | `copy` mode `[@src]` vs `[@dst]` isolation, sandbox cleanup | Level 5 (`evidence/script-oos-threshold.log`) | **Passed 4/4 modes** | Add `4K->16K` `index_scan_oid_buffer_size=256K` test when fixing `F-03`; 8K/lower-bound minor note remains |
| `src/storage/storage_common.{c,h}`, `slotted_page.{c,h}`, `heap_file.{c,h}` | `storage-oos-recovery` (unchanged since Attempt 1) | Static check + `debug_gcc` build + `test_oos_trigger_threshold.sh` | Level 4-5 (`evidence/static-check.md`, Attempt 1 report) | **Clean** | None |

## Shared Challenge Question

> "Does moving the `[@db_name]` reload out of `boot_remove_all_volumes()` (`boot_sr.c:5340`) to immediately after `boot_remove_all_volumes()` inside `xboot_initialize_server()` (`boot_sr.c:1721`) cleanly resolve BOTH Attempt 1 `F-01` (`createdb -r` with `[common]` + `[@dbname]`) and Attempt 2 `F-02` (`copydb -r` with `[@dst_db]`), without introducing any error-handling/cleanup leak (`dir`, `dbtxt_vdes`), page-size-dependent `sysprm` scaling hazard, or `CMakeLists.txt` / shell test defect?"

| Reviewer | Model | Independent Conclusion | Coordinator Disposition |
|---|---|---|---|
| `systems-boot` | Gemini (`pro`) | `F-02` resolved; `dir`/`dbtxt_vdes`, `force_value`, `CMakeLists.txt` cleared; **flagged `SB-01` (`P2`)** because `boot_sr.c:1721` runs before `db_set_page_size` (`1771`) after `log_get_io_page_size` set `IO_PAGESIZE`/`LOG_PAGESIZE` to the old DB's page sizes; noted pre-existing `SB-PRE-01`. | **Confirmed `F-03` (`P2`)** via Level 5 replay (`evidence/replay_f03.log`: `4K->16K` `createdb -r` with `index_scan_oid_buffer_size=256K` deletes DB and exits `1`). |
| `storage-oos-recovery` | Gemini (`inherit`) | `F-02` resolved; `F-01` resolved for `oos_trigger_threshold`; `dir`/`dbtxt_vdes` and test files cleared; **independently flagged `F-03` (`P2`)** for the same `boot_sr.c:1721` vs `1771` ordering bug. | Corroborates **`F-03` (`P2`)** with exact matching mechanism and fix direction. |

## Not-Applicable Domains

- **Concurrency, Recovery, HA:** Reconfirmed non-applicable for `4d404dfcdf..2bf8410e4f` (`boot_sr.c:1721` and `5340` run offline in `SA_MODE` before `BOOT_SERVER_UP`; no locks, latches, WAL records, recovery paths, or HA replication protocol touched).
