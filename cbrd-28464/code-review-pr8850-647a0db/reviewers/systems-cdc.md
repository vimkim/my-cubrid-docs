# Systems + CDC review: CUBRID/cubrid#8850, head 647a0db69e

<!-- Saved verbatim by the coordinator from the in-process reviewer's final text (model: sonnet). -->

Coverage: complete at source level (evidence levels 2–3). Nothing was executed. The worktree has no build directory, so I did not compile. No P0–P2 finding; five P3 notes (S-1 to S-5).

## 1. Pinned identity

```
$ git rev-parse HEAD            -> 647a0db69ea0202d9bfd8110df5202081cffa589
$ git rev-parse HEAD~1          -> d16ee6c8d07cdcf95c88f73376305a767796eaf1
$ git diff --stat 26c69b7c6962fc56f69a7273a6b2fb225e1a030e HEAD
 network_sr.c 8 +-, connection_support.cpp 1 +, server_support.c 7 +-, log_manager.c 12 +  (4 files, +25/-3)
$ gh-pr-info -> {"baseRefName":"develop","headRefName":"CBRD-28464","headRefOid":"647a0db69e...","number":8850,"state":"OPEN"}
$ git diff base..HEAD | grep -nP '^\+.*[ \t]+$'   -> no output (no trailing whitespace added)
```

The worktree is clean at head. The diff against 26c69b7c69 matches `pr.patch`. At head, `cdc_make_loginfo` is at log_manager.c:16660, not ~16679.

## 2. Paths inspected

- `log_manager.c`: 16660–16800 (`cdc_make_loginfo`), 11711–11870 (producer loop), 14900–15030 (pause/wake/kill), 15575–15830 (CDC owner helpers).
- `network_interface_sr.cpp`: 13143–13395 (`scdc_start_session`), 13397–13470 (`scdc_find_lsa`), 13477–13596 (`scdc_get_loginfo_metadata`), 13597+.
- `server_support.c`: 440–720, 750–860, 1170–1205, 2140–2260, 2590–2720.
- `network_sr.c`: 877–1150.
- `connection_worker.cpp`: 225–470, 700–1120, 1531–1790, 2500–2600.
- `connection_sr.c`, `coordinator.cpp`, `connection_support.cpp:3015–3065`.
- `cubrid_log.c:1540–1620` (client side).
- Thread pool: `thread_worker_pool_impl.hpp:640–700`.
- Shutdown order in `css_init`.

## 3. Caller trace: `cdc_make_loginfo`

| Item | Evidence |
|---|---|
| Only caller | `grep` gives network_interface_sr.cpp:13544, in `scdc_get_loginfo_metadata` (13477). The producer daemon (`cdc_loginfo_producer_execute`, log_manager.c:11711) never calls it. |
| `thread_p` and `conn_entry` | The caller is a request task. `css_server_task::execute` sets `thread_ref.conn_entry = &m_conn` (server_support.c:2181). `css_internal_request_handler` asserts `thread_ref.conn_entry == &conn_ref` (server_support.c:530). So `conn_entry` is always the task's own connection. The `!= NULL` test is defensive only. |
| Return handling | `error_code != NO_ERROR` goes to `goto error` (13546), then `or_pack_int (reply, error_code)` and `css_send_data_to_client` (13589–13595). No cleanup is needed. |
| State before the new return | None changed. The early return sits before `cdc_update_arv_num_to_keep`, `consumer.start_lsa`, the `memset` of `consumer.log_info`, any queue consume, and `consumed_queue_size`. No `LOG_CS`, `producer.lock` or other mutex is held. `log_infos` is only a local alias of `consumer.log_info`, so buffer ownership is untouched. |
| Same exit shape as timeout | The `ER_CDC_EXTRACTION_TIMEOUT` return (log_manager.c:16695–16702) leaves exactly the same state. |
| What the caller may have done earlier | In the `LSA_ISNULL (consumer.next_lsa)` branch it may have paused the producer, set the extraction LSA, called `cdc_reinitialize_queue` and woken the producer. That leaves the producer running and filling the queue with no consumer, as on the timeout path. |
| Next client works | `scdc_start_session` claims with `takeover=true` (13307), pauses the producer (13338) and nulls `consumer.next_lsa` (13341). This is the existing "client died abnormally" recovery (comment at 13293–13299). Because `start_lsa` and `next_lsa` are unchanged, `log_extract_match_lsa` still classifies a resume LSA as ISSUED or PREVIOUS. |
| CDC owner flags | `log_extract_owner_begin_request` and `busy` are used only by flashback, not CDC (grep). Nothing is left stuck there. |

