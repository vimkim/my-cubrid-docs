# CBRD-28296 PR context (CI-carrier draft engine PR)

- Ticket: CBRD-28296 (shell `bug_bts_13242` intermittent lock-dump failure)
- Kind: TC-only changes, CI-carrier draft engine PR (testcase-lifecycle.md)
- SOURCE_COMMIT: 8fbb3ce3c57b952809de61fbd04defa76b0fe7d1 (empty commit on origin/develop fc874e82ad819596628c9503d260dfd7b7b0756a)
- Source: vimkim/cubrid branch `CBRD-28296` (remote branch absent before publication)
- Target: CUBRID/cubrid, base `develop`, operation `create`, draft, assignee `vimkim`
- Proposed title: `[CBRD-28296] Run CI for the bug_bts_13242 TC-only fix`
- Body: `cbrd-28296/pr-body.md`
- Migrated TC PR: CUBRID/cubrid-testcases-private-ex#5083 (head vimkim:CBRD-28296-bug-bts-13242-lock-dump @ 27f951a2daaab595476eba1274bea2cf3dc5132e; commits c1facd35ef, 27f951a2da)

## Authorization

- 2026-12-02 Herdr Commander kickoff (user-approved): "공식 TC-only CI-carrier Draft 엔진 PR 생성 + private-ex#5083 이관 + #5083 close + /run all 실행 승인됨. 단, TC PR 머지 전에는 절대 Draft 엔진 PR을 닫지 말 것. --delete-branch 및 세션 내 cubrid-ci-watch wait 금지."

## Operations

1. Push `CBRD-28296` to vk (vimkim/cubrid).
2. `gh pr create --repo CUBRID/cubrid --draft --base develop --head vimkim:CBRD-28296 --assignee vimkim`.

## Results

(recorded after publication)
