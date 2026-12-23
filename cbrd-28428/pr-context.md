# CBRD-28428 PR draft context

- Ticket: CBRD-28428 (`Analysis`, Minor) — https://jira.cubrid.org/browse/CBRD-28428
- Source: `vimkim/cubrid` branch `CBRD-28428`, `SOURCE_COMMIT` `5b69a2ee07a8a38eb45ed9fef1c3def03de69ad7` (merge base `637375a93c` on `origin/develop`)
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
