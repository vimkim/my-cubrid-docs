# CBRD-27460

Parallel SHOW INDEX CAPACITY, SHOW HEAP CAPACITY, and parallel CREATE INDEX (btree_sort) workers fail to hand their perfmon statistics to the parent thread. Under trace the worker arrays are discarded; under `@collect_exec_stats` the workers add to `tran_stats` with a non-atomic `+=`. Engine PR [CUBRID/cubrid#9054](https://github.com/CUBRID/cubrid/pull/9054) (author InChiJun) and TC PR [CUBRID/cubrid-testcases-private-ex#5588](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5588) (draft).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr9054.md](code-review-pr9054.md) | Code review of PR #9054 at head `8dc82f6df2` (merge base `ce34603339`): no confirmed defects, 3 non-blocking notes. Px-stats ownership and join proven from source by two independent reviewers. The PR's TC passed 12/12 on a debug build. Coverage in [code-review-pr9054/coverage.md](code-review-pr9054/coverage.md) | 2026-12-11 | 2026-12-11 | Requested review (Batch 3, due 2026-12-11) |
| [code-review-tc-pr5588.md](code-review-tc-pr5588.md) | Code review of draft TC PR #5588 at head `8e1867f28e`: no blocking defects, minor notes T1-T5. Rulebook conformance; native testkit run PASS 12/12 | 2026-12-11 | 2026-12-11 | Requested review of the linked TC PR |
