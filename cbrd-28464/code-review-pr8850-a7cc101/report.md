# Code re-review: CUBRID/cubrid#8850 [CBRD-28464]

Goal: re-review `CUBRID/cubrid#8850` after `develop` merges up to `6a31cab206` (including the merge-conflict resolution in `a7cc101379` against `#9405` and interaction with `#8705` eager receive). Previously approved at `647a0db69ea0` and `b12b92e33cd5` (base `09a34bf50ca3`).

**Verdict: `no-confirmed-findings` (`blocking_count: 0`, `P0: 0, P1: 0, P2: 0, P3: 0`).**
**Follow-up review required: `no`.**
**Formal GitHub review event: `APPROVE`.**

Since `b12b92e33cd5`, the four PR hunks in `network_sr.c`, `connection_support.cpp`, `server_support.c`, and `log_manager.c` (+27 / -3) are byte-identical. The only new work in `a7cc101379` is the `develop` merge up to `6a31cab206`, specifically:
1. Conflict resolution in `cdc_make_loginfo` (`src/transaction/log_manager.c`) with `#9405` (`CBRD-27764`, `3a37642cde`).
2. Interaction with `#8705` (`CBRD-27345` eager receive, `d480ee4768`, plus `#9195` and `#9463`) in `css_server_task::execute` and `worker::handle_connection_close`.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/8850 (author `hornetmj`, OPEN) |
| Base / Merge base | `6a31cab206a2fc33b36c22c1681801bff8e3308e` (`develop`) |
| Head | `a7cc101379e837b0be3ecda3121527ad6f2bbaeb` (`CBRD-28464`) |
| Comparison | `git diff 6a31cab206a2fc33b36c22c1681801bff8e3308e a7cc101379e837b0be3ecda3121527ad6f2bbaeb` |
| Patch SHA-256 | `594b01687f398f6a2291e7ca238914510ec7893336ab942bc8d14331f6f6c5d0` |
| Changed files | `src/communication/network_sr.c` (+6/-2), `src/connection/connection_support.cpp` (+1/-0), `src/connection/server_support.c` (+7/-1), `src/transaction/log_manager.c` (+13/-0) |
| Analysis date | 2026-12-28 (Asia/Seoul) |
| Previous review | `b12b92e33cd5`, [../code-review-pr8850-b12b92e/report.md](../code-review-pr8850-b12b92e/report.md) |

## Confirmed findings

None. Zero confirmed `P0`, `P1`, `P2`, or `P3` defects in the inspected delta and cross-domain interactions.

## Delta & Safety Facts (`b12b92e33cd5` → `a7cc101379e8`)

### 1. Zero hunk change since `b12b92e33cd5`

Comparing `git diff 09a34bf50ca3 b12b92e33cd5` against `git diff 6a31cab206a2 a7cc101379e8` shows only line-offset shifts (`network_sr.c:1138→1227`, `server_support.c:2206→2322`, `log_manager.c:16741→19674`). All four hunks (+27 / -3) and their earlier resolved notes (`N-1`, `N-2`) are unchanged.

### 2. Merge-conflict resolution in `cdc_make_loginfo` (`#9405` / `CBRD-27764`)

