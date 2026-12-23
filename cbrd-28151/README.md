# CBRD-28151

[CBRD-28151](https://jira.cubrid.org/browse/CBRD-28151): a failed commit of the apply info must not stop `applylogdb`, and a retire must do no database work. Engine PR: [CUBRID/cubrid#9455](https://github.com/CUBRID/cubrid/pull/9455). Follow-up of [CUBRID/cubrid#8052](https://github.com/CUBRID/cubrid/pull/8052).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | PR body of CUBRID/cubrid#9455 | 2026-12-23 | 2026-12-23 | cubrid-pr-create draft |
| [pr-context.md](pr-context.md) | Source, target, verification and static-check record of the PR | 2026-12-23 | 2026-12-23 | Resume metadata for the PR |
| [code-review-pr9455-f6b5bbd9cf.md](code-review-pr9455-f6b5bbd9cf.md) | Code review of PR #9455 at `f6b5bbd9cf`: no blocking defect, one P3 on the parallel apply statistics | 2026-12-23 | 2026-12-23 | Record the review evidence and non-blocking notes |
| [code-review-pr9455-97fa6a6920.md](code-review-pr9455-97fa6a6920.md) | Cleanup verification of PR #9455 at `97fa6a6920`: no finding; one older defect in `la_delay_replica ()` | 2026-12-23 | 2026-12-23 | Confirm that the minor items of the first review are fixed |
| [ci-analysis.md](ci-analysis.md) | CI warning report of PR #9455 at `97fa6a6920`, run 51296321986: 2 shell failures with symptoms of CBRD-28420 and CBRD-28871; `test_sql` evidence not validated | 2026-12-23 | 2026-12-23 | Record the CI evidence and its limits |
