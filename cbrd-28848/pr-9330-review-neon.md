# Code Review Report — CUBRID/cubrid#9330 (`CBRD-28848`)

- **Model:** `Model: Gemini Neon (High) (gemini-4-neon-high, Antigravity CLI 1.6.3)`
- **Review Date:** `2026-12-23` (`Asia/Seoul`)
- **PR:** [CUBRID/cubrid#9330](https://github.com/CUBRID/cubrid/pull/9330) — `[CBRD-28848] Return per-request and per-query runtime memory to the OS and bound operator work memory` (author: `xmilex-git`, 93 changed files, `+11,439 / -3,045`)
- **JIRA:** [CBRD-28848](https://jira.cubrid.org/browse/CBRD-28848)
- **Pinned Revision Identity:**
  - `base`: `a20ed83b8e2cc0c656cc2a355afce88351aea34d`
  - `head`: `d47f115a0532ed78a75f7c3da1775c569343b7fb`
  - `merge_base`: `a20ed83b8e2cc0c656cc2a355afce88351aea34d`
  - Exact comparison: `git diff a20ed83b8e2cc0c656cc2a355afce88351aea34d d47f115a0532ed78a75f7c3da1775c569343b7fb`
  - Patch SHA-256: `0029077ca5091afd1f01e298f3530b2e16610c75279891d13a6d702ec89fc8ca`
- **Companion Documents:** [Coverage Matrix](pr-9330-review-neon-coverage.md) | [Follow-up Handoff](pr-9330-review-neon-handoff.md)

**Executive Summary:** The core runtime allocator (`rtmem_*`), lock-free `query_ctx` shard handoff (`SC-1`), work memory accounting (`workmem_*`), plan cache shared pool, collection/MIDXKEY domain deduplication, and local DML/`SELECT INCR` refusal handling are well-engineered overall. However, **five concrete defects (`1 P1`, `4 P2`) were confirmed against compiled `debug_gcc` `libcubrid.so` / `libcubridsa.so` binaries**:

1. HA standby/replica `ACCESS_MODE=SO` user brokers (`DB_CLIENT_TYPE_SLAVE_ONLY_BROKER`, `DB_CLIENT_TYPE_SO_BROKER_REPLICA_ONLY`) are wrongly exempted from `runtime_memory_limit` and shield eligible sessions (`F-1`, P1).
2. `workmem_refresh_config ()` is called prematurely before `workmem_initialize ()` (arming limits during crash recovery / `SA_MODE` tools), omitted on `sysprm_set_to_default ()`, and triggered as a side effect of read-only parameter queries (`F-2`, P2).
3. Stage 2 victim selection ranks, evicts, and gates candidacy solely on `untunable`, ignoring `tunable` fixed-grant work buffers (`F-3`, P2).
4. Detached worker shards in `hjoin_p2_drain_stage`, `rtmem_shard_drain_remote`, and nested `rtmem_qctx_detach` pin freed query memory until query end (`F-4`, P2).
5. `SA_MODE` admin utilities (`loaddb -S`, `checkdb`, `compactdb`, `upgradedb`, `csql --sysadm -S`) are not exempt from `runtime_memory_limit` Stage 2 aborts (`F-5`, P2).

Five additional material source-verified risks (`U-1` [P1] remote DBLink DML atomicity gap; `U-2`..`U-5` [P2]) remain unverified by runtime execution and are documented separately below.

---

## Verdict and Follow-up

- **Verdict:** `changes-required`
- **Confirmed findings:** 5 (`P0: 0`, `P1: 1`, `P2: 4`, `P3: 0`)
- **Unverified risks:** 14 (`P1: 1`, `P2: 4`, `P3: 9`)
- **Follow-up review required:** `yes` — fixes for `F-1`..`F-5` and resolution or runtime verification of `U-1`..`U-5`, plus `release_gcc` (`-Werror`), ThreadSanitizer, and DBLink/HA verification, are required before merge.
- **Coverage:** Source-level inspection covers 93/93 changed files ([Coverage Matrix](pr-9330-review-neon-coverage.md)); execution coverage covers `debug_gcc` build & install, `cubrid-static-check`, and 6 independent coordinator replay probes (`release_gcc`, `optdebug`, TSan, 2-node DBLink, HA active-standby failover, and companion testcase PRs `#5196` / `#5942` were not run).

---

## Confirmed Findings

### [P1] `F-1`: HA standby/replica `ACCESS_MODE=SO` user brokers are wrongly exempted from `runtime_memory_limit` and shield eligible sessions

- **Location:** [`src/session/session.c:686-701`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/session/session.c#L686-L701) (`session_is_tran_eligible_for_rtmem_limit`), [`src/transaction/boot.h:34-43`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/transaction/boot.h#L34-L43) (`BOOT_NORMAL_CLIENT_TYPE`), [`src/base/runtime_memory.c:1770-1797`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/runtime_memory.c#L1770-L1797) (`rtmem_stage2_enforce`).
- **Preconditions & Actors:** Any HA standby or replica server serving normal read-only application queries through an `ACCESS_MODE=SO` broker (`src/broker/cas_execute.c:541,545` registers `DB_CLIENT_TYPE_SLAVE_ONLY_BROKER` or `DB_CLIENT_TYPE_SO_BROKER_REPLICA_ONLY`).
- **Violated Invariant:** Stated specification in PR #9330 / CBRD-28848: only system transactions, internal daemons, HA replication (`LOG_APPLIER`/`LOG_COPIER`), admin utilities, and `loaddb` are exempt; normal user connections (including read-only brokers and normal `dba` connections) are subject to `runtime_memory_limit`.
- **Source Argument & Attribution:** `session_is_tran_eligible_for_rtmem_limit ()` returns `BOOT_NORMAL_CLIENT_TYPE (client_type) && !BOOT_IS_LOADDB_CLIENT_TYPE (client_type)`. In `src/transaction/boot.h:34-43`, `BOOT_NORMAL_CLIENT_TYPE` lists `BROKER`, `READ_ONLY_BROKER`, `RW_BROKER_REPLICA_ONLY`, and `RO_BROKER_REPLICA_ONLY`, but **omits** `DB_CLIENT_TYPE_SLAVE_ONLY_BROKER` and `DB_CLIENT_TYPE_SO_BROKER_REPLICA_ONLY` (both are listed in `BOOT_READ_ONLY_CLIENT_TYPE` at `boot.h:63-68`). Consequently, every `SO` broker connection on an HA standby or replica node evaluates to `eligible = false`, bypassing 90% throttling and Stage 2 aborts/kills AND counting toward `covered` as `ineligible_top = 1U` (`runtime_memory.c:1770,1784-1797`), which shields smaller eligible sessions as well. Separately, when a session detaches (`tran_index == -1`), `session.c:700` loses `client_type` provenance and falls back to `session_id != DB_EMPTY_SESSION`, flipping detached exempt sessions (such as admin or `loaddb` sessions) to eligible.
- **Coordinator Replay Evidence (Level 4):** Compiled a C++17 probe against `src/transaction/boot.h` and `src/compat/db_client_type.hpp` linked with built `debug_gcc` `libcubrid.so` evaluating `BOOT_NORMAL_CLIENT_TYPE(ct) && !BOOT_IS_LOADDB_CLIENT_TYPE(ct)` for every broker/utility/HA client type (exit `0`):
  ```text
  DB_CLIENT_TYPE_BROKER                    normal=1 ro=0 admin=0 loaddb=0 => rtmem_eligible=1
  DB_CLIENT_TYPE_READ_ONLY_BROKER          normal=1 ro=1 admin=0 loaddb=0 => rtmem_eligible=1
  DB_CLIENT_TYPE_SLAVE_ONLY_BROKER         normal=0 ro=1 admin=0 loaddb=0 => rtmem_eligible=0
  DB_CLIENT_TYPE_RW_BROKER_REPLICA_ONLY    normal=1 ro=0 admin=0 loaddb=0 => rtmem_eligible=1
  DB_CLIENT_TYPE_RO_BROKER_REPLICA_ONLY    normal=1 ro=1 admin=0 loaddb=0 => rtmem_eligible=1
  DB_CLIENT_TYPE_SO_BROKER_REPLICA_ONLY    normal=0 ro=1 admin=0 loaddb=0 => rtmem_eligible=0
  DB_CLIENT_TYPE_LOG_APPLIER               normal=0 ro=0 admin=0 loaddb=0 => rtmem_eligible=0
  DB_CLIENT_TYPE_LOG_COPIER                normal=0 ro=0 admin=0 loaddb=0 => rtmem_eligible=0
  DB_CLIENT_TYPE_ADMIN_UTILITY             normal=0 ro=0 admin=1 loaddb=0 => rtmem_eligible=0
  DB_CLIENT_TYPE_LOADDB_UTILITY            normal=1 ro=0 admin=0 loaddb=1 => rtmem_eligible=0
  ```
- **User Impact:** HA standby and replica servers running `ACCESS_MODE=SO` brokers receive zero `runtime_memory_limit` protection against runaway user queries and remain exposed to OS/cgroup OOM kills.
- **Suggested Fix:** Check `(BOOT_NORMAL_CLIENT_TYPE (client_type) || BOOT_READ_ONLY_CLIENT_TYPE (client_type)) && !BOOT_IS_LOADDB_CLIENT_TYPE (client_type)` (or an explicit `switch` over `DB_CLIENT_TYPE`) in `session_is_tran_eligible_for_rtmem_limit ()`, and cache eligibility on `SESSION_STATE` / `rtmem_query_account_t` so detached sessions preserve their original client-type classification.

---

### [P2] `F-2`: `workmem_refresh_config ()` is invoked prematurely during boot/recovery and on read-only parameter queries, while omitted on `sysprm_set_to_default ()`

- **Location:** [`src/base/system_parameter.c:10610-10616`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/system_parameter.c#L10610-L10616) (`sysprm_set_value_internal`), [`src/base/system_parameter.c:10786-10833`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/system_parameter.c#L10786-L10833) (`prm_set_default_internal`), [`src/base/system_parameter.c:13396-13402`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/system_parameter.c#L13396-L13402) (`sysprm_set_sysprm_value_from_parameter`), [`src/base/work_memory.c:209-277`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/work_memory.c#L209-L277).
- **Preconditions & Actors:** Any server or `SA_MODE` utility loading `runtime_memory_limit` / `runtime_memory_target` / `work_memory_policy` from `cubrid.conf`, resetting them via `sysprm_set_to_default ()` / `prm_set_default ()`, or reading them via `sysprm_obtain_parameters ()` (`sysprm_set_sysprm_value_from_parameter`).
- **Violated Invariant:** Runtime memory limits must only activate after `workmem_initialize ()` (once `er_init`, `IO_PAGESIZE`/`LOG_PAGESIZE`, `data_buffer_size`, `log_recovery`, and `xcache_initialize` are ready), must refresh on default reset, and read-only parameter queries must not mutate live allocator configuration.
- **Source Argument & Attribution:**
  1. `sysprm_set_value_internal ()` invokes `workmem_refresh_config ()` unconditionally under `#if !defined (CS_MODE)` without checking `g_wm_cfg.initialized`. During `boot_restart_server ()` (`src/transaction/boot_sr.c:2061`), `sysprm_load_and_init ()` executes before `log_recovery ()`, `pgbuf_initialize ()`, `workmem_initialize ()` (`boot_sr.c:2545`), and `session_states_init ()`. Setting `runtime_memory_limit` in `cubrid.conf` arms `g_rtmem_limit_bytes` prematurely during crash recovery (and inside `SA_MODE` utilities that never call `workmem_initialize ()`) with uninitialized buffer sizes and `eligible_cb == NULL`.
  2. `prm_set_default_internal ()` resets `prm->value = prm->default_value` and marks `PRM_DEFAULT_USED`, but omits `workmem_refresh_config ()`, leaving `g_rtmem_limit_bytes` / `g_wm_cfg` stale.
  3. `sysprm_set_sysprm_value_from_parameter ()` is a read/copy helper (`prm -> prm_value`) invoked by `sysprm_obtain_parameters ()` and `sysprm_get_force_server_parameters ()`, yet calls `workmem_refresh_config ()`, causing read-only parameter inspection to re-read `/proc/meminfo` & cgroup files, trigger `workmem_on_pressure ()`, and re-arm `g_rtmem_limit_bytes` even after `rtmem_set_limit_bytes (0, NULL)` or `workmem_finalize ()`.
- **Coordinator Replay Evidence (Level 4):** Linked a C++17 driver against built `debug_gcc` `libcubridsa.so` with a scratch `cubrid.conf` setting `runtime_memory_limit=64M` (exit `0`):
  ```text
  [Step 0] Before sysprm_load_and_init: rtmem_get_limit_bytes() = 0
  [Step 1] After sysprm_load_and_init (with conf runtime_memory_limit=64M, BEFORE workmem_initialize!): rc=0 rtmem_get_limit_bytes() = 67108864
  [Step 2] After workmem_initialize(): rtmem_get_limit_bytes() = 67108864
  [Step 3a] validate(80M) rc=0
  [Step 3b] After change to 80M: rtmem_get_limit_bytes() = 83886080
  [Step 4] After sysprm_set_to_default(PRM_ID_RUNTIME_MEMORY_LIMIT, false): rc=0 is_default=1 rtmem_get_limit_bytes() = 83886080 (STALE! Stuck at 83886080)
  [Step 5a] After rtmem_set_limit_bytes(0, NULL): rtmem_get_limit_bytes() = 0
  [Step 5b] After READ-ONLY sysprm_obtain_parameters("runtime_memory_limit"): rc=0 rtmem_get_limit_bytes() = 214853989168 (RE-ARMED BY READ!)
  ```
- **User Impact:** Crash recovery and `SA_MODE` utilities arm hard memory limits before boot completes; `sysprm_set_to_default ()` fails to take effect; read-only parameter queries mutate live runtime allocator limits.
- **Suggested Fix:** Guard `workmem_refresh_config ()` with `if (!__atomic_load_n (&g_wm_cfg.initialized, __ATOMIC_ACQUIRE)) return;` (and reset `g_wm_cfg.initialized = false` in `workmem_finalize ()`), remove the call from `sysprm_set_sysprm_value_from_parameter ()`, and add the refresh call to `prm_set_default_internal ()`.

---

### [P2] `F-3`: Stage 2 victim selection ranks, evicts, and gates candidacy solely on `untunable`, ignoring `tunable` fixed-grant work buffers

- **Location:** [`src/base/runtime_memory.c:1545-1555`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/runtime_memory.c#L1545-L1555) (`rtmem_session_beats`), [`src/base/runtime_memory.c:1593-1598`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/runtime_memory.c#L1593-L1598) (`rtmem_scan_keeps`), [`src/base/runtime_memory.c:1771`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/runtime_memory.c#L1771) (`rtmem_stage2_enforce`).
- **Preconditions & Actors:** Concurrent sessions exceeding `runtime_memory_limit` where one session holds large fixed-grant work buffers (`rtmem_workbuf_alloc` / `workmem_buf_alloc`, e.g., sort, hash join, hash aggregate — counted exclusively in `tunable_bytes`) and another session holds `> 4 MiB` of `untunable` memory.
- **Violated Invariant:** Stated specification: Stage 2 chooses sessions holding `> 4 MiB` in descending order of held memory (disconnected sessions first, then largest holders).
- **Source Argument & Attribution:** `rtmem_stage2_enforce ()` gates candidate inclusion on `sess[i].untunable > 0 && (sess[i].untunable + sess[i].tunable) > RTMEM_MIN_REQ_BYTES` (`runtime_memory.c:1771`), `rtmem_session_beats ()` compares `a->untunable > b->untunable` before ever considering `untunable + tunable` (`1550-1554`), and `rtmem_scan_keeps ()` compares `untunable_a > untunable_b` only (`1597`). Because `rtmem_workbuf_alloc ()` accounts strictly into `tunable_bytes`, a session holding `80 MiB` of fixed-grant work buffers with `0` `untunable` is completely excluded from candidacy, and even with `~1.6 MiB` `untunable` + `80 MiB` `tunable` (`85.6 MiB` total) it ranks below a `6.8 MiB` `untunable` session.
- **Coordinator Replay Evidence (Level 4):** Executed against built `debug_gcc` `libcubrid.so` with `rtmem_session_account_create`, `rtmem_account_add_tunable`, `rtmem_alloc`, and `rtmem_periodic_check` (exit `0`):
  ```text
  [Case 1A limit=64MiB] Session A (0 untunable + 80 MiB tunable): chosen=0 aborted=0 used=83886080
  [Case 1A limit=64MiB] Session B (~5 MiB untunable + 0 tunable): chosen=1 aborted=0 used=6815744
  [Case 1B limit=88MiB] Session A (~1 MiB untunable + 80 MiB tunable = ~81 MiB): chosen=0 aborted=0 used=85655552
  [Case 1B limit=88MiB] Session B (~5 MiB untunable + 0 tunable = ~5 MiB): chosen=1 aborted=0 used=6815744
  ```
- **User Impact:** Under `runtime_memory_limit` pressure, small unrelated user sessions (`~5-7 MiB`) are aborted with `-3` ahead of `80+ MiB` fixed-buffer sort/hash sessions.
- **Suggested Fix:** Rank, evict (`rtmem_scan_keeps`), and gate candidacy (`rtmem_stage2_enforce:1771`) by combined `untunable + tunable` (or include non-shrinkable `fixed_grant` workbuf bytes in the primary ranking/gating metric).

---

### [P2] `F-4`: Detached worker shards in `hjoin_p2_drain_stage`, `rtmem_shard_drain_remote`, and nested `rtmem_qctx_detach` pin freed query memory until query end

- **Location:** [`src/query/query_hash_join.c:10703-10747`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/query/query_hash_join.c#L10703-L10747) (`hjoin_p2_drain_stage`), [`src/base/runtime_memory.c:3757-3769`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/runtime_memory.c#L3757-L3769) (`rtmem_shard_drain_remote`), [`src/base/runtime_memory.c:4217-4254`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/runtime_memory.c#L4217-L4254) (`rtmem_qctx_detach`), [`src/base/runtime_memory.c:5308-5342`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/runtime_memory.c#L5308-L5342) (`rtmem_free_slow`).
- **Preconditions & Actors:**
  1. Parallel hash join (`bs->num_lanes > 1`) spilling into Phase 2 (`hjoin_p2_drain_stage`), where the leader destroys worker-allocated `bs->ht0` `coll_chunks` (allocated by `hjoin_ht0_build_task` after `query_hash_join.c:4323`'s earlier adoption) and drains worker-allocated `ps->probe_exch` batches/slots without calling `rtmem_qctx_adopt_detached_shards (bs->qctx)`.
  2. Any thread performing nested `rtmem_qctx_attach` / `rtmem_qctx_detach` on the same `qctx` (e.g., `qmgr_execute_query` outer attach + inner `qmgr_create_new_temp_file` / `memoize` / `scan_manager` / `px_scan_result_handler` detach).
- **Violated Invariant:** Freed memory from completed parallel workers and spilled hash-join stages must be reclaimed immediately so Phase 2 has the full budget available and does not retain peak RSS or trigger spurious Stage 2 aborts.
- **Source Argument & Attribution:**
  - When a worker detaches (`owner_tid = 0`) and the leader frees worker chunks without adopting first, `rtmem_free_slow ()` sees `owner_tid != self` and pushes every chunk onto `remote_free` / `remote_direct_free`, reclaiming zero bytes.
  - Even if `rtmem_qctx_adopt_detached_shards (qctx)` runs *after* those frees while not yet under hard-limit pressure, `rtmem_shard_drain_remote ()` only returns empty extents under `rtmem_under_pressure_fast ()` (omitting `rtmem_free_slow:5330`'s adopted-shard return check), so empty extents remain pinned in `untunable`.
  - `rtmem_qctx_detach ()` clears `cur_heap->last_qctx` and sets `cur->owner_tid = 0` unconditionally on every call without tracking per-thread nesting depth, detaching the thread's own shard while an outer `rtmem_qctx_attach` is still active so subsequent local frees route through `remote_free` and reclaim zero bytes.
- **Coordinator Replay Evidence (Level 4):** Executed against built `debug_gcc` `libcubrid.so` with a worker thread allocating `16 MiB` (`128 x 128 KiB`) and detaching, followed by leader frees with/without adoption and nested attach/detach (exit `0`):
  ```text
  [SP-1] After worker alloc 16 MiB + detach: delta_untunable=19070976 qctx_held=19070976
  [SP-1] After leader frees all 16 MiB WITHOUT adopt: delta_untunable=19070976 qctx_held=19070976
  [SYS-04] After rtmem_qctx_adopt_detached_shards (no pressure): delta_untunable=19070976 qctx_held=19070976
  [SP-1 contrast] Batch2 before adopt+free delta_untunable=38141952 -> AFTER adopt-then-free delta_untunable=19070976 (reclaimed=19070976)
  [SYS-04 nested] After inner detach + free 8 MiB while outer attach active: before=19070976 after=19070976 (reclaimed=0)
  ```
- **User Impact:** Elevated Phase 2 peak RSS in parallel spilled hash joins (defeating the explicit intent at `query_hash_join.c:10703`: *"Free resident ht0 and Stage 2 Bloom before Phase 2 starts so the full M budget is available"*) and unnecessary retention after nested `rtmem_qctx_detach`.
- **Suggested Fix:** Call `rtmem_qctx_adopt_detached_shards (bs->qctx)` at the start of `hjoin_p2_drain_stage ()` (and in `hjoin_build_clear ()` when `bs->num_lanes > 1`); return empty extents of adopted shards in `rtmem_shard_drain_remote ()`; track per-thread attach nesting depth in `rtmem_qctx_detach ()`.

---

### [P2] `F-5`: `SA_MODE` admin utilities (`loaddb -S`, `checkdb`, `compactdb`, `upgradedb`, `csql --sysadm -S`) are not exempt from `runtime_memory_limit` Stage 2 aborts

- **Location:** [`src/session/session.c:859-862`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/session/session.c#L859-L862) (`rtmem_set_session_callbacks` `#if defined(SERVER_MODE)` only), [`src/base/runtime_memory.c:1759`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/runtime_memory.c#L1759) (fallback `sess[i].tran_index != 0`), [`src/transaction/log_tran_table.c:3396`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/transaction/log_tran_table.c#L3396) (unguarded `rtmem_heap_is_aborted_fast`), [`src/base/memory_alloc.c:80,476`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/memory_alloc.c#L80) (`SA_MODE` global `private_heap_id` vs `query_manager.c:1847` `thread_p->private_heap_id`).
- **Preconditions & Actors:** Any `SA_MODE` utility (`loaddb -S`, `checkdb`, `compactdb`, `upgradedb`, `csql --sysadm -S`) running under a configured `runtime_memory_limit` whose `query_ctx` / `workmem` allocations exceed the limit.
- **Violated Invariant:** Stated specification: admin utilities and `loaddb` are exempt from `runtime_memory_limit` reclamation/aborts.
- **Source Argument & Attribution:** In `SA_MODE`, `boot_restart_server ()` calls `workmem_initialize ()` (`src/transaction/boot_sr.c:2545`), arming `g_rtmem_limit_bytes`, while `session_states_init ()` wraps `rtmem_set_session_callbacks ()` in `#if defined (SERVER_MODE)`. With `g_rtmem_eligible_cb == NULL`, `rtmem_stage2_enforce ()` falls back to `sess[i].tran_index != 0`, classifying `SA_MODE` utilities (`tran_index == 1`) as eligible and aborting them via `logtb_is_interrupted_tdes` (`log_tran_table.c:3396`, unguarded by `SERVER_MODE`). Additionally, in `SA_MODE`, `db_private_alloc ()` uses global `private_heap_id` (`memory_alloc.c:80,476`) while `query_manager.c:1847,2361` binds `thread_p->private_heap_id`, creating asymmetric accounting in `SA_MODE`.
- **Coordinator Replay Evidence (Level 4):** Linked a C++17 driver against built `debug_gcc` `libcubridsa.so` creating a `qctx` for `tran_index = 1` with `limit = 64 MiB` and allocating `70 MiB` (`140 x 512 KiB`) (exit `0`):
  ```text
  [SA_MODE] qctx used=84672512 limit=67108864 is_aborted=1 must_fail=0 refused_2MiB=0
  ```
- **User Impact:** Standalone maintenance utilities (`loaddb -S`, `upgradedb`, `compactdb`, `checkdb`, `csql --sysadm -S`) can be unexpectedly aborted with `-3` under `runtime_memory_limit`, violating the documented exemption contract.
- **Suggested Fix:** Register an `SA_MODE` eligibility callback checking `db_get_client_type ()` (exempting `BOOT_ADMIN_CLIENT_TYPE` and `BOOT_IS_LOADDB_CLIENT_TYPE`) or disable hard-limit enforcement for exempt `SA_MODE` client types, and reconcile `SA_MODE` `private_heap_id` binding in `query_manager.c`.

---

## Safety Facts and Effects Outside the Diff

| Material Effect Outside Diff | Safety Fact | Reviewers | Evidence Level & Disposition |
| --- | --- | --- | --- |
| `rtmem_query_ctx_t` replaces `malloc`/`hl_lea` for parallel workers & cross-request queries (`SC-1`) | `SF-1a`: Every chunk is freed by its owner or drained before `munmap`/`qctx_destroy`; `SF-1b`: No UAF during Stage 2 kill or elastic worker recycle. | `systems` (Neon), `concurrency` (Hydrogen) | **Cleared (Level 3)** for UAF/double-free/freelist safety (`active_users`, `destroyed` single-winner, `RTMEM_FLAG_REMOTE`, `qctx->gen` anti-ABA, Dekker `SEQ_CST` parking). **Violated** for in-query memory retention (`F-4`, Level 4) and formal TSan race (`U-4`, Level 3). |
| Refused `>1 MiB` / workmem allocations must not yield silent `NULL` or partial commits (`SC-2a`) | `SF-2a`: Once any refusal occurs (leader or worker), `qexec_must_fail ()` forces `-3` before returning rows or committing DML/`SELECT INCR`. | `recovery` (Neon), `ha-query` (Hydrogen) | **Cleared (Level 3)** for local `INSERT`/`UPDATE`/`DELETE`/`MERGE`, `SELECT INCR` (`qexec_execute_selupd_list`), and parallel workers. **Unproven / gaps** on remote DBLink DML (`U-1`) and early `return NO_ERROR` exits (`U-2`). |
| `>90%` throttling sleeps & Stage 2 enforcement must not deadlock latches or kill HA/system/utility transactions (`SC-2b`) | `SF-2b`: Sleep sites hold no page latches/CS; system/daemon/vacuum/HA/utility/`loaddb` are exempt. | `recovery` (Neon), `ha-query` (Hydrogen), `storage-perf` (Hydrogen) | **Cleared (Level 3)** for latch safety (`pgbuf_has_only_own_new_pages` at all 6 `WORKMEM_PAY_GROWTH_DEBT` sites) and `SERVER_MODE` system/vacuum/HA-applier/copier/admin/`loaddb` exemptions. **Refuted (Level 4)** for HA SO brokers (`F-1`), `SA_MODE` utilities (`F-5`), and premature boot activation (`F-2`). |
| Plan cache shared 8 KiB pool + `#9278` `malloc_trim` revert | Cached XASL clones, streams, compiled expressions, `pl_signature`, and `SHOW COLUMNS`/`SHOW INDEX` constants remain valid across eviction/errors; zero dangling `#9278` references. | `ha-query`, `recovery` | **Cleared (Level 3)** (`xcache_cleanup`, `xcache_free_deleted_stream`, `qexec_take_constants`, `pl_signature::is_disposable`). |
| Collection/MIDXKEY domain deduplication & COLLATE copy | Query results, plans, and on-disk formats are unchanged; concurrent readers never observe mutated shared domains. | `systems`, `ha-query` | **Cleared (Level 3)** (`set_object.c` first-seen dedup, `tp_domain_hash_elements` commutative vs ordered hash, `tp_value_cast_internal` copy-before-mutate). |
| HA replication, WAL, and wire compatibility | On-disk format, WAL records, replication stream, and client/server wire protocol are unchanged; `SysParam.java` ordinals preserved. | `ha-query` | **Cleared (Level 3)** across all 93 changed files (`static_assert`s up to 403 intact; `DB_CLIENT_TYPE_LOG_APPLIER`/`COPIER` exempt). |

---

## Unverified Risks and Dropped Candidates

### Unverified Risks (Source-Verified, Awaiting Execution Replay)

1. **`U-1` [`P1`, Level 3] — Remote DBLink DML commits without `qexec_must_fail ()`:** [`src/query/query_executor.c:23769,23912`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/query/query_executor.c#L23769) (`qexec_execute_remote_dml_sink`) calls `dblink_dml_stmt_done ()` (committing remote rows under `DBLINK_AUTO_COMMIT` or releasing the remote statement savepoint) without checking `qexec_must_fail (thread_p)`. A swallowed `>1 MiB` refusal during remote `INSERT`/`REPLACE`/`UPDATE`/`DELETE`/`MERGE` can commit `NULL`-substituted remote rows before `query_executor.c:29275` fails the statement with `-3`. *Cheapest decisive check:* 2-node DBLink `INSERT INTO remote_tbl SELECT ...` with a `1.5 MiB` value under `runtime_memory_limit=64M`.
2. **`U-2` [`P2`, Level 3 + partial Level 5] — Early `return NO_ERROR` paths bypass `qexec_must_fail (thread_p)`:** [`src/query/query_executor.c:27926`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/query/query_executor.c#L27926) (`LIMIT 0` / `empty_result == true` on `XASL_TOP_MOST_XASL`), [`src/query/query_executor.c:28144`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/query/query_executor.c#L28144) (`push_list_id`), and [`src/query/query_manager.c:1953-1976`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/query/query_manager.c#L1953-L1976) (`qfile_duplicate_list` refusal returning `list_id_p` via `goto end`) return without checking `qexec_must_fail ()`. Live `cub_server` replay narrowed direct `LIMIT` triggerability by verifying `src/parser/csql_grammar.y:15018-15113` restricts `limit_expr` to arithmetic/params, while confirming `SELECT id FROM t_lim LIMIT ? + ?, 0` returns `0 row selected` via `query_executor.c:27925` under pressure where `LIMIT ? + ?` aborts with `-3`. Adding `qexec_must_fail (thread_p)` at all three exits closes the gap defensively.
3. **`U-3` [`P2`, Level 3] — `qmgr_create_result_file` calls `file_temp_retire ()` on a `preserved = true` temp file and reads `query_p` unlocked:** [`src/query/query_manager.c:3752,3768-3788`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/query/query_manager.c#L3752-L3788) calls `file_temp_preserve ()` at line `3770` (removing the `vfid` from the transaction list, `src/storage/file_manager.c:9515`), then if `query_p == NULL` at `3776` calls `file_temp_retire ()` instead of `file_temp_retire_preserved ()`, hitting `assert (entry != NULL)` at `src/storage/file_manager.c:4532`. Lines `3752` and `3768` also read `query_p` outside `tran_entry_p->mutex`.
4. **`U-4` [`P2`, Level 3] — Formal C++17 / TSan data race in `rtmem_cancel_all_aborts_locked`:** [`src/base/runtime_memory.c:1506-1522`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/base/runtime_memory.c#L1506-L1522) iterates parked `spare_acc` entries (`ref_and_bound == 0`) and writes non-atomic `acc->abort_since_sec = 0U` concurrently with lock-free parking/unparking at lines `983` and `3245`. *Fix:* skip `(rb & RTMEM_ACC_REF_MASK) == 0ULL` or use atomic access.
5. **`U-5` [`P2`, Level 3, routed `clang-tidy bugprone-empty-catch`] — Empty catch in `memoize::storage::new_storage` leaves stale `ER_OUT_OF_VIRTUAL_MEMORY`:** [`src/query/memoize.cpp:526-529,1116-1118`](https://github.com/CUBRID/cubrid/blob/d47f115a0532ed78a75f7c3da1775c569343b7fb/src/query/memoize.cpp#L526-L529) catches `std::bad_alloc` silently after `rtmem_alloc` called `er_set (..., ER_OUT_OF_VIRTUAL_MEMORY, ...)` and returns `NO_ERROR` from `new_memoize_storage`, leaving `er_errid ()` pending on non-limit OOM. *Fix:* call `er_clear ()` in the catch handler when `!rtmem_heap_must_fail (thread_p->private_heap_id)`.
6. **`U-6` [`P3`, 9 hardening/minor items, Level 2/3]:**
   - `g_pool.n_segs`/`g_pool.n_free` (`src/base/runtime_memory.c:4720-4831`): plain writes under `g_pool.mutex` read via `__atomic_load_n` in `rtmem_get_pool_bytes ()` (TSan race).
   - `sample_reservoir<std::string_view>::store` (`src/optimizer/histogram/histogram_sampler_sr.cpp:593`): confirmed `clang-tidy bugprone-derived-method-shadowing-base-method` (latent; safe for current callers).
   - Cache replay paths (`src/query/memoize.cpp:829`, `src/query/subquery_cache.c:91,95`): lack NULL-check hardening on non-limit OOM.
   - `XASL_CACHE_ENTRY::last_clone_size` (`src/query/xasl_cache.c:1532,1569,2555`): non-atomic concurrent read/write.
   - `rtmem_session_account_cancel_kill` / `rtmem_session_account_is_chosen` (`src/base/runtime_memory.c:798,2132`): non-atomic `acc->active` read and unchecked `acc->active - 1U` indexing.
   - `db_create_ostk_heap` (`src/base/memory_alloc.c:339-340`): `SA_MODE` omits `rtmem_is_qctx_heap_id || rtmem_is_arena_heap_id` guard present in `SERVER_MODE`.
   - `rtmem_worker_guard` (`src/base/runtime_memory.h:264-298`): saves raw `m_prev_account` without `rtmem_account_ref`.
   - `rtmem_qctx_drop_warm_inline_shard` (`src/base/runtime_memory.c:3857-3883`): per-stripe stat asymmetry (global sum exact).
   - `logtb_is_interrupted_tdes` (`src/transaction/log_tran_table.c:3396`) & `workmem_pay_growth_debt` (`src/base/work_memory.c:640`): missing `tdes->tran_index` match check / `own_heap_id` fallback / PL interrupt propagation; debug-only `assert (!is_any_entered ())` instead of runtime guard.

### Documented-Standard Notes (Non-Defect)

- `memory_wrapper.hpp` include order: **0 violations** across all changed `.c`/`.cpp` files listed in `cubrid/CMakeLists.txt`.
- License headers on the 4 newly added files (`src/base/runtime_memory.{c,h}`, `src/base/work_memory.{c,h}`) include `Copyright 2008 Search Solution Corporation` above `Copyright 2016 CUBRID Corporation` (passes CI `apache_src.txt`, though `src/AGENTS.md` / `docs/pull-requests.md` recommends `Copyright 2016 CUBRID Corporation` alone for new files).

### Pre-Existing Defects (Not Introduced by PR #9330)

- `src/session/session.c:3706`: `session_state_decrease_ref_count` writes `state_p->active_time = time (NULL)` after decrementing `ref_count` without `state_p->mutex` (exposed more closely by 1s daemon sweeps + `force_destroy`).
- `src/object/object_domain.c:6373-6398`: pre-existing leak of `p_tmp_desired_domain` and missing OOM NULL checks in `tp_value_cast_internal` (PR #9330 fixes the shared-domain mutation race without changing the pre-existing leak).

### Cleared Static-Check Leads & Deduplication

- `src/base/runtime_memory.c:547` (`cppcheck zerodiv`): **Disproven (false positive)** — `size > RTMEM_DIRECT_THRESHOLD` early-returns at line `3549` before `rtmem_extent_bytes_for`, so the divisor is always `>= 32`.
- `src/base/cgroup.cpp:567` (`clang-tidy bugprone-optional-value-conversion`): **Cleared (benign style)**.
- PMD CPD duplicates (`runtime_memory.c:1560-1582`/`1617-1638`, `4343-4363`/`4371-4391`; `query_manager.c:2090-2110`/`2426-2446`): **Cleared (maintainability only)**.
- Cross-reviewer duplicates consolidated: `SYS-02`+`REC-5` → `F-2`; `SP-1`+`SYS-04` → `F-4`; `HQ-1`+`REC-2` → `U-2`; `SYS-03`+`CONC-01` → `U-4`; `SYS-06`+`CONC-02` → `U-6`.

---

## Budget & Execution Summary

- **Budget mode:** `bounded-default` (no hard cap enforced; per-agent token/quota telemetry unavailable/`unverifiable` in CLI harness; disclosed per budget policy).
- **Agent roster:** 1 coordinator (`Gemini Neon (High)`) + 5 specialist reviewers (`systems` and `recovery` on `Gemini Neon (High)`; `concurrency`, `storage-perf`, and `ha-query` on `Gemini Hydrogen (High)`), 0 retries, 0 nested subagents.
- **Full path-by-path coverage and verification commands:** see [pr-9330-review-neon-coverage.md](pr-9330-review-neon-coverage.md) and [pr-9330-review-neon-handoff.md](pr-9330-review-neon-handoff.md).
