# CBRD-28187

Documents for JIRA [CBRD-28187](https://jira.cubrid.org/browse/CBRD-28187) (Evaluate removing or lightening the OOS read head-page sector-allocation check). Engine branch `vimkim/cubrid:CBRD-28187` (`e4c3c1ccb7`) over `develop` `e228a2a9d0`; PR: [CUBRID/cubrid#9030](https://github.com/CUBRID/cubrid/pull/9030) (Draft).

Last modified: 2026-12-08 (Asia/Seoul).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [report.md](report.md) | Safety analysis (`CBRD-26950`, `CBRD-27981`, CDC/flashback, `CBRD-27579`, `CBRD-27237`), lock-free `DISK_STAB_SNAPSHOT` design, before/after `release_gcc` benchmarks, and `debug_gcc`/`release_gcc_unit` test results | 2026-12-08 | 2026-12-08 | Evidence-backed design choice and verification record for CBRD-28187 |
| [pr-body.md](pr-body.md) | PR body (Korean) for `vimkim/cubrid:CBRD-28187` targeting `CUBRID/cubrid:develop` | 2026-12-08 | 2026-12-08 | Draft PR to `CUBRID/cubrid:develop` |
| [pr-context.md](pr-context.md) | PR draft context: source commit, static check dispositions, authorized operations, and execution results | 2026-12-08 | 2026-12-08 | Publication bookkeeping |
| [pr-9030-review.md](pr-9030-review.md) | Code review of PR #9030 (`e4c3c1ccb7`): confirmed P2 incomplete-recovery volume-loading defect (`F-1`), non-blocking minor findings, safety facts, static/CTest/TC checks | 2026-12-08 | 2026-12-08 | Independent `cubrid-code-review` report for CUBRID/cubrid#9030 |
| [pr-9030-review-1193790daf.md](pr-9030-review-1193790daf.md) | Attempt-2 delta code review of PR #9030 (`1193790daf`): confirms `F-1` fix via Level-5 `restoredb` replay, all Attempt-1 items resolved, `no-confirmed-findings` | 2026-12-08 | 2026-12-08 | Independent Attempt-2 `cubrid-code-review` report for CUBRID/cubrid#9030 |
| [pr-9030-review-97693b6fbb.md](pr-9030-review-97693b6fbb.md) | Option-A minor-verification review of PR #9030 (`97693b6fbb`): confirms Attempt-2 hardening notes `D-1..3` resolved with zero regressions, `no-confirmed-findings` | 2026-12-08 | 2026-12-08 | Independent Option-A minor-verification `cubrid-code-review` report for CUBRID/cubrid#9030 |
