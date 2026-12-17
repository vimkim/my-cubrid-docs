# CBRD-27872 PR #9299 review coverage (0aaeeb19cf)

Head `0aaeeb19cf1898fae88a16410a9f04c285be4f0a`, base and merge base `20414a2d097b48f6e5f44f6f626d7a140330d702`. Report: [code-review.md](code-review.md).

| Path or invariant | Primary reviewer (model) | Invariant checked | Evidence | Result | Remaining action |
| --- | --- | --- | --- | --- | --- |
| `src/storage/oos_file.cpp`: lap state, `oos_next_data_page`, `oos_reclaim_lap_step`, `oos_reclaim_lap` | lap-correctness (Opus) | The lap covers every page once, across resumption, wrap, header skip, budget break, take, and error; it terminates; one stepper per file | Source (level 3); verbatim-fragment probe (level 4, logic), replayed by the coordinator | Holds | None |
| `oos_file.cpp`: `unknown` and `lost_page` (`mark_unknown`, `insert_emptied`, `add_emptied`, `offer_emptied`, recovery add, `check_emptied`) | both (shared question) | `unknown` is cleared only when no empty page can be missing | Two independent source traces (level 3); two independent probes (level 4, logic), both replayed | Holds; LC-1 (P3, unreachable) | Optional hardening |
| `oos_file.cpp`: growth lock, `oos_grow_into_existing_page`, `oos_grow`, state-entry erase and create | lap-correctness (Opus) | Lock protocol, lock order, write-back cannot overwrite a concurrent loss | Source (level 3) | Holds | None |
| `oos_file.cpp`: per-step cost, collector lifetime, budget accounting, `file_perm_expand` allowance | storage-tests (Sonnet) | The bound of 512 pages per growth; the ADR-0012 decision 5 arithmetic; no leak | Source and code model (levels 2-3) | Holds; ST-1 (P3) | None |
| `oos_file.cpp` test hooks: READ-fix error, `oos_test_reclaim_set_lap_budget`, `release_sweep` | both | Error path through `er_stack`; setter precondition | Source (level 2-3) | Holds; ST-2 (P3, test-only) | None |
| `src/storage/oos_file.hpp` | storage-tests (Sonnet) | Default argument on an extern declaration; callers; ODR | Source (level 2) | No issue | None |
| `unit_tests/oos/test_oos_growth_sweep.cpp` | storage-tests (Sonnet); coordinator ran it | Each new test exercises the bounded or resumed path and fails on the base; RAII restores the hooks | Per-test table; ctest run (level 4) | 38/38 passed; ST-3 and ST-5 (P3); ST-4 low flaky risk | None |
| Whole ctest suite | coordinator | No regression from this PR | `ctest` run on debug_gcc_unit (level 4) | 99/100; the one failure is the pre-existing CBRD-29089 failure in code this PR does not change | None |
| Shell TC `cubrid-testcases-private-ex#5909` | coordinator | Rulebook (`shell/AGENTS.md`, `shell/rules/*.md`); bug path; placement; description versus verdicts | `cubrid-tc-rules-check` PASS; full read | No breach; T-1, T-2, T-3 (P3) | None |
| SQL TC `cubrid-testcases#5163` | coordinator | No changed file | `cubrid-tc-rules-check` PASS (0 files) | Nothing to review | Keep open until the final merge handoff |
| Recovery (WAL, undo and redo, restart) | not seated; coordinator | The change has no log record or page-format effect; the lap state is an in-memory hint, rebuilt by the boot rule | Diff scope (level 2) | Not applicable | None |
| HA (replication, failover) | not seated; coordinator | No replication-visible change | Diff scope (level 2) | Not applicable | None |

Shared challenge question: "Can `oos_reclaim_lap` clear `unknown` while an empty, allocated OOS data page exists that is neither in the emptied set nor guaranteed to be reported to it later?" Asked of lap-correctness (Opus) and storage-tests (Sonnet), each working independently. Both answered no. Opus also named the LC-1 window, which production cannot reach.

Untested: the shell TC was not rerun locally (its PR records base NOK and fix OK on release and debug); files above about 80,000 pages; cold-disk reads; a crash during an episode; HA.
