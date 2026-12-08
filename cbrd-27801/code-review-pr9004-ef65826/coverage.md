# Coverage: CUBRID/cubrid#9004 @ ef6582603305 (+ cubrid-testcases#4789 @ 0d7fd88601e7)

| Path / invariant | Primary owner | Second owner | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/transaction/locator_sr.c` hunk 11472-11511: `new_dbvalue` overwrite, ownership, cleanup | Systems (opus) | HA (sonnet), Q1 | Path argument; `heap_attrvalue_get_key` entry assertion; no leak in the probe runs | Safe (L3) | none |
| New error branch 11482-11486 and the `error:` label | Systems | HA | Source; pre-existing `repl_old_key` free issue (N2) | Not introduced (L3) | optional separate issue |
| MIDXKEY domain of the OOS key compared with the `RVREPL_DATA_UPDATE` and INSERT keys | Systems | HA | Same producer; runtime keys byte-identical | Safe (L5) | none |
| Producer `repl_log_insert_internal` / `or_pack_mem_value` | HA | Systems | Source + head/base log scan (37/37 vs 13/27 empty) + coordinator replay (19/19) | Fixed (L5) | none |
| Consumer: applier `repl_key_unpack_log`, `xlocator_repl_force` | HA | — | Source only | Accepts a valid key (L3) | 2-node apply was not run by reviewers; the author's table covers it |
| All UPDATE paths (normal, multi-row, MERGE, FK action, partition) | HA | Systems | Source + runtime per scenario | Non-empty keys (L5) | none |
| Log/protocol compatibility | HA | — | Source + base log | No format change (L3/L5) | none |
| Stale secondary-index key (secondary claim) | Systems | HA | Base `0x4e` vs head `0x3e8` | Confirmed (L5) | none |
| Storage / performance (second key build) | Systems | — | Source model | Not material (L2/L3) | none |
| Recovery (WAL, undo/redo) | Systems (combined) | — | `repl_log_insert` appends only to `tdes->repl_records` | N/A (L2) | none |
| Concurrency (locks, latches) | Systems (combined) | — | No new lock; same OOS read latching as the loop | N/A (L2) | none |
| Build variants | HA | Systems | Debug build of engine targets; static check clean; release not built | Debug OK | release not built (the hunk has no `#if` and no assertion-only logic) |
| TC #4789 rulebook, answer match, determinism | TC (sonnet) | coordinator spot check | Direct reading; md5 recomputed; rules-check PASS on a reconstruction | Acceptable | T1–T7 non-blocking |
| TC vs fix path / ha_repl mechanism | TC | Systems (partition move) | Source + CTP converter reading | Cases 2–5, 7, 9a, 11 reach the fix; 9b does not | T2 comment |

Shared challenge Q1 (Systems/opus and HA/sonnet, answered independently): both concluded the OOS keys are non-empty and correct on all paths, with no leak or dangling pointer on success and only the pre-existing `repl_old_key` error-path issue. The HA answer has runtime evidence.

Not-applicable roles: a separate Recovery seat and a separate Concurrency seat were not launched. The change only rebuilds a DB_VALUE and appends to the transaction-private replication record array. It writes no log record and takes no lock or latch beyond the loop's existing pattern.

Missing checks: a 2-node master→slave apply, a release build, and error injection for N2.
