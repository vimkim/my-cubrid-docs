<!-- Saved verbatim by the coordinator from the in-process reviewer's final text (model: opus). -->

The change is correct and I found no defect in it. Both added decrements remove exactly what the tracker still holds for the page. The other candidates below are older problems or wording fixes for the PR description, and none should block the PR.

This was source analysis only: I built and ran nothing, so every safety fact is evidence level 3 at most and unproven by execution. I could not write evidence files, so citations are inline, all at the pinned head.

## Pinned identity
- Checkout `/home/vimkim/gh/cb/CBRD-28171`: `rev-parse HEAD` = `b651e4eda737f245f7928f866eeceddad9af3f0c`; merge base = `c56cddb105524f5a43b87e65094d74082a9e9cd7`. Both match.
- I read `engine.patch` (+7 lines in `src/storage/page_buffer.c` at 3016–3018 and 3035–3038) and `brief.md`.

## Inspected paths
- `src/storage/page_buffer.c`:
  - promote function 2884–3104
  - `pgbuf_fix` 2264–2660, including the lock-free jump at 2372–2385 and `fast_path` at 2562–2584
  - `pgbuf_unfix` 3118–3245
  - `pgbuf_invalidate` decrements at 3457 and 3484
  - `pgbuf_latch_bcb_upon_fix` 6980–7310
  - `pgbuf_unlatch_bcb_upon_unfix` 7338–7400
  - `pgbuf_block_bcb` 7728–7841
  - `pgbuf_timed_sleep_error_handling` 7873–7966
  - `pgbuf_timed_sleep` 7974–8150
  - `pgbuf_wakeup_reader_writer` 8159–8280
  - `pgbuf_lockfree_fix_ro` / `pgbuf_lockfree_unfix_ro` 8425–8540
  - `pgbuf_wakeup` 12481
- `src/base/resource_tracker.hpp` 200–300 (`increment`/`decrement`) and 400–440 (`pop_track`)
- `src/thread/thread_entry.cpp`: 59–64 (`ENABLE_TRACKERS`), 418–452, 614–650, 805–870
- Wakeup callers: `src/communication/network_sr.c` 1000–1117, `src/connection/server_support.c` 2250–2280, `src/transaction/log_tran_table.c` 6563–6574, `src/transaction/lock_manager.c` 2960–3020
- Older version of `page_buffer.c` at `58cef8e01fc^`, extracted to `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-28171/c426b4bd-9f07-44fd-9adb-aac23e01314c/scratchpad/pb_pre6704.c`

## Safety facts

### A. At the decrement, the tracker's count for `*pgptr_p` equals `fix_count` — holds (level 3, unproven by execution)
- **Increments.** The pgbuf tracker has one increment site in the whole tree: `page_buffer.c:2583`, at `fast_path`, adding 1 per successful `pgbuf_fix`. Every successful latch reaches it:
  - The lock-free path does `holder->fix_count++` or `= 1` (8466 / 8484), then `goto fast_path` (2384).
  - The locked path falls through from `pgbuf_latch_bcb_upon_fix` (2494) to `fast_path`. The only return between them is its failure branch (2514), where no holder count was added.
- **Holder changes inside `pgbuf_latch_bcb_upon_fix`.** Each one matches that single +1:
  - idle page `= 1` (7154)
  - holder re-grant `++` (7181)
  - new holder `= 1` (7205)
  - promote-needed block path: `request_fcnt += holder->fix_count` (7222), holder removed, then `= request_fcnt` (7297), which is N+1 against a tracker count of N+1
- **Promotion success** re-creates the holder with the same `fix_count` (3059) and leaves the tracker alone. The in-place promotion changes no count.
- **Decreases.** Each unfix is a tracker −1 (3241, 3457, 3484, 8535, 16307) paired with a holder −1 (6843) or the matching lock-free unfix. Grep found no other writers of `fix_count` (6653 is pool initialisation).
- **No races.** `fix_count` is captured from this thread's own holder (2991), which no other thread changes. The key `*pgptr_p` is the frame address, the same value `pgbuf_fix` used (2560). It is read before `= NULL` and never dereferenced.
- **Tracker states.** If the tracker stack is empty or the tracker was aborted, both `increment` and `decrement` do nothing (`resource_tracker.hpp:207–216`, 262–270).
- **Nested tracker levels** (`btree.c:10630`, `query_executor.c:8315`, `external_sort.c`, `btree_load.c`, `statistics_sr.c`, `btree_sort.c`):
  - A page fixed at an outer level and promoted at an inner one would hit "not found" in `decrement` and assert (`resource_tracker.hpp:280–284`).
  - Before the PR the same case aborted at the outer `pop_track` instead, and an ordinary `pgbuf_unfix` across levels already asserts the same way. The code already requires fixes to stay within one level, so this is not new.
