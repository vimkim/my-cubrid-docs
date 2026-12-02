# CBRD-28051

Reject at DDL time a user table whose fixed-length part alone exceeds one page, and an `ADD COLUMN` that would leave
rows with STORAGE FORCE_INLINE values unable to fit.

- Engine PR: [CUBRID/cubrid#8844](https://github.com/CUBRID/cubrid/pull/8844) (author vimkim, Draft)

- [pr-body.md](pr-body.md) — draft PR body (CUBRID/cubrid, base `develop`, head `vimkim:CBRD-28051`)
- [pr-context.md](pr-context.md) — draft context and publication record

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [ci-analysis.md](ci-analysis.md) | CI warning report for PR #8844 head fe04a2e1a4 (run 46458978180): test_shell cbrd_20145_1 histogram gains HEAP_GET_MAXSLOTTED_RECLENGTH row from the PR; test_sql collection integrity failure | 2026-12-01 | 2026-12-01 | cubrid-ci-analyze for cubrid-ci-watch request 164 |
| [ci-analysis-run46946208832.md](ci-analysis-run46946208832.md) | CI warning report for PR #8844 head 492c574637 (run 46946208832): test_shell cbrd_27139 and cbrd_28270 also fail at merge base fc874e82 (CBRD-28579, CBRD-28580); test_sql collection integrity failure | 2026-12-03 | 2026-12-03 | cubrid-ci-analyze for cubrid-ci-watch request 187 |
| [code-review-pr8844-42671ec/report.md](code-review-pr8844-42671ec/report.md) | Code review of PR #8844 at head 42671ec188: verdict, findings F-C1..F-C4 (P3), safety facts, replays | 2026-11-30 | 2026-11-30 | cubrid-pr-flow self-review gate |
| [code-review-pr8844-42671ec/coverage.md](code-review-pr8844-42671ec/coverage.md) | Coverage table per path and invariant | 2026-11-30 | 2026-11-30 | Review coverage record |
| [code-review-pr8844-42671ec/manifest.md](code-review-pr8844-42671ec/manifest.md) | Pinned SHAs, budget, agents | 2026-11-30 | 2026-11-30 | Review identity record |
| [code-review-pr8844-42671ec/reviewers/r1-systems.md](code-review-pr8844-42671ec/reviewers/r1-systems.md) | Systems reviewer report | 2026-11-30 | 2026-11-30 | Reviewer evidence |
| [code-review-pr8844-42671ec/reviewers/r2-concurrency-recovery.md](code-review-pr8844-42671ec/reviewers/r2-concurrency-recovery.md) | Concurrency + recovery reviewer report | 2026-11-30 | 2026-11-30 | Reviewer evidence |
| [code-review-pr8844-42671ec/reviewers/r3-storage-ha.md](code-review-pr8844-42671ec/reviewers/r3-storage-ha.md) | Storage/performance + HA reviewer report | 2026-11-30 | 2026-11-30 | Reviewer evidence |
| [code-review-pr8844-42671ec/replay/](code-review-pr8844-42671ec/replay/) | Coordinator replay SQL and outputs, gtest/ctest excerpts | 2026-11-30 | 2026-11-30 | Execution evidence for the findings |
| [code-review-pr8844-37dd43c/report.md](code-review-pr8844-37dd43c/report.md) | Code review attempt 2 of PR #8844 at head 37dd43c4cc: F-C1..F-C4 fixed; new F-D1 (P3, template leak on rejected DROP) | 2026-12-01 | 2026-12-01 | cubrid-pr-flow self-review gate, attempt 2 |
| [code-review-pr8844-37dd43c/coverage.md](code-review-pr8844-37dd43c/coverage.md) | Coverage table for the attempt-2 delta | 2026-12-01 | 2026-12-01 | Review coverage record |
| [code-review-pr8844-37dd43c/manifest.md](code-review-pr8844-37dd43c/manifest.md) | Pinned SHAs, budget, agents for attempt 2 | 2026-12-01 | 2026-12-01 | Review identity record |
| [code-review-pr8844-37dd43c/reviewers/](code-review-pr8844-37dd43c/reviewers/) | R1 systems and R2 concurrency/recovery reports (attempt 2) | 2026-12-01 | 2026-12-01 | Reviewer evidence |
| [code-review-pr8844-37dd43c/replay/](code-review-pr8844-37dd43c/replay/) | Attempt-2 replay SQL, gdb scripts and outputs, ctest excerpts | 2026-12-01 | 2026-12-01 | Execution evidence |
| [code-review-pr8844-7bcd434/report.md](code-review-pr8844-7bcd434/report.md) | Code review attempt 3 of PR #8844 at head 7bcd434255 (develop merge): merge and -1426 renumbering correct, threshold differential clean; F-D1 (P3) still open | 2026-12-01 | 2026-12-01 | cubrid-pr-flow self-review gate, attempt 3 |
| [code-review-pr8844-7bcd434/coverage.md](code-review-pr8844-7bcd434/coverage.md) | Coverage table for the attempt-3 merge delta | 2026-12-01 | 2026-12-01 | Review coverage record |
| [code-review-pr8844-7bcd434/manifest.md](code-review-pr8844-7bcd434/manifest.md) | Pinned SHAs, budget, agents for attempt 3 | 2026-12-01 | 2026-12-01 | Review identity record |
| [code-review-pr8844-7bcd434/reviewers/](code-review-pr8844-7bcd434/reviewers/) | Merge-interaction reviewer report (attempt 3) | 2026-12-01 | 2026-12-01 | Reviewer evidence |
| [code-review-pr8844-7bcd434/replay/](code-review-pr8844-7bcd434/replay/) | Attempt-3 replays: threshold differential, F-D1 trace, ctest summary and reruns | 2026-12-01 | 2026-12-01 | Execution evidence |
| [code-review-pr8844-fe04a2e/report.md](code-review-pr8844-fe04a2e/report.md) | Minor-verification review of PR #8844 at head fe04a2e1a4: F-D1 fixed, no regression, no confirmed findings | 2026-12-01 | 2026-12-01 | cubrid-pr-flow minor-verification gate |
| [code-review-pr8844-fe04a2e/coverage.md](code-review-pr8844-fe04a2e/coverage.md) | Coverage table for the minor-verification delta | 2026-12-01 | 2026-12-01 | Review coverage record |
| [code-review-pr8844-fe04a2e/manifest.md](code-review-pr8844-fe04a2e/manifest.md) | Pinned SHAs and budget for the minor-verification round | 2026-12-01 | 2026-12-01 | Review identity record |
| [code-review-pr8844-fe04a2e/replay/](code-review-pr8844-fe04a2e/replay/) | gdb F-D1 trace, regression replays, checkdb, ctest summary | 2026-12-01 | 2026-12-01 | Execution evidence |
| [code-review-pr8844-0b5698b/report.md](code-review-pr8844-0b5698b/report.md) | Code review attempt 4 of PR #8844 at head 0b5698b5d8 (develop merge): -1428 renumbering and merge correct, replays identical; needs-decision D-1 (FORCE_INLINE row check skipped by ADD SUPERCLASS, INHERIT, DROP SUPERCLASS, DROP of a superclass) | 2026-12-02 | 2026-12-02 | cubrid-pr-flow review gate, attempt 4 |
| [code-review-pr8844-0b5698b/coverage.md](code-review-pr8844-0b5698b/coverage.md) | Coverage table for the attempt-4 merge delta and D-1 | 2026-12-02 | 2026-12-02 | Review coverage record |
| [code-review-pr8844-0b5698b/manifest.md](code-review-pr8844-0b5698b/manifest.md) | Pinned SHAs and budget for attempt 4 | 2026-12-02 | 2026-12-02 | Review identity record |
| [code-review-pr8844-0b5698b/handoff.md](code-review-pr8844-0b5698b/handoff.md) | Handoff for the D-1 decision and the delta review that follows | 2026-12-02 | 2026-12-02 | Follow-up required |
| [code-review-pr8844-0b5698b/replay/](code-review-pr8844-0b5698b/replay/) | D-1 replays, regression replays, threshold differential, checkdb, ctest summary | 2026-12-02 | 2026-12-02 | Execution evidence |
| [code-review-pr8844-171a499/report.md](code-review-pr8844-171a499/report.md) | Code review attempt 5 of PR #8844 at head 171a4991d1: D-1 resolved by option A (inheritance DDL now runs the FORCE_INLINE row check); F-E1 (P2) ADD ... INHERIT still bypasses it | 2026-12-03 | 2026-12-03 | cubrid-pr-flow review gate, attempt 5 |
| [code-review-pr8844-171a499/coverage.md](code-review-pr8844-171a499/coverage.md) | Coverage table for the attempt-5 delta | 2026-12-03 | 2026-12-03 | Review coverage record |
| [code-review-pr8844-171a499/manifest.md](code-review-pr8844-171a499/manifest.md) | Pinned SHAs and budget for attempt 5 | 2026-12-03 | 2026-12-03 | Review identity record |
| [code-review-pr8844-171a499/handoff.md](code-review-pr8844-171a499/handoff.md) | Handoff for the F-E1 fix and delta review | 2026-12-03 | 2026-12-03 | Follow-up required |
| [code-review-pr8844-171a499/replay/](code-review-pr8844-171a499/replay/) | Attempt-5 replays: D-1 clauses, ADD ... INHERIT, DROP and transaction edge cases, regression replays, checkdb, ctest | 2026-12-03 | 2026-12-03 | Execution evidence |
| [code-review-pr8844-171a499-a6/report.md](code-review-pr8844-171a499-a6/report.md) | Code review attempt 6 of PR #8844 at the unchanged head 171a4991d1 (re-dispatch after Greptile timeout): F-E1 (P2) re-confirmed, changes-required | 2026-12-03 | 2026-12-03 | cubrid-pr-flow review gate, attempt 6 |
| [code-review-pr8844-171a499-a6/replay/](code-review-pr8844-171a499-a6/replay/) | F-E1 re-check replay and control | 2026-12-03 | 2026-12-03 | Execution evidence |
| [code-review-pr8844-492c574/report.md](code-review-pr8844-492c574/report.md) | Code review attempt 7 of PR #8844 at head 492c574637: F-E1 fixed, no engine finding; TC rulebook breaches T-1 (default TC PR titles and bodies) and T-2 (TC comments the answers contradict), changes-required | 2026-12-03 | 2026-12-03 | cubrid-pr-flow review gate, attempt 7 |
| [code-review-pr8844-492c574/replay/](code-review-pr8844-492c574/replay/) | F-E1 fix replays, attempt-5 suite rerun, checkdb, ctest, CTP verify | 2026-12-03 | 2026-12-03 | Execution evidence |
| [code-review-pr8844-492c574/reviewer-tc/report.md](code-review-pr8844-492c574/reviewer-tc/report.md) | TC rulebook review of cubrid-testcases#4582 and private-ex#5283 | 2026-12-03 | 2026-12-03 | Reviewer report |
