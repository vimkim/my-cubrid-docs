# CBRD-28051

Reject at DDL time a user table whose fixed-length part alone exceeds one page, and an `ADD COLUMN` that would leave
rows with STORAGE FORCE_INLINE values unable to fit.

- Engine PR: [CUBRID/cubrid#8844](https://github.com/CUBRID/cubrid/pull/8844) (author vimkim, Draft)

- [pr-body.md](pr-body.md) — draft PR body (CUBRID/cubrid, base `develop`, head `vimkim:CBRD-28051`)
- [pr-context.md](pr-context.md) — draft context and publication record

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8844-42671ec/report.md](code-review-pr8844-42671ec/report.md) | Code review of PR #8844 at head 42671ec188: verdict, findings F-C1..F-C4 (P3), safety facts, replays | 2026-11-30 | 2026-11-30 | cubrid-pr-flow self-review gate |
| [code-review-pr8844-42671ec/coverage.md](code-review-pr8844-42671ec/coverage.md) | Coverage table per path and invariant | 2026-11-30 | 2026-11-30 | Review coverage record |
| [code-review-pr8844-42671ec/manifest.md](code-review-pr8844-42671ec/manifest.md) | Pinned SHAs, budget, agents | 2026-11-30 | 2026-11-30 | Review identity record |
| [code-review-pr8844-42671ec/reviewers/r1-systems.md](code-review-pr8844-42671ec/reviewers/r1-systems.md) | Systems reviewer report | 2026-11-30 | 2026-11-30 | Reviewer evidence |
| [code-review-pr8844-42671ec/reviewers/r2-concurrency-recovery.md](code-review-pr8844-42671ec/reviewers/r2-concurrency-recovery.md) | Concurrency + recovery reviewer report | 2026-11-30 | 2026-11-30 | Reviewer evidence |
| [code-review-pr8844-42671ec/reviewers/r3-storage-ha.md](code-review-pr8844-42671ec/reviewers/r3-storage-ha.md) | Storage/performance + HA reviewer report | 2026-11-30 | 2026-11-30 | Reviewer evidence |
| [code-review-pr8844-42671ec/replay/](code-review-pr8844-42671ec/replay/) | Coordinator replay SQL and outputs, gtest/ctest excerpts | 2026-11-30 | 2026-11-30 | Execution evidence for the findings |
