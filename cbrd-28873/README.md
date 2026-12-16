# CBRD-28873

Stand-alone processes did not synchronize the data volumes after each DWB block, so a power failure could lose committed changes. Related issue: [CBRD-29072](https://jira.cubrid.org/browse/CBRD-29072) (sync failures are ignored with the DWB on).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine PR | 2026-12-16 | 2026-12-16 | Publish the fix |
| [tc-pr-body.md](tc-pr-body.md) | Body of the testcase PR | 2026-12-16 | 2026-12-16 | Publish the shell TC |
| [pr-context.md](pr-context.md) | Source revisions, operations, and evidence of both PRs | 2026-12-16 | 2026-12-16 | Resume and check the publication |
