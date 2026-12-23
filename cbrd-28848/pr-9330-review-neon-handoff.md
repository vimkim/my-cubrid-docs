# Review Handoff — CUBRID/cubrid#9330 (`CBRD-28848`)

- **Model:** `Model: Gemini Neon (High) (gemini-4-neon-high, Antigravity CLI 1.6.3)`
- **Review Date:** `2026-12-23` (`Asia/Seoul`)
- **Main Report:** [pr-9330-review-neon.md](pr-9330-review-neon.md) | **Coverage:** [pr-9330-review-neon-coverage.md](pr-9330-review-neon-coverage.md)

## 1. Review Goal and Stop Reason

- **Goal:** Deep code review of [CUBRID/cubrid#9330](https://github.com/CUBRID/cubrid/pull/9330) (`[CBRD-28848] Return per-request and per-query runtime memory to the OS and bound operator work memory`) at its pinned snapshot.
- **Reason stopped:** The initial bounded review pass finished with verdict `changes-required` (5 confirmed defects: `F-1` [P1], `F-2`..`F-5` [P2]). Further progress requires author fixes for `F-1`..`F-5` and heavier verification environments (`Release` `-Werror`, `optdebug`, TSan, 2-node DBLink, HA active-standby failover, and companion CTP testcase PRs).

## 2. Pinned Snapshot Identity

- **Repository:** `CUBRID/cubrid`
- **PR URL:** https://github.com/CUBRID/cubrid/pull/9330
- **Comparison mode:** `pr-merge-base-to-head`
- **Base / Merge-base SHA:** `a20ed83b8e2cc0c656cc2a355afce88351aea34d`
- **Head SHA:** `d47f115a0532ed78a75f7c3da1775c569343b7fb`
- **Comparison command:** `git diff a20ed83b8e2cc0c656cc2a355afce88351aea34d d47f115a0532ed78a75f7c3da1775c569343b7fb`
- **Patch SHA-256:** `0029077ca5091afd1f01e298f3530b2e16610c75279891d13a6d702ec89fc8ca`

## 3. Confirmed Findings and Unresolved Risks

### Confirmed Defects (Must Fix Before Merge)
- **`F-1` [P1, Level 4]:** `src/session/session.c:686-701` (`BOOT_NORMAL_CLIENT_TYPE` omits `DB_CLIENT_TYPE_SLAVE_ONLY_BROKER` and `DB_CLIENT_TYPE_SO_BROKER_REPLICA_ONLY`; detached sessions lose client-type provenance).
- **`F-2` [P2, Level 4]:** `src/base/system_parameter.c:10610-10616, 10786-10833, 13396-13402` (premature `workmem_refresh_config ()` before `workmem_initialize ()`, missing refresh on `sysprm_set_to_default ()`, read-side re-arming in `sysprm_set_sysprm_value_from_parameter`).
- **`F-3` [P2, Level 4]:** `src/base/runtime_memory.c:1545-1555, 1593-1598, 1771` (Stage 2 ranks/evicts/gates solely on `untunable`, ignoring `tunable` fixed-grant work buffers).
- **`F-4` [P2, Level 4]:** `src/query/query_hash_join.c:10703-10747` + `src/base/runtime_memory.c:3757-3769, 4217-4254` (`hjoin_p2_drain_stage` misses `rtmem_qctx_adopt_detached_shards`, `rtmem_shard_drain_remote` retains empty extents without pressure, nested `rtmem_qctx_detach` clears `owner_tid=0`).
- **`F-5` [P2, Level 4]:** `src/session/session.c:859-862` + `src/base/runtime_memory.c:1759` + `src/transaction/log_tran_table.c:3396` (`SA_MODE` admin utilities & `loaddb -S` not exempt from Stage 2 aborts).

### Unresolved Material Risks (Awaiting Execution Replay)
- **`U-1` [P1, Level 3]:** `src/query/query_executor.c:23769, 23912` (`qexec_execute_remote_dml_sink` calls `dblink_dml_stmt_done ()` without `qexec_must_fail (thread_p)`).
- **`U-2` [P2, Level 3 + partial Level 5]:** `src/query/query_executor.c:27926, 28144` & `src/query/query_manager.c:1953-1976` (early `return NO_ERROR` paths skipping `qexec_must_fail ()`; live replay narrowed `LIMIT` grammar triggerability).
- **`U-3` [P2, Level 3]:** `src/query/query_manager.c:3752, 3768-3788` (`file_temp_retire ()` called on `preserved = true` temp file when `query_p == NULL`, asserting `entry != NULL` at `file_manager.c:4532`; unlocked `query_p` reads).
- **`U-4` [P2, Level 3]:** `src/base/runtime_memory.c:983, 1506-1522, 3245` (formal C++17 / TSan data race on `acc->abort_since_sec` in `rtmem_cancel_all_aborts_locked` vs parked `spare_acc`).
- **`U-5` [P2, Level 3]:** `src/query/memoize.cpp:526-529, 1116-1118` (empty `catch (const std::bad_alloc &)` leaving stale `ER_OUT_OF_VIRTUAL_MEMORY` in `er_errid ()`).
- **`U-6` [P3, Level 2/3]:** 9 minor/hardening items detailed in [pr-9330-review-neon.md](pr-9330-review-neon.md#unverified-risks-source-verified-awaiting-execution-replay).

## 4. Remaining Verification & Proposed Follow-Up Assignments

1. **Delta & Fix Revalidation (`systems` + `recovery`, 2 seats):** Once PR #9330 pushes fixes for `F-1`..`F-5`, pin the new `base..head` delta, re-run the `libcubrid.so`/`libcubridsa.so` probes for `F-1`..`F-5`, and verify `Release` (`-Werror`, `NDEBUG`) and `optdebug` (query-end leak asserts) builds cleanly.
2. **DBLink & Fault-Injection Verification (`recovery` / `ha-query`, 1 seat):** Execute a 2-node DBLink refusal test (`U-1`), fault-injected `qmgr_create_result_file` preserved-retire check (`U-3`), and `memoize::storage::new_storage` OOM check (`U-5`).
3. **TSan Concurrency Verification (`concurrency`, 1 seat):** Run ThreadSanitizer on `rtmem_cancel_all_aborts_locked` (`U-4`) and `g_pool` (`U-6`) under concurrent query execution + dynamic `runtime_memory_limit` toggling.
4. **Companion Testcase PRs:** Review `CUBRID/cubrid-testcases#5196` and `CUBRID/cubrid-testcases-private-ex#5942` when reviewing the next revision.

## 5. Completion Conditions

The review of PR #9330 is complete only when:
1. Confirmed defects `F-1`..`F-5` are fixed and re-verified against rebuilt libraries.
2. Unverified risks `U-1`..`U-5` are either fixed or disproven with execution evidence.
3. `Release` (`-Werror`) and `optdebug` builds pass cleanly.
4. The live remote PR `head` matches the revalidated snapshot with zero unreviewed delta commits.
