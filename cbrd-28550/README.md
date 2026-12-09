# CBRD-28550

[OOS] A client fetch of an OOS record larger than the copy area read its chunks twice.
JIRA: https://jira.cubrid.org/browse/CBRD-28550

Related PRs: [CUBRID/cubrid#8889](https://github.com/CUBRID/cubrid/pull/8889) (draft, from `vimkim:CBRD-28550`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [measurement.md](measurement.md) | Change summary, unit/regression results, before/after chunk-read and page-fetch measurement | 2026-12-01 | 2026-12-01 | Record the evidence for the fix |
| [pr-body.md](pr-body.md) | PR description to upload | 2026-12-01 | 2026-12-01 | Draft the engine PR body for review |
| [pr-context.md](pr-context.md) | PR draft metadata, proposed operations, publication record, static-check result | 2026-12-01 | 2026-12-02 | Resume and publish the PR draft |
| [pr-8889-review.md](pr-8889-review.md) | Self-review of PR #8889 at head `475cec71b2`: verdict, safety facts, minor findings, checks run | 2026-12-02 | 2026-12-02 | Record the cubrid-pr-flow self-review gate result |
| [pr-8889-review-coverage.md](pr-8889-review-coverage.md) | Per-path and per-invariant coverage of the PR #8889 review | 2026-12-02 | 2026-12-02 | Show what the self-review checked |
| [pr-8889-delta-review.md](pr-8889-delta-review.md) | Delta review of PR #8889 from `475cec71b2` to `d8ddca3888` (fetch-area sizing helper, two tests): verdict, safety facts, minor items | 2026-12-02 | 2026-12-02 | Verify the Option-A minor cleanup round |
| [ci-analysis.md](ci-analysis.md) | gha-ci run 46879264308 on `d8ddca3888`: 104 shell/sql/sql_by_cci failures grouped by cause (develop lag, cascade, flaky/runner), merge-base comparison, rerun decision | 2026-12-03 | 2026-12-03 | Decide between `/run rerun` and a rebase before the next CI run |
| [ci-analysis-5ce783e7e6.md](ci-analysis-5ce783e7e6.md) | gha-ci run 46935939492 on rebased head `5ce783e7e6`: 4 shell failures (cbrd_26860 PL callback assert analyzed), Draft -> Open readiness; 2026-12-08 update with exact merge-base comparison, verified earlier cbrd_26860 symptoms, and the force-merge decision; 2026-12-09 `/run rerun` 48235412276 passed cbrd_26860 and force-merge plan is ready | 2026-12-04 | 2026-12-09 | Attribute the remaining shell failures and record the open-gate state |
| [pr-8889-rebase-review.md](pr-8889-rebase-review.md) | Self-review attempt 2 of PR #8889 at head `5ce783e7e6` after its rebase onto develop `09a34bf50c`: verdict, develop-delta interaction, checks run, a pre-existing develop unit-test compile break | 2026-12-03 | 2026-12-03 | Record the cubrid-pr-flow self-review gate result for the rebased head |
| [pr-8889-rebase-review-coverage.md](pr-8889-rebase-review-coverage.md) | Per-path coverage and the shared reviewer question of the rebase review | 2026-12-03 | 2026-12-03 | Show what the rebase review checked |

Supporting scripts for `measurement.md` are in [bench/](bench/).
