# CBRD-28571

A failed BCB mutex trylock in a page buffer search was reported through the thread's last error (`er_errid ()`). A search that skipped the page left `ER_CSS_PTHREAD_MUTEX_TRYLOCK` (-803) behind, so a later unrelated `pgbuf_fix ()` in the same request failed with `pthread_mutex_trylock() failed.`

- PR: https://github.com/CUBRID/cubrid/pull/8972 (author `hornetmj`, base `develop`); TC PR: https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5479 (`shell/_06_issues/_26_2h/cbrd_28571`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-8972-review.md](pr-8972-review.md) | Code review of PR #8972 at head `eace3b777d` and TC PR #5479 at `66b578f9`: verdict, safety facts, P3 notes, checks including the focused TC run | 2026-12-08 | 2026-12-08 | Record the first cubrid-code-review result for the reviewer request |
| [pr-8972-review-coverage.md](pr-8972-review-coverage.md) | Per-path and per-invariant coverage of the PR #8972 review | 2026-12-08 | 2026-12-08 | Substantiate the review's coverage |
