# CBRD-28849

[CBRD-28849](https://jira.cubrid.org/browse/CBRD-28849): make the volume links and `boot_Db_parm` durable in the order restart depends on when a permanent volume is added, removed, or rolled back. Stacked on [CUBRID/cubrid#9287](https://github.com/CUBRID/cubrid/pull/9287) (CBRD-28873).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of [CUBRID/cubrid#9439](https://github.com/CUBRID/cubrid/pull/9439) | 2026-12-23 | 2026-12-23 | cubrid-pr-create draft for review |
| [pr-context.md](pr-context.md) | Source, target, proposed operations, relation to #9287, #8961 and #8544, verification and static-check dispositions | 2026-12-23 | 2026-12-23 | Resume metadata for the PR draft |
| [code-review.md](code-review.md) | Review of #9439 at `f1da81f7c4` and of its shell TC #6103: changes required, 3 blocking items (SC-1, T-1, T-2) | 2026-12-23 | 2026-12-23 | Self-review gate before the PR leaves draft |
| [code-review-coverage.md](code-review-coverage.md) | Paths, roles, and checks behind the review | 2026-12-23 | 2026-12-23 | Show what the review covered |
| [code-review-e1eb2585c9.md](code-review-e1eb2585c9.md) | Review of #9439 at `e1eb2585c9` and of its shell TC #6103: no blocking findings; SC-1, T-1, T-2, and SC-3 are fixed; two P3 items | 2026-12-23 | 2026-12-23 | Check the fixes of the previous review |
| [code-review-e1eb2585c9-coverage.md](code-review-e1eb2585c9-coverage.md) | Paths, roles, and checks behind that review | 2026-12-23 | 2026-12-23 | Show what the review covered |
| [code-review-2fbab52594.md](code-review-2fbab52594.md) | Check of the minor fix of #9439 at `2fbab52594`: no blocking findings; SC-5 is fixed | 2026-12-23 | 2026-12-23 | Check the change since the previous review |
| [ci-analysis.md](ci-analysis.md) | CI analysis (warning report) of #9439 at `f1da81f7c4`, gha-ci run 51272632276: two known flaky shell failures, evidence limits, rerun decision | 2026-12-23 | 2026-12-23 | Record why `test_shell` failed and what to do next |
| [ci-analysis-2fbab52594.md](ci-analysis-2fbab52594.md) | CI analysis of #9439 at `2fbab52594`, gha-ci run 51333278761: five shell failures unlikely to come from the PR, two of them new bug candidates (`bug_bts_6809`, `cbrd_25894`) | 2026-12-23 | 2026-12-23 | Record why `test_shell` failed and why a rerun is not advised |
