# Code Review Report: CUBRID/cubrid#8849 (CBRD-28268)

- **Repository:** `CUBRID/cubrid`
- **Pull Request:** [#8849 — `[CBRD-28268] Check OOS threshold before createdb -r removes the old DB`](https://github.com/CUBRID/cubrid/pull/8849)
- **JIRA Issue:** [CBRD-28268](https://jira.cubrid.org/browse/CBRD-28268)
- **Review Goal:** End-to-end `cubrid-code-review` (attempt 1) at pinned head commit `fbfea07d6c00227fa1d9d78ddbf675567862e697`.
- **Snapshot:**
  - **Base (`develop`):** `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
  - **Head:** `fbfea07d6c00227fa1d9d78ddbf675567862e697`
  - **Merge-base:** `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
  - **Comparison:** `git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e fbfea07d6c00227fa1d9d78ddbf675567862e697` (9 files, `+137/-11`)
  - **Review Date:** `2026-11-30` (`Asia/Seoul`)

---

## Verdict and Follow-up

- **Verdict:** `changes-required` (1 confirmed `P2` defect, 0 `P0`/`P1`/`P3` confirmed defects; 3 non-blocking minor notes)
- **Follow-up review required:** `no` — all planned specialist coverage, static checks, `debug_gcc` build/tests, and coordinator runtime replays are complete for this snapshot, with no unresolved material risks. A new review will be required on the next commit once `F-01` is fixed.

---

## Confirmed Findings

### [P2] `F-01`: `createdb -r` deletes the old database and fails when `[@dbname]` overrides a `[common]` `oos_trigger_threshold`

- **Stable ID:** `F-01` (specialist ID: `SB-F1`)
- **Priority:** `P2`
- **Pinned Locations & Symbols:**
  - [`src/transaction/boot_sr.c:1604-1608`](https://github.com/CUBRID/cubrid/blob/fbfea07d6c00227fa1d9d78ddbf675567862e697/src/transaction/boot_sr.c#L1604-L1608) (`xboot_initialize_server`)
  - [`src/transaction/boot_sr.c:1713`](https://github.com/CUBRID/cubrid/blob/fbfea07d6c00227fa1d9d78ddbf675567862e697/src/transaction/boot_sr.c#L1713) -> [`src/transaction/boot_sr.c:5332`](https://github.com/CUBRID/cubrid/blob/fbfea07d6c00227fa1d9d78ddbf675567862e697/src/transaction/boot_sr.c#L5332) (`boot_remove_all_volumes` calling `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)`)
  - [`src/transaction/boot_sr.c:1782`](https://github.com/CUBRID/cubrid/blob/fbfea07d6c00227fa1d9d78ddbf675567862e697/src/transaction/boot_sr.c#L1782) -> [`src/transaction/boot_sr.c:5019`](https://github.com/CUBRID/cubrid/blob/fbfea07d6c00227fa1d9d78ddbf675567862e697/src/transaction/boot_sr.c#L5019) (`boot_create_all_volumes` calling `heap_oos_check_trigger_threshold ()`)
  - [`src/base/system_parameter.c:7163-7168`](https://github.com/CUBRID/cubrid/blob/fbfea07d6c00227fa1d9d78ddbf675567862e697/src/base/system_parameter.c#L7163-L7168) (`prm_read_and_parse_ini_file`)
- **Preconditions, Configuration, and Actors:**
  - Existing database `db4k` registered in `databases.txt`.
  - `cubrid.conf` sets `[common]` `oos_trigger_threshold=8192` (valid for 16K DBs on the host, out of range for 4K) and `[@db4k]` `oos_trigger_threshold=2000` (valid for 4K: `[988, 3948]`). (`CUBRID_OOS_TRIGGER_THRESHOLD` env var unset.)
  - User runs `cubrid createdb -r --db-page-size=4K db4k en_US.utf8` (`SA_MODE`).
- **Violated Invariant:** `CBRD-28268` requires `createdb -r` to validate `oos_trigger_threshold` consistently before removing the existing database so it never deletes the old database and then fails the threshold check with `"Unable to create volumes"` and a dangling `databases.txt` entry.
- **Root Cause & Change Attribution:**
  1. `boot_client_common()` (`src/transaction/boot_cl.c:341`) loads `[common]` (`8192`) and then `[@db4k]` (`2000`).
  2. PR #8849's new early check at `boot_sr.c:1604` evaluates `[@db4k]=2000` against 4K bounds `[988, 3948]` and passes.
  3. `boot_sr.c:1713` calls `boot_remove_all_volumes(thread_p, original_namebuf, db->logpath, log_prefix, false, true)`. Because `!BO_IS_SERVER_RESTARTED()` (`boot_sr.c:5323`), line `5332` calls `sysprm_load_and_init (NULL, NULL, SYSPRM_LOAD_ALL)`, which reloads `[common]` (`8192`) and skips `[@db4k]` because `db_name == NULL` (`system_parameter.c:7164`), overwriting `PRM_ID_OOS_TRIGGER_THRESHOLD` to `8192`.
  4. `boot_remove_all_volumes()` deletes all volumes and logs of `db4k`.
  5. `boot_create_all_volumes()` (`boot_sr.c:5019`) re-runs `heap_oos_check_trigger_threshold()` against `8192`, fails with `ER_PRM_BAD_VALUE` (`-839`), and `xboot_initialize_server` reports `ER_BO_CANNOT_CREATE_VOL` (`-123`) while leaving `db4k` deleted and `databases.txt` dangling.
  - **Attribution:** `boot_sr.c:5332` pre-existed on `origin/develop` (`26c69b7c69`), where `[@db4k]` was already overwritten before `boot_create_all_volumes()`. By introducing a pre-removal check (`boot_sr.c:1604`) that reads `[@dbname]` while leaving the post-removal check (`boot_sr.c:5019`) behind `boot_remove_all_volumes()`, PR #8849 splits the two evaluations and leaves `CBRD-28268`'s exact data-loss symptom reachable on valid `[@dbname]` overrides. By contrast, fresh `createdb` (without `-r`) with the identical `cubrid.conf` succeeds (`rc=0`).
- **Coordinator Replay Evidence (Level 5):**
  - Probe script: [evidence/replay_sb_f1.sh](evidence/replay_sb_f1.sh)
  - Captured output: [evidence/replay_sb_f1.log](evidence/replay_sb_f1.log) and error log excerpt [evidence/db4k_createdb.err.tail](evidence/db4k_createdb.err.tail)
  - **Expected:** `cubrid createdb -r --db-page-size=4K -F "$probe_dir/db" db4k en_US.utf8` succeeds (`rc=0`) and replaces `db4k` using `[@db4k]=2000`.
  - **Actual:** `createdb -r` exited `1` with `Unable to create volumes for database "db4k".`, `db4k_createdb.err` recorded `ERROR CODE = -839` (`"oos_trigger_threshold": Unknown system parameter or bad value.`) at `src/storage/heap_file.c:14332` after `Destroyed volume ... db4k`, all volumes/logs were removed, and `csql -S -u dba -c "select a from keep_me" db4k` failed (`rc=1`: `Unable to locate volume information path file ".../db4k_vinf"`). Fresh `createdb` without `-r` using the exact same `cubrid.conf` returned `rc=0`.
- **Suggested Fix Direction:**
  1. In `boot_remove_all_volumes()` (`src/transaction/boot_sr.c:5332`), pass `db_fullname` instead of `NULL`: `sysprm_load_and_init (db_fullname, NULL, SYSPRM_LOAD_ALL)` (matching `boot_sr.c:1599`; `sysprm_load_and_init_internal` extracts `basename(db_fullname)` at `system_parameter.c:6659-6665` and re-applies `force_value` at `6774-6780`).
  2. Add a `[common]` + `[@dbname]` override regression test to `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` (`replace` mode).

---

## Safety Facts and Effects Outside the Diff

| Changed Behavior / Consumer | Safety Fact | Owner & Pinned Location | Evidence Level & Tested Conditions |
|---|---|---|---|
| Parameterized page-size threshold bounds (`4K`, `8K`, `16K`) | `db_user_page_size_for_io_page_size(io)` clamps via `find_valid_page_size(io)` to `{4096, 8192, 16384}` minus 40B (`RESERVED_SIZE_IN_PAGE`); helper formulas match `heap_oos_auto_inline_target_size()` and `heap_Maxslotted_reclength` bit-for-bit (`[988, 3948]` for 4K, `[2012, 8044]` for 8K, `[4060, 16236]` for 16K). | `storage-oos-recovery` (`src/storage/storage_common.c:95-98`, `slotted_page.c:854-857`, `heap_file.c:3968-3973,14283-14336,30424`) | **Level 5** — `test_oos_trigger_threshold.sh` (`startup`, `system`, `replace`) + Probes 2 & 3 (`4K`, `8K`, `16K`, `5K->8K`) |
| `CS_MODE`/`SA_MODE`/`SERVER_MODE` build boundaries | `storage_common.c` compiles as C++17 in `cubridcs`, `cubridsa`, and `cubrid`; `db_user_page_size_for_io_page_size` uses no server-only symbols. `boot_sr.c` compiles in `SA_MODE`/`SERVER_MODE`. | `systems-boot` (`cs/CMakeLists.txt:397`, `sa/CMakeLists.txt:464,566`, `cubrid/CMakeLists.txt:479,578`) | **Level 4** — `debug_gcc` full build & install (`exit 0`); `release` build not run locally |
| Early `goto exit_on_error;` before `cubthread::initialize` | In `SA_MODE` (the only reachable caller of `xboot_initialize_server`), `csect_enter`/`exit` are no-ops (`critical_section.h:202`), all `boot_server_all_finalize` callees guard uninitialized state, `perfmon_finalize()` is idempotent (`free_and_init`), and `er_stack_push`/`pop` preserve `ER_PRM_BAD_VALUE` to `createdb`. | `systems-boot` & `storage-oos-recovery` (`boot_sr.c:1604-1608,1913-1945,3976-4027`, `boot_cl.c:703,1062`) | **Level 5** — Probes 1, 2, 3, 5 (`createdb` and `createdb -r` exit `1`, print `"oos_trigger_threshold"`, no crash/leak) |
| Other destructive/boot utilities (`copydb -r`, `restoredb`, `renamedb`, `deletedb`, `xboot_emergency_patch`) | `copydb -r` validates `from_dbname` before `xboot_delete(new_db_name)`; `restoredb` skips check (`from_backup == true`); `renamedb` validates before rename; `deletedb` skips check; `xboot_emergency_patch` checks before `boot_mount`. | `storage-oos-recovery` (`util_sa.c:1062-1481`, `boot_sr.c:2321-2328,4309-4321,5603`) | **Level 3** — source trace only (not executed in probes except `restoredb` in `system` mode) |
| Concurrency, Recovery, and HA | Pure calculations on boot-time immutable parameter before `cubthread::initialize` or log/volume creation; no locks, latches, WAL, recovery indexes, on-disk formats, or replication paths touched. | `storage-oos-recovery` (`system_parameter.c:5847`, `boot_sr.c:1604,1651`) | **Level 3** — verified non-applicable by source inspection |

---

## Coverage and Verification

Full file-by-file and challenge-question matrix: [coverage.md](coverage.md).

### Checks Run
| Check | Exact Command / Mode | Result | Artifact |
|---|---|---|---|
| `debug_gcc` configure, build, install | `direnv exec . just configure-build-and-install` (`UNIT_TEST_OOS=ON`) | **Passed** (`exit 0`) | — (worktree clean) |
| Static analysis | `cubrid-static-check 26c69b7c6962fc56f69a7273a6b2fb225e1a030e fbfea07d6c00227fa1d9d78ddbf675567862e697 --compile-db build_preset_debug_gcc/compile_commands.json` | **Passed** (`exit 0`, 0 new cppcheck / clang-tidy / CPD / lizard flags) | [evidence/static-check.md](evidence/static-check.md) |
| Formatting & `memory_wrapper.hpp` | `.github/workflows/codestyle.sh` (`GNU indent 2.2.11`) + include-order check on all 7 C/H files | **Passed** (`0` diff lines; `memory_wrapper.hpp` last with exact comment) | — |
| CTest wrapper (OOS threshold) | `ctest --test-dir build_preset_debug_gcc --no-tests=error --output-on-failure --verbose -R '^test_oos_trigger_threshold'` | **Failed (env setup)** (`exit 8`: `cubrid: command not found` — `unit_tests/oos/CMakeLists.txt` freezes configure-time `$ENV{PATH}` and `cub-workenv init` was not run before configure) | — |
| Direct OOS threshold script | `CUBRID=<install> PATH="<install>/bin:$PATH" bash unit_tests/oos/scripts/test_oos_trigger_threshold.sh {startup,system,replace}` | **Passed** (`exit 0` on all 3 modes) | [evidence/script-oos-threshold.log](evidence/script-oos-threshold.log) |
| Coordinator runtime probes 1–5 | `bash evidence/run_probes.sh` (`[@dbname]` with `[common]=0`, env var, 8K bounds, 4K/16K lower bounds, `5K->8K`, `lob_path`, fresh `createdb`) | **Passed** (`exit 0`; confirmed `lob_path` pre-existing mkdir side effect in Probe 4/5) | [evidence/probes.log](evidence/probes.log) |
| `F-01` (`SB-F1`) coordinator replay | `bash evidence/replay_sb_f1.sh` (`[common]=8192`, `[@db4k]=2000`, `createdb -r --db-page-size=4K db4k`) | **Confirmed defect** (`createdb -r` exited `1` with `"Unable to create volumes"` after deleting `db4k`; `fresh createdb` succeeded `rc=0`) | [evidence/replay_sb_f1.log](evidence/replay_sb_f1.log), [evidence/db4k_createdb.err.tail](evidence/db4k_createdb.err.tail) |

### Coverage Limits
- `release` (`-Werror` / `-DNDEBUG`) build was not run locally (relying on GitHub Actions CI for `release` matrix).
- `ctest` fixture invocation failed due to uninitialized `cub-workenv` `PATH` at configure time; mitigated by running `test_oos_trigger_threshold.sh` directly in all 3 modes against the freshly installed `debug_gcc` binaries.
- Specialist reviewers ran as two in-process Gemini subagents (`research`, read-only) rather than a cross-vendor panel (no Claude arm).

---

## Unverified Risks, Non-Blocking Minor Findings, and Cleared Hypotheses

### Unverified Risks
None — all material safety questions and candidate findings were verified by source inspection and coordinator execution against the pinned build.

### Non-Blocking Minor Findings (not counted in `findings_count`)
1. **Empty `lob` directory on early `createdb` / `createdb -r` failure** (`SB-F2` / `STOR-OOS-REC-1`, reproduced in Probe 4/5): `xboot_initialize_server()` creates `lob_path` (`mkdir(lob_path, 0700)` at `src/transaction/boot_sr.c:1574`) before line `1604` rejects `oos_trigger_threshold`, leaving an empty `lob` directory when `-F` or `-L` points to a fresh path. Probe 4b confirmed the exact same `mkdir(lob_path)` already runs before `ER_BO_DATABASE_EXISTS` (`boot_sr.c:1694`), so this ordering is pre-existing; checking `oos_trigger_threshold` before `lob_path` creation would make threshold rejection filesystem-clean.
2. **Test coverage gaps in `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`**: `replace` mode currently tests only `[common]` and 4K/16K upper-bound rejection. Adding cases for `[@dbname]` overriding `[common]` (catches `F-01`), 8K page size (`2012..8044`), lower-bound rejection (`987` on 4K, `4059` on 16K), and non-`-r` `createdb` rejection would harden regression coverage.
3. **Duplicate `ER_DTSR_BAD_PAGESIZE` warning on direct `db_init()` with non-power-of-2 page size**: `db_user_page_size_for_io_page_size()` calls `find_valid_page_size()` (`src/storage/storage_common.c:97,172`), emitting one extra `ER_WARNING_SEVERITY` log entry at `boot_sr.c:1604` when a direct `db_init()` caller passes a non-power-of-2 value in `(4096, 16384)`. `createdb` CLI is unaffected because `make_valid_page_size()` (`util_sa.c:529`) normalizes first.

### Cleared / Rejected Hypotheses (Coordinator Summary)
- `SA_MODE` crash or double-free in `boot_server_all_finalize()` / `cubthread::finalize()` before `cubthread::initialize()`: **Cleared** (Level 3 + Level 5 probes).
- `ER_PRM_BAD_VALUE` overwritten before reaching `createdb` stderr: **Cleared** (Level 3 + Level 5 probes).
- 4K/8K/16K arithmetic divergence, signed/unsigned underflow, or `SPAGE_DB_PAGESIZE` mismatch: **Cleared** (Level 3 + Level 5 probes).
- `SERVER_MODE` `locator_finalize(NULL)` `csect_enter` assert before `cubthread::initialize()`: **Rejected as unreachable** (`sboot_initialize_server` aborts; `CREATEDB` is `SA_ONLY`; pre-existing across lines `1425-1578`).
- `copydb -r` / `restoredb` / `renamedb` destructive failure on `oos_trigger_threshold`: **Cleared** (Level 3).

---

## Budget Accounting

- **Budget Mode:** `bounded` (no explicit user token/currency ceiling supplied).
- **Enforcement Mechanism:** `none` (prompt scope and role targets only; no hard cumulative cap enforced by harness; overshoot is possible).
- **Telemetry:** Account-wide usage telemetry and per-agent token attribution are unavailable in this harness (`unknown`).
- **Actual Agent Count & Allocation:** 2 specialist reviewers (`systems-boot` on `pro`, `storage-oos-recovery` on `inherit`, 0 retries) + 1 coordinator (build/install, `cubrid-static-check`, `codestyle.sh`, script execution, 6 runtime probes including `F-01` replay, adjudication, publication, and `verdict.json`). Target scope boundaries were met without extra agents.
