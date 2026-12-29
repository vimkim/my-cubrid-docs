# CBRD-27350

Add a dedicated OOS category to `cubrid spacedb -p`.

- JIRA: https://jira.cubrid.org/browse/CBRD-27350
- Engine PR: https://github.com/CUBRID/cubrid/pull/8963 (Draft, `vimkim:CBRD-27350` to `develop`)
- TC PRs: https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5470 (changed), https://github.com/CUBRID/cubrid-testcases/pull/4741 (no change), https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6296 (extended TC, `sjkimxxx`)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [CBRD-27350-current-gap-analysis_bd0766d_codex.md](CBRD-27350-current-gap-analysis_bd0766d_codex.md) | Gap analysis of OOS observability at PR #7617 head `bd0766d` | 2026-09-01 | 2026-09-01 | Narrow the ticket scope to the spacedb OOS row |
| [pr-body.md](pr-body.md) | Body of the engine PR | 2026-12-04 | 2026-12-04 | Describe the change for reviewers |
| [pr-context.md](pr-context.md) | Source commit, authorization, and verification evidence for the PR | 2026-12-04 | 2026-12-04 | Keep resume metadata and evidence out of the PR body |
| [code-review-pr8963-179ecf3/report.md](code-review-pr8963-179ecf3/report.md) | Code review of PR #8963 at head `179ecf3`: changes required, 3 blocking TC findings (`cbrd_20644` breaks, two shell-rulebook breaches) | 2026-12-04 | 2026-12-04 | Self-review gate of cubrid-pr-flow, attempt 1 |
| [code-review-pr8963-179ecf3/coverage.md](code-review-pr8963-179ecf3/coverage.md) | Per-path and per-invariant coverage of that review | 2026-12-04 | 2026-12-04 | Show what each reviewer checked and with which evidence |
| [code-review-pr8963-179ecf3/handoff.md](code-review-pr8963-179ecf3/handoff.md) | Delta-review brief after the TC fixes land | 2026-12-04 | 2026-12-04 | Let the next review resume from the pinned snapshot |
| [ci-analysis.md](ci-analysis.md) | CI warning report for PR #8963 at `179ecf3` (run 47334819845, watch #199): `cbrd_20644` probably breaks on the new OOS row; `tran_info`, `cbrd_28270` S1, `cbrd_28239` not PR-related; `test_sql` unvalidated, no baseline | 2026-12-05 | 2026-12-05 | Attribute the `/run all` failures for the cubrid-pr-flow AND-join |
| [review-fixes.md](review-fixes.md) | Fixes for review findings F1-F3 on `tc/pr-8963` (`ac00b0c23`), release/debug TC results, `/run rerun 47334819845` -> run 47475220588 (watch #203) | 2026-12-05 | 2026-12-05 | Record the user-approved fix round and its CI |
| [tc-pr-5470-body.md](tc-pr-5470-body.md) | Body of TC PR CUBRID/cubrid-testcases-private-ex#5470 | 2026-12-05 | 2026-12-05 | Review finding F3: TC PR evidence |
| [code-review-pr8963-179ecf3-a2/report.md](code-review-pr8963-179ecf3-a2/report.md) | Code review of PR #8963 at head `179ecf3`, attempt 2, with TC `ac00b0c23`: no confirmed findings. F1-F3 resolved (`cbrd_20644` 15/15, `cbrd_27350` 15/15, `issue_11161_volume` 7/7); M1 and M2 (P3) remain | 2026-12-05 | 2026-12-05 | Self-review gate of cubrid-pr-flow, attempt 2 (delta review of the TC fixes) |
| [code-review-pr8963-179ecf3-a2/coverage.md](code-review-pr8963-179ecf3-a2/coverage.md) | Coverage of the attempt 2 delta review | 2026-12-05 | 2026-12-05 | Show what was rechecked and with which evidence |
| [code-review-tc-pr6296-53704e6/report.md](code-review-tc-pr6296-53704e6/report.md) | Code review of private TC PR #6296 (`53704e64ef`): no confirmed findings, 26/26 OK in native testkit (`debug_gcc`), 2 minor P3 notes | 2026-12-29 | 2026-12-29 | Assigned PR review of extended `cbrd_27350` shell testcase |
| [code-review-tc-pr6296-53704e6/coverage.md](code-review-tc-pr6296-53704e6/coverage.md) | Per-path coverage and check log for private TC PR #6296 | 2026-12-29 | 2026-12-29 | Record verified rules, syntax, probe, and testkit coverage |
