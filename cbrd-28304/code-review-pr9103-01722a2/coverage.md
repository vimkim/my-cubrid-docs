# Coverage — CUBRID/cubrid#9103 @ 01722a217c5c (+ TC #5657 @ 3043eff084)

| Path / invariant | Primary | Secondary | Required verification |
|---|---|---|---|
| log_recovery.c relocation state (set/clear lifetime, relocate_volume_label) | recovery (opus) | systems-storage (path semantics), ha-concurrency (entry points, parallel redo) | source trace + runtime restore probe |
| log_recovery.h externs | systems-storage | — | build (coordinator) |
| recovery.c RV_fun undo/redo split | recovery | systems-storage (no stale refs) | source + build |
| disk_manager.c NEWVOL redo (format error now fatal; collision check) | recovery | systems-storage (fileio semantics) | source; runtime probe if candidate |
| disk_manager.c FORMAT undo (relocated unformat) | recovery | systems-storage | source |
| disk_manager.c FORMAT redo header image relocation (var-area layout vs later physical redo) | recovery | systems-storage | source; probe if candidate |
| disk_manager.c LINK / CHANGE_CREATION split, undo never fails | recovery | systems-storage | source |
| disk_manager.h prototypes | systems-storage | — | build |
| log_page_buffer.c logpb_restore hook | ha-concurrency (callers: restoredb/restoreslave/levels) | recovery | source |
| _vinf / volume discovery after relocation | systems-storage | — | runtime (TC run) |
| HA/log consumers of RVDK records | ha-concurrency | — | source (N/A justification) |
| Parallel redo visibility of globals | ha-concurrency | recovery | source |
| TC shell/_06_issues/_26_2h/cbrd_28304 (rulebook, bug-path, flakiness) | tc-ci | coordinator (focused local run) | rules-check + Read + local run |
| CI run 48518628277 failure attribution | tc-ci | coordinator | cubrid-tc-health/tcr/tcc |

Shared challenge Q1 (independent): later/interrupted replay after restoredb -u touching old path A or leaving chain/_vinf at A — owners: recovery (opus) and ha-concurrency (sonnet).
Concurrency: folded into ha-concurrency (restoredb runs SA; only parallel redo is relevant).
Performance: N/A as a dedicated role — change only affects recovery of 4 rare disk record types (string formatting per record); no hot path.

## Results

| Row | Reviewer evidence | Result | Remaining action |
|---|---|---|---|
| relocation state lifetime | recovery L3, ha L3 | holds | none (N-2 hardening optional) |
| path rule == backup rule | systems L4 (libcubridsa probe) | holds | none |
| RV_fun split / removed symbols | systems L3 + coordinator build | holds | none |
| NEWVOL redo (format error, -124) | recovery L3, systems L3 | holds; stricter restart (N-1) | none |
| FORMAT undo relocated | recovery L3, systems L3 | holds; U-2 theoretical | none |
| FORMAT redo header image | recovery L3, systems L3 | holds | none |
| LINK / CHANGE_CREATION split | recovery L3, systems L3 | holds | none |
| logpb_restore hook / callers | ha L2-3 | holds (restoredb, restoreslave, scripts) | none |
| _vinf / volume discovery | systems L3 + coordinator P1 L5 | holds | none |
| HA / log consumers | ha L2 | not affected | none |
| parallel redo | ha L3, recovery L3 | not affected (SA only) | none |
| Q1 later/interrupted replay | recovery (opus) + ha (sonnet) independently: U-1 | unverified risk; coordinator P2 safe (clean source), P3/P4 inconclusive | optional hardening |
| TC cbrd_28304 | tc-ci rules-check/read + CI PASS 6/6 + coordinator P1 | passes; non-blocking notes T-1..T-8 | T-3 before merge |
| CI attribution | tc-ci (baseline 48580344472) | no PR-attributable failure; shard 28 not run (infra) | optional shard-28 rerun |
