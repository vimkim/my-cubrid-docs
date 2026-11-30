# Code Review Report: CUBRID/cubrid#8849 (CBRD-28268, Attempt 2)

- **Repository:** `CUBRID/cubrid`
- **Pull Request:** [#8849 — `[CBRD-28268] Check OOS threshold before createdb -r removes the old DB`](https://github.com/CUBRID/cubrid/pull/8849)
- **JIRA Issue:** [CBRD-28268](https://jira.cubrid.org/browse/CBRD-28268)
- **Review Goal:** End-to-end `cubrid-code-review` (attempt 2) at pinned head commit `4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`, verifying the fix for Attempt 1 (`fbfea07d6c00227fa1d9d78ddbf675567862e697`) and inspecting the incremental delta `fbfea07d6c..4d404dfcdf` plus callers.
- **Prior Attempt Report:** [Attempt 1 report (`fbfea07d6c`)](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-fbfea07/report.md)
- **Snapshot:**
  - **Base / Merge-base (`develop`):** `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
  - **Prior Head (Attempt 1):** `fbfea07d6c00227fa1d9d78ddbf675567862e697`
  - **Current Head (Attempt 2):** `4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`
  - **Incremental Delta (`fbfea07d6c..4d404dfcdf`):** 2 files (`src/transaction/boot_sr.c` `+3/-1`, `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` `+26/-0`)
  - **Review Date:** `2026-11-30` (`Asia/Seoul`)

---

## Verdict and Follow-up

- **Verdict:** `changes-required` (1 confirmed `P2` regression `F-02`; Attempt 1 `F-01` is **resolved**; 3 non-blocking minor notes)
- **Follow-up review required:** `no` — all planned specialist coverage, static checks, `debug_gcc` build/tests, and before/after coordinator replays on `fbfea07d6c` vs `4d404dfcdf` are complete for this snapshot, with no unresolved material risks. A new review will run on the next commit once `F-02` is fixed.

---

## Prior Attempt Resolution

- **Attempt 1 `F-01` (`P2`) — RESOLVED:** Changing `boot_remove_all_volumes()` ([`src/transaction/boot_sr.c:5334`](https://github.com/CUBRID/cubrid/blob/4d404dfcdfcb5c23f53857d1ce69ccf23317ce40/src/transaction/boot_sr.c#L5334)) to reload `sysprm_load_and_init (fileio_get_base_file_name (db_fullname), NULL, SYSPRM_LOAD_ALL)` preserves `[@db_name]` overrides across `boot_remove_all_volumes()` into `boot_create_all_volumes()` (`boot_sr.c:5019`) during `createdb -r`. Verified at Level 5 via [evidence/replay_a2_probes.log](evidence/replay_a2_probes.log) (`[common]=8192` + `[@db4k]=2000` `createdb -r` exits `0` and queries cleanly) and [evidence/script-oos-threshold.log](evidence/script-oos-threshold.log) (`test_oos_trigger_threshold.sh replace` exits `0`).

---

## Confirmed Findings

### [P2] `F-02`: `copydb -r src_db dst_db` loads `[@dst_db]` inside `boot_remove_all_volumes()`, deletes `dst_db`, and then fails restarting `src_db` in `SA_MODE`

- **Stable ID:** `F-02` (specialist IDs: `SB-F2` from `systems-boot`, `F-01 (Attempt 2)` from `storage-oos-recovery`, adjudicated `P2` consistently with Attempt 1 `F-01`; `storage-oos-recovery` proposed `P1` for reachable `dst_db` data loss)
- **Priority:** `P2`
- **Pinned Locations & Symbols:**
  - [`src/transaction/boot_sr.c:5334`](https://github.com/CUBRID/cubrid/blob/4d404dfcdfcb5c23f53857d1ce69ccf23317ce40/src/transaction/boot_sr.c#L5334) (`boot_remove_all_volumes` — changed hunk in `4d404dfcdf`)
  - [`src/transaction/boot_sr.c:4309-4320`](https://github.com/CUBRID/cubrid/blob/4d404dfcdfcb5c23f53857d1ce69ccf23317ce40/src/transaction/boot_sr.c#L4309-L4320) (`xboot_copy`)
  - [`src/transaction/boot_sr.c:4746-4953`](https://github.com/CUBRID/cubrid/blob/4d404dfcdfcb5c23f53857d1ce69ccf23317ce40/src/transaction/boot_sr.c#L4746-L4953) (`xboot_delete`)
  - [`src/transaction/boot_sr.c:2040-2049, 2323`](https://github.com/CUBRID/cubrid/blob/4d404dfcdfcb5c23f53857d1ce69ccf23317ce40/src/transaction/boot_sr.c#L2040-L2049) (`boot_restart_server`)
- **Preconditions, Configuration, and Actors:**
  - Actor: `cubrid copydb -r <src_db> <dst_db>` (`SA_ONLY`, `SA_MODE`).
  - Existing target database `<dst_db>` registered in `databases.txt`.
  - `cubrid.conf` sets `[common] oos_trigger_threshold=0`, `[@src_db] oos_trigger_threshold=8192` (valid for 16K `src_db`), and `[@dst_db] oos_trigger_threshold=2000` (out of range `[4060, 16236]` for 16K `src_db`; or `[common]=0` and `[@dst_db]=8192` when `src_db` is 4K).
- **Violated Invariant:** `xboot_copy()` restarting `from_dbname` (`src_db`) after deleting `new_db_name` (`dst_db`) must run with `from_dbname`'s own system parameters (`[common]` + `[@from_dbname]`), not stale parameters loaded from the deleted target `[@new_db_name]`.
- **Root Cause & Change Attribution (Regression vs `fbfea07d6c`):**
  1. `copydb()` (`util_sa.c:1454`) restarts `src_db` cleanly, then `xboot_copy()` (`boot_sr.c:4309-4311`) shuts down `src_db` with `BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES` (preserving `prm_Def[]`) and calls `xboot_delete(dst_db, true, BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES)`.
  2. `xboot_delete()` deletes `dst_db`'s volumes via `boot_remove_all_volumes(dst_db)` (`boot_sr.c:4877` -> `5334`) and removes `dst_db` from `databases.txt`. Because commit `4d404dfcdf` changed `boot_sr.c:5334` to `sysprm_load_and_init (fileio_get_base_file_name (db_fullname), NULL, SYSPRM_LOAD_ALL)`, `boot_remove_all_volumes()` overwrites process-wide `prm_Def[]` with **`[@dst_db]`** (`2000`).
  3. `xboot_delete()` finalizes with `BOOT_SHUTDOWN_EXCEPT_COMMON_MODULES`, skipping `sysprm_final()`.
  4. `xboot_copy()` (`boot_sr.c:4317`) then calls `boot_restart_server(..., src_db, ...)`. Because `sysprm_load_and_init(db_name, ...)` at `boot_sr.c:2040` is `#if defined(SERVER_MODE)` only, `SA_MODE` does **not** reload `[@src_db]`. `log_get_io_page_size()` only reloads `PRM_RELOADABLE` parameters (skipping `oos_trigger_threshold`), so `boot_sr.c:2323` validates `src_db` against `[@dst_db]`'s `2000`, fails with `ER_PRM_BAD_VALUE` (`-839`) / `ER_BO_UNABLE_TO_RESTART_SERVER` (`-113`), and leaves `dst_db` permanently deleted and unregistered.
  - **Base comparison:** On Attempt 1 (`fbfea07d6c`), `boot_sr.c:5332` passed `NULL`, so `[@dst_db]` was not loaded (`[common]=0` remained active) and the exact same `copydb -r src16k dst16k` command succeeded (`exit 0`, [evidence/copydb_r_16k_before_fbfea07.log](evidence/copydb_r_16k_before_fbfea07.log)).
- **Coordinator Replay Evidence (Level 5):**
  - **Baseline (`fbfea07d6c`):** [evidence/copydb_r_16k_before_fbfea07.log](evidence/copydb_r_16k_before_fbfea07.log) — `cubrid copydb -r -F "$d/dst" src16k dst16k` with `[common]=0`, `[@src16k]=8192`, `[@dst16k]=2000` exited **`0`**.
  - **Pinned (`4d404dfcdf`):** [evidence/replay_a2_probes.sh](evidence/replay_a2_probes.sh), [evidence/replay_a2_probes.log](evidence/replay_a2_probes.log), [evidence/src16k_copydb.err.tail](evidence/src16k_copydb.err.tail).
    - **Expected:** `cubrid copydb -r` replaces `dst16k` with a copy of `src16k` (`exit 0`).
    - **Actual (`exit 1`):** `Unable to restart/initialize the database server. "oos_trigger_threshold": Unknown system parameter or bad value.` (`ERROR CODE = -839` at `src/storage/heap_file.c:14332` -> `-113` at `src/transaction/boot_sr.c:2806`, after `Destroyed volume ... dst16k`). `dst16k` volumes were removed (`total 0` except `lob/`) and `csql` failed (`Database "dst16k" is unknown`).
- **Suggested Fix Direction:**
  1. Either keep `boot_remove_all_volumes()` neutral (or reload `client_credential->get_db_name()` after `boot_remove_all_volumes()` in `xboot_initialize_server()` at `boot_sr.c:1718`), **or** in `xboot_copy()` (`src/transaction/boot_sr.c:4316`, between `xboot_delete()` and `boot_restart_server()`), reset and reload `from_dbname`: `sysprm_final ();` followed by `sysprm_load_and_init (from_dbname, NULL, SYSPRM_LOAD_ALL);` (calling `sysprm_final()` clears `[@dst_db]`-only parameters while preserving `force_value` such as `PB_NBUFFERS=1024`, and also fixes the pre-existing `xboot_delete()` `[common]` overwrite of `[@src_db]`).
  2. Add a `copydb -r` regression test with `[@dst]` overriding `[common]`/`[@src]` to `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` (or a sibling test).

---

## Safety Facts and Effects Outside the Diff

| Area / Caller | Safety Fact | Owner & Location | Evidence Level |
|---|---|---|---|
| `createdb -r` (`xboot_initialize_server`) | Preserves `[@db_name]` across `boot_remove_all_volumes` -> `boot_create_all_volumes`; `fileio_get_base_file_name(db_fullname)` strips directory prefix (`db->name`) so long paths cannot truncate `local_db_name`. | `systems-boot`, `storage-oos-recovery` (`boot_sr.c:1713,5019,5334`) | **Level 5** (`replay_a2_probes.log`, `script-oos-threshold.log`) |
| `deletedb` (`xboot_delete`) | Never checks `oos_trigger_threshold`; deletes DB cleanly even when `[@db]` has out-of-range `oos_trigger_threshold=3949` on 4K. | `systems-boot`, `storage-oos-recovery` (`boot_sr.c:4746-4953,5334`) | **Level 5** (`replay_a2_probes.log` Probe 3: `deletedb rc=0`) |
| `xboot_initialize_server` error cleanup (`boot_sr.c:1864`) | Passes `dirty_rem = true`, jumping to `error_rem_allvols:` at `boot_sr.c:5313` before line `5334`. | `systems-boot`, `storage-oos-recovery` (`boot_sr.c:1864,5313`) | **Level 3** — source trace |
| `sysprm_set_force` (`PB_NBUFFERS`, etc.) | `sysprm_load_and_init_internal` re-applies `GET_PRM(i)->force_value` after parsing ini sections. | `storage-oos-recovery` (`system_parameter.c:6774-6780`) | **Level 3-4** |
| Page-size math, `SA_MODE` finalizers, Concurrency, Recovery, HA | Unchanged from Attempt 1 (`storage_common.c`, `slotted_page.c`, `heap_file.c` untouched in delta; offline `SA_MODE` deletion/boot path touches no locks, WAL, or HA). | `storage-oos-recovery` | **Level 3-5** |

---

## Coverage and Verification

Full file-by-file and challenge-question matrix: [coverage.md](coverage.md).

### Checks Run
| Check | Exact Command / Mode | Result | Artifact |
|---|---|---|---|
| Baseline `copydb -r` probe on `fbfea07d6c` | `copydb -r` (`src16k` -> `dst16k`, `[common]=0`, `[@src16k]=8192`, `[@dst16k]=2000`) | **Passed** (`exit 0`) | [evidence/copydb_r_16k_before_fbfea07.log](evidence/copydb_r_16k_before_fbfea07.log) |
| `debug_gcc` incremental build & install (`4d404dfcdf`) | `direnv exec . just build-and-install` | **Passed** (`exit 0`) | — (worktree clean) |
| Static analysis | `cubrid-static-check 26c69b7c6962fc56f69a7273a6b2fb225e1a030e 4d404dfcdfcb5c23f53857d1ce69ccf23317ce40 --compile-db build_preset_debug_gcc/compile_commands.json` | **Passed** (`exit 0`, 0 new findings across 7 C/C++ files) | [evidence/static-check.md](evidence/static-check.md) |
| Formatting & `memory_wrapper.hpp` | `.github/workflows/codestyle.sh` (`GNU indent 2.2.11`) + include-order check on `src/transaction/boot_sr.c` | **Passed** (`0` diff lines; `memory_wrapper.hpp` last) | — |
| Direct OOS threshold script | `CUBRID=<install> PATH="<install>/bin:$PATH" bash unit_tests/oos/scripts/test_oos_trigger_threshold.sh {startup,system,replace}` | **Passed** (`exit 0`, all 3 modes) | [evidence/script-oos-threshold.log](evidence/script-oos-threshold.log) |
| Attempt 2 probes (`F-01` fix, `copydb -r`, `deletedb`) | `bash evidence/replay_a2_probes.sh` | **`F-01` fixed (`rc=0`), `deletedb` (`rc=0`), `F-02` `copydb -r` confirmed (`rc=1`, `dst16k` deleted)** | [evidence/replay_a2_probes.log](evidence/replay_a2_probes.log), [evidence/src16k_copydb.err.tail](evidence/src16k_copydb.err.tail) |

### Coverage Limits
- Local `release` (`-Werror` / `-DNDEBUG`) build was not run locally (relying on GitHub Actions CI).
- As noted in Attempt 1, `ctest` fixture invocation requires `$CUBRID/bin` in configure-time `PATH` (`cub-workenv init`); `test_oos_trigger_threshold.sh` was run directly against the installed `debug_gcc` binaries.
- Specialist reviewers ran as two in-process Gemini `research` subagents (no Claude arm).
- Pre-existing unrelated observation: `copydb -r` between mismatched page sizes (`4K` -> `16K`) hits a pre-existing debug assert in `pgbuf_set_bcb_page_vpid` (`src/storage/page_buffer.c:6142`, [evidence/copydb_r_before_fbfea07.log](evidence/copydb_r_before_fbfea07.log)) on `fbfea07d6c` prior to `4d404dfcdf`.

---

## Unverified Risks and Non-Blocking Minor Findings

### Unverified Risks
None.

### Non-Blocking Minor Findings (not counted in `findings_count`)
1. Pre-existing `mkdir(lob_path, 0700)` (`src/transaction/boot_sr.c:1574`) runs before `boot_sr.c:1604` (same as `ER_BO_DATABASE_EXISTS` at `1694`), leaving an empty `lob` directory on fresh `-F`/`-L` paths when `createdb` fails on `oos_trigger_threshold`.
2. `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` (`replace` mode) now covers `[@dbname]` and non-`-r` `createdb`, but still lacks `8K` page size (`2012..8044`) and lower-bound rejection (`987` on 4K, `4059` on 16K) cases.
3. Direct `db_init()` callers passing a non-power-of-2 `io_page_size` in `(4096, 16384)` emit one extra `ER_DTSR_BAD_PAGESIZE` warning via `db_user_page_size_for_io_page_size()` -> `find_valid_page_size()` (`src/storage/storage_common.c:97,172`); `createdb` CLI normalizes via `make_valid_page_size()` first.

---

## Budget Accounting

- **Budget Mode:** `bounded` (no hard cumulative cap enforced by harness; overshoot is possible; token attribution unavailable).
- **Actual Agent Count & Allocation:** 2 specialist delta reviewers (`systems-boot` on `pro`, `storage-oos-recovery` on `inherit`, 0 retries) + 1 coordinator (`fbfea07d6c` baseline probe, incremental `debug_gcc` build/install, `cubrid-static-check`, `codestyle.sh`, `test_oos_trigger_threshold.sh`, Attempt 2 probes, adjudication, publication, and `verdict.json`).
