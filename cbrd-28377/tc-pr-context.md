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

(recorded after publication)