## 4. Answers to the assigned bullets

1. **conn_entry identity.** It is always the task's own connection (see §3). The producer daemon has its own entry and does not reach this function.
2. **Unlocked `status` read.**
   - It is a plain `int` (connection_defs.h:474).
   - Writers hold `rmutex` (connection_worker.cpp:986–990, server_support.c:1200, connection_sr.c:375–376).
   - Unlocked readers already exist: network_sr.c:898 and connection_support.cpp:1676.
   - The compiler cannot hoist the load across `sleep (1)`.
   - Transitions are monotonic (OPEN, CLOSING, CLOSED). The only way back to OPEN is `css_initialize_conn` (connection_sr.c:262) on reuse. That cannot happen while the task holds `working_task_count` (see SQ1). A stale read delays the exit by at most one poll.
   - It is formally a data race on a plain int, but it matches existing code. I do not recommend a lock.
3. **Dangling `conn_entry` at shutdown.**
   - `css_Conn_array` is one `malloc` (connection_sr.c, `css_init_conn_list`).
   - It is freed only in `css_final_conn_list`, called from boot_sr.c:2837 and network_sr.c:1291, after `css_init` returns.
   - `css_init` joins the request pool at server_support.c:750 (`destroy_worker_pool`), so a CDC task cannot outlive the array.
   - During shutdown the entry may be freed (CLOSED, fd invalid) but not reused (see SQ1). The new check also stops the wait in this case.
   - Without the check, `css_find_not_stopped` (server_support.c:2370–2380) waits for the CDC thread. `css_stop_non_log_writer` skips threads with `tran_index == NULL` (server_support.c:2266–2271), so only the extraction timeout ended it.
4. **Error severity versus the timeout path.**
   - The timeout path returns `ER_CDC_EXTRACTION_TIMEOUT` at NOTIFICATION severity. The new path returns `ER_INTERRUPTED` at NOTIFICATION severity. Both are packed into the same 4-byte reply code.
   - The message for -4 is "Has been interrupted." with no arguments (msg/en_US.utf8/cubrid.msg:76), so `er_set (…, 0)` is correct.
   - The caller does not read `er_errid`, and the CDC task has no transaction. I found no server-side effect of leaving -4 in the thread error context.
   - NOTIFICATION severity is written only when `error_log_level` allows it, so the default log is unchanged.
   - Client-visible change: see S-2.
5. **Waits not covered by the new check.** All are bounded under normal conditions; the risks are in S-3 and S-4.

   | Wait | Where | Bound |
   |---|---|---|
   | `cdc_pause_producer` | log_manager.c:14969–14979, `while (state != WAIT) sleep (1)`, no connection check | The producer checks `request` at the top of every loop (11728). It sleeps 1 s when idle (11779) and enters WAIT when the queue is full (11744). Latency is about 1 s plus one `cdc_log_extract`. It is unbounded only if the producer is DEAD, which happens at `cdc_kill_producer` (14993–15003) after the workers are stopped. |
   | Spin `while (consumed_queue_size != 0) cdc_wakeup_producer ()` | log_manager.c:16779–16785 | There is no sleep or yield. The producer resets `consumed_queue_size = 0` immediately after waking (11760–11761). Repeated signalling covers a lost wakeup. It needs producer progress. |
   | `LOG_CS` waits in `cdc_find_lsa`, `cdc_validate_lsa`, `cdc_update_arv_num_to_keep` | `cdc_find_lsa`, `cdc_validate_lsa`, `cdc_update_arv_num_to_keep` | Bounded by `LOG_CS` holders. The interrupt code deliberately never wakes critical-section waiters (network_sr.c:1075–1085). |

