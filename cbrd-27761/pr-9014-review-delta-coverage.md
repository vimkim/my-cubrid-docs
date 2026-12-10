# Coverage: delta review of CUBRID/cubrid#9014 at head `37718b5968`

Companion to [pr-9014-review-delta.md](pr-9014-review-delta.md).

- Delta: `91bc5da78fae25740bacde94646979ba0649299d..37718b596812a1fc684ffc1f5f5bcfc9377b751c`.
- Full PR: `7c76e826b616c900b7ac2534dd9ded6f774c0ad1..37718b596812a1fc684ffc1f5f5bcfc9377b751c`.

## Reviewers

| Reviewer | Model | Scope |
|---|---|---|
| CR: concurrency + recovery | opus | Baseline invariants in `heap_get_num_objects ()`, `xheap_reclaim_addresses ()` and step c. compactdb rollback against a checkpoint. The other `RVHF_STATS` loggers. WAL and recovery |
| SS: systems + storage | sonnet | Error, pin and `er_stack` paths in `heap_bestspace_checkpoint ()`, and its callers. The sentinel. Build, format and comments. Performance |
| Coordinator | — | Build, static check, runtime replays (R1, C1), adjudication. The HA decision |

**Shared question (asked of CR and SS independently):** after the delta, can step c skip a needed header write, so that a clean restart loads estimates that differ from memory at shutdown?

- Both reviewers answered yes, through the same mechanism: a compactdb rollback after a checkpoint in its window (CR C1, SS F1).
- The coordinator reproduced it as C1.

## Changed paths and invariants

| Path / hunk | Invariant | Owner | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| `src/storage/bestspace.cpp` `forget_written_estimates ()` | The sentinel never equals real estimates | SS, CR | Level 3 | Holds: `recs_num` cannot reach `UINT64_MAX` | — |
| `src/storage/bestspace.hpp` declaration and comment | The comments match the behavior | SS | Level 2 | The new comment is accurate. The comments at 444–445 and 496 are stale (N2) | Optional comment fix |
| `heap_file.c` `xheap_reclaim_addresses ()` forget (6667–6670) | The baseline equals the header, or is forgotten, until the header stops changing | CR, SS, coordinator | Level 5 | Holds for commit, and for abort with no checkpoint in the window. **Violated** when a checkpoint falls in the window before an abort (C1, P3) | Optional fix (a), (b), (c) or (d) |
| `heap_file.c` `heap_get_num_objects ()` baseline (10383–10385) | Baseline = header values, set under the header write latch | CR, coordinator | Level 5 + Level 3 | Holds. R1 for the exact count is fixed | — |
| `heap_file.c` `heap_bestspace_checkpoint ()` unconditional `pin_all ()` | Pins balanced. Step a's code kept. Step c runs after an error in a or b | SS, CR | Level 3 | Holds. R2 is fixed. N1 is a cosmetic message overwrite after a double failure | Optional |
| Unchanged consumers: `heap_rv_undoredo_stats ()`, the rollback hook, `logpb_checkpoint ()`, `xboot_shutdown_server ()`, `log_final ()` | No new latch cycle. Return codes unchanged. Shutdown order | CR, SS | Level 3 | Holds. The shutdown abort comes before the shutdown step c, which is a C1 trigger | — |
| Remaining PR paths (`boot_sr.c`, `unit_tests/oos/*`, the rest of step c) | Unchanged since `91bc5da78f` | Previous review | — | Covered by [pr-9014-review-coverage.md](pr-9014-review-coverage.md) | — |
| HA | — | Coordinator | Source | Does not apply: no log record, replication item or on-disk format change in the delta | — |

## Not covered

- C1 in SA mode. U1 (SA `compactdb` given a class list does not commit phase 2), which is pre-existing and source-only.
- The exact-count variant of C1, which depends on lock compatibility with compactdb's X lock.
- A release build.
- An A/B rebuild of `91bc5da78f`.
