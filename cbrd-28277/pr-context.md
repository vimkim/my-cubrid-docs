# CBRD-28277 PR draft context

- Ticket: CBRD-28277 (parent CBRD-26978, OOS TODO 1)
- SOURCE_COMMIT: cfa352de6d9ab4e7220ff5713c34fd4bbd8202a2
- Source: vimkim/cubrid branch `CBRD-28277` (remote `vk`); remote head before publication: branch absent
- Base: CUBRID/cubrid `develop` (merge base 7bfcaf7c8c)
- Target repository: CUBRID/cubrid
- Operation: create (draft), assignee vimkim
- Proposed title: `[CBRD-28277] Fix small defects from the OOS final review`
- Body: `cbrd-28277/pr-body.md`; no separate explanation
- Docs task branch: `cbrd-28277`, integration branch `main`

## Authorization

Herdr Commander kickoff for this Space (2026-11-30), relaying the user's batch approval:
"사용자가 이 일괄 작업에서 draft PR 생성을 이미 승인했으므로 추가 확인 없이 생성한다." and
"개인 브랜치이므로 `vk` remote에 push한다." CI: "`cubrid-ci-trigger` skill로 CI(run all)를 트리거".
Not authorized: ready-for-review, reviewers, JIRA transitions or comments, merge.

## Proposed operations

1. `git push vk CBRD-28277`
2. `gh pr create --draft -R CUBRID/cubrid --base develop --head vimkim:CBRD-28277 --assignee vimkim`
3. `/run all` through cubrid-ci-trigger

## Scope decisions

- Items 1-5 fixed, one commit each.
- Item 6 excluded: do_alter drops the histogram of every MODIFY/CHANGE/DROP column before the clause runs;
  evidence in my-cubrid-jira `CBRD-28277/evidence/item6-excluded.md`.
- Optional VFID padding item (memsafety N1) excluded: outside checklist 1-6.
- No testcase change required (no SQL-visible behavior change in items 1-5).

## Publication results (2026-11-30)

- Body sha256 at create: 76802f895b6fbca25447cddd9166306079981dfe02c0b3ec31b22fbdd1663624
- Source push: vk/CBRD-28277 = cfa352de6d9ab4e7220ff5713c34fd4bbd8202a2 (verified)
- Draft PR: https://github.com/CUBRID/cubrid/pull/8843 (draft, base develop, assignee vimkim)
- TC PRs (auto-created, no changes): CUBRID/cubrid-testcases#4581, CUBRID/cubrid-testcases-private-ex#5282
- TC baseline check: PASS in both repositories
- CI: `/run all` posted 2026-11-30T10:30:45Z,
  https://github.com/CUBRID/cubrid/pull/8843#issuecomment-7275700286; gha-ci run 46400699353;
  cubrid-ci-watch request 149
