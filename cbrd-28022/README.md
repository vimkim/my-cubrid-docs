# CBRD-28022

Vacuum releases the heap home and forward pages of an OOS row before the OOS reclaim postpone runs, so concurrent INSERTs do not wait on the reclaim.

Related PRs: [CUBRID/cubrid#8964](https://github.com/CUBRID/cubrid/pull/8964) (engine, Draft), [CUBRID/cubrid-testcases#4742](https://github.com/CUBRID/cubrid-testcases/pull/4742) (TC, no change).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine Draft PR, uploaded as is | 2026-12-04 | 2026-12-04 | Publish the PR description |
| [pr-body-rev2.md](pr-body-rev2.md) | Proposed revision 2 of the PR body: R-1 and the four new test cases (not published) | 2026-12-05 | 2026-12-05 | Update the PR description after the review fixes |
| [pr-context.md](pr-context.md) | Authorization, design summary, verification evidence, execution record (revisions 2-3: review fixes, rebase, TC sync, body proposal); links the TLA+ model patch | 2026-12-04 | 2026-12-05 | Resume and audit the PR publication |
| [code-review.md](code-review.md) | Self-review of PR #8964 at `13caf84f89` (cubrid-pr-flow gate, attempt 1): no confirmed findings, one low-impact unverified risk | 2026-12-04 | 2026-12-04 | Publish the review linked from the PR comment |
| [code-review-coverage.md](code-review-coverage.md) | Coverage table of that review | 2026-12-04 | 2026-12-04 | Substantiate the review coverage |
| [code-review-r2.md](code-review-r2.md) | Self-review round 2 of PR #8964 at `1bcdb2b57b` (cubrid-pr-flow gate, attempt 2): changes required, the new Reusable ctest case fails at its final predicate (T-1, P2) | 2026-12-05 | 2026-12-05 | Publish the round-2 review linked from the PR comment |
| [code-review-r2-coverage.md](code-review-r2-coverage.md) | Coverage table of the round-2 review | 2026-12-05 | 2026-12-05 | Substantiate the round-2 review coverage |
| [code-review-r3.md](code-review-r3.md) | Self-review of PR #8964 at `d1356339bb` after the rebase onto develop `7c02f03bcb` (cubrid-pr-flow gate): no confirmed findings; T-1 fixed, P3/nit test items only | 2026-12-05 | 2026-12-05 | Publish the review linked from the PR comment |
| [code-review-r3-coverage.md](code-review-r3-coverage.md) | Coverage table of that review | 2026-12-05 | 2026-12-05 | Substantiate the review coverage |
| [code-review-r4.md](code-review-r4.md) | Self-review round 4 of PR #8964 at `ee54fcb653` (cubrid-pr-flow gate, attempt 2): no confirmed findings; R-2 (vacuum.c:1916 debug guard) fixed and confirmed by replay | 2026-12-05 | 2026-12-05 | Publish the review linked from the PR comment |
| [code-review-r4-coverage.md](code-review-r4-coverage.md) | Coverage table of the round-4 review | 2026-12-05 | 2026-12-05 | Substantiate the round-4 review coverage |
| [ci-analysis.md](ci-analysis.md) | CI warning report for PR #8964 at `13caf84f89` (run 47335748046, watch #200): `cbrd_28239` answer drift (new-bug candidate) and `cbrd_27420` time-window failure (raw), both PR-unrelated; `test_sql` unvalidated, baseline unavailable | 2026-12-05 | 2026-12-05 | Attribute the CI failures for the cubrid-pr-flow gate |
| [ci-analysis-d1356339bb.md](ci-analysis-d1356339bb.md) | CI warning report for PR #8964 at `d1356339bb` (run 47481792957, watch #207): `cbrd_28239` answer drift and `bug_bts_14565` sensitivity-label csql crash, both new-bug candidates seen on develop and PR-unrelated; `test_sql` unvalidated, merge-base baseline unavailable | 2026-12-05 | 2026-12-05 | Attribute the CI failures for the cubrid-pr-flow gate |
| [ci-analysis-ee54fcb653.md](ci-analysis-ee54fcb653.md) | CI warning report for PR #8964 at `ee54fcb653` (run 47491206444, watch #211): same `cbrd_28239` answer drift and `bug_bts_14565` sensitivity-label csql crash as at `d1356339bb`, both new-bug candidates and PR-unrelated; `test_sql` unvalidated, merge-base baseline unavailable; no auto rerun | 2026-12-05 | 2026-12-05 | Attribute the CI failures for the cubrid-pr-flow gate |
