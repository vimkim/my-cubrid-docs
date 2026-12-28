# CBRD-28573

[CBRD-28573](https://jira.cubrid.org/browse/CBRD-28573): `pgbuf_ordered_fix()` and `pgbuf_ordered_callback()` release the dealloc protection of a held page on the BCB that has the page now, not on the BCB they registered it on. Follow-up of [CBRD-27263](https://jira.cubrid.org/browse/CBRD-27263).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of [CUBRID/cubrid#9454](https://github.com/CUBRID/cubrid/pull/9454) | 2026-12-23 | 2026-12-28 | cubrid-pr-create material |
| [pr-context.md](pr-context.md) | Source and target of the PR, operations, verification evidence, publication record, the develop merges `8e1e35a28e` and `3bc5d629c8` (conflict with #9457) | 2026-12-23 | 2026-12-28 | Resume metadata for the PR |
| [code-review-pr9454.md](code-review-pr9454.md) | Code review of PR #9454 at `5ce4900990`: verdict, safety facts, old code, PR and mutant comparison, suggestions | 2026-12-23 | 2026-12-23 | Record the review evidence |
| [code-review-pr9454-round2.md](code-review-pr9454-round2.md) | Code review of PR #9454 at `c48dc6c21a`: state of the round 1 suggestions, injected failures, debug and release runs | 2026-12-23 | 2026-12-23 | Record that the test suggestions are fixed |
| [ci-analysis.md](ci-analysis.md) | Warning report for CI run 51298095432 of PR #9454 at `c48dc6c21a`: one `test_shell` failure (`cbrd_28270.sh`, CBRD-29295), unvalidated `test_sql` evidence (also after a second collection), no merge-base run; list of later runs | 2026-12-23 | 2026-12-28 | Record the CI failure evidence and its limits |
