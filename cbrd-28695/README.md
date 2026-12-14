# CBRD-28695

Documents for JIRA [CBRD-28695](https://jira.cubrid.org/browse/CBRD-28695) (dropping hundreds of serials in one transaction leaves keys in the `_db_serial` indexes in release builds and aborts the server on an assert in debug builds, because a manual logical postpone was skipped when its logged leaf had been deallocated). PR: [CUBRID/cubrid#9107](https://github.com/CUBRID/cubrid/pull/9107) (author `hornetmj`). TC PR: [CUBRID/cubrid-testcases-private-ex#5662](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5662).

Last modified: 2026-12-12 (Asia/Seoul).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-9107-review.md](pr-9107-review.md) | Code review of engine PR #9107 at `c8ace6340e` (base `76748341be`) and TC PR #5662 at `aeb7b7f25e`: `no-confirmed-findings` for both, safety facts for the postpone page-fix change, assert relaxations and crash rerun, P3 notes, CI evidence | 2026-12-12 | 2026-12-12 | Independent `cubrid-code-review` report for CUBRID/cubrid#9107 and its TC PR |
| [tc-pr-5662-delta-review.md](tc-pr-5662-delta-review.md) | Delta re-review of TC PR #5662 at `a61243357a` (createdb rc check, stale `.sql` removal, explicit cleanup list, NOK message): no confirmed findings | 2026-12-14 | 2026-12-14 | Re-requested review after APPROVE at aeb7b7f2 |
| [tc-pr-5662-delta-review-reviewer.md](tc-pr-5662-delta-review-reviewer.md) | Reviewer report (sonnet) for the delta review | 2026-12-14 | 2026-12-14 | Reviewer evidence |
