# Coverage: PR #8964 round 2 (head 1bcdb2b57b7618ba3b487a96792a020e6ef63858)

| Path or invariant | Primary reviewer | Invariant checked | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/query/vacuum.c` `vacuum_heap_commit_oos_sysop` re-fix | recovery/concurrency (opus), systems (sonnet) | A deallocated or file-table page is treated as gone; no leak or double unfix; errors leave `home_page == NULL` | source (level 2-3); red check (level 4) | correct for (a) and (c) | R-2: a page that is still allocated, or `NOT_IN_HEAP` (source only) |
| `src/query/vacuum.c` `vacuum_heap_page` `goto end` on `home_page == NULL` | both | No unlogged slot is lost; the emptied-OOS reclaim still runs; the block completes | source; vacuum log `Processing log block 45 is complete` | correct | none |
| `vacuum_heap_page` status safe guard (`:1916`) after the release window | recovery/concurrency | I-NONE: NONE implies an interrupted rerun with `n_vacuumed == 0` | source schedule (level 3), coordinator recheck | at risk in debug builds (R-2) | optional probe through the crash harness |
| `src/query/vacuum.c` comment edits | recovery/concurrency | Accurate about START_POSTPONE durability | source | partly (RCV-2) | comment fix |
| `src/transaction/log_manager.c/.h` (comment-only) | recovery/concurrency | Accurate abort, restart and WAL statements; page latches only | source | accurate where edited; summary at `:4220` still overclaims (RCV-2) | comment fix |
| `src/query/vacuum_oos.hpp` include removal | systems | Same function-pointer type; every includer compiles | debug build, release `-Werror` compile of 4 includers | correct | none |
| `unit_tests/oos/test_oos_real_vacuum_server.cpp` Reusable case | systems (runs), recovery (validity) | Passes; exercises the deallocated path; isolated | 6 of 6 failures plus coordinator replay; red check; cascade replay | **fails (T-1)**; poisons the DB on failure (T-2); narrower than claimed (T-3) | fix the predicate and the isolation, then rerun under load |
| `unit_tests/oos/test_oos_server_crash_recovery.cpp`, `CMakeLists.txt` | systems (runs), recovery (validity) | Durable START_POSTPONE, a committed reuse of the freed slot, crash before LOG_SYSOP_END, restart finish-postpone | 7 of 7 passes; source validity | correct | optional: a timeout on the parent wait |
| Rest of the PR (round-1 hunks, unchanged) | round 1 | see [round-1 coverage](code-review-coverage.md) | static check over the full PR; `oos.*vacuum` 13 of 14 (only T-1 fails) | no regression found | none |
| HA | coordinator | Log records and their order unchanged | source | not applicable | none |
| Storage and performance | coordinator | No new I/O; one extra sector check per OOS row removal | source | not measured | none |
| TC PRs #4742, #5471 | coordinator | Rulebooks; `cubrid-tc-rules-check` | checker exit 0 for both; 0 changed files | no breach; no TC needed | keep open until `/cubrid-pr-merge` |

Shared challenge Q1 (opus and sonnet): both found (a) and (c) correct. On (b) and the case where the page is still allocated, opus found a reachable schedule (R-2) and sonnet found none for the reallocation variant. R-2 keeps it as unverified.
Not executed: R-2 schedule; crash before START_POSTPONE is durable; TLA+ rerun; release-build test runs; port-bound concurrent-insert tests with port 1523 free.
