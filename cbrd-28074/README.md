# CBRD-28074

A parallel heap scan's SQL trace could show `oos time` larger than the scan's `time` (`gather: row by row`). Follow-up of [CBRD-28011](../cbrd-28011/README.md) review risk R-1.

- PR: https://github.com/CUBRID/cubrid/pull/8967 (draft, base `develop`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [analysis.md](analysis.md) | Cause, reproduction before/after the fix, fix design and rejected alternatives | 2026-12-04 | 2026-12-04 | Confirm the R-1 risk at runtime and explain the fix |
| [pr-body.md](pr-body.md) | PR body (target `develop`) | 2026-12-04 | 2026-12-04 | Prepare the PR description |
| [pr-context.md](pr-context.md) | Draft context, publication operations and results | 2026-12-04 | 2026-12-04 | Record PR publication context |
| [pr-8967-review.md](pr-8967-review.md) | Code review of PR #8967 at head `6fee3dfbf6` and its TC PRs: verdict, safety facts, notes, checks | 2026-12-04 | 2026-12-04 | Record the cubrid-code-review result linked from the PR |
| [pr-8967-review-coverage.md](pr-8967-review-coverage.md) | Per-path and per-invariant coverage of the PR #8967 review | 2026-12-04 | 2026-12-04 | Substantiate the review's coverage |
| [pr-8967-option-a.md](pr-8967-option-a.md) | Option A disposition of review notes N-1..N-3 and the Greptile thread: no code change, reply and re-review links | 2026-12-05 | 2026-12-05 | Record how each minor note was handled |
| [ci-analysis.md](ci-analysis.md) | CI warning analysis of PR #8967 at `6fee3dfbf6` (run 47337186920, watch #201): `cbrd_28239.sql` answer drift (new-bug candidate) and `cbrd_27099.sh` flaky (CBRD-28593), both PR-unrelated | 2026-12-05 | 2026-12-05 | Attribute the `/run all` failures |
