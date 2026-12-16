# CBRD-28874

A checkpoint that failed during the server shutdown released the log critical section of its caller. Related issue: [CBRD-29023](https://jira.cubrid.org/browse/CBRD-29023) (the shutdown does not end while DWB volume writes fail).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine PR | 2026-12-16 | 2026-12-16 | Publish the fix |
| [tc-pr-body.md](tc-pr-body.md) | Body of the testcase PR | 2026-12-16 | 2026-12-16 | Publish the shell TC |
| [pr-context.md](pr-context.md) | Source revisions, operations, and evidence of both PRs | 2026-12-16 | 2026-12-16 | Resume and check the publication |