6. **`end_working_task` assert.**
   - `assert (working_task_count > 0)` converts the atomic via `operator size_t`, a seq_cst load. The decrement is a separate seq_cst `fetch_sub`. The load and the decrement are not one atomic step, but the assert only needs "count at least 1 for my own task".
   - Every decrement pairs with an increment at push (server_support.c:2167). Other tasks only change their own share. So the load is at least 1 whenever the invariant holds.
   - The assert is diagnostic only. It catches the reset-to-0 from `css_initialize_conn` that the PR describes (working_task_count seen as -1 in gdb).
   - It can pass by accident if the reused connection already has new tasks. It is not a safety mechanism.
   - Release builds compile it out, so `end_working_task` is unchanged there.
   - `assert` is available in every build of connection_support.cpp: the file's non-SERVER_MODE branch at ~3006 already uses it. `css_server_task::execute` is the only caller of `end_working_task` (grep), so there is no unpaired decrement.
7. **C/C++ correctness, compile variants, style.**
   - `CONN_OPEN` is defined at connection_defs.h:177 and reaches log_manager.c via `#include "server_support.h"` (line 64). The same file already uses it at 15635 inside `#if defined (SERVER_MODE)`.
   - log_manager.c is also compiled into libcubridsa (sa/CMakeLists.txt:479). The new block is guarded by `SERVER_MODE`, as the existing `conn_entry` uses are (15584, 15664, 15809), so the SA build skips it.
   - The block uses only C constructs, so no `INDENT-OFF` wrapper is needed.
   - network_sr.c: `conn->has_working_task ()` is the same kind of member call as the `conn->has_pending_request ()` already on the replaced line. There are no INDENT markers in that region and no new C++-only construct.
   - The server_support.c hunk sits inside an `INDENT-OFF` region (server_support.c:2147 to `INDENT-ON` at 2768).
   - GNU indent layout (tabs, 2-space continuation) matches the surrounding code on visual check. I did not run `indent`.
   - Comment in network_sr.c: "a CDC connection, counted as client id -1" is accurate, for the CDC owner connection only.
     - `start_connection_close` returns {-1,-1} when there is no tran index.
     - `handle_connection_close` keeps `client_id` at -1 only when `requires_client_info` is false, i.e. `conn->fd == cdc_Session_owner.fd` (connection_worker.cpp:846–857, ~995–1006).
     - `css_count_transaction_worker_threads_mapfunc` requires an exact client_id match when tran_index is NULL (server_support.c:2660–2663). A live CDC connection has a positive id, so it never matches.
     - A non-owner CDC connection uses its real client_id and was already counted before the PR.

## 5. SQ1 (independent answer)

**(a) Connection entry freed or reused while a `css_server_task` can still touch it: no feasible schedule found outside the shutdown window. In the shutdown window it can be freed but not reused.**

Safety argument:
1. The only way an entry returns to the free list is `handle_connection_close`, then `ctx->m_removed`, then `purge_stale_contexts`, then coordinator RETURN_TO_POOL (coordinator.cpp:~645–660), then `css_free_conn` (connection_sr.c:880), then `css_shutdown_conn` (CLOSED) and `css_dealloc_conn`. Reuse needs `css_make_conn` and then `css_initialize_conn` (status=OPEN, counts=0, connection_sr.c:262).
2. Every close path goes through `handle_connection_close`. Completion is gated at connection_worker.cpp:1042: `net_server_active_workers (...) > 0` goes to retry. That function now also returns 1 while `has_pending_request () || has_working_task ()` (network_sr.c:1145), unless `css_is_shutdowning_server ()`.
3. Counter lifetime:
   - +1 at server_support.c:2167, before `push_task_on_core` (2169), on the owning connection worker thread (`push_task_into_worker_pool`, connection_worker.cpp:~795–805).
   - The close decision is made on that same worker thread (SHUTDOWN_CLIENT messages are dequeued there, 1734–1783). Handoff refuses a non-OPEN context (1633). So no task can be accepted but uncounted when the close decision is made.
   - The decrement at server_support.c:2217 is the last access to `m_conn`. `thread_ref.conn_entry` is already NULL (2206) and the task destructor does not touch it. Both operations are seq_cst atomics, so everything the task did to the entry happens before the close handler sees 0.
   - The tail `css_request_shutdown_conn` (2212–2215) now runs while the count is held, so the entry is guaranteed live there. Before the PR it ran after the decrement, so the connection could already be freed and reused.
