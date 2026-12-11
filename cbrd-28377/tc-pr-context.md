# CBRD-28377 TC PR context

- Ticket: CBRD-28377 (Sub-task, Resolved Fixed, Fix Version guava). Engine fix: CUBRID/cubrid#8757 (merged).
- Flow: TC-only change on `develop`, CI-carrier draft engine PR.
- Authorization: user said "진행하자." on 2026-12-10 in reply to a decision list that recommended pushing the TC, creating the empty-commit draft engine PR and the TC PR, and running `/run`. Reviewer requests and ready-for-review were not part of it.

## Engine carrier PR (create)

- Target: `CUBRID/cubrid`, base `develop`, head `vimkim:CBRD-28377-ci` (remote `vk`).
- SOURCE_COMMIT: `4424f9f59b7b519c55e1fa344b04311c9bb42f31` (one empty commit on `origin/develop` `33b619a060`). Remote branch: absent before publication.
- Title: `[CBRD-28377] Carry the shell TC of the deferred OOS reclaim to CI`
- Body: `cbrd-28377/tc-carrier-pr-body.md`. Draft, assignee `vimkim`. JIRA transition: skipped (issue already Resolved).

## TC PR (update of the PR made by TC Branch Sync)

- Target: `CUBRID/cubrid-testcases-private-ex`, branch `tc/pr-<N>`, base `develop`.
- TC commit: `0bfaa6c6a` "Add shell testcase for CBRD-28377 (cbrd_28377): ..." on local branch `CBRD-28377-tc` (from `origin/develop` `d7c93697c`); cherry-picked onto `origin/tc/pr-<N>`.
- Title: `[CBRD-28377] Add a shell TC for the deferred OOS reclaim of vacuum`
- Body: `cbrd-28377/tc-pr-body.md`. Stays draft until CI and reviewer choice.

## Operations

1. Push `CBRD-28377-ci` to `vk`.
2. `gh pr create --draft` in `CUBRID/cubrid` (assignee `vimkim`).
3. Wait for TC Branch Sync, push the TC commit to `origin tc/pr-<N>` of private-ex, edit that TC PR's title and body.
4. `/run test_shell` on the engine PR through cubrid-ci-trigger.

## Results

- 2026-12-10: pushed `vimkim:CBRD-28377-ci` = `4424f9f59b`; created draft https://github.com/CUBRID/cubrid/pull/9137 (assignee `vimkim`, body matches `tc-carrier-pr-body.md`). JIRA transition skipped (Resolved).
- TC Branch Sync run 48535047390 success; created `tc/pr-9137` and draft private-ex #5702 (cubrid-testcases also got an empty `tc/pr-9137`).
- Cherry-picked `0bfaa6c6a` as `09013e1cc` onto `origin/tc/pr-9137` (`914ff1d2a`), pushed. Edited #5702 title and body (`tc-pr-body.md`); it stays draft.
- `cubrid-pr-tc-base-check`: aligned-latest. `cubrid-tc-rules-check --pr 9137`: 0 errors (shell skipped).
- `/run shell` at 2026-12-10T20:28:03+09:00 (https://github.com/CUBRID/cubrid/pull/9137#issuecomment-7584450208), gha-ci run 48535674438, `cubrid-ci-watch` request 236.
- CI run 48535674438: builds passed; `test_shell` FAILURE only from `cbrd_28399` (untriaged_repeated) and `cbrd_28482` (lax_flaky), both PR-unrelated. `cbrd_28377` PASS (shard 39, optdebug, TC `09013e1cc`).
- 2026-12-11: #5702 marked ready, reviewer `hornetmj` requested (user approval). `hornetmj` APPROVED at `09013e1cc`; approval gate PASS (`--exclude vimkim --head`).
- 2026-12-11: #5702 squash-merged as private-ex `develop` `ee5a19bb03` "[CBRD-28377] Add a shell TC for the deferred OOS reclaim of vacuum (#5702)". #9137 closed without merging. TC Branch Finalize run 48739569998 success: `tc/pr-9137` deleted in both TC repos, cubrid-testcases #4957 closed.
