# Coverage Matrix: CUBRID/cubrid#8849 (CBRD-28268)

- **Snapshot:** base `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` / head `fbfea07d6c00227fa1d9d78ddbf675567862e697` / merge-base `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
- **Specialist Reports:** [reviewers/systems-boot.md](reviewers/systems-boot.md), [reviewers/storage-oos-recovery.md](reviewers/storage-oos-recovery.md)

## Changed-File Coverage

| Changed Path | Primary Owner | Invariant Checked | Evidence | Result | Remaining Action |
|---|---|---|---|---|---|
| `src/transaction/boot_sr.c` | `systems-boot` | Early `createdb`/`createdb -r` threshold check, `exit_on_error` cleanup, `[common]` vs `[@dbname]` consistency | Level 3 + Level 5 (`evidence/replay_sb_f1.log`, `evidence/probes.log`) | **Confirmed defect `F-01` (`P2`)** (`boot_remove_all_volumes` line `5332` resets `[@dbname]` to `[common]`); minor pre-existing `mkdir(lob_path)` (`SB-F2`) | Fix `F-01` and re-review new commit |
| `src/storage/storage_common.c`, `src/storage/storage_common.h` | `systems-boot`, `storage-oos-recovery` | `db_user_page_size_for_io_page_size` equivalence with `db_set_page_size`, `CS_MODE`/`SA_MODE`/`SERVER_MODE` build boundaries | Level 3 + Level 4 (`debug_gcc` build, `static-check.md`) + Level 5 (`probes.log`) | **Clean** (minor note on extra warning for non-power-of-2 direct `db_init`) | None |
| `src/storage/slotted_page.c`, `src/storage/slotted_page.h` | `storage-oos-recovery` | `spage_max_record_size_for_page_size` equivalence with `spage_max_record_size`, type/underflow safety | Level 3 + Level 4 (`debug_gcc` build, `static-check.md`) + Level 5 (`probes.log`) | **Clean** | None |
| `src/storage/heap_file.c`, `src/storage/heap_file.h` | `storage-oos-recovery` | 4K/8K/16K bounds equivalence (`heap_oos_auto_inline_target_size_for_page_size`, `heap_max_slotted_reclength_for_page_size`, `heap_oos_check_trigger_threshold_for_page_size`) | Level 3 + Level 4 (`debug_gcc` build, `static-check.md`) + Level 5 (`probes.log`, `script-oos-threshold.log`) | **Clean** | None |
| `unit_tests/oos/CMakeLists.txt` | `systems-boot` | `RUN_SERIAL TRUE`, `TIMEOUT 60`, `oos_check_test_timeouts` compliance | Level 2-3 + configure pass (`debug_gcc`) | **Clean** (note: configure-time `$ENV{PATH}` requires `cub-workenv init` or `$CUBRID/bin` in `PATH` before configure) | None |
| `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` | `systems-boot` | `replace` mode isolation, assertions, and edge-case coverage | Level 5 (`evidence/script-oos-threshold.log`) | **Passed 3/3 modes**; test gap note for `[@dbname]`/`8K`/lower-bound/non-`-r` | Add `[@dbname]` override case for `F-01` |

## Shared Challenge Question

> "Does the early `heap_oos_check_trigger_threshold_for_page_size (db_desired_pagesize)` check in `xboot_initialize_server ()` (`src/transaction/boot_sr.c:1604`) leave any partial side effect or diverge from the later post-`db_set_page_size` check in `boot_create_all_volumes ()`?"

| Reviewer | Model | Independent Conclusion | Coordinator Disposition |
|---|---|---|---|
| `systems-boot` | Gemini (`pro`) | Identified **`SB-F1` (`P2`)**: `boot_remove_all_volumes()` (`boot_sr.c:5332`) reloads `sysprm_load_and_init (NULL, ...)`, overwriting `[@dbname]` with `[common]` between lines `1604` and `5019`, destroying the DB on `createdb -r`; also flagged `mkdir(lob_path)` (`SB-F2`). Cleared `SA_MODE` finalizers, error propagation, and page-size equivalence. | **`SB-F1` confirmed as `F-01` (`P2`)** via `replay_sb_f1.sh`; **`SB-F2` confirmed as pre-existing non-blocking minor note**. |
| `storage-oos-recovery` | Gemini (`inherit`) | Flagged `mkdir(lob_path)` (`STOR-OOS-REC-1`). Confirmed `SA_MODE` finalizer safety, error preservation, 4K/8K/16K math equivalence, and `copydb`/`restoredb`/`renamedb`/`deletedb` safety; did not catch the `boot_sr.c:5332` `sysprm_load_and_init(NULL)` reload in `boot_remove_all_volumes()`. | Corroborates cleared storage/finalizer/utility dimensions and `mkdir(lob_path)` minor note. |

## Not-Applicable Domains

- **Concurrency:** Not applicable — pure boot-time calculations before `cubthread::initialize()`; no locks, latches, atomics, or shared mutable globals (`boot_sr.c:1604,1651`).
- **Recovery:** Not applicable — runs before `log_create`/`log_initialize` and `boot_remove_all_volumes`; no WAL, recovery indexes, undo/redo, or vacuum/OOS changes.
- **HA:** Not applicable — no replication log, `log_applier.c`, failover, or protocol/on-disk format changes.
