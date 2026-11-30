# Code Review Report: CUBRID/cubrid#8849 (CBRD-28268, Minor-Verification)

- **Repository:** `CUBRID/cubrid`
- **Pull Request:** [#8849 — `[CBRD-28268] Check OOS threshold before createdb -r removes the old DB`](https://github.com/CUBRID/cubrid/pull/8849)
- **JIRA Issue:** [CBRD-28268](https://jira.cubrid.org/browse/CBRD-28268)
- **Review Goal:** Option-A minor/Greptile cleanup verification at pinned head commit `e6205569f3c10af1199401d7faf664a17622fd2b`, inspecting `cedfa7b46f..e6205569f3` to confirm no regressions and verify resolution of the `8K` / lower-bound test-coverage minor note from Attempt 4 (`cedfa7b46f`).
- **Prior Attempt Reports:**
  - [Attempt 1 report (`fbfea07d6c`)](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-fbfea07/report.md) (`changes-required`, `F-01` P2)
  - [Attempt 2 report (`4d404dfcdf`)](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-4d404dfcdf/report.md) (`changes-required`, `F-01` resolved, `F-02` P2 regression in `copydb -r`)
  - [Attempt 3 report (`2bf8410e4f`)](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-2bf8410e4f/report.md) (`changes-required`, `F-01`/`F-02` resolved, `F-03` P2 cross-page-size `createdb -r` `sysprm` reload ordering defect)
  - [Attempt 4 report (`cedfa7b46f`)](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-cedfa7b46f/report.md) (`no-confirmed-findings`, `F-01`/`F-02`/`F-03` resolved, 3 non-blocking minor notes)
- **Snapshot:**
  - **Base / Merge-base (`develop`):** `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
  - **Prior Head (Attempt 4):** `cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e`
  - **Current Head (Minor-Verification):** `e6205569f3c10af1199401d7faf664a17622fd2b`
  - **Full Diff (`26c69b7c69..e6205569f3`):** 9 files changed, 251 insertions(+), 11 deletions(-)
  - **Incremental Delta (`cedfa7b46f..e6205569f3`):** 1 test script file only (`unit_tests/oos/scripts/test_oos_trigger_threshold.sh` `+12/-9`; **0** C/C++ engine files changed)
  - **Review Date:** `2026-11-30` (`Asia/Seoul`)

---

## Verdict and Follow-up

- **Verdict:** `no-confirmed-findings` (0 confirmed `P0`–`P3` findings; no regressions introduced in `cedfa7b46f..e6205569f3`; `8K` and lower-bound test-coverage minor note resolved; 2 non-blocking minor notes remain)
- **Follow-up review required:** `no` — no engine files changed since Attempt 4 (`cedfa7b46f`), shell syntax passed (`bash -n` exit `0`), and all 4 modes of `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` passed well within `TIMEOUT 60`.

---

## Delta Verification (`cedfa7b46f..e6205569f3`)

- **Engine Code (`src/`):** Unchanged from Attempt 4 (`git diff --name-only cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e e6205569f3c10af1199401d7faf664a17622fd2b` lists only `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`). Attempt 4's verified dual-specialist engine review, `debug_gcc` build/install, `cubrid-static-check`, GNU `indent 2.2.11` formatting check, and Level 5 replay probes carry forward intact.
- **Test Script (`unit_tests/oos/scripts/test_oos_trigger_threshold.sh:168-180`):** Expands the non-`-r` `createdb` rejection test in `replace` mode from a single `4K:3949` case to 6 boundary cases (`4K:987`, `4K:3949`, `8K:2011`, `8K:8045`, `16K:4059`, `16K:16237`), checking normal error exit (`0 < rc < 128`), `oos_trigger_threshold` in stderr/output, and unchanged `databases.txt`. This resolves Attempt 4's non-blocking minor note #2.
- **Timing & CTest Budget (`CMakeLists.txt` `TIMEOUT 60`):** Running all 4 modes sequentially against the installed `debug_gcc` binaries passed every mode (`replace` finished in `21.32s`, comfortably under `TIMEOUT 60`). See [evidence/script-oos-threshold.log](evidence/script-oos-threshold.log).

---

## Confirmed Findings

None.

---

## Safety Facts and Effects Outside the Diff

- **Engine Invariants (`src/`):** Unchanged from `cedfa7b46f` — all prior findings (`F-01`, `F-02`, `F-03`) remain resolved with Level 5 verification in [Attempt 4 report (`cedfa7b46f`)](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-cedfa7b46f/report.md).
- **Test Isolation & Cleanup (`test_oos_trigger_threshold.sh`):** All 6 new `createdb` cases target `"$work_dir/dbnew"` inside the isolated temporary directory (`CUBRID_DATABASES="$work_dir/reg"`, `CUBRID_TMP="$work_dir/tmp"`), assert identical `databases.txt` before/after failure, and reuse `trap 'rm -rf "${work_dir:?}"' EXIT`.

---

## Coverage and Verification

Full delta matrix: [coverage.md](coverage.md).

### Checks Run at `e6205569f3`
| Check | Exact Command / Mode | Result | Artifact |
|---|---|---|---|
| Delta scope | `git diff --name-only cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e e6205569f3c10af1199401d7faf664a17622fd2b` | **Passed** (`unit_tests/oos/scripts/test_oos_trigger_threshold.sh` only) | — |
| Shell syntax & lint | `bash -n unit_tests/oos/scripts/test_oos_trigger_threshold.sh`; `shellcheck unit_tests/oos/scripts/test_oos_trigger_threshold.sh` | **`bash -n` exit `0`** (`shellcheck` exit `1` on pre-existing line 155 `SC2059` info only; 0 issues in `168-180`) | [evidence/script-oos-threshold.log](evidence/script-oos-threshold.log) |
| Timed OOS threshold script (all 4 modes) | `CUBRID=<install> PATH="<install>/bin:$PATH" bash unit_tests/oos/scripts/test_oos_trigger_threshold.sh {startup,system,replace,copy}` | **Passed** (`exit 0`: `startup` `29.64s`, `system` `16.35s`, `replace` `21.32s`, `copy` `7.95s`) | [evidence/script-oos-threshold.log](evidence/script-oos-threshold.log) |
| Carried from Attempt 4 (`cedfa7b46f`) | `debug_gcc` build/install, `cubrid-static-check` (`0` new), GNU `indent 2.2.11` (`0` diff lines), dual specialists, `replay_a4_probes.sh` (5/5) | **Valid** (0 engine files modified in `cedfa7b46f..e6205569f3`) | [Attempt 4 report (`cedfa7b46f`)](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-cedfa7b46f/report.md) |

### Coverage Limits
- Local `release` (`-Werror` / `-DNDEBUG`) build was not run locally (relying on GitHub Actions CI).
- `ctest` fixture invocation requires `$CUBRID/bin` in configure-time `PATH` (`cub-workenv init`); `test_oos_trigger_threshold.sh` was run directly against the installed `debug_gcc` binaries.
- Specialist engine inspection at `cedfa7b46f` used two in-process Gemini `research` subagents (carried forward unchanged because zero engine files changed in `cedfa7b46f..e6205569f3`).

---

## Unverified Risks, Pre-existing Notes, and Minor Findings

### Unverified Risks
None for `cedfa7b46f..e6205569f3` and `26c69b7c69..e6205569f3`.

### Pre-existing Observations Outside PR #8849 (Not Counted in `findings_count`)
- Unchanged from Attempt 4: `SB-PRE-01` (`SA_MODE` `copydb -r` overwriting `[@src_db]` with `[common]`), non-`-r` fresh `createdb` `16K` `sysprm` scaling, and `[common]` `4K` fallback during `boot_remove_all_volumes` on `origin/develop`.

### Remaining Non-Blocking Minor Findings (Not Counted in `findings_count`)
1. Pre-existing `mkdir(lob_path, 0700)` (`src/transaction/boot_sr.c:1574`) runs before `boot_sr.c:1606` (same as `1694`), leaving an empty `lob` directory on fresh `-F`/`-L` paths when `createdb` fails on `oos_trigger_threshold`.
2. Direct `db_init()` callers passing a non-power-of-2 `io_page_size` in `(4096, 16384)` log one extra `ER_DTSR_BAD_PAGESIZE` warning via `db_user_page_size_for_io_page_size()` -> `find_valid_page_size()` (`src/storage/storage_common.c:97,172`).

*(Attempt 4 minor finding #2 — `8K` and lower-bound rejection coverage in `test_oos_trigger_threshold.sh` `replace` mode — is now **resolved** by `e6205569f3`.)*

---

## Budget Accounting

- **Budget Mode:** `bounded` (focused Option-A minor-verification round; no hard cumulative cap enforced by harness).
- **Actual Agent Count & Allocation:** 0 new subagents (delta touched 1 shell test file only; engine verification carried forward from Attempt 4's 2 specialist subagents) + 1 coordinator (`git diff` scope verification, `bash -n`/`shellcheck`, timed 4-mode `test_oos_trigger_threshold.sh`, publication, and `verdict.json`).
