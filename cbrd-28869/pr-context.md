# CBRD-28869 CI carrier PR context

- Ticket: CBRD-28869. Operation: create (draft, CI only, never merged).
- SOURCE_COMMIT: 77222c0ab53f400ded9b95c4524bc9b6734da4e8 (one empty commit on develop 8b3df338a9).
- Source: vimkim/cubrid, branch CBRD-28869 (absent on the remote before the push). Target: CUBRID/cubrid, base develop.
- Title: [CBRD-28869] Run CI for the _enhance_csql03 TC-only fix. Assignee: vimkim.
- Body: cbrd-28869/pr-body.md. Docs branch CBRD-28869-pr, integration branch main.
- TC commits: cubrid-testcases-private-ex branch CBRD-28869, 351d091fe and 179ea2b8a.
- Approved by the user on 2026-12-22/23 (answer "승인"): push the empty-commit branch to vk, create the Draft PR,
  push the two TC commits to tc/pr-<N>, run "/run shell" once, report, then stop.
- Not approved at that time: closing the Draft PR, opening the TC-only PR, JIRA transition.

## Results

- 2026-12-23: pushed vimkim/cubrid CBRD-28869 at 77222c0ab5 and created https://github.com/CUBRID/cubrid/pull/9422 (draft, body verified).
- TC commits pushed without force to cubrid-testcases-private-ex tc/pr-9422 at 0c6a8eacc (https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6075).
- "/run shell" once: https://github.com/CUBRID/cubrid/actions/runs/51097118923
- 2026-12-23 CI result: `_enhance_csql03` passed. The suite failed on cbrd_27594 and cbrd_29127, which also fail on develop 8b3df338a9 (run 51095204274).

## Second approval and results

Approved by the user on 2026-12-23 (answer "세 작업 승인"): the three operations below. Not approved: reviewer
requests, merge, CI rerun, JIRA transition.

1. Closed CUBRID/cubrid#9422 without merging. The bot closed TC PR #6075 and deleted tc/pr-9422.
2. Pushed 179ea2b8a to vimkim/cubrid-testcases-private-ex CBRD-28869 and created the draft PR
   https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6091 (body verified).
3. Posted jira-comment.md on CBRD-28869 as comment 4782250 (rendering verified).
