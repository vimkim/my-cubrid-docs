# CBRD-27921

CDC and flashback extracted a user INSERT that the client flushes after assigning permanent OIDs (OID reservation, then UPDATE) as an insert by trigger (`dml_type 3`) instead of an insert (`dml_type 0`), and a debug server stopped on an assert.

Related PRs: [CUBRID/cubrid#8973](https://github.com/CUBRID/cubrid/pull/8973) (engine), CUBRID/cubrid-testcases-private-ex#5480 (shell TC `cbrd_27921`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr5480-rereview.md](pr5480-rereview.md) | Re-review of TC PR #5480 at head `475ccb583`: earlier notes, runs without the fix, extraction-timeout probe | 2026-12-22 | 2026-12-22 | Decide whether the approval still holds after the follow-up commit |
| [pr8973-review.md](pr8973-review.md) | Code review of PR #8973 at head `81480b5` and TC PR #5480 at `72d1b22`: safety facts, trigger-mark reliability, CI/TC evidence, non-blocking TC items | 2026-12-08 | 2026-12-16 | Decide whether to approve PR #8973 and TC PR #5480 |
