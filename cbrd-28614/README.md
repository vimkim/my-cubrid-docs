# CBRD-28614

Documents for JIRA [CBRD-28614](https://jira.cubrid.org/browse/CBRD-28614) ([OOS] partition-table UPDATE rewrites OOS values even when OOS columns are not modified). Engine branch `vimkim/cubrid:CBRD-28614` over `develop` `64f49d2054`; PR [CUBRID/cubrid#8956](https://github.com/CUBRID/cubrid/pull/8956); see [pr-context.md](pr-context.md).

Last modified: 2026-12-05 (Asia/Seoul).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | PR body (Korean) for the partition OOS stub-reuse fix | 2026-12-04 | 2026-12-04 | Draft PR to `CUBRID/cubrid:develop` |
| [pr-context.md](pr-context.md) | PR draft context: source commit, target, authorized operations, local verification, results | 2026-12-04 | 2026-12-04 | Publication bookkeeping |
| [code-review-pr8956-10af6e1/report.md](code-review-pr8956-10af6e1/report.md) | Self-review of PR #8956 at head `10af6e1583` (verdict: no confirmed findings; 3 non-blocking suggestions), with [coverage](code-review-pr8956-10af6e1/coverage.md), three reviewer reports, and replay evidence | 2026-12-04 | 2026-12-04 | `cubrid-pr-flow` self-review gate (attempt 1) |
| [code-review-pr8956-00c42a5/report.md](code-review-pr8956-00c42a5/report.md) | Self-review of PR #8956 at head `00c42a5eca`, delta from `10af6e1583` (verdict: no confirmed findings; attempt-1 suggestions S1, S2, S3 (a)(b) addressed; 3 non-blocking suggestions), with [coverage](code-review-pr8956-00c42a5/coverage.md), two reviewer reports, and replay evidence | 2026-12-05 | 2026-12-05 | `cubrid-pr-flow` self-review gate (attempt 2) |
| [code-review-pr8956-d9ceb9b/report.md](code-review-pr8956-d9ceb9b/report.md) | Self-review of PR #8956 at head `d9ceb9b22c`, a pure rebase of `00c42a5eca` onto develop `7c02f03bcb` (verdict: no confirmed findings; rebase interaction cleared; pre-existing flake in `TransactionRollbackKeepsTheChains` recorded; 4 non-blocking suggestions), with [coverage](code-review-pr8956-d9ceb9b/coverage.md), one reviewer report, and replay evidence | 2026-12-05 | 2026-12-05 | `cubrid-pr-flow` self-review gate (attempt 3) |
| [ci-analysis.md](ci-analysis.md) | Warning-mode CI analysis of PR #8956 at head `10af6e1583` (run 47331048661, watch #196): only `cbrd_28239.sql` fails (test_sql_by_cci validated, test_sql raw), a develop-wide answer drift unrelated to this PR; test_sql unvalidated (shard 01 JUnit mismatch), merge-base baseline unavailable | 2026-12-05 | 2026-12-05 | `cubrid-ci-analyze` for `cubrid-pr-flow` |
| [p3-followup.md](p3-followup.md) | Disposition of the self-review suggestions S1–S3 (S1, S2, S3a, S3b applied in `00c42a5eca`; S3c, S3d out of scope), local verification, and the held `/run all` (stale `tc/pr-8956` baselines) | 2026-12-05 | 2026-12-05 | User's Option A relay (P3 cleanup) |
