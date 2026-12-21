# CBRD-29089

[OOS] 손상된 OOS stub을 만나면 `heap_recdes_get_oos_refs` 가 오류를 설정하지 않고 -1을 반환하는 문제.

- JIRA: https://jira.cubrid.org/browse/CBRD-29089
- Engine PR: [CUBRID/cubrid#9389](https://github.com/CUBRID/cubrid/pull/9389) (Draft)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Engine PR body (Purpose / Implementation / Remarks) | 2026-12-22 | 2026-12-22 | Draft PR description for upload |
| [pr-context.md](pr-context.md) | PR draft context: source commit, target, operations, verification | 2026-12-22 | 2026-12-22 | Resume and audit the PR publication |
| [code-review-pr9389-1457402e77.md](code-review-pr9389-1457402e77.md) | Code review report for PR #9389 at `1457402e77` (verdict: `no-confirmed-findings`) | 2026-12-22 | 2026-12-22 | Record static analysis, independent OOS ctest replay, and specialist review findings |
| [code-review-pr9389-350792c7a5.md](code-review-pr9389-350792c7a5.md) | Minor-verification code review report for PR #9389 at `350792c7a5` (verdict: `no-confirmed-findings`) | 2026-12-22 | 2026-12-22 | Verify Option-A cleanup (`1457402e77..350792c7a5`) resolved prior minor items with zero regressions |
| [ci-analysis.md](ci-analysis.md) | CI analysis for PR #9389 at `350792c7a5`, run 50913800561 (warning mode: `test_sql` unvalidated, no baseline) | 2026-12-22 | 2026-12-22 | Record the eight validated failures, their likely origins, and why a rerun does not help yet |
