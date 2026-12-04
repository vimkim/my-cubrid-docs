# Coverage: code review of PR #8964 (CBRD-28022)

Snapshot: base and merge base `a76b0c0f689b3148eb70d63901817872bfbdd3ce`, head `13caf84f897153a8956efa6995de523ec6f6955f`. Report: [code-review.md](code-review.md).

| Path / invariant | Primary reviewer | Second seat | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/transaction/log_manager.c`, `.h`: the release runs exactly once, only after START_POSTPONE has an LSA or after `LOG_SYSOP_END`, and appends no log record | recovery (opus) | systems (sonnet) | source pins (level 3). `assert (release.func == NULL)` held in every debug test run (level 4) | safe | none |
| Q1 (shared): unfixing the heap pages at START_POSTPONE is safe against abort, crash before or after its flush, restart finish-postpone, slot reuse, and WAL | recovery (opus) | concurrency (sonnet), independent | S1–S4 (level 3). TLA+ PR shape 5/5 PASS and negative control FAIL (level 4, model) | both seats: safe | none |
| `src/query/vacuum.c`: `vacuum_heap_record` OOS branches, `vacuum_heap_release_record_pages`, `vacuum_heap_commit_oos_sysop` | concurrency | systems | source (level 2–3). ctest reclaim_hold passes, fails on the old-latch emulation (level 4) | safe except R-1 | R-1 hardening is optional |
| Q2: `vacuum_heap_page` continues correctly after the re-fix (vacuum status, page removal, helper state, header page, next objects) | concurrency | coordinator (compactdb actor) | source (level 2–3) | R-1 unverified, low impact | optional probe |
| `src/query/vacuum_oos.cpp`, `.hpp`: commit wrapper signature and include | systems | concurrency | debug and release `-Werror` builds (level 4) | no defect; include is a nit | none |
| `src/storage/oos_file.cpp`, `.hpp`: test hook guarded by `CUBRID_UNIT_TEST_ENABLED`; reclaim never reads the heap slot | systems | recovery | source and builds | no defect | none |
| `unit_tests/oos/*`: tests fail before and pass after, no hook leak, no fixed-sleep pass condition | systems | coordinator replay | ctest logs (level 4) | adequate for the latch; the slot-reuse gap is SS-3 | none |
| HA: log production and order, replication info | recovery | — | source (level 2) | not applicable | none |
| Performance: extra latch round trip per OOS row removal | concurrency | — | source only | not measured; no regression claimed | none |
| TC PRs `tc/pr-8964` (two repos) | coordinator | — | `cubrid-tc-rules-check` exit 0, diff 0 files in both | no TC change, no breach | keep open until `/cubrid-pr-merge` |

Missing independent challenge: R-1 was raised independently by two seats, concurrency (C1) and systems (SS-2), but neither seat executed it.
