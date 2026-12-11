# CBRD-28600

After a table used as a column domain was dropped, `cubrid compactdb -S` aborted on debug and optdebug builds at the `catalog_class.c:3371` assert (rc 254). compactdb pass 1 rewrites system catalog instance rows through the generic object writer, which uses 1-byte variable offsets for small rows. The server catalog reader asserted 4- or 2-byte offsets only, although its body decodes any size. The fix removes the assert.

- Engine PR: [CUBRID/cubrid#8974](https://github.com/CUBRID/cubrid/pull/8974) (author hornetmj)
- TC PR: [CUBRID/cubrid-testcases-private-ex#5481](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5481) (`tc/pr-8974`); cubrid-testcases#4752 carries no change
- Related: CBRD-24505 (`1787a1139`, 2-byte offsets accepted)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8974-8a56c87/report.md](code-review-pr8974-8a56c87/report.md) | Code review of engine #8974 at 8a56c8717501 and TC #5481 at d162bbda8693: both no-confirmed-findings, safety facts, P3 notes | 2026-12-11 | 2026-12-11 | Requested review (Batch 4 Unit 12) |
| [code-review-pr8974-8a56c87/coverage.md](code-review-pr8974-8a56c87/coverage.md) | Coverage table per path and invariant | 2026-12-11 | 2026-12-11 | Review coverage record |
| [code-review-pr8974-8a56c87/manifest.md](code-review-pr8974-8a56c87/manifest.md) | Pinned SHAs, budget, agents | 2026-12-11 | 2026-12-11 | Review identity record |
| [code-review-pr8974-8a56c87/reviewers/engine-core.md](code-review-pr8974-8a56c87/reviewers/engine-core.md) | Engine Systems/Storage/Recovery reviewer report (opus) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8974-8a56c87/reviewers/engine-boundary.md](code-review-pr8974-8a56c87/reviewers/engine-boundary.md) | Engine Concurrency/HA/consumer reviewer report (sonnet) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8974-8a56c87/reviewers/tc.md](code-review-pr8974-8a56c87/reviewers/tc.md) | TC reviewer report (sonnet) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
