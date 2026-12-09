# Coverage: review of CUBRID/cubrid#8901 and TC #5372

Snapshot: engine base `7ccb5bc867707a637f8bd82ea8dbf30522b3466f` (merge base) / head `e6af3b90b20cabb69eef89e0c225b0cde579bb1a`; TC base `57e5665dbe5ce3f5588c89c25493c22f243e3173` / head `927a1ffbb93e202d869075b5e571b1ebc9b1f343`. Report: [pr-8901-review.md](pr-8901-review.md).

## Per path and invariant

| Path / hunk | Invariant | Primary (model) | Second | Evidence | Result | Remaining |
|---|---|---|---|---|---|---|
| `heap_file.c` `heap_mvcc_log_redistribute` (DELID value + byte order, `packed_delid`) | writer bytes equal redo reads; crumb lifetime; alignment | recovery (opus) | systems (sonnet), HA (sonnet) | S1, S2; TC 43/43 with redo executed | safe | none |
| `heap_file.c` `heap_rv_mvcc_redo_redistribute` (initializer, `data_buffer` scope, assert) | redo header correct; no use-after-scope; assert always holds | recovery (opus) | systems (sonnet), HA (sonnet) | S3, S4, S5 | safe | none |
| `RVHF_MVCC_REDISTRIBUTE` consumers (undo, dump, TDE, vacuum, CDC, flashback, HA applier) | no consumer depends on the changed bytes | recovery (opus), Q2 | HA (sonnet), Q2 | S6: reader inventories agree | safe | none |
| `locator_sr.c` `redistribute_partition_data` (`insert_index_keys`, new `goto exit`) | heap/index consistency for every snapshot; unique, FK, vacuum, checkdb, undo consistent | concurrency (opus), Q1 | systems (sonnet), Q1 | S7–S14; C1 replay (level 5) | **C1 confirmed (P3)**; otherwise safe | optional wording fix |
| `locator_sr.c` `locator_insert_force` doc comment | documentation accuracy | systems (sonnet) | — | S7 | minor note (SYS-1) | optional |
| Error path of the new `or_mvcc_get_header` check | no leak or OOS publication imbalance | systems (sonnet) | — | S14 | safe | none |
| `execute_schema.c` `do_redistribute_partitions_data` (unchanged caller) | REORGANIZE keeps indexes; REMOVE and COALESCE rebuild them | concurrency (opus) | systems (sonnet) | S10 | confirmed | none |
| HA / statement replication / CDC | no replicated or CDC-visible change | HA (sonnet) | recovery (opus) | S15 | not applicable | none |
| Storage / performance | per-row cost of the header parse and 8-byte pack | systems (sonnet) | — | estimate from code only | negligible | none |
| TC `cbrd_28107.sh` | rulebook, logic, flakiness, fails on base | HA+TC (sonnet) | systems (sonnet) ran it | rulebook checked by hand; TC run 43/43 | pass; 6 P3 notes | optional |

## Shared challenges

| Question | Seat A | Seat B | Independent results | Coordinator |
|---|---|---|---|---|
| Q1: is the DELID-valid insert with `has_index=false` consistent for every snapshot, unique, FK, vacuum and checkdb? | concurrency (opus): yes, except C1 (R's own RR snapshot) | systems (sonnet): yes; noted the old-snapshot gap as base-identical | Differed on R's own snapshot | Replayed: C1 reproduces on head and is absent on base-equivalent |
| Q2: do writer and every reader of the redo data agree? | recovery (opus): yes | HA (sonnet): yes | Agree; same reader inventory | Accepted (source level 3 plus TC redo run) |

## Not applicable or not run

- **Separate storage/perf seat:** folded into systems. The change adds no I/O or locking.
- **TC run on base:** the author reports base NOK. Not repeated here.
- **Release build and ASAN:** not run; see the report.
- **Global unique index plus REORGANIZE promotion:** not traced end to end (U2). Independent of the DELID branch.
