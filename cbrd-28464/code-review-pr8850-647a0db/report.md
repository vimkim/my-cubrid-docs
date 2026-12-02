# Code review — CUBRID/cubrid#8850 [CBRD-28464]

Goal: check whether the PR stops a late CDC request from returning a packet into a reused connection (`DMRBMemoryPool::restore` assert), without adding hangs, use-after-free, or lost closes. Concurrency and connection lifetime are the main risk.

**Result: `no-confirmed-findings`.** Two independent reviewers (opus, sonnet) found no P0–P2 defect. Both say, with source evidence (level 3), that a connection entry cannot be freed or reused while a `css_server_task` still touches it outside server shutdown, and that the reorder loses no close. Five non-blocking P3 notes remain. **Follow-up review required: no.** One optional check, R-1, is not needed before merge.

- PR: https://github.com/CUBRID/cubrid/pull/8850 (author hornetmj), develop ← CBRD-28464
- Snapshot: base = merge base `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`, head `647a0db69ea0202d9bfd8110df5202081cffa589` (rechecked against the remote at report time: unchanged)
- Comparison: `git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e 647a0db69ea0202d9bfd8110df5202081cffa589`. Patch sha256 `b6938f2f…85e5` ([evidence/engine.patch](evidence/engine.patch))
- Files: network_sr.c, connection_support.cpp, server_support.c, log_manager.c (+25/−3)

## What changed and why it is safe

| Change | Safety fact | Evidence |
|---|---|---|
| `net_server_active_workers` also waits on `has_working_task()` (network_sr.c:1145) | The count goes +1 in `css_push_server_task` before the push, on the connection worker thread that also decides the close (server_support.c:2166-2167). It goes −1 once, as the last access in `execute` (2217). A close completes only when the count is 0 (connection_worker.cpp:1042). An entry is reused only through `css_make_conn` after `css_free_conn`. | L3, both reviewers (F1–F4, SQ1) |
| `execute` checks CLOSING and requests the close **before** the decrement (server_support.c:2209-2217) | Every place that sets `CONN_CLOSING` is either a retrying close (1 ms timer, connection_worker.cpp:918-941) or the same task thread. So no wake-up is lost. Before the PR the tail could request the close on a connection that was already freed and reused. | L3 (Q-C table) |
| `assert (working_task_count > 0)` (connection_support.cpp:3049) | It cannot fire while increments and decrements pair up. Reset happens only on reuse, and reuse cannot happen while the count is held, or after `connector.stop()` during shutdown. | L3 |
| `cdc_make_loginfo` returns `ER_INTERRUPTED` (notification) when `conn_entry->status != CONN_OPEN` (log_manager.c:16682-16692) | It has one caller (`scdc_get_loginfo_metadata`), and `conn_entry` is the task's own connection. At the early return no CDC state has been changed and no lock is held, so the exit has the same shape as the timeout. The next session recovers through the existing takeover path. It is guarded by `SERVER_MODE`, so the SA build is unaffected. | L2–3 caller trace |

Behavior change outside the diff: a CDC connection close now waits for its running CDC request to end, as the PR intends. Connections with a transaction gain only the short tail of `execute` (about +1 ms retry on disconnect). `xtran_wait_server_active_trans` is unaffected because it counts threads only.

## Confirmed findings
None.

## Non-blocking notes (P3, source-level, not replayed)
- **N-1 (S-1) comment accuracy**, log_manager.c:16686. The comment says "no reply can reach the client". While the status is CLOSING, `css_send_data_to_client` still sends (`require_open=false`, so only CLOSED is refused; server_support.c:791, coordinator re-read in [evidence/s1-send-gate.txt](evidence/s1-send-gate.txt)). A client that is still alive (takeover, HA close, slam) can receive -4. Suggested wording: "the reply is best effort".
- **N-2 (C-2/S-5) extra SHUTDOWN_CLIENT**, server_support.c:2212. Without the old `== 0` condition, every task that ends during CLOSING starts its own retry chain. Each chain ends when the context is removed (connection_worker.cpp:949-959), so this costs only CPU while the close is held. Optional: request the close only when this task is the last one (count == 1).
- **N-3 (S-2) client-visible code**. A live libcubridlog client maps -4 to `CUBRID_LOG_FAILED_EXTRACT`, not the retryable `CUBRID_LOG_EXTRACTION_TIMEOUT` (cubrid_log.c:1591-1603). This happens only on a connection that is closing anyway. Document it or accept it.
- **N-4 (C-1/S-4) takeover, pre-existing**. On CDC session takeover, the old connection's close goes through the "registering client" branch (connection_worker.cpp:965-978), which never sets CLOSING. So the old task still waits up to `extraction_timeout`. The server does not range-check that value (network_interface_sr.cpp:13200). The PR Remarks already say this is out of scope.

