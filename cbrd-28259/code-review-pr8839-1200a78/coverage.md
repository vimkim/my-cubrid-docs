# Coverage: PR #8839 at head `1200a78d99`

Snapshot: base and merge base `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`, head `1200a78d99c76a1b2e68048578357675b6b7d8cb`.

| Path / hunk | Invariant | Primary owner | Secondary | Evidence | Result | Remaining action |
|---|---|---|---|---|---|---|
| `load_server_loader.cpp` `flush_records ()`: `pruning_type` fixed to `DB_NOT_PARTITIONED_CLASS`, branch condition | Destination heap and index equal the loaded partition. Batch path valid for partitions. | Locator/storage | Concurrency/HA | Level 3 source; level 5 loads on head (hash, range, list) | Pass | None |
| `flush_records ()` per-row path: `m_scancache` hfid/class, `MULTI_ROW_INSERT` | Unique statistics correct after filtered duplicates | Concurrency/HA | Locator/storage (disagreed) | Level 5 on head and base | **F1 confirmed (P2)** | Fix and delta review |
| `flush_records ()` per-row path under HA | Replication items (class OID, name, key, LSA) unchanged | Concurrency/HA | none | Level 3 | Pass (source only) | Optional HA run |
| `flush_records ()` batch path: OOS placement | OOS values in the partition's OOS file | Locator/storage | Concurrency/HA | Level 5 (`SHOW HEAP OOS`) | Pass | None |
| `flush_records ()` batch path: abort and crash recovery | Sysop abort, bulk page logging, postponed append | Locator/storage | none | Level 3 | Pass (source only) | Optional crash probe |
| Constructor and `.hpp`: `m_pruning_type` removed | No stale use | Locator/storage | none | Level 2 (grep) | Pass | None |
| `start_attrinfo ()`: root-class lookup removed | Error handling intact. Classification still covered by `init ()` | Locator/storage | Concurrency/HA | Level 3 | Pass | None |
| `finish_line ()` / `init ()` (unchanged, now the only membership guard) | Every queued row checked. Root rows rejected. | Both: **shared question** | | Level 3 by both, independently; level 5 (-1109, -1395) | Pass | None |
| Locking (unchanged code, removed `lock_subclass`) | No lost lock. BU borrowed by workers. | Concurrency/HA | none | Level 3 | Pass | None |
| Class installer `:405-431` (unchanged) | Comment and lock scope | Both | | Level 2 | N1 (P3, pre-existing) | Optional cleanup |
| CDC supplemental logging | Behavior for partition batches | Concurrency/HA | none | Level 2 | N2 note | Owner acknowledgment, optional |

**Shared challenge question.** "Can any row reach a heap or index other than the target partition's, be inserted without a membership check, or leave unique statistics inconsistent?"

- **Locator/storage (opus).** No to all three. The unique-statistics part was wrong.
- **Concurrency/HA (sonnet).** No wrong heap and no unchecked row. Unique statistics are inconsistent in the filtered-duplicate case.
- **Coordinator.** Execution confirmed the second answer (F1).

**Not applicable.** No separate Storage-performance or HA seat was created: the change is 38 lines in one loader function. Performance claims come from the PR body and were not re-measured.
