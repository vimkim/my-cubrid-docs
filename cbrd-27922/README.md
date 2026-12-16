# CBRD-27922

[CBRD-27922](http://jira.cubrid.org/browse/CBRD-27922): CDC reported a change that a trigger action makes only in the client workspace (for example `UPDATE OBJECT obj SET y = 999`) as a user change (dml_type 1) instead of a trigger change (dml_type 3–5). Related PRs: engine [CUBRID/cubrid#8977](https://github.com/CUBRID/cubrid/pull/8977), TC [CUBRID/cubrid-testcases-private-ex#5484](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5484).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8977-8e01062/report.md](code-review-pr8977-8e01062/report.md) | Review of the develop merges: engine #8977 at 8e0106226a and TC #5484 at b6ff6f389b; no confirmed findings | 2026-12-16 | 2026-12-16 | Re-review after the merge conflict was resolved |
| [code-review-pr8977-8e01062/coverage.md](code-review-pr8977-8e01062/coverage.md) | Coverage table of the develop-merge review | 2026-12-16 | 2026-12-16 | Review coverage record |
| [code-review-pr8977-8e01062/manifest.md](code-review-pr8977-8e01062/manifest.md) | Pinned SHAs and review setup of the develop-merge review | 2026-12-16 | 2026-12-16 | Review identity record |
| [code-review-pr8977-6f35395/report.md](code-review-pr8977-6f35395/report.md) | Delta review of engine #8977 at 6f35395b29 and TC #5484 at 43753c706e: no confirmed findings; merge conflict with develop noted | 2026-12-16 | 2026-12-16 | Re-review after the author's changes |
| [code-review-pr8977-6f35395/coverage.md](code-review-pr8977-6f35395/coverage.md) | Coverage table of the delta review | 2026-12-16 | 2026-12-16 | Review coverage record |
| [code-review-pr8977-6f35395/manifest.md](code-review-pr8977-6f35395/manifest.md) | Pinned SHAs and review setup of the delta review | 2026-12-16 | 2026-12-16 | Review identity record |
| [code-review-pr8977-748a332/report.md](code-review-pr8977-748a332/report.md) | Code review of engine #8977 at 748a332fd2 and TC #5484 at 13641eaef5: no confirmed findings in either PR, P3/nit notes only | 2026-12-12 | 2026-12-12 | Requested review (Batch 6 Unit 17) |
| [code-review-pr8977-748a332/coverage.md](code-review-pr8977-748a332/coverage.md) | Coverage table per path and invariant, with the shared-challenge result | 2026-12-12 | 2026-12-12 | Review coverage record |
| [code-review-pr8977-748a332/manifest.md](code-review-pr8977-748a332/manifest.md) | Pinned SHAs, budget, agents | 2026-12-12 | 2026-12-12 | Review identity record |
| [code-review-pr8977-748a332/reviewers/client.md](code-review-pr8977-748a332/reviewers/client.md) | Client workspace / trigger-context reviewer report (opus) | 2026-12-12 | 2026-12-12 | Reviewer evidence |
| [code-review-pr8977-748a332/reviewers/server.md](code-review-pr8977-748a332/reviewers/server.md) | Server CDC / flashback / recovery / HA reviewer report (sonnet) | 2026-12-12 | 2026-12-12 | Reviewer evidence |
| [code-review-pr8977-748a332/reviewers/tc.md](code-review-pr8977-748a332/reviewers/tc.md) | TC PR #5484 reviewer report (sonnet) | 2026-12-12 | 2026-12-12 | Reviewer evidence |
| [code-review-pr8977-748a332/evidence/](code-review-pr8977-748a332/evidence/) | CI status, TC health classification, TC history at the exact heads, static-check skip reason | 2026-12-12 | 2026-12-12 | Evidence cited by the report |
