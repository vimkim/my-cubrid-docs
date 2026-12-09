# Review report — CUBRID/cubrid#8981, concurrency / HA / storage seat

<!-- Seat B: model sonnet, effort xhigh. Claude Code in-process subagent; text saved verbatim by the coordinator. -->

## Identity check

- `git rev-parse HEAD` is `062d9689d33e087306d83a1caf3af9b94d14ee71`, matching the pinned head.
- `git status --short` is empty.
- The diff against `cc83b86d2a` is exactly the 2 added lines at `src/transaction/locator_sr.c:15443-15444`.
- `gh-pr-info` reports PR #8981, OPEN, base `develop`, head `CBRD-28433-init-scan-watcher`, head OID equal to the pinned head.

## Verdict

The change is correct and safe. I found no defect introduced or exposed by the PR.

- **No behaviour change on any path that previously worked.**
  - On the success path the state after `heap_scancache_start` is identical.
  - Where the old stack garbage happened to be NULL, the exit paths behave as before.
  - The only changed behaviour is that non-NULL garbage can no longer reach `pgbuf_ordered_unfix`.
- **Long-standing latent defect.** The unguarded `exit:` check of `scan_cache.page_watcher` dates from commit `0b4182f42ef` (2015). It is not a recent regression.

## Shared challenge question

**Can any path reach `exit:` with `scan_cache.page_watcher` holding a non-NULL `pgptr` this function does not own, or an uninitialized or stale watcher, on head? Does the added init change any successful-path behaviour?**

**Answer: no on all counts.**

### Ownership

- The only code that stores a non-NULL `pgptr` into `scan_cache.page_watcher` in this function is its own `pgbuf_ordered_fix` at `locator_sr.c:15513`.
- Everything else that touches the cache leaves the watcher alone.
  - `heap_scancache_start` is called with `cache_last_fix_page = false` (`:15489`).
  - `heap_vacuum_all_objects` (`heap_file.c:32340`) uses its own local watchers `pg_watcher` and `old_pg_watcher`.
  - `heap_get_visible_version` (`heap_file.c:33517`) never touches `scan_cache->page_watcher`. A grep of `scan_cache->page_watcher` finds uses only in `heap_next*`/`heap_prev*`/`collect_visible`/`switch_class`, none on this path.
  - `locator_insert_force` receives `&parent_scan_cache`, a different struct.
- So at `exit:` a non-NULL `scan_cache.page_watcher.pgptr` is always a page this function fixed itself, and the unfix at `:15654-15657` is legitimate.

### Exit-path table (head lines)

| Exit site | State of `scan_cache.page_watcher` at `exit:` |
|---|---|
| `heap_get_class_hfid` on parent (`:15446`) | clean, from the PR init |
| `heap_scancache_start_modify` on parent (`:15453`) | clean, from the PR init |
| `partition_load_pruning_context` (`:15462`) | clean, from the PR init |
| NULL OID (`:15476`) or `heap_get_class_hfid` on partition (`:15481`) | i=0: PR init. i≥1: clean, because the previous iteration ended it |
| `heap_scancache_start` early `return ret` (`heap_file.c:7118-7122`) | untouched, so the same as the row above |
| `heap_scancache_start` `exit_on_error` (`heap_file.c:7114`, `:7147`, `:7152`; re-init at `:7197`) | re-initialized to `RANK_UNDEFINED`/NULL group, identical to the PR init values |
| `heap_vacuum_all_objects` fails (`:15497`) | clean, because `heap_scancache_start` re-initialized it (`heap_file.c:7161`) |
| any exit inside the loop (`:15510` onward) | possibly holds a page, which this function fixed itself |
| `no_oids == 0` in SA mode | clean, from the PR init |

### Why the watcher is clean after each partition iteration

