## Re-review of PR #9040 delta (reclaim error stack and seeded head walk): no defects found

Checked `git diff 00bdddbc..ea5ffbdf` for `src/storage/oos_file.cpp` and its direct consumers. The F1 and M2 fixes hold: the seeded walk deletes only chunks of the chain `ref` names. One optional hardening item (H1) is listed at the end. Nothing was built or run; evidence is source-only (L2/L3).

### Pinned identity
- `git rev-parse HEAD` returns `ea5ffbdf0b1ffd2d2d133c738743227f160bd1b1`, which matches the pin. The previous head 00bdddbc was read through `git show` into `/mnt/nvme/data-5/tmp/claude-1000/s/584703959690/scratchpad/oos_old.cpp`.
- Role: reclaim-delta (concurrency + recovery). Coverage: **complete** for the assigned scope. Budget: about 17 tool calls of the roughly 40 target; nothing written in the worktree, build or install directories.

### Paths inspected
- **`oos_file.cpp`:**
  - `oos_stats_flush_header_updates` (1102-1145)
  - `oos_stats_record_delete` (1150-1202)
  - `oos_stats_add_bestspace` (387)
  - `oos_reclaim_add_if_emptied` / `oos_reclaim_add_emptied`
  - `oos_probe_chunk_on_fixed_page` (3512)
  - `oos_fix_expected_chunk` (~3545)
  - `oos_collect_chain_prefix` (3594-3688)
  - `oos_reclaim_finish_page` (3722)
  - `oos_delete_chain` (3787-4004)
  - `oos_delete` (4096)
  - `oos_reclaim_batch_context` (4505-4650)
  - `oos_rv_reclaim_on_postpone` (4650-4805)
  - `oos_reclaim_notified_chains` (4990-5053)
  - multi-chunk insert (2525-2600)
  - stamp assignment (2610-2645)
- **Error stack:** `error_manager.c:2269-2343` (push, pop, pop_and_keep) and `error_context.cpp:237-302` (`get_current_error_level`, push/pop).
- **New tests:** `test_oos_reclaim.cpp` and `test_oos_delete_server.cpp`.
- **Not inspected (outside my assignment):** `object_representation_sr.c`, which removes `rep->has_oos_force_outline = 1` in `or_get_old_representation`. That is a behavior change, not a comment, so another reviewer should look at it. The `heap_oos.cpp` and `heap_file.h` hunks are comment-only.

### 1. F1 fix (error stack push/pop): fully covered

Safety facts (L2, plus an L3 path argument):
- **Push creates a fresh level; pop discards only that level.**
  - `er_stack_push` does `m_stack.emplace` (`error_context.cpp:278-281`).
  - `er_clear` clears only the top level (`get_current_error_level`, `error_context.cpp:237-247`, 274).
  - `er_stack_pop` swaps out and destroys only the top (`error_manager.c:2308-2311`, `error_context.cpp:284-302`).
  - So the caller's error at the level below survives an `er_clear()`, a failed conditional fix, or an error set by `file_get_sticky_first_page` inside the flush.
- **Push/pop balance in `oos_stats_flush_header_updates`:** the only early return before the push (empty vector or null VFID, 1105-1109) never pushes. After the push, all three exits (sticky-page failure, busy header, normal) unwind the pop through `scope_exit pop_error` (1112-1116). Nothing in between throws: `oos_stats_update_internal` is plain C and `pgbuf_*` does not throw. `hdr_page` is unfixed on every path before the pop runs.
- **Push/pop balance in `oos_stats_record_delete` (1160-1162):** this is a plain pair around `oos_stats_add_bestspace`. That function never throws (mutex, malloc, mht) but can `er_set(ER_OUT_OF_VIRTUAL_MEMORY)`. The OOM error is now discarded, which is the intent for a non-logged hint.
- **Every caller of the flush is covered.** It is `static`, with exactly two callers:
  - Owned flush: the `hdr_flusher` scope_exit in `oos_delete_chain` (3808-3814). This is the F1 path, reached through `oos_delete` (4103) on single-ref postpone and vacuum.
  - Batch flush: `oos_reclaim_batch_context::flush_header_updates` (4532-4536), called at 4779, 5039 (transient-defer path, which then sets `ER_VACUUM_OOS_RECLAIM_DEFERRED` anyway) and 5050 (success paths).
