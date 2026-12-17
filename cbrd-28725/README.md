# CBRD-28725

Keep the external LOB file of a row that a savepoint or statement rollback restores.

Related PRs: [CUBRID/cubrid#9105](https://github.com/CUBRID/cubrid/pull/9105) (engine), [CUBRID/cubrid-testcases#4916](https://github.com/CUBRID/cubrid-testcases/pull/4916) (SQL testcase), [CUBRID/cubrid-testcases-private-ex#5660](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5660) (shell testcase).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-9105-review.md](pr-9105-review.md) | Code review of engine #9105 at `ef1e9f3025`, SQL TC #4916 at `e5f399ade9` and shell TC #5660 at `eab4f4c396`: no blocking engine defect; both testcases need `BFILE` after CBRD-26929 | 2026-12-16 | 2026-12-16 | Independent `cubrid-code-review` report for the three PRs |
| [pr-9105-rereview.md](pr-9105-rereview.md) | Delta re-review of engine #9105 at `9fe3cad85d`, SQL TC #4916 at `2e206d412c` and shell TC #5660 at `2e432741c4`: earlier blocking findings fixed, both `BFILE` testcases fail without the fix and pass with it, CI failures not caused by these PRs | 2026-12-17 | 2026-12-17 | Re-review requested after the author answered the first review |