- `is_scan_end` is set only after `pgbuf_replace_watcher` (`:15534`, `:15564`) has moved the page to `old_page_watcher`.
- `pgbuf_replace_watcher` calls `pgbuf_remove_watcher`, which nulls `pgptr`, `next` and `prev` (`page_buffer.c:14708-14710`).
- `old_page_watcher` is unfixed at `:15633-15636`.
- `heap_scancache_end` then asserts `PGBUF_IS_CLEAN_WATCHER` (`heap_file.c:7566`).
- On an `exit:` taken from inside the loop, the watcher is unfixed at `:15654` before the `heap_scancache_end` at `:15664`.
- On `pgbuf_ordered_fix` failure the requested page is unfixed and the watcher cleared (`page_buffer.c:13954`). The refix-failure case leaves `pgptr` NULL, which the `exit:` NULL checks tolerate (the unfix stage clears watchers via `PGBUF_CLEAR_WATCHER`, `page_buffer.c:13637`).

### Why the added init cannot change the successful path (fact 1, plus a stronger form)

1. `PGBUF_INIT_WATCHER` (`page_buffer.h:133-161`) writes fields of the watcher struct only.
   - It registers the watcher in no holder list. That happens only in `pgbuf_add_watch_instance_internal` and `pgbuf_remove_watcher`.
   - So it cannot affect ordered-fix grouping or ranking.
2. `heap_scancache_start_internal` overwrites every field at `heap_file.c:7161` with `PGBUF_INIT_WATCHER (..., PGBUF_ORDERED_HEAP_NORMAL, hfid)`.
   - That covers `pgptr`, `next`, `prev`, `latch_mode`, `page_was_unfixed`, `initial_rank`, `curr_rank`, `group_id`, and in debug `magic`, `watched_at` and `init_at`.
   - The macro writes the same field set in both places, so nothing the PR init sets survives.
3. The first read of `group_id` or `initial_rank` is in `pgbuf_ordered_fix` (`page_buffer.c:13231`), reached at `:15513`. That is after the re-init.
4. Between the PR init (`:15444`) and the first `heap_scancache_start` (`:15489`) nothing touches `scan_cache`.
   - The parent scan cache and the pruning context are separate structs.
   - `heap_vacuum_all_objects` runs after the start.
5. The pre-start state now equals the state the existing `exit_on_error` path leaves (`heap_file.c:7197`), which this function's `exit:` already handles.
6. `HEAP_SCANCACHE` has no constructor (`heap_file.h:154-195`, which carries a todo for one), so the stack struct really was uninitialized before the PR.

Fact (2) of the task (after each partition the watcher is clean) is confirmed as above.

## (a) Defects introduced or exposed by this PR

None found.

## (b) Pre-existing defects in the same function (not caused by the PR; do not block it)

**B1 — P3, silent success on a NULL OID**
- **Failure statement:** `OID_ISNULL (&oid_list[i])` does `goto exit` with `error == NO_ERROR` (`locator_sr.c:15476-15479`). The function returns success with partitions i..n-1 not redistributed.
- **Violated invariant:** every promoted partition's rows are moved before the caller drops the promoted classes.
- **Why it matters:** the callers drop the promoted classes after success (`execute_schema.c:7518-7530` for REMOVE, `:7775-7787` for COALESCE). A NULL OID in the list would then mean data loss.
- **Reachability:** callers fill `oid_list` from `sm_find_class (...)->oid_info.oid` and return on a NULL MOP (`execute_schema.c:6246-6256`), so it is not reachable from the in-tree callers. The server handler validates only the count and size, not the individual OIDs (`network_interface_sr.cpp:11880-11903`).
- **Relation to the PR:** the PR brief acknowledges the path and leaves it unchanged. Not exposed by the PR.
- **Fix direction (separate follow-up):** set `error = ER_INVALID_PARTITION_REQUEST` (with `er_set`) before the `goto`.
- **Evidence level:** 3.

**B2 — P3, SA mode skips argument validation that CS mode has**
- **Failure statement:** with `no_oids == 0` (or a NULL `oid_list`), SA mode runs no loop and returns `NO_ERROR` having done nothing.
- **Where it differs:** the CS client rejects `no_oids < 1` (`network_interface_cl.c:11437-11440`) and the CS server rejects `nr_oids < 1` (`network_interface_sr.cpp:11880-11885`). The `!CS_MODE` branch (`network_interface_cl.c:11481-11489`) has no check.
- **Reachability:** no in-tree caller passes 0.
  - REMOVE: the names array is filled only for subclasses that are partitions.
  - REORGANIZE: `insert` is true only when `names != NULL`, which implies `names_count ≥ 1` (`execute_schema.c:7799-7851`, `:7944-7948`).
  - ADD HASH PARTITION and APPLY have `should_insert = false`.