4. A task that starts after the close began is a no-op: `net_server_request` returns early on `status != CONN_OPEN` (network_sr.c:898).
5. Escape routes I checked:
   - Exception escaping `execute` (which would leak a count): the worker pool has no try/catch around `execute` (grep of thread_worker_pool_impl.hpp, only a thread-creation try at 1564). An escape terminates the process, so no leaked count survives.
   - `execute` has no early return before the decrement.
   - A pool-stopped `retire()` without `execute` (thread_worker_pool_impl.hpp:644–650) matters only after shutdown.
6. Shutdown window, the one exception:
   - `css_start_shutdown_server` (server_support.c:702) sets the flag after `connector.run` (696) returned. The new gate is then skipped. `css_shutdown_all_conn_except_log_writer` and `worker::finalize` (connection_worker.cpp:~2520) can free an entry under a running task.
   - Reuse needs `css_make_conn`. Its callers are only master_connector.cpp:366, 733 and 882, inside the connector loop that has already returned. The entry memory stays valid until `css_final_conn_list`, after pool destruction (see §4.3).
   - The CDC case: the status goes CLOSED, the next poll sees it, `ER_INTERRUPTED` is returned, `css_send_data_to_client` returns CONNECTION_CLOSED (server_support.c:791), the tail skips the shutdown request, and `end_working_task` decrements a count still at least 1.
   - Level 3 for the pool-join argument. I did not read `connector::run` in full to confirm accept is single-threaded.
   - `css_server_external_task` (server_support.c:2221) and `css_push_external_task` use (`log_manager.c:1781`, the shutdown-time abort path) touch `conn_entry` without a count. That is not a `css_server_task`, is pre-existing, and is outside this PR.

**(b) A close that never completes: none found for the PR's target case; one bounded, documented residual.**
- CDC owner connection killed or closed: status becomes CLOSING (connection_worker.cpp:988) before the gate. The task leaves the wait within about one poll (1 s plus ε). The retry timer (connection_worker.cpp:915–935) keeps polling until the count is 0. The PR's own measurements are 0.03–0.22 s to the `ER_INTERRUPTED` log line.
- Queued tasks: they no-op fast (point 4 above).
- The existing early branch (connection_worker.cpp:965–980) already gates non-booted connections on `has_pending_request || has_working_task`, so the PR extends an existing policy.
- Residual, pre-existing and acknowledged in the PR Remarks (S-4): the takeover path.
- Residual (S-3): the uncovered CDC waits.
- Callers that wait with a timeout: `css_shutdown_conn_by_tran_index` (connection_sr.c:1339) is called from log_tran_table.c:6286 and 6472 with `LOGTB_RETRY_SLAM_MAX_TIMES`. These are timed waits, so no deadlock results.

## 6. Candidate findings

**S-1 (P3, comment accuracy; introduced).** log_manager.c:16684–16686 says "no reply can reach the client".
- That is not true while the status is CLOSING. `css_send_data_to_client` uses `require_open=false`, so only CLOSED is refused (server_support.c:791, call at ~828–832).
- `send_packet` (connection_worker.cpp:237+) still does `sendmsg` while the fd is valid. A still-alive client (takeover, HA close, slam) can receive the -4 reply.
- Impact is comment-only.
- Fix: reword to "the reply is best-effort".
- Evidence level 2.

**S-2 (P3, client-visible behavior; exposed by the PR).** A live CDC client that receives -4 maps it to `CUBRID_LOG_FAILED_EXTRACT` ("Failed to extract log info metadata…", cubrid_log.c:1599–1603). It does not get the retryable `CUBRID_LOG_EXTRACTION_TIMEOUT` (1591).
- The path only occurs when the server closes a connection whose client is still alive and reading; the connection is going away anyway, so the client sees the error and then EOF.
- Optional: document it or accept it.
- Evidence level 2.

