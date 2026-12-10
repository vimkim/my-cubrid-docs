# CBRD-26954 PR context (CI-carrier draft engine PR)

- Ticket: CBRD-26954 (OOS page search counted the slot twice and passed over a page with room)
- Kind: TC-only change, CI-carrier draft engine PR (testcase-lifecycle.md). Part of the CBRD-28817 guava TC gap work (Herdr Space oos-tc-D).
- SOURCE_COMMIT: b39452d4bdc4925267bab2c75d832f4a5b57ef7e (empty commit on origin/develop 33b619a0608e3f0348b984b74a1ca90a7fdc9b5e)
- Source: vimkim/cubrid branch `CBRD-26954` (remote branch absent before publication)
- Target: CUBRID/cubrid, base `develop`, operation `create`, draft, assignee `vimkim`
- Proposed title: `[CBRD-26954] Run CI for the cbrd_26954 TC-only change`
- Body: `cbrd-26954/pr-body.md`; TC PR body: `cbrd-26954/tc-pr-body.md`
- TC commit: private-ex local branch `CBRD-26954-tc` 6d73ef8de (from origin/develop d7c93697c), to be applied on `origin/tc/pr-<N>`.

## Authorization

- 2026-12-10, user reply "승인할게." to the Space D decision list: (1) CI-carrier draft engine PR creation, TC push to `tc/pr-<N>`, `/run shell`; (2) JIRA reason comments for CBRD-27827/27860; (3) do not submit the CBRD-27827 TC draft.

## Operations

1. Push `CBRD-26954` to vk (vimkim/cubrid).
2. `gh pr create --repo CUBRID/cubrid --draft --base develop --head vimkim:CBRD-26954 --assignee vimkim`.
3. JIRA forward-only `Start Analysis` (skip if not Confirmed).
4. After TC Branch Sync: apply the TC commit on private-ex `tc/pr-<N>`, push, set TC PR title/body, ready for review, reviewer hornetmj.
5. `/run shell` via cubrid-ci-trigger.

## Local verification (testkit focused shell, native)

- Fixed debug (develop dd84074ab8): 10/10 OK. Fix-reverted debug (local f96ecd65e5, never pushed): 10/10 NOK on verdicts 2 and 4 at S = 5388..5395. Fixed release: 3/3 OK.
- cubrid-tc-rules-check: 0 errors (shell skipped by the checker).

## Results
- 2026-12-10: pushed vimkim/cubrid `CBRD-26954` = b39452d4bdc4925267bab2c75d832f4a5b57ef7e; created draft PR https://github.com/CUBRID/cubrid/pull/9136 (assignee vimkim). Body matches `pr-body.md`.
- JIRA transition skipped: CBRD-26954 is `Closed`.
- TC Branch Sync run 48534951839 success: private-ex#5701 and cubrid-testcases#4956 (draft, no change) on `tc/pr-9136`.
- Private `tc/pr-9136` = 55a9471eeae5c19416631bfae044085a55e661f9 (TC commit cherry-picked onto init b61fc5b76). `cubrid-pr-tc-base-check --pr 9136`: PASS aligned-latest. rules-check: 0 errors.
- private-ex#5701: title/body from `tc-pr-body.md`, ready for review, reviewer hornetmj requested.
- `/run shell` posted 2026-12-10T11:27:03Z (https://github.com/CUBRID/cubrid/pull/9136#issuecomment-7584425815); gha-ci run 48535503049; cubrid-ci-watch request 235; work-tracker 1243.
- Lifecycle: merge #5701 first (approval gate), then close #9136 without merging. Never close #9136 earlier.
