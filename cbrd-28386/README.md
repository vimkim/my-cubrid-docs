# CBRD-28386

[TDE] Catalog file records (class representation and statistics) keep uninitialized server memory in the bytes that no field covers.

- JIRA: <https://jira.cubrid.org/browse/CBRD-28386>
- Engine PR: [CUBRID/cubrid#8752](https://github.com/CUBRID/cubrid/pull/8752) (draft)
- Related: [CBRD-28257](../cbrd-28257/README.md) (catalog class heap rows, CUBRID/cubrid#8693)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [verification-report.md](verification-report.md) | Audit of the catalog record writers, before/after reproduction, regression test results and independent review findings at `d16738b08f` | 2026-11-25 | 2026-11-25 | Record the evidence for the fix |
| [pr-body.md](pr-body.md) | Draft PR body for the engine change | 2026-11-25 | 2026-11-25 | Prepare the PR description for review |
| [pr-context.md](pr-context.md) | PR draft metadata, proposed operations and their authorization | 2026-11-25 | 2026-11-25 | Resume and audit the PR publication |
| [tc-reason-comment.md](tc-reason-comment.md) | Draft JIRA comment (Korean) for QA (hikwon): why no CTP TC is added (no tool prints catalog record bytes), unit test `CatalogRecordGaps` and reproduction results | 2026-12-12 | 2026-12-12 | QA guava TC gap request (due 12/18); not posted |
