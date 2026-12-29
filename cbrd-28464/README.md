# CBRD-28464

Keep a connection until its running requests end, so a late (CDC) request does not release a packet into a reused connection (`DMRBMemoryPool::restore` assert).

Last modified: 2026-12-29, Asia/Seoul.

- Engine PR: [CUBRID/cubrid#8850](https://github.com/CUBRID/cubrid/pull/8850) (author hornetmj)
- TC PR: CUBRID/cubrid-testcases-private-ex#5289 (`tc/pr-8850`, new shell TC `cbrd_28464`)
- Latest TC review: [code-review-tc5289-d4bdf9a/report.md](code-review-tc5289-d4bdf9a/report.md) (TC `d4bdf9a297a8`)
- Latest engine review: [code-review-pr8850-a7cc101/report.md](code-review-pr8850-a7cc101/report.md) (engine `a7cc101379e8`)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-tc5289-d4bdf9a/report.md](code-review-tc5289-d4bdf9a/report.md) | Re-review of TC #5289 at d4bdf9a297a8: local runs with and without the engine fix, SIGALRM timing, `-4` count, two non-blocking notes | 2026-12-29 | 2026-12-29 | Record the evidence behind the TC approval |
| [code-review-tc5289-d4bdf9a/coverage.md](code-review-tc5289-d4bdf9a/coverage.md) | Per-path and per-invariant coverage for the TC re-review | 2026-12-29 | 2026-12-29 | Show what was checked and what was not run |
| [code-review-pr8850-a7cc101/report.md](code-review-pr8850-a7cc101/report.md) | Re-review of #8850 at a7cc101379e8 (base 6a31cab206a2): zero hunk delta, #9405 conflict resolution in cdc_make_loginfo, #8705 eager-receive interaction, static check, and CI triage | 2026-12-28 | 2026-12-28 | Record the evidence behind the a7cc101379e8 re-review |
| [code-review-pr8850-a7cc101/coverage.md](code-review-pr8850-a7cc101/coverage.md) | Per-path and cross-domain coverage for the a7cc101379e8 re-review | 2026-12-28 | 2026-12-28 | Show what was checked and what was skipped |
| [code-review-pr8850-a7cc101/manifest.md](code-review-pr8850-a7cc101/manifest.md) | Pinned SHAs, patch hash, static check, and budget for the a7cc101379e8 re-review | 2026-12-28 | 2026-12-28 | Make the re-review reproducible |
| [code-review-pr8850-b12b92e/report.md](code-review-pr8850-b12b92e/report.md) | Re-review of #8850 at b12b92e33cd5 and TC #5289 at fc7ecc5af891: previous notes resolved, develop-merge impact, whether the TC reaches the reported race, TC rulebook conformance (TR-1..TR-7) | 2026-12-03 | 2026-12-03 | Record the evidence behind the re-review drafts |
| [code-review-pr8850-b12b92e/coverage.md](code-review-pr8850-b12b92e/coverage.md) | Delta coverage per path and invariant for the re-review | 2026-12-03 | 2026-12-03 | Show what the re-review checked and what it did not run |
| [code-review-pr8850-b12b92e/manifest.md](code-review-pr8850-b12b92e/manifest.md) | Pinned engine and TC SHAs, patch hashes, budget for the re-review | 2026-12-03 | 2026-12-03 | Make the re-review reproducible |
| [code-review-pr8850-647a0db/report.md](code-review-pr8850-647a0db/report.md) | Code review of #8850 at 647a0db69ea0 and TC #5289 at d10870c4144c: verdicts, safety facts, non-blocking notes, unverified risk, CI evidence | 2026-12-02 | 2026-12-02 | Record the evidence behind the posted PR review |
| [code-review-pr8850-647a0db/coverage.md](code-review-pr8850-647a0db/coverage.md) | Per-path and per-invariant review coverage, shared challenge question | 2026-12-02 | 2026-12-02 | Show what each reviewer checked |
| [code-review-pr8850-647a0db/manifest.md](code-review-pr8850-647a0db/manifest.md) | Pinned SHAs, budget, reviewer seats | 2026-12-02 | 2026-12-02 | Make the review reproducible |
| [code-review-pr8850-647a0db/reviewers/concurrency.md](code-review-pr8850-647a0db/reviewers/concurrency.md) | Concurrency reviewer report (close/free/reuse lifecycle, lost wake-up, shutdown, CDC waits) | 2026-12-02 | 2026-12-02 | Retain the specialist's source argument |
| [code-review-pr8850-647a0db/reviewers/systems-cdc.md](code-review-pr8850-647a0db/reviewers/systems-cdc.md) | Systems and CDC reviewer report (cdc_make_loginfo caller trace, compile variants, assert) | 2026-12-02 | 2026-12-02 | Retain the specialist's source argument |
| [code-review-pr8850-647a0db/reviewers/tc-5289.md](code-review-pr8850-647a0db/reviewers/tc-5289.md) | TC #5289 review (what it checks, base/head discrimination, CTP conventions, nits) | 2026-12-02 | 2026-12-02 | Retain the TC review argument |
