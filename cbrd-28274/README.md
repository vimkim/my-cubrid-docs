# CBRD-28274

Partition redistribution (REORGANIZE, COALESCE, REMOVE PARTITIONING) after ADD/DROP COLUMN moves rows of an older representation with the wrong layout on release/11.4.

- JIRA: <https://jira.cubrid.org/browse/CBRD-28274>
- Engine PR: [CUBRID/cubrid#8690](https://github.com/CUBRID/cubrid/pull/8690) (release/11.4, hornetmj)
- TC PRs: [cubrid-testcases#4397](https://github.com/CUBRID/cubrid-testcases/pull/4397) (release/11.4), [#4371](https://github.com/CUBRID/cubrid-testcases/pull/4371) (develop), [#4387](https://github.com/CUBRID/cubrid-testcases/pull/4387) (closed, duplicate of #4371), [cubrid-testcases-private-ex#5201](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5201) (release/11.4 shell, crash restart)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-8690-review.md](pr-8690-review.md) | Code review of #8690 at `46e71173c0` with TC PR analysis: crash-redo finding F1, safety facts, backport comparison with develop, verification | 2026-11-26 | 2026-11-26 | Record the review evidence and verdict |
| [pr-8690-delta-review.md](pr-8690-delta-review.md) | Delta re-review of #8690 at `182431bea7`: F1 fix, INSID flag clearing, CBRD-28107 delid fix on release/11.4, crash-restart and TC verification, APPROVE verdict | 2026-11-27 | 2026-11-27 | Record the re-review evidence and verdict after the author's fix |
| [tc-4397-review.md](tc-4397-review.md) | Review of release/11.4 SQL TC #4397 at `d44208d080`: `_26_2h` folder fit, develop parity, answer arithmetic, NOK on pre-fix / OK on #8690 head, APPROVE verdict | 2026-11-30 | 2026-11-30 | Record the TC review evidence and verdict |
| [tc-4371-review.md](tc-4371-review.md) | Review of develop SQL TC #4371 at `d617cfb8ca`: delta since `f286f3aa78` (incompressible `src` values so Case 8/9 rows reach OOS on develop, Case 8 UPDATE check), answer arithmetic, byte parity with #4397 `ffa19cf19`, APPROVE verdict | 2026-12-02 | 2026-12-02 | Record the TC review evidence and verdict |
| [r2-d2b-verification.md](r2-d2b-verification.md) | Verification of review leftovers R-2 (develop `heap_prepare_oos_record` keeps `REC_BIGONE` DELID/INSID flags on a shrunk row → crash redo assert / garbage DELID) and D-2b (redo INSID → checkdb not vacuumed) on develop `09a34bf50c` and release/11.4 `d2048f7c`; evidence in [wt1109-evidence/](wt1109-evidence/) | 2026-12-03 | 2026-12-03 | Settle the unverified risks for work item #1109 and decide on a JIRA issue |
| [cbrd-27924-comment.md](cbrd-27924-comment.md) | Korean comment body posted to CBRD-27924: R-2 folded into CBRD-27924 (SA compactdb user `REC_BIGONE` is its only precondition), symptoms, fix precedents, PR #8845 check | 2026-12-03 | 2026-12-03 | Owner decided to fold R-2 into CBRD-27924 instead of a new issue |
| [cbrd-28463-comment.md](cbrd-28463-comment.md) | Korean comment body posted to CBRD-28463: 11.4 re-repro and the develop compactdb path | 2026-12-03 | 2026-12-03 | D-2b duplicates CBRD-28463; its develop statement needed the new evidence |
| [tc-5201-review.md](tc-5201-review.md) | Review of release/11.4 shell TC private-ex#5201 at `765f81ad27`: coverage of F1 and P-1 crash-redo paths, kill/restart timing, verdict discrimination, rulebook conventions, APPROVE verdict | 2026-12-02 | 2026-12-02 | Record the TC review evidence and verdict |
