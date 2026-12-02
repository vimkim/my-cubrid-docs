# Code review — CUBRID/cubrid#8847 [CBRD-28341] Stop the checkpoint daemon before the page buffer daemons at server shutdown

- PR: https://github.com/CUBRID/cubrid/pull/8847 (author hornetmj; base `develop`, head branch `CBRD-28341-shutdown-order`)
- Reviewed snapshot: base/merge-base `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`, head `d360869c573f1b5f3d5bdcff511749d20fa62054` (rechecked unchanged before finalizing, 2026-12-02 ~21:00 KST)
- Comparison: `git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e d360869c573f1b5f3d5bdcff511749d20fa62054` — 4 files, +46/-5, patch SHA-256 `e81562beca273f3d9c2cb2a87906c53f34555596fe94ec926f56577a5c769f30`
- Goal: find defects in the shutdown-ordering fix, focused on daemon lifetime, checkpoint/flush/recovery interaction and HA.
- Mode: PR review, published 2026-12-02 after user approval (relayed by the Herdr Commander session).

## Verdict

**`no-confirmed-findings`**. Follow-up review required: **no**.

The new order (CDC/PL/parallel-query cleanup → `log_checkpoint_daemon_destroy` → `pgbuf_daemons_destroy`, and the remove-log-archive daemon destroyed last in `log_daemons_destroy`) stops every waker before the daemon it wakes on both the normal shutdown path and the startup-failure path. The one exception is the HA-delay daemon on the startup-failure path, which is pre-existing (PE-1). No hang, durability, recovery or HA regression was found. A runtime probe of the startup-failure path after `log_initialize` (the one path neither the author nor CI exercised) passed.

The remaining items are pre-existing or non-blocking. PE-1 is offered as an optional one-line hardening in the hunk this PR already edits.

## Confirmed findings

None.

## Non-blocking suggestions and pre-existing items

| ID | Priority | Introduced? | Summary | Evidence |
|---|---|---|---|---|
| PE-1 | P3, optional | pre-existing | On the `boot_restart_server` `error:` path, `log_Check_ha_delay_info_daemon` is not stopped before `pgbuf_daemons_destroy` (boot_sr.c:2827-2830). It is destroyed only inside `log_final` (log_manager.c:11200). Its task scans the catalog heap (`catcls_get_apply_info_log_record_time`, catalog_class.c:5544-5583), so it can reach `pgbuf_wakeup_page_flush_daemon`. It is the same class of bug as CBRD-28341. It needs HA or `supplemental_log>0`, a boot that enters HA maintenance (`css_change_ha_server_state` → `boot_server_status (BOOT_SERVER_MAINTENANCE)`, server_support.c:1767-1770, opening the `BO_IS_SERVER_RESTARTED` gate at log_manager.c:10968), and a later `goto error` (`partition_cache_init`, boot_sr.c:2740-2745). Fix: call `log_stop_ha_delay_registration ();` before `log_checkpoint_daemon_destroy ();` in the error path, as `xboot_shutdown_server` does (boot_sr.c:3156). | Found independently by the systems-ha and shutdown-concurrency reviewers. The coordinator re-read the gate (log_manager.c:10966-10972), the daemon creation condition (11139-11145) and the maintenance status set (server_support.c:1767-1770). Level 3, not executed: the probe had HA disabled, so the daemon did not exist. |
| N-1 | nit | introduced (comment) | The `log_checkpoint_daemon_destroy` header says "the other log daemons stop in log_final" (log_manager.c:2002-2003). On the normal path the HA-delay daemon stops earlier, in `log_stop_ha_delay_registration`. | systems-ha. Level 2. |
| N-2 | nit | introduced (comment) | The `log_daemons_destroy` comment (log_manager.c:11197) reads as though the checkpoint daemon is normally destroyed there. After this PR that destroy is a NULL no-op fallback on both callers. | recovery-checkpoint. Level 2. |
| N-3 | PR text | — | The PR Remarks say the error-path calls return immediately for daemons not yet created. That is true only for failures before `pgbuf_daemons_init`/`log_initialize`. Later failures join live, idle daemons, which is correct and was verified at runtime (P1a). | recovery-checkpoint + probe P1a. |
| PE-2 | informational | pre-existing | `destroy_and_untrack_resource` clears the global pointer after `delete` (thread_manager.hpp:466-471), and every wake site does an unsynchronized `if (p) p->wakeup ()`. Safety rests entirely on ordering. Only checkpoint→pgbuf is asserted; the other orders are comment-only, as the PR's Remarks acknowledge. The `boot_shutdown_server_at_exit` atexit path (boot_sr.c:256-264) is still exposed, and the PR states it is out of scope. | shutdown-concurrency, recovery-checkpoint. Level 2. |
| PE-3 | informational, unverified | pre-existing | A stop request may be lost if `wakeup ()` arrives after the loop's `is_stopped ()` check but before the daemon sleeps. The daemon would then sleep one full period (for the checkpoint daemon, `checkpoint_interval`) before exiting (thread_waiter.cpp:81-86, thread_looper.cpp:121). The PR leaves this exposure unchanged. | shutdown-concurrency. Level 2, not verified by the coordinator. |