- **Changed behavior:** Inside `while (cdc_Gl.loginfo_queue->is_empty ())` (`src/transaction/log_manager.c:19661-19704`), `develop` (`#9405`) added `cdc_session_unlock ();` before `sleep (1);`, `cdc_session_lock ();` immediately after `sleep (1);`, and an ownership check `if (!log_extract_owner_is_owner (&cdc_Session_owner, thread_p))` returning `ER_AU_DBA_ONLY`. Merge commit `a7cc101379` places the PR's `#if defined (SERVER_MODE)` connection-status check (`thread_p->conn_entry != NULL && thread_p->conn_entry->status != CONN_OPEN` → `ER_INTERRUPTED`) *after* `cdc_session_lock ()` and *before* the ownership check.
- **Safety fact & caller contract (L3):**
  1. **Lock-held return contract preserved:** All three callers in `scdc_get_loginfo_metadata` (`src/communication/network_interface_sr.cpp:14192, 14208, 14232`) acquire `cdc_session_lock_as_owner (thread_p)` (`session_locked = true`) before calling `cdc_make_loginfo`, and on any `error_code != NO_ERROR` jump to `error:` (`:14266`), which calls `if (session_locked) cdc_session_unlock ();`. Because `cdc_session_lock ()` precedes the `CONN_OPEN` check in `cdc_make_loginfo`, returning `ER_INTERRUPTED` keeps the session mutex held as expected and avoids a double-unlock or unlocked-wait race.
  2. **Check ordering (`CONN_OPEN` before `log_extract_owner_is_owner`):** Checking `status != CONN_OPEN` first touches no `cdc_Gl` state (in particular, it exits before re-evaluating `cdc_Gl.loginfo_queue->is_empty ()` on the next iteration if the queue was cleaned up) and holds `cdc_Session_state_lock` consistently across both early returns.
  3. **Takeover interaction:** `scdc_start_session` (`src/communication/network_interface_sr.cpp:13954`) calls `css_request_shutdown_conn (prev_conn, 0, false, 0)` when a new CDC client takes over. Depending on whether the connection worker sets `CONN_CLOSING` before `sleep (1)` wakes, the old `cdc_make_loginfo` returns either `ER_INTERRUPTED` or `ER_AU_DBA_ONLY`; both map to `CUBRID_LOG_FAILED_EXTRACT` on the client (`src/api/cubrid_log.c:1667`).

### 3. Interaction with `#8705` (`CBRD-27345` eager receive, `#9195`, `#9463`)

- **Changed behavior on `develop` (`09a34bf50c..6a31cab206`):** `css_server_task::execute` (`src/connection/server_support.c:2314-2335`) now calls `css_run_one_request (thread_ref, m_conn);` followed by `css_eager_receive_loop (thread_ref, m_conn);` before resetting `thread_ref.conn_entry = NULL` and running the PR's `CONN_CLOSING` check and `m_conn.end_working_task ()`. `worker::handle_connection_close` (`src/connection/connection_worker.cpp:1173-1189`) also gained `must_defer_close_for_eager_receiver (ctx)`.
- **Safety facts (L3):**
  1. **Task count invariance across eager receive:** `css_eager_receive_loop` (`server_support.c:2415-2474`) and its helpers `worker::eager_poll_and_receive`, `worker::eager_drain`, and `worker::eager_finish` (`src/connection/connection_worker.cpp:567-644, 2545-2600`) only operate on `pending_request_count` (`start_request ()`, `add_pending_request ()`) and `m_eager_running`; they never decrement `working_task_count`. When method-mode packets flush counted requests back to the worker pool (`eager_flush_counted_to_pool`, `connection_worker.cpp:2652-2659`), each delegates to `css_push_server_task`, which pairs `+1` (`add_working_task ()`) with a new `css_server_task`. Therefore `working_task_count >= 1` holds throughout `css_run_one_request` and `css_eager_receive_loop`, and `end_working_task ()` in `css_server_task::execute` remains the final access to `m_conn`.
  2. **Close deferral interaction:** In `worker::handle_connection_close` (`connection_worker.cpp:1173-1189`), `net_server_active_workers` (hunk 1) runs first, then `must_defer_close_for_eager_receiver`. When `PRM_ID_CSS_EAGER_RECEIVE_WINDOW_IN_MSECS <= 0`, `must_defer_close_for_eager_receiver` returns `false`, so hunk 1 supplies the missing `has_pending_request () || has_working_task ()` guard. During normal operation (`> 0`), both check `has_working_task ()` consistently. During server shutdown (`css_is_shutdowning_server ()`), hunk 1 intentionally yields so queued tasks do not deadlock shutdown, while `must_defer_close_for_eager_receiver` continues waiting on `m_eager_running` for any active eager receiver.
  3. **Assertion safety on shutdown/reinit (`end_working_task`):** `init_working_task ()` is called only in `css_initialize_conn` (`src/connection/connection_sr.c:265`), never in `css_free_conn`, `css_shutdown_conn`, or `css_dealloc_conn`. A running task's `working_task_count` cannot be zeroed underneath it before `end_working_task ()` executes, so `assert (working_task_count > 0)` (hunk 3) cannot spuriously fire on shutdown.

