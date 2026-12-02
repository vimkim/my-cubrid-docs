# CBRD-28550

[OOS] A client fetch of an OOS record larger than the copy area read its chunks twice.
JIRA: https://jira.cubrid.org/browse/CBRD-28550

Related PRs: [CUBRID/cubrid#8889](https://github.com/CUBRID/cubrid/pull/8889) (draft, from `vimkim:CBRD-28550`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [measurement.md](measurement.md) | Change summary, unit/regression results, before/after chunk-read and page-fetch measurement | 2026-12-01 | 2026-12-01 | Record the evidence for the fix |
| [pr-body.md](pr-body.md) | PR description to upload | 2026-12-01 | 2026-12-01 | Draft the engine PR body for review |
| [pr-context.md](pr-context.md) | PR draft metadata, proposed operations, publication record, static-check result | 2026-12-01 | 2026-12-02 | Resume and publish the PR draft |

Supporting scripts for `measurement.md` are in [bench/](bench/).
