# Coverage — CUBRID/cubrid#8958 at 9e26fa7f27950b569a692274cec58ea34ac42a7f

| Path / hunk | Invariant | Primary owner | Second owner | Evidence | Result | Remaining |
|---|---|---|---|---|---|---|
| `oos_file.cpp` `#include <cerrno>`, `OOS_RECLAIM_GROWTH_WAIT_MSECS` | constants / ETIMEDOUT | Systems+Concurrency | — | source | ok | none |
| `oos_reclaim_is_interrupted_unlocked ()` | mutex released around session read; relock; no throw | Systems+Concurrency | Coordinator | source L3 | ok | none |
| `oos_reclaim_wait_growth_locked ()` | timed wait, ETIMEDOUT mapping, test waiter counter | Systems+Concurrency | Coordinator | source L3 + ctest L4 | ok (CF-1, CF-2, CF-4 non-blocking) | none |
| `oos_reclaim_claim_growth ()` loop | single-flight lock; claimed false on error; no dangling ref; no lost wakeup | Systems+Concurrency | Storage+Recovery+HA (shared question) | source L3 + ctest L4 | ok | none |
| `oos_reclaim_claim_growth ()` error setting | er_set outside mutex; msg 812 args | Systems+Concurrency | Coordinator | source | ok | none |
| `oos_alloc_page_with_reclaim ()` call + comment | ER_INTERRUPTED propagates, others absorbed | Storage+Recovery+HA | Systems+Concurrency | source L3 | ok | none |
| callers: `oos_find_best_page`, `oos_insert*`, heap_oos, locator, loaddb, HA apply | error propagation, partial chain undo, sysop/topop abort, latches | Storage+Recovery+HA | — | source L3 | ok (C1, C2 pre-existing) | none |
| Recovery/undo/postpone/vacuum reachability | must-not-fail threads never get ER_INTERRUPTED | Storage+Recovery+HA | Systems+Concurrency | source L3 + ctest L4 (check_interrupt=false test) | ok | none |
| HA log production | no new record/field; no repl item for partial chain | Storage+Recovery+HA | — | source L3 | ok / N/A for field readers | none |
| `oos_test_reclaim_sweep_step ()` call site | test bridge signature | Systems+Concurrency | — | build + ctest | ok | none |
| `unit_tests/oos/test_oos_growth_sweep.cpp` (3 new tests + helpers) | tests exercise bug path; no flake | Systems+Concurrency | Coordinator (stress) | ctest 19/19; 480 contended runs | ok (CF-1 unreproduced) | none |
| Linked TC PRs (`tc/pr-8958` ×2) | rulebook; TC need | Coordinator | — | checker output; 0 files | ok, no TC needed | keep open until /cubrid-pr-merge |

Shared challenge question (both reviewers, independent): "Can a thread interrupted while waiting in `oos_reclaim_claim_growth` leave the per-file growth state, the interrupt flag, or the error context inconsistent such that (a) another grower is blocked forever, (b) two growers run the sweep/file_alloc concurrently, or (c) the interrupt is consumed but not reported?"
- Systems+Concurrency (opus): (a) no, (b) no (CF-3 timing case not reachable under DROP locking), (c) no.
- Storage+Recovery+HA (sonnet): (a) no, (b) no new path, (c) no.

Not-applicable roles: none dropped; Storage, Recovery and HA were combined into one seat because the change touches no page layout, log record, or replication record.
