# CBRD-28864

[CBRD-28864](https://jira.cubrid.org/browse/CBRD-28864): an HA server in `TO_BE_STANDBY` must wait for its normal clients and not move to `STANDBY` on a log applier notification. Engine PR: [CUBRID/cubrid#9442](https://github.com/CUBRID/cubrid/pull/9442). Testcase PR: [cubrid-testcases-private-ex#6106](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6106).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | PR body of CUBRID/cubrid#9442 | 2026-12-23 | 2026-12-23 | cubrid-pr-create draft for review |
| [pr-context.md](pr-context.md) | Source, target, verification and static-check record of the PR draft | 2026-12-23 | 2026-12-23 | Resume metadata for the PR draft |
| [code-review.md](code-review.md) | Review of CUBRID/cubrid#9442 at head `0b05b2fe30`: changes-required, 3 blocking (F1 stuck `TO_BE_STANDBY` race, TC-1 and TC-2 rulebook breaches) | 2026-12-23 | 2026-12-23 | cubrid-code-review report for the cubrid-pr-flow review gate |
| [code-review-coverage.md](code-review-coverage.md) | Coverage table for that review | 2026-12-23 | 2026-12-23 | Coverage record required by cubrid-code-review |
| [code-review-attempt3.md](code-review-attempt3.md) | Review of CUBRID/cubrid#9442 at head `b8d08a3045`: F1, TC-1 and TC-2 fixed; changes-required, 3 blocking (F2 slow maintenance switch, F3 commit stalls on an active master, TC-7 rulebook breach) | 2026-12-23 | 2026-12-23 | cubrid-code-review delta report for the cubrid-pr-flow review gate |
| [code-review-coverage-attempt3.md](code-review-coverage-attempt3.md) | Coverage table for that review | 2026-12-23 | 2026-12-23 | Coverage record required by cubrid-code-review |
| [code-review-attempt4.md](code-review-attempt4.md) | Review of CUBRID/cubrid#9442 at head `0c73a2bab5`: F2 and F3 fixed; changes-required, 2 blocking (F4 prepared transaction keeps the server in `TO_BE_STANDBY`, TC-11 unstable testcase) | 2026-12-23 | 2026-12-23 | cubrid-code-review delta report for the cubrid-pr-flow review gate |
| [code-review-coverage-attempt4.md](code-review-coverage-attempt4.md) | Coverage table for that review | 2026-12-23 | 2026-12-23 | Coverage record required by cubrid-code-review |
| [code-review-attempt5.md](code-review-attempt5.md) | Review of CUBRID/cubrid#9442 at head `205ee22842`: F4 and TC-11 fixed; no blocking defect, one P3 text error (TC-13); CI not finished | 2026-12-23 | 2026-12-23 | cubrid-code-review delta report for the cubrid-pr-flow review gate |
| [code-review-coverage-attempt5.md](code-review-coverage-attempt5.md) | Coverage table for that review | 2026-12-23 | 2026-12-23 | Coverage record required by cubrid-code-review |
| [ci-analysis.md](ci-analysis.md) | CI warning report for CUBRID/cubrid#9442 at head `205ee22842`, run 51303160239: one flaky `test_shell` failure (CUBRIDQA-1821), `test_sql` evidence not validated, no merge-base run | 2026-12-23 | 2026-12-23 | cubrid-ci-analyze report for cubrid-pr-flow request 356 |
