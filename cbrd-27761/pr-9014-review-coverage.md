# Coverage: CUBRID/cubrid#9014 @ 91bc5da78fae25740bacde94646979ba0649299d (merge base 7c76e826b616c900b7ac2534dd9ded6f774c0ad1)

| Changed path / invariant | Primary owner | Second owner | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/storage/bestspace.cpp`, `.hpp`: written baseline (`m_written_*`, `get_unwritten_estimates`, `set_written_estimates`) | Systems/Concurrency (opus) | Recovery/Storage (sonnet), shared question | Source level 3, both independent | Baseline goes stale after `heap_get_num_objects ()` and compactdb (R1) | Optional runtime check (R1); author fix |
| `src/storage/heap_file.c` `heap_bsmap_write_estimates ()`: latching, drop/reuse identity, error stack, cleanup | Systems/Concurrency | coordinator | Source level 2 to 3; syntax compile | Sound | none |
| `heap_file.c` `heap_bestspace_checkpoint ()` step c ordering and gating | Recovery/Storage | coordinator | Source level 2 to 3 | Step c skipped when step a or `pin_all` fails (R2) | Optional author fix |
| Unlogged header write: WAL, flush, redo/undo of `RVHF_STATS`, checkpoint durability | Recovery/Storage | coordinator (`pgbuf_flush_checkpoint` read) | Source level 3 | Sound | none |
| `src/transaction/boot_sr.c` shutdown pass and SA_MODE (createdb) | Recovery/Storage | Systems/Concurrency | Source level 3 | Sound; author's `_db_user` = 4 result not reproduced | none |
| HA (applylogdb, log shipping) and backup | Recovery/Storage | none | Source level 2 to 3 | Not affected (no log record) | none |
| Performance: per-checkpoint header latching | Recovery/Storage | none | Source-based model, not measured | Marginal stall exposure (F3) | Optional hardening |
| `unit_tests/oos/test_oos_real_vacuum_server.cpp`, `test_oos_vacuum_server.cpp` (6-argument `heap_alloc_new_pages`, `nullptr`) | coordinator | Systems/Concurrency | Full debug build passed (level 4); ctest not run (no `CUBRID_DATABASES`) | Build fix confirmed | Runtime ctest: author evidence only |
| Paired TC PRs (#4800, #5536) | coordinator | none | `gh pr view`: 0 files each | Nothing to review | CCI QA answers live in `cubrid-testcases-private` (note only) |

Shared question: "Does the written baseline always equal the heap header?" Both owners answered no, independently, and named the same two writers.
Missing independent checks: no second reviewer for HA, backup, or performance (low-risk domains; the change writes no log record).
