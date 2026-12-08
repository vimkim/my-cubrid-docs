# Coverage: CUBRID/cubrid#9040 @ `00bdddbcacdda69da8f566e5176abf3104e8acd6`

Comparison: `git diff e228a2a9d0342c4c0c04950932300f467a1d3a5c 00bdddbcacdda69da8f566e5176abf3104e8acd6` (16 files). Evidence levels: L2 = source locations, L3 = complete path argument, L4 = executed against the pinned implementation.

| Path / invariant | Primary reviewer (model) | Secondary | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/storage/oos_file.cpp`: batch context, same-page latch holding, header `best[]` batching (latch order, unfix on every exit, hint semantics) | oos-reclaim (opus) | recovery | L3; L4 via `test_oos_reclaim`, `test_oos_growth_sweep`, `test_oos_bestspace`, `test_oos_real_vacuum_*` (pass) | No P0-P2. F1 (P3). M2, M3, M5, M8 | Optional: F1 fix, tests in M3 |
| `src/storage/oos_file.cpp`: reclaim WAL, postpone rerun, fail-stop, defer, interrupt parity | recovery (sonnet) | oos-reclaim | L3 (crash points CP0-CP5); L4 via `BatchIntentFailStopsAtExactChunkAndRerunFinishes` and the existing reclaim tests (pass) | No P0-P2. R-1 = F1 | none |
| SHARED Q1: do the batch and fast paths keep every check of `oos_delete` → `oos_collect_chain_prefix`? | oos-reclaim (opus) + recovery (sonnet), independent | — | L3 from both reviewers | Both: yes. Both found the same F1 root cause | none |
| F1 replay | coordinator | — | L4: `evidence/f1-replay/` (`rc=-2`, `er_errid=0`) | Confirmed P3 | Base control not run (source attribution) |
| `src/query/vacuum.c`: `can_vacuum` moved into `prepare`; OOS VFID looked up only on REMOVE (#3B) | vacuum-latch (opus) | — | L3 (every return path enumerated); L4 via `test_oos_real_vacuum_latch_timeout*`, `_rows`, `_snapshots`, `_reclaim_fault` (pass) | No defect. O1 → M8 | none |
| `src/storage/heap_file.c`: `heap_oos_find_vfid_internal` READ then WRITE | vacuum-latch (opus) | — | L3; L4 via `test_oos_server` `FindVfidWithCreateDoesNotBlock…` (pass) | No defect | none |
| `src/storage/heap_file.c`: `heap_attrinfo_determine_disk_layout` | systems (sonnet) | — | L3 plus a model of both algorithms (400,000 trials, 0 mismatches); formatting L4 | Equivalent. M1 (PR text) | Correct the PR text |
| `HEAP_SCANCACHE` `oos_prep` memo (`heap_file.{c,h}`, `heap_oos.{cpp,hpp}`, `locator_sr.c`) | systems (sonnet) | — | L3; L4 via `test_oos_sql_deferred_write_*` (pass) | No defect. M4, M7 | none |
| `src/base/object_representation_sr.{c,h}` `has_oos_force_outline` | systems (sonnet) | — | L3 | No defect. M5 (dead code in the old representation) | none |
| `src/loaddb/load_server_loader.cpp` | systems (sonnet) | — | L3 | Correct fix | none |
| `unit_tests/oos/*` (6 files) | systems (sonnet) | coordinator | L4: full build plus ctest 82/82 pass | M3, M4, M6 (test strength and hygiene) | Optional test improvements |
| HA (replication, log compatibility) | coordinator | — | L2: no new or changed log record type or payload; `RVOOS_*` and `RVVAC_*` unchanged | Not applicable | none |
| Linked TC PRs (cubrid-testcases#4841, private-ex#5570) | coordinator | — | `cubrid-tc-rules-check` with both repos, PASS; `changed_files=0` | No TC content and no breach | Keep open until `/cubrid-pr-merge` |
| Base drift (15 commits; `heap_file.c` overlaps through CBRD-28399) | coordinator | — | `git merge-tree` clean | Not built | none |

Not covered: a release (`-Werror`) build, a base control of F1 and of the new tests, a build of the merged tree, and re-measurement of the performance claims.
