# CBRD-28389

`pgbuf_discard_page ()` set `waiter_exists` while it only waited for an in-flight flush (`PGBUF_LATCH_FLUSH`), so the BCB could reach the invalid list with a stale latch-waiter bit. The PR removes that set, matching the CBRD-27970 convention that flush waiters do not set the bit.

- Engine PR: [CUBRID/cubrid#8846](https://github.com/CUBRID/cubrid/pull/8846) (author hornetmj)
- Related: CBRD-27151, CBRD-27970, CBRD-27084, CBRD-28379 ([cbrd-28379](../cbrd-28379/README.md))

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8846-0dd5971/report.md](code-review-pr8846-0dd5971/report.md) | Code review of PR #8846 at head 0dd59712ff: verdict no-confirmed-findings, safety facts, pre-existing risks | 2026-12-02 | 2026-12-02 | Requested review of the discard waiter-bit fix |
| [code-review-pr8846-0dd5971/coverage.md](code-review-pr8846-0dd5971/coverage.md) | Coverage table per path and invariant | 2026-12-02 | 2026-12-02 | Review coverage record |
| [code-review-pr8846-0dd5971/manifest.md](code-review-pr8846-0dd5971/manifest.md) | Pinned SHAs, budget, agents | 2026-12-02 | 2026-12-02 | Review identity record |
| [code-review-pr8846-0dd5971/reviewers/r1-concurrency.md](code-review-pr8846-0dd5971/reviewers/r1-concurrency.md) | Concurrency reviewer report (opus) | 2026-12-02 | 2026-12-02 | Reviewer evidence |
| [code-review-pr8846-0dd5971/reviewers/r2-systems-storage-recovery-ha.md](code-review-pr8846-0dd5971/reviewers/r2-systems-storage-recovery-ha.md) | Systems, storage, recovery and HA reviewer report (sonnet) | 2026-12-02 | 2026-12-02 | Reviewer evidence |
