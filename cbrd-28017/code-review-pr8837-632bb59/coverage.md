# Coverage: CUBRID PR #8837, attempt 3, head `632bb59a78ebe8faad1fb128734c3df4a7d4c94a`

The PR's own lines are unchanged from attempt 2. Attempt 1 and 2 coverage of those lines still applies: [attempt 1](../code-review-pr8837-9316071/coverage.md) and [attempt 2](../code-review-pr8837-9d4dd29/coverage.md).

| Scope / invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| The PR's added and removed lines are identical across the rebase | Coordinator | Level 4: `git range-diff` (context only); `diff` of the +/- lines exits 0 (218 lines each) | Identical | — |
| Base-range changes to `oos_file.cpp` and `.hpp` (functions the PR depends on, callers, test statics) | Rebase reviewer (opus) | Level 3 (S1, S2) | Not affected | — |
| `page_buffer.c` (CBRD-28379, CBRD-28426) and the unconditional WRITE latch error behavior | Rebase reviewer | Level 3 (S4, S5) | Not affected | — |
| `file_manager.c` `file_get_sticky_first_page` | Rebase reviewer | Level 3 (S3) | Unchanged | — |
| `error_code.h` and `cubrid.msg` (en_US, ko_KR) | Rebase reviewer | Level 3-4 (S6) | No renumbering | — |
| Zero-wait contexts across `src/` | Rebase reviewer | Level 3 (S7) | No new reach into the OOS path | — |
| Error propagation on the insert path (`heap_oos.cpp`, `locator_sr.c`, `heap_file.c`, vacuum) | Rebase reviewer | Level 3; `heap_file.c` screened by grep; level 4 via OOS ctest | Not affected | — |
| `test_oos_growth_sweep.cpp` and its helpers on the new base | Rebase reviewer, plus coordinator | Level 3 (S9); level 4 (5/5 `Header*`, `test_oos_growth_sweep` passes in ctest) | Valid | — |
| Full OOS ctest on the new base | Coordinator | Level 4: 73/80 passed; the 7 failures are stale binaries B1 prevents from rebuilding | Pass, except for B1 | Rerun the vacuum-server tests after #8895 merges (develop's responsibility) |

**Not applicable or not run:**
- Concurrency and HA re-review: the PR's lines are unchanged and no base change touches their contracts (S1-S8).
- Release build: not run.
- Zero-wait probe (M1): not run.
- The 7 vacuum-server tests at this head: blocked by B1.
