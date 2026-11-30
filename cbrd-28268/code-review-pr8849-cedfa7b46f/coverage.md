# Coverage Matrix: CUBRID/cubrid#8849 (CBRD-28268, Attempt 4)

- **Snapshot:** base / merge-base `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`, prior head `2bf8410e4f926b71293fc3af9af70ceccf0a95a3`, current head `cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e`
- **Specialist Reports:** [reviewers/systems-boot.md](reviewers/systems-boot.md), [reviewers/storage-oos-recovery.md](reviewers/storage-oos-recovery.md)

## Changed-File Coverage

| Changed Path | Primary Owner | Invariant Checked | Evidence | Result | Remaining Action |
|---|---|---|---|---|---|
| `src/transaction/boot_sr.c` (delta `1716-1734, 5316-5328`; full diff `1606, 1716-1734, 5316-5328, 5373`) | `systems-boot`, `storage-oos-recovery` | `F-03` resolution via `boot_load_new_db_parameters` before & after `boot_remove_all_volumes`; `F-01`/`F-02` preservation; `sysprm_load_and_init` vs `sysprm_reload_and_init`; `db_set_page_size`; `exit_on_error` (`dir`, `dbtxt_vdes`) & `force_value` | Level 3 + Level 5 (`evidence/replay_a4_probes.log`, `evidence/script-oos-threshold.log`, `evidence/static-check.md`) | **`F-01`, `F-02`, and `F-03` resolved; Clean** | None |
| `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` (delta `190-216`, `replace` mode) | `systems-boot`, `storage-oos-recovery` | `4K -> 16K` pass & `16K -> 4K` pre-removal rejection with `index_scan_oid_buffer_size=256K`; sandbox & row preservation | Level 3 + Level 5 (`evidence/script-oos-threshold.log` — all 4 modes `PASS`) | **Passed 4/4 modes** | Non-blocking 8K/lower-bound minor note recorded |
| `unit_tests/oos/CMakeLists.txt`, `src/storage/storage_common.{c,h}`, `slotted_page.{c,h}`, `heap_file.{c,h}` | `storage-oos-recovery` (unchanged since Attempt 1/3) | Incremental `debug_gcc` build + `cubrid-static-check` (`26c69b7c69..cedfa7b46f`) + `test_oos_trigger_threshold.sh` | Level 4-5 (`evidence/static-check.md`, Attempt 1 & 3 reports) | **Clean** | None |

## Shared Challenge Question

> "Does adding `boot_load_new_db_parameters()` (`src/transaction/boot_sr.c`) and calling it both before and after `boot_remove_all_volumes()` in `xboot_initialize_server()` cleanly resolve Attempt 3 `F-03` (cross-page-size `createdb -r` `sysprm` validation and unit scaling) while preserving `F-01` and `F-02` fixes, without introducing any `sysprm_load_and_init` vs `sysprm_reload_and_init` stale-parameter hazard, `db_set_page_size` edge case, `exit_on_error` cleanup leak (`dir`, `dbtxt_vdes`), `force_value` loss, or `test_oos_trigger_threshold.sh` defect?"

| Reviewer | Model | Independent Conclusion | Coordinator Disposition |
|---|---|---|---|
| `systems-boot` | Gemini (`pro`) | **Yes.** `F-01`, `F-02`, and `F-03` resolved; `sysprm_load_and_init` (`reload = false`) required for non-reloadable params and safe with `log_get_io_page_size()`; `dir`/`dbtxt_vdes`, `force_value`, `db_set_page_size`, and `test_oos_trigger_threshold.sh` cleared; zero findings. | Corroborated via Level 5 build, static/style checks, `test_oos_trigger_threshold.sh` (4/4), and `replay_a4_probes.sh` (5/5). |
| `storage-oos-recovery` | Gemini (`inherit`) | **Yes.** `F-01`, `F-02`, and `F-03` resolved; all 9 `PRM_DIFFER_UNIT \| PRM_SIZE_UNIT` params have `PRM_RELOADABLE` so no stale old-page scaling remains; `exit_on_error`, `force_value`, `db_set_page_size`, Concurrency/Recovery/HA, and `test_oos_trigger_threshold.sh` cleared; zero findings. | Corroborated via Level 5 verification; verdict **`no-confirmed-findings`**. |

## Not-Applicable Domains

- **Concurrency, Recovery, HA:** Reconfirmed non-applicable for `2bf8410e4f..cedfa7b46f` (`boot_load_new_db_parameters()` runs offline in `SA_MODE` under `databases.txt` write lock before `BOOT_SERVER_UP`; no locks, latches, WAL records, recovery paths, or HA replication protocol touched).
