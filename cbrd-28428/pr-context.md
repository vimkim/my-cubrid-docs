# CBRD-28428 PR draft context

- Ticket: CBRD-28428 (`Analysis`, Minor) — https://jira.cubrid.org/browse/CBRD-28428
- Source: `vimkim/cubrid` branch `CBRD-28428`, `SOURCE_COMMIT` `7e5b34542b186a398190e110d7542058acf97dae` (merge base `5d86d4e3a3` on `origin/develop`)
- Push routing: `vk`; the branch does not exist there at preparation time
- Target: `CUBRID/cubrid`, base `develop`. Operation: `create` (`--draft --assignee vimkim`)
- Proposed title: `[CBRD-28428] Report an interrupted stand-alone VACUUM as an error`
- Docs: task branch `cbrd-28428-pr`, integration branch `main`, `cbrd-28428/pr-body.md`, `cbrd-28428/pr-context.md`
- Testcase repositories: no change. Every item is assigned to `unit_tests` (error injection is needed).
- Authorization: the task request of 2026-12-23 and the standing Draft PR authorization of the same day.

## Verification evidence

- Release, gdb injection, one database per case: see the table in `pr-body.md`. Extra case after the fix: interrupt at the third block check, 310 -> 372, so finished blocks are saved.
- Debug before the fix: the first page fix and the heap page fix stop csql on assertions (`vacuum_data_load_first_and_last_page`, `vacuum_check_shutdown_interruption`).
- Unit test: passes with the fix. Without the fix it aborts on the first page fix. With only the error report removed it fails with 0 instead of -4.
- Full unit test run (110 tests, load average about 130): 3 failures. Two workspace tests timed out at 60 s and passed when rerun. `test_oos_vacuum_server` (`HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute`, -1 instead of -1396) fails the same way with the unmodified library.
- Release build: `object_domain.c` fails with `-Werror=return-local-addr` on GCC 11 on the unmodified base. It was built with `-Wno-error=return-local-addr`; the changed file has no warning.
- Static analysis of the change: 0 new findings. `xvacuum` 150 -> 156 lines.

## Publication result

- Draft PR: https://github.com/CUBRID/cubrid/pull/9456 (created 2026-12-23, title and body as proposed).
- First published head: `5b69a2ee07`. CI was held because the testcase branch was based on a newer `develop`, so the branch was rebased (one incoming commit, `src/broker/broker_monitor.c` only; the patch is unchanged) and pushed with a lease. The unit test passed again on the rebased build. The gdb, static analysis, and shell results above are from `5b69a2ee07`.
- Regression: shell case `cbrd_28196` passed with the fix.

## Review follow-up (2026-12-23)

- Head `b054df273f922cff4488c0c4f647070778bdf0df` adds three lines to the unit test: it checks that `VACUUM` restores the interrupt checks (review suggestion S-2). With the restore removed from `xvacuum`, the test now fails. The condition of the log record check stays uncovered: that needs an interrupt in the middle of a block, and the test has no deterministic way to raise one.
- PR body: an error is promised only when `VACUUM` stops with blocks left (S-1).
- Greptile left no review thread.
- Full unit test run: `test_oos_vacuum_server` fails as on the base. `test_oos_concurrent_insert_1` to `_3` failed at a load average of about 90 (round 3 timed out at 60 s) and passed when rerun.
