# Systems and Concurrency review: PR #8958 (CBRD-28036), OOS growth-lock wait now stops on interrupt

**Verdict:** I found no P0, P1 or P2 defect. The safety fact holds on every non-NO_ERROR return: `claimed` stays false and `sweep_in_progress` is not touched. All three parts of the shared question are answered "no". There are four P3 candidates, all minor or test-only. No test or probe was run here, so the strongest evidence level is 3 (a complete source path argument).

## Pinned identity
- `git rev-parse HEAD` returned `9e26fa7f27950b569a692274cec58ea34ac42a7f`, which matches.
- The patch sha256 is `7a7a7b0c58dbf37d355242e673de2c951857865afad8e5b56f8983dcab48bbc9`, which matches.
- The diff against merge base 64f49d2054 covers two files: `src/storage/oos_file.cpp` (+92/−16) and `unit_tests/oos/test_oos_growth_sweep.cpp` (+142).

## Inspected paths
- **`src/storage/oos_file.cpp`:**
  - `oos_reclaim_file_state` (1330–1339), `oos_Reclaim_states` and `oos_Reclaim_sweep_cond` (1363–1368)
  - `oos_reclaim_release_sweep_locked` (1371–1380), `oos_reclaim_note_file_created` (1466–1486), `oos_reclaim_forget_file` (1489–1496), `oos_reclaim_clear_all_states` (1500–1503)
  - `oos_reclaim_is_interrupted_unlocked` (1803–1812), `oos_reclaim_wait_growth_locked` (1820–1838), `oos_reclaim_claim_growth` (1855–1902), `oos_reclaim_release_growth` (1905–1910)
  - `oos_alloc_page_with_reclaim` (2165–2193), `oos_find_best_page` (3239–3373) and its callers at 2314 and 2686
  - `oos_remove_file` (1273–1292), finalize (355–372), test hooks (5131–5183)
- **`src/transaction/log_tran_table.c`:** `logtb_set_tran_index_interrupt` (2971), `logtb_is_interrupted_tdes` (3103–3185), `logtb_is_interrupted` (3201), `logtb_set_check_interrupt` and `logtb_get_check_interrupt` (6633–6680).
- **`src/transaction/transaction_cl.c`:** `tran_get_check_interrupt` and `tran_set_check_interrupt` (1517–1535), which the SA-mode path uses.
- **`src/query/vacuum.c`:** 783 and 938 (vacuum workers have `check_interrupt=false`), and 3661 (the same guard pattern this PR uses).
- **`src/connection/server_support.c`:** 433 and 2441 (shutdown and client stop raise the transaction interrupt).
- **`src/storage/heap_file.c`:** 6130–6227 (the only callers of `oos_remove_file` are `xheap_destroy` and `xheap_destroy_newly_created`).
- **`src/base/porting.c`:** `timeval_add_msec` and `timeval_to_timespec` (2159–2189).
- **`msg/en_US.utf8/cubrid.msg`:** message 812.
- **`unit_tests/oos/test_oos_growth_sweep.cpp`:** 144–187 and 255–375.

## Invariants

**1. Growth lock is single-flight. Holds (level 3).**
- The only place `sweep_in_progress` is set is `oos_file.cpp:1868–1873`. That branch sets `state.sweep_in_progress = true; claimed = true; break;`, and the loop guard (`while (err == NO_ERROR)`, 1865) means `err` is NO_ERROR at that point.
- Every non-NO_ERROR exit leaves before that branch runs:
  - An interrupt sets `err = ER_INTERRUPTED` and then `continue`s (1878–1880), so the guard ends the loop.
  - A failed wait sets `err` (1883), and the guard ends the loop.
- `bad_alloc` can only come from `operator[]` (1867), which runs before the claim. `err` is still NO_ERROR then, so the caller grows without the gate, as before.
- `claimed` is set false at entry and becomes true only together with the `break`. So on every non-NO_ERROR return, `claimed==false` and `sweep_in_progress` is untouched.
- A waiter never clears the flag. Only `oos_reclaim_release_growth`, reached through the caller's scope_exit when `claimed` is true (2169–2175), and the test hook (5157–5162) clear it.

