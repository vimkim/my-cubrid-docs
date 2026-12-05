# CBRD-28273 / PR #8953: follow-up to the self-review minors and the Greptile thread (2026-12-05)

## Authorization

User approval relayed by Herdr Commander, 2026-12-05 (Option A): fix the valid P3 points of `code-review-pr8953.md`
and the open Greptile thread without scope creep, verify locally, commit and push to `vk`, reply on every Greptile
thread (never resolve), post `@greptileai review this` once, and run `cubrid-pr-flow start` after a new commit.
No merge, no JIRA change, no re-request of APPROVED reviewers.

## Dispositions

| Item | Decision | Reason |
|---|---|---|
| Greptile P2 (r4799450477): no case where the first NEXT VALUE changes only `started` | **Fixed** in `51493c160c` | Valid. `serial_row_write_keep_value ()` merges when `current_val` *or* `started` differs; both DDL tests started from `started == 1`, so a merge that dropped `started` passed. New test `AlterOverTheFirstNextValueKeepsStartedFromThePage`. Mutation M4 confirms the gap and the fix. Reply: https://github.com/CUBRID/cubrid/pull/8953#discussion_r4808864957 |
| Minor 1: failure cascade into sibling binaries after a crashed `keep_form` run | Not changed | Affects diagnostics only after a run that already failed, and `keep_form` itself reports the first failure. The fix would edit the sibling tests (`test_oos_sql_serial`), which is outside this PR. |
| Minor 2: stale CMake comment "this binary owns oosserialdb" | **Fixed** in `51493c160c` | One line: "the serial binaries share oosserialdb". |
| Minor 3: coverage is SA-only | **Fixed (comment)** in `51493c160c` | The file header now says the tests run in SA mode only, which SERVER_MODE branches they skip, and that the DDL tests model a NEXT VALUE of the DDL's own transaction. A CS-mode isolation TC is a separate scope. |
| Minor 4: no crash-restart variant | Not changed | Crash redo of the redo-only keep-form row is a different property from the two branches the ticket names; it would be a new test design (like `test_oos_sql_crash_recovery`). Candidate follow-up. |

## Verification (debug_gcc, UNIT_TEST_OOS=ON, head `51493c160c`)

- Build: `cmake --build --preset debug_gcc -- -k 0` with JDK 8 first on `PATH`, then `just install` (exit 0). Only
  `test_oos_vacuum_server` and `test_oos_real_vacuum_server` fail to compile (pre-existing, #8251; fix #8895).
  Note: a `cub_master` of this worktree's install, running since 2026-12-04 20:48, blocked the install; it was
  stopped with `cubrid service stop` under this worktree's environment.
- CI code-style script (`.github/workflows/codestyle.sh`): file unchanged.
- `ctest -R test_oos_sql_serial`: 5/5 passed (setup, `serial`, `serial_rollback`, `serial_keep_form` with 5/5 tests, cleanup).
- OOS ctest (`-R 'test_oos|oos_'`): 74/81 passed; the 7 not run are registrations of the two uncompilable binaries.
- Mutation M4: removed the `heap_attrinfo_set` of `started` in `serial_row_write_keep_value ()`, built and installed:
  only the new test fails (`started` 0, next value 1, issued again); the 4 earlier tests pass. Reverted, rebuilt,
  reinstalled; source tree clean.

## Execution record

- Pushed `CBRD-28273` to `vk`: `a2bdd0e3c7..51493c160c`; remote head verified `51493c160cc37faffe3af621dbad44ed5d201de4`.
- Replied on Greptile thread r4799450477 (not resolved). Posted `@greptileai review this`:
  https://github.com/CUBRID/cubrid/pull/8953#issuecomment-7431323138
- `cubrid-pr-flow start --pr 8953 --ticket CBRD-28273 --json`: `started`, head `51493c160c`, superseded 1 run,
  review sub-tab `w2YG:t3` (attempt 2), Greptile requested, CI `skipped_unit_tests`.
- PR state after start: Ready (not draft), `REVIEW_REQUIRED`. Checks: code-style, license, pr-style,
  memory-monitor-check pass; cppcheck and Greptile pending; Check TC PRs fails as the TC Merge Gate expects while
  both TC PRs stay open until `/cubrid-pr-merge`.
- PR body: not updated (not authorized here). `pr-body-r2.md` adds the first-issue case, mutation (4) and the new ctest
  counts; it passed the material checker (`--existing-body`) and waits for review before upload.
