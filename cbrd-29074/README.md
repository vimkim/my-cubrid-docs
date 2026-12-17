# CBRD-29074

[OOS] OOS stub 위치 검사의 정수 overflow로 손상된 레코드가 레코드 밖 주소를 통과시키는 문제.

- JIRA: https://jira.cubrid.org/browse/CBRD-29074
- Engine PR: [CUBRID/cubrid#9311](https://github.com/CUBRID/cubrid/pull/9311) (Draft)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Engine PR body (Purpose / Implementation / Remarks) | 2026-12-17 | 2026-12-17 | Draft PR description for review and upload |
| [pr-context.md](pr-context.md) | PR draft context: source commit, target, operations, verification | 2026-12-17 | 2026-12-17 | Resume and audit the PR publication |
| [code-review.md](code-review.md) | Code review of PR #9311 at head `a925963344` (= `1107f595d3`): verdict, safety facts, checks, P3 notes, TC PR check | 2026-12-17 | 2026-12-17 | cubrid-code-review report for the PR (attempt 1) |
| [code-review-coverage.md](code-review-coverage.md) | Per-path coverage, shared challenge answers, not-applicable roles for the PR #9311 review | 2026-12-17 | 2026-12-17 | Coverage table companion to code-review.md |
| [code-review-0e785523b7.md](code-review-0e785523b7.md) | Code review of PR #9311 at head `0e785523b7` (delta from `1107f595d3`): verdict, prior P3 status, safety facts, checks incl. mutant ctest, TC PR check | 2026-12-17 | 2026-12-17 | cubrid-code-review report for the follow-up round (attempt 3) |
| [ci-analysis.md](ci-analysis.md) | CI analysis of PR #9311 at head `1107f595d3`, run 50005029645 (warning mode: test_sql collection_failed; shell 2 + sql_by_cci 57 failures, all matching known pre-existing issues) | 2026-12-17 | 2026-12-17 | cubrid-ci-analyze report for cubrid-ci-watch request 280 |
| [ci-analysis-0e785523b7.md](ci-analysis-0e785523b7.md) | CI analysis of PR #9311 at head `0e785523b7`, run 50045009377 (warning mode: test_sql collection_failed; shell 1 + sql_by_cci 57 failures, all matching known pre-existing issues; no auto rerun) | 2026-12-17 | 2026-12-17 | cubrid-ci-analyze report for cubrid-ci-watch request 289 |
