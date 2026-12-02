I found no defect in this PR from the concurrency side. Coverage is complete for Q1–Q3. Every result below comes from reading the pinned source (level 2); nothing was built or run.

## Pinned identity
- Repo `/home/vimkim/gh/cb/CBRD-28389`, HEAD `0dd59712ff609b9dfa60538dffb377f8b21f1b1d`, base `fe55e3d2ee`. The patch removes one line, `set_waiter_exists(&bufptr->atomic_latch, true)`, and adds a comment at `src/storage/page_buffer.c:3651-3654`.
- I did not run `gh-pr-info`, because this is a read-only sub-review. PR identity comes from the brief: #8846, `develop` ← `CBRD-28389-discard-waiter-bit`, author hornetmj.

## What I read (line numbers at head)
- `pgbuf_discard_page`: 3603-3684
- `pgbuf_block_bcb`: 7721-7836
- `pgbuf_timed_sleep_error_handling`: 7866-7957
- `pgbuf_wakeup_reader_writer`: 8155-8284
- `pgbuf_unlatch_bcb_upon_unfix`: decrement CAS at 7350-7377
- `pgbuf_latch_bcb_upon_fix`: safety net and CAS at 6994-7124
- In-place promote: 2941-3002
- Lock-free READ fix and unfix: 8433-8442, 8514-8519
- `pgbuf_bcb_safe_flush_internal`: 9636-9680
- Flush completion: 11788-11830; `pgbuf_wake_flush_waiters`: 11849-11885
- `pgbuf_is_bcb_fixed_by_any`: 10045-10062
- `pgbuf_assign_flushed_pages`: 16590-16650
- `set_`/`get_waiter_exists`: 1502-1529; `pgbuf_wakeup_uncond`: 12502
- Develop commits 18607263cc, 2c48c513d8, f4c1a82107, and history commits 063d84e537 and 2b1db6ca29.

## Invariants
- **I1.** `waiter_exists` is true only while a READ or WRITE waiter is queued. Every change to it happens under the BCB mutex (comment at 6997-6998 and 7950-7953).
- **I2.** A FLUSH waiter is woken only through the wait queue, by `pgbuf_wake_flush_waiters`. The flusher calls it with the BCB mutex held, in the same critical section as `mark_was_flushed`/`mark_was_not_flushed`, which clear `FLUSHING_TO_DISK`.
- **I3.** Victim protection looks at `next_wait_thrd`, not at `waiter_exists`.

## Safety facts (all level 2)

**S1. Who reads the flag.** After the patch, nothing sets `waiter_exists` to true through `set_waiter_exists`. The only remaining calls pass `false` (7006, 7954, 8281). It becomes true only through latch-waiter CASes (2998, 7103/7110/7119).
- It is read only at:
  - 2952, the promote check, which also requires `next_wait_thrd->wait_for_latch_promote`, so it never concerns a FLUSH waiter;
  - 7000, the idle safety net;
  - 7037-7119, the fix CAS;
  - 7357, `blocked_reader_writer` in unlatch;
  - 8435 and 8516, the lock-free READ paths;
  - the assert at 7727, which already exempts `PGBUF_LATCH_FLUSH`.
- No code outside `page_buffer.c` reads it (grep over `src/`).
- No victim or invalidation code reads it. The only other writes are the resets to false at 6241, 9183 and 9466.
- So removing the set can only make the flag false where it was wrongly true. No reader needs it to be true for a FLUSH waiter.

**S2. No lost wakeup.**
- Discard holds the BCB mutex, sees `is_flushing` (3650), enqueues (7749-7769), takes the thread-entry lock (7775), releases the BCB mutex (7776), then suspends and drops the entry lock atomically (7777).
- The flusher takes the BCB mutex, clears FLUSHING (11814-11815, 11823-11825, or 16645), checks `next_wait_thrd != NULL` (11795/11826/16648) and wakes the waiter. `pgbuf_wakeup_uncond` needs the entry lock (12506) and sets `RESUMED`.
- The enqueue and the "clear FLUSHING + wake" step are serialized by the BCB mutex. If the enqueue comes first, the wake sees the waiter. If it comes after, discard sees `!is_flushing` and never blocks. The entry lock covers the gap between unlock and suspend.
- None of this involves `waiter_exists`.

**S3. Victim protection while discard is queued.**
- `pgbuf_is_bcb_fixed_by_any(...,true)` returns true when `next_wait_thrd != NULL` (10057). That blocks the direct-victim assignment at 16609, which runs before the wake at 16648.
- The LRU victimization paths use the same helper, and FLUSHING is set during the wait in any case.
- The flag plays no part, so the patch does not change this.