- **Cheapest decisive check:** a debug server with `restrack` assertions on, running TC `cbrd_28171` with a nested fix (fix the same page READ twice, then promote under contention, so `fix_count` is 2). The PR's runs only cover `fix_count == 1`.

### B. When `pgbuf_block_bcb` returns an error, this thread holds no latch — holds for the normal paths, with two older exceptions (level 3, unproven by execution)
**Why it holds normally.** Granting and giving up are serialised by the waiter's entry lock:
- The waker locks the waiter's entry (8222), checks `request_latch_mode == PGBUF_NO_LATCH` (8223), and only then adds the waiter's count to `fcnt`. `pgbuf_wakeup` then sets `THREAD_PGBUF_RESUMED` under that lock (12487).
- On timeout the waiter relocks its entry (8037) and re-checks `RESUMED` (8039). If it was not granted, it sets `NO_LATCH` before unlocking (8055–8057).
- On an interrupt-style wakeup it does the same (8013–8021).
- `thread_prepare_resumption` only reads `resume_status`.
- On timeout and interrupt, `pgbuf_timed_sleep_error_handling` takes the waiter off the wait queue (cases 2 and 3) or finds it already gone (case 1). Case 3 then grants only the READ waiters queued behind it, never this thread.
- The guarded interrupt wakeup in `network_sr.c:1084` wakes only threads still in `THREAD_PGBUF_SUSPENDED`. Zero-wait is the same timeout path.

**Exception 1 — an unguarded interrupt overwrites a grant.** `thread_wakeup_internal` sets `resume_status = resume_reason` without checking the current status (`thread_entry.cpp:805–813`). Two callers can reach a page-buffer waiter:
- `lock_manager.c:3015`: a deadlock victim calls `logtb_wakeup_thread_with_tran_index(…, INTERRUPT)` in a 10 ms loop, which reaches `thread_wakeup` at `log_tran_table.c:6573`.
- `server_support.c:2278` (`css_stop_non_log_writer`): it checks only `TS_WAIT`, which is still true inside the window below.

This is candidate C1.

**Exception 2 — OS error.** On `ER_CSS_PTHREAD_COND_TIMEDWAIT` (8068–8071) the thread stays in the wait queue with `request_latch_mode = WRITE`. A later wakeup can grant it a latch that nobody owns. The brief already lists this as out of scope. In practice it only happens on EINVAL or EPERM, which this code should not produce.

### C. Release and SA_MODE builds — clean (level 2)
- **Compile:** both added blocks are inside `#if defined(SERVER_MODE)` (from 2944 to the `#else` at about 3098), in the `need_block` branch where `fix_count` is set, and under `!NDEBUG`. SA_MODE never sees them. `int`→`unsigned` is an implicit conversion and `fix_count` is at least 1. No allocation and no throw: `map.find`/`erase` only.
- **Release binary:** not byte-identical, against the brief's claim. One added comment line sits outside the `#if`, and the inserted lines shift `__LINE__` for every later `ARG_FILE_LINE`/`assert_release` in the file. The difference is only in line constants that appear in error-log output, not in behaviour.

## Candidate findings

