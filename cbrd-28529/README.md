# CBRD-28529: a page that keeps failing to write stops every victim flush round

[CBRD-28529](http://jira.cubrid.org/browse/CBRD-28529) has two related PRs:
- [CUBRID/cubrid#9025](https://github.com/CUBRID/cubrid/pull/9025) (engine fix, author hornetmj).
- [CUBRID/cubrid-testcases-private-ex#5549](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5549) (shell TC `cbrd_28529`, branch `tc/pr-9025`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-9025-review.md](pr-9025-review.md) | Code review of engine #9025 at head `b80e9c67fb` and TC #5549 at head `b98b5e8594`. No confirmed defect in either. Includes safety facts, debug-build replay and a two-failing-page probe, P3 notes, and pre-existing risks found while tracing (P-1, checkpoint redo LSA versus a failed in-flight victim write, is already tracked as CBRD-28527; P-2 matches CBRD-28528) | 2026-12-12 | 2026-12-12 | First full review of the engine and TC PRs |
| [pr-9025-review-coverage.md](pr-9025-review-coverage.md) | Coverage table for that review: owner, invariant, evidence and result for each changed path and shared question | 2026-12-12 | 2026-12-12 | Support the review's coverage claims |
| [pr-9025-delta-review.md](pr-9025-delta-review.md) | Delta re-review of engine #9025 at head `b34cba0438`: `*flushed_pages` set on entry (resolves E-N2), interaction with #8786 checked; no confirmed findings; conflict with the current develop explained | 2026-12-16 | 2026-12-16 | Re-requested review after APPROVE at b80e9c67 |
| [pr-9025-merge-check.md](pr-9025-merge-check.md) | Check of engine #9025 at head `3533a31362`: the develop merge resolves the #8821 log conflict correctly; debug and release builds and TC `cbrd_28529` pass; no confirmed findings | 2026-12-16 | 2026-12-16 | The delta review announced a short check once the conflict was resolved |
