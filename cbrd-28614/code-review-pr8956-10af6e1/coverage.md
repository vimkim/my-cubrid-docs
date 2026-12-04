# Coverage: CUBRID/cubrid#8956 @ 10af6e1583bbef9b140d8c1178b62fd7cc40592b

| Path / invariant | Primary (model) | Secondary | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| `src/storage/heap_oos.cpp`: `heap_oos_copy_reused_value` and the copy branch in `heap_oos_finalize_record` (ownership, error cleanup, `read_into`, `reused`/`values` order) | R1 (sonnet) | R2 | Source (3). gdb hit count (4). 75/75 OOS ctest (4). | Clean | S3: test for the failure branch (optional) |
| `src/storage/heap_pending_record.hpp`: `reuses_stubs()` and the `m_reused_stubs_class` lifecycle | R1 | R3 | Source (3) | Clean | S2: comment |
| `src/storage/heap_file.c`: comment-only hunk | R1 | – | Read | Clean | S2 |
| `src/transaction/locator_sr.c`: reuse for every MVCC UPDATE. Routes: UPDATE, MERGE, increment, ODKU, direct partition UPDATE, DDL redistribute, replica apply. | R3 (sonnet) | R2 | Route table (3). SQL probes for ODKU, MERGE, direct partition, and ADD COLUMN FIRST (5). | Clean | S1: assert |
| Q1 (shared): reuse in P1, then move to P2. Is C reclaimed exactly once, never early, under rollback and crash? | R2 (opus) | R3 (sonnet), independent | Both reviewers answer yes (3). SQL rollback, savepoint, move, vacuum, and checkdb (5). Unit vacuum test (4). | Agreed, clean | Crash replay not run (no new log records) |
| HA master: markers and inserts | R3 | R1 | `PartitionReplicates...` passes (4) | Clean | – |
| HA replica apply of a marker into a partition row | R3 | – | Source (3) | Unverified, non-material (R-HA-1) | S3d: HA test |
| Storage and performance: log volume, memory | R1 | – | Source (3). Current_append delta (5). | Clean | – |
| `unit_tests/oos/*`: CMake filters, setup script, new tests | R1 | R3 | ctest 6/6 and 75/75 (4) | Clean | S3: tests (a)–(d) |
| TC PRs `cubrid-testcases#4734` and `cubrid-testcases-private-ex#5463` (0 files each) | Coordinator | – | `cubrid-tc-rules-check` PASS on both | Clean | – |
| Recovery: crash/restart | R2 | R3 | Source (2–3). No new rcvindex. | Not executed | Optional |

Not applicable: none. All five roles are covered by the three combined seats: R1 = Systems + Storage, R2 = Concurrency + Recovery, R3 = HA + partition.
