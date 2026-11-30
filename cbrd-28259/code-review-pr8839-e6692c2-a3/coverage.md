# Coverage: PR #8839 at head `e6692c2d05` (attempt 3)

Snapshot:
- base and merge base `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`
- previous head `3480a79914409749eaa9c6e1e9f022042d638fa3`
- head `e6692c2d0542d0594a584a7bc6568d4d794bb0d4`

| Path / hunk | Invariant | Primary owner | Secondary | Evidence | Result | Remaining action |
|---|---|---|---|---|---|---|
| `load_server_loader.cpp:1004-1008` routing | Every load that can raise a filtered error during insert goes per-row; loads without an error control file keep the batch path | Both (**shared question**) | | Level 3 from both reviewers, independently; level 5 from the F2 replay | **F2 fixed** | None |
| Same, per-row skip | A filtered error rolls back exactly one row (heap, index, statistics, OOS) | Locator/storage | Concurrency/HA | Level 3; level 5 from the F2 replay and the `-670` probe (index headers, `checkdb`) | Pass | Optional: OOS-valued failing row |
| Same, unique statistics | Exact after filtered failures, rollback and restart | Both | | Level 5 (`probe-670`) | Pass | None |
| Same, concurrency | No new locks, commit ordering unchanged | Concurrency/HA | | Level 2-3 | Pass | Optional: cross-batch duplicates (SR-B, older than this PR) |
| Same, HA | Replication independent of `op_type` | Concurrency/HA | Locator/storage | Level 3 | Pass (source only) | Optional HA run |
| Same, performance | Cost of the routing change | Coordinator | Both (model) | Debug timing on head and base, five rounds | M5: ordinary tables with an error control file take about 1.24× as long; partitions without one take about 0.66× | Document in the PR (M1) |
| `locator_sr.c` / `.h` removal | No remaining callers; compiles | Both | | Level 2; debug build passed | Pass | None |
| `load_object.c` default filter codes (unchanged) | Code 0 is never filtered | Both | | Level 2 | N1 (P3, older than this PR) | Optional |
| CDC supplemental log on the per-row path (unchanged) | No phantom CDC inserts | Concurrency/HA | | Level 2 (suspected, unverified) | N2 (note, older than this PR) | Separate issue, optional |
| PR description | Matches the code | Coordinator | | Level 2 | M1 (stale) | Update |

**Shared challenge question.** "With `insert_errors_filtered = !m_ignored_errors.empty ()`, is every load in which a filtered error can be raised during insert routed to the per-row path, is every load without an error control file still on the batch path, and does any load now lose rows, corrupt unique statistics, or leave partial heap/index/OOS state after a filtered error?"

| Seat | Answer |
|---|---|
| Locator/storage (opus) | Yes, yes, and no |
| Concurrency/HA (sonnet) | Yes, yes, and no |
| Coordinator | Execution confirmed both answers |
