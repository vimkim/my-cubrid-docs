# CBRD-28496

`cubrid diagdb -d 8` printed an empty class name (`C[]`) and read the key from the wrong place for every replication data record (`LOG_REPLICATION_DATA`). Its dumper read the class name from byte 0, but the payload starts with the packed key length. The fix parses the record with the shared `repl_key_unpack_log`, as the applier and the RV dump already do.

- Engine PR: [CUBRID/cubrid#8982](https://github.com/CUBRID/cubrid/pull/8982) (author hornetmj)
- TC PR: [CUBRID/cubrid-testcases-private-ex#5492](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5492) (`tc/pr-8982`); cubrid-testcases#4762 carries no change
- Related: CBRD-26246 (#7374, `repl_key_unpack_log`), CBRD-20774

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8982-5897202/report.md](code-review-pr8982-5897202/report.md) | Code review of engine #8982 at 5897202a99cb and TC #5492 at b3035a704046: both no-confirmed-findings, safety facts, P3 notes | 2026-12-11 | 2026-12-11 | Requested review (Batch 4 Unit 11) |
| [code-review-pr8982-5897202/coverage.md](code-review-pr8982-5897202/coverage.md) | Coverage table per path and invariant | 2026-12-11 | 2026-12-11 | Review coverage record |
| [code-review-pr8982-5897202/manifest.md](code-review-pr8982-5897202/manifest.md) | Pinned SHAs, budget, agents | 2026-12-11 | 2026-12-11 | Review identity record |
| [code-review-pr8982-5897202/reviewers/engine-systems-ha.md](code-review-pr8982-5897202/reviewers/engine-systems-ha.md) | Engine systems and HA reviewer report (opus) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8982-5897202/reviewers/tc.md](code-review-pr8982-5897202/reviewers/tc.md) | TC reviewer report (sonnet) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8982-5897202/evidence/](code-review-pr8982-5897202/evidence/) | Focused TC run verdict, `repl_key_unpack_log` probe source and output, static-check result | 2026-12-11 | 2026-12-11 | Execution evidence cited by the report |
| [code-review-tc5492-b8da39e/report.md](code-review-tc5492-b8da39e/report.md) | Delta re-review of TC #5492 at b8da39e734 (Invalid-record check, stop wait, dump kept until the verdict): no-confirmed-findings | 2026-12-14 | 2026-12-14 | Re-requested review after APPROVE at b3035a70 |
| [code-review-tc5492-b8da39e/coverage.md](code-review-tc5492-b8da39e/coverage.md) | Coverage table of the delta review | 2026-12-14 | 2026-12-14 | Review coverage record |
| [code-review-tc5492-b8da39e/manifest.md](code-review-tc5492-b8da39e/manifest.md) | Pinned SHAs of the delta review | 2026-12-14 | 2026-12-14 | Review identity record |
| [code-review-tc5492-b8da39e/reviewers/tc.md](code-review-tc5492-b8da39e/reviewers/tc.md) | TC reviewer report (sonnet) | 2026-12-14 | 2026-12-14 | Reviewer evidence |
