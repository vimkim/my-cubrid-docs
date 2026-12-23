# CBRD-29081 PR context

- Ticket: CBRD-29081. Operation: create (draft, CI only, never merged).
- SOURCE_COMMIT: 1ff78ac8da70e78697426aa30027e71cd27307d9 (one empty commit on develop 5d86d4e3a3).
- Source: vimkim/cubrid, branch CBRD-29081 (absent on the remote before the push). Target: CUBRID/cubrid, base develop.
- Title: [CBRD-29081] Run CI for the server-side loaddb TC-only fix. Assignee: vimkim.
- Body: CBRD-29081/pr-body.md. TC PR body: CBRD-29081/tc-pr-body.md.
- TC commit: cubrid-testcases-private-ex local branch CBRD-29081, 746d1dde531614ce4f274d98dd613abcc31f29ac.
- Approval: the task request of 2026-12-23 approves the source push, the Draft PR, the push to tc/pr-<N>, the
  reviewer hornetmj on the changed TC PR, and the CI run. It does not approve closing the carrier PR.

## Results

- 2026-12-23: pushed vimkim/cubrid CBRD-29081 at 1ff78ac8da and created https://github.com/CUBRID/cubrid/pull/9458 (draft, body verified).
- TC commit pushed without force to cubrid-testcases-private-ex tc/pr-9458 at fd98e94d5
  (https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6122), title and body updated, reviewer hornetmj requested.
  Its body is tc-pr-body.md plus a carrier note and the squash-message block.
- "/run shell" once: https://github.com/CUBRID/cubrid/actions/runs/51295597580
- 2026-12-23 CI result: with_dml_1 (20.3 s), with_dml_2 (19.5 s) and with_ddl_2 (28.7 s) passed. The suite failed only on
  cbrd_25817 ("Timeout waiting for marker 'Result'"), the symptom of CBRD-29187, seen on other PRs since 2026-12-18.

## TC-only PR

- Approval: the user's message of 2026-12-23 asks to move the three scripts to a separate testcase-only Draft PR. Keep
  CUBRID/cubrid#9458 open, do not merge or close tc/pr-9458 by hand, and do not rerun CI. Request hornetmj only when the
  PR becomes ready.
- Result: another session had already pushed the branch and created
  https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6130 at 2026-12-23T11:02:04Z, ready for review and with
  hornetmj requested. This session created no second PR and left that state unchanged.
- Planned operation: create (draft). Source: vimkim/cubrid-testcases-private-ex, branch CBRD-29081 (absent on the remote before
  the push). Target: CUBRID/cubrid-testcases-private-ex, base develop. Assignee: vimkim.
- SOURCE_COMMIT: 746d1dde531614ce4f274d98dd613abcc31f29ac. Its tree is identical to fd98e94d5b on tc/pr-9458, which CI ran.
  The commit SHA is different, so the two PRs do not share a merge-guard status.
- Title: [CBRD-29081] Stabilize testcases for with_dml_1, with_dml_2 and with_ddl_2
- Body: CBRD-29081/tc-pr-body.md

## Second approval and results

Approved by the user on 2026-12-23: open the TC-only PR from the fork, request hornetmj, then close the carrier PR.
Not approved: merging the TC-only PR; ask after the review approval.

1. Pushed 746d1dde5 to vimkim/cubrid-testcases-private-ex CBRD-29081 and created
   https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6130 (body verified, diff identical to #6122),
   reviewer hornetmj requested.
2. Closed CUBRID/cubrid#9458 without merging. The bot closed TC PRs private-ex#6122 and cubrid-testcases#5362 and
   deleted tc/pr-9458 in private-ex.

## Merge and closing

- 2026-12-23: hornetmj approved #6130 at 746d1dde5. With the user's approval it was squash-merged as 5afeb33632.
- JIRA: posted jira-comment.md as comment 4782394 and moved CBRD-29081 to Resolved (Fixed), Fix Version/s guava.
