# Review report: Storage + Recovery + HA impact, PR #8958 (CBRD-28036)

**Pinned identity.** `git rev-parse HEAD` returned `9e26fa7f27950b569a692274cec58ea34ac42a7f`. The merge base is `64f49d205457b91858c125c99513f1e372ef15ef`. `gh-pr-info` reports PR #8958, base `develop`, head `CBRD-28036`, state OPEN. Source was inspected read-only. Nothing was built, edited, posted or pushed. I did not execute any probe, so the highest evidence level reached is 3.

**Coverage:** complete for the assigned source tracing. Execution evidence (levels 4 and 5) is not collected; see unresolved questions.

## Inspected paths

- `src/storage/oos_file.cpp`:
  - the new wait, 1799-1900
  - `oos_alloc_page_with_reclaim` 2165-2190
  - `oos_insert`, `oos_insert_single_page_batch`, `oos_insert_many`, `oos_insert_across_pages`, `oos_insert_within_page` 2248-2705
  - `oos_file_alloc_new` and `oos_find_best_page` 3206-3370
  - `oos_log_insert_physical` and `oos_rv_undo_insert`
- Heap layer: `src/storage/heap_oos.cpp` (`heap_oos_finalize_record`, `heap_oos_insert_serialized_values`) and `src/storage/heap_file.c` (`heap_attrinfo_insert_to_oos`, `heap_attrinfo_transform_to_disk_internal`).
- Locator: `src/transaction/locator_sr.c`:
  - `locator_finalize_oos_record` 6769
  - `locator_insert_force` 6947
  - `locator_update_force` 7971
  - `locator_oos_insert_force` 7196
  - `xlocator_repl_force` 9395-9680
  - `xlocator_force` 9815-9880
  - `locator_multi_insert_force` 16960-17010
  - partition redistribution 15525-15590
- HA and loaddb: `src/transaction/log_applier.c` (apply and restart classification), `src/transaction/replication.c` (repl record production), `src/loaddb/load_server_loader.cpp` (`flush_records`), `src/loaddb/load_session.cpp` (interrupt).
- Interrupt machinery: `src/transaction/log_tran_table.c` (`logtb_is_interrupted_tdes`, `logtb_set_check_interrupt`, `logtb_get_check_interrupt`), `src/storage/page_buffer.c` (`pgbuf_fix` interrupt idiom).
- Other interrupt senders and clearers: `src/connection/server_support.c`, `src/transaction/lock_manager.c`, `src/query/vacuum.c`.

## Callers of `oos_alloc_page_with_reclaim`

The only production caller is `oos_find_best_page` (`oos_file.cpp:3251, 3258, 3265, 3332, 3338, 3362`). `oos_find_best_page` itself is called only from `oos_insert_single_page_batch` (2314) and `oos_insert_within_page` (2686). The remaining caller is a test bridge. No redo, undo, restart-recovery, vacuum or sysop code calls it. The `oos_rv_*` handlers use `spage_insert_for_recovery`. `oos_rv_reclaim_on_postpone` (4335-4396) runs with `check_interrupt=false` and only calls `oos_delete`.

## Caller chains

All error paths below propagate ER_INTERRUPTED. Evidence level is 3 for each chain.

