# Coverage: PR #8845 at e6cea5272c7e6d8d93b0dbd68c46bd37056f2537

| Path or invariant | Primary owner | Also checked by | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/executables/compactdb.c`: removal of `desc_obj_to_disk`, `heap_update_logical` and `update_indexes`; failure counting in `disk_update_instance` and `process_object` | R1 systems (opus) | R2 | Source plus executed probes (level 5) | F1 (via the callee), F2, PE-1 | Fix F1. F2 is optional. |
| `src/storage/compactdb_sr.c` `boot_compact_rewrite_instance`: error paths, cleanup, scan-cache aliasing | R1 | R2 | Level 3 | Cleared. F3 is in the pre-existing helper. | Optional F3 fix. |
| Foreign-key and index maintenance in the rewrite (`locator_update_force`, `locator_update_index`, `locator_check_foreign_key`) | R1 | R2 (its statement was disproven) | Level 5 replay | F1 | Fix F1. |
| OOS chain lifecycle (HOME, NEWHOME, BIGONE), abort, restart postpone | R2 recovery (sonnet) | R1 | Level 3 | Cleared for this change. PE-2 is pre-existing. F4 covers missing per-row atomicity. | PE-2 fault injection (separate ticket). |
| Rejection with `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE` before any write | R2 | — | Level 3, plus the PR's TC claim | Cleared | — |
| `src/storage/heap_file.c` `heap_may_write_bigone` asserts (4 sites). **Shared challenge:** can a user-class row reach these branches? | R2 and R1, independently | — | Level 3 from both | No reachable path, except HA apply of a pre-rule image (PE-3) | — |
| `src/transaction/boot_sr.h` declaration, SA_MODE guard | R1 | — | Level 2 | Cleared. The declaration and definition are both under `SA_MODE`, and `compactdb.c` is SA-only. | — |
| Concurrency and locking (SA single user, `LOCATOR_LOCK_AT_SELECT`, `UPDATE_INPLACE_CURRENT_MVCCID`) | R1 | — | Level 3 | Cleared | — |
| HA, replication, CDC | R1 | R2 | Level 3 | Not applicable. SA writes no replication log, and supplemental logging is unchanged. | — |
| Performance and transaction size | R2 | R1 | Model only | F5 | Optional measurement on a large table. |

Missing second checks: none for the shared question. F1 base attribution and PE-2 were not executed on a base binary.
