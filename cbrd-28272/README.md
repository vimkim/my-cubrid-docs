# CBRD-28272

NEXT VALUE and the CACHE write-back of a serial whose `_db_serial` row was relocated wrote the whole row over the home slot, which holds only the relocation link. This corrupted the serial heap: serials vanished from heap scans and checkdb failed. The fix writes such a row in its forward slot. Client full-row writes (ALTER SERIAL) on a relocated row now also keep the issued value and log a one-slot logical undo with the record type.

- Engine PR: [CUBRID/cubrid#8979](https://github.com/CUBRID/cubrid/pull/8979) (author hornetmj)
- TC PR: [CUBRID/cubrid-testcases-private-ex#5487](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5487) (`tc/pr-8979`)
- Related: CBRD-28271 (no room in home), CBRD-28741 (writes that move the row), CBRD-28801 (no fallback when a NEXT VALUE row does not fit)

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr8979-23775ba/report.md](code-review-pr8979-23775ba/report.md) | Code review of engine #8979 at 23775ba7320f and TC #5487 at 0e3d9ec3805a: both no-confirmed-findings, safety facts, SQ1/SQ2, pre-existing risk R1, P3 notes, deferred runtime checks | 2026-12-11 | 2026-12-11 | Requested review (Batch 5 Unit 14) |
| [code-review-pr8979-23775ba/coverage.md](code-review-pr8979-23775ba/coverage.md) | Coverage table per path and invariant | 2026-12-11 | 2026-12-11 | Review coverage record |
| [code-review-pr8979-23775ba/manifest.md](code-review-pr8979-23775ba/manifest.md) | Pinned SHAs, budget, agents, restart record | 2026-12-11 | 2026-12-11 | Review identity record |
| [code-review-pr8979-23775ba/reviewers/systems-storage.md](code-review-pr8979-23775ba/reviewers/systems-storage.md) | Systems/storage reviewer report (sonnet) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8979-23775ba/reviewers/concurrency.md](code-review-pr8979-23775ba/reviewers/concurrency.md) | Concurrency reviewer report (opus) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8979-23775ba/reviewers/recovery.md](code-review-pr8979-23775ba/reviewers/recovery.md) | Recovery reviewer report (opus) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8979-23775ba/reviewers/ha-tc.md](code-review-pr8979-23775ba/reviewers/ha-tc.md) | HA and TC reviewer report (sonnet) | 2026-12-11 | 2026-12-11 | Reviewer evidence |
| [code-review-pr8979-1037c6d/report.md](code-review-pr8979-1037c6d/report.md) | Delta re-review of engine #8979 at 1037c6d97add (commit 80e40fa4 refuses a serial row read whose pages an older-representation lookup unfixed): no-confirmed-findings, safety facts F1-F8, P3 notes D1-D3 | 2026-12-14 | 2026-12-14 | Re-requested review after APPROVE at 23775ba7 |
| [code-review-pr8979-1037c6d/coverage.md](code-review-pr8979-1037c6d/coverage.md) | Coverage table of the delta review | 2026-12-14 | 2026-12-14 | Review coverage record |
| [code-review-pr8979-1037c6d/manifest.md](code-review-pr8979-1037c6d/manifest.md) | Pinned SHAs of the delta review | 2026-12-14 | 2026-12-14 | Review identity record |
| [code-review-pr8979-1037c6d/reviewers/combined.md](code-review-pr8979-1037c6d/reviewers/combined.md) | Combined systems/concurrency/storage/recovery reviewer report (opus) | 2026-12-14 | 2026-12-14 | Reviewer evidence |
