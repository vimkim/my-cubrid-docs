# CBRD-28036

[OOS] A grower waiting for an OOS file's growth lock checks the transaction's interrupt, so query cancel and
server shutdown end the wait. Related PR: [CUBRID/cubrid#8958](https://github.com/CUBRID/cubrid/pull/8958).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | PR description to upload | 2026-12-04 | 2026-12-04 | Draft PR body for the fix |
| [pr-context.md](pr-context.md) | Source revision, operations, design decision, verification evidence, Option A cleanup of review minors and the Greptile thread (rounds 1-2, head `d4d22c8ead`) | 2026-12-04 | 2026-12-05 | Keep resume data and evidence outside the PR body |
| [code-review.md](code-review.md) | Code review of PR #8958 at head `9e26fa7f27` (verdict: no confirmed findings), TC PR rulebook check | 2026-12-04 | 2026-12-04 | cubrid-code-review report for the PR |
| [code-review-coverage.md](code-review-coverage.md) | Coverage table for the PR #8958 review; reviewer reports in `code-review-reviewers/`, evidence in `code-review-evidence/` | 2026-12-04 | 2026-12-04 | Substantiates the review report |
| [code-review-r2.md](code-review-r2.md) | Round 2 code review of PR #8958 at head `7471135ac9` (incremental from `9e26fa7f27`; verdict: no confirmed findings; CF-1, CF-2 fixed), TC PR rulebook check | 2026-12-05 | 2026-12-05 | cubrid-code-review report for the PR's new head |
| [code-review-r2-coverage.md](code-review-r2-coverage.md) | Coverage table for the round 2 review; reviewer report in `code-review-r2-reviewers/`, evidence in `code-review-r2-evidence/` | 2026-12-05 | 2026-12-05 | Substantiates the round 2 report |
| [code-review-r3.md](code-review-r3.md) | Round 3 (minor-fix check) code review of PR #8958 at head `d4d22c8ead` (incremental from `7471135ac9`; verdict: no confirmed findings; R2-1, R2-3 fixed), with coverage, TC PR rulebook check; evidence in `code-review-r3-evidence/` | 2026-12-05 | 2026-12-05 | cubrid-code-review report for the PR's new head |
| [code-review-r4.md](code-review-r4.md) | Round 4 code review of PR #8958 at head `07b141210b` (rebase onto develop `7c02f03bcb`; patch identical to round 3; verdict: no confirmed findings), TC PR rulebook check; evidence in `code-review-r4-evidence/` | 2026-12-05 | 2026-12-05 | cubrid-code-review report for the rebased head |
| [ci-analysis.md](ci-analysis.md) | CI analysis (warning report) of PR #8958 at head `9e26fa7f27`, run 47331733525 (watch #197): `cbrd_28239.sql` answer drift and `cbrd_28270.sh` S1 flaky step, both unlikely PR-related; `test_sql` unvalidated, baseline unavailable | 2026-12-05 | 2026-12-05 | cubrid-ci-analyze report for the failed gha-ci run |
| [ci-analysis-07b141210b.md](ci-analysis-07b141210b.md) | CI analysis (warning report) of PR #8958 at head `07b141210b`, run 47478533501 (watch #205): `cbrd_28239.sql` answer drift (also on develop), `bug_bts_14565.sh` csql core in `sensitivity_label_drop_of_dropped_class`, `cbrd_27099.sh` known flaky (CBRD-28593), all unlikely PR-related; `test_sql` unvalidated, baseline unavailable | 2026-12-05 | 2026-12-05 | cubrid-ci-analyze report for the failed gha-ci run on the rebased head |
