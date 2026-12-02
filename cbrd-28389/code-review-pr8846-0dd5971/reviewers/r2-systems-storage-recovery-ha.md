**Review of CUBRID PR #8846 (Systems / Storage / Recovery / HA)**

**Verdict:** I found no defect introduced by the patch. Coverage is complete for Q1–Q3 at source level. I did not build or run anything.

**Pinned identity**
- Repo `/home/vimkim/gh/cb/CBRD-28389`, HEAD `0dd59712ff609b9dfa60538dffb377f8b21f1b1d`, merge-base `fe55e3d2ee`. `gh-pr-info` reports PR #8846, OPEN, `develop` ← `CBRD-28389-discard-waiter-bit`.
- Patch: 1 file, `src/storage/page_buffer.c`, removes `set_waiter_exists (&bufptr->atomic_latch, true);` before the `PGBUF_LATCH_FLUSH` block (line 3652) and rewrites the comment (3650-3654).
- Inspected:
  - `pgbuf_discard_page` (3588-3689)
  - `pgbuf_block_bcb` (7721-7845)
  - `pgbuf_wake_flush_waiters` (11849) and `pgbuf_bcb_flush_with_wal` (11640-11835)
  - `pgbuf_assign_flushed_pages` (16590-16650)
  - `pgbuf_wakeup_reader_writer` (8150-8283) and `pgbuf_timed_sleep_error_handling` (7870-7960)
  - `pgbuf_latch_bcb_upon_fix` (6985-7135) and `pgbuf_unlatch_bcb_upon_unfix` (7335-7385)
  - the lock-free read paths (8420-8530)
  - the victim and invalidate helpers
  - `file_destroy` (file_manager.c:4058-4210) and the recovery caller `pgbuf_rv_discard_unreserved_pages` (4015)
  - thread suspend/wakeup (thread_entry.cpp:586)
  - history of commits 063d84e53 and 2b1db6ca2

**Q1: did any reader rely on the discard thread's set?**

No. Evidence level 3 (complete source path argument).

Every reader of `waiter_exists` in the tree (`git grep` finds none outside `page_buffer.c`):

| Line | Reader | Reachable without a fixer? |
|---|---|---|
| 2952 | promote path | No: needs an existing holder |
| 7000 | stranded-bit heal | Only inside a fix attempt |
| 7037 | idle-grant CAS | Only inside a fix attempt |
| 7053 | READ on a READ-latched BCB | No: needs another holder |
| 7357 | unfix decides whether to call `pgbuf_wakeup_reader_writer` | No: needs a holder |
| 8435, 8516 | lock-free read fix/unfix | No: require `latch_mode == READ` and `fcnt > 0` |
| 7727 | assert in `pgbuf_block_bcb` | Not affected: `request_mode == FLUSH ||` short-circuits it |

While the discard thread waits, the BCB is `NO_LATCH` with `fcnt == 0`. Every reader above is gated on a fixer. After the patch no caller sets the bit to true any more. The remaining true-stores are the CAS stores in the fix and promote paths (2998, 7103, 7110, 7119).

Protection against victimization or invalidation while the discard thread is queued does not use the bit:
- `pgbuf_is_bcb_fixed_by_any` returns true when `bcb->next_wait_thrd != NULL` (10057). Victim checks use it at 4596, 5422, 10083 and 10196. `pgbuf_assign_flushed_pages` uses it at 16611, so the post-flush daemon skips a queued BCB.
- `PGBUF_BCB_FLUSHING_TO_DISK_FLAG` is in `PGBUF_BCB_INVALID_VICTIM_CANDIDATE_MASK` (266-270), and `pgbuf_bcb_avoid_victim` tests that mask (17338). The discard thread is only queued while FLUSHING is set. The flusher clears the flag and dequeues waiters under one BCB mutex hold (11823-11828, 16640-16645).
- After the wakeup, the discard thread re-locks the BCB, re-checks `vpid`, `fcnt`, FLUSHING and `avoid_victim`, then invalidates (3638-3689). It tolerates the BCB being reassigned in that window. This is unchanged by the patch.

