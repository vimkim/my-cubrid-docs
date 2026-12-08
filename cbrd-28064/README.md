# CBRD-28064

Documents for JIRA [CBRD-28064](https://jira.cubrid.org/browse/CBRD-28064) (reuse OOS read buffers and reduce per-value read cost). Engine branch `vimkim/cubrid:CBRD-28064` (`576206120b`) over `develop` `e228a2a9d0`; PR: [CUBRID/cubrid#9031](https://github.com/CUBRID/cubrid/pull/9031) (Draft).

Last modified: 2026-12-08 (Asia/Seoul).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [perf-report.md](perf-report.md) | OOS value read per-value CPU optimization report: release `instructions:u` before/after for q1-q5, profiles | 2026-12-08 | 2026-12-08 | Performance evidence for the CBRD-28064 change |
| [pr-body.md](pr-body.md) | PR body (Korean) for `vimkim/cubrid:CBRD-28064` targeting `CUBRID/cubrid:develop` | 2026-12-08 | 2026-12-08 | Draft PR to `CUBRID/cubrid:develop` |
| [pr-context.md](pr-context.md) | PR draft context: source commit, checks, and publication bookkeeping | 2026-12-08 | 2026-12-08 | Publication bookkeeping |
| [pr-9031-review.md](pr-9031-review.md) | Code review of PR #9031 (`576206120b`): no confirmed defects, 5 non-blocking minor findings, `oos_buf` lifetime safety facts, build/unit-test/SQL-probe/static/TC checks | 2026-12-08 | 2026-12-08 | Independent `cubrid-code-review` report for CUBRID/cubrid#9031 |