## Coverage and verification

See [coverage.md](coverage.md) for per-path and cross-domain rows.

| Check | Command / Source | Result |
|---|---|---|
| Static analysis (`cubrid-static-check`) | `cubrid-static-check --compile-db ../develop/build_preset_debug_gcc/compile_commands.json 6a31cab206a2fc33b36c22c1681801bff8e3308e a7cc101379e837b0be3ecda3121527ad6f2bbaeb` | Pass (exit 0; cppcheck 0, clang-tidy 0, PMD CPD 0, lizard flags 0; note: compile DB from `develop` checkout at the same base) |
| Patch & delta verification | `git diff 6a31cab206..a7cc101379` vs `09a34bf50c..b12b92e33c` | Byte-identical 4 hunks (+27 / -3); conflict resolution in `log_manager.c` checked at L3 |
| Develop range impact | `git diff 09a34bf50c..6a31cab206` on `network_sr.c`, `connection/*` | Eager-receive interaction (`#8705`, `#9195`, `#9463`) verified safe at L3 |
| GitHub Actions CI (`gh pr checks 8850`) | `gh pr checks 8850 --repo CUBRID/cubrid` | Pass: `build (debug)`, `build (release)`, `test_medium`, `test_sql`, `test_sql_by_cci`, `Check TC PRs`, `code-style`, `cppcheck`, `license`, `memory-monitor-check`, `pr-style`. Fail: `gha-ci: test_shell` |
| Failure triage (`cubrid-tc-health`) | `cubrid-tc-health pr 8850 --head a7cc101379e837b0be3ecda3121527ad6f2bbaeb` | `apis_1125` (14d: 79F/1262P, 5.9%) and `_06_partition_extend` (14d: 293F/1069P, 21.5%) — both `[flaky]`, `신규의심=0`, `권장: FORCE_MERGE` |
| Local build / runtime repro | Not run in this review pass | Skipped (delta is merge-only with identical 4 hunks; author recorded `a7cc10137` release build + debug CDC/repro TC runs and CI `build` passed) |

## Unverified risks and dropped candidates

- **Retained non-blocking context (unchanged from earlier snapshots):** Local runtime reproduction of the `DMRBMemoryPool::restore` race and `cbrd_28464` shell TC was not re-executed in this review; non-blocking observation `R-1` (other CDC waits outside `cdc_make_loginfo`'s queue-empty loop continue holding the connection slot and fd until complete) and `N-3`/`N-4` remain as previously documented. None block merge.
- **Disproven candidate:** Checked whether `css_shutdown_conn` or `css_free_conn` resets `working_task_count` via `init_working_task ()` during server shutdown, which could trigger `assert (working_task_count > 0)` in `end_working_task ()`. Disproven: `init_working_task ()` is invoked solely in `css_initialize_conn` (`src/connection/connection_sr.c:265`), which only runs when allocating/initializing a connection from the free list.

## Budget accounting

Bounded mode, no hard spending cap enforced. Coordinator-only delta re-review (0 spawned specialist subagents, as the 4 PR hunks are byte-identical to `b12b92e33cd5` and only the `develop` merge conflict and eager-receive interaction required verification). Usage telemetry is unavailable in this environment (`measured usage: unknown`).
