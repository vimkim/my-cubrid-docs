# CBRD-28806

The checkpoint daemon's first run could take a checkpoint right after the server start, whatever the checkpoint parameters said.

Related PRs: [CUBRID/cubrid#9197](https://github.com/CUBRID/cubrid/pull/9197) (engine), [CUBRID/cubrid-testcases-private-ex#5771](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5771) (shell TC).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-9197-review.md](pr-9197-review.md) | Code review of PR #9197 at `3e18819d64` and TC PR #5771 at `19814176c6`: no blocking defect, two `P3` notes (`E-1`, `T-1`) | 2026-12-16 | 2026-12-16 | Independent review for the assigned reviewer |
| [pr-9197-review-coverage.md](pr-9197-review-coverage.md) | Coverage table, commands, discarded runs, and the disposition of each candidate | 2026-12-16 | 2026-12-16 | Show what the review checked and how |
