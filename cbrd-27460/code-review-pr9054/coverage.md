# Coverage — CUBRID/cubrid#9054 at 8dc82f6df2 (TC #5588 at 8e1867f28e)

| Subsystem / invariant | Owner (model) | Paths | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| perfmon px-stats ownership: take, merge, free, allocator pairing | px-capacity (opus), btsort (sonnet) | src/base/perf_monitor.c, .h | source trace, level 3; build PASS | holds | none |
| SHOW INDEX CAPACITY: worker hand-over, join, merge on every path | px-capacity (opus) | src/storage/btree.c | source trace, level 3; TC checks 7 and 9 OK at runtime (level 5) | holds | none |
| SHOW HEAP CAPACITY: hand-over, push-OOM path, merge | px-capacity (opus) | src/storage/heap_file.c | source trace, level 3; TC checks 8 and 10 OK (level 5) | holds | optional: force the push-OOM path |
| Parallel CREATE INDEX: two-phase slot reuse, cleanup merge, error paths | btsort (sonnet) | src/storage/btree_sort.c | source trace, level 3; TC check 5 OK (41179 = 41179) (level 5) | holds | optional: ASAN on a failing UNIQUE build or interrupt; proof that the leaf phase ran in parallel |
| on_trace / conn_entry reset on pooled worker exit; worker body on the leader entry | shared: px-capacity (opus) + btsort (sonnet), answered independently | btree.c, heap_file.c, btree_sort.c | both: inline execution needs a NULL pool, and the global worker manager makes no reservation without a pool (level 3) | holds; theoretical shutdown-only case recorded as N2 | none |
| TC validity, flakiness, rulebook | tc (sonnet) | shell/_40_guava/cbrd_27460/cases/cbrd_27460.sh | rulebook read; rules-check (SQL rules only, so this file was skipped); bash -n; shellcheck; runtime PASS 12/12 | no blocker; minor notes T1-T5 | CI /run shell (merge handoff) |
| Build and warnings | coordinator | all | `just configure-build` debug_gcc PASS; cubrid-static-check: 0 new findings | pass | release build not run locally (the author reports a -Werror release build) |

Not applicable:
- Recovery: no WAL, log record, undo/redo or page change.
- HA: no replication, log or protocol change.
- Storage I/O: no change to page access; the only cost is one calloc per worker while statistics are watched or traced.

Missing independent checks: none for the boundary risks. The TC review had a single seat.
