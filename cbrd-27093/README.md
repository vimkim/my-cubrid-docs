# CBRD-27093

With `double_write_buffer_size=0` the engine never synced the permanent volumes at a checkpoint and on several other paths.

Related PRs: [CUBRID/cubrid#7521](https://github.com/CUBRID/cubrid/pull/7521) (engine fix), CUBRID/cubrid-testcases-private-ex#3929 (first shell TC), CUBRID/cubrid-testcases-private-ex#5794 (TC extended to 16 cases).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [tc-pr5794-rereview-2.md](tc-pr5794-rereview-2.md) | Second re-review of TC PR #5794 at head `322f32e`: T5–T7 resolved, 16/16 OK on develop `bcb3b04` debug and release | 2026-12-29 | 2026-12-29 | Verify T5–T7 fixes and decide whether to approve TC PR #5794 |
| [tc-pr5794-rereview.md](tc-pr5794-rereview.md) | Re-review of TC PR #5794 at head `af15314`: case12 fails since CBRD-29158, the first findings are resolved, what each of the 16 cases detects | 2026-12-22 | 2026-12-22 | Decide whether to approve TC PR #5794 after its fixes |
| [tc-pr5794-review.md](tc-pr5794-review.md) | Review of TC PR #5794 at head `97b002e`: the case8 restart race, what each case detects with single syncs switched off, rulebook check | 2026-12-16 | 2026-12-16 | Decide whether to approve TC PR #5794 |
| [CBRD-27093-dwb-off-checkpoint-fsync-missing.md](CBRD-27093-dwb-off-checkpoint-fsync-missing.md) | Analysis of the missing fsync with the DWB off | 2026-07-21 | 2026-07-23 | Explain the defect |
| [CBRD-27093-checkpoint-fsync-fallback_85b6b57_codex.md](CBRD-27093-checkpoint-fsync-fallback_85b6b57_codex.md) | Notes on the fix at `85b6b57` | 2026-07-23 | 2026-07-23 | Review the fix |
| [QnA.md](QnA.md) | Questions and answers about the defect and the fix | 2026-07-23 | 2026-07-23 | Support the review of the fix |
| [reproduction-results.md](reproduction-results.md) | Results of the reproduction script `how-to-reproduce.sh` | 2026-07-23 | 2026-07-23 | Record the reproduction |
| [CBRD-27093-testcase-pr-3929-review_a8d61f2_codex.md](CBRD-27093-testcase-pr-3929-review_a8d61f2_codex.md) | Review of TC PR #3929 at `a8d61f2` | 2026-08-26 | 2026-08-26 | Judge the first version of the TC |