**C1 — P3 for this PR; standalone severity about P2 as a separate issue. Older bug: the waiter is granted the latch, but `pgbuf_block_bcb` reports failure.**
- **Location:** `page_buffer.c:7834` → `pgbuf_timed_sleep` 8010–8027 (or 8035–8063); `thread_entry.cpp:805–813`; `lock_manager.c:3015`; `server_support.c:2278`.
- **Schedule:**
  1. The promoter P waits in `pthread_cond_timedwait` with its entry lock released.
  2. The last READ holder unlatches. While holding the BCB mutex, `pgbuf_wakeup_reader_writer` locks P's entry, sees `WRITE`, sets `fcnt = fix_count` and `latch_mode = WRITE`, takes P off the queue, sets `RESUMED` and unlocks.
  3. Before P relocks its entry, actor I (a deadlock victim's loop, or shutdown stop) locks P's entry and overwrites `resume_status` with `THREAD_RESUME_DUE_TO_INTERRUPT`.
  4. P wakes and sees a status that is not `RESUMED` (8014), so it takes the "interrupt operation" path. `error_handling` finds P already off the queue, and `block_bcb` returns ER_FAILED.
- **Result:** a WRITE latch on the page with no holder. `pgbuf_unfix_all` cannot release it, so other threads trying to fix the page wait or time out.
- **Relation to this PR:** the PR did not cause it. In debug builds, the leftover tracker entry used to trigger an abort at `pop_track` for the promote variant of this race. With the PR, the leak is silent. That abort was only a side effect; the tracker never covered the same race on the non-promote wait path (7287), and release builds were always silent.
- **Fix direction (separate issue):** have `thread_wakeup_internal` and `css_stop_non_log_writer` skip threads already in `THREAD_PGBUF_RESUMED`. Alternatively, have the interrupt path in `pgbuf_timed_sleep` check whether this thread is still in the queue or its latch mode before treating the wakeup as an interrupt.
- **Evidence:** level 3, unproven by execution. Cheapest check: gdb in non-stop mode on a debug server. Break P in `thread_suspend_timeout_wakeup_and_unlock_entry` after the condvar wakes it, call `thread_wakeup(P, THREAD_RESUME_DUE_TO_INTERRUPT)` from another thread, then dump P's `bufptr->atomic_latch` after the ER_FAILED return.

**C2 — P3, brief wording.** The Remarks say that before #6704 a debug assert forbade the same thread from taking a nested READ→WRITE fix. That assert was compiled out (`#if 0 /* TODO: do not delete me */`) from 2014 (`c5b4597f40`) until #6704 deleted it (scratch file above, about function line +184). The decision to leave the promote-needed path out still holds, for a different reason:
- If that path fails, it has already removed the holder (7225–7231) while the caller's original pointer stays live.
- In debug, the caller's later `pgbuf_unfix` hits `assert (holder != NULL)` (about 3151) before any tracker check.
- So fixing the tracker alone would hide the real problem.

The CBRD-28171 abort (`pop_track → restrack_assert`) comes out of that path only if a caller drops the pointer without unfixing it. I found no evidence of such a caller, and did not check them all. Classification: separate issue, not a gap in this PR. Level 2.

**C3 — P3, separate older issue (level 2, reachability unproven).** The in-place nested READ→WRITE grant at head sets `new_impl.impl.fcnt = 1` (`page_buffer.c:7101`) while the holder count becomes N+1 (7181). The version before #6704 did `bufptr->fcnt++`. On the next unfix `fcnt` reaches 0 and the latch is released while this thread still holds N fixes. The unfix after that drives `fcnt` below 0, which `assert (false)` catches at 7370–7373. Since CI does not report that assert, the path is probably not reached today. It is not this PR's concern.

**C4 — P3, brief wording.** "release 바이너리는 바뀌지 않는다" is accurate for behaviour but not for bytes, because of the line-number shift described in fact C.

## Question 5: other failure exits in the promote function
| Exit | Page state | Tracker after this PR |
|---|---|---|
| `ER_PAGE_LATCH_PROMOTE_FAIL` (`goto end`, 2965 / 2987) | still READ-fixed | unchanged — correct |
| In-place success | WRITE-fixed, same count | unchanged — correct |
| `pgbuf_remove_thrd_holder` failure (3013) | already unfixed | decremented by the PR — matches |
| `pgbuf_block_bcb` failure (3033) | already unfixed | decremented by the PR — matches, except C1 and the OS-error case |
| Holder allocation failure after a successful block (3050–3056) | latch held, no holder, `*pgptr_p` not NULL, returns ER_FAILED | still holds `fix_count`, matching "consider the page as fixed" |

The holder-allocation exit is an older contradiction: the latch has no owner, and a later unfix fails on `holder != NULL`. It is unchanged by this PR, behind `assert_release(false)`, and can only follow an out-of-memory failure. Out of scope.

## Rejected hypotheses
- **Decrementing more than is held:** rejected; every holder increase pairs with exactly +1 in the tracker (fact A).
- **The decrement reads a freed or reused frame:** rejected; only the pointer value is used as the map key.
- **Locking or thread-safety problem:** rejected; the tracker belongs to one thread, and the BCB mutex being held at 3013 does not matter.
- **The `continue` inside the promote CAS loop (2992) is a bug:** rejected; its condition is the negation of the enclosing `if`, so it never runs.
- **Fixes taken outside a tracker level skew the count:** rejected; both `increment` and `decrement` do nothing when the stack is empty.
- **The PR causes C1 or the OS-error leak:** rejected; both predate it. The PR only removes the incidental debug abort for the promote variant.

## Unresolved questions
- C1 has no execution evidence. Can a deadlock victim and a second worker thread of the same transaction that is waiting on a page latch coexist outside `px` and PL callbacks? It is possible by construction; I did not find a concrete workload.
- I did not enumerate the callers of a nested READ→WRITE `pgbuf_fix` (C2, C3).
- Fact A at `fix_count > 1` is not exercised by the PR's TC.

## Coverage
Complete for questions 1–5 by source argument, using 34 tool calls. All execution checks remain open: fact A with `fix_count > 1`, and the C1 interleaving.
