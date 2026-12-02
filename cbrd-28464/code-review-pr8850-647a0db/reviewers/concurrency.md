# PR #8850 concurrency / connection-lifetime review (head 647a0db69e)

<!-- Saved verbatim by the coordinator from the in-process reviewer's final text (model: opus). -->

**Verdict:** I found no P0, P1 or P2 defect. The reorder in `css_server_task::execute` is safe. The new `has_working_task()` wait closes the reuse window it targets, and the new `assert` cannot fire. I record three P3 items. None is a blocker, and none is a new hang caused by this PR.

## Pinned identity (verified)
```
$ git rev-parse HEAD                      -> 647a0db69ea0202d9bfd8110df5202081cffa589
$ git merge-base HEAD 26c69b7c69...       -> 26c69b7c6962fc56f69a7273a6b2fb225e1a030e
$ gh-pr-info -> {"baseRefName":"develop","headRefName":"CBRD-28464","headRefOid":"647a0db69e...","number":8850,"state":"OPEN"}
```
- The patch has 76 lines and changes four places: `network_sr.c`, `connection_support.cpp`, `server_support.c`, and `log_manager.c`.
- The `log_manager.c` change is the second commit's `cdc_make_loginfo` connection-status check.

## Inspected paths
**Connection worker and close path**
- `connection_worker.cpp`: `requires_client_info` / `is_registering_client` at 845-861, `has_remaining_tasks` 863, `start_connection_close` 887, `retry_connection_close` 918-942, `handle_connection_close` 944-1124, `ha_close_all_connections` 1168, `close_failed_takeover` 1524, `handle_message_queue_shutdown_client` ~1733-1783, `handle_transmission` 2290-2360, `finalize` 2519, `finalize_resources` 2550.
- `send_packet` blocker and room waits: 500-555 and 170-200.

**Request tasks and server shutdown (`server_support.c`)**
- `css_push_server_task` 2155-2171, `execute` 2181-2218, `css_server_external_task` 2220.
- `css_internal_request_handler` 528-575, `css_end_server_request` 1192, `css_block_all_active_conn` 408.
- `css_shutdown_all_conn_except_log_writer` 440-500, the `css_init` shutdown sequence 698-760, and the count mapfunc 2642-2706.

**Connection entries (`connection_sr.c`)**
- `css_initialize_conn` 256, `css_prepare_shutdown_conn` 341, `css_shutdown_conn` 361, `css_dealloc_conn` 658, `css_free_conn` 880.
- `css_shutdown_conn_by_tran_index` 1339, `css_return_queued_data_timeout` 2499, `css_remove_all_unexpected_packets` 2822, `css_request_shutdown_conn` 3042.

**Other paths**
- `coordinator.cpp` 625-685 (RETURN_TO_POOL → `css_free_conn`); `master_connector.cpp` 830-900 (reuse through `css_make_conn`).
- Thread pool: `thread_worker_pool_impl.hpp` 640-670 and 750-810 (stop and retire paths), `execute_current_task` around 1844; `thread_manager.cpp` 181.
- CDC: `log_manager.c` producer 11711-11770, `cdc_pause_producer` 14969, `cdc_make_loginfo` 16660-16810, owner claim/end 15650-15775; `network_interface_sr.cpp` 13300-13355 (takeover).
- Kill-transaction callers: `log_tran_table.c` 6286 and 6472.

## Invariants and safety facts
| # | Fact | Evidence | Level |
|---|---|---|---|
| F1 | `working_task_count` is incremented in `css_push_server_task` before the push (server_support.c:2166-2167) and decremented once, as the last statement of `execute` (2217). `end_working_task` has one caller (grep). | grep output | 3 |
| F2 | A pushed task is retired without `execute` only when `begin_task_submission` fails or `stop_execution` drains queued tasks (thread_worker_pool_impl.hpp:644-647, 663-666, 805). Both happen only after `SUBMISSION_STOP_FLAG` is set, and that flag is set only by pool stop/destroy. The destroy happens after `connections.finalize()` in shutdown (server_support.c:744-754). | code | 3 |
| F3 | A connection entry is reused only through `css_make_conn` → `css_initialize_conn` (connection_sr.c:612). That runs only on the master-connector thread (master_connector.cpp:366/733/882). The other `css_initialize_conn` calls (842/864/893) use fresh `new css_conn_entry` objects. `connector.stop()` runs before any shutdown close (server_support.c:702-705). | code | 3 |
| F4 | A close is completed only by the connection worker. It requires `net_server_active_workers()==0` (connection_worker.cpp:1042), which at head now includes `has_working_task()` unless the server is shutting down (network_sr.c:1145). The entry is then freed later by the coordinator (coordinator.cpp:683). | code | 3 |
| F5 | The close retries on a timer: `retry_connection_close` re-enqueues SHUTDOWN_CLIENT with a 1 ms timer (connection_worker.cpp:934-941; `LOW_LATENCY` = 1 ms, connection_worker.hpp:75). Every attempt that does not finish re-enqueues, so finishing never depends on one wake-up. | code | 3 |
| F6 | Each SHUTDOWN_CLIENT handling sets `ctx->m_ignore = item.ignore` (1777), then the retry captures `ctx->m_ignore` (929) on the same thread with nothing in between. So each retry chain keeps its own ignore level. | code | 3 |
| F7 | `css_end_server_request`, called at close start (1015), wakes every `data_wait_queue` waiter through `css_remove_all_unexpected_packets` (connection_sr.c:2833 → wakeup at 2081). A waiter that arrives later sees `status != CONN_OPEN` and returns (2515). A task is pushed only after its data packet arrives (connection_worker.cpp:2020-2023, 2062-2067). | code | 3 |
| F8 | Before the PR, `is_registering_client` (860) already made the close wait on `has_working_task()` for connections without a transaction index that are not the CDC session owner. The PR newly adds the wait only for (i) the CDC owner connection and (ii) connections with a transaction index. | code | 3 |

