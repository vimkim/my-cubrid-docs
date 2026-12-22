# CBRD-28869 CI carrier PR context

- Ticket: CBRD-28869. Operation: create (draft, CI only, never merged).
- SOURCE_COMMIT: 77222c0ab53f400ded9b95c4524bc9b6734da4e8 (one empty commit on develop 8b3df338a9).
- Source: vimkim/cubrid, branch CBRD-28869 (absent on the remote before the push). Target: CUBRID/cubrid, base develop.
- Title: [CBRD-28869] Run CI for the _enhance_csql03 TC-only fix. Assignee: vimkim.
- Body: cbrd-28869/pr-body.md. Docs branch CBRD-28869-pr, integration branch main.
- TC commits: cubrid-testcases-private-ex branch CBRD-28869, 351d091fe and 179ea2b8a.
- Approved by the user on 2026-12-22/23 (answer "승인"): push the empty-commit branch to vk, create the Draft PR,
  push the two TC commits to tc/pr-<N>, run "/run shell" once, report, then stop.
- Not approved: closing the Draft PR, opening the TC-only PR, JIRA transition.

## Results

- 2026-12-23: pushed vimkim/cubrid CBRD-28869 at 77222c0ab5 and created https://github.com/CUBRID/cubrid/pull/9422 (draft, body verified).
- TC commits pushed without force to cubrid-testcases-private-ex tc/pr-9422 at 0c6a8eacc (https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6075).
- "/run shell" once: https://github.com/CUBRID/cubrid/actions/runs/51097118923
- 2026-12-23 CI result: `_enhance_csql03` passed. The suite failed on cbrd_27594 and cbrd_29127, which also fail on develop 8b3df338a9 (run 51095204274).

## Proposed next operations (not approved yet)

1. Close CUBRID/cubrid#9422 without merging. The bot closes TC PR #6075 and deletes tc/pr-9422; never do that by hand.
2. Push cubrid-testcases-private-ex branch CBRD-28869 (179ea2b8a) to vimkim's fork and create a PR to develop.
   Title: [CBRD-28869] Stabilize testcase for _enhance_csql03. Assignee: vimkim. Body: cbrd-28869/tc-pr-body.md.
3. Post cbrd-28869/jira-comment.md on CBRD-28869 with the TC PR link filled in.