**2. No dangling map reference across the mutex unlock. Holds (level 3).**
- `state` is a reference local to each loop iteration (1867).
- After the interrupt check, which unlocks and relocks, the code `continue`s and runs `operator[]` again.
- After `pthread_cond_timedwait`, which also unlocks and relocks, the next iteration also looks the entry up again.
- No reference or iterator stays alive across either unlock.
- One side effect: if the entry was erased while the mutex was free, `operator[]` creates a new one with `sweep_in_progress=false`. See CF-3.

**3. Error handling. Holds, with a cosmetic note (level 2–3).**
- `er_set` runs after the mutex unlock (1890–1900).
- Message 812, "pthread_cond_timedwait() failed.", takes no arguments, and the call passes 0.
- `er_set_with_oserror` reads `errno`, but pthread functions return an error code and do not set `errno`. The reported OS text is therefore stale, and `wait_error` is discarded. Existing CUBRID code does the same (`page_buffer.c:8111`, `thread_entry.cpp:634`, and the old `ER_CSS_PTHREAD_COND_WAIT` path). See CF-2.
- The timespec is always valid: `timeval_add_msec` keeps `tv_usec` below 1e6, so `tv_nsec` stays below 1e9. EINVAL and EPERM cannot occur in practice.
- The `bad_alloc` catch cannot see `err != NO_ERROR`, because the throw comes before any `err` assignment in that iteration.
- `logtb_is_interrupted` is C code and does not throw, so no exception escapes while the mutex is unlocked.

**4. No lost wakeup or starvation. Holds (level 3).**
- Release broadcasts while holding `bestspace_mutex` (1379, called under the lock at 1907).
- A waiter checks the predicate under the mutex before every wait.
- If a release happens while the waiter has the mutex unlocked for the interrupt check, the `continue` reads the state again, sees the lock free, and claims it. Nothing is lost.
- With `check_interrupt==false`, the loop is a timed wait repeated until release. The behaviour matches the old `pthread_cond_wait`, plus a 100 ms wakeup, two mutex round trips per cycle, and a different error code on a pthread failure that cannot happen and that the caller absorbs anyway.
- The cond var uses `PTHREAD_COND_INITIALIZER` (CLOCK_REALTIME) and the deadline comes from `gettimeofday`, so they agree. If the wall clock jumps backward, the interrupt is detected late, but the release broadcast still wakes the waiter. Growth progress is not affected. See CF-4.

**5. Interrupt semantics. Holds (level 3).**
- `logtb_is_interrupted(clear=true)` clears `tdes->interrupt` and decrements `num_interrupts` (log_tran_table.c:3126–3136). On query timeout it returns true without clearing (3152–3167).
- In both cases claim calls `er_set(ER_INTERRUPTED)` (1893).
- `oos_alloc_page_with_reclaim` then returns `nullptr` with the error intact (2179–2181). It does not call `er_clear`; that only happens on the non-interrupt branch.
- `oos_find_best_page` passes the `nullptr` up (3251, 3258, 3265, 3332, 3338, 3362). Both production callers then run `ASSERT_ERROR_AND_SET(err); return err;` (2314–2319, 2686–2691).
- Vacuum workers cannot reach the check. Their `check_interrupt` is false (vacuum.c:783, asserted at 938), so the guard at 1875 skips `logtb_is_interrupted` and the vacuum assert at log_tran_table.c:3113 cannot fire. Vacuum also never inserts OOS.
- Before `BO_IS_SERVER_RESTARTED`, `logtb_get_check_interrupt` returns true. The vacuum assert still passes during recovery, and recovery does not use this growth path.
- The patch's claim that shutdown stops the waiter is confirmed: `css_stop_non_log_writer` raises the interrupt (server_support.c:2441), and so does connection stop (433).