## Q-A (liveness): can the new wait make a close never finish?
**No new unbounded wait from the change itself.** The new wait matters only where a task of connection X is not already counted by the thread count. That means CDC owner tasks plus short tail windows of other tasks.

- **Self-close with wait.** The only `css_request_shutdown_conn` call with a wait is `css_shutdown_conn_by_tran_index(tran, 10)` (log_tran_table.c:6286, 6472). The wait is bounded at 10 s (`wait_for`, connection_worker.cpp:769-772). When a session kills its own transaction, the caller task was already counted by the thread count (TS_RUN, same tran_index), so this case is not new. That function holding `ACTIVE_CONN_ANCHOR` exclusively for up to 10 s is also not new.
- **Waits for client data (method/SP callbacks, `css_receive_data -1`).** These are woken at close start (F7). Room waiters are woken at 1036 and re-check `status` (180-183).
- **`m_blocker` waits.** A send with `wait_time != 0` waits on the transmission blocker, which is woken only by a full drain, a transmission error, or close completion (1090/1104). The only infinite-wait caller is `slock_dump` (`TIMEOUT_INFINITE`, network_interface_sr.cpp:3446), which runs on a connection with a transaction and so was already thread-counted. A stalled peer that stays alive and stops reading can hold that close forever, but that is not new.
- **CDC waits.**
  - The extraction wait now exits within about 1 s once status is not OPEN. Otherwise it ends at `extraction_timeout`. The server does not validate that value (network_interface_sr.cpp:13200); libcubridlog limits it to 0..360 (cubrid_log.c:197).
  - The `consumed_queue` loop (16781-16784) spins on `cdc_wakeup_producer` until the producer resets the count (11760). It is finite as long as the producer is alive.
  - LOG_CS waits are bounded by the lock holder.
  - `cdc_pause_producer` (14975) polls forever until the producer reaches WAIT. See C-3.
- **CDC takeover.** No cycle. The new task's claim never blocks (15660-15690). It requests the old connection's close without waiting (13329). Nothing the old task waits for is held by the new task. See C-1 for the latency gap.
- **Lock waits on connections without a transaction.** Unregistered clients were already waited for (F8). CDC tasks do not take transaction locks, so this case does not apply.
- **Worker TERMINATING / finalize.** `worker::finalize` loops until `m_context` is empty (2519-2535). It runs only from `connections.finalize()` after `css_start_shutdown_server()` (server_support.c:702 → 754), where the new term is skipped. The same holds for `css_shutdown_all_conn_except_log_writer`. `ha_close_all_connections` and `close_failed_takeover` only request or enter the retrying close; neither needs it to finish synchronously.

## Q-B (safety after the reorder)
- After `end_working_task()` (2217), `execute` returns.
  - `css_server_task` has no `retire` override and only holds a reference member (149-166), so deleting it does not touch the connection.
  - `thread_ref.conn_entry` was set to NULL earlier (2205), and `session_p` is a local that is never used again.
  - Pool post-processing (`execute_current_task` → `retire_current_task`) does not touch the connection.
- Access is safe between `start_request` (pending→0) and `end_working_task`: the working count stays ≥1 for the whole `execute`, and the close requires 0 (F4).
- `css_request_shutdown_conn(&m_conn)` runs while the count is held. It reads `worker`/`context` under `cmutex`, and the close clears them under the same `cmutex` (1087-1095).
- Each counter is changed exactly once per task outside shutdown (F1, F2). Tasks that are discarded leak counts only after pool stop, when shutdown already bypasses the count.
- `css_server_external_task` (2220) does not use the counts. It is pushed only by `log_abort_all_active_transaction` (log_manager.c:1781) during shutdown. That gap is not new and is unaffected.