The three resets you named, mapped to functions:
- 6241 is the `pgbuf_initialize_bcb_table` init only.
- 9183 is the claim path for a newly fixed page.
- 9466 is `pgbuf_victimize_bcb`, after the hash delete.

None of them is a consumer of the discard thread's bit. The "stale bit on the invalid list" in the PR description is harmless because every reuse resets it.

Wakeup safety:
- The discard thread holds its entry lock before releasing the BCB mutex (7776-7777). `pgbuf_wakeup_uncond` takes the entry lock and sets `resume_status` before signalling (12502-12510). The wait loop tests `resume_status` (thread_entry.cpp:595). That excludes a lost wakeup.
- The only dequeuers of a FLUSH entry are `pgbuf_wake_flush_waiters` and the waiter's own interrupt path. `pgbuf_wakeup_reader_writer` leaves FLUSH entries (8194-8203). The timed-sleep give-up path stops at non-READ entries (7915).
- The discard thread's wait is now the same as the existing `pgbuf_bcb_safe_flush_internal` FLUSH wait (9645-9672), which has run without the bit since 2b1db6ca2.

If the contract is violated (a concurrent fixer):
- Before the patch: bit=1, `NO_LATCH` and a non-empty queue gave an endless CAS loop in `pgbuf_latch_bcb_upon_fix`. The heal at 7000 is skipped because the queue is non-empty. This is the CBRD-27084 shape.
- After the patch: the fixer gets the latch normally. The discard thread wakes, hits `fcnt > 0`, `assert (false)` (debug) and the pgbuf_fix wait-then-retry (3637-3647). This is strictly safer.

History claims in the PR check out. 063d84e53 added the line. 2b1db6ca2 changed the convention to "flush waiter does not set waiter_exists" and removed the cleanup in the interrupt path and in `pgbuf_wake_flush_waiters`. It missed this sibling.

**Q2: callers and the "nobody fixes a page of a destroyed file" contract**

Exactly two paths reach `pgbuf_discard_page` (evidence level 2):
1. `file_destroy` (non-temp) at file_manager.c:4209 calls `pgbuf_discard_pages_of_sectors`, which reaches `pgbuf_discard_page` at 3736 and 3761. The file is first removed from the tracker (4082). The header page and file-table pages are flushed and unfixed before the discard (4173-4186). Temp files take the `pgbuf_dealloc_temp_page` branch and never reach discard.
2. `pgbuf_rv_discard_unreserved_pages` (4066), called from log_recovery.c:4320 after postpones and before the flush. User sessions and vacuum workers are not running. `vacuum_notify_all_workers_dropped_file` returns early when `!LOG_ISRESTARTED ()` (vacuum.c:6767). The pgbuf flush daemons do run during recovery (`pgbuf_daemons_init` at boot_sr.c:2437, before `log_initialize` at 2446). A discard wait on an in-flight flush is therefore possible on this path too, and it behaves the same.

Candidate violators:
- **Vacuum:** `vacuum_log_add_dropped_file(..POSTPONE)` is logged before `file_postpone_destroy` (heap_file.c:5734-5742, 5785-5790). `vacuum_notify_all_workers_dropped_file` busy-waits until every worker has seen the new dropped-files version (vacuum.c:6786-6794). Postpone replay order equals append order. I did not trace the btree drop paths. Treat those as unproven.
- **Checkpoint and flush daemon:** they flush under the BCB mutex without fixing (`fcnt` is untouched). `FLUSHING` is a flag, not a latch. They cannot trip `fcnt > 0`.
- **Read-ahead:** `pgbuf_read_ahead` (9346) only walks the hash chain with relaxed atomic loads and issues an OS hint. It never fixes or latches (9385-9408).
- **Residual risk:** this is the existing contract and I did not prove it independently of the PR. The `assert (false)` plus the pgbuf_fix wait at 3637-3647 is the safety net, and it is now safer than before.

