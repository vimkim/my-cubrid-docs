# CBRD-28780

Documents for JIRA [CBRD-28780](https://jira.cubrid.org/browse/CBRD-28780) (a debug-build `css_init` shutdown assert `log_prior_has_worker_log_records` fails because the heap bestspace daemon logs after the shutdown log flush). PR: [CUBRID/cubrid#9094](https://github.com/CUBRID/cubrid/pull/9094) (author `hornetmj`). Empty TC draft PRs: cubrid-testcases#4903, cubrid-testcases-private-ex#5646.

Last modified: 2026-12-12 (Asia/Seoul).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-9094-review.md](pr-9094-review.md) | Code review of PR #9094 at `cc67e3fbf3` (merge base `63904583d1`): `no-confirmed-findings`, safety facts for the early daemon stops (idempotency, 2PC queue use after stop, shutdown log window, HA), two non-blocking P3 notes, CI evidence | 2026-12-12 | 2026-12-12 | Independent `cubrid-code-review` report for CUBRID/cubrid#9094 |
