# Review Coverage: CUBRID/cubrid#9222 (CBRD-28819)

## Current snapshot (`087150b523fdae20e4f4e6eb3f5a406f23c84588`)

Base and merge base `a06e9f5af550cb0b2c9dcd0d049ddb0deb0a54b5`, previous published head `a2b8179de87c59a7eaa8df9285384fa0e32c4d62` (superseded intermediate `75078f27eb1c6a724e9c2c483e0d529cb2d0422e`), full patch SHA-256 `821544477174db4f444631bf60abbb1c07bf63441a44c1f4163bf745c0420128`.

| Path or invariant | Reviewer | Second check | Level | Result | Remaining action |
|---|---|---|---|---|---|
| `src/query/vacuum.c` (post-merge `CBRD-26929` / `CBRD-28276` / `CBRD-28281`, retry filter lifecycle, `had_ignored_error`, `drop_files_version`, test hook) | Core Systems (`Gemini Neon (XHigh)`) | Concurrency & Test (`Gemini Hydrogen (High)`), Coordinator (`ctest`) | 3–4 | Pass (no defect) | None |
| `src/query/vacuum.h` (`vacuum_heap_page` signature + `VACUUM_HEAP_OOS_FILES` merge) | Core Systems | Coordinator (`debug_gcc_unit` build) | 3–4 | Pass | None |
| `src/query/vacuum_oos_retry_filter.hpp` (class contract, `noexcept`, bounds `4096`/`256`, OOM fallback) | Core Systems | Concurrency & Test | 3–4 | Pass (minor note: extra blank `*` line on line 2 vs `docs/pull-requests.md:10`) | Optional cleanup |
| `src/storage/heap_file.c` (`heap_vacuum_all_objects` passing `&oos_files` and `NULL`) | Core Systems | Coordinator (`debug_gcc_unit` build) | 3–4 | Pass | None |
| `unit_tests/oos/CMakeLists.txt` (6 PR #9222 targets + merge with `CBRD-28276` properties) | Concurrency & Test | Coordinator (`ctest`) | 4 | Pass | None |
| `unit_tests/oos/test_oos_vacuum_retry_filter.cpp` (7 unit tests) | Concurrency & Test | Coordinator (`ctest`) | 4 | Pass (`7/7`; minor note: extra blank `*` line on line 2 vs `docs/pull-requests.md:10`) | Optional cleanup |
| `unit_tests/oos/test_oos_real_vacuum_server.cpp` (`75078f27eb` `next_rerun_window_sec` + 5 narrow-retry tests) | Concurrency & Test | Coordinator (`ctest`) | 4 | Pass (`5/5`; minor note: `ran_one` Release slack at line 2644) | Optional cleanup |
| Shared challenge: narrowing safety, VFID parity, and filter lifecycle after merging `CBRD-26929`, `CBRD-28276`, `CBRD-28281` | Core Systems (`Gemini Neon (XHigh)`) | Concurrency & Test (`Gemini Hydrogen (High)`), independent | 3–4 | Cleared; both reviewers agree | None |
| Crash recovery & HA / replication | Core Systems | — | 3 | Not affected (no WAL record or disk format change) | None |
| TC PRs `#5057` (`cubrid-testcases`) and `#5804` (`cubrid-testcases-private-ex`) | Coordinator | `cubrid-tc-rules-check --fetch` | 4 | Not applicable (`0` changed files; rulebooks read) | Keep Draft open for `tc-pin` |

### Commands executed at `087150b523`

| Command | Exit | Result |
|---|---|---|
| `just configure-build-and-install` (`debug_gcc_unit`) | 0 | Configured, built, and installed |
| `just clangd-refresh && cubrid-static-check a06e9f5af550cb0b2c9dcd0d049ddb0deb0a54b5 087150b523fdae20e4f4e6eb3f5a406f23c84588` | 0 | 0 new cppcheck, 0 clang-tidy, 0 CPD clones, 0 complexity flags (4 `src/` files analyzed) |
| `source .cub-workenv/env.sh && ctest --test-dir build_preset_debug_gcc_unit --no-tests=error --output-on-failure -R "vacuum\|oos_db"` | 8 | 27/28 passed (`183.46 s`): all 6 PR #9222 tests passed (`test_oos_vacuum_retry_filter` `0.03 s`, `test_oos_real_vacuum_narrow_retry_heap` `9.35 s`, `notify` `10.34 s`, `two_heaps` `18.34 s`, `dropped_heap` `4.31 s`, `reclaim_fault` `4.32 s`), plus `test_oos_vacuum_retry_schedule` (`0.03 s`) and `test_oos_real_vacuum_latch_timeout_backoff` (`18.31 s`). 1 pre-existing `develop` failure: `test_oos_vacuum_server` (`HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute`, `-1` vs `-1396`). |
| `cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/develop --pr 9222 --base origin/develop --fetch` | 0 | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped` |
| `cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases-private-ex/develop --pr 9222 --base origin/develop --fetch` | 0 | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped` |
| `gh pr checks 9222 --repo CUBRID/cubrid` | 8 (pending) | 6/6 static/TC checks passed (`Check TC PRs`, `code-style`, `cppcheck`, `license`, `memory-monitor-check`, `pr-style`); 7 `gha-ci` / Greptile jobs still running |

*(Note: initial `cubrid-static-check` before `just clangd-refresh` exited 3 due to stale compile database missing `writeset_types.hpp`; discarded after refreshing compile database.)*

---

## Previous snapshots (archived summaries)

- **`a2b8179de87c59a7eaa8df9285384fa0e32c4d62` (2026-12-17):** Base/merge-base `42aec946738449b72535292a5a1ce6c4aed3ed21`, patch SHA-256 `5a64c373e7ae63010edbc877da7300730ba99c3e30c63a73f3201c19fe6b60b7`. `debug_gcc_unit` 25/25 + 30/30 DROP loop, `release_gcc_unit` `C1` probe 2/2 + 3 s delay DROP test 3/3 + 25/25 OOS ctest, `cubrid-static-check` 0 new issues, `cubrid-tc-rules-check` 0 TC files. Archived at [`019c713951d8e6810a0886323aa3ca0fd7ada909`](https://github.com/vimkim/my-cubrid-docs/blob/019c713951d8e6810a0886323aa3ca0fd7ada909/cbrd-28819/pr-9222-review-coverage.md).
- **`87d756399565912bfcd980aaafac31e340ccaa6b` (2026-12-16):** `C1` (`P3`) and `T1` (`P3`) reproduced in Release and resolved at `a2b8179de8`. Archived at [`d9fa1825dc02b3b13a48d26f29f134a8d26f91`](https://github.com/vimkim/my-cubrid-docs/blob/d9fa1825dc02b3b13a48d26f29f134a8d26f91/cbrd-28819/pr-9222-review-coverage.md).
- **`bc6b9834446963ff63fe3f3e5194c760ed9038b3` (2026-12-15)** and **`90903b807b640a2394e4fb4e6b08704babc0f6c1` (2026-12-14):** Initial implementation and delta review coverage (`10/10` and `6/6` focused OOS ctests).
