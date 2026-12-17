# CBRD-28820

Tests for OOS reclaim paths that had none: a failed statement, a rolled back UPDATE of a relocated row, and a reclaim intent that cannot be logged.

Related PRs: [CUBRID/cubrid#9275](https://github.com/CUBRID/cubrid/pull/9275) (engine, draft), [CUBRID/cubrid-testcases-private-ex#5884](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5884) (shell TC, draft).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine PR, uploaded as is | 2026-12-16 | 2026-12-16 | Review the PR description before publication |
| [tc-pr-body.md](tc-pr-body.md) | Body of the shell TC PR, uploaded as is | 2026-12-16 | 2026-12-16 | Review the TC PR description before publication |
| [pr-context.md](pr-context.md) | Source revisions, proposed operations, authorization and verification evidence | 2026-12-16 | 2026-12-16 | Resume and audit the publication |
| [code-review.md](code-review.md) | Round 1 review of #9275 at `93de184f0a` and of its shell TC #5884: 2 rulebook breaches to fix, 3 minor items | 2026-12-16 | 2026-12-16 | Self-review gate before the PR leaves draft |
| [code-review-coverage.md](code-review-coverage.md) | Paths, roles, and checks behind the review | 2026-12-16 | 2026-12-16 | Show what the review covered |
| [code-review-r2.md](code-review-r2.md) | Round 2 review of #9275 at `8eadfd059f` and shell TC #5884 at `a7cc80b6c8`: round-1 items fixed, no blocking finding, 5 minor items | 2026-12-17 | 2026-12-17 | Recheck the fixes for the round-1 findings |
| [code-review-r2-coverage.md](code-review-r2-coverage.md) | Paths, roles, and checks behind the round 2 review | 2026-12-17 | 2026-12-17 | Show what round 2 covered |
| [code-review-r3.md](code-review-r3.md) | Round 3 review of #9275 at `bbc320accd` and shell TC #5884 at `c62093b34b`: round-2 test items fixed, no blocking finding, 2 stale PR bodies | 2026-12-17 | 2026-12-17 | Recheck the round-2 items |
| [code-review-r3-coverage.md](code-review-r3-coverage.md) | Paths, roles, and checks behind the round 3 review | 2026-12-17 | 2026-12-17 | Show what round 3 covered |
| [ci-analysis.md](ci-analysis.md) | Warning CI report for #9275 head `bbc320accd`, gha-ci run 50002566468: 2 shell and 57 sql_by_cci failures, all seen on unrelated PRs; `test_sql` evidence unvalidated (CUBRIDQA-1693) | 2026-12-17 | 2026-12-17 | Attribute the CI failures before the PR leaves draft (cubrid-ci-watch request 279) |
