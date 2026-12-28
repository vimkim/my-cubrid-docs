# CBRD-28573 PR draft context

- Ticket: CBRD-28573 (Sub-task of CBRD-27193), JIRA status `Analysis`
- Source: branch `CBRD-28573` of github.com/vimkim/cubrid (remote `vk`), `SOURCE_COMMIT` `5ce4900990dc6c85b46cb2a4c7a86aa7690814fd`, on `origin/develop` `5d86d4e3a3`. The remote branch does not exist yet.
- Target: `CUBRID/cubrid`, base `develop`. Operation: create. No existing PR for this head.
- Title: `[CBRD-28573] Release a held page's dealloc protection only on its BCB`
- Body: `cbrd-28573/pr-body.md` (no separate explanation)
- Docs task branch `cbrd-28573-pr`, integration branch `main`

## Operations

Authorization: the user's task message of 2026-12-23 ("`vk` 푸시·Draft PR 생성·정방향 JIRA 전이·... `cubrid-pr-flow start`(/run all)도 상시 승인되어 있으므로 중간 확인 없이 이어서 실행하세요") and the standing authorization of the same date in `cubrid-vimkim.md`.

1. `git push vk CBRD-28573`
2. Create the draft PR (`vimkim:CBRD-28573` -> `develop`), assignee `vimkim`
3. JIRA transition skipped: already `Analysis`
4. Hand off to cubrid-pr-flow; no reviewers requested, PR stays Draft

## Verification evidence (local)

- Before the fix (develop `637375a93c` engine with the new test, debug): 4 cases failed because the other request's protection was gone, 2 cases aborted at `page_buffer.c` 14229 and 14627 (`assert (false)`), 3 control cases passed.
- After the fix: see below.
- `71ade067d5` (same patch on `637375a93c`, `git range-diff` shows `=`): full debug ctest 107/108. The failure is `OosVacuumCodePathServer.HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute` (returns -1 instead of -1396) in `test_oos_vacuum_server`, recorded by earlier work as a develop failure since #8884. It was not rerun on an unmodified develop here.
- `5ce4900990`: debug build and install; `test_pgbuf_ordered_refix_server` and `test_pgbuf_conditional_latch_server` passed; `test_oos_vacuum_server` without the known case, 17/17.
- Release (RelWithDebInfo, local GCC 11.5): both page buffer tests passed (9/9, 4/4), about 220 repeats of the new test in 70 s without a failure. Two warnings outside this change (`object_domain.c` return-local-addr, `test_oos_sql_visible_version.cpp` sign-compare) stop the local `-Werror` build, so they were made non-fatal in the build cache only. No warning in the changed files.

## Static check (637375a93c..71ade067d5, same patch)

cppcheck 0, clang-tidy bugprone 0, duplicated code 0, complexity flags 0.

## Notes

- PR #8972 (CBRD-28571) edits the hash search lines that this change removes. The JIRA analysis of 2026-12-05 settled the order: the later PR adapts to the one merged first. #8972 merged first (2026-12-24, `b33e73b3a1`), so this PR adapted. See [Develop merge](#develop-merge-2026-12-28-head-8e1e35a28e).
- No testcase repository change: every checked item needs a fixed thread order inside the page buffer, so all are in `unit_tests`.

## Publication record (2026-12-23)

- Pushed `vk/CBRD-28573` = `5ce4900990dc6c85b46cb2a4c7a86aa7690814fd` (new branch).
- Created draft PR https://github.com/CUBRID/cubrid/pull/9454 (assignee `vimkim`). The live body equals `pr-body.md`.
- JIRA transition skipped: already `Analysis`. No reviewers requested.
- TC Branch Sync opened cubrid-testcases#5358 and cubrid-testcases-private-ex#6118; both stay empty.
- The first `cubrid-pr-flow start` was cut by a 110 s command limit after it posted the Greptile request and before it launched the self-review and CI. It was restarted with `--reset-review-attempts`.

## Body revision (2026-12-23, head `c48dc6c21a`)

- The body now names both failing `HeapRecdesGetOosRefsRejects*` cases and reports the full debug ctest of `c48dc6c21a`: 104/108. Both cases were recorded as failures at develop `5c72a93aee` (`cbrd-29065/pr-context.md`).
- `test_oos_concurrent_insert_1` timed out twice with the database on `/home` (99.7% disk utilization, 14-18 ms per 4 KiB sync write). `_2` and `_3` refused to start because the server of `_1` still ran. With the database on NVMe the same command passed in 16, 15 and 13 s.
- The JIRA comment on the changed verification plan was already live (posted from `my-cubrid-jira` `16f4cc9`), so it was not posted again.
- `cbrd_27120`, `cbrd_27062` and `cbrd_27263` passed in CI run 51298095432. The only `test_shell` failure there is `cbrd_28270` (see `ci-analysis.md`).

