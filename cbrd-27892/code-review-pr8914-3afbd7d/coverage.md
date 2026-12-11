# Coverage — engine #8914 @3afbd7dbb4 / TC #5397 @bf4c057d2f

All reviewers are read-only source reviewers. "Level" is the evidence level from reviewers.md (2 = source locations, 3 = full path argument, 4 = executed probe).

| Path / invariant | Primary (model) | Secondary | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| heap_file.c `heap_relocate_workspace_lobs`: move/copy decision, locator states, failure revert | Recovery (opus) | Storage (sonnet), shared Q1 | level 3 | No loss caused by relocation itself. Gap N2 (handle reuse after rollback). Pre-existing N1 widened. | N1: merge-order coordination with #8851. N2: optional fix. |
| heap_file.c record rebuild, `heap_prepare_record_keep_header`, OOS, path helpers, `heap_lob_owner_class`, transform changes; heap_file.h | Storage (sonnet) | Systems (C level) | level 3 | Cleared | — |
| locator_sr.c `locator_finalize_oos_record` | Storage | HA (applier exclusion) | level 3 | Cleared | — |
| locator_sr.c `xlocator_relocate_lobs` / `heap_object_relocate_lobs` | Concurrency (opus) | Recovery, Storage | level 3 | Cleared. N5, N7 and N8 are P3. | — |
| locator_cl.c `locator_mflush` decache, `locator_internal_flush_instance` | Concurrency (opus) | Systems (sonnet), shared Q2 | level 3 for the head chain; level 4 for the preconditions on a base-equivalent build | **U1, material unverified risk** | Replay on a head debug build (probe in report), or fix |
| execute_schema.c `do_promote_partition_list` | HA/DDL (sonnet) | Concurrency | level 3 | Cleared | — |
| es_posix.c move (link/unlink/rename fallback) | Systems | Recovery | level 3 | Cleared. N9 nits. | — |
| elo.c | Systems | Recovery | level 3 | Cleared | — |
| network.h, network_interface_cl/sr, network_sr.c, xserver_interface.h | Systems | HA (compatibility) | level 2-3 | Cleared | — |
| boot_sr.c/.h | Recovery | Systems | level 2 | Cleared | — |
| transaction_transient.cpp/.hpp | Systems | Concurrency | level 2 | Cleared | — |
| HA replication, applier, PROMOTE replication | HA (sonnet) | — | level 3 | Cleared. N10 is pre-existing in kind. | No slave measurement |
| TC #5397 `cbrd_27892.sh` | TC (sonnet) | Coordinator (CI history) | Rules check plus manual rulebook review; CI PASS at the exact head pair | No blocking finding. T1-T6 are P3. | T1 (title) before merge handoff |

## Shared challenges

| Question | Seats | Independent results |
|---|---|---|
| Q1: can a committed row reference a deleted file after relocation, commit or rollback? | Recovery (opus), Storage (sonnet) | Both say "yes" through the pre-existing `TRANSIENT_DELETED` partial-rollback hole (N1, reproduced on develop). Recovery adds N2 and N3. Both found no loss from the relocation mechanism itself. |
| Q2: can the post-flush decache free or lose an object still in use? | Concurrency (opus), Systems (sonnet) | Both say "yes", and both found the same chain (U1). Both cleared the other paths. |

Standards and spec conformance: checked by the coordinator. The protocol addition follows `src/communication/AGENTS.md`. The TC placement follows the shell rulebook.

## Not covered

- No head execution of any kind (compilation forbidden).
- No static-check output.
- MERGE and duplicate-target multi-table UPDATE were not probed for U1.
- No HA slave run.
