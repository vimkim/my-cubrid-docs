# Coverage: PR #8845 at `57c6925c23`

The comparison is `fc874e82ad819596628c9503d260dfd7b7b0756a..57c6925c23650f72e720fca51b006c962d781fc1`. The PR-only delta since the last review is `495191f6e1..8e14ba8252`.

| Path / invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `compactdb.c` `compactdb_start` pass-3 guard (F1 fix): all modes, commits, messages | R1 (shared question with R2), coordinator | replay-c1 at head (level 5), conv/conv2/reuse/mode1/mode2 (level 5), R2 p6/p7 with positive control (level 5) | Pass. F1 fixed. PE5 found, pre-existing. | none |
| Rest of `compactdb.c`, `network_interface_cl.{c,h}`, `xserver_interface.h`, `compactdb_sr.c` | R1 | Interdiff: unchanged since the reviewed `495191f6e1` (level 2). Debug runs exercise them (level 5). | Pass, unchanged | Release build not compiled |
| `heap_file.c` asserts vs merged `9ed79ff45c` page-size helpers | R1 | Source equivalence (level 2–3); no assert in any debug run | Pass | none |
| `compact_force_row` vs merged CBRD-28012 heap-file-only reclaim intent: postpone timing, latches, lookup, abort, crash and restart, leak or double delete | R2 | p1, p4, p5, CP1–CP6 (level 5) | Pass | `no_logging` and the permanent lookup failure are source and unit tests only |
| Later ordinary operations after a failed run (heap reuse, vacuum, CS compactdb, TRUNCATE) | R1, R2 | Heap reuse and SA DML (level 5); CS and TRUNCATE gates (level 3) | Pass | CS not executed |
| Concurrency | R2 | Source (level 3) | N/A (standalone, offline database) | none |
| HA | R2 | `log_comm.c:272-276` (level 3) | N/A (SA writes no replication log) | none |
| Storage and performance | R2 | OOS measurements | Same growth as `UPDATE`; no regression | Per-row cost not measured |
| Standards and specification (PR body, TC check 7) | Coordinator | TC diff `8255e9f7c6` read; PR body | Pass. The TC covers F1. | TC not run locally |
| Static analysis | Coordinator | `cubrid-static-check` | 0 new findings | none |

**Shared question.** R1 (opus) and R2 (sonnet) answered independently, and both answered no. R2 added a positive control. Both list the same pre-existing exceptions: PE1, PE2, PE4 and PE5.

**Not-applicable domains.** HA and concurrency, for the reasons in the table.