**S-3 (P3, residual, partly unproven).** The new check covers only the idle wait in `cdc_make_loginfo`.
- Waits: `cdc_pause_producer` (14969, no timeout, no connection check), the sleepless spin at 16779–16785, and the `LOG_CS` waits.
- Before the PR a stuck CDC wait did not hold the connection, because the connection was freed prematurely, which was the bug. Now a stuck wait pins the connection slot and its fd until it ends.
- A hang needs a dead or stalled producer thread. That is excluded in normal operation by the argument in §4.5.
- Unproven: a live test with a stalled producer.
- Optional hardening: a `conn->status` check in the `cdc_pause_producer` loop, only if that function is never reused for a case where it must complete.
- Evidence level 2–3.

**S-4 (P3, pre-existing, acknowledged in the PR Remarks; not introduced).**
- `scdc_start_session` takeover claims the session at network_interface_sr.cpp:13307. It then requests shutdown of the previous connection at 13329.
- By the time the worker processes that shutdown, `requires_client_info (old ctx)` is true, because the owner fd is now the new fd.
- The early branch (connection_worker.cpp:965–980) retries without setting CLOSING. The old task never sees the new check and waits for `extraction_timeout` or until a queue item appears.
- The server does not validate `extraction_timeout`. It comes from the request (network_interface_sr.cpp:13200) and is stored in a global (log_manager.c:17010), which the new session overwrites. The 360 s cap exists only in the client library (cubrid_log.c:111).
- A stale old task can also wake on items produced for the new session. That is the older takeover race, and the PR narrows it for killed clients only.
- Evidence level 2.

**S-5 (P3 nit, perf; introduced).** The tail now posts a SHUTDOWN_CLIENT for every task that ends while CLOSING. Before it did so only for the last one (the old `== 0 &&` condition).
- Each such request spawns one retry chain until the context is removed (connection_worker.cpp:915–935). The cost is negligible and bounded by concurrent tasks per connection.
- I did not read `validate_message_generation` in detail. It is what drops stale messages after reuse, and the PR's invariant makes reuse impossible while tasks live.
- Evidence level 2.

## 7. Cleared risks and rejected hypotheses

- **Producer left paused, or `consumer.request` stuck:** rejected. The early return mutates nothing (§3), and takeover recovery re-pauses the producer.
- **Memory leak or ownership of `log_info` on early return:** rejected, no allocation has happened yet.
- **Lock held at return:** rejected, none held.
- **NULL `conn_entry` or a daemon thread running this path:** rejected (§4.1).
- **`conn_entry` dangling at shutdown:** rejected (§4.3).
- **Compiler hoisting the `status` load out of the loop:** rejected, `sleep()` is an opaque call that reloads.
- **`ER_INTERRUPTED` forced into an error-log regression at default level:** rejected, severity gating applies.
- **Assert fires spuriously at shutdown:** rejected, the freed entry is never re-initialized.
- **Exception or early return leaking `working_task_count`:** rejected (SQ1 point 5).

## 8. Unresolved questions

1. **Compile check.** Not run; there is no build dir. Cheapest decisive check: build the SERVER and SA presets via the `cubrid-build` flow, or compile only log_manager.c and server_support.c. Based on the include and guard analysis, I expect no compile errors, but I have not shown it.
2. **TC robustness.** The PR TC greps `CODE = -4,` in the server error log. I did not enumerate other NOTIFICATION or higher emitters of -4 (for example query interrupt) that could land in the same log window. Check whether the TC could pass on an unrelated -4 line.
3. **S-3 and S-4 execution evidence.** Needs a live server: a CDC session with `extraction_timeout` 360, a takeover by a second client while the first waits, and a timed close. Not run (policy forbids starting servers). Expected result: the old connection stays until the timeout, as documented.
4. **`connector::run` threading.** Confirm accept happens only inside `run()`, which is needed for SQ1(a)'s shutdown-window argument.

## 9. Budget

About 62 tool calls, over the ~40 target, because SQ1 needed the close/free/reuse lifecycle and shutdown ordering traced. The only parts I would have cut are S-5's `validate_message_generation` and the `connector::run` read; both are listed as unresolved.
