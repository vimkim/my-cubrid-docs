# CBRD-27263

A page buffer dealloc protection (the low 16 bits of a BCB's `count_fix_and_avoid_dealloc`) must be released only by the request that registered it. `pgbuf_ordered_fix` must also keep the protection of the requested page until that page is fixed back.

Last modified: 2026-12-02, Asia/Seoul.

- Engine PR: [CUBRID/cubrid#8820](https://github.com/CUBRID/cubrid/pull/8820) (author `hornetmj`)
- TC PR: [CUBRID/cubrid-testcases-private-ex#5253](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5253) (`tc/pr-8820`, new shell case `cbrd_27263`)
- JIRA: [CBRD-27263](https://jira.cubrid.org/browse/CBRD-27263). Follow-up for the holder pages: [CBRD-28573](https://jira.cubrid.org/browse/CBRD-28573)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8820-50f4c50/report.md](code-review-pr8820-50f4c50/report.md) | Code review of #8820 at `50f4c509b8e7` vs merge base `26c69b7c6962`. Verdict `no-confirmed-findings`, with the safety facts and the P3 residual risks R-1 to R-5 | 2026-12-02 | 2026-12-02 | Record the evidence behind the posted PR review |
| [code-review-pr8820-50f4c50/coverage.md](code-review-pr8820-50f4c50/coverage.md) | Coverage per path and per invariant, and the shared-challenge results | 2026-12-02 | 2026-12-02 | Show what each reviewer checked |
| [code-review-pr8820-50f4c50/manifest.md](code-review-pr8820-50f4c50/manifest.md) | Pinned SHAs, bounded budget mode and reviewer seats | 2026-12-02 | 2026-12-02 | Make the review reproducible |
| [code-review-pr8820-50f4c50/tc-review.md](code-review-pr8820-50f4c50/tc-review.md) | Review of TC #5253, a gdb-driven check of the lock-free path, read against the engine head | 2026-12-02 | 2026-12-02 | Record the evidence behind the posted TC approval |
