# Coverage: CUBRID/cubrid#9033 at `1cc8b9c104` (attempt 2, delta review)

- **Delta:** `2a3afdeaf918412d3dfae67b2cdb214da55b6b0f..1cc8b9c104e47c9c5537e2429130c3b66d2d0ee9`.
- **Full comparison:** `e228a2a9d0342c4c0c04950932300f467a1d3a5c..1cc8b9c104e47c9c5537e2429130c3b66d2d0ee9`.
- **Seat:** CO (coordinator, Claude Opus 5.5) only.

## Changed paths in the delta

| Path | Owner | Invariant | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/storage/heap_file.c` `heap_attrinfo_prepare_oos_insert_requests` (L15320–L15376) | CO | (a) Every payload this function mallocs is either held in `payloads`, which the caller's cleanup frees, or freed here; (b) after the up-front `reserve`, `push_back` never allocates; (c) the counting condition matches the insert loop's condition | Source; ASan pattern probe on the real `oos_small_vector.hpp`: 40 column counts × 9 failure points = 360 runs, 3 of 3 passes clean; negative control with the attempt-1 shape leaks 64 allocations; ctest regression 10/10 | **F2 fixed** | — |
| `unit_tests/oos/sql/CMakeLists.txt` (L95–L102, L116) | CO | Every test in the binary matches exactly one ctest filter group | Filter-coverage script: 12+13+11+8+4 = 48, which is both the number of unique matches and the binary total; 0 unmatched | **F1 (registration) fixed** | — |
| `unit_tests/oos/sql/test_oos_sql_deferred_write.cpp` (L2208–L2306, L2378–L2413) | CO | The tests reach the OOS path they claim to test, leave no fault hook armed, and pass alone, together and in the full binary | `ASSERT_TRUE (heap_recdes_contains_oos)` at L2267 and L2296; RAII disarm at L2275; `FORCE_OUTLINE` selection rule at `heap_file.c:14950`; 3 rounds of 4 alone, 4 combined and 48 in one process, all passing | **F1 (test defect) fixed** | — |

## Unchanged paths from attempt 1

All other PR paths are byte-identical between `2a3afdeaf9` and `1cc8b9c104`, so the attempt-1 coverage table still applies to them (`../code-review-pr9033-2a3afde/coverage.md`). That includes M1–M3, which are carried over unchanged.

## Regression checks

| Check | Result |
|---|---|
| `ctest -R 'test_oos_sql_deferred_write\|test_oos_reference_errors'` | 8/8 (including setup and cleanup) |
| `ctest -R 'test_oos_server$\|test_oos_update_reuse_\|test_oos_server_crash_recovery'` | 10/10 |
| `cubrid-static-check 2a3afdeaf9 1cc8b9c104` | 0 new cppcheck, clang-tidy or CPD findings. The lizard complexity of `heap_attrinfo_prepare_oos_insert_requests` rose from 5 to 10, which is informational. |
| GNU indent 2.2.11 / astyle (CI flags) | 0 diff lines |

## Base drift

`origin/develop` is now at `ce346033393437f62ad6550c5ad7a3dff64c8203`, 18 commits past the merge base.
- A new overlap with this PR comes from CBRD-28628 (`8196f6307f`), which touches `heap_file.c` and `locator_sr.c`:
  - It renames the LOB directory and adds an early `S_ERROR` return in `heap_attrinfo_dbvalue_to_recdes`. That return has the same shape as the existing `heap_get_class_hfid` failure path.
  - It does not interact with the scratch lease.
- `git merge-tree` is clean.
- The merged tree was not built.

## Missing independent challenge

Coordinator-only, so no second seat checked the F2 fix independently. Here the source argument, the probe and its negative control agree.

## Coverage limits (carried from attempt 1; still open)

- No engine-level ASan run over nested-DML SQL scenarios.
- No HA end-to-end run.
- No build of the merged tree.
- No release-preset build.