## Develop merge (2026-12-28, head `8e1e35a28e`)

- `8e1e35a28e3d148dcdf80d39c891e9d2e02d43c6` merges develop `418ad73eb6` into `c48dc6c21a`. It was pushed to `vk/CBRD-28573` without force.
- Conflicts: two places in `src/storage/page_buffer.c`, the error exits of `pgbuf_ordered_fix()` and `pgbuf_ordered_callback()`. Both keep the PR side, `pgbuf_bcb_release_kept_avoid_dealloc()`. The hash search and the `trylock_failed` handling that #8972 added there are gone. The rest of #8972 stays.
- Debug (`debug_gcc_unit`): `test_pgbuf_ordered_refix_server` 9/9; `test_pgbuf_conditional_latch_server` 3 passed, 1 skipped by design (`RefusedPromotionDoesNotBlockReaders`). Release: 9/9 and 4/4. The full ctest was not run again on this head.
- `cubrid-static-check`: no new finding.
- Both TC branches were synced with develop by merge commits (cubrid-testcases `8e87a03681`, cubrid-testcases-private-ex `3153801e5d`). They have no changed files.
- CI run 52226267562: all six contexts passed.
- The approval of hornetmj is on `c48dc6c21a`. The merge changed 14 lines of the PR diff after it.

## Body revision (2026-12-28)

- Operation: update the body of #9454 only. The title, the state and the reviewers stay the same. The user asked for this update on 2026-12-28.
- The live body before the update equaled the saved `pr-body.md`.
- Changes: #8972 is now described as merged, the test results are those of `8e1e35a28e`, and the four ctest failures of `c48dc6c21a` are shorter. #9389 (CBRD-29089, `5147afb6b2`) states that it fixes the consistent `test_oos_vacuum_server` failure. This was not run here.
- Published on 2026-12-28 from docs commit `337bf5609a`. The live body equals `pr-body.md`. No reviewer was requested.

## New conflict with #9457 (observed 2026-12-28)

- #9457 (CBRD-28528, `e70f4fbd27`) merged on 2026-12-28 and made #9454 conflict again. This was checked with `git merge-tree` of `8e1e35a28e` and develop `5147afb6b2`. The branch was not changed.
- `unit_tests/oos/CMakeLists.txt`: both sides add one test name at the same place of the list. Keep both.
- `unit_tests/oos/test_pgbuf_conditional_latch_server.cpp`: both sides moved `other_thread` to a header, and only the include lines conflict.
- No text conflict, but duplicate code: `test_other_thread.hpp` (this PR) and `test_server_other_thread.hpp` (#9457) define the same class.
- `src/storage/page_buffer.c` merges without a conflict.
- Resolved in the second develop merge. See the next section.

## Second develop merge (2026-12-28, head `3bc5d629c8`)

- `3bc5d629c8161138a874caf20cd26e09a893526d` merges develop `eb2e743e12` into `8e1e35a28e`. It was pushed to `vk/CBRD-28573` without force.
- Conflicts: only the two unit test files above. `CMakeLists.txt` keeps both new tests. `test_pgbuf_conditional_latch_server.cpp` is now the same as in develop. `test_other_thread.hpp` is deleted, and `test_pgbuf_ordered_refix_server.cpp` includes `test_server_other_thread.hpp` of #9457.
- The lines that the PR adds to `page_buffer.c` are the same as at the approved `c48dc6c21a`. Only the removed lines differ, because of #8972.
- Debug (`debug_gcc_unit`): `test_pgbuf_ordered_refix_server` 9/9; `test_pgbuf_conditional_latch_server` 3 passed, 1 skipped by design; `test_pgbuf_oldest_unflush_lsa_server` 3/3; `test_oos_vacuum_server` 19/19; `test_oos_reference_errors` 14/14. Release: 9/9, 4/4 and 3/3 for the three page buffer tests. The full ctest was not run on this head.
- `cubrid-static-check`: no new finding.
- Both TC branches were synced to the develop commits that match the engine (cubrid-testcases `9f3e269eb3`, cubrid-testcases-private-ex `2b4bef03fd`). They have no changed files.
- CI run 52245653896 (merged with develop `90176ec`): all six contexts passed.

## Second body revision (2026-12-28)

- Operation: update the body of #9454 only, after CI passed. The user approved this plan on 2026-12-28. The title, the state and the reviewers stay the same.
- The live body before the update equaled the saved `pr-body.md`.
- Changes: the header name, the test results of `3bc5d629c8`, and the #9457 conflict.
- hornetmj gets one PR comment that asks for confirmation of the changes since `c48dc6c21a`. No review is requested again.
