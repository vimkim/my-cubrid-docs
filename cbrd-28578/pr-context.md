# PR context: CBRD-28578

| Field | Value |
| --- | --- |
| Ticket | [CBRD-28578](https://jira.cubrid.org/browse/CBRD-28578) (Sub-task of CBRD-26978, Affects guava) |
| Source commit | `100f0d65cf28330d4c13790990d7a21136e1adad` |
| Source repository / branch | `vimkim/cubrid` (remote `vk`) / `CBRD-28578` |
| Base | `CUBRID/cubrid` `develop` (branch point `09a34bf50c`) |
| Remote head observed | none before the push. Pushed 2026-12-03: `vk/CBRD-28578` = `100f0d65cf28330d4c13790990d7a21136e1adad` (authorized source push, verified with `git ls-remote`) |
| Target repository | `CUBRID/cubrid` |
| Operation | `create` (no open or closed PR with head `CBRD-28578` found) |
| Proposed title | `[CBRD-28578] Drop stale OOS bestspace hints of a destroyed file` |
| Body | `cbrd-28578/pr-body.md` |
| Docs task branch / integration | `pr/cbrd-28578-body` → `main` (Tier 1) |

## Authorization (from the conversation)

- 2026-12-03, user: "제안한 순서대로 release -Werror 빌드 확인 후 CBRD-28578 브랜치를 vk remote에 push하고, cubrid-pr-create로 draft PR 본문까지 작성해 주세요. 실제 PR 생성과 /run은 본문 확인 후 진행합니다."
- Authorized now: the release `-Werror` build check, and the source push of `CBRD-28578` to `vk`.
- Not yet authorized: creating the draft PR and `/run`. Both wait for the user's review of `pr-body.md`.

## Proposed publication operations (after review)

1. Create a **draft** PR in `CUBRID/cubrid`: head `vimkim:CBRD-28578`, base `develop`, the title above, the body from `pr-body.md`, assignee `vimkim`. No reviewer requests.
2. After creation, hand off to the CI trigger workflow for `/run` (separately confirmed).

## Evidence (local, not uploaded)

- Root cause and reproduction: CBRD-28578 JIRA comment 4780098, and `my-cubrid-jira/issues/CBRD-28578-oos-insert-new-page-assert.comment-root-cause.md`.
- Fix checks: `~/cubrid-repro/CBRD-28578-fix/` (`summary.md`, `design.md`, `test-before-fix.log`, `test-after-fix.log`, `ctest-oos.log`, `ctest-oos-vacuum-temp-patch.log`, `repro-e2-after.log`, `repro-e7-after.log`, `sql-run-all.txt`, `release-build/`).

## Release -Werror check

`cmake --preset release` with GCC 11.5 on the dev host. The changed files compile with no diagnostic. 29 unrelated targets fail on four warning classes: `maybe-uninitialized`, `stringop-truncation`, `format-overflow` and `format-truncation`. The personal release preset turns these into non-errors on this host. pl_engine gradle fails on the host JDK version. The commit adds no -Werror failure. Evidence: `~/cubrid-repro/CBRD-28578-fix/release-build/verdict.md`.

## Static check (cubrid-static-check 09a34bf50c..100f0d65cf)

| Check | New |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (bugprone-*) | 0 |
| Duplicated code (PMD CPD, against all of src) | 0 |
| Function complexity | `file_destroy` CCN 34 → 36, below the flag threshold |

Disposition: no defects to report.

## Notes for the reviewer of this draft

- The reproduction forces the DROP→commit window by session order. That the CI failure's stale hint came from the preceding case `cbrd_26659_oos_dml_forms` is inferred, because the CI database is gone. The fix does not depend on which path added the hint.
- The ownership check before fixing a hinted page (defense in depth) is out of scope.
- Two OOS unit-test files do not compile on develop. PR #8895 fixes that; this PR does not touch them.

## Publication record

- 2026-12-03, user: "사용자 승인 완료: …/cbrd-28578/pr-body.md와 제목 '[CBRD-28578] Drop stale OOS bestspace hints of a destroyed file'로 CUBRID/cubrid에 draft PR(head vimkim:CBRD-28578, base develop, assignee vimkim, 리뷰어 미지정)을 생성하고 cubrid-ci-trigger로 /run all을 트리거해 주세요(cubrid-ci-watch 등록 후 세션 반환)."
- Prechecks: body SHA-256 `0e929dda80de0ffa88b03e328eeafcf7c327dbdd6acdbdee1c32181476a39d69` (unchanged since review), material checker passed, local HEAD and `vk/CBRD-28578` = `100f0d65cf`, no existing PR for the head.
- Created draft PR [CUBRID/cubrid#8903](https://github.com/CUBRID/cubrid/pull/8903): draft, base `develop`, head `CBRD-28578` @ `100f0d65cf`, assignee `vimkim`, no reviewers. Uploaded body is byte-identical to `pr-body.md` (same SHA-256).
- TC Branch Sync created `tc/pr-8903` (cubrid-testcases#4662 @ `e8076eef`, cubrid-testcases-private-ex#5374 @ `51d6ce22`). Baseline check PASS; TC rules check PASS (0 files). No TC changes are needed; keep both TC PRs open until the final merge handoff.
- `/run all` posted 2026-12-03T04:20:15Z ([comment](https://github.com/CUBRID/cubrid/pull/8903#issuecomment-7367529101)). Picked up as gha-ci run [47034509086](https://github.com/CUBRID/cubrid/actions/runs/47034509086) attempt 1; all six gha-ci contexts pending.
- Monitoring: cubrid-ci-watch request #190 (shell, sql, medium, sql_by_cci), shared poller and notifier active.
