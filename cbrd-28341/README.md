# CBRD-28341

At server shutdown the checkpoint daemon could wake the page flush daemon after `pgbuf_daemons_destroy` had deleted it, crashing `cub_server` (`cubthread::daemon::wakeup(this=0x0)`). The fix stops the checkpoint daemon before the page buffer daemons on both the normal shutdown and the startup-failure cleanup path, and destroys the remove-log-archive daemon last in `log_daemons_destroy`.

- Engine PR: [CUBRID/cubrid#8847](https://github.com/CUBRID/cubrid/pull/8847) (author hornetmj), head `6143c6a29a`, base `develop` (merge base `09a34bf50c`); first reviewed at `d360869c57`
- TC PRs: [cubrid-testcases#4586](https://github.com/CUBRID/cubrid-testcases/pull/4586), [cubrid-testcases-private-ex#5286](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5286) (no changes)
- Related: [CBRD-28307](../cbrd-28307/README.md) (CDC producer stopped before the page buffer daemons)

Last modified: 2026-12-03 (Asia/Seoul).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8847-6143c6a/report.md](code-review-pr8847-6143c6a/report.md) | Re-review of PR #8847 at `6143c6a29a`: PE-1 and N-1 resolved, develop-merge interactions (heap-bestspace daemon, checkdb repair waker) checked, test_shell failures attributed to known TCs; no confirmed findings | 2026-12-03 | 2026-12-03 | Re-review after the author's fix and develop merge |
| [code-review-pr8847-6143c6a/coverage.md](code-review-pr8847-6143c6a/coverage.md) | Coverage of the re-review per path and interaction | 2026-12-03 | 2026-12-03 | Review coverage record |
| [code-review-pr8847-d360869/report.md](code-review-pr8847-d360869/report.md) | Code review of PR #8847 at `d360869c57`: verdict (no confirmed findings), safety facts, runtime probe of the startup-failure path, optional PE-1 hardening | 2026-12-02 | 2026-12-02 | Review requested for PR #8847 |
| [code-review-pr8847-d360869/coverage.md](code-review-pr8847-d360869/coverage.md) | Coverage per changed path and invariant | 2026-12-02 | 2026-12-02 | Review coverage record |
| [code-review-pr8847-d360869/evidence/probe-error-path.md](code-review-pr8847-d360869/evidence/probe-error-path.md) | gdb fault injection after `log_initialize`, then clean stop/restart results | 2026-12-02 | 2026-12-02 | Execution evidence for the review |
