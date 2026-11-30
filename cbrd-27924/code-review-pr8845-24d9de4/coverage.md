# Coverage: PR #8845 at 24d9de4fde4b58e5eb0412c5f9eea17adae2940a (attempt 2)

| Path or invariant | Primary owner | Also checked by | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| Delta `compactdb_sr.c`: `not_check_fk = true` (F1 fix) | R2 systems (sonnet) | Coordinator | Level 3 (only use at `locator_sr.c:8046`, read-only check, NULL keys skipped) + level 5 replay | F1 fixed | — |
| Delta `compactdb.c`: per-class `class_failed_objects` (F2 fix) | R2 | Coordinator | Level 3 (all writers of `failed_objects` lie between snapshot and drop) + level 5 replay | F2 fixed | — |
| Delta `compactdb_sr.c`: `OID_SET_NULL (&ref_class_oid)` (F3 fix) | R2 | — | Level 3 (`heap_file.c:7524-7528`) | F3 fixed | — |
| Delta: new includes, `SA_MODE` guard | R2 | — | Level 2 + build log (cubrid and cubridsa targets) | Cleared | — |
| Per-row sysop: abort restores heap, OOS chains, index entries | R1 recovery/OOS (opus) | R2 (independent) | Level 5: injections at locator_sr.c:7969, 7978, 8004; OOS record counts; index value counts; md5; checkdb | Holds | — |
| **Shared question:** no postpone from an aborted sysop runs at commit; stack balanced on every error return | R1 | R2 (independent) | Level 5 (traces, coordinator replay) for exercised paths; level 2-3 for callee-internal error exits | Holds on exercised paths | Optional: inject inside `oos_insert_many` / `btree_insert_internal` (U-1) |
| Attach transfers postpones to the transaction | R1 | R2 | Level 5 (`posp_nxlsa` trace, reclaims of rows 2, 4, 5) | Holds | — |
| Crash restart at 4 points (before abort, after abort, at commit, during commit postpone) | R1 | Coordinator (kill d) | Level 5 | Holds | — |
| OOS publication reset before abort; plain abort vs defer-wake | R1 | R2 | Level 3 | Harmless / correct in SA | — |
| Error path to the caller (`ASSERT_ERROR`, `er_clear`, next row) | R2 | R1 | Level 3 + level 5 | Cleared | — |
| `heap_file.c` asserts, `boot_sr.h` | Attempt 1 | — | Unchanged by the delta | Cleared in attempt 1 | — |
| HA, replication, CDC; server mode | — | — | SA-only function, no replication log | Not applicable | — |
| Performance (F5) | — | — | Model only | Carried-over note | Optional measurement |
| Pre-existing: PE-1 (reproduced), PE-4 (new, observed by both), PE-2 (unverified, now contained for compactdb) | R2 / R1 | — | Level 5 / level 5 / level 3 | Not attributed to this PR | Separate tickets |

Missing second checks: none for the shared question (opus and sonnet answered independently; both yes). Not run: release build, callee-internal fault injection (U-1), PE-2 relocation failure path.