| Chain | Where it goes | Propagation and rollback |
|---|---|---|
| A. Server-side INSERT/UPDATE (pending record) | `locator_insert_force` 6947 or `locator_update_force` 7971, then `locator_finalize_oos_record` 6769, `heap_oos_finalize_record` (`heap_oos.cpp:190`), `heap_oos_insert_serialized_values` (937), `oos_insert_many` | `S_ERROR`, then `error = er_errid ()`; the error is not overwritten (`heap_oos.cpp:288-291`). `locator_insert_force` does `goto error2` and `locator_update_force` does `goto error`, both with no assert on the code. `heap_oos_finalize_record` also clears the publication state and sets `pending->finish (false)` (`heap_oos.cpp:317-322`). The heap row is not written yet, because finalize runs before `heap_insert_logical` / `heap_update_logical`. UPDATE dropped-ref deletion is postponed until the heap update succeeds, so no old state is touched. |
| B. Legacy and non-pending path | `heap_attrinfo_insert_to_oos` (`heap_file.c:15357`), reached from `heap_attrinfo_transform_to_disk_internal` (16152) when `pending == nullptr && !keep_form`, e.g. `locator_allocate_copy_area_by_attr_info` 9944 for MVCC reevaluation | S_ERROR, then NULL copy area, then `V_ERROR`. This is the existing error convention. |
| C. Bulk insert and loaddb | `locator_multi_insert_force` (16995-17004) finalizes all rows before heap writes. `load_server_loader.cpp` `flush_records` (about 1040-1090) wraps each row or batch in `log_sysop_start` | The error is returned as is. loaddb does `log_sysop_abort`, which undoes all chunks logged inside the sysop. `locator_multi_insert_force` unlatches the scan-cache heap page before finalize (16985-16987), so the waiter holds no heap bulk page. `load_session.cpp:445` interrupts every loaddb tran, so a worker blocked here now exits promptly. |
| D. HA slave apply | `xlocator_repl_force`, then `LC_FLUSH_INSERT_OOS` calls `locator_oos_insert_force` (9460), then `oos_insert` | The error is returned through the `er_errid() == NO_ERROR` guard (7236-7243). For an OOS item, `oos_oids.clear (); goto exit_on_error` (9558-9563) holds. `exit_on_error` satisfies `assert_release (error_code == er_errid ())` and aborts the row and force-area topops. The code is not `ER_LC_PARTIALLY_FAILED_TO_FLUSH`, so there is no per-row skip: `log_applier.c:6001-6020` turns it into `ER_LC_FAILED_TO_FLUSH_REPL_ITEMS`, a `LA_IS_RESTART_ERROR` that restarts and reapplies from the last commit. The row-skip branch (`locator_repl_add_error_to_copyarea`) applies only to non-OOS items, which never reach `oos_insert`. Slave heap rows go through finalize with `pending == nullptr`, which only validates. |
| E. Partition redistribution | `locator_insert_force` at `locator_sr.c:15535-15560` can run while `old_page_watcher` is held | `exit:` unfixes the watchers. The wait itself is not new; it is now interruptible. |
| F. `xlocator_force` | The error is returned unless the user's explicit ignore list filters it (9815-9840). The applier path sets `need_to_abort_oneobj` and still returns the error. | |

**Question 1, answered.** ER_INTERRUPTED is always propagated, never absorbed, converted or asserted against.

- `oos_alloc_page_with_reclaim` returns `nullptr` at line 2180 without `er_clear`. The other error branch does call `er_clear` at 2189, but ER_INTERRUPTED never reaches it.
- `oos_find_best_page` returns the null page (3362-3370). `oos_insert_within_page` and the batch function use `ASSERT_ERROR_AND_SET`, which reads `er_errid () == ER_INTERRUPTED`.
- The consumed flag is reported: `logtb_is_interrupted (clear=true)` clears `tdes->interrupt`, then `er_set (ER_INTERRUPTED)` follows at 1895.
- For a query-timeout interrupt, `logtb_is_interrupted_tdes` returns true without consuming a flag, so later fixes keep failing. This is the same as `pgbuf_fix`.

## Question 2: partial multi-chunk chain

Chunks are written tail first. Each chunk is an undo-redo `RVOOS_INSERT` record (`oos_log_insert_physical` 3421). Its undo image is the file id, and `oos_rv_undo_insert` (4795) deletes the chunk. The partial chain is only tail chunks, and no head stub references it. Statement or transaction rollback therefore removes it chunk by chunk (level 3). The existing comment at `oos_insert_across_pages` 2573-2576 says the caller must abort or roll back.

Cleanup on the error return, checked in `oos_insert_across_pages`:

- `clear_oos_repl_state` resets `oos_suppress_insert_lsa_queueing`.
- No lsa-queue or `oos_oids` push has happened yet; those pushes follow the loop.
- The outer `scope_exit` in `oos_insert` (2263-2266) and `oos_insert_many` (2389-2392) runs `oos_cleanup_insert_publication_state_on_error`. It clears `oos_oids` and `tdes->oos_insert_lsa_queue`, including entries from earlier requests of the same batch. This is consistent with finalize's own reset and was already the behavior for earlier errors.

Latches and sysops:

- The growth claim happens before `oos_file_alloc_new` does `log_sysop_start` (3214). The interrupt return therefore leaves no OOS sysop to unwind.
- `oos_find_best_page` unfixes the header page before every `oos_alloc_page_with_reclaim` call (3258, 3265, 3332, 3338, 3362, via `pgbuf_unfix_and_init_after_check`). `auto_page_ptr` is local to each chunk insert. The function's "no OOS page latched" precondition therefore holds at the wait.
- Caller sysops (loaddb, the HA topop) are aborted by their own error paths.

**Is this a new failure point?** There is a new return value, but not a new position in the sequence.

- Immediately before the claim, every chunk allocation already does an interruptible `pgbuf_fix` of the OOS header page (3254), and an interruptible stats lookup.
- Immediately after the claim, the sweep fix (`oos_reclaim_fix_candidate`, 1511-1537) and `file_alloc` (via `pgbuf_fix`; it has no `check_interrupt=false` wrapper) are interruptible.
- A mid-chain ER_INTERRUPTED therefore already existed at the same logical position, with the same partial-chain log shape.
- When the sweep is skipped (`!has_work`, 1990-2000: a known file with an empty set), `file_alloc` remains an interruptible failure point.
- The PR's statement "previously the only ER_INTERRUPTED source on this path was the sweep" is incomplete, but the conclusion holds.

