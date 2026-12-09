# CBRD-28107

Partition redistribution (REMOVE PARTITIONING, REORGANIZE PARTITION, COALESCE PARTITION) logged an uninitialized delete MVCCID in `RVHF_MVCC_REDISTRIBUTE`, so crash recovery could revive deleted rows. REORGANIZE PARTITION also gave deleted rows live index keys (X1).

- PR: https://github.com/CUBRID/cubrid/pull/8901 (author `hornetmj`, base `develop`); TC PR: https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5372 (`shell/_06_issues/_26_2h/cbrd_28107`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-8901-review.md](pr-8901-review.md) | Code review of PR #8901 at head `e6af3b90b2` and TC PR #5372 at `927a1ffb`: no blocking defect, confirmed P3 C1 (RR own-snapshot heap/index mismatch) with replay, pre-existing PRE-1 assert, TC 43/43 | 2026-12-09 | 2026-12-09 | Record the cubrid-code-review result for the reviewer request |
| [pr-8901-review-coverage.md](pr-8901-review-coverage.md) | Per-path and per-invariant coverage of the PR #8901 review | 2026-12-09 | 2026-12-09 | Substantiate the review's coverage |