## Q-C (lost wake-up)
**No lost wake-up.** Every place that sets `CONN_CLOSING` either is already inside a retrying close or sets it from the same task thread, so that task sees its own write at its check (program order):

| Setter | Location | Why it cannot be lost |
|---|---|---|
| `handle_connection_close` | 988 | It is the retrying close itself |
| `css_shutdown_conn_by_tran_index` | connection_sr.c:1355 | Enqueues the close itself |
| `close_failed_takeover` | 1531 | Requests the close at 1544 |
| `css_end_server_request` | server_support.c:1200 | Called from the close (1015), from the same task (network_interface_sr.cpp:9879), or from `css_block_all_active_conn` (shutdown only; `css_shutdown_all_conn_except_log_writer` requests every close) |
| `xboot_notify_unregister_client` | boot_sr.c:3558 | Same task thread |

- The window "task sees OPEN, another thread sets CLOSING, task decrements" is therefore harmless.
- The old order (decrement, then check) had a symmetric window for the same setters, so the reorder does not make this worse.
- `status` is a plain `int` (connection_defs.h:474) read without the lock at 2212. That was already true before the PR. Correctness relies on F5, not on that read.

## Q-D (shutdown)
- During shutdown the close skips the pending/working terms (network_sr.c:1145; the same was true before the PR for pending). A CDC task, or a task in its tail window, can therefore touch an entry that `css_free_conn` has released. This is not new. The memory is the `css_Conn_array` block, which is not freed until `css_final_conn_list`, and `css_request_shutdown_conn` exits early when `worker == nullptr`. The only true use-after-free would be a task that outlives the pool-stop timeout until `css_final_conn_list`, also not new.
- **The new `assert(working_task_count > 0)` cannot be reached.** It needs either a reset through `init_working_task` while a decrement is still outstanding, or a decrement without an increment.
  - A reset happens only on reuse (F3), and reuse cannot happen after `connector.stop()`.
  - Outside shutdown, F4 forbids freeing while the count is >0.
  - `css_dealloc_conn` and `css_shutdown_conn` do not reset the count.
  - Every decrement is paired with an increment (F1).

## Q-E (connections with a transaction, broker CAS)
- **Added waits.** The thread count already covers running threads. The new term adds only:
  - (i) the `execute` tail from TS_FREE to the decrement (a few µs, including a `cmutex` lock and an eventfd write);
  - (ii) the window after `css_set_thread_info(... local_tran_index ...)` (server_support.c:568-570);
  - (iii) the window between dequeue and TS_RUN.
- **Normal disconnect latency.** In the unregister path (boot_sr.c:3558), the close request now goes out before the decrement. The first attempt may see count 1 and retry 1 ms later, so the cost is about +1 ms per disconnect.
- **`xtran_wait_server_active_trans`** (transaction_sr.c:736-745) uses thread counts only and is unaffected.
- **Broker CAS.** CAS connections are long-lived, so there is no material regression.

## SQ1 (independent answer)
**(a) An entry freed or reused while a `css_server_task` can still touch it.**
- Outside shutdown: **not feasible.** Bounded argument:
  1. The count is raised before the push (2166-2167). The push runs on the owning connection-worker thread, which is the same thread that runs the close, so the two cannot race.
  2. The task always executes (F2).
  3. Its last access is the atomic seq_cst decrement (2217, connection_support.cpp:3050).
  4. The close requires a seq_cst load to read 0 (network_sr.c:1145) before `css_free_conn` (coordinator.cpp:683).
  5. Reuse happens only after the free (F3).
- During shutdown: **feasible for freeing, not for reuse, and not new.** Schedule:
  1. `css_start_shutdown_server`.
  2. `css_shutdown_all_conn_except_log_writer` requests the close.
  3. The close skips the working term and completes. The coordinator calls `css_free_conn`, which takes the `ACTIVE_CONN_ANCHOR` X-lock, finalizes the queues, and drops `session_p`.
  4. A CDC task, or a task in its tail window, then reads `m_conn.status` or `session_p`, or decrements.

  Reuse cannot follow because the connector is stopped.

**(b) A close of a connection with a running or queued task that never completes.**
- Feasible only if that task never ends. Cases found:
  - `slock_dump` with an infinite `m_blocker` wait and a stalled peer (not new; already thread-counted).
  - `cdc_pause_producer` spinning (C-3; the hang is not new, the connection-slot leak is new in effect).
  - Takeover with a large `extraction_timeout` sent by a non-libcubridlog client (C-1; not new).
- No synchronous close expectation hangs outside shutdown (Q-A).

