# CBRD-28863

[CBRD-28863](https://jira.cubrid.org/browse/CBRD-28863): vacuum loses a log block when its block data buffer is full.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine Draft PR [#9447](https://github.com/CUBRID/cubrid/pull/9447) | 2026-12-23 | 2026-12-23 | Text to upload to GitHub |
| [pr-context.md](pr-context.md) | Source identity, operations, verification and failed tests | 2026-12-23 | 2026-12-23 | Audit and resume PR publication |
| [code-review.md](code-review.md) | Code review of PR [#9447](https://github.com/CUBRID/cubrid/pull/9447) at `837e2d64e4`: verdict, findings, safety facts and probes | 2026-12-23 | 2026-12-23 | Self-review gate of the Draft PR |
| [code-review-coverage.md](code-review-coverage.md) | Paths and invariants the review covered, by reviewer | 2026-12-23 | 2026-12-23 | Support the review verdict |
| [code-review-minor-verification.md](code-review-minor-verification.md) | Check of the minor fixes in commit `8771bb6595` of PR [#9447](https://github.com/CUBRID/cubrid/pull/9447) | 2026-12-23 | 2026-12-23 | Show that the minor findings are resolved without a regression |
| [code-review-n2-verification.md](code-review-n2-verification.md) | Check of commit `1e57d7c5f9` of PR [#9447](https://github.com/CUBRID/cubrid/pull/9447), the error of a stopped stand-alone vacuum | 2026-12-23 | 2026-12-23 | Show that note N-2 is resolved without a regression |
| [code-review-rebase-verification.md](code-review-rebase-verification.md) | Check of PR [#9447](https://github.com/CUBRID/cubrid/pull/9447) at `99f1434abe`, after the rebase that moved its error codes | 2026-12-24 | 2026-12-24 | Show that the rebase and the new `develop` commits do not break the fix |
| [ci-analysis.md](ci-analysis.md) | CI warning report of PR [#9447](https://github.com/CUBRID/cubrid/pull/9447) at `1e57d7c5f9`, run 51300491507 | 2026-12-23 | 2026-12-23 | Record the two shell failures, the evidence limits and the next actions |
| [ci-analysis-99f1434abe.md](ci-analysis-99f1434abe.md) | CI analysis of PR [#9447](https://github.com/CUBRID/cubrid/pull/9447) at `99f1434abe`, run 51367289815, with the merge-base comparison | 2026-12-24 | 2026-12-24 | Attribute the two shell failures and link the CAS failure to CBRD-29136 |
