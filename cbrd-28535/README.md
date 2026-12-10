# CBRD-28535

[CBRD-28535](https://jira.cubrid.org/browse/CBRD-28535): when `backupdb` cannot create the next backup volume, the reason (`Unable to mount disk volume ...`) was not shown and its message buffer leaked, because an `asprintf` result check in `fileio_get_next_backup_volume` was inverted. Related PRs: [CUBRID/cubrid#8986](https://github.com/CUBRID/cubrid/pull/8986) (author `hornetmj`) and its TC PR [CUBRID/cubrid-testcases-private-ex#5496](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5496).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8986-b5ba386/report.md](code-review-pr8986-b5ba386/report.md) | Code review of PR #8986 at head `b5ba386`: no confirmed findings; pointer life cycle, SA/CS display and prompt protocol traced by two independent reviewers; static check clean; new shell TC passes on the debug head | 2026-12-10 | 2026-12-10 | Assigned PR review (cubrid-review-intake) |
| [code-review-pr8986-b5ba386/coverage.md](code-review-pr8986-b5ba386/coverage.md) | Per-path and per-invariant coverage of the engine and TC reviews | 2026-12-10 | 2026-12-10 | Show what each reviewer checked and with which evidence |
| [code-review-tc5496-a1f99e0/report.md](code-review-tc5496-a1f99e0/report.md) | Code review of TC PR #5496 at head `a1f99e0`: no confirmed findings; expected counts derived from the engine loop; contained testkit run OK; non-blocking notes including the pre-merge retitle | 2026-12-10 | 2026-12-10 | Assigned TC PR review (cubrid-review-intake) |