**S4. Fixers and unlatchers during the wait.**
- Discard queues only with `fcnt == 0` (3627) and under the mutex. The lock-free READ fix needs `fcnt > 0` and a READ latch (8435), so it cannot join.
- If a fixer breaks the "no fix during destroy" contract under the mutex:
  - Old code: the idle CAS at 7037 expects `waiter_exists == 0` but finds 1. The safety net is skipped because the queue is not empty (7001). The fixer spins while holding the BCB mutex, and the flusher then blocks at 11823. Both hang, as the PR describes.
  - New code: the fixer is granted the latch normally.
- In unlatch (7357), `blocked_reader_writer` is now false for a FLUSH-only queue. It skips `pgbuf_wakeup_reader_writer`, which would skip FLUSH waiters anyway (8197-8204), and takes the normal LRU placement path.
- The patch only removes a hazard here.

**S5. Retry after wake (Q2).**
- `goto retry` re-takes the mutex and re-checks VPID (3615), `below_lsa`, `fcnt` and the dirty flag. It records the interval again (`interval_add` is a min/max-style recorder, so a repeat is harmless; I did not deep-verify this). It re-checks flushing and `avoid_victim`.
- Between the wake and the retry, the BCB is clean, unfixed, unqueued and not flushing, so a victimizer can take it. The VPID re-check then returns safely. This was also possible before the patch, since the flag never protected against victimization.
- If the flush fails, `mark_was_not_flushed` can set DIRTY again (17215). The retry clears it again at 3643. This behaviour predates the PR.

**S6. Interrupted branch (Q2).**
- On `resume_status != RESUMED`, discard re-locks the mutex, removes itself from the queue if it is still there, and returns `ER_INTERRUPTED` (7781-7804). Discard calls `er_clear` and retries.
- If the flusher already dequeued it, the function returns `NO_ERROR` and discard retries. A late `wakeup_uncond` then signals with no waiter.
- This branch never touched the flag after 2b1db6ca29 (lines 42-46 of that diff were removed), so the old code also left the bit stale on interrupt. The patch removes that too.

**S7. Q3 confirmed.**
- Only two callers use `pgbuf_block_bcb(..., PGBUF_LATCH_FLUSH, ...)`: 3655 (discard) and 9671 (`safe_flush_internal`, which says at 9650-9652 that it does not set the flag).
- No other code sets `request_latch_mode` to FLUSH; the only assignment is 7740 inside `block_bcb`.
- At base, the only `set_waiter_exists(..., true)` call was 3654, the removed line.
- 2b1db6ca29 (CBRD-27970, 11-09 15:54) introduced the FLUSH exemption in the 7727 assert and removed the wake-side clearing, after 063d84e537 (CBRD-27151, 09:34) added the line. This matches the PR's account.

**S8. Develop commits.**
- 18607263cc (#8753) stops conditional latch requests from setting the flag. It also adds a VOID_ZONE placement in unlatch that runs only when `blocked_reader_writer` is true. With the patch, a FLUSH-only queue never makes that true, so the two changes are consistent and only overlap in topic.
- 2c48c513d8 adds a debug-only helper, `pgbuf_holds_heap_or_btree_page`.
- f4c1a82107 fixes a holder-list link field.
- None of them changes the FLUSH-wait protocol.

## Candidate findings
None that this PR introduces. One remark that predates the PR:
- **P3:** when the FLUSH wait's interrupt branch does not find itself in the queue, it writes `latch_last_thread` without the mutex (7833). This is a diagnostic field only, and the PR does not touch it.

## Rejected hypotheses
- **H1, lost wakeup because the flag is missing:** rejected by S2. The wake is queue-driven.
- **H2, BCB victimized or reused while discard is queued:** rejected by S3. The queue check in `fixed_by_any` and FLUSHING protect it.
- **H3, the assert at 7727 fires:** rejected. FLUSH is exempt.
- **H4, lock-free READ admitted during the discard wait:** rejected by S4. It needs `fcnt > 0`.
- **H5, `wakeup_reader_writer` FLUSH assert at 8199 breaks:** rejected. It is called less often now, and FLUSHING stays set until the wake runs in the same mutex section.

## Open questions
- I did not prove that no remaining path leaves the flag stale on an idle BCB. The PR also declines to add a permanent assert for this, so it stays an open question rather than a finding.
- I did not inspect `pgbuf_discard_interval_add` for idempotence on retry. This predates the PR and is outside the concurrency scope.