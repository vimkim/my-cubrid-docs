# Coverage: CUBRID/cubrid#8984 review at head `368c7e6a42`

Snapshot: base `7ccb5bc867707a637f8bd82ea8dbf30522b3466f`, head `368c7e6a42858e99bebb077165cb55eb62b5a987` (the merge base equals the base). Report: [report.md](report.md).

## Changed paths

| Path / hunk | Primary owner | Invariant | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| `src/storage/double_write_buffer.cpp` `dwb_create_internal` (+2) | Systems (Sonnet) | every `fileio_format` `NULL_VOLDES` exit has an error set; the failure path frees nothing it does not own; flags are restored | source enumeration of 7 exits (both reviewers); coordinator probes A and B on the debug head | holds | none |
| `src/storage/file_io.c` `fileio_synchronize_directory` (+1) | Systems (Sonnet) | message argument count; errno lifetime; single caller | message catalog; `fileio_open` trace; `git grep` (1 caller); probe B (`Permission denied`) | holds | none |
| `src/transaction/boot_sr.c` `boot_create_all_volumes` (+3/-1) | Systems (Sonnet), Recovery (Opus) | `error:` label does not depend on `error_code`; createdb cleanup removes everything | source trace to `boot_remove_all_volumes` → `logpb_delete`; the author's T2 | holds | none |

## Affected invariants and boundaries

| Boundary | Owner | Evidence | Result |
|---|---|---|---|
| Restart: DWB repair durability before the unformat; the failed restart does not touch the log header | Recovery (Opus) | source order; probe A (`cmp` shows `_lgat` unchanged, C2 restarts normally) | holds |
| `boot_restart_server` error path reached from the DWB step | Recovery (Opus) | already reachable in base; `log_final` returns early; daemon destroy is NULL-safe | holds |
| restoredb / restoreslave | Recovery (Opus) | `is_restore_incomplete` mark and the `ER_LOG_RESTORE_INCOMPLETE` gate; the author's T8 | holds; note N1 |
| SA utilities, copydb, deletedb, patchdb | Recovery (Opus) | entry-point enumeration | intended fail-fast; deletedb and patchdb unaffected; note N2 |
| Concurrency (DWB structure modification at boot) | Recovery (Opus) | daemons start after the DWB step; flags are restored | not exposed |
| HA (replication, log shipping) | Recovery (Opus) | DWB writes no log records; the node does not start | not applicable beyond node availability |
| Storage / performance | Systems (Sonnet) | error-branch-only code | no effect |

## Shared challenge

Question: "Does any boot or utility path that previously succeeded now fail in a way that leaves durable state worse than failing fast, and does any `fileio_format` `NULL_VOLDES` path return without an error set?"
Owners: Systems (Sonnet) and Recovery (Opus), each answering independently. Both answered no, with independent traces. The coordinator added probes A and B.

## Not run / limits

- The coordinator did not rebuild base. Base behavior is attributed from source and from the author's base runs.
- Not run by the coordinator: createdb, restoredb, release build, and server-mode `cubrid server start`. The author's T1–T8 cover them, and the reviewers checked them in source.
- Windows is not covered (informational only).
- No reviewer dropouts.
