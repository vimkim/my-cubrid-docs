# Coverage: PR #8845 at `495191f6e1`

The comparison is `7249e2e4b4f41bb097d56529e5eadab95ef66cdd..495191f6e1634496f2b01f7323f01decf0dcac10`.

| Path / invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `src/executables/compactdb.c`: client decision, `updated_flag` reset, failure accounting, output | R1 | P1–P3, P5; coordinator H2SU #1 and #2 replays (level 5) | Pass | none |
| `compactdb.c` `compactdb_start`: pass 1 → pass 2 skip → phase 3 | R2 (shared question with R1) | h2su2 and its control, dropclass ×3, coordinator replay at head and base (level 5) | **F1 [P2]** | Skip `file_tracker_reclaim_marked_deleted` on failure, then re-review |
| `src/communication/network_interface_cl.{c,h}`, `src/base/xserver_interface.h`: SA stub, `enter_server`/`exit_server` | R1 | Source, plus SA/CS/server objects built and run (level 4–5) | Pass | Release build not compiled |
| `src/storage/compactdb_sr.c` `process_value` / `process_set` / `xboot_compact_rewrite_instance` / `compact_rewrite_needed` | R1 | P1, P3, OOS-stored SEQUENCE (level 5) | Pass | Nested collections checked from source only |
| `compactdb_sr.c` `compact_force_row`: sysop, OOS publication, postpone reclaim | R2 | Crash at attach and in commit postpone, log flushed and unflushed; OOS growth (level 5); earlier fault injection at `24d9de4fde` | Pass | none |
| `src/storage/heap_file.c`: `heap_may_write_bigone` asserts | R2 | Source of all callers, debug runs (level 2–4) | Pass | `oos_trigger_threshold` edge is source only |
| Concurrency | R2 | Source (level 2) | N/A (standalone) | SA exclusivity not executed |
| HA | R2 | `log_comm.c:272-276` (level 3) | N/A | none |
| Storage / performance | R2 | OOS page measurements | No regression vs `UPDATE` | Per-row cost not measured |
| Standards and specification (PR body, TC `cbrd_27924`, message catalog IDs 15 and 42) | Coordinator, R1 | Source | Pass; the TC does not cover the F1 case | Add a dropped-class case to the TC |

**Shared question.**
- R1 (opus) and R2 (sonnet) answered independently. Both found that pass 2 is protected.
- R2 found the pass-3 gap (F1).
- R1 found PE1, which is pre-existing.

**Not-applicable domains.** HA and concurrency (reasons above).
