# Code re-review — CUBRID/cubrid#8847 [CBRD-28341] at `6143c6a29a62`

- PR: https://github.com/CUBRID/cubrid/pull/8847 (author hornetmj; base `develop`, head branch `CBRD-28341-shutdown-order`)
- Reviewed snapshot: merge base `09a34bf50ca317cba348ee11144a18094b6ddddf`, head `6143c6a29a62c042690765ef412d7fd834dc9986` (rechecked unchanged 2026-12-03 16:36 KST)
- Comparison: `git diff 09a34bf50ca317cba348ee11144a18094b6ddddf 6143c6a29a62c042690765ef412d7fd834dc9986` — 4 files, +48/-5, patch SHA-256 `7238c4980b996d07861a03d6947b15e93c9c2666c700d4e0960ad4219ec01373`
- Previous review: [code-review-pr8847-d360869/report.md](../code-review-pr8847-d360869/report.md) (head `d360869c573f`, merge base `26c69b7c6962`)
- Delta since then: `6bb7416f0c` (author fix for PE-1 and N-1) and `6143c6a29a` (merge of `develop` up to `09a34bf50ca3`; 191 files changed on develop between the two merge bases)
- Goal: check that the earlier items are resolved and review the new change. Check how the develop merge interacts with the new shutdown order (other daemons, HA, recovery).
- Mode: local re-review for the pr-review-mgr workflow. Nothing was posted to GitHub.

## Verdict

**`no-confirmed-findings`**. Follow-up review required: **no**.

The PR content changed only in `6bb7416f0c`. It adds `log_stop_ha_delay_registration ()` before `log_checkpoint_daemon_destroy ()` on the `boot_restart_server` `error:` path (boot_sr.c:2860) and corrects the comment that N-1 flagged. That closes PE-1: on both shutdown paths every daemon that can wake the page flush daemon is now stopped before `pgbuf_daemons_destroy`. The develop merge adds one new page-fixing daemon (heap-bestspace, CBRD-27761) and one new caller of `log_wakeup_checkpoint_daemon` (checkdb repair). Both are stopped before the checkpoint and page buffer daemons, so the new order holds. The develop change makes this fix more useful: `logpb_checkpoint` now also writes the bestspace map pages, so a checkpoint fixes more pages and is more likely to need a victim buffer during shutdown.

## Status of earlier items

| ID | Earlier summary | Status at `6143c6a` | Evidence |
|---|---|---|---|
| PE-1 | HA-delay daemon not stopped before `pgbuf_daemons_destroy` on the restart-failure path | **resolved** (`6bb7416f0c`) | boot_sr.c:2860-2864. `destroy_daemon (daemon *&)` is NULL-safe and clears the pointer (thread_manager.hpp:177, thread_manager.cpp:206). The repeat call in `log_daemons_destroy` (log_manager.c:11257-) is then a no-op. |
| N-1 | "the other log daemons stop in log_final" comment | **resolved** | log_manager.c:2054-2066 now says "the remaining log daemons". |
| N-2 | `log_daemons_destroy` comment reads as if the checkpoint daemon normally stops there | unchanged (nit, optional) | log_manager.c:11257-11265 |
| N-3 | PR text: "error-path calls return immediately for daemons not yet created" holds only for early failures | unchanged (PR text, optional) | PR Remarks "시험 범위" bullet; earlier probe P1a showed later failures join live daemons correctly |
| PE-2 / PE-3 | Unsynchronized `if (p) p->wakeup ()`; possible lost stop wakeup | unchanged, pre-existing, informational | not touched by the delta |

## Confirmed findings

None.

## New observations (non-blocking)

| ID | Priority | Introduced? | Summary | Evidence |
|---|---|---|---|---|
| N-4 | PR text, optional | — (develop merge) | The PR Remarks list the callers of `log_wakeup_checkpoint_daemon` as `log_sysop_end_final`·`log_complete`·`slog_checkpoint`. After the develop merge there is one more: `heap_bsmap_repair_checkpoint` (heap_file.c:18369, called from checkdb repair at 18385/18440/18451). It runs on a request worker, which `css_init` joins before `xboot_shutdown_server`, and it does not exist on the restart-failure path. The safety claim still holds; only the list is incomplete. | coordinator, source level 3 |
| PE-4 | informational | pre-existing (develop) | On both paths the HA-delay daemon and the checkpoint daemon stop after `vacuum_stop_master` (boot_sr.c:2848→2860/2861, 3207→3219). The HA-delay task logs (`log_append_ha_server_state`, log_manager.c:11052). A checkpoint now logs too, through `heap_bestspace_checkpoint` (log_page_buffer.c:7510). On the normal path the shutdown comment says HA-delay must stop before the vacuum master (boot_sr.c:3201). On the error path that order was already reversed before this PR (the daemon stopped in `log_final`). The PR moves both stops earlier, which narrows the window. It does not widen it. | coordinator, source level 3; not executed |

## Safety facts for the delta and the merge

