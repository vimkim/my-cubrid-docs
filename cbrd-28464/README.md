# CBRD-28464

Keep a connection until its running requests end, so a late (CDC) request does not release a packet into a reused connection (`DMRBMemoryPool::restore` assert).

Last modified: 2026-12-03, Asia/Seoul.

- Engine PR: [CUBRID/cubrid#8850](https://github.com/CUBRID/cubrid/pull/8850) (author hornetmj)
- TC PR: CUBRID/cubrid-testcases-private-ex#5289 (`tc/pr-8850`, new shell TC `cbrd_28464`)
- Latest review: [code-review-pr8850-b12b92e/report.md](code-review-pr8850-b12b92e/report.md) (engine `b12b92e33cd5`, TC `fc7ecc5af891`)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8850-b12b92e/report.md](code-review-pr8850-b12b92e/report.md) | Re-review of #8850 at b12b92e33cd5 and TC #5289 at fc7ecc5af891: previous notes resolved, develop-merge impact, whether the TC reaches the reported race, TC rulebook conformance (TR-1..TR-7) | 2026-12-03 | 2026-12-03 | Record the evidence behind the re-review drafts |
| [code-review-pr8850-b12b92e/coverage.md](code-review-pr8850-b12b92e/coverage.md) | Delta coverage per path and invariant for the re-review | 2026-12-03 | 2026-12-03 | Show what the re-review checked and what it did not run |
| [code-review-pr8850-b12b92e/manifest.md](code-review-pr8850-b12b92e/manifest.md) | Pinned engine and TC SHAs, patch hashes, budget for the re-review | 2026-12-03 | 2026-12-03 | Make the re-review reproducible |
| [code-review-pr8850-647a0db/report.md](code-review-pr8850-647a0db/report.md) | Code review of #8850 at 647a0db69ea0 and TC #5289 at d10870c4144c: verdicts, safety facts, non-blocking notes, unverified risk, CI evidence | 2026-12-02 | 2026-12-02 | Record the evidence behind the posted PR review |
| [code-review-pr8850-647a0db/coverage.md](code-review-pr8850-647a0db/coverage.md) | Per-path and per-invariant review coverage, shared challenge question | 2026-12-02 | 2026-12-02 | Show what each reviewer checked |
| [code-review-pr8850-647a0db/manifest.md](code-review-pr8850-647a0db/manifest.md) | Pinned SHAs, budget, reviewer seats | 2026-12-02 | 2026-12-02 | Make the review reproducible |
| [code-review-pr8850-647a0db/reviewers/concurrency.md](code-review-pr8850-647a0db/reviewers/concurrency.md) | Concurrency reviewer report (close/free/reuse lifecycle, lost wake-up, shutdown, CDC waits) | 2026-12-02 | 2026-12-02 | Retain the specialist's source argument |
| [code-review-pr8850-647a0db/reviewers/systems-cdc.md](code-review-pr8850-647a0db/reviewers/systems-cdc.md) | Systems and CDC reviewer report (cdc_make_loginfo caller trace, compile variants, assert) | 2026-12-02 | 2026-12-02 | Retain the specialist's source argument |
| [code-review-pr8850-647a0db/reviewers/tc-5289.md](code-review-pr8850-647a0db/reviewers/tc-5289.md) | TC #5289 review (what it checks, base/head discrimination, CTP conventions, nits) | 2026-12-02 | 2026-12-02 | Retain the TC review argument |
