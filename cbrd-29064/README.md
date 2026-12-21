# CBRD-29064

Keep the histogram of a column whose `ALTER TABLE ... MODIFY/CHANGE COLUMN` leaves its name, domain and values unchanged.

Related PRs: [CUBRID/cubrid#9316](https://github.com/CUBRID/cubrid/pull/9316) (engine), [CUBRID/cubrid-testcases#5182](https://github.com/CUBRID/cubrid-testcases/pull/5182) (TC).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine Draft PR | 2026-12-17 | 2026-12-17 | Prepare PR description |
| [pr-context.md](pr-context.md) | Source identity, operations, static evidence and publication record | 2026-12-17 | 2026-12-17 | Audit and resume PR publication |
| [code-review-pr9316.md](code-review-pr9316.md) | Code review of PR #9316 at `d0af3700dd` and its TC PR #5182: verdict, findings, probes | 2026-12-17 | 2026-12-17 | Review the engine and TC PRs |
| [code-review-pr9316-coverage.md](code-review-pr9316-coverage.md) | Per-path coverage table of the PR #9316 review | 2026-12-17 | 2026-12-17 | Back the review's coverage claims |
| [code-review-pr9316-69c3d16b7d.md](code-review-pr9316-69c3d16b7d.md) | Code review of PR #9316 at `69c3d16b7d` (develop merge): F1 and TC-1 replayed, HA delta of CBRD-27508 checked | 2026-12-21 | 2026-12-21 | Review the moved PR head |
| [code-review-pr9316-69c3d16b7d-coverage.md](code-review-pr9316-69c3d16b7d-coverage.md) | Per-path coverage table of the review at `69c3d16b7d` | 2026-12-21 | 2026-12-21 | Back that review's coverage claims |
| [code-review-pr9316-eb36534dfa.md](code-review-pr9316-eb36534dfa.md) | Code review of PR #9316 at `eb36534dfa` and TC PR #5182 at `0cec188990`: F1, TC-1, and m1 verified fixed | 2026-12-21 | 2026-12-21 | Review the incremental fix delta |
| [code-review-pr9316-eb36534dfa-coverage.md](code-review-pr9316-eb36534dfa-coverage.md) | Per-path coverage table of the review at `eb36534dfa` | 2026-12-21 | 2026-12-21 | Back that review's coverage claims |
| [code-review-pr9316-5e02337217.md](code-review-pr9316-5e02337217.md) | Option-A minor-verification review of PR #9316 at `5e02337217`: m2 verified fixed, zero findings remain | 2026-12-21 | 2026-12-21 | Verify minor cleanup commit |
| [code-review-pr9316-5e02337217-coverage.md](code-review-pr9316-5e02337217-coverage.md) | Per-path coverage table of the review at `5e02337217` | 2026-12-21 | 2026-12-21 | Back that review's coverage claims |
| [ci-analysis.md](ci-analysis.md) | gha-ci 분석, PR #9316 head `69c3d16b7d`, run 50010844967 (warning: test_sql 수집 실패, 기준선 없음) | 2026-12-17 | 2026-12-17 | cubrid-ci-watch 요청 284 CI 실패 분석 |
| [ci-analysis-5e02337217.md](ci-analysis-5e02337217.md) | gha-ci 분석, PR #9316 head `5e02337217`, run 50816355214 (warning: test_sql 수집 실패; 실패 7건 모두 PR 무관 추정, 4건은 CBRD-28051 TC PR 미병합) | 2026-12-21 | 2026-12-21 | cubrid-ci-watch 요청 306 CI 실패 분석 |