- **Error paths that reach `oos_stats_record_delete` are protected too:**
  - `page_unfixer` in `oos_delete_chain` (3904-3913).
  - `batch.release_held_page()` before fail-stop (4763) and on `ER_INTERRUPTED` (5025).
  - Before this change, an `add_bestspace` OOM could overwrite `ER_INTERRUPTED` or a fail-stop error there. That is now closed as well.
  - `oos_reclaim_add_if_emptied` sets no error.
- **Destructor order:** `hdr_flusher` (3808) is declared before `page_unfixer` (3904), so it runs last. A pending entry recorded by the error-path `finish_page` is still flushed, under the protecting push.
- **No caller relied on an error set inside these functions.** Both are `void`, and no call site reads `er_errid()` after them.
- **Test:** `FailedDeleteKeepsItsErrorWhenOosHeaderIsBusy` drives the owned flush. The tail chunk is deleted, which pushes a pending entry because free space exceeds `OOS_DROP_FREE_SPACE` (145). The head step then fails via the injected error while another thread holds the header READ latch, so the conditional WRITE fix fails and `er_clear` runs. Probe P1 below checks that this test really detects the bug.

### 2. Seeded head walk (`known_head_header`, M2): answer to the shared question

**Short answer: no.** Seeding the walk from a header read under a latch that has since been released cannot do any of the following:
- delete a chunk of another chain;
- report `OOS_DELETE_RECLAIMED` without having deleted the head itself;
- leave a state that a postpone rerun cannot finish.

Every state the new code can observe is also observable by the code at 00bdddbc (argument below, L3).

Safety facts:
- **S1. A chunk record is immutable once inserted.** Chains are written tail first, so each chunk's `next_chunk_oid`/`next_chunk_stamp` is fixed at insert time (2561-2596). `oos_file.cpp` contains no `spage_update`. The only other writer is the undo or recovery insert `spage_insert_for_recovery` (5244), which restores the exact logged image, stamp included. So a header read while its stamp equaled `ref.identity_stamp` is the header of that occupant forever. (L2)
- **S2. Identity stamps are unique per slot occupant while logging is on** (CBRD-26950). The stamp is the page LSA before the insert's log append (2642). Invariant 2 at 2626-2636 says logged operations keep later occupants distinct, and also records the existing no-logging caveat. (L2)
- **S3. The delete phase re-proves every stamp under a WRITE latch before each delete.** It uses `oos_fix_expected_chunk(..., PGBUF_LATCH_WRITE)` (3952) or `oos_probe_chunk_on_fixed_page` on a page already WRITE-latched by this loop (3937 → 3512-3527). The head (`i == 0`) is always processed last (3917). (L2)
- **S4. The outcome is the head's own probe.** `*outcome_out = last_probe == PRESENT ? RECLAIMED : skip` (4002). `last_probe` is assigned on every iteration, the last iteration is `i == 0`, and the chain is never empty in seeded mode because the head is pushed first (3611-3618). (L2)

Why old and new reach the same states (L3):
- **Old code (00bdddbc):** the batch read the head under WRITE at time t_a and unfixed it. `oos_delete_chain` re-fixed the head under WRITE, checked it, and unfixed it. `oos_collect_chain_prefix` then re-read the head under READ at t_b, unfixed it, and read the chunks.
- **New code:** the walk uses the header captured at t_a. Between t_a and t_b the old thread did nothing but release and re-acquire latches.
- Any new-code schedule maps to an old-code schedule in which no other actor ran between t_a and t_b. By S1, that old run reads the same header at t_b and makes identical observations from then on.
- So the new reachable behaviors are a subset of the old ones. The old code also unfixed the head between its walk and its delete phase, so the window being widened was already there.
- The only difference visible from outside is a case where the head is gone but chunks linked from it remain. Old code would skip at the walk. New code would delete those chunks, which S1 and S2 prove belong to this chain, and then report a skip for the head. The old code could reach the same result if the head vanished after its t_b, so this is not a new state.

