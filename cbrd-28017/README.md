# CBRD-28017

OOS 페이지 탐색(`oos_find_best_page`)이 헤더 페이지 접근 실패와 인터럽트를 버리고 새 페이지 할당으로 넘어가는 문제.

Related PR: https://github.com/CUBRID/cubrid/pull/8837 (draft)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Draft PR body for the header-access error fix (2026-12-09: H2SU review opinions applied) | 2026-11-30 | 2026-12-09 | Body uploaded to the CUBRID/cubrid draft PR |
| [pr-context.md](pr-context.md) | Source commit, operations, authorization, and execution record | 2026-11-30 | 2026-11-30 | Resume and audit the PR publication |
| [code-review-pr8837-9316071/report.md](code-review-pr8837-9316071/report.md) | Self-review of PR #8837 at head 9316071c5f: verdict no-confirmed-findings, three non-blocking notes, coverage and test evidence | 2026-11-30 | 2026-11-30 | cubrid-pr-flow self-review gate (cubrid-code-review, attempt 1) |
| [ci-analysis.md](ci-analysis.md) | Warning-mode CI analysis of PR #8837 at 9316071c5f (run 46398041134): one sql_by_cci row-order failure, test_sql collection gap, baseline unavailable | 2026-12-01 | 2026-12-01 | cubrid-ci-watch request 145 failure analysis for cubrid-pr-flow |
| [code-review-pr8837-9d4dd29/report.md](code-review-pr8837-9d4dd29/report.md) | Re-review of PR #8837 at head 9d4dd29372: M2 and M3 from attempt 1 fixed, verdict no-confirmed-findings, gdb re-fix probe, 73/73 OOS ctest | 2026-12-02 | 2026-12-02 | cubrid-pr-flow self-review gate (cubrid-code-review, attempt 2) |
| [code-review-pr8837-632bb59/report.md](code-review-pr8837-632bb59/report.md) | Re-review of PR #8837 after the rebase to head 632bb59a78: PR lines unchanged, base interaction cleared, verdict no-confirmed-findings; notes the develop OOS unit-test compile break tracked by #8895 | 2026-12-02 | 2026-12-02 | cubrid-pr-flow self-review gate (cubrid-code-review, attempt 3) |
| [ci-analysis-632bb59.md](ci-analysis-632bb59.md) | CI analysis of PR #8837 at 632bb59a78 (run 46894622520). 2026-12-08: shell-scoped full analysis with exact merge base; bug_bts_6428 is a CTP TestMonitor startTime=-1 race (spurious NOK timeout, also on develop), force-merge decision. 2026-12-09: `/run rerun` 48235403524 passed bug_bts_6428; force merge blocked only by an unaddressed H2SU review. 2026-12-03: warning report (three test_shell failures, test_sql collection gap, baseline unavailable) | 2026-12-03 | 2026-12-09 | cubrid-ci-watch request 182 failure analysis for cubrid-pr-flow |
| [ci-analysis-622de8c.md](ci-analysis-622de8c.md) | CI analysis of PR #8837 at 622de8c12c (`/run all` run 48249652322): only test_shell red with cbrd_27139 (known_blocker) and cbrd_28270 (flaky), 0 likely_new, force_merge_eligible; merge blocked because approvals predate 622de8c12c | 2026-12-09 | 2026-12-09 | cubrid-ci-watch request 224 result before the requested merge |
