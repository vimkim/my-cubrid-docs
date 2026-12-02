# CBRD-27924

Apply OOS placement to the rows that standalone compactdb (`compactdb -S`) rewrites. Related PR: [CUBRID/cubrid#8845](https://github.com/CUBRID/cubrid/pull/8845).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Korean PR description for #8845 | 2026-11-30 | 2026-11-30 | Prepare the Draft PR body |
| [pr-context.md](pr-context.md) | Implementation context and reviewer decisions for #8845 | 2026-11-30 | 2026-11-30 | Record the PR's design decisions |
| [code-review-pr8845-e6cea52/report.md](code-review-pr8845-e6cea52/report.md) | Self-review of #8845 at `e6cea5272c`: verdict, findings, replays | 2026-11-30 | 2026-11-30 | cubrid-pr-flow review gate, attempt 1 |
| [code-review-pr8845-24d9de4/report.md](code-review-pr8845-24d9de4/report.md) | Self-review of #8845 at `24d9de4fde`: fixes of F1–F4 verified, per-row system operation fault-injection and restart evidence | 2026-12-01 | 2026-12-01 | cubrid-pr-flow review gate, attempt 2 |
| [code-review-pr8845-2ce36e1/report.md](code-review-pr8845-2ce36e1/report.md) | Minor-verification review of #8845 at `2ce36e1707`: sysop-level assert and develop merge checked, attempt-2 probes replayed | 2026-12-01 | 2026-12-01 | cubrid-pr-flow Option-A verification round |
| [code-review-pr8845-495191f/report.md](code-review-pr8845-495191f/report.md) | Self-review of #8845 at `495191f6e1`: human-review fixes verified; F1 [P2] pass 3 reclaims dropped-class files after a rejected row (head vs base replay) | 2026-12-02 | 2026-12-02 | cubrid-pr-flow review gate after the H2SU fix commit |
| [code-review-pr8845-57c6925/report.md](code-review-pr8845-57c6925/report.md) | Self-review of #8845 at `57c6925c23`: F1 fix verified (head vs previous head replay), CBRD-28012 OOS reclaim interaction crash-tested; no confirmed findings; PE5 `compactdb_page_reclaim_only` crash (pre-existing) | 2026-12-02 | 2026-12-02 | cubrid-pr-flow review gate after the F1 fix commit |
| [ci-analysis.md](ci-analysis.md) | Warning-mode CI analysis of #8845 at `57c6925c23` (run 46894480396): 2 develop-wide shell TC failures (`cbrd_27139`, `cbrd_28270`), `test_sql` collection integrity gap, baseline unavailable | 2026-12-03 | 2026-12-03 | cubrid-ci-watch request 181 failure analysis |
| [preexisting-issues/README.md](preexisting-issues/README.md) | Korean JIRA bodies for pre-existing defects PE1 (SHARED/CLASS ATTRIBUTE references, [CBRD-28599](https://jira.cubrid.org/browse/CBRD-28599)), PE3 (catalog_class.c:3375 assert, [CBRD-28600](https://jira.cubrid.org/browse/CBRD-28600)), PE5 (`compactdb_page_reclaim_only` SIGSEGV, [CBRD-28601](https://jira.cubrid.org/browse/CBRD-28601)), with release/debug replays on develop `09a34bf50c`/`7249e2e4b4` and duplicate checks | 2026-12-03 | 2026-12-03 | work item 1173: report out-of-scope defects found in the #8845 reviews |
