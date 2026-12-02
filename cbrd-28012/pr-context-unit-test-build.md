# CBRD-28012 follow-up PR context: unit test build fix

- Ticket: CBRD-28012 (follow-up to PR #8841; no new JIRA issue)
- SOURCE_COMMIT: 59128a630c51e095cbcdfc2c92d6227592c34fde
- Source: vimkim/cubrid branch `CBRD-28012-unit-test-build` (not pushed yet; remote branch absent)
- Base: CUBRID/cubrid `develop` (base commit 9a1f70b2ab)
- Target: CUBRID/cubrid, operation `create`, no existing PR
- Proposed title: `[CBRD-28012] Pass the bestspace argument in the OOS vacuum unit tests`
- Proposed operations: push `CBRD-28012-unit-test-build` to vimkim/cubrid; create a draft PR (head `vimkim:CBRD-28012-unit-test-build`, base `develop`, assignee `vimkim`). Then hand off to cubrid-pr-flow; no reviewer request or ready-for-review in publication.
- Authorization so far: Commander relay 2026-12-02, "origin/develop의 test_oos_vacuum_server.cpp NULL 인자 4곳 빌드 깨짐을 고치는 별도 소규모 수정 PR 초안을 준비해 주세요." Covers preparation only; PR creation needs confirmation.
- Docs: task branch `cbrd-28012-unit-test-build` in my-cubrid-docs, integrated into `main` (Tier 1).
- Body: `cbrd-28012/pr-body-unit-test-build.md`; context: this file.

## Cause

#8251 (CBRD-27761, merged 2026-12-02T01:23Z) added `cubstorage::bestspace *` to `heap_alloc_new_pages`. #8841 (CBRD-28012) was last rebased onto develop 26c69b7c69, before #8251, and merged 2026-12-02T10:19Z with five-argument calls in its unit tests. gha-ci does not build unit tests, so develop CI passed.

## Verification (local)

Worktree `CBRD-28012`, preset debug_gcc: build-and-install exit 0; full ctest 82/82 passed. The same change is in CUBRID/cubrid#8493's develop merge d9603f814c (identical lines, so either merge order is conflict-free).

## TC

No TC change.

## Publication results (2026-12-02)

- Confirmed by Commander relay 2026-12-02: "승인합니다. 제안하신 1, 2번을 진행해 주세요" (push, draft PR create, hand off to cubrid-pr-flow; no reviewer request or ready).
- Pushed `CBRD-28012-unit-test-build` to vimkim/cubrid at 59128a630c.
- Draft PR created: https://github.com/CUBRID/cubrid/pull/8895 (draft, base develop, assignee vimkim). Body sha256 at publication 7a679aa95220e08382a99ef0ed0deadaf0d3c1943e0c7a7c56a75921f0cc96c0; live body matches the file.
- cubrid-pr-flow start: self-review attempt 1 (Herdr w2WX), Greptile requested, `/run all` posted (issuecomment-7345507427), cubrid-ci-watch request 174.