- **Relation to the PR:** before the PR, a 0-oid SA call was the one path that could crash with a garbage watcher while returning success. The PR makes it a harmless no-op.
- **Fix direction:** an up-front `if (no_oids < 1) return ER_INVALID_PARTITION_REQUEST;` in `redistribute_partition_data`.
- **Evidence level:** 3.

**B3 — P3 diagnostic only, `ER_FAILED` without `er_set`**
- `heap_get_visible_version != S_SUCCESS` and `spage_next_record == S_ERROR` set `error = ER_FAILED` with no `er_set` (`locator_sr.c:15548-15553`, `:15594-15597`). The client can get an error with no message (the brief's `ERROR: (null)` is the injected analogue).
- Evidence level: 2.

## (c) Cleared risks, with evidence

**C1. Ordered-fix rank and group semantics.**
- Unchanged. The init registers nothing in any holder list (see "Why the added init cannot change the successful path", points 1-5).
- Pre-existing and independent of the PR: while this function holds the write latch on a source page, the inserts into the parent heap can make `pgbuf_ordered_fix` temporarily unfix and refix held watchers. Those watchers are re-registered with `page_was_unfixed` set, and every use in this function goes through `.pgptr`, which is refreshed. The class is held under the ALTER's schema lock.

**C2. `lock_global_oldest_visible_mvccid` pairing.**
- It is a transaction-scoped, idempotent refcount, not a function-scoped lock.
  - `log_tdes::lock_global_oldest_visible_mvccid` is guarded by `block_global_oldest_active_until_commit` (`log_tran_table.c:6843-6850`).
  - It increments an atomic counter `m_ov_lock_count` (`mvcc_table.cpp:679-683`), so it is not thread-affine and a different worker thread can release it.
  - It is released on both commit and abort in `log_complete` (`log_manager.c:6016`, unlock at `:6082`) and in `log_complete_for_2pc` (unlock at `:6369`).
- The early exits at `:15446`, `:15453` and `:15462` happen before the lock at `:15471`, so nothing is taken.
- Exits after `:15471` leave it held until the transaction ends. That is the same design as the sibling at `locator_sr.c:14990`, and it is pre-existing, not a pairing bug.
- The PR does not change which exits happen before or after the lock.

**C3. Thread-local `no_supplemental_log`.**
- It is set at `:15616` and cleared at `:15625`, unconditionally, immediately around `locator_insert_force`. The only branch in between is the `if (error != NO_ERROR)` at `:15627`, which comes after the clear.
- There is no `goto exit` while the flag is true, so it is restored on every exit.
- The PR does not touch these lines.

**C4. `heap_oos_begin_insert_publication` on error.**
- At `exit:` (`:15646-15649`) it only clears `thread_p->oos_oids` and `tdes->oos_insert_lsa_queue` (`heap_oos.cpp:891-905`). It does no I/O, takes no latch, and needs no pairing.
- The same `(void) heap_oos_begin_insert_publication (thread_p)` convention is used at `locator_sr.c:8876`, `:9820` and `:10239`.
- On the early exits the PR targets, the containers are empty, so the call is a no-op.
- `heap_pending_record prepared` is a C++ local inside the loop body, so its destructor runs on `goto exit`.

**C5. HA, replication and supplemental log: no change.**
- The PR adds two stack stores. It issues no log append, catalog, network or lock call.
- Supplemental-log decisions are made only in `heap_file.c:3398` and `serial.c:1224`, `:1576`, and are keyed on the thread flag (C3) and a system parameter. Neither is touched.
- The functional difference is limited to exit paths that previously dereferenced garbage. Any behaviour that changes there is a crash or UB being removed.

**C6. SA_MODE vs SERVER_MODE reachability.**
- CS mode: the client (`network_interface_cl.c:11437`) and server (`network_interface_sr.cpp:11880`) both reject `no_oids < 1`, so the 0-oid path cannot reach `redistribute_partition_data`.
- SA mode: the call goes straight to `xlocator_redistribute_partition_data` (`network_interface_cl.c:11481-11489`, `locator_sr.c:15685`). `no_oids == 0` is reachable only through the in-tree-unreachable cases in B2.
- That is the only path where the old defect could crash with `error == NO_ERROR`. It is neutralised by the PR.
- The in-tree callers of `redistribute_partition_data` are only `xlocator_redistribute_partition_data`, reached from `execute_schema.c:6258` in `do_redistribute_partitions_data`.
- The REMOVE, COALESCE and REORGANIZE post-steps all run under the `UNIQUE_PARTITION_SAVEPOINT_ALTER` savepoint (`execute_schema.c:1343-1350`).

**C7. Latch ownership and release.**
- Every page this function fixes goes through `scan_cache.page_watcher` or `old_page_watcher`. Both are unfixed at `exit:` (`:15650-15657`) before the scan caches end.
- The parent cache (`cache_last_fix_page` per `heap_scancache_start_modify`) is released by `heap_scancache_end` at `:15660`.
- The PR removes the only way `exit:` could unfix a page this function does not own.

**C8. Release-build behaviour with garbage.**
- `pgbuf_ordered_unfix` would call `pgbuf_get_holder` with a stale pointer and then dereference `holder->last_watcher` (`page_buffer.c:14473-14475`). `assert_release` does not stop execution.
- That is a crash or a wrong unfix, matching the author's description.

## (d) Unverified risks and the cheapest decisive checks

**D1. Author's gdb reproduction not re-run by me.**
- My evidence is source-based only (level 2-3). The author reports a level-5 repro in the brief.
- Cheapest decisive check: on a debug build with the PR, run the brief's gdb script with `memset (&scan_cache, 0xA5, sizeof scan_cache)` injected before the PR init, expecting `pgptr=(nil)` at `exit:` and no abort.
- I did not do this because the task forbids building or running.

**D2. CI result `test_shell` failure and the TC Merge Gate failure.**
- `gh pr checks 8981 --repo CUBRID/cubrid`: `gha-ci: test_shell` fails (shell suite failed); `Check TC PRs` fails. Both are as described in the brief. The TC gate is the expected bot gate, with the TC PRs open and draft.
- The brief attributes the `test_shell` failure to `bug_bts_14565`, outside this change. I did not independently verify the attribution.
- Cheapest decisive check: compare that testcase on the base commit via `cubrid-tcc`/`cubrid-tcr`, or confirm the testcase never runs a partition ALTER.

## Commands run

All commands were read-only:
- `git rev-parse HEAD`, `git status --short`, `git diff cc83b86d2a 062d9689d3`, `gh-pr-info`.
- `sed -n` and `grep -n` over `locator_sr.c` (`:15400-15690`, `:14960-15060`), `heap_file.c` (`:7085-7260`, `:7515-7640`, `:32320-32480`, `:9040-9135`), `page_buffer.c`, `page_buffer.h`, `mvcc_table.cpp`, `log_tran_table.c`, `log_manager.c`, `network_interface_{sr.cpp,cl.c}`, `execute_schema.c` (`:6130-6330`, `:7260-7530`, `:7640-7975`) and `partition.c` (`:3150-3330`).
- `git log -S"scan_cache.page_watcher.pgptr != NULL" -- src/transaction/locator_sr.c` (found `0b4182f42ef`) and `git blame -L 15642,15660`.
- `gh pr checks 8981 --repo CUBRID/cubrid`.

## Coverage and budget

- **Coverage: complete** for the assigned invariants:
  - exit-path enumeration, ordered-fix semantics, MVCC lock pairing, supplemental-log flag, OOS publication reset, HA/replication, SA vs CS reachability, and every in-tree caller.
  - Nothing is blocked. Evidence is at level 2-3 (pinned source locations plus complete path arguments). No executed probe, per the read-only constraint.
- **Budget:** well under the ~20 minute target. Stopped once every assigned invariant had sufficient evidence.

Subagent usage reported by harness: 154,922 tokens, 49 tool uses, 337 s.
