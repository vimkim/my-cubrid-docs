# Coverage Matrix: CUBRID/cubrid#8849 (CBRD-28268, Attempt 2)

- **Snapshot:** base / merge-base `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`, prior head `fbfea07d6c00227fa1d9d78ddbf675567862e697`, current head `4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`
- **Specialist Reports:** [reviewers/systems-boot.md](reviewers/systems-boot.md), [reviewers/storage-oos-recovery.md](reviewers/storage-oos-recovery.md)

## Changed-File Coverage

| Changed Path | Primary Owner | Invariant Checked | Evidence | Result | Remaining Action |
|---|---|---|---|---|---|
| `src/transaction/boot_sr.c` (delta `5334`, full diff `1604,5334`) | `systems-boot`, `storage-oos-recovery` | Attempt 1 `F-01` resolution; all `boot_remove_all_volumes` callers (`xboot_initialize_server`, `xboot_delete`, `xboot_copy` / `copydb -r`, `deletedb`) | Level 3 + Level 5 (`evidence/replay_a2_probes.log`, `evidence/copydb_r_16k_before_fbfea07.log`, `evidence/src16k_copydb.err.tail`) | **`F-01` resolved**; **Confirmed regression `F-02` (`P2`)** in `copydb -r` (`xboot_copy`) | Fix `F-02` and re-review new commit |
| `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` (delta `152-189`) | `systems-boot` | Format safety, `[@dbname]` override cases, non-`-r` `createdb`, `replace` isolation | Level 5 (`evidence/script-oos-threshold.log`) | **Passed 3/3 modes**; non-blocking 8K/lower-bound gap remains | Add `copydb -r` override coverage when fixing `F-02` |
| `src/storage/storage_common.{c,h}`, `slotted_page.{c,h}`, `heap_file.{c,h}`, `unit_tests/oos/CMakeLists.txt` | `storage-oos-recovery` (unchanged since Attempt 1) | Reverified static check + `debug_gcc` build + `test_oos_trigger_threshold.sh` | Level 4-5 (`evidence/static-check.md`, Attempt 1 report) | **Clean** | None |

## Shared Challenge Question

> "Does changing `boot_remove_all_volumes()` (`src/transaction/boot_sr.c:5332`) from `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)` to `sysprm_load_and_init (fileio_get_base_file_name (db_fullname), NULL, SYSPRM_LOAD_ALL)` completely fix `F-01` for `createdb -r` without introducing a regression in any other caller (`xboot_delete` / `deletedb`, `xboot_copy` / `copydb -r` restarting `from_dbname` in `SA_MODE`, or `boot_remove_all_volumes` with unusual `db_fullname`)?"

| Reviewer | Model | Independent Conclusion | Coordinator Disposition |
|---|---|---|---|
| `systems-boot` | Gemini (`pro`) | `F-01` resolved for `createdb -r`; `deletedb` and `db_fullname` safe; **flagged `SB-F2` (`P2` regression)** in `copydb -r` (`xboot_copy` -> `xboot_delete` -> `boot_remove_all_volumes` loads `[@dst_db]`, then `boot_restart_server` skips reload in `SA_MODE`). | **Confirmed `F-02` (`P2`)** via Level 5 before/after replay (`fbfea07d6c` `rc=0` vs `4d404dfcdf` `rc=1` destroying `dst16k`). |
| `storage-oos-recovery` | Gemini (`inherit`) | `F-01` resolved for `createdb -r`; `deletedb` verified safe (`rc=0`); **independently reproduced `copydb -r` regression** (proposed `P1` due to `dst_db` loss). | Corroborates `F-02` (adjudicated `P2` consistently with Attempt 1 `F-01`). |

## Not-Applicable Domains

- **Concurrency, Recovery, HA:** Reconfirmed non-applicable for `fbfea07d6c..4d404dfcdf` (offline single-process parameter reload inside `boot_remove_all_volumes` under `!BO_IS_SERVER_RESTARTED ()`; no locks, WAL, recovery indexes, or replication protocol touched).
