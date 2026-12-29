# CBRD-28199

A database that holds an in-doubt 2PC transaction crashes when it is opened in standalone (SA) mode (`csql -S`, `cubrid checkdb -S`, ...). The crash happens at exit, or on `;.hist on`: debug builds assert, release builds fail with SIGSEGV. The cause is that SA perfmon has rows only for transaction indexes 0 and 1, but the in-doubt transaction keeps a slot after restart, so the SA client gets index 2 or higher. The fix maps every positive SA transaction index to perfmon row 1 (`perfmon_tran_slot`).

- Engine PR: [CUBRID/cubrid#9020](https://github.com/CUBRID/cubrid/pull/9020) (author hornetmj)
- TC PR: [CUBRID/cubrid-testcases-private-ex#5543](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5543) (`tc/pr-9020`). cubrid-testcases#4808 carries no change.
- Related: CBRD-28198 (SA vacuum and in-doubt changes, sibling issue), CBRD-27079 and CBRD-28166 (in-doubt TCs)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr9020-9b435e8/report.md](code-review-pr9020-9b435e8/report.md) | Code review of engine #9020 at 9b435e8933 and TC #5543 at 7109d164d0: both no-confirmed-findings, safety facts, P3 notes | 2026-12-11 | 2026-12-11 | Requested review (Batch 5 Unit 13) |
| [code-review-pr9020-9b435e8/coverage.md](code-review-pr9020-9b435e8/coverage.md) | Coverage table per path and invariant | 2026-12-11 | 2026-12-11 | Review coverage record |
| [code-review-pr9020-9b435e8/manifest.md](code-review-pr9020-9b435e8/manifest.md) | Pinned SHAs, budget, agents, run record | 2026-12-11 | 2026-12-11 | Review identity record |
| [code-review-pr9020-9b435e8/reviewers/engine-systems.md](code-review-pr9020-9b435e8/reviewers/engine-systems.md) | Engine systems, concurrency, and storage reviewer report (opus) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr9020-9b435e8/reviewers/engine-recovery.md](code-review-pr9020-9b435e8/reviewers/engine-recovery.md) | Engine recovery, HA, and SA-runtime reviewer report (sonnet) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr9020-9b435e8/reviewers/tc.md](code-review-pr9020-9b435e8/reviewers/tc.md) | TC reviewer report (sonnet) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr9020-9b435e8/evidence/](code-review-pr9020-9b435e8/evidence/) | Focused TC replay verdict, checkdb/hist probe verdict, static-check result, CI failure triage | 2026-12-11 | 2026-12-11 | Execution evidence cited by the report |
| [pr-9020-delta-review.md](pr-9020-delta-review.md) | Delta re-review of engine #9020 at 395005d5 and TC #5543 at 66075a8c: nothing blocking. #8886 already removed the crash on develop; the fix still keeps `;.hist` counting after `ATTACH` (base and head runs) | 2026-12-16 | 2026-12-16 | Re-requested review after APPROVE at 9b435e89 |
| [pr-9020-delta-review-2.md](pr-9020-delta-review-2.md) | Second delta review of engine #9020 at 105e106d and TC #5543 at f412c969: engine comment correct; TC case5 fails on develop since #9225 refuses statements after `ATTACH` (P2), CI `test_shell` cause; fix still measurable (24 vs 0 fetches) | 2026-12-17 | 2026-12-17 | Re-requested review after APPROVE at 395005d5 |
| [tc-pr-5543-delta-review-3.md](tc-pr-5543-delta-review-3.md) | Third delta review, TC #5543 at 571d29ef: nothing blocking. The rewritten case5 fails on develop without the fix and passes with it (debug, release, CI); P3 notes T-3, T-4 | 2026-12-22 | 2026-12-22 | Re-requested review after CHANGES_REQUESTED at f412c969 |
| [tc-pr-5543-delta-review-4.md](tc-pr-5543-delta-review-4.md) | Fourth delta review, TC #5543 at 4c3b0a4c: nothing blocking. T-3 and T-4 fixed; case6 now fails when `tranlist` fails (mutation run), case5 still fails without the fix; P3 note T-5 on the PR title | 2026-12-29 | 2026-12-29 | Re-requested review after APPROVE at 571d29ef |
