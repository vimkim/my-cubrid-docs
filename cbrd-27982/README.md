# CBRD-27982

[OOS][VACUUM] Vacuum skips the OOS reclaim of an UPDATE whose MVCCID predates a heap DROP when the new table reuses
the dropped heap file. Related PR: [CUBRID/cubrid#8955](https://github.com/CUBRID/cubrid/pull/8955).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | PR description to upload | 2026-12-04 | 2026-12-04 | Draft PR body for the fix |
| [pr-context.md](pr-context.md) | Source revision, operations, verification evidence, out-of-scope finding | 2026-12-04 | 2026-12-04 | Keep resume data and evidence outside the PR body |
| [pr-8955-code-review.md](pr-8955-code-review.md) | Code review of PR #8955 at head `410e32dfd9`: verdict, safety facts, replayed regression test, TC PR rulebook check | 2026-12-04 | 2026-12-04 | `cubrid-code-review` run for `cubrid-pr-flow` |
| [pr-8955-code-review-round2.md](pr-8955-code-review-round2.md) | Round-2 code review of PR #8955 at head `ce9d7e6c3b`: round-1 notes rechecked, ordering probe for the reuse-candidate loop, TC PR rulebook check | 2026-12-05 | 2026-12-05 | `cubrid-code-review` attempt 2 for `cubrid-pr-flow` |
| [pr-8955-code-review-round3.md](pr-8955-code-review-round3.md) | Round-3 code review of PR #8955 at head `7b96e2dfe8`: pure rebase onto `7c02f03bcb` (range-diff identical), upstream interaction check, replay on the new base, TC PR rulebook check | 2026-12-05 | 2026-12-05 | `cubrid-code-review` attempt 3 for `cubrid-pr-flow` |
| [pr-8955-code-review-minor-verification.md](pr-8955-code-review-minor-verification.md) | Minor-fix verification of PR #8955 at head `d18c8250ac`: R1 and R2 fixed (probe with injected helper failure and with the fix reverted), no regression, TC PR rulebook check | 2026-12-05 | 2026-12-05 | `cubrid-code-review` minor-verification round for `cubrid-pr-flow` |
| [ci-analysis.md](ci-analysis.md) | CI warning report for PR #8955 at `410e32dfd9` (run 47329982890, watch #195): `cbrd_28239.sql` answer drift (unrelated, new-bug candidate), `test_sql` unvalidated, baseline unavailable | 2026-12-05 | 2026-12-05 | `cubrid-ci-analyze` run for `cubrid-pr-flow` |
| [ci-analysis-d18c8250ac.md](ci-analysis-d18c8250ac.md) | CI warning report for PR #8955 at `d18c8250ac` (run 47491120789, watch #210): `cbrd_28239.sql` answer drift and `bug_bts_14565.sh` csql sensitivity-label crash (unrelated, new-bug candidates), `cbrd_27099.sh` flaky (CBRD-28593), `test_sql` unvalidated, baseline unavailable | 2026-12-05 | 2026-12-05 | `cubrid-ci-analyze` run for `cubrid-pr-flow` |
