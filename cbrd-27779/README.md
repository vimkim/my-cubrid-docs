# CBRD-27779: CDC rejects the end-of-log LSA with -5 after a reconnect during backup

- Issue: [CBRD-27779](http://jira.cubrid.org/browse/CBRD-27779)
- Related PRs:
  - [CUBRID/cubrid#8806](https://github.com/CUBRID/cubrid/pull/8806) (author hornetmj)
  - TC PR [CUBRID/cubrid-testcases-private-ex#5234](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5234)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-8806-review.md](pr-8806-review.md) | Code review of PR #8806 at head `fb557da3ba`: verdict no confirmed findings, P3 comment note O1 (HA LOG_CS demote), safety facts, gdb probe of the `at_end` branch | 2026-12-10 | 2026-12-10 | First review requested from vimkim |
| [tc-pr-5234-review.md](tc-pr-5234-review.md) | Review of TC PR #5234 at head `2a6aaa7257`: focused native run OK, non-blocking rulebook notes T1–T6 (placement, `hostname -I`, no bug path, stray client `.err`) | 2026-12-10 | 2026-12-10 | First review requested from vimkim |
| [pr-8806-delta-review.md](pr-8806-delta-review.md) | Delta re-review of PR #8806 at head `203add6c17`: only the nxio_lsa comment changed (74e3d662) and it is correct; no confirmed findings; P3 note N1 on the PR description | 2026-12-14 | 2026-12-14 | Re-requested review after APPROVE at fb557da3 |
| [tc-pr-5234-delta-review.md](tc-pr-5234-delta-review.md) | Delta re-review of TC PR #5234 at head `36478ffb13`: move to `_40_guava`, `localhost`, client log cleanup; no confirmed findings | 2026-12-14 | 2026-12-14 | Re-requested review after APPROVE at 2a6aaa72 |
| [delta-review-reviewer-203add6c.md](delta-review-reviewer-203add6c.md) | Reviewer report (sonnet) for both delta reviews | 2026-12-14 | 2026-12-14 | Reviewer evidence |
