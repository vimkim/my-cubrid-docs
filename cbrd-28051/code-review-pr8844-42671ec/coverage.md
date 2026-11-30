# Coverage — PR #8844 at 42671ec18852ac708933aa45e42dc3b9de26497b

Reviewers: R1 systems (opus), R2 concurrency + recovery (sonnet), R3 storage/performance + HA/compatibility (sonnet). Coordinator: build, runtime replay, adjudication.

| Path / invariant | Primary | Secondary | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `schema_manager.c` `sm_min_record_size` equals the heap gate size for an all-NULL-variable row (shared Q1) | R1 | R3 | Source L3 from both reviewers independently; coordinator boundary replay L4 (`replay/c1_c2_boundary.out`, `replay/r3_limit.out`) | Holds for all ordinary types; exception for self-reference OBJECT | F-C1 fix |
| `check_min_record_size` / `_of_subclasses` / `update_class` hook: entry paths, grandfathering, system/view skip | R1 | R2, R3 | Source L3; replay L4 (`replay/r2_alter.out`) | Correct on `update_class` paths; `sm_delete_class` path not covered | F-C2 fix |
| Rejected `update_class` leaves classes, subclasses, locks and transaction unchanged (shared Q2) | R2 | R1 | Source L3; replay L4 (`p2`/`c2` sequence) | Holds | none |
| `execute_schema.c` ADD COLUMN FORCE_INLINE check: flush ordering, savepoint rollback, error preservation, recursion, AU | R2 | R3 | Source L3; replay L4 (`t_fi`) | Holds | none |
| ADD COLUMN scope (which rows can grow) | R2 | coordinator | Replay L4 (`replay/f2.out`) | Premise in comment is false for ≤24-byte values | F-C4 comment/PR text |
| Server `xlocator_upgrade_instances_domain` check_only (unchanged; new caller) | R2 | R3 | Source L3 | Scan also vacuums, pins oldest-visible, X-locks rows | Minor note 1 (optional) |
| Concurrency of the ADD COLUMN scan vs DML (SCH_M) | R2 | — | Source L3 | Holds | none |
| Recovery/atomicity of rejected DDL | R2 | — | Source L3 | Ordinary DDL atomicity; check writes only vacuum records | none |
| Performance: scan cost, limit RPC per class | R3 | R2 | Source/model L2 | O(rows) per ADD clause on FORCE_INLINE hierarchies | Minor notes 1, 6 |
| HA: statement replication, slave behaviour on rejected DDL | R3 | — | Source L3 | Slave skips and logs; does not stop (PR text inaccurate) | Minor note 2 |
| Compatibility: unloaddb/loaddb, partitions/LIKE of legacy over-limit tables | R3 | R1 | Source L3 | Rejected by design | Minor note 3 (release note) |
| `error_code.h`, `msg/en_US`, `msg/ko_KR` | R1 | R3 | Source L3; message text seen in replays L4 | Correct | none |
| `unit_tests/oos/sql/test_oos_sql_bigone.cpp`, `test_oos_sql_storage.cpp` | R1 | coordinator | ctest L4 (`replay/ctest-oos-sql.out`) | Pass | Optional `rc` assertion |
| Unchanged consumer `unit_tests/oos/test_oos_workspace.cpp` | R1 | R3, coordinator | gtest L4 (`replay/c3-gtest-excerpt.out`) | Fails at head | F-C3 fix |
| Standards / spec conformance (PR body, GNU indent markers, error-code precedent) | coordinator | — | Diff read | Conforms; no C++ in legacy C requiring INDENT markers | none |

Shared questions:
- Q1: R1 (opus) and R3 (sonnet), independent; both "yes". R1 additionally found the self-reference exception.
- Q2: R2 (sonnet) primary, R1 (opus) check; both "yes"; coordinator runtime-confirmed.

Not applicable or not run: HA pair execution, CS-mode replay, large-table timing, page sizes other than 16K, TC SQL suite, full ctest (author reports 74/74).
