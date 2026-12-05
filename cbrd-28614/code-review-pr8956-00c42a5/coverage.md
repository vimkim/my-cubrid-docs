# Coverage: CUBRID/cubrid#8956 @ 00c42a5ecab3772fd4c895dc7b6ebebe25507d27 (attempt 2)

Delta `10af6e1583..00c42a5eca` reviewed first; full-PR invariants carried from attempt 1 and rechecked for regressions.

| Path / invariant | Primary (model) | Secondary | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| `src/transaction/locator_sr.c:7953` new assert: never fires on a legitimate route (executor UPDATE/MERGE, ODKU via root, unique-btid pruning, direct partition UPDATE, INCR, FK, domain upgrade, replica/copyarea flush) | A (opus) | B (sonnet), independent | Route tables from both (3). 75/75 OOS ctest and SQL probes on the debug build with the assert active, no abort (4–5). | Clean | – |
| Q-A2 (shared): the assert's condition equals the only hazard (recorded class == move destination); the non-move path is safe without it; `partition_prune_update` cannot change `pending` (const) | A | B, independent | Both answer yes (3). gdb: in both new tests recorded = source, dest ≠ recorded (4). gdb mutation forcing recorded := destination aborts at 7953 (4). | Agreed, clean | Release builds compile the assert out; no route reaches it today (3) |
| Comment edits: `heap_file.c:16066`, `heap_oos.cpp:316`, `heap_pending_record.hpp:77`, `locator_sr.c:10163` | A | B | Read against `query_executor.c:22270` (ODKU root assert) (3) | Accurate | – |
| New test `VacuumReclaimsTheSourceChainsOfARowThatReusedThemAndMoved` | B | A | ctest reclaim passes in 8 runs (4). gdb: 2 copy hits (4). | Clean | – |
| New test `RollbackOfAMoveAfterReuseKeepsTheSourceChains` | B | A | ctest rollback passes in 8 runs (4). gdb: 2 copy hits (4). | Clean | M1: also assert the first update reused |
| `unit_tests/oos/CMakeLists.txt` filters | B | A | gtest verbose: write 13, reclaim 7, rollback 5; each new test once (4) | Clean | – |
| `setup_update_reuse_tables.sh` new tables | B | A | Setup fixture passes (4) | Clean | – |
| Regression of attempt-1 invariants (copy on foreign destination, reuse only on MVCC UPDATE, reject stub without plan, HA markers) | A, B | – | Non-test delta is comments + side-effect-free assert (3). 75/75 OOS ctest (4). SQL probes: ODKU stay/move, MERGE stay/move, direct partition UPDATE, ADD COLUMN FIRST, reuse→move commit/rollback, savepoint, mixed multi-row; checkdb CS+SA; no OOS error/assert in server log (5). | Clean | – |
| HA replica apply of a reuse marker into a partition row (R-HA-1, carried) | B | – | Source (3); replica path passes `pending == nullptr` (`locator_sr.c:9523`), untouched by the delta | Unverified, non-material | M2 (d) |
| TC PRs cubrid-testcases#4734, private-ex#5463 (0 files each) | Coordinator | – | `cubrid-tc-rules-check` PASS on both (private-ex: rulebook-missing warning on base, its rulebook is `shell/`) | Clean | – |
| Recovery: crash/restart | – | – | No new log records or rcvindex in the delta or the PR | Not executed | Optional |
