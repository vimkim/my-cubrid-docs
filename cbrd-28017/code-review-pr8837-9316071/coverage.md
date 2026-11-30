# Coverage: CUBRID PR #8837, head `9316071c5f5542cdf93fa517376aa26d1d28f99e`

**Systems** is the systems/concurrency reviewer (opus). **Storage** is the storage/recovery/HA reviewer (sonnet).

| Path / invariant | Primary owner | Also checked by | Invariant | Evidence | Result | Remaining action |
|---|---|---|---|---|---|---|
| `src/storage/oos_file.cpp`: `oos_find_best_page_fix_header` (new) | Systems | Storage | Holds no page on failure; sets an error on every failure path; stats-missing case returns `ER_HEAP_OOS_CORRUPTED_RECORD` | Level 3 (both reviewers), level 4 (new tests) | Cleared | — |
| `oos_find_best_page`: the three early returns | Systems | Storage | No fallback growth on header failure; balanced latches; the loop continues correctly after the re-fix | Level 3, level 4 (first fix only) | Cleared | Optional M3 test for the re-fix site |
| Callers: `oos_insert_single_page_batch`, `oos_insert_within_page`, `oos_insert_across_pages`, `oos_insert`, `oos_insert_many`, heap and locator callers | Systems | Storage | `nullptr` becomes a non-zero error; no `NO_ERROR` after failure; nothing published | Level 3 | Cleared | — |
| Recovery: partial chain, topop abort, unlogged header dirty | Storage | Systems | No partial value is committed; no logged change before the early returns | Level 3 | Cleared | — |
| Storage: growth fallback availability, zero-wait latch contention | Storage | Systems | The behavior change is bounded and intended | Level 3 | M1 (non-blocking, declared in the PR) | Optional documentation |
| `assert (false)` removals (×3) | Storage | Systems | Error paths stay correct; programming errors are still caught by `assert_release_error` | Level 2-3 | Cleared | — |
| `src/storage/oos_file.hpp`: test hook declaration | Systems | — | Present only in unit-test builds; consistent with the definition | Level 2; build passed | Cleared | — |
| `unit_tests/oos/test_oos_growth_sweep.cpp` | Coordinator | Storage (adequacy) | The tests exercise the fix | Level 4: 3/3 new tests passed | Passed; M3 gap | Optional |
| HA: applier `LC_FLUSH_INSERT_OOS` path | Storage | — | No change to the replication contract; latch errors are retried | Level 2 | Cleared (N/A for format) | — |
| Concurrency: reclaimer and inserter latch interplay on the header | Systems | Storage | No new lock-order or lifetime issue (same latch mode and order as before) | Level 3 | Cleared | — |

**Shared challenge question.** "Can the new early return leave a partially inserted OOS value that later commits, or let a caller return `NO_ERROR` after a `nullptr`?" Both reviewers, opus and sonnet, investigated it independently and both answered no. Their safety facts matched: F1 (`ASSERT_ERROR_AND_SET` at both call sites) and F4 (`S_ERROR` before the heap stub is built, plus the topop abort). They disagreed on one detail, whether the error area is empty after `assert_release` in a release build. The coordinator resolved it from source in favor of the systems reviewer (M2).

**Not applicable or not run:**
- Formal model check (`cubrid-verify-vacuum-slot-undo`): not triggered. The change does not touch vacuum, slot reuse, recovery insert, or the reclaim postpone.
- Release build: not run.
- Zero-wait contention probe: not run.
- Static check: not run.