## Shared question
"Can a thread interrupted while waiting in `oos_reclaim_claim_growth` leave the per-file growth state, the interrupt flag, or the error context inconsistent such that (a) another grower is blocked forever, (b) two growers run the sweep/file_alloc concurrently, or (c) the interrupt is consumed but not reported?"

- **(a) No.** The interrupted waiter never writes `sweep_in_progress` (invariant 1). The holder's release still broadcasts, and the other waiters check the predicate again.
- **(b) No, not through the interrupt path.** The interrupted waiter returns with `claimed=false`, and the caller returns `nullptr` before `oos_file_alloc_new` (2179–2181). The only way to get two concurrent growers is the old failed-wait path, which grows without the gate by design and cannot occur in practice. A related timing case through `oos_reclaim_forget_file` is covered in CF-3; it cannot be reached under class locking.
- **(c) No.** Every true result from `logtb_is_interrupted` becomes `ER_INTERRUPTED` in the error context. It is returned, and the caller surfaces it (invariant 5).

## Candidate findings

### CF-1 (P3, test only): the waiter counter dips to 0 between timed waits
- **Location:** `oos_file.cpp:1830–1836` (counter inside `oos_reclaim_wait_growth_locked`). The test reads it twice: `test_oos_growth_sweep.cpp:166–175` then 296, 310 and 361. The existing test reads it at 267 then 274.
- **Mechanism:** `oos_Test_reclaim_waiters` is incremented only while the thread sleeps in `pthread_cond_timedwait`. Before this PR the counter stayed at 1 for the whole wait. Now, every 100 ms, it drops to 0 for the window between `fetch_sub` and the next `fetch_add`. That window covers the predicate re-check, mutex unlock, `logtb_is_interrupted`, and relock.
- **Effect:** `wait_for_growth_waiter` exits on a nonzero count and the next line reads the count again. If the main thread is preempted between those two reads and the second read lands in a dip, `ASSERT_EQ(count, 1)` fails. This also affects the existing `ConcurrentGrowerWaitsForActiveSweep`, because its waiter now runs the same periodic loop (SA mode defaults `check_interrupt` to true).
- **Likelihood:** very low. It needs the two back-to-back reads to straddle a microsecond window in each 100 ms cycle, so it shows up only under heavy CI load.
- **Fix direction:** count the waiter around the whole wait loop in `oos_reclaim_claim_growth`: add 1 before the first wait and subtract 1 on loop exit. Alternatively, have the helper return the count it saw and assert on that value.
- **Evidence:** level 3 source argument, no reproduction.
- **Cheapest check:** run `test_oos_growth_sweep --gtest_filter='*Interrupt*:*ConcurrentGrower*:*IgnoresInterrupts*' --gtest_repeat=500` under CPU load (for example `stress-ng --cpu $(nproc)`), and count failures at lines 274, 296, 310 and 361.

### CF-2 (P3, existing CUBRID pattern): stale OS error text on a failed timed wait
- **Location:** `oos_file.cpp:1837` and 1898.
- **Problem:** `er_set_with_oserror` appends `strerror(errno)`, but `pthread_cond_timedwait` reports its error in the return value and leaves `errno` alone. `wait_error` itself is discarded.
- **Reachability:** effectively none, since the timespec is always valid and the mutex is always held.
- **Impact:** only a misleading log line. This is diagnostic quality, not a defect introduced by the PR.
- **Optional fix:** set `errno = wait_error` before `er_set_with_oserror`, or return `wait_error`.
- **Evidence:** level 2 (`page_buffer.c:8111` and `thread_entry.cpp:634` follow the same pattern).

### CF-3 (P3, hardening; cannot be reached in practice): the 100 ms wake lets a waiter recreate an erased entry while the holder is still growing
- **Location:** `oos_file.cpp:1867` (`operator[]`) together with `oos_reclaim_forget_file` (1489–1496) and `oos_reclaim_release_sweep_locked` (1371–1380).
- **Schedule:**
  1. Grower A claims file F.
  2. Waiter B sleeps.
  3. `oos_remove_file(F)` erases F's entry. No broadcast is sent.
  4. B times out (this is new), creates a fresh entry, and claims F while A is still sweeping or running `file_alloc`.
  5. A's release then clears B's flag.