## Safety facts and effects outside the diff

| Fact | Owner | Source | Level | Result |
|---|---|---|---|---|
| `destroy_daemon` is NULL-safe and idempotent. It stops, joins, then deletes and NULLs. The join waits for an in-flight checkpoint to finish. | all three | thread_manager.cpp:206-212, thread_manager.hpp:453-481, thread_daemon.cpp:89-104, 213-238 | 3 (+4 for live and NULL inputs via P1a) | holds |
| Normal path: every page-fixing or sysop-ending thread is joined before `pgbuf_daemons_destroy`, and every checkpoint waker is gone before `log_checkpoint_daemon_destroy` (Q1). | concurrency (opus), recovery (sonnet), independent | server_support.c:700-735, boot_sr.c:3130-3174, log_manager.c:4034/6060/6226/6363, network_interface_sr.cpp:2827 | 3 | holds; the two reviewers agree independently |
| Inside `log_daemons_destroy`, every waker of the log-flush and remove-archive daemons is destroyed before them. The archive daemon wakes nothing. The base order had a real window here (archive destroyed first), and the PR closes it. | concurrency, recovery | log_page_buffer.c:2713, 5944; log_manager.c:11197-11203 | 3 | holds |
| Stopping the checkpoint daemon earlier cannot hang. Every helper alive at the old join point is alive at the new one, and the shutdown thread holds no CS or latch there. On the error path the checkpoint stop comes before `BO_DISABLE_FLUSH_DAEMONS`, so a checkpoint waiting on direct victims is still served. | concurrency, recovery | boot_sr.c:2827-2830, page_buffer.c:8967-9030, 18160-18175 | 3 | holds |
| Durability is unchanged. `log_final` flushes the log and all data pages itself and writes `is_shutdown=true` / `chkpt_lsa=append_lsa`. A checkpoint wake dropped after the stop is harmless. | recovery | log_manager.c:1937-1964, 10771-10776 | 3 (+4 via P1b: no restart recovery after either stop) | holds |
| The new assert fires only on a real ordering regression. `pgbuf_daemons_destroy` has two callers, both patched. The function is SERVER_MODE-only, and the helper returns false in SA. | systems-ha | page_buffer.c:18392-18401, boot_sr.c:2830/3174 | 3 (+4: the assert held at runtime in P1a) | holds |
| HA is not affected. No new log records or fields; the HA-delay stop position is unchanged on the normal path; archive-removal rules are unchanged (`logwr_get_min_copied_fpageid`, `log_max_archives`, under LOG_CS); `applylogdb` treats `LOG_END_CHKPT` as a no-op. | systems-ha | log_page_buffer.c:6287-6465, log_applier.c:7604, log_writer.c:1269 | 2-3 | holds |
| SA, CS and unit-test builds are unaffected. The boot_sr.c hunks are SERVER_MODE-only, the SA helper bodies are no-ops/false, and these files are not built for CS. | systems-ha | sa/ and cs/CMakeLists.txt, log_manager.h:25-27 | 2 (+4: debug build succeeded, including unit-test targets) | holds |

Behaviour change (not a defect): a remove-archive wake issued by the checkpoint or log-flush daemon during their final stop window is now honoured instead of dropped. That can mean one more removal pass at shutdown, under the same rules.

## Coverage and verification

Coverage table: [coverage.md](coverage.md). All 4 changed paths and every identified cross-domain risk have an owner and a result.

