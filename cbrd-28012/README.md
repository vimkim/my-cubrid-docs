# CBRD-28012

Non-MVCC heap UPDATE/DELETE recorded its OOS reclaim intent while it held heap data pages and waited for the heap header latch. The fix records the heap file and resolves the OOS file at commit.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | PR description for the CUBRID/cubrid draft PR | 2026-11-30 | 2026-11-30 | Body uploaded to the PR |
| [pr-context.md](pr-context.md) | Source commit, target, authorization, static check, verification evidence and publication results (PR #8841) | 2026-11-30 | 2026-11-30 | Resume and audit metadata for the PR body |
