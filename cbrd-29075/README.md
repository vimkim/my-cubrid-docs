# CBRD-29075

A `max_request_concurrency` or `max_request_worker` below the core count stopped the server from starting. Engine PR: [CUBRID/cubrid#9314](https://github.com/CUBRID/cubrid/pull/9314). Related issue: [CBRD-28918](https://jira.cubrid.org/browse/CBRD-28918) (`max_connection_worker` above the core count).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine PR | 2026-12-17 | 2026-12-17 | Publish the fix |
| [tc-pr-body.md](tc-pr-body.md) | Body of the testcase PR | 2026-12-17 | 2026-12-17 | Publish the shell TC |
| [pr-context.md](pr-context.md) | Source revisions, proposed operations, evidence, execution record, and review revisions of both PRs | 2026-12-17 | 2026-12-17 | Resume and check the publication |
| [code-review.md](code-review.md) | Code review of PR #9314 at head `6ea522cb1a` and its TC PRs (round 1, TC head `b7698c67e5`): verdict, findings, safety facts, checks | 2026-12-17 | 2026-12-17 | Self-review gate of cubrid-pr-flow |
| [code-review-coverage.md](code-review-coverage.md) | Per-path coverage table and the shared question of that review | 2026-12-17 | 2026-12-17 | Substantiate the review's coverage |
| [code-review-round2.md](code-review-round2.md) | Round 2 of that review: TC delta `5721d8806a` that fixes TC-1, and the verdict for the current snapshot | 2026-12-17 | 2026-12-17 | cubrid-pr-flow re-review after the TC fix |
| [code-review-round3.md](code-review-round3.md) | Round 3 of that review: minor-cleanup verification at engine head `fdad85247a` and TC head `b639672c3a` | 2026-12-17 | 2026-12-17 | cubrid-pr-flow minor-verification round |
| [ci-analysis.md](ci-analysis.md) | gha-ci analysis of PR #9314 at head `fdad85247a` (run 50012365955, cubrid-ci-watch request 285): bounded warning report, failure inventory, rerun decision | 2026-12-17 | 2026-12-17 | cubrid-pr-flow CI failure analysis |
