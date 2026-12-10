# CBRD-28335

[CBRD-28335](https://jira.cubrid.org/browse/CBRD-28335): when the double write buffer (DWB) volume cannot be created in the log path (out of space, or the directory cannot be opened), server start, SA restart, restoredb, and createdb used to continue without the DWB. Related PR: [CUBRID/cubrid#8984](https://github.com/CUBRID/cubrid/pull/8984) (author `hornetmj`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8984-368c7e6/report.md](code-review-pr8984-368c7e6/report.md) | Code review of PR #8984 at head `368c7e6`: no confirmed findings; boot/restore/createdb failure paths traced by two independent reviewers; SA-mode out-of-space and 0300-directory probes on the debug head | 2026-12-10 | 2026-12-10 | Assigned PR review (cubrid-review-intake) |
| [code-review-pr8984-368c7e6/coverage.md](code-review-pr8984-368c7e6/coverage.md) | Per-path and per-invariant coverage of that review | 2026-12-10 | 2026-12-10 | Show what each reviewer checked and with which evidence |