## Unverified risk
- **R-1 (C-3/S-3) CDC waits the new check does not cover now hold the connection slot.** These are `cdc_pause_producer` (log_manager.c:14969-14980, no timeout), the sleepless `consumed_queue_size` spin (16779-16785), and `LOG_CS` waits. Opus also describes a takeover interleaving: the old owner's spin calls `cdc_wakeup_producer`, which resets `producer.request = NONE` and overwrites the new owner's `TO_WAIT`. The new owner's `cdc_pause_producer` then polls until the queue fills. The hang mechanism is pre-existing. The PR makes it also hold the connection, fd and client slot. Evidence: level 2, not executed ([evidence/c3-cdc-pause.txt](evidence/c3-cdc-pause.txt)). PR Remarks list these waits as bounded. Not material for merge. Cheapest check: gdb on the old session at log_manager.c:16781 while a new session starts, watching `cdc_Gl.producer.request`.

## Companion TC PR CUBRID/cubrid-testcases-private-ex#5289

Verdict `no-confirmed-findings`, head `d10870c4144cd5fcc4e8a815ed70a55f4af24b73` (merge base `6ca74aa743611ac76bacbd2d8ddd61aaa0e847cd`, patch [evidence/tc.patch](evidence/tc.patch)). It is a real new shell TC (`shell/_40_guava/cbrd_28464`), not a placeholder. It tells base from head for the `cdc_make_loginfo` early exit by counting `ER_INTERRUPTED` notifications after 3 `kill -9` of a waiting CDC client. It does not directly check when the connection is freed. Two non-blocking nits: count per round instead of `-ge 3` in total, and use `cubrid_log_clear_log_item (l)` instead of `NULL`. Full argument: [reviewers/tc-5289.md](reviewers/tc-5289.md).

## Coverage and verification
See [coverage.md](coverage.md). All 4 changed paths have an owner. Recovery and storage I/O are not applicable (no log record or page change). HA was checked only for `ha_close_all_connections` requesting the retrying close, not in depth.

| Check | Result | Artifact |
|---|---|---|
| Source review (2 reviewers + shared question SQ1) | complete, L2–3 | [reviewers/concurrency.md](reviewers/concurrency.md), [reviewers/systems-cdc.md](reviewers/systems-cdc.md) |
| Coordinator re-read of S-1, C-2, C-3 source | claims match pinned source | [evidence/](evidence/) |
| CI at head (commit statuses): gha-ci build debug/release, test_medium, test_shell, test_sql, test_sql_by_cci, cppcheck, code-style | pass | [evidence/ci-status.txt](evidence/ci-status.txt), [evidence/gh-pr-checks.txt](evidence/gh-pr-checks.txt) |
| TC Merge Gate (`Check TC PRs`) | FAIL: TC changes are not on TC develop yet (expected while TC PRs are open) | [evidence/gh-pr-checks.txt](evidence/gh-pr-checks.txt) |
| Local build / cubrid-static-check | not run (no build dir; static-check exit 2) | static-check output: "no compile_commands.json", exit 2 |
| Runtime repro / TC run | not run locally. Author's evidence: base core 3/4, head 0/3; TC base NOK, head OK 2/2 | PR body |

Note: the gha-ci workflow run (46456705328) shows `headSha` 26c69b7c because it was triggered by `issue_comment`. Its results were posted as commit statuses on head 647a0db69e.

## Dropped candidates
- Concurrency: ignore-level downgrade (disproven, F6), `css_receive_data(-1)` hang (disproven, F7), discarded tasks leaking the count (disproven, F2), finalize spin (disproven, bypassed during shutdown), assert reachable (disproven).
- Systems-cdc: producer left paused, `log_info` leak, lock held on return, NULL or daemon `conn_entry`, dangling `conn_entry` at shutdown, load hoisting, default-level log noise (all disproven by source).
- Duplicates merged: C-1 with S-4, C-2 with S-5, C-3 with S-3.

## Budget
Bounded mode with no hard cap. Agents: 2 (opus, about 49 tool calls; sonnet, about 66 tool calls, over its 40 target), plus the coordinator. Usage telemetry was unavailable, so per-agent usage is unknown. No retries.
