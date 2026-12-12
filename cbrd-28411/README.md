# CBRD-28411: build.sh options match its help and are checked before any target runs; pl_unittest builds in the build directory

[CBRD-28411](http://jira.cubrid.org/browse/CBRD-28411) has one engine PR:
- [CUBRID/cubrid#9171](https://github.com/CUBRID/cubrid/pull/9171) (author mhoh3963). Its TC PRs, cubrid-testcases#4994 and cubrid-testcases-private-ex#5741, are drafts with no changed files.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-9171-review.md](pr-9171-review.md) | Code review of #9171 at head `22b50a9bdc` (merge base `16bb2dccdc`). No confirmed defect. Covers the safety facts (checks run before `mkdir` and `clean`, existing callers, `-PbuildDir`), coordinator replay with stubbed cmake and cpack, and three P3 notes: a doc overclaim, a stale `-t 32` comment, and bare `-x` now needing a value | 2026-12-12 | 2026-12-12 | First full review of the engine PR |
| [pr-9171-review-coverage.md](pr-9171-review-coverage.md) | Coverage table for that review: owner, invariant, evidence and result for each changed path, plus the shared question | 2026-12-12 | 2026-12-12 | Support the review's coverage claims |
