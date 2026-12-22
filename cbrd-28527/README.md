# CBRD-28527: a checkpoint skips a page that another thread is flushing

[CBRD-28527](http://jira.cubrid.org/browse/CBRD-28527) has two related PRs:
- [CUBRID/cubrid#9341](https://github.com/CUBRID/cubrid/pull/9341) (engine fix, author InChiJun).
- [CUBRID/cubrid-testcases-private-ex#5957](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5957) (shell TC `cbrd_28527`, branch `tc/pr-9341`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-9341-review.md](pr-9341-review.md) | Code review of engine #9341 at head `d301a2d061` and TC #5957 at head `61e554f4bf`. Engine: no confirmed defect. TC: changes required, because step 1 fails at random; includes a tested fix and the handoff for the re-review | 2026-12-22 | 2026-12-22 | First full review of the engine and TC PRs |
| [pr-9341-review-coverage.md](pr-9341-review-coverage.md) | Coverage table for that review: owner, invariant, evidence and result for each changed path and the shared question | 2026-12-22 | 2026-12-22 | Support the review's coverage claims |
