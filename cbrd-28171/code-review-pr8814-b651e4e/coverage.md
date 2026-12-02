# Coverage — #8814 / #5243

| Path or invariant | Owner | Invariant | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| `page_buffer.c` 3013–3018 (`pgbuf_remove_thrd_holder` failure) | reviewer-engine | tracker count equals `fix_count`; the page is already unfixed | source, level 3 | OK | none (unreachable in debug: `assert_release` fires first) |
| `page_buffer.c` 3033–3038 (`pgbuf_block_bcb` failure) | reviewer-engine | S-A, S-B | source, level 3; CI TC PASS | OK | fix_count > 1 not exercised (optional) |
| `pgbuf_block_bcb` / `pgbuf_timed_sleep` / `pgbuf_wakeup_reader_writer` (shared question S-B) | reviewer-engine (opus) + coordinator (independent) | grant and give-up serialized by the entry lock | both independently: holds for timeout and interrupt; exceptions R1 and R2 | OK | R1 and R2 pre-existing; separate issue |
| `resource_tracker.hpp` decrement / pop_track | reviewer-engine | no over-free; per-level map | source, level 2 | OK | — |
| SERVER_MODE / SA_MODE / NDEBUG builds | reviewer-engine | compile scope | source, level 2; CI release and debug builds SUCCESS | OK | — |
| `pgbuf_latch_bcb_upon_fix` promote_needed (excluded by author) | reviewer-engine | scope decision | source, level 2 | separate issue (E1, R3) | — |
| TC `cbrd_28171.sh` path reachability and verdict | reviewer-tc (sonnet) | reaches the changed path; no always-pass | source, synthetic awk, CI PASS 27.4 s | OK | — |
| TC conventions and cleanup | reviewer-tc | CTP conventions | source and peers | OK with nits T2, T4 | — |
| Recovery | n/a | — | the diff touches no WAL, log record or undo/redo | not applicable | — |
| HA | n/a | — | no replication or log-stream change | not applicable | — |

The shared challenge (S-B) had two independent seats: reviewer-engine on opus and the coordinator on opus, each reading source independently. A second-model diversity seat was not added because of the diff's size.