## Question 3: threads that must not fail

- **Vacuum workers** have `check_interrupt=false` (`vacuum.c:783`) and never insert OOS. The `logtb_is_interrupted_tdes` assert for vacuum threads is therefore not reachable. `oos_reclaim_empty_pages` does not take the growth lock.
- **Rollback, undo, restart recovery and commit postpone** cannot reach the wait. `oos_rv_*` does not allocate through the growth path. During undo, `tdes->state != TRAN_ACTIVE`, and in restart `LOG_ISRESTARTED()` is false, so `logtb_is_interrupted_tdes` returns false at `log_tran_table.c:3112`. The reclaim-on-postpone handler also disables interrupt checks. I greped every `logtb_set_check_interrupt (…, false)` site (heap bestspace, file manager, disk manager, DWB, `query_executor.c:19551`, btree). None wrap an OOS insert; they are bestspace, file-destroy and similar maintenance paths.
- **HA applylogdb on a slave** is the only "must-not-fail-ish" caller that is reachable (a normal ACTIVE tran with `check_interrupt==true`). It was already interruptible at `pgbuf_fix`, and the server-stop and killtran interrupts apply to it. Its handling is restart-and-reapply, as in chain D.
- **Parallel query workers** do not insert OOS. No `locator_insert_force`, `locator_attribute_info_force`, `oos_insert` or `heap_oos_finalize_record` appears under `src/query/parallel`.
- **Deadlock-victim interrupt** (`lock_manager.c:3005`) now also reaches a same-tran worker stuck in the OOS growth wait (within about 100 ms) instead of only when the holder releases. This is the intended benefit.
- **Heap-latch waits.** Callers can hold heap latches while waiting for the growth lock (for example the scan-cache page, or `old_page_watcher` in chain E). That is pre-existing. The PR makes the wait interruptible, so it reduces that risk rather than adding it.

## Question 4: HA

An interrupted INSERT on the master changes no log production an unchanged slave consumes differently (level 3).

- Replication items are created only after the heap write succeeds (`repl_log_insert` is called after `heap_insert_logical`).
- `RVREPL_OOS_INSERT` and `RVREPL_DUMMY_OOS_RECORD` items pop LSAs from `tdes->oos_insert_lsa_queue` (`replication.c:619-630`). The error path clears the queue, and `heap_oos_begin_insert_publication` clears it again. So no repl item points at the partial chain.
- On the master, only transaction-log records (`LOG_DUMMY_OOS_RECORD`, `RVOOS_INSERT` and their compensations) are produced. The slave applier reads `LOG_DUMMY_OOS_RECORD` only while following a committed repl item's LSA (`log_applier.c:5109`).
- No record format, record kind or field value changed, so there is no new NULL or default field reader to enumerate. The HA reader checklist item is not applicable. This partial-chain shape was already producible from the sweep and `file_alloc` interrupts.

## Shared question: growth state, interrupt flag, error context

**(a) Another grower blocked forever: no (level 3).**

- An interrupted waiter returns with `claimed=false` and never sets or clears `sweep_in_progress`.
- The holder always releases through `scope_exit` in `oos_alloc_page_with_reclaim` (2168-2175), including on interrupt return and exceptions. `oos_reclaim_release_sweep_locked` broadcasts.
- After the mutex dance in `oos_reclaim_is_interrupted_unlocked` (1804-1810), the loop `continue`s to the top, which re-reads the map entry and the predicate under the mutex. A release broadcast that lands in the unlock window is therefore not lost, and the 100 ms timed wait bounds any wake-up gap.
- Re-binding `state` each iteration also covers map erase (`oos_reclaim_forget_file`).

**(b) Two growers sweeping or allocating concurrently: no new path.**

- `err == ER_INTERRUPTED` implies `claimed == false`. The only `claimed = true; break` is reached with `err == NO_ERROR`. So the interrupted waiter releases nothing and allocates nothing: line 2180 returns before `oos_file_alloc_new`.
- Pre-existing ungated cases, unchanged: when `pthread_cond_timedwait` fails (`ER_CSS_PTHREAD_COND_TIMEDWAIT`, which does not happen for valid timespecs), or `operator[]` throws bad_alloc, `oos_alloc_page_with_reclaim` absorbs the error (2184-2191) and calls `file_alloc` without the gate. The old `pthread_cond_wait` code behaved the same.

**(c) Interrupt consumed but not reported: no.** The flag is consumed only inside `oos_reclaim_is_interrupted_unlocked`. A true result sets `err = ER_INTERRUPTED`, which exits the loop. After the unlock, `er_set` runs unconditionally, and the return and `nullptr` path never clears it. There is no bad_alloc window between consumption and reporting.

