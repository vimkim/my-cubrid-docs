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

- PR #8972 (CBRD-28571, open, approved, conflicting) edits the hash search lines that this change removes. The JIRA analysis of 2026-12-05 settled the order: the later PR adapts to the one merged first.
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
