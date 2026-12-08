## Storage and concurrency review: PR #9040, `src/storage/oos_file.cpp`

(Saved verbatim by the coordinator from the reviewer's final text; HTML entities decoded. Reviewer: opus, effort xhigh. Probe patch copied to `evidence/probe_hdr_flush_er_clear.patch`.)

I found no P0–P2 defect. The latch discipline holds, and the batch path keeps every check the old delete path made. I have one P3 candidate (F1): when `oos_delete` fails partway through a chain and the OOS header page is busy, the delayed header-hint update wipes the error the delete is returning. Its proof is source only; I wrote a unit test for it but did not build or run it.

### Pinned identity
- Repo `/home/vimkim/gh/cb/CBRD-28278-pr-9040`. `git rev-parse HEAD` = `00bdddbcacdda69da8f566e5176abf3104e8acd6`. The tree was clean.
- Comparison: `e228a2a9d0..00bdddbcac`. I read the base from a copy of `git show e228a2a9d0:src/storage/oos_file.cpp`.
- Nothing in the worktree was modified. I checked the probe patch with `git apply --check` only.

### Inspected paths
**Assigned path, every hunk of `src/storage/oos_file.cpp` at head:**
- Hint-update structures and helpers: `oos_hdr_freespace_update` (96-100), `OOS_MAX_BATCHED_HDR_UPDATES` (1098), `oos_stats_flush_header_updates` (1101-1139), `oos_stats_record_delete` (1142-1218).
- Chunk probes: `oos_read_chunk_header_on_fixed_page` and `oos_probe_chunk_on_fixed_page` (3497-3546), and the refactored `oos_fix_expected_chunk` (3564-3594).
- `oos_consume_test_reclaim_failure` (3721), `oos_reclaim_finish_page` (3752).
- `oos_delete_chain` (3783-3999): the header flush at 3805, the single-chunk fast path at 3813-3874, and the same-page loop at 3893-3994.
- `oos_reclaim_batch_context` (4494-4640).
- The batch branches in `oos_rv_reclaim_on_postpone` (4715-4773) and `oos_reclaim_notified_chains` (4983-5044).

**Unchanged code that decides correctness:**
- In `oos_file.cpp`: `oos_delete` (4089), `oos_collect_chain_prefix` (3613), `oos_fix_page_if_oos` (2754), `oos_stats_find_page_in_bestspace` (600-735), `oos_find_best_page` (3264), `oos_try_reclaim_page_internal` (1663-1810), the emptied-page set helpers (1454-1545), `oos_stats_add_bestspace` and `oos_stats_del_bestspace_by_vpid` (386-480), and the skip, fail-stop, transient and defer helpers (4375-4455).
- Elsewhere:
  - `file_get_sticky_first_page` (`file_manager.c:5771-5804`)
  - the interrupt check and timed sleep in `pgbuf_fix` (`page_buffer.c:2347`, `page_buffer.c:8031-8057`)
  - `vacuum_oos_reclaim_notified_chains` (`vacuum_oos.cpp:261`)
  - `vacuum.c:3889-3912` and `vacuum_check_shutdown_interruption` (`vacuum.c:8475`)
  - `ASSERT_ERROR` (`error_manager.h:258`)
  - `scope_exit` (`src/base/scope_exit.hpp`)

### Invariants checked
| # | Invariant | Safety facts | Evidence |
|---|---|---|---|
| 1a | No two OOS data pages are latched at once, so no latch cycle | Every way into a new page releases the held page first: `delete_ref` 4536, 4551/4569, 4576 (`release_held_page` before the fix or before `oos_delete_chain`); the same-page loop 3933-3941 unfixes before the else-branch fix; and at 3982-3987 the page is kept only when the next chunk is on the same page. While a page is held, the thread only appends log records and takes the bestspace mutex (`oos_stats_add_bestspace`, `oos_reclaim_add_emptied`). It requests no other latch. Inserters fix candidate data pages only conditionally while they hold the header (`oos_stats_find_page_in_bestspace` 689). Deallocation fixes the data page conditionally under the header latch (1726). So no actor waits for a data page while it holds the header and the reclaimer holds that page while it waits. | 3 |
| 1b | The header page is never fixed while a data page is held (the old code did this) | The only header fixes are the flush (1117) and the unused direct path (1196). The flush runs only after release: `flush_header_updates` calls `release_held_page` first (4527), and the `hdr_flusher` declared at 3805 runs after `page_unfixer` (3897), which is destroyed first, and after the inner-scope `head_unfixer` (3843). Every caller of `oos_stats_record_delete` passes a non-NULL pending list (3757 ← 3803-3810, 4517). So the old pattern of fixing the header with a data page held, including the unconditional READ fix of the **file** header inside `file_get_sticky_first_page` (`file_manager.c:5780`), is gone from the reclaim paths. That is an improvement: `file_manager.c:5807` documents `file_destroy` taking the file header before the file's pages. | 3 |
| 1c | Every exit unfixes the page | `delete_ref` releases on every error return (4552, 4560, 4568, 4576, 4590, 4607, 4618) and keeps the page only on a NO_ERROR skip. Both callers call `release_held_page` before fail-stop or `ER_INTERRUPTED`, and the destructor (4505) also releases. A permanent-skip `continue` follows an error, and the page was already released. In `oos_delete_chain`, `page_unfixer` covers the FI, probe, consume and `spage_delete` error returns, and `head_unfixer` covers the fast path. Page-modified state is finished (stats plus the emptied-page set) before every unfix. | 3 |
| 1d | A held page cannot be stale | Only this thread holds the page latch. Nothing between deletes releases latches: no `pgbuf_unfix_all`, no callback, and the log append takes no page latch. The page-type check was done at the first fix through `oos_fix_page_if_oos`, and skipping it on later probes is sound because no one can deallocate or retype the page while the WRITE latch is held. | 3 |
| 2a | Bestspace cache and emptied-page set ordering | `oos_stats_add_bestspace` and `oos_reclaim_add_if_emptied` still run under the data-page latch (`finish_page` is called before every unfix). So the emptied-page set rule (add under the latch, drop under the latch, 1532) and the cache order "add before the deallocation evicts it after commit" (1775) are kept. A page is added to `emptied_vpids` at most once per hold, which matches the old "empties once per delete". | 3 |
| 2b | Header `best[]` is a non-logged hint | Duplicates of a page overwrite with the latest free space, which is the correct value. When more than 32 pages are pending, the smallest entry is dropped, but `best[]` has only 10 slots (`oos_file.hpp:174`), so the top 10 are kept. A busy header drops the whole batch (the old code dropped one update at a time). The number of `oos_stats_update_internal` calls is never more than in the old code. Stale or deallocated hints are caught on lookup by `OLD_PAGE_MAYBE_DEALLOCATED`, the page-type check, `file_is_vpid_in_file`, and the actual free space (689-735). | 3 |
| 3 | No new per-row superlinear cost | The dedup or replacement scan covers at most 32 entries per finished page, and the flush does at most 32×10 operations. One perf note (R3): chains of more than one chunk now take extra head-page WRITE fixes. | 3 |

### Candidate findings

**F1 — P3. The delayed header flush on `oos_delete_chain`'s error exits can `er_clear()` the error being returned.**
- **Location:** `oos_file.cpp:3805-3811` (`hdr_flusher` when the function owns the pending list) together with `oos_stats_flush_header_updates` at 1117-1124 (`er_clear ()` after the conditional header fix is refused).
- **Mechanism:** `hdr_flusher` runs on every return, including error returns. When the pending list is not empty and another thread holds the OOS header page, the refused fix is followed by `er_clear()`. That wipes the error the function is about to return. Any page-fix error left by `file_get_sticky_first_page` would also replace it.
- **Preconditions:**
  - The path is `oos_delete` → `oos_delete_chain` (the caller owns no pending list). Production callers are the single-ref branches: `oos_rv_reclaim_on_postpone` 4720 and `oos_reclaim_notified_chains` 4987.
  - The chain has two or more chunks. A tail chunk was deleted and left its page more than 30% free, so a header update is pending.
  - A later step fails: `ER_INTERRUPTED` on the next page fix, a latch or victim timeout, the FI or test injection, or an `spage_delete` failure.
  - At that moment another thread holds the header page. Every insert holds it for its whole page search (`oos_find_best_page` 3279).
- **Feasible schedule (vacuum worker W, inserter I):**
  1. W processes a 1-ref `RVOOS_NOTIFY_VACUUM` for a two-chunk chain. It deletes the tail on page X, and X's update is pending.
  2. Shutdown starts. W waits on the head page Y, and `pgbuf_timed_sleep` sets `ER_INTERRUPTED` (`page_buffer.c:8056`). `oos_delete_chain` returns `ER_INTERRUPTED`.
  3. The `hdr_flusher` succeeds in `file_get_sticky_first_page`, but its conditional fix of the header is refused because I holds the header in `oos_find_best_page`. It calls `er_clear()`.
  4. `oos_reclaim_notified_chains` returns `ER_INTERRUPTED` at 4989.
  5. `vacuum.c:3907` calls `vacuum_check_shutdown_interruption`, whose `ASSERT_ERROR()` (`vacuum.c:8477`) fails in a debug build.
  6. Postpone fail-stop and transient deferral are decided by the return code (4728-4734, 4997-5001), so a release build only loses the error stack. `er_set` had already written the original error to the log.
- **Why the PR introduces it:** the base updated the header right after each chunk delete, before any error was set (base `oos_file.cpp:3707`). The `er_clear` there could not wipe a pending error. The batch path is not affected, because it never owns the list, and its defer path sets a new error.
- **Impact:** an assertion failure in debug builds and in CI in a narrow shutdown race, and inconsistent error state for any stack-based consumer.
- **Suggested fix:** wrap the body of `oos_stats_flush_header_updates` in `er_stack_push()`/`er_stack_pop()`, as `oos_reclaim_fix_candidate` does at 1599. Or flush only on a NO_ERROR return. The same stack-push protection would cover `oos_stats_add_bestspace`'s `ER_OUT_OF_VIRTUAL_MEMORY` `er_set` (417) when `page_unfixer` or `release_held_page` finishes a page on an error exit. That case is rarer but has the same shape.
- **Evidence:** level 3 (complete path argument). Not executed.
- **Probe:** `/mnt/nvme/data-5/tmp/claude-1000/s/584703959690/scratchpad/probe_hdr_flush_er_clear.patch` adds `OosDeleteServerTest.ProbeFailedDeleteKeepsItsErrorWhenOosHeaderIsBusy` to `unit_tests/oos/test_oos_delete_server.cpp` (SERVER_MODE). A one-worker pool READ-latches the OOS sticky header page, and the test then calls `oos_delete` with `oos_test_fail_reclaim_after_chunk_deletes (1)` on a chain of `max_chunk+50` bytes.
  - `git apply --check -p1 <patch>` exited 0. That is the only probe result so far.
  - Expected at head: `PROBE header_held=1 oos_delete_rc=-2 er_errid_after=0`, then an EXPECT failure. `break_on_failure` makes that a trap and a non-zero exit.
  - Expected at base `e228a2a9d0`: `er_errid_after=-2`, and the test passes.
- **Replay (coordinator):**
  ```
  git apply -p1 /mnt/nvme/data-5/tmp/claude-1000/s/584703959690/scratchpad/probe_hdr_flush_er_clear.patch
  cmake --build build_preset_debug_gcc --target test_oos_delete_server
  ctest --test-dir build_preset_debug_gcc -R '^test_oos_delete_server$' --output-on-failure
  ```
  Then revert the patch. The SA_MODE `test_oos_reclaim` cannot reproduce this, because there are no cross-thread latches in SA_MODE.
- **Unresolved:** whether the coordinator considers the debug-only assertion P3 or test-only. I propose P3.

### Rejected hypotheses
- **Batch path or fast path deletes from the wrong chain, deletes twice, or leaks a chunk.** Rejected. Each delete re-checks the stamp, `chunk_index == 0` and a NULL next link while holding the WRITE latch until `spage_delete`. That is stronger than the old READ-then-WRITE window, which had a gap between the two latches. A duplicate ref on the held page probes as `SLOT_EMPTY` and is skipped. A chain with more than one chunk always goes to `oos_delete_chain`, which deletes the tail first and the head last. (Level 3.)
- **Same-page loop or batch holds a deallocated or retyped page.** Rejected by 1d.
- **The test failure counter is consumed differently.** Rejected. It is consumed once before each chunk delete, as before. The test `BatchIntentFailStopsAtExactChunkAndRerunFinishes` in the PR asserts this (not run by me).
- **Bad-alloc handling of the emptied-page list differs.** Rejected. After an out-of-memory error, the batch stops adding hints for the rest of the intent, whereas the old code re-armed per ref. This is harmless because the file's emptied-page set (1504) already holds every emptied page.
- **Restart recovery replays the batched deletes differently.** Rejected. The batch writes the same per-chunk redo-only records with the same page LSAs.
- **More than 32 pending updates loses a hint that matters.** Rejected. `best[]` has 10 slots, and the dropped entry is the smallest.

### Unverified risks (source only)
- **R1 — P3, benign. The delayed flush can put a deallocated page back into `best[]`.**
  - Schedule:
    1. Reclaimer R empties page P and adds it to the emptied-page set under P's latch, then releases P.
    2. A grower's sweep (`oos_try_reclaim_page_internal`) deallocates P and evicts P from `best[]` (1775-1796).
    3. R's flush at the end of the batch or function writes P back into `best[]`.
  - This undoes the step "Evict hints only AFTER the dealloc commit" (1771). The old code could not do this, because it updated the header while still holding P.
  - Impact is limited to one wasted conditional fix: lookups use `OLD_PAGE_MAYBE_DEALLOCATED` and evict on `ER_PB_BAD_PAGEID`, a non-OOS page type, or a page from another file (689-735).
  - Cheapest check: a SERVER_MODE test that runs `oos_test_reclaim_sweep_step` between a batched reclaim's release and its flush. This needs a hook, so I do not recommend it unless desired.
- **R2 — P3, hint quality (model only).** A refused header fix now drops up to 32 updates at once. Under heavy insert load the header is held for each insert's whole page search, so `best[]` refreshes less often. The bestspace cache is still updated per page (capacity 1000), so free space is not lost for good. Because the flush now holds no data page, a waiting or bounded fix of the header would not deadlock, which is an option if a measurement shows reuse getting worse. No benchmark was run.
- **R3 — P3 perf (code-derived, not measured).** A chain of N≥2 chunks now takes one extra head-page WRITE fix through `oos_delete` (the fast-path probe at 3818 before the READ collection). Through `delete_ref`, a ref on a page not already held takes two extra: 4578, then 3818. For N=2 that is 6 fixes instead of 4, plus a short WRITE latch that blocks readers of the head page. Fix direction: let `delete_ref` tell `oos_delete_chain` to skip the fast-path probe. Also, `local_hdr_updates` allocates on the heap once per `oos_delete` that frees more than 30% of a page; a fixed inline array would avoid that.
- **Cleanup, not a defect.** The direct header-fix branch of `oos_stats_record_delete` (1188-1218) is now unreachable, because every caller passes a pending list.

### Shared-question answer
Yes. Both the batch path and the fast path keep every validation and error outcome of `oos_delete` → `oos_delete_chain` → `oos_collect_chain_prefix` + `oos_fix_expected_chunk` that matters for a single-chunk head. The differences are in diagnostics and in when side effects run.

- **What `oos_delete` itself does (4089-4103):** an `oos_debug` "arguments" line, defaulting the emptied-page sink, and passing the outcome through. There are no perf stats, no explicit interrupt check, and no file or vfid validation. The batch defaults the sink once in its constructor (4500). That is equivalent: the sink is a thread-local set by RAII in caller frames and cannot change inside the loop. The outcome is passed through. Only the debug line is missing for batched refs.
- **Head checks in `oos_collect_chain_prefix` compared with the fast path and `delete_ref`:**
  - OOS page type through `oos_fix_page_if_oos`: done on the first fix. On a held page it is not repeated, which is sound under 1d.
  - Slot exists and length ≥ the 32-byte header: `oos_read_chunk_header_on_fixed_page`.
  - Stamp: checked.
  - `chunk_index == 0`: checked under the WRITE latch, giving the same `ER_HEAP_OOS_CORRUPTED_RECORD` before anything is modified. That keeps `oos_reclaim_skip_if_permanent` semantics.
  - The `max_chunks` bound: always met for one chunk, since it is at least 2.
  - The push of the chain vector, which can raise out-of-memory: not needed for one chunk.
- **Null head and FI:** a null head and an active `FI_TEST_OOS_RECLAIM_HEAD_FIX_TIMEOUT` both route to `oos_delete_chain`, giving the same `ER_HEAP_OOS_INVALID_ARGUMENT` and FI behavior.
- **Skip outcomes:** `PAGE_GONE`, `SLOT_EMPTY` and `STAMP_MISMATCH` give the same outcomes. In the batch the "delete no-op" debug line is missing, but the outcome is still counted for `heap_oos_diagnose_skipped_cleanup`.
- **Side effects:**
  - Log the delete, `spage_delete`, set the page dirty: same order.
  - Bestspace cache, emptied-page set and `emptied_vpids` updates: run once per hold, still under the latch.
  - Header `best[]` update: delayed until the end of the batch or function, after the data page is unfixed. This is what causes F1 (on the owned `oos_delete` path, not the batch path) and R1.
- **Interrupts:** a ref on an already-held page skips the interrupt check inside `pgbuf_fix`. The extra delay is bounded and harmless.

### Coverage and budget
- **Coverage: complete** for the assigned path and invariants 1-3. F1 needs the coordinator to replay the probe to go beyond source-only evidence.
- **Budget:** within allowance. No build, install or test runs, and no agents spawned. Commands run: `git rev-parse`, `git diff`/`git show` (read-only), `grep`/`sed`, and `git apply --check` (exit 0).
