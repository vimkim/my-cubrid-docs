# CBRD-28462

`dwb_create_internal ()` computed the DWB block log2 page count with a float logarithm, which truncates log2 (8192) to 12. With 4K pages, `double_write_buffer_size=32M` and `double_write_buffer_blocks=1`, slots 4096..8191 mapped to a nonexistent block 1 (out-of-bounds; debug assert in `dwb_acquire_next_slot`). The PR uses `bit32_count_trailing_zeros` instead.

- Engine PR: [CUBRID/cubrid#8805](https://github.com/CUBRID/cubrid/pull/8805) (author hornetmj)
- TC PR: [CUBRID/cubrid-testcases-private-ex#5233](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5233)
- Related: CBRD-28308

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8805-fa0cdaa/report.md](code-review-pr8805-fa0cdaa/report.md) | Code review of PR #8805 at head fa0cdaa520: verdict no-confirmed-findings, safety facts | 2026-12-02 | 2026-12-02 | Requested review of the DWB log2 fix |
| [code-review-pr8805-fa0cdaa/coverage.md](code-review-pr8805-fa0cdaa/coverage.md) | Coverage table per path and invariant | 2026-12-02 | 2026-12-02 | Review coverage record |
| [code-review-pr8805-fa0cdaa/manifest.md](code-review-pr8805-fa0cdaa/manifest.md) | Pinned SHAs, budget, agents | 2026-12-02 | 2026-12-02 | Review identity record |
| [code-review-pr8805-fa0cdaa/reviewers/r1-systems-storage-recovery.md](code-review-pr8805-fa0cdaa/reviewers/r1-systems-storage-recovery.md) | Systems, storage and recovery reviewer report (sonnet, condensed) | 2026-12-02 | 2026-12-02 | Reviewer evidence |
| [code-review-pr8805-fa0cdaa/evidence/float_log2_probe.cpp](code-review-pr8805-fa0cdaa/evidence/float_log2_probe.cpp) | Probe comparing the float log2 with the exact value for 2^0..2^24 | 2026-12-02 | 2026-12-02 | Root-cause replay |
| [code-review-pr8805-fa0cdaa/evidence/float_log2_probe.out](code-review-pr8805-fa0cdaa/evidence/float_log2_probe.out) | Probe output (g++ 11.5, -O0/-O2) | 2026-12-02 | 2026-12-02 | Root-cause replay |
| [code-review-pr8805-fa0cdaa/tc-5233-review.md](code-review-pr8805-fa0cdaa/tc-5233-review.md) | Light review of TC PR private-ex#5233 at c10bfdfd40 | 2026-12-02 | 2026-12-02 | Companion TC review |
| [tc-review-pr5233-646b78d/report.md](tc-review-pr5233-646b78d/report.md) | Delta review of TC PR private-ex#5233 at 646b78d213: the count(*) check fix, csql replay, verdict no-confirmed-findings | 2026-12-10 | 2026-12-10 | Re-review after the TC head moved from c10bfdfd40 |