Scenario by scenario:
- **(a) Concurrent reclaimer of the same chain, then slot reuse.**
  - Reclaimer A deletes tail-first and head-last, then new inserts reuse the slots.
  - Our walk follows a stale link into a reused slot; the stamp differs (S2), so the walk stops (3640-3657 via `oos_fix_expected_chunk`).
  - The delete phase then finds the head missing or with a different stamp (S3), so it deletes nothing and reports a skip outcome (S4).
  - If A is mid-delete, the WRITE latch serializes the two head deletes and exactly one reclaimer reports `RECLAIMED`.
  - Neither reclaimer can delete a slot whose stamp it did not obtain through a verified link.
- **(b) `FI_TEST_OOS_RECLAIM_HEAD_FIX_TIMEOUT` active.**
  - The batch checks the fault injection first and calls `oos_delete_chain` without a header (4542-4546).
  - `oos_delete_chain` skips its own probe (3820) and the walk starts from the head under READ, as before.
  - If the fault becomes active after the batch passed a header (test-only timing), the `i == 0` `FI_TEST` still fails before the head is touched (3925-3932), and `head_fi_active` forces a separate head fix (3935, 3985-3987). That leaves a linked prefix with an intact head.
- **(c) Crash between chunk deletions.** Logging is unchanged: each chunk delete is a redo-only `oos_log_delete_physical` and the head goes last. So the durable state after a crash is "linked prefix from an intact head" or "nothing".
  - The postpone rerun reaches `oos_rv_reclaim_on_postpone`, then `oos_delete` or `batch.delete_ref`. That path re-reads the head freshly under WRITE (4585 or 3825) before seeding the walk, and finishes the prefix.
  - The rerun never uses a header captured before the crash.
- **(d) Corrupted chain.**
  - `max_chunks` uses the same formula on the same field (3609 vs 3668-3671). Old code took it from the re-read head; by S1 that is the same value.
  - The size check for the head was `0 >= max_chunks (>= 2)`, which can never fire, so skipping it for the pre-pushed head changes nothing. Later iterations are identical.
  - A cycle back to the head fails the `chunk_index` check (index 0 against expected ≥ 1, 3659-3666). Chunk indices must increase strictly, so any cycle is caught by the index check or by `max_chunks`.
  - Negative `total_data_length` is clamped by `MAX(...,0)`.
  - An index mismatch is still rejected with `ER_HEAP_OOS_CORRUPTED_RECORD` before anything is modified.

**Is `header` always the verified head of `ref` at both batch call sites (4577, 4606)?** Yes (L2). Each site requires all of the following before passing `&header`:
- held-page site: probe `PRESENT` from `oos_probe_chunk_on_fixed_page` (stamp compared, 3520) at 4555-4564; fresh-fix site: probe `PRESENT` from `oos_fix_expected_chunk` WRITE (stamp compared) at 4585-4594;
- `chunk_index == 0`, else reject (4565-4572 and 4595-4602);
- a non-null `next_chunk_oid`.

`header` is a local copy (memcpy) that outlives the call. The third caller, the self-probe inside `oos_delete_chain`, also checks `chunk_index != 0` (3838-3845) before setting `head_hdr_for_walk` (3880).

### 3. `oos_stats_record_delete` by reference: no behavior change
- At 00bdddbc, its only caller was `oos_reclaim_finish_page`. That was called from `oos_delete_chain`, which replaced a null pointer with `&local_hdr_updates` (old 3800-3803), and from the batch, which passed `&m_pending_hdr_updates`.
- So the pointer was never null and the direct header-update branch was dead code (M5 confirmed). Removing it skips no flush.
- **Existing gap, not a regression:** the batch destructor calls only `release_held_page()` (4512-4515, unchanged). Entries added on the error or interrupt exits (4763, 5025) are never flushed. The header `best[]` is a non-logged hint, so this is acceptable.

