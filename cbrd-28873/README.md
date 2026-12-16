# CBRD-28873

Stand-alone processes did not synchronize the data volumes after each DWB block, so a power failure could lose committed changes. Related issue: [CBRD-29072](https://jira.cubrid.org/browse/CBRD-29072) (sync failures are ignored with the DWB on).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine PR | 2026-12-16 | 2026-12-16 | Publish the fix |
| [tc-pr-body.md](tc-pr-body.md) | Body of the testcase PR | 2026-12-16 | 2026-12-16 | Publish the shell TC |
| [pr-context.md](pr-context.md) | Source revisions, operations, and evidence of both PRs | 2026-12-16 | 2026-12-16 | Resume and check the publication |
| [code-review.md](code-review.md) | Review of #9287 at `548d0700b7` and of its shell TC #5897: no open finding; 3 TC items of the first pass are fixed | 2026-12-16 | 2026-12-16 | Self-review gate before the PR leaves draft |
| [code-review-coverage.md](code-review-coverage.md) | Paths, roles, and checks behind the review | 2026-12-16 | 2026-12-16 | Show what the review covered |
| [ci-analysis.md](ci-analysis.md) | Warning report for #9287 gha-ci run 49782146853 at `548d0700b7`: the collector could not validate it; fallback evidence shows 58 failures that other PRs also have | 2026-12-16 | 2026-12-16 | Decide the next CI action |
