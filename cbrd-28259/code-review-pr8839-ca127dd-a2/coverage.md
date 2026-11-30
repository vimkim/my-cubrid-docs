# Coverage: PR #8839 at head `ca127dd6ed` (attempt 2)

Snapshot: base and merge base `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`, previous head `1200a78d99c76a1b2e68048578357675b6b7d8cb`, head `ca127dd6ed8299fe5844b3c47ffc44c6d8f1cfc1`.

The incremental hunk is `load_server_loader.cpp:1008-1017`. The rest of the full diff is unchanged since attempt 1. Its [attempt-1 coverage](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28259/code-review-pr8839-1200a78/coverage.md) still applies, apart from the rows re-examined here.

| Path / hunk | Invariant | Primary owner | Secondary | Evidence | Result | Remaining action |
|---|---|---|---|---|---|---|
| `flush_records ()` per-row path: `row_op_type` (`:1011`, `:1017`) | Unique statistics exact after filtered failures, including partial rows and NULL keys | Both (**shared question**) | | Level 3 by both, independently; level 5 on head (probe, probe2) | **F1 fixed** | None |
| Same hunk: system-operation abort and transaction rollback | Failed row's statistics reverted; whole-session rollback leaves 0 | Locator/storage | Concurrency/HA | Level 3; level 5 (`tpr`, `trb`, `tmb`) | Pass | None |
| Same hunk: commit and restart | Committed statistics durable; loser discarded | Locator/storage | Concurrency/HA | Level 3; level 5 (`kill -9` after commit and mid-load) | Pass | None |
| Same hunk: `stop_scancache ()` interplay | No double count from `m_index_stats` | Both | | Level 3; level 5 (exact headers) | Pass | None |
| Same hunk: concurrent loader workers | Per-B-tree serialized commit of net changes | Concurrency/HA | none | Level 3. Level 5 only for multi-batch loads without cross-batch duplicates. | Pass (limited) | Optional |
| Same hunk under HA | Replication items and LSAs independent of `op_type` | Concurrency/HA | Locator/storage | Level 3 | Pass (source only) | Optional HA run |
| Same hunk: other `op_type` readers | No change to unique-check timing, heap, OOS or locking | Both | | Level 2-3 (reader table in the concurrency-ha report) | Pass | None |
| Same hunk: performance for ordinary classes | Cost of exact statistics | Locator/storage | Concurrency/HA | Source model; coordinator debug timing (about 20% on a `-670`-filtered load) | Note (M1) | Optional release measurement |
| Comment at `:1008-1010` | Matches the code | Coordinator | | Level 2 | Pass. Attempt-1 minor item resolved. | None |
| `has_errors_filtered_for_insert ()` (unchanged) | Covers every unique-violation code | Both | | Level 2 | M2 (P3, pre-existing, carried) | Optional |
| PR description | Matches the code | Coordinator | | Level 2 | M1 (stale) | Update the description |

**Shared challenge question.** "With `row_op_type = insert_errors_filtered ? SINGLE_ROW_INSERT : op_type`, are unique statistics exact after filtered failures (including a row whose first index insert succeeds and a later unique index fails), across sysop abort, statement end, commit, rollback and restart, for partitions and ordinary classes; and does SINGLE_ROW_INSERT change anything else on this path (unique-check timing, logging, HA replication, OOS, locking, performance)?"

- **Locator/storage (opus):** yes by source. Nothing else changes apart from per-row log records.
- **Concurrency/HA (sonnet):** yes by source. Nothing else changes; HA items are unchanged.
- **Coordinator:** execution on head confirmed both answers.

**Not applicable.** No separate Storage-performance or HA seat was created. The delta is 7 lines in one function, and both concerns were assigned to the existing seats.