## Candidate findings
**C-1 (P3, not new; the PR's second commit does not cover it).** CDC takeover: the old connection's close never sets CLOSING, so the new `cdc_make_loginfo` early exit does not fire.
- **File:line:** connection_worker.cpp:965-978; log_manager.c:16686 (new check); network_interface_sr.cpp:13305, 13329.
- **Preconditions:** CDC client P is alive but stalled (no FIN/RST yet), and its task is in the extraction wait. A new client N runs `scdc_start_session`.
- **Schedule:**
  1. N: `log_extract_owner_claim` sets the owner fd to N's fd (under the owner lock).
  2. N: `css_request_shutdown_conn(P, DONT_IGNORE, no wait)`.
  3. P's connection worker: `requires_client_info(P)` is now true and P's tran_index is NULL, so `is_registering_client` (working count 1) sends it to the retry path. Status stays OPEN; only `stop_talk` is set.
  4. P's task: `status == CONN_OPEN`, so it keeps waiting until `extraction_timeout`.
- **Impact:** P's close and fd release are delayed by up to `extraction_timeout`. That is ≤360 s from libcubridlog, and the server accepts any int.
- **Suggested fix (optional):** in the CDC wait, also stop when the session owner no longer matches (`!log_extract_owner_is_owner`), or when `stop_talk` is set.
- **Evidence:** level 2. **Disproof attempt:** I checked whether the registering branch sets CLOSING. It does not (it returns at 978, before 985-991).

**C-2 (P3, performance; exposed by the PR).** Every task that ends while the connection is CLOSING now sends a SHUTDOWN_CLIENT, not only the last task.
- **File:line:** server_support.c:2212-2215; connection_worker.cpp:934-941.
- **Effect:** each request that fails starts its own permanent 1 ms retry chain until the close completes. Each attempt maps every request-worker thread under its `tran_index_lock` (server_support.c:2704). CDC closes, which used to complete immediately, now poll at 1 ms for up to about 1 s (extraction), or longer for LOG_CS waits.
- **Impact:** CPU on the connection worker while a close is held. Correctness is unaffected (F6).
- **Fix (optional):** send the request only when `working_task_count == 1` (that is, this task is the last), or deduplicate retry chains per context.
- **Evidence:** level 2.

**C-3 (P3, existing hang that the PR turns into a connection-slot leak).** `cdc_pause_producer` can spin forever.
- **File:line:** log_manager.c:14969-14980 against `cdc_wakeup_producer` at 14988; `consumed_queue` loop at 16781-16784.
- **Mechanism:** the old owner's task, in the `consumed_queue` loop, keeps resetting `producer.request = NONE`. This overwrites the new owner's `TO_WAIT`. The new owner's task then polls until the producer next reaches WAIT, which happens only when the queue fills.
- **Before vs after:** before, the task hung but its connection was freed. With the PR, the connection, its fd and its client slot are also held until the task ends.
- **Evidence:** level 2, unproven. **Cheapest check:** with gdb, break in `cdc_make_loginfo` at 16781 on the old session while starting a new session, and watch `cdc_Gl.producer.request`.
- **Scope note:** the shared CDC-state race itself belongs to the CDC reviewer.

## Cleared risks and rejected hypotheses
- **Ignore-level downgrade (rejected).** I suspected a task's `DONT_IGNORE` request would overwrite the `IGNORE_ALL` set after a hangup or transmission error. A non-empty transmitter on a dead edge-triggered socket would then block `has_remaining_tasks` forever. This cannot happen: each chain re-captures the ignore level it set itself (F6), so the `IGNORE_ALL` chain completes the close once the count reaches 0.
- **`css_receive_data(-1)` hang on CDC or no-transaction connections:** cleared (F7).
- **Discarded tasks leaking the count outside shutdown:** cleared (F2).
- **`finalize` or shutdown-close spinning on the new term:** cleared (bypassed during shutdown).
- **Assert reachability:** cleared (Q-D).
- **Lost close trigger after the reorder:** cleared (Q-C, F5).

## Unresolved questions and next checks
1. C-3 reachability needs a run: the gdb plan above, or fault injection that delays the old owner in the `consumed_queue` loop.
2. Whether `extraction_timeout` should be range-checked on the server (C-1 bound): a policy question for the CDC owner.
3. Whether worker threads other than the connection worker ever hold TS_CHECK (thread_entry.cpp:664, 1045). Not checked; it affects only how much the new term adds beyond the thread count.

## Coverage
**Partial-to-complete.** All five assigned questions (Q-A to Q-E) and SQ1 are answered from source (levels 2-3). I did not build or run anything, so execution-level proof is still needed for C-3. I did not examine flashback-session or HA-standby (`ha_close_all_connections`) behavior in depth.

## Budget used
About 40 tool calls, near the target.
