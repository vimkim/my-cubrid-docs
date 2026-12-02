# CBRD-28171

Release the debug page-fix tracker records of a page when READ→WRITE latch promotion gives the page up and fails.

- Engine PR: [CUBRID/cubrid#8814](https://github.com/CUBRID/cubrid/pull/8814) (author hornetmj)
- TC PR: CUBRID/cubrid-testcases-private-ex#5243 (`tc/pr-8814`, new shell TC `cbrd_28171`)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8814-b651e4e/report.md](code-review-pr8814-b651e4e/report.md) | Code review of #8814 at b651e4eda737 and TC #5243 at 19931aedf613: verdicts, safety facts, pre-existing risks, CI evidence | 2026-12-02 | 2026-12-02 | Record the evidence behind the posted PR review |
| [code-review-pr8814-b651e4e/coverage.md](code-review-pr8814-b651e4e/coverage.md) | Per-path and per-invariant review coverage | 2026-12-02 | 2026-12-02 | Show what each reviewer checked |
| [code-review-pr8814-b651e4e/manifest.md](code-review-pr8814-b651e4e/manifest.md) | Pinned SHAs, budget, reviewer seats | 2026-12-02 | 2026-12-02 | Make the review reproducible |
| [code-review-pr8814-b651e4e/reviewers/engine-systems-concurrency.md](code-review-pr8814-b651e4e/reviewers/engine-systems-concurrency.md) | Engine reviewer report (tracker accounting, block_bcb failure semantics, interrupt-overwrite race) | 2026-12-02 | 2026-12-02 | Retain the specialist's source argument |
| [code-review-pr8814-b651e4e/reviewers/tc-5243.md](code-review-pr8814-b651e4e/reviewers/tc-5243.md) | TC reviewer report (path reachability, verdict logic, CTP conventions) | 2026-12-02 | 2026-12-02 | Retain the TC review argument |