## Candidate findings

None is introduced by the diff. The two below are adjacent pre-existing issues, reported separately.

**C1 (proposed P3, pre-existing and adjacent, not introduced by the diff).** `oos_find_best_page` swallows an ER_INTERRUPTED raised by its first header-page fix.

- Location: `oos_file.cpp:3247-3258`. `file_get_sticky_first_page` failing, or `pgbuf_fix` of `hdr_page` returning NULL, falls through to `oos_alloc_page_with_reclaim`.
- Contrast: the re-fix after the sync scan (3324-3331) correctly checks `er_errid () == ER_INTERRUPTED` and returns `nullptr`.
- Mechanism: `pgbuf_fix` consumes the flag with `clear=true`, then the chunk allocation continues and can succeed with a stale ER_INTERRUPTED left in the error context. An interrupt arriving before the header fix is lost. The PR's new wait only catches an interrupt that arrives during the wait.
- Preconditions: a cancel (flag-based, not timeout-based) landing on that particular header-page fix.
- Impact: a missed cancel or shutdown on OOS inserts, plus a stale error code on a returned success. Narrow.
- Fix direction: return `nullptr` when the error is ER_INTERRUPTED at 3247-3251 and 3256-3258, as at 3328.
- Evidence level: 2 (source only). Disproof attempt: no code between the fix and the allocation clears or re-checks the error. Unproven by execution.
- Replay: not done.

**C2 (proposed P3, pre-existing, debug builds).** `oos_file_alloc_new` (3214-3224) hits `assert (false)` on any `file_alloc` failure, including ER_INTERRUPTED from its internal `pgbuf_fix`. An interrupt landing in `file_alloc` aborts a debug server. Release builds return `nullptr` with the error set. This is unaffected by the PR, because the new return happens before `oos_file_alloc_new`. Evidence level 2.

## Cleared risks and rejected hypotheses

- **Waiter holds OOS latches or a sysop at the wait:** cleared by chunk-local `auto_page_ptr` and the header unfix before each alloc (level 3).
- **ER_INTERRUPTED asserted against or converted in the caller chains:** cleared. The only related assert, in `locator_update_force`, tolerates it and concerns `heap_update_logical`.
- **Interrupt returned to a thread whose tran is not active:** `logtb_is_interrupted_tdes` returns false for any non-ACTIVE state, so such a thread keeps waiting as before.
- **Vacuum assert in `logtb_is_interrupted_tdes`:** vacuum has `check_interrupt=false` and never inserts OOS.
- **Lost wakeup or timeout skew:** the `until` deadline is recomputed from `gettimeofday` each cycle. The cond is a default-clock condvar, consistent with realtime timestamps. A backwards clock step costs only latency, and a broadcast still wakes the waiter.
- **Performance:** each waiter adds about 10 wakeups per second, each a lock-unlock-lock of `bestspace_mutex` plus one `logtb_is_interrupted`. This is a code-level estimate only, not a measurement.
- **Deadlock between the waiter and the sweeper:** the sweeper needs OOS header and OOS pages, and the waiter holds none.

## Unresolved questions and next checks

- No execution probe was run. The PR adds three SA-mode tests in `unit_tests/oos/test_oos_growth_sweep.cpp` covering the wait interrupt, the pre-wait interrupt, and `check_interrupt=false` behavior. A prebuilt `build_preset_debug_gcc/bin/test_oos_growth_sweep` exists (mtime 2026-12-04 21:20, after the head commit 21:07), but running it needs a scratch `$CUBRID` install per `unit_tests/oos/AGENTS.md`, which I avoided in this read-only task.
- Not covered by those tests, and the cheapest decisive level-4 check: hold the growth lock via `oos_test_reclaim_force_sweep_in_progress`, run a multi-chunk `oos_insert` on a second thread, raise the interrupt, then roll back and assert the OOS file holds no chunk. This would prove the partial-chain undo end to end.
- Statement-level rollback after ER_INTERRUPTED rests on the existing client savepoint convention (`tran_abort_upto_system_savepoint` in `execute_statement.c`) and on the per-chunk undo records. I did not exhaustively trace each client call site.

## Key files

- `/home/vimkim/gh/cb/CBRD-28036-pr-8958/src/storage/oos_file.cpp`
- `/home/vimkim/gh/cb/CBRD-28036-pr-8958/src/storage/heap_oos.cpp`
- `/home/vimkim/gh/cb/CBRD-28036-pr-8958/src/transaction/locator_sr.c`
- `/home/vimkim/gh/cb/CBRD-28036-pr-8958/src/transaction/log_applier.c`
- `/home/vimkim/gh/cb/CBRD-28036-pr-8958/src/transaction/replication.c`
- `/home/vimkim/gh/cb/CBRD-28036-pr-8958/src/loaddb/load_server_loader.cpp`
