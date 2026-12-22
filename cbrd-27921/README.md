# CBRD-27921

CDC and flashback reported a user INSERT that the client flushes at commit as an insert made by a trigger.

Related PRs: [CUBRID/cubrid#8973](https://github.com/CUBRID/cubrid/pull/8973) (engine fix), CUBRID/cubrid-testcases-private-ex#5480 (shell TC `cbrd_27921`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr5480-rereview.md](pr5480-rereview.md) | Re-review of TC PR #5480 at head `475ccb583`: earlier notes, runs without the fix, extraction-timeout probe | 2026-12-22 | 2026-12-22 | Decide whether the approval still holds after the follow-up commit |
| [pr8973-review.md](pr8973-review.md) | Review of engine PR #8973 at `81480b5833` and TC PR #5480 at `72d1b22c6` | 2026-12-08 | 2026-12-16 | First review of the fix and its TC |
