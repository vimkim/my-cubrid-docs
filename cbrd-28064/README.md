# CBRD-28064

Documents for JIRA [CBRD-28064](https://jira.cubrid.org/browse/CBRD-28064) (reuse OOS read buffers and reduce per-value read cost). Engine branch `vimkim/cubrid:CBRD-28064` (`62eae1535f`, rebased onto `develop` `bcd8e54448`; earlier reviews at `576206120b`, `c3441ea94d` and `28a97b1a3b`); PR: [CUBRID/cubrid#9031](https://github.com/CUBRID/cubrid/pull/9031) (ready for review).

Last modified: 2026-12-16 (Asia/Seoul).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [perf-report.md](perf-report.md) | OOS value read per-value CPU optimization report: release `instructions:u` before/after for q1-q5, profiles | 2026-12-08 | 2026-12-08 | Performance evidence for the CBRD-28064 change |
| [pr-body.md](pr-body.md) | PR body (Korean) for `vimkim/cubrid:CBRD-28064` targeting `CUBRID/cubrid:develop` | 2026-12-08 | 2026-12-08 | Draft PR to `CUBRID/cubrid:develop` |
| [pr-context.md](pr-context.md) | PR draft context: source commit, checks, and publication bookkeeping | 2026-12-08 | 2026-12-08 | Publication bookkeeping |
| [pr-9031-review.md](pr-9031-review.md) | Code review of PR #9031 (`576206120b`): no confirmed defects, 5 non-blocking minor findings, `oos_buf` lifetime safety facts, build/unit-test/SQL-probe/static/TC checks | 2026-12-08 | 2026-12-08 | Independent `cubrid-code-review` report for CUBRID/cubrid#9031 |
| [pr-9031-review-round2.md](pr-9031-review-round2.md) | Code review round 2 of PR #9031 (`c3441ea94d`): round-1 items fixed or documented, no confirmed P0-P2 defects, 4 non-blocking P3 items (stale OOM error after a successful exact-size retry, buffer retention, test strength, comment wording), build/unit-test/SQL-probe/static/TC checks | 2026-12-08 | 2026-12-08 | `cubrid-code-review` delta review after the Greptile and self-review fixes |
| [pr-9031-review-round3.md](pr-9031-review-round3.md) | Code review round 3 of PR #9031 (`28a97b1a3b`, rebased onto develop `dd84074ab8`): rebase of `oos_read_many` verified equivalent to develop (CBRD-27981 link stamps kept), no develop commit relies on the changed OOS value ownership, no confirmed P0-P2 defects, round-2 P3 items carried, 46 OOS test binaries and SQL probes pass | 2026-12-10 | 2026-12-10 | `cubrid-code-review` delta review after the rebase onto develop |
| [pr-9031-review-round4.md](pr-9031-review-round4.md) | Code review round 4 of PR #9031 (`62eae1535f`, rebased over 151 develop commits): internal LOB conflict resolution and the merge with #8493 verified, no confirmed P0-P2 defects, one new latent P3 (marked VARBIT form), one unit-test failure shown to be pre-existing, TC branches behind develop | 2026-12-16 | 2026-12-16 | `cubrid-code-review` delta review after the rebase over internal LOB |
