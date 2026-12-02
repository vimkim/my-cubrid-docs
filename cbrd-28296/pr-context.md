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

- 2026-12-02 13:23Z: pushed vimkim/cubrid `CBRD-28296` = 8fbb3ce3c57b952809de61fbd04defa76b0fe7d1; created draft PR https://github.com/CUBRID/cubrid/pull/8896 (assignee vimkim). Body matches `pr-body.md` (GitHub strips trailing newline).
- TC Branch Sync run 46890989710 success: private-ex#5364 and cubrid-testcases#4650 (draft) on `tc/pr-8896`.
- Private `tc/pr-8896` = b6569e169bb6f86ff8822cc82d4c5c7aabb5e3fd (#5083 commits cherry-picked onto init commit a0ac9e181a; `.sh` identical to #5083 head; answer kept at develop incl. #5241 Count change).
- `cubrid-pr-tc-base-check --pr 8896`: PASS (public TC-only=1 init only, 0 files; private TC-only=3).
- private-ex#5364: title/body from `tc-pr-body.md`, ready for review, reviewer hornetmj requested.
- private-ex#5083: closed 13:26:52Z with migration comment; head branch kept.
- `/run all` posted 13:27:13Z (https://github.com/CUBRID/cubrid/pull/8896#issuecomment-7346903826); gha-ci run 46891636351 attempt 1; cubrid-ci-watch request 179.
- Lifecycle: merge #5364 first (approval gate), then close #8896 without merging. Never close #8896 earlier.
