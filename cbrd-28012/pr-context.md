# CBRD-28012 PR context

- Ticket: CBRD-28012 (parent CBRD-26978, OOS TODO 1); work-tracker #1133 (parent #1129)
- SOURCE_COMMIT: 959cd7b7aba5d9e292cc3edf640574f6cfe4222a
- Source: vimkim/cubrid branch `CBRD-28012` (pushed 2026-11-30; remote head = SOURCE_COMMIT)
- Base: CUBRID/cubrid `develop` (merge base 7bfcaf7c8c)
- Target: CUBRID/cubrid, operation `create`, no existing PR before creation
- Proposed title: `[CBRD-28012] Resolve the OOS file of a non-MVCC reclaim at commit`
- Operations: create draft PR (head `vimkim:CBRD-28012`, base `develop`, assignee `vimkim`); then `/run all` via cubrid-ci-trigger.
- Authorization: Herdr Commander kickoff for the OOS TODO 1 batch, 2026-11-30: "사용자가 이 일괄 작업에서 draft PR 생성을 이미 승인했으므로 추가 확인 없이 생성한다." Do not mark ready, request reviewers, or touch JIRA.
- Docs: task branch `cbrd-28012` in my-cubrid-docs, integrated into `main` (Tier 1).
- Body: `cbrd-28012/pr-body.md`; context: `cbrd-28012/pr-context.md`.

## Static check (cubrid-static-check 7bfcaf7c8c..959cd7b7ab)

cppcheck 0, clang-tidy 0, CPD 0, lizard flags none. `oos_rv_reclaim_on_postpone` CCN 13 -> 17 (below the +5 flag); disposition: accepted, the added branch is the VFID resolution error handling.

## Verification evidence (local, outside the repo)

my-cubrid-jira `CBRD-28012/evidence/`: build-4.log (EXIT=0), ctest-3.log (73/74, EXIT=8, only test_oos_update_reuse_rollback failed),
ctest-update-reuse-rollback-rerun-{1,2,3}.log (EXIT=0 each).

## TC

No TC change: the change has no SQL-visible behavior.

## Publication results (2026-11-30)

- Draft PR created: https://github.com/CUBRID/cubrid/pull/8841 (draft, assignee vimkim, head 959cd7b7ab). Body sha256 1108b12e67aae77819ec6c07a8c275b65a9d97e74294afb3aa649da5d86dd783.
- TC PRs created by TC Branch Sync: CUBRID/cubrid-testcases#4579, CUBRID/cubrid-testcases-private-ex#5280 (no TC change needed; keep open until the final merge handoff).
- CI: `/run all` https://github.com/CUBRID/cubrid/pull/8841#issuecomment-7275486641 at 2026-11-30T10:21:47Z -> gha-ci run 46399285703 attempt 1; cubrid-ci-watch request #148.
