# Coverage: #8914 at `361b4c1203` and #5397 at `b32e89cf2c`

"Carried over" means the PR's own lines are unchanged since the [`f1d8dd7a6c` review](../code-review-pr8914-f1d8dd7a6c/coverage.md), which covered them.

| Path | Owner | Question or invariant | Evidence | Result |
|---|---|---|---|---|
| `src/transaction/locator_cl.c` | Concurrency | A row removed from the client cache keeps no lock marker the server does not hold; a failed flush restores new rows | F1 replay, trigger matrices, isolation probe; failed flush by source | Fixed (F1, CF-2) |
| `src/object/object_template.c` | Concurrency | Assignments always go to the current copy of the row | Nested `BEFORE UPDATE` probe, with and without LOB | Fixed (CF-3) |
| `src/storage/heap_file.c`, `heap_file.h` | Recovery | Relocation with merged #9462 and #9502; BFILE files stay in the root class directory | Source, rollback probe, mixed CFILE and BLOB probe | No defect; code carried over |
| `src/transaction/locator_sr.c` | Recovery | Order of heap undo and file undo; row rebuilt before relocation | Source, rollback probe, `kill -9` probe | No defect; code carried over |
| `src/object/elo.c`, `elo.h`, `src/compat/db_elo.c` | Recovery | Move or copy choice by locator state | Source | No defect; code carried over |
| `src/storage/es_posix.c`, `es_posix.h` | Recovery | Interaction with `es_move_file()` from #9462 | Source | No defect; code carried over |
| `src/transaction/transaction_transient.cpp`, `.hpp` | Recovery | Exact name restored on partial rollback | Source, rollback probe | No defect; code carried over |
| `src/query/execute_schema.c` | Recovery | PROMOTE relocation inside the statement savepoint, with #9532 | Source | No defect; code carried over |
| `network.h`, `network_interface_cl.*`, `network_interface_sr.*`, `network_sr.c`, `xserver_interface.h` | Coordinator | Request stays at the end of the list after the merges | Clean merges, both builds, CI | Carried over |
| `shell/_06_issues/_26_2h/cbrd_27892/cases/cbrd_27892.sh` | Coordinator | Fails without the fix, passes with it; cleanup; repository rules | Local runs on head and base, rules check, CI | No defect; 2 notes |

## Shared question

Q1: can a rollback after a relocation leave a row naming a file that no longer exists?

| Reviewer | Model | Answer |
|---|---|---|
| Concurrency | opus | None found, by source and by reading the rollback probe |
| Recovery | sonnet | Not for ordinary SQL, by source; R1 is the exception |

The coordinator ran the recovery reviewer's proposed probe. Both reads returned the original value `X'41'`.

## Not covered

| Item | Reason |
|---|---|
| Failed flush through the C API | Needs fault injection; source review only |
| Release build behavior of CONC-1 and CONC-2 | Pre-existing and outside this PR |
| HA replay | PR code unchanged; no replication setup was run |
