# CBRD-28061

Rolling back an allocation that reused the first partial file-table page leaves that table page with the new page's contents (#8616). The same happens when `file_perm_dealloc ()` reuses a merged file table page as a new partial table page (#9000).

Related PRs: [CUBRID/cubrid#8616](https://github.com/CUBRID/cubrid/pull/8616) (engine), CUBRID/cubrid-testcases-private-ex#4996 (shell TC `cbrd_28061`), [CUBRID/cubrid#9000](https://github.com/CUBRID/cubrid/pull/9000) (engine), CUBRID/cubrid-testcases-private-ex#5517 (shell TC `cbrd_28061_merge`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr8616-review.md](pr8616-review.md) | Code review of PR #8616 at head `7ef2e11`: recovery safety facts, CI/TC evidence, approval recommendation | 2026-11-23 | 2026-11-23 | Decide whether to approve PR #8616 |
| [pr9000-review.md](pr9000-review.md) | Code review of PR #9000 at head `9eeaf00` and TC PR #5517 at `3aec371`: log sequence and rollback safety facts, TC replay, non-blocking suggestions | 2026-12-08 | 2026-12-08 | Decide whether to approve PR #9000 and TC PR #5517 |
