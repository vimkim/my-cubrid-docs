# CBRD-27884 share one LOB copy helper in heap attribute writers

[CBRD-27884](https://jira.cubrid.org/browse/CBRD-27884) is a sub-task of [CBRD-27881](../cbrd-27881/README.md), the OOS refactoring candidates. Its PR is [CUBRID/cubrid#8369](https://github.com/CUBRID/cubrid/pull/8369). The original PR body and its publication context are in [cbrd-27881](../cbrd-27881/README.md) (`CBRD-27881-oos-lob-copy-pr-body_02d915e_claude.md`). The current body is [pr-8369-body_e6775d8.md](pr-8369-body_e6775d8.md).

Last modified: 2026-12-05, Asia/Seoul.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8369-1c88c9d/report.md](code-review-pr8369-1c88c9d/report.md) | Code review of PR #8369 at head `1c88c9da61`: no confirmed findings, 3 non-blocking suggestions, token-level equivalence evidence, build and static check, TC PR check | 2026-12-04 | 2026-12-04 | Review gate for `cubrid-pr-flow` before merge |
| [code-review-pr8369-1c88c9d/coverage.md](code-review-pr8369-1c88c9d/coverage.md) | Per-path and per-invariant coverage table and the shared challenge results | 2026-12-04 | 2026-12-04 | Back the report's coverage claims |
| [ci-analysis.md](ci-analysis.md) | CI warning report for PR #8369 at head `1c88c9da61`, run 47334694146 (cubrid-ci-watch request 198): `test_medium`/`test_shell` pass; `cbrd_28239.sql` fails in `test_sql_by_cci` (validated) and `test_sql` (raw) with the cross-PR `show trace` answer drift, unlikely PR-related; `test_sql` collection integrity failure; baseline unavailable | 2026-12-05 | 2026-12-05 | CI evidence for the `cubrid-pr-flow` AND-join |
| [p3-disposition-2026-12-05.md](p3-disposition-2026-12-05.md) | Decisions on the self-review suggestions S1–S3: S1 assert applied (`e6775d8697`), S2 PR remark corrected, S3 tests not applied (out of scope) | 2026-12-05 | 2026-12-05 | Record the Option A P3 cleanup |
| [pr-8369-body_e6775d8.md](pr-8369-body_e6775d8.md) | PR #8369 description for head `e6775d8697`: S2 NULL-ELO remark corrected, ctest count and stale conflict note refreshed, helper assert noted | 2026-12-05 | 2026-12-05 | Source of the published PR body |
| [code-review-pr8369-e6775d8/report.md](code-review-pr8369-e6775d8/report.md) | Round-2 code review of PR #8369 at head `e6775d8697`: incremental review of the S1 assert and the develop merge, no confirmed findings, S2/S3 still open and non-blocking | 2026-12-05 | 2026-12-05 | Review gate for `cubrid-pr-flow` attempt 2 |
