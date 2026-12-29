# CBRD-26232

Temporary-page OS writeback, [PR 8547](https://github.com/CUBRID/cubrid/pull/8547).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review.md](code-review.md) | Confirmed request-flag race, inherited configuration result, verification and risks | 2026-11-17 | 2026-11-17 | Review PR 8547 at head 02bebe817909 |
| [coverage.md](coverage.md) | Changed-path ownership, independent shutdown challenge and gaps | 2026-11-17 | 2026-11-17 | Make review limits auditable |
| [handoff.md](handoff.md) | Checks required after correction and before merge | 2026-11-17 | 2026-11-17 | Preserve unfinished verification |
| [tc-4921-review.md](tc-4921-review.md) | Review of private TC PR 4921 (paramdump answers and `shell_perf` `cbrd_26232`): develop conflict in five `cbrd_26111` answers, detection rate, proposed GitHub review | 2026-12-02 | 2026-12-02 | Review TC PR 4921 at head e0a0155463f1 |
| [tc-4921-rereview.md](tc-4921-rereview.md) | Delta re-review of TC PR 4921: earlier findings resolved, new develop conflict with `max_prepared_transactions` (CBRD-27240, engine #8886 unmerged), PR title rename, proposed GitHub review | 2026-12-03 | 2026-12-03 | Re-review TC PR 4921 at head 0276b1d60075 |
| [tc-4921-rereview-2.md](tc-4921-rereview-2.md) | Second delta re-review of TC PR 4921: `max_prepared_transactions` order resolved against engine head `ce08bee8` (#8886 merged), title fixed, no findings, `APPROVE` | 2026-12-11 | 2026-12-11 | Re-review TC PR 4921 at head 985eb3859c7a |
| [code-review-rereview.md](code-review-rereview.md) | Re-review at head `335ebc106e30`: F1 TSan pass, CDC shutdown (`CBRD-28307`) and volume cache cleared, `1G` 4K/16K startup and `INT_MAX` bounds verified, non-blocking P3 `INT_MAX` counter wrap (`F2`), `APPROVE` | 2026-12-28 | 2026-12-28 | Re-review PR 8547 at head 335ebc106e30 |
| [coverage-rereview.md](coverage-rereview.md) | Re-review coverage, shared `INT_MAX` challenge, N/A proofs, and executed probes at head `335ebc106e30` | 2026-12-28 | 2026-12-28 | Make re-review scope and verification auditable |
| [tc-4921-rereview-3.md](tc-4921-rereview-3.md) | Third delta re-review of TC PR 4921: `temp_dirty_max.c` (`/proc/self/smaps`), standalone mode, debug coverage, `check_sampler`, `cbrd_26111` parameter order against engine head `d9c40f896e62`, XFS probe, no blocking defects, `APPROVE` | 2026-12-29 | 2026-12-29 | Re-review TC PR 4921 at head 23ee073f79c2 |

The report links [request-race.py](request-race.py), the supporting production-source reproducer for F1.
