# CBRD-28268 PR context

- Ticket: CBRD-28268 (parent CBRD-26978), work-tracker #1138
- SOURCE_COMMIT: fbfea07d6c00227fa1d9d78ddbf675567862e697
- Source: github.com/vimkim/cubrid, branch `CBRD-28268` (remote `vk`); remote head before publication: branch absent
- Base: `develop` (worktree based on origin/develop 26c69b7c69, contains PR #8632)
- Target: CUBRID/cubrid, operation `create`, draft, assignee `vimkim`
- Proposed title: `[CBRD-28268] Check OOS threshold before createdb -r removes the old DB`
- Docs: task branch `cbrd-28268-pr-body` → `main`; body `cbrd-28268/pr-body.md`, context `cbrd-28268/pr-context.md`
- Operations: push `CBRD-28268` to vimkim/cubrid; `gh pr create --draft --base develop --head vimkim:CBRD-28268 --assignee vimkim`; then `cubrid-pr-flow start --pr <N> --ticket CBRD-28268 --json`.

## Authorization

Herdr Commander kickoff for Space w2V7, 2026-11-30: "사용자가 이 일괄 작업에서 draft PR 생성을 이미 승인했으므로 추가 확인 없이 생성한다" (batch approval of OOS TODO 1 sub-issues by vimkim, 2026-11-30). Plan approval was also given in the kickoff.

## Static evidence

`cubrid-static-check origin/develop HEAD`: cppcheck 0, clang-tidy (bugprone) 0, duplicated code (CPD 100+ tokens) 0. Lizard: `xboot_initialize_server` CCN 88 → 89 (+1, one early check); no flagged functions. Disposition: no defects.

## Reviewer decisions (defaults taken)

- F4 (allowed range in the error message): not included; would need a new error code. Keep `ER_PRM_BAD_VALUE`.
- Plain `createdb` (no -r) now also fails before creating volumes with the same error code.

## Execution record
- 2026-11-30: pushed `CBRD-28268` to vimkim/cubrid at fbfea07d6c (branch was absent before).
- 2026-11-30: created draft PR https://github.com/CUBRID/cubrid/pull/8849 (base develop, assignee vimkim). Uploaded body sha256 af7ac930ebee39a2…; GitHub body matches the file (only jq's trailing newline differs).
- 2026-11-30: `cubrid-pr-flow start --pr 8849 --ticket CBRD-28268 --json` → started; review in Herdr w2V8, `/run all` receipt issuecomment-7278951044, watch request 153.