### 4. Outcome semantics: unchanged
- `RECLAIMED` still means "this call deleted the head", so a head delete was logged. A skip outcome can come with chunk deletions, exactly as in the old code. For consumers that is harmless: an extra `LOG_DUMMY_GENERIC` in a non-empty postpone sysop.
- `oos_rv_reclaim_on_postpone` appends the empty record only when every ref skipped or was malformed (4785-4790). That needs "`RECLAIMED` implies something was logged", which holds.
- `heap_oos_diagnose_skipped_cleanup` asserts it never receives `RECLAIMED` (`heap_oos.cpp:1139`); it is only given skip outcomes.
- Vacuum (`oos_reclaim_notified_chains`) consumes only error codes.
- `oos_delete` has no callers outside `oos_file.cpp` and the unit tests (grep of `src/`).

### Candidate findings
No P0-P3 defects.

Optional hardening, not a defect:
- **H1.** In `oos_collect_chain_prefix` (3607), `assert(known_head_header->chunk_index == 0)` compiles out in release.
  - If a future caller passed the header of a continuation chunk that happens to be a tail (null `next_chunk_oid`), the seeded path would return `chain=[ref]`. The delete phase would then delete that chunk and report `RECLAIMED`, without the `ER_HEAP_OOS_CORRUPTED_RECORD` rejection the unseeded path gives.
  - It cannot happen today: all three callers check the index first (4565, 4595, 3838).
  - Suggested direction: replace the assert with the same release-mode rejection, or document the precondition at the parameter.
  - Evidence: L2. Priority: none, or P3 at most if the coordinator wants defensive parity.

### Cleared risks and rejected hypotheses
- **Pop discarding the caller's level:** rejected. It pops only the pushed top (`error_context.cpp:284-302`).
- **Unbalanced push on early return:** rejected. The early return at 1105-1109 is before the push; every later exit goes through the scope_exit.
- **Stale seeded header deleting a reused slot:** rejected by S1, S2 and S3.
- **`RECLAIMED` reported without this call's own head delete:** rejected by S4. `last_probe` comes from the WRITE-latched head probe inside the delete loop.
- **Weaker `max_chunks` or cycle bound:** rejected. Same formula, same value by S1, and the index check is unchanged.
- **Rerun cannot finish after a crash:** rejected. The durable prefix invariant is unchanged and the rerun re-reads the head under a latch.
- **Lifetime of `&header` or `hdr_updates`:** cleared. `header` is a local that lives past the call; `local_hdr_updates` is declared before `hdr_updates`, `hdr_flusher` and `page_unfixer`, so it is destroyed last.

### Proposed probes for the coordinator (none executed)
- **P1: check that the F1 test detects the bug.** In a scratch copy only, remove the `er_stack_push`/`pop_error` lines at `oos_file.cpp:1112-1116`, rebuild the `test_oos_delete_server` target, and run `ctest -R OosDeleteServerTest.FailedDeleteKeepsItsErrorWhenOosHeaderIsBusy`. With the fix removed the test should fail on `stacked == rc`; with the fix it should pass.
- **P2: run the batch multi-chunk path that passes `&header`.** Run `ctest -R 'OosReclaimTest\.(BatchIntentFailStopsAtExactChunkAndRerunFinishes|BatchStaleStampOnTheHeldPageDeletesNothingTheStampDoesNotName|ForgedSamePageChainsAreReclaimedTailFirstAndTheRerunFinishes)'`. This gives L4 evidence that the seeded walk and its rerun converge.
- **P3 (optional, low value given the L3 argument):** a unit-test hook between the batch head read and `oos_collect_chain_prefix`, used to delete the chain and reuse its slots with a new chain. Expected result: skip outcome and the new chain intact. No such hook exists today, so this would need new test infrastructure.

### Unresolved questions
- None for the assigned scope.
- `or_get_old_representation` no longer sets `has_oos_force_outline` (`object_representation_sr.c` hunk). Another reviewer should confirm no caller relied on it for old representations.