- **Before the PR:** B slept until A's release broadcast, so B and A could not overlap. A new grower arriving after the erase could already bypass the gate, so the risk class existed before.
- **Why it cannot happen:** `oos_remove_file` is called only from `heap_oos_remove_file`, which runs from `xheap_destroy` (DROP under SCH_M) and `xheap_destroy_newly_created`. Both exclude concurrent DML on the class that owns F.
- **Fix direction, if hardening is wanted:** broadcast in `forget_file`/`clear_all_states`, or keep entries that have `sweep_in_progress` set.
- **Evidence:** level 3. The SCH_M exclusion is assumed and not traced in the lock manager.

### CF-4 (P3, informational): CLOCK_REALTIME deadline
If the wall clock jumps backward by Δ, the interrupt check is delayed by up to Δ. The release broadcast still wakes the waiter, so this affects interrupt latency only and cannot cause starvation. Other CUBRID timed waits behave the same way. A fix would need a cond var with `pthread_condattr_setclock(CLOCK_MONOTONIC)` instead of the static initializer. Evidence: level 2.

### Test-design notes (not defects)
- **Shared SA-mode `THREAD_ENTRY` across `std::async` threads.** The main thread's `raise_interrupt` writes the plain int `tdes->interrupt` while the waiter reads it, which is a formal data race. In practice the waiter's mutex unlock and lock force a reload. ThreadSanitizer would flag it; nothing else would.
  - The waiter's own `cuberr::context` keeps `er_errid()` correct.
  - The sweep step on the waiter thread does no page work, because `oos_test_reclaim_release_sweep` sets `unknown=false` and the emptied set is empty, so `has_work` is false (1997). That means no `pgbuf` use on the shared entry while the main thread is active.
- **`ASSERT_TRUE` inside the void helper `raise_interrupt` (178).** A failure there leaves only the helper, not the test, and the test then times out at the next `wait_for`.
- **No test covers the query-timeout path** (true returned without clearing the flag).

## Cleared risks and rejected hypotheses
- **Dangling `state` reference after an unlock:** rejected (invariant 2).
- **Interrupted waiter leaves `claimed` true or clears another grower's lock:** rejected (invariant 1, lines 1865–1884).
- **Interrupt consumed silently:** rejected. No `er_clear` on the ER_INTERRUPTED branch (2179–2181), and callers use `ASSERT_ERROR_AND_SET` (2316, 2688).
- **Vacuum assert in `logtb_is_interrupted_tdes`:** rejected, because of the guard at 1875 and vacuum.c:783/938.
- **Lost wakeup during the unlocked interrupt check:** rejected, because the `continue` re-reads the state.
- **EINVAL from a bad timespec:** rejected (porting.c:2159–2189).
- **Message 812 argument count:** matches (0 arguments).
- **Waiter outliving `oos_bestspace_finalize` at shutdown:** cleared at level 2. Shutdown raises interrupts (server_support.c:2441), and finalize runs from `heap_manager_finalize` after the workers stop. The stop ordering itself was not traced.

## Unresolved questions
- No execution evidence. The coordinator should run the three new tests plus `ConcurrentGrowerWaitsForActiveSweep`, ideally repeated under load, which is the decisive check for CF-1.
- The SCH_M exclusion argument for CF-3 relies on the DDL locking contract and was not traced in the lock manager.
- Query-timeout mapping: the waiter reports `ER_INTERRUPTED`, not a timeout-specific code. This is the same as other `logtb_is_interrupted` call sites, so I treated it as consistent and did not verify it further.

## Coverage
Complete for the assigned scope at the source level (evidence levels 2–3). Execution evidence (level 4) is pending the coordinator's test runs. Budget: within target.