| Fact | Source | Level | Result |
|---|---|---|---|
| The new heap-bestspace daemon fixes heap and map pages and runs system operations, so it can wake both the page flush and the checkpoint daemons. It is destroyed right after `vacuum_stop_workers`, before CDC/PL/parallel-query cleanup, the checkpoint stop and `pgbuf_daemons_destroy`, on both paths. | boot_sr.c:2847 vs 2861/2864; 3169 vs 3219/3220; heap_file.c:23232-23246 | 3 | holds |
| `heap_bestspace_daemon_destroy` is NULL-safe when the restart fails before `heap_bestspace_daemon_init` (boot_sr.c:2505). | heap_file.c:23232-23246 | 3 | holds |
| `log_run_deferred_restart_checkpoint` (boot_sr.c:2507) runs `logpb_checkpoint` on the boot thread, not on the checkpoint daemon, so it adds no waker to the shutdown order. | log_manager.c:1145-1184 | 3 | holds |
| Only one new daemon in the develop delta: a sweep of `git diff 26c69b7c..09a34bf5 -- src` for `create_daemon`, `destroy_daemon`, `*_daemons_init/destroy` and new `log_wakeup_checkpoint_daemon` / `pgbuf_wakeup_page_flush_daemon` callers found only the heap-bestspace daemon and `heap_bsmap_repair_checkpoint`. | grep over the delta | 2 | holds |
| Normal-path order at head: … → `heap_bestspace_daemon_destroy` → … → `heap_bestspace_checkpoint` (shutdown thread) → `log_stop_ha_delay_registration` → `vacuum_stop_master` → CDC/PL/parallel query → `log_checkpoint_daemon_destroy` → `pgbuf_daemons_destroy` → `log_final`. The PR's hunk merged cleanly with develop's bestspace changes. | boot_sr.c:3164-3223 | 3 | holds |
| Error-path order at head: `vacuum_stop_workers` → `heap_bestspace_daemon_destroy` → `vacuum_stop_master` → PL/CDC/parallel query → `log_stop_ha_delay_registration` → `log_checkpoint_daemon_destroy` → `BO_DISABLE_FLUSH_DAEMONS` → `pgbuf_daemons_destroy`. | boot_sr.c:2845-2865 | 3 | holds |
| The PR diff content is the same as the review-flow draft (`diff.patch`). Apart from `6bb7416f0c`, it is identical to the previous review's diff (only hunk offsets differ). | `diff` of both patches without `index`/`@@` lines | 4 | holds |

## Coverage and verification

Coverage: [coverage.md](coverage.md). All 4 changed paths, the `6bb7416f0c` delta and the develop-merge interactions have a result.

| Check | Command / location | Result |
|---|---|---|
| PR delta isolation | `git log --first-parent d360869c..6143c6a2`; patch comparison of old and new PR diffs | only `6bb7416f0c` changes PR content |
| Develop interaction sweep | `git diff 26c69b7c..09a34bf5 -- <4 PR files>` (read in full) and grep over all of `src` | heap-bestspace daemon and repair-checkpoint waker found, both ordered safely |
| PR CI at head 6143c6a (run [46912241842](https://github.com/CUBRID/cubrid/actions/runs/46912241842), not rerun) | `gh pr checks 8847` | build debug/release, test_medium, test_sql, test_sql_by_cci, code-style, cppcheck pass. test_shell failed in shard 15 only. "Check TC PRs" fails because of the TC merge gate (both TC PRs have 0 changed files). |
| test_shell failure attribution | `cubrid-tc-health pr 8847` | 2 failing TCs, neither new: `_06_issues/_26_2h/cbrd_27139` (untriaged repeated, 14 days: 57 PRs, 116F/0P) and `_40_guava/cbrd_28270` (known blocker, 34 PRs, 81.7% fail). Recommendation INVESTIGATE refers to registering the repeated failure, not to this PR. |

Not run:
- No local build or runtime probe at this head. CI debug and release builds passed at `6143c6a`. The delta is one call to an existing function. The previous review's runtime probe (P1a/P1b, at `d360869`) covered the same error path with HA disabled.
- No HA or `supplemental_log` configuration, so the PE-1 fix has source-level evidence only (as the author also states).
- The shell job's raw log could not be downloaded (`gh` returned an empty log / HTTP/2 GOAWAY). Attribution relies on the tc-health classification.
- No independent second reviewer: this was a coordinator-only delta review (see Budget).

## Dropped and rejected candidates

- "The develop bestspace checkpoint inside the checkpoint daemon needs the bestspace daemon alive": rejected. `heap_bestspace_checkpoint` pins the registry itself and does not use the daemon (heap_file.c:22141-22213).
- "The concurrent shutdown-thread and checkpoint-daemon `heap_bestspace_checkpoint` calls conflict": not attributable to this PR. The same overlap exists in develop without the PR, and the PR shortens it. Not pursued further.
- "A test_shell failure is caused by the shutdown order": rejected. Both TCs fail across 34-57 unrelated PRs.

## Budget accounting

- Mode: bounded. No absolute budget was given, and **no hard cap was enforced**.
- Agents: 0 reviewer subagents. The coordinator did the whole review. The PR delta is 2 code lines, and the pr-review-mgr kickoff asked to limit fan-out on the shared Claude slot. The skill's default independent challenge was therefore not run. This is recorded as a coverage limit. The previous review's 3-reviewer coverage still applies to the unchanged hunks.
- Measured usage: unknown (no per-session telemetry available).

## Artifacts

- [coverage.md](coverage.md): coverage per path and per interaction
- [manifest.md](manifest.md): pinned identity, budget and plan
