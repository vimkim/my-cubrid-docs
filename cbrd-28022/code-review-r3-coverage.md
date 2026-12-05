# Coverage: PR #8964 at d1356339bbcad489d7ed6866eacbc8dcc0c23f67

| Path or invariant | Owner | Invariant checked | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| Rebased commits `9124c045a9`, `4368a55b39` (engine: `vacuum.c`, `vacuum_oos.*`, `oos_file.*`, `log_manager.*`; tests) | rounds 1-2; coordinator | Byte-identical to the reviewed `13caf84f89` and `1bcdb2b57b` | `git range-diff`; build; `oos.*vacuum` 14 of 14; crash tests pass | carried over | R-2 remains (round 2, source only) |
| `d1356339bb` `src/query/vacuum.c`, `src/transaction/log_manager.c` (comments only) | source reviewer (opus) | START_POSTPONE finality wording is accurate | source | accurate except one word (S-3) | nit |
| `d1356339bb` `test_oos_real_vacuum_server.cpp` Reusable wait (T-1) | source reviewer, coordinator | The final wait becomes true once vacuum ends the job | source level 2; 11 of 11 passes | fixed | none |
| `d1356339bb` Reusable ordering (T-2) | source reviewer | No path stops the process before the block is durably done once the page is removed | source | improved; rare paths remain (S-1) | optional flush or own DB |
| `d1356339bb` latch retry (T-3) | source reviewer | No leak; bounded | source | correct | none |
| `d1356339bb` `test_oos_server_crash_recovery.cpp` `wait_child` | source reviewer, coordinator | Kill and reap, return codes, timeout | source; crash tests pass | correct; the 50 s cap vs the 60 s ctest timeout (S-2) | nit |
| Full ctest | coordinator | No regression from the rebase or the new commit | `coordinator/ctest-full.log` | see report | none |
| HA, performance | coordinator | Tests and comments only | source | not applicable | none |
| TC PRs #4742, #5471 | coordinator | Rulebooks; `cubrid-tc-rules-check` | exit 0 for both; 0 changed files | no breach; no TC needed | keep open until `/cubrid-pr-merge` |
