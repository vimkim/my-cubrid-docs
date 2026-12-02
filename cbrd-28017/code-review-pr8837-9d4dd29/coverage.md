# Coverage: CUBRID PR #8837, attempt 2, head `9d4dd29372b6a82b43d0546e68a2d2a298ae9e0c`

The primary scope is the incremental diff `9316071c5f..9d4dd29372`. Attempt 1 coverage of the unchanged code ([attempt 1 coverage](../code-review-pr8837-9316071/coverage.md)) still applies.

| Path / invariant | Owner | Invariant | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `oos_file.cpp` `oos_find_best_page`: lost-header `er_set` (M2) | Delta reviewer (opus) | An empty error area becomes `ER_HEAP_OOS_CORRUPTED_RECORD`; an existing error is never overwritten; no misleading "corrupted" text for interrupts or latch errors | Level 3 (S1-S7); level 4 (message catalog args, build) | Cleared; M2 fixed | — |
| `oos_file.cpp` `oos_find_best_page_fix_header`: hook skip/arm logic | Delta reviewer | Fires once after N skips; `NO_ERROR` disarms; unit-test builds only | Level 3 (S11); level 4 (S8 grep, build, gdb trace) | Cleared | — |
| `oos_file.hpp`: setter declaration with a default argument | Delta reviewer | Default only in the declaration; no stale one-argument callers | Level 4 (S9) | Cleared | — |
| `test_oos_growth_sweep.cpp`: `simulate_hint_loss (…, true)`, `HeaderRefix*` | Delta reviewer, plus coordinator | The sync branch is forced; the re-fix is the failing call; the test checks itself; no leak between tests | Level 3 (S12-S16); level 4 (gdb probe trace, 5/5 new tests, 73/73 OOS ctest) | Cleared; M3 fixed; N1 disproven | — |
| Production impact outside `CUBRID_UNIT_TEST_ENABLED` | Delta reviewer | Only the M2 hunk changes production code | Level 4 (S8) | Cleared | — |
| Attempt 1 invariants (F1-F7, HA) on unchanged code | — (attempt 1, two seats) | Unchanged by the delta | Carried over | Still valid | — |

**Not applicable or not run:**
- Concurrency and HA re-review: the delta has no production change besides one error-path `er_set`.
- Formal model check: not triggered.
- Release build: not run.
- Zero-wait probe (M1): not run.
- Second independent seat: none. See the report.