Shared challenge Q1 (does any waker outlive its wakee on either path?) went to shutdown-concurrency (opus) and recovery-checkpoint (sonnet). Both answered independently: no on the normal path. On the error path, shutdown-concurrency named the HA-delay daemon (PE-1). The systems-ha reviewer found the same item independently.

Checks the coordinator ran:

| Check | Command / location | Result |
|---|---|---|
| Debug build at head | `direnv exec . just configure-build` (preset debug_gcc) (build log kept locally) | pass (exit 0, 1785/1785) |
| Static analysis | `cubrid-static-check 26c69b7c… d360869c…` → [evidence/static-check.md](evidence/static-check.md) | 0 new cppcheck, 0 clang-tidy, 0 clones, no complexity flags |
| P1a: startup failure after `log_initialize` with live daemons | gdb fault injection (`partition_cache_init` returns -1), commands in [evidence/probe-gdb-cmds.txt](evidence/probe-gdb-cmds.txt); results in [evidence/probe-error-path.md](evidence/probe-error-path.md) | pass: checkpoint daemon destroyed while live, assert held, `log_final` reached, exit code 2, no crash |
| P1b: next start, 20k-row insert, stop, restart, stop | [evidence/probe-error-path.md](evidence/probe-error-path.md) | pass: no `RECOVERY: start` marker after either stop, data intact, stops rc 0 |
| GNU indent | systems-ha reviewer, `indent -l120 -lc120` (2.2.11) on head and base files | 0-line diff |
| PR CI at head d360869c (not rerun) | `gh pr checks 8847` at review start | build debug/release, test_medium/sql/sql_by_cci/shell and static checks pass. "Check TC PRs" fails because of the TC merge gate (both TC PRs have 0 changed files). |

Not run:
- The author's injection reproduction (`t28341-inject.patch` + `ck3.sh`, attached in Jira) was not replayed. The core FAIL→PASS evidence is the author's (level 5), backed by the reviewers' source argument (level 3).
- No HA or supplemental-log configuration was run, so PE-1 has no execution evidence.
- Shutdown wall-clock time was not measured, base vs head. The checkpoint join moved earlier but is not new.
- The lock-deadlock-detect and session-control daemons' transitive call closure was checked by grep only (low risk: in-memory work).
- The atexit shutdown path is out of scope per the PR.

## Dropped and rejected candidates

- systems-ha: 0 defects. C-1, a duplicate of PE-1, was merged. 4 nits; N-1 was kept, and nits 2-4 were dropped as stylistic or as restating PR text.
- recovery-checkpoint: 0 defects. CF-1 → N-3, CF-2 → PE-2, CF-3 → N-2. 7 hypotheses rejected with evidence, including: dropped checkpoint loses data, checkpoint interrupted mid-way, archives removed early, assert fires on error path, SA break.
- shutdown-concurrency: 0 introduced defects. PE-1, PE-2 and PE-3 were kept as pre-existing. 5 hypotheses rejected (H1–H5).

## Budget accounting

- Mode: bounded. The user set no absolute budget, and **no hard cap was enforced**.
- Agents: 3 in-process reviewers (opus/xhigh, sonnet/xhigh, sonnet/xhigh), 0 retries, plus the coordinator.
- Measured usage (harness-reported subagent tokens): shutdown-concurrency about 191k tokens (58 tool uses), recovery-checkpoint about 211k (65), systems-ha about 172k (64). Coordinator usage is unknown, and account quota telemetry was unavailable.
- Each reviewer's tool-use target (30-60) was met or slightly exceeded per harness count.

## Artifacts

- [coverage.md](coverage.md): per-path coverage table
- [manifest.md](manifest.md): pinned identity, budget and agent plan
- Reviewer reports, saved by the coordinator: [reviewers/r1-shutdown-concurrency.md](reviewers/r1-shutdown-concurrency.md), [reviewers/r2-recovery-checkpoint.md](reviewers/r2-recovery-checkpoint.md), [reviewers/r3-systems-ha.md](reviewers/r3-systems-ha.md)
- Evidence: [evidence/probe-error-path.md](evidence/probe-error-path.md) (runtime probe results), [evidence/probe-gdb-cmds.txt](evidence/probe-gdb-cmds.txt) (gdb fault-injection commands), [evidence/static-check.md](evidence/static-check.md) (static analysis output)
- Raw logs are kept locally and not published: build log, gdb output, server error logs, start/stop logs, and the `verdict.json` for this run.
