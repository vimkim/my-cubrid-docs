# Coverage: review of CUBRID/cubrid#9025 and CUBRID/cubrid-testcases-private-ex#5549

The reviewed pair is engine `8196f6307f51…`→`b80e9c67fb0eade11bf74245fe4ea49740c06c31` and TC `9ea3b09103fa…`→`b98b5e859405ab17d49265b7d6e397ec310a3627`. The findings and the evidence behind them are in [pr-9025-review.md](pr-9025-review.md).

## Changed paths

| Path / hunk | Primary owner | Invariant | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/storage/page_buffer.c`: `pgbuf_flush_victim_candidates` header comment (L4348-4352) | systems/storage | The comment matches the behavior | Source | Accurate | none |
| same: new locals `first_error`, `num_failed_candidates` | systems/storage | Present and used in every build mode | Source, debug build with no new warning | OK | none |
| same: loop body (L4580-4605): count fix, error kept, `goto end` removed | both engine reviewers (shared Q1) + coordinator | SF1-SF6: lock release, BCB state restore, neighbor scratch reset, WAL, counting, repeat path | Source L3 (both reviewers); debug TC replay and two-failure probe L4 | Safe; P3 notes E-N1, E-N2 | none blocking |
| same: end-of-round debug log (L4652-4664) | systems/storage | Format types | Source | OK. Existing UINT64-with-`%d` issue noted as P-4 | none |
| same: `return first_error` (L4670) | concurrency/recovery | Callers ignore the return value | Complete caller list (12614, 18256) | Behavior unchanged | none |
| `shell/_06_issues/_26_2h/cbrd_28529/cases/cbrd_28529.sh` (new) | TC reviewer + coordinator | Follows the rulebook; injection is valid; the oracle fails without the fix and passes with it; cleanup | Rulebook read, source cross-check, CI PASS at the exact pair, local OK 3/3 | Valid; P3 notes T-N1 to T-N5 | Rename the PR title before merge (T-N1) |

## Cross-domain and outside-the-diff items

| Item | Owner | Result |
|---|---|---|
| Checkpoint wait on `is_flushing_victims` (at most about 1.5 s) during longer failing rounds | concurrency/recovery | Bounded. The PR's Remarks already say so |
| Threads waiting for direct victims, `flushed_bcbs` queue | concurrency/recovery | No new interleaving (SF8) |
| DWB path (`dwb_add_page`, `dwb_flush_block`) and the PR's scope claim | systems/storage | Correct for SERVER_MODE with the DWB flush daemon. SA, DWB-off and temp-volume cases are covered by the PR text |
| TDE and DWB-slot failures that leave BCBs FLUSHING (CBRD-27262) | both | Existed before the PR; the set of stuck BCBs is the same and is reached sooner (P-3) |
| Checkpoint redo LSA versus a failed in-flight write | concurrency/recovery | Existed before the PR. Risk P-1, already tracked as [CBRD-28527](https://jira.cubrid.org/browse/CBRD-28527) |
| HA and replication | concurrency/recovery | Not applicable: no log record or LSA change (SF10) |
| Static analysis | coordinator | 0 new findings |

## Shared challenge question

**Q1:** after a failed flush of candidate i, is it safe to go on with candidates i+1 to n? That means no BCB mutex leak, no BCB stuck in FLUSHING because of the change, no stale scratch state, no WAL violation and no new assertion, including when the failed page comes up again later in the round. Is `total_flushed_count` correct?

| Reviewer | Model | Independent answer |
|---|---|---|
| concurrency/recovery | opus | Yes (L3). Facts S1-S10. |
| systems/storage | sonnet | Yes (L3). Facts F1-F9. Notes the single-page out-parameter reliance (E-N2). |
| coordinator | – | L4 on the debug build. TC replay OK 3/3; probe with two failing pages in each of 117 rounds OK 4/4. Restart read-back and `checkdb` rc 0. |

Minor disagreement: whether a candidate can appear twice in one round's list.
- The opus reviewer: possible, because each LRU list is locked separately.
- The sonnet reviewer: each BCB is in one list, so it can come back only as a neighbor.

Both agree that meeting the page again is harmless: it is tried again from a consistent state.

## Not applicable

- **HA reviewer seat:** not launched. The change creates no log records and touches no replication, on-disk or protocol state (SF10).
