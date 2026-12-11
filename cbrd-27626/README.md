# CBRD-27626: stop fsyncing permanent volumes with temporary purposes while the server runs

[CBRD-27626](http://jira.cubrid.org/browse/CBRD-27626) (with [CBRD-27625](http://jira.cubrid.org/browse/CBRD-27625), merged into the same PR) has these related PRs:
- [CUBRID/cubrid#8961](https://github.com/CUBRID/cubrid/pull/8961) (engine change, author hornetmj).
- [CUBRID/cubrid-testcases-private-ex#5468](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5468) (shell TCs `cbrd_27625` and `cbrd_27626`, branch `tc/pr-8961`).

Earlier reference material for CBRD-27625~27627 is in [../CBRD-27625/README.md](../CBRD-27625/README.md).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-8961-review.md](pr-8961-review.md) | Code review of engine #8961 at head `7eeb0302f4` and TC #5468 at head `67accd8f76`. No confirmed defect in either. Includes safety facts on ② header-link durability and the checkpoint barrier, contained TC runs on a debug build, P3 notes (N1–N5, T1–T6), and pre-existing issues, including a reproduced renamedb debug assert with a temp-purpose volume (E1) | 2026-12-12 | 2026-12-12 | First full review of the engine and TC PRs |
| [pr-8961-review-coverage.md](pr-8961-review-coverage.md) | Coverage table for that review: owner, invariant, evidence and result for each changed path and shared question | 2026-12-12 | 2026-12-12 | Support the review's coverage claims |
