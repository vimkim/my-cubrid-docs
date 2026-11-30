# Coverage: PR #8843 @ cfa352de6d9ab4e7220ff5713c34fd4bbd8202a2 (base and merge base 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5)

| Path / invariant | Primary | Second | Verification | Result | Remaining |
|---|---|---|---|---|---|
| src/storage/oos_file.cpp: empty-slot probe matches base S_DOESNT_EXIST (Q1) | R1 (opus) | R3 (sonnet) | Full trace of slotted-page setters; ctest test_oos_eager_diagnostics passes | Equivalent on all reachable states. Corruption-only divergence noted as S-1 | none (S-1 optional) |
| Recovery: reclaim-on-postpone rerun and duplicate notification classification | R1 | R3 | Source trace of oos_collect_chain_prefix, oos_delete_chain, oos_rv_reclaim_on_postpone and the notified reclaimer | Same outcomes as base | none |
| unit_tests/oos/test_oos_eager_diagnostics.cpp | R1 | coordinator | ctest -R oos: 73/73 pass | Tests what it claims | base-vs-head replay not run (optional) |
| src/storage/heap_file.c, src/loaddb/load_object.c: VOT alignment asserts | R1 | — | Alignment trace of writers per type | Cannot fire on valid data | none |
| src/thread/thread_entry.hpp: member removal | R1 | R2 | grep over the tree; full build | No references; build passes | none |
| src/transaction/locator_sr.c: repl_old_key ownership on error (Q2) | R2 (sonnet) | R3 (sonnet) | Path tables for every goto error; coordinator re-read | Correct; fixes base invalid free | Same model on both seats (reduced diversity) |
| src/transaction/replication.c: empty OOS LSA queue error | R2 | coordinator | Source trace of slot counting, repl_data ownership and callers | Correct; slot not counted | release-build test not run (optional) |
| HA: repl record readers after early error return | R2 | — | Reader list (log_manager.c:4815, log_tran_table.c:1611, replication.c:256/787/828/889) | Only counted slots read | none |
| Concurrency | R2, R3 | — | Per-tdes structures; probe stays under one page latch | No new sharing or race window | none |
| Storage/perf | R1 | — | Static check (lizard) | Small CCN increases only; no I/O change | none |

Not-applicable domains: none were fully excluded; HA, recovery and concurrency are each covered above.
