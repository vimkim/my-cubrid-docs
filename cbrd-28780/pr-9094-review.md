# Code review: CUBRID/cubrid#9094 at `cc67e3fbf3`

Review of [CUBRID/cubrid#9094](https://github.com/CUBRID/cubrid/pull/9094), "[CBRD-28780] Stop the daemons that still log before the shutdown flushes the log for the log writers" (author `hornetmj`). This is the first full review, engine only. Both TC PRs (cubrid-testcases#4903 and cubrid-testcases-private-ex#5646) are empty drafts with 0 changed files and were not reviewed.

**Result:** `no-confirmed-findings`. Within the inspected scope there are no P0–P2 defects. Two P3 notes are non-blocking: one is an unproven shutdown-timeout ordering note, the other an older race that cannot be reached here.

**Follow-up review required:** no. Every assigned invariant has a complete source-path argument (evidence level 3), and the main safety fact was replayed by the coordinator against the pinned source. No material risk remains unresolved. Local runtime replay was not run (see [Limits](#limits)).

## Snapshot

| Item | Value |
| --- | --- |
| Comparison | `git diff 63904583d1a10a120b2aa16e34657ac26c233dde cc67e3fbf359b461780950c0ee8b7c635526db0a` |
| Merge base (reviewed base) | `63904583d1a10a120b2aa16e34657ac26c233dde` |
| PR `baseRefOid` at snapshot | `4e31264a899941baa1b3e8770fd78945d6939169` (develop moved past the merge base; the review is pinned to the merge base) |
| Head | `cc67e3fbf359b461780950c0ee8b7c635526db0a` |
| Patch | 1 file, `src/connection/server_support.c` +13/-0. No renames, deletions, submodules, or binaries |
| Snapshot time | 2026-12-11T15:12Z |

## The change

In the shutdown part of `css_init` ([server_support.c:731-738](https://github.com/CUBRID/cubrid/blob/cc67e3fbf359b461780950c0ee8b7c635526db0a/src/connection/server_support.c#L731-L738)), after `cubload::worker_manager_stop_all ()` and before `serial_flush_cache_pool_replicated`, `logpb_force_flush_pages`, the debug `assert (!log_prior_has_worker_log_records)`, and `css_stop_all_workers (THREAD_STOP_LOGWR)`, the PR now calls:

- `heap_bestspace_daemon_destroy ()`
- `dblink_2pc_daemon_stop ()` (under `#ifdef CCI_XA`)

`xboot_shutdown_server` still calls both later ([boot_sr.c:3169](https://github.com/CUBRID/cubrid/blob/cc67e3fbf359b461780950c0ee8b7c635526db0a/src/transaction/boot_sr.c#L3169), [3211](https://github.com/CUBRID/cubrid/blob/cc67e3fbf359b461780950c0ee8b7c635526db0a/src/transaction/boot_sr.c#L3211)). The intent: from the flush until the log writers stop, only the system transaction (trid 0) may append. The bestspace daemon, which logs as a system worker with trid ≤ -2, previously broke that, and the debug assert caught it.

## Safety facts and effects outside the diff

| ID | Safety fact | Evidence (pinned source) | Level | Owner |
| --- | --- | --- | --- | --- |
| SF1 | Both stops are idempotent, so the second call in boot shutdown does nothing. | `manager::destroy_daemon (daemon *&)` returns on NULL ([thread_manager.cpp:206-218](https://github.com/CUBRID/cubrid/blob/cc67e3fbf359b461780950c0ee8b7c635526db0a/src/thread/thread_manager.cpp#L206-L218)) and `destroy_and_untrack_resource` nulls the pointer after stop and delete (thread_manager.hpp:453-471). Both stop functions null-guard their context manager, and `dblink_2pc_daemon_stop` guards the queue as well ([heap_file.c:24047-24060](https://github.com/CUBRID/cubrid/blob/cc67e3fbf359b461780950c0ee8b7c635526db0a/src/storage/heap_file.c#L24047-L24060), [dblink_2pc_daemon.c:736-783](https://github.com/CUBRID/cubrid/blob/cc67e3fbf359b461780950c0ee8b7c635526db0a/src/query/dblink_2pc_daemon.c#L736-L783)). | 2 | systems, recovery |
| SF2 | A stop joins the daemon after the current round, and deletes the context manager only after the daemon has retired its context. A round is never cut short, so no system operation is left open. | `daemon::stop_execution` stops the looper, wakes, and joins (thread_daemon.cpp:90-104). `is_stopped` is checked only between `execute ()` calls (thread_daemon.cpp:227-246). Every bestspace round that calls `begin_work` reaches `end_work` (heap_file.c:23829-23905). | 3 | systems, recovery |
| SF3 | Retiring the daemon's system worker (`on_daemon_retire` → `retire_system_worker`) appends no log record. | thread_entry.cpp:457-470; `~log_system_tdes` → `systdes_retire_tdes` (log_system_tran.cpp:104-128). | 2 | systems, recovery |
| SF4 | Nothing pushes onto the freed 2PC queue after the early stop. A push would trip the debug `assert (global_tran_queue != NULL)` in `global_tran_queue_push`. | Producers are `log_2pc_commit_first_phase` (log_2pc.c:659), the restart scan (dblink_2pc_daemon.c:346, before `css_init`), and the daemon's own retry (dblink_2pc_daemon.c:446, joined). Request workers are already stopped. The shutdown abort takes `log_2pc_commit (…, LOG_2PC_EXECUTE_ABORT_DECISION)` (log_manager.c:5888), which skips phase 1 and runs only phase 2 under `CCI_XA` ([log_2pc.c:900-941](https://github.com/CUBRID/cubrid/blob/cc67e3fbf359b461780950c0ee8b7c635526db0a/src/transaction/log_2pc.c#L900-L941)). `dblink_2pc_daemon_get_pending` handles a NULL queue. **Coordinator replay:** re-read log_2pc.c:895-945 and log_manager.c:5880-5892 at the head and confirmed. | 3 | both seats (shared question) |
| SF5 | Nothing waits for the bestspace daemon to make progress. Later shutdown steps work while it is stopped. | `heap_Bestspace_daemon` is referenced only by init and destroy, and nothing calls `wakeup ()` on it. `bestspace_registry::quiesce` and `wait_work_locked` wait only for work already in progress (bestspace.cpp:2257-2300, 2444-2457). `heap_bestspace_checkpoint` does not use the daemon (heap_file.c:22956-23027). | 2-3 | systems, recovery |
| SF6 | In the window between the flush and the log-writer stop, no live thread can append with a non-system trid. | The assert fails only for a prior node with `trid != LOG_SYSTEM_TRANID` ([log_append.cpp:175-200](https://github.com/CUBRID/cubrid/blob/cc67e3fbf359b461780950c0ee8b7c635526db0a/src/transaction/log_append.cpp#L175-L200)). Daemon contexts default to `LOG_SYSTEM_TRAN_INDEX` (thread_entry_task.cpp:124-130). Every `claim_system_worker` and `logtb_assign_tran_index` user is excluded: bestspace and dblink are stopped, vacuum workers and loaddb are stopped, the vacuum master does nothing after its shutdown registration (vacuum.c:3318, 9435-9455), the serial flush runs before the flush, and online-index and CDC users live inside requests. | 3 | both seats (shared question) |
| SF7 | The new join cannot hang on a stopped worker's latch or lock. | The caller is the main thread and holds nothing. A bestspace round is bounded (`HEAP_BSMAP_DAEMON_BUDGET` plus spare) and latches pages conditionally. The dblink delete locks only rows whose coordinator has already ended locally (log_2pc.c:608-640). Users cannot lock `_db_global_tran`; the author's dba test showed `not authorized`. | 3 | systems |
| SF8 | HA: there is no protocol, log-record, on-disk, or configuration change. The daemons' last records now land before the flush and are shipped. Before, a late bestspace record sat past `eof_lsa` and was never shipped. The dblink rows generate no replication items, because `_db_global_tran` has no constraints (`or_is_replication_candidate_key` is never true for it). | log_writer.c:2213-2216, server_support.c:2501-2522, schema_system_catalog_install.cpp:1385-1411, locator_sr.c:10739, 11152 | 2-3 | recovery-HA |
| SF9 | Every build variant is consistent: `server_support.c` is server-only, `CCI_XA` is Linux plus `SUPPORT_XA` only, and the new include and call are guarded the same way as in boot_sr.c. `heap_bestspace_daemon_destroy` is declared for every mode, with a body guarded by `SERVER_MODE`. | CMakeLists.txt:636-641, cubrid/CMakeLists.txt:215, 751, 803; dblink_2pc_daemon.h:39-210; heap_file.h:910 | 2 + CI | systems |

Behavior change: the last bestspace map upkeep and the last 2PC deliveries before shutdown now run earlier or move to the next start. Leftover 2PC decisions are replayed from `_db_global_tran` at the next start ([boot_sr.c:2786-2789](https://github.com/CUBRID/cubrid/blob/cc67e3fbf359b461780950c0ee8b7c635526db0a/src/transaction/boot_sr.c#L2786-L2789)). Bestspace hints lost here cost only space, and the checkpoint at boot shutdown still writes the maps.

## Confirmed findings

None.

## Minor notes (non-blocking)

- **N-1 (P3, unproven, introduced ordering):** `dblink_2pc_daemon_execute` drains the whole queue in `while (true)` and never checks the looper's stop flag ([dblink_2pc_daemon.c:401-479](https://github.com/CUBRID/cubrid/blob/cc67e3fbf359b461780950c0ee8b7c635526db0a/src/query/dblink_2pc_daemon.c#L401-L479)). That drain is now joined before `css_stop_all_workers (THREAD_STOP_LOGWR)` and `log_abort_all_active_transaction`, and both of those call `_exit (0)` once `css_is_shutdown_timeout_expired ()` is true. A long drain to slow participants could use up `shutdown_wait_time_in_secs`. If a log writer or an abort thread were also still busy, the server would then `_exit (0)` and recover at the next start. Before the change, the same drain was joined later with no timeout at all, so this moves the cost rather than adding it. It needs a `CCI_XA` server with many queued decisions and a slow participant. Optional direction: check `css_is_shutdown_timeout_expired ()` or the stop flag inside the drain loop. Leftover entries are redelivered at the next start.
- **N-2 (P3, pre-existing, not reachable here):** `global_tran_queue_push` reads `dblink_2pc_Daemon` and calls `wakeup ()` outside `global_tran_queue_mutex` (dblink_2pc_daemon.c:580-583), which races with stop. No producer is alive at either stop site (SF4).
- **Observation (pre-existing, narrowed by this PR):** the dblink daemon's own `logtb_assign_tran_index` transaction could previously still be visible to the boot-shutdown `log_abort_all_active_transaction`. That function pushes abort tasks through `css_push_external_task` after `css_init` has destroyed the request pool. Stopping the daemon inside `css_init` removes this exposure. Not run.

## Coverage

| Path or invariant | Primary reviewer | Evidence | Result |
| --- | --- | --- | --- |
| `server_support.c` new hunk (includes, two calls, comment) | systems-concurrency (opus) | SF1, SF7, SF9 | pass |
| Daemon lifecycle: join, retire, context delete, idempotency | systems-concurrency (opus), recovery-ha (sonnet) | SF1-SF3 | pass |
| Use after stop: 2PC queue, bestspace registry, tranlist | both (shared) | SF4, SF5 | pass; coordinator replay of SF4 |
| Shutdown log contract (assert window) | both (shared) | SF6 | pass, independently by both models |
| Boot shutdown with the daemons already stopped (abort, bestspace checkpoint, `log_final`) | recovery-ha | SF3, SF5, SF6 | pass |
| HA shipping and replication | recovery-ha | SF8 | pass, source only |
| Build variants (`CCI_XA` on/off, SA, Windows) | systems | SF9 + CI debug/release builds | pass |
| Performance: shutdown latency | systems | N-1 | moved, not added; unmeasured |

Shared question, answered by both seats on different models (opus and sonnet): "Is any live non-system-trid logger left between the flush and the log-writer stop, and does stopping early break the later boot shutdown?" Both answered **no**, with matching enumerations of `claim_system_worker` and `logtb_assign_tran_index` callers.

## Verification

| Check | Result |
| --- | --- |
| Source review by two specialist agents plus coordinator replay of SF4 and SF6 at `cc67e3fbf3` | pass (level 2-3) |
| gha-ci run [48305447352](https://github.com/CUBRID/cubrid/actions/runs/48305447352) at the head: build (debug), build (release), test_medium | SUCCESS |
| Same run: test_sql, test_shell, test_sql_by_cci | FAILURE. `cubrid-tc-health pr 9094` lists 5 failing TCs: 3 strict-flaky (`bug_bts_14565`, `apis_1125`, `cbrd_28403`), 1 lax-flaky (`cbrd_28601`), 1 untriaged repeated failure (`cbrd_28643`, failing on 93 other PRs). 0 suspected new regressions. |
| code-style, cppcheck, license, pr-style | SUCCESS |
| Check TC PRs (TC Merge Gate) | FAILURE: both TC PRs are open empty drafts. This is the expected lifecycle state and not a code defect. |
| Local build, runtime repro, `cubrid-static-check` | **not run.** The requester forbade local compilation to protect server memory, and the static check needs a `compile_commands.json`, which needs a CMake configure. |

The author's evidence (PR description, not replayed): an instrumented debug repro failed 3/3 at the base and passed 3/3 at the head; a release start and stop passed.

## Limits

- No runtime execution by this review. The ordering fix rests on source argument plus CI and the author's instrumented repro.
- A `CCI_XA` server where the 2PC daemon actually logs inside the shutdown window was not exercised, by this review or by the author.
- No HA topology was run. SF8 is source only.
- N-1 depends on the `shutdown_wait_time_in_secs` value and the CCI connect timeout. No measurement was taken.

## Budget

Bounded mode with no user budget and no hard cap enforced. Two reviewer agents ran with a target of about 40 tool calls each: the systems seat used about 52 and the recovery-HA seat about 61, so the targets were exceeded and nothing enforced them. Agent-reported totals were about 137k and 191k subagent tokens. Coordinator usage was not measured.
