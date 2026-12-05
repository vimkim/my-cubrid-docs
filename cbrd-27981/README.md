# CBRD-27981

Documents for JIRA [CBRD-27981](https://jira.cubrid.org/browse/CBRD-27981) ([OOS] whether an OOS reader without a snapshot can overlap the tail-first reclaim). Engine branch `vimkim/cubrid:CBRD-27981` (`970e7ac0ce`, previously `2096884a17`) over `develop` `64f49d2054`; PR: [CUBRID/cubrid#8954](https://github.com/CUBRID/cubrid/pull/8954) (Draft). Earlier investigation at PR #8434 revisions lives in [../cbrd-27781/null-snapshot-reader-investigation.md](../cbrd-27781/null-snapshot-reader-investigation.md).

Last modified: 2026-12-05 (Asia/Seoul).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [reader-overlap-analysis.md](reader-overlap-analysis.md) | Analysis (Korean) at develop `64f49d2054`: snapshot-less readers that can overlap the reclaim (non-fixed scans of `_db_ha_apply_info` vs applylogdb commit reclaim; CDC/flashback log-image decode vs vacuum), the reader gap (no continuation link-stamp check, plain fix), the fix, and before/after unit-test evidence | 2026-12-04 | 2026-12-04 | Close the investigation on develop and justify the fix |
| [pr-body.md](pr-body.md) | PR body (Korean) for the fix | 2026-12-04 | 2026-12-04 | Draft PR to `CUBRID/cubrid:develop` |
| [pr-context.md](pr-context.md) | PR draft context: source commit, target, authorized operations, results | 2026-12-04 | 2026-12-04 | Publication bookkeeping |
| [code-review.md](code-review.md) | Code review of PR #8954 at head `2096884a17` (base `a76b0c0f68`, merge base `64f49d2054`): verdict `no-confirmed-findings`, 6 non-blocking items, before/after test replay, TC review | 2026-12-04 | 2026-12-04 | cubrid-code-review run for cubrid-pr-flow |
| [code-review-coverage.md](code-review-coverage.md) | Coverage table and shared-challenge results for the code review | 2026-12-04 | 2026-12-04 | Substantiate the review's coverage |
| [code-review-reviewers/](code-review-reviewers/) | The three specialist reports (systems, concurrency-recovery, ha-consumers), as returned | 2026-12-04 | 2026-12-04 | Evidence behind the review's findings and rejected candidates |
| [ci-analysis.md](ci-analysis.md) | CI analysis (warning report) of PR #8954 at head `2096884a17`, run 47329459929 attempt 1 (cubrid-ci-watch #194): `test_sql` evidence not validated, baseline unavailable; `cbrd_24642.sh` known flaky (CBRD-28590), `cbrd_28239.sql` answer drift new-bug candidate; both unrelated to the PR | 2026-12-05 | 2026-12-05 | cubrid-ci-analyze run for cubrid-pr-flow |
| [p3-disposition.md](p3-disposition.md) | What was done with each of the 6 non-blocking items of the code review (N1–N4 applied in `970e7ac0ce`: contract qualifier, comments, a log hint, 3 tests; N5, N6 out of scope), with the local verification | 2026-12-05 | 2026-12-05 | User-approved P3 clean-up (Option A, 2026-12-05) |
| [code-review-970e7ac0ce.md](code-review-970e7ac0ce.md) | Code review of PR #8954 at head `970e7ac0ce` (base `a76b0c0f68`, merge base `64f49d2054`), attempt 1: verdict `no-confirmed-findings`, 3 new non-blocking items (M1–M3), 41/41 `test_oos_identity_stamp` replay, TC review (both TC PRs unchanged, checker exit 0) | 2026-12-05 | 2026-12-05 | cubrid-code-review run for cubrid-pr-flow at the new head |
| [code-review-970e7ac0ce-coverage.md](code-review-970e7ac0ce-coverage.md) | Coverage table and shared-question (Q1) results for the `970e7ac0ce` review | 2026-12-05 | 2026-12-05 | Substantiate that review's coverage |
| [code-review-970e7ac0ce-reviewers/](code-review-970e7ac0ce-reviewers/) | The three specialist reports for the `970e7ac0ce` review (systems-storage, concurrency-recovery, callers-ha-tests), as returned | 2026-12-05 | 2026-12-05 | Evidence behind that review's items and rejected candidates |