Function review:
- The retry loop re-validates under the BCB mutex on every iteration. The `vpid` mismatch exit, the optional `below_lsa` check, the `avoid_victim` backoff with `thread_sleep (1)`, and the final `goto retry` that confirms the page is gone are all unchanged.
- Interrupt handling is correct. `pgbuf_block_bcb` (7778-7812) sets `ER_INTERRUPTED` and returns `ER_FAILED`. The discard thread clears the error and re-waits. `resume_status` is one-shot, so this is not a busy-spin. If the flusher already dequeued the waiter, the loop does not find it and returns `NO_ERROR`. The BCB mutex is released on every path (comment at 3661 is correct).
- New comment (3650-3654): accurate. It matches the comment and assert at 7726-7727, the sibling comment at 9650, and the 2b1db6ca2 convention. Lines are within 120 columns (longest is 119). It is lowercase like the surrounding comments. One minor nit: a sentence starts after a closing parenthesis, which is cosmetic only.

**Q3: Recovery / HA — not applicable**

Evidence level 2-3.
- `waiter_exists` is an in-memory bit in `PGBUF_BCB.atomic_latch` (493). It is never logged, never written to a page, and never read outside `page_buffer.c`.
- The patch does not touch any of the following:
  - `pgbuf_discard_interval_add`, `pgbuf_bcb_clear_dirty` and `LSA_SET_NULL (oldest_unflush_lsa)` (3649-3655)
  - the WAL force in `pgbuf_bcb_flush_with_wal`
  - the `file_destroy` logging (tracker unregister, RVFL_DESTROY postpone, sector unreserve)
  - `pgbuf_rv_discard_unreserved_pages` and its LSA filter
- Durability wait: the discard thread still blocks until FLUSHING is cleared, with the same code path as before. The flag is cleared after `fileio_write` returns (non-DWB), or after `dwb_add_page` returns when the double write buffer is used (11752-11768, 11823). In the DWB case the data-volume write happens later in the DWB block flush. That is pre-existing behavior and not changed here.
- Redo, undo, checkpoint and replication log content cannot change. HA: not applicable. No log record, field, protocol or on-disk change exists, and no replica or `applylogdb` reader consumes this bit.
- Compile variants: SA_MODE compiles `pgbuf_block_bcb` to a no-op (7721 `#if SERVER_MODE`). FLUSHING is never observable there, so the change has no effect.

**Safety facts**
1. The queue, not the bit, protects a flush-waiting BCB (`pgbuf_is_bcb_fixed_by_any` and the FLUSHING mask), level 3.
2. All `waiter_exists` readers need a fixer, so none can run in the discard window under the contract, level 3.
3. Wakeup is protected by the entry lock and the `resume_status` predicate, level 2-3.
4. The same pattern already exists in `pgbuf_bcb_safe_flush_internal`, level 2.

**Findings**
- None introduced.
- Pre-existing, outside the patch (P3, unproven, source reading only). `pgbuf_bcb_flush_with_wal` returns `error` after `pgbuf_bcb_mark_is_flushing` (11682) without clearing FLUSHING or waking waiters on two early-error paths. The first is `tde_encrypt_data_page` failing (11692-11696). The second is `dwb_set_data_on_next_slot` failing (the `return error` right after it, ~11705, which I did not view in full). A later discard of that BCB would wait indefinitely. This is independent of the patch and rare. It is worth a separate ticket only if the callers do not clean up.
- Optional hardening (P3, author declined in the PR): an assert in `pgbuf_put_bcb_into_invalid_list` that `waiter_exists == 0`. Not required for this PR.

**Rejected hypotheses**
- Missed wakeup after removing the bit: rejected (the wake path is queue-based, with no bit check).
- Victimization or invalidation while the discard thread is queued: rejected (`next_wait_thrd` plus the FLUSHING mask).
- Another reader of the bit outside `page_buffer.c`: rejected (`git grep`).
- A spin loop from an interrupted wait: rejected (`resume_status` is one-shot).

**Open questions and unproven**
- I did not independently run the PR's instrumented 112-wait comparison or the C2 load test. Those are the author's results and I only used them as context.
- The btree drop ordering of `vacuum_log_add_dropped_file` against `file_postpone_destroy` was not traced.
- Whether DWB flush ordering is safe against a reused sector after discard is not addressed by this patch and was not examined.

**Coverage:** complete for Q1–Q3. About 31 tool calls used.