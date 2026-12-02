# CBRD-27874

OOS 복합 인덱스 키 크기 계산과 복제 OID 보정에서 VOT 접근 전 경계 검사 추가.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [plan.md](plan.md) | Implementation plan and default reviewer decisions | 2026-11-30 | 2026-11-30 | Record the plan before implementation |
| [pr-body.md](pr-body.md) | Draft PR body uploaded to CUBRID/cubrid | 2026-11-30 | 2026-11-30 | PR description |
| [pr-context.md](pr-context.md) | Source commit, operations, verification, decisions | 2026-11-30 | 2026-11-30 | Resume and audit the PR publication |
| [code-review-pr8838/report.md](code-review-pr8838/report.md) | Code review of PR #8838 at head `43ad462780` (verdict: no confirmed findings) with [coverage](code-review-pr8838/coverage.md) and reviewer reports | 2026-11-30 | 2026-11-30 | cubrid-code-review result for PR #8838 |
| [code-review-pr8838-round2/report.md](code-review-pr8838-round2/report.md) | Code review of PR #8838 at head `0db6b0d5f3` (test-only delta; verdict: no confirmed findings, previous M-1/M-2 resolved) with [coverage](code-review-pr8838-round2/coverage.md) | 2026-12-01 | 2026-12-01 | cubrid-code-review result for the updated PR head |
| [code-review-pr8838-round3/report.md](code-review-pr8838-round3/report.md) | Code review of PR #8838 at head `b486a53143` (rebase onto develop `fc874e82ad`, same content; verdict: no confirmed findings) with [coverage](code-review-pr8838-round3/coverage.md) | 2026-12-02 | 2026-12-02 | cubrid-code-review result for the rebased PR head |
| [ci-analysis.md](ci-analysis.md) | CI failure warning report for PR #8838 head `0db6b0d5f3`, run `46451554390#1` (cubrid-ci-watch req 160): only `cbrd_26111.sh` fails because the engine base lacks develop `a09a504592` (`oos_trigger_threshold`); `test_sql` evidence incomplete | 2026-12-01 | 2026-12-01 | cubrid-ci-analyze result for the pr-flow AND-join |
| [ci-analysis-b486a53143.md](ci-analysis-b486a53143.md) | CI failure warning report for PR #8838 head `b486a53143`, run `46888788379#1` (cubrid-ci-watch req 178): `test_shell` fails only `cbrd_27139.sh` (gdb cannot resolve `qo_plan_cmp`, 54/0 across PRs) and `cbrd_28270.sh` (S2 precondition, 3/3 since #8740 merge), both PR-unrelated by inference; `test_sql` evidence incomplete, baseline unavailable, no auto rerun | 2026-12-03 | 2026-12-03 | cubrid-ci-analyze result for the rebased head |
