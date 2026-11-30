# Reviewer report: Systems and Concurrency (opus)

Saved by the coordinator from the subagent's final text. Usage: about 118.6k subagent tokens, 48 tool uses, about 289 s.

I found no defect at P0, P1 or P2. The change propagates errors correctly, leaves no page latched and no sysop open, and its test hook is guarded consistently. I have two P3 notes: one behavior change under zero-wait lock timeouts, and one corner case where an error code comes back with an empty error area. All evidence is from reading source (level 2–3). As instructed, I built nothing and ran no tests, so nothing here has execution evidence.

## Pinned identity
- `git rev-parse HEAD` = 9316071c5f5542cdf93fa517376aa26d1d28f99e; merge-base = 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5; worktree clean. Patch read: 255 lines.
- Line numbers below are at HEAD unless marked "base".

## Inspected paths
- `src/storage/oos_file.cpp`: statics 173–223, `oos_get_header_stats_ptr` 508–518, `oos_stats_find_page_in_bestspace` 594–797, `oos_stats_sync_bestspace` 862–960, `oos_create_file_internal` 1143–1236, `oos_alloc_page_with_reclaim` 2090–2131, `oos_prepend_header`, `oos_cleanup_insert_publication_state_on_error` 2174, `oos_insert` 2187–2243, `oos_insert_single_page_batch` 2246–2308, `oos_insert_many` 2311–2420, `oos_insert_across_pages` 2442–2543, `oos_insert_within_page` 2611–2647, `oos_file_alloc_new` 3145–3172, the new fix-header helper and `oos_find_best_page` 3177–3350, `oos_rv_undo_insert` 4586, bridge and test block 4812–5104
- `src/storage/oos_file.hpp`: guard 302–358
- `src/storage/file_manager.c`: `file_get_sticky_first_page` 5771–5804; `file_create` `RVFL_DESTROY` logical undo 3863
- `src/base/error_manager.h`: 186–198 and 258–273; `src/base/error_manager.c`: 1480, 1584–1587
- `src/storage/page_buffer.c`: interrupt sets 2357 and 8022; timed-sleep errors 7975–8135; `pgbuf_find_current_wait_msecs` 18073
- `src/storage/heap_file.c`: 14513–14610 (`heap_oos_find_vfid_internal`), 14830–14880, 15625–15631
- `src/storage/heap_oos.cpp`: 284–291 and 920–941
- `src/transaction/locator_sr.c`: 7220–7240 and 9757–9811
- `src/storage/bestspace.cpp`: 740–770
- `msg/en_US.utf8/cubrid.msg`: entries for -836, -4, -1 and -1398

## Invariants checked and safety facts

**F1. A nullptr from `oos_find_best_page` always becomes a non-zero return code.** (Level 3)
- Both direct callers convert it with `ASSERT_ERROR_AND_SET (err)`:
  - `oos_insert_single_page_batch`, oos_file.cpp:2253–2258
  - `oos_insert_within_page`, 2625–2630
- That macro (error_manager.h:263–273) forces `ER_FAILED` when `er_errid()==NO_ERROR`.
- `oos_insert_across_pages` (2505–2516) reaches the function only through `oos_insert_within_page` and returns `error_code`.
- `oos_insert` (2213–2216) and `oos_insert_many` (2402–2405) return `err`.
- `heap_oos_insert_serialized_values` returns `S_ERROR` (heap_oos.cpp:938–941). `heap_attrinfo_insert_to_oos` maps that to `S_ERROR` (heap_file.c:14871–14876), and `heap_attrinfo_transform_to_disk_internal` returns `S_ERROR` (15628–15631).
- Two callers re-derive the code safely:
  - heap_oos.cpp:290: `er_errid () == NO_ERROR ? ER_FAILED : er_errid ()`
  - the replication applier, locator_sr.c:7230–7239, sets `ER_HA_GENERIC_ERROR` when `er_errid()` is empty
- No caller treats nullptr as a "retry" or "grow" sentinel: grep shows only these two call sites plus the unit-test bridge.

**F2. No latch is held after an error return.** (Level 3)
- The helper (3187–3222) sets `hdr_page` and `oos_hdr` to NULL on entry. Its paths:
  - Fix failure leaves `hdr_page` NULL.
  - A missing stats record calls `pgbuf_unfix_and_init` before returning.
  - The test-hook path returns before any fix.
- In `oos_find_best_page`:
  - **First call (3249):** no page held.
  - **`OOS_FINDSPACE_ERROR` (3270–3275):** unfixes `hdr_page`. `found_page` is NULL on every non-FOUND path, because failed fixes return NULL and the other paths call `pgbuf_unfix_and_init` (oos_file.cpp:687–776).
  - **Re-fix (3303–3315):** `hdr_page` was already unfixed and set to NULL, and `oos_hdr` set to NULL, before the sync. On helper failure nothing is held, so there is no double unfix.
  - **Re-fix success:** fresh `hdr_page`/`oos_hdr`, then `try_find++` and the loop re-runs with the new `oos_hdr->estimates.best`. The loop continues correctly.
- Every loop exit by `break` holds `hdr_page`, so `pgbuf_unfix_and_init_after_check` at 3335 is balanced.

**F3. No sysop or partial state comes from the new paths.** (Level 3)
- The new early returns run before any page write and open no sysop. `oos_file_alloc_new` pairs its own sysop start and abort (3155–3164) and is not reached on these paths.
- In a batch, the failure comes before the first `oos_insert_record_in_fixed_page`, so nothing is published from that batch.
- OIDs published by earlier batches or values are cleared by the `scope_exit` running `oos_cleanup_insert_publication_state_on_error` (2199–2202, 2335–2338).
- Chunks already written by an `oos_insert_across_pages` chain are undoable `RVOOS_INSERT` records. The existing contract (2512–2515) says the caller must abort. The heap stub is never built because `heap_attrinfo_insert_to_oos` fails before the record transform, so no committed row can reference a partial chain.
- This error class is not new: the base already returned nullptr mid-chain for `ER_INTERRUPTED` at the re-fix and for allocation failures.

**F4. `file_get_sticky_first_page` returns an error for a NULL sticky page.** (Level 2)
- file_manager.c:5795–5800: `assert_release (false); pgbuf_unfix; return ER_FAILED;`
- In debug builds this aborts. In release builds `assert_release` uses `ER_NOTIFICATION_SEVERITY` (error_manager.h:189–190), and notification severity clears the error area (error_manager.c:1584–1587). So release returns `ER_FAILED` with `er_errid()==NO_ERROR` (see C2).

**F5. A committed OOS file always has a stats record.** (Level 2)
- `oos_create_file_internal` allocates the sticky page and inserts the slot-0 stats record inside one sysop (1170–1229).
- The only production creator, `heap_oos_find_vfid_internal` (heap_file.c:14559–14588), wraps file creation, TDE setup and publication of `heap_hdr->oos_vfid` in one more sysop, and aborts that sysop on any failure.
- OOS is a new storage format, so no older-version files can lack the record.
- The synthetic-owner overload (oos_file.cpp:1254–1269) is unit-test only and calls the same internal function.

**F6. Removing the three `assert (false)` calls masks nothing.** (Level 2)
- At each site (1158–1164, 2142–2149, 3156–3164), `assert_release_error (er_errid () != NO_ERROR)` remains.
- In debug that is `assert (e)` (error_manager.h:197), so a missing `er_set` still aborts. In release it sets `ER_FAILED_ASSERTION` with error severity.
- The removed asserts fired on legitimate runtime errors: `file_create`/`file_alloc` failing on disk full or interrupt, and allocation failing on OOM.
- In `oos_file_alloc_new`, the `page == NULL && NO_ERROR` programming error is still caught by `assert_release_error`.

**F7. The test hook is consistent.** (Level 2)
- The static is defined at oos_file.cpp:201 inside `#if defined(CUBRID_UNIT_TEST_ENABLED)` (173–223).
- The setter at about 4988 is inside the 4812–5104 guard.
- The declaration at oos_file.hpp:337 is inside the 302–358 guard.
- The hook code is inside 3195–3208.
- No non-unit-test build references the setter or the static.
- `er_set` argument counts match the message catalog:

| Error | Code | Catalog text | Args in catalog | Args in hook |
|---|---|---|---|---|
| `ER_PAGE_LATCH_TIMEDOUT` | 836 | "LATCH ON PAGE(%1$d\|%2$d) TIMEDOUT" | 2 | 2 (`volid` as a promoted short, `pageid` as int) |
| `ER_INTERRUPTED` | 4 | "Has been interrupted." | 0 | 0 |
| `ER_GENERIC_ERROR` | 1 | "Internal system failure…" | 0 | 0 |
| `ER_HEAP_OOS_CORRUPTED_RECORD` | 1398 | — | 0 | 0 |

- The hook's 2-argument `ER_PAGE_LATCH_TIMEDOUT` matches page_buffer.c:8071 and fault_injection.c:575.
- The hook fires only on the first header fix, not the re-fix after sync. That is acceptable for the tests but leaves the re-fix path untested.

## Shared challenge (Q6), answered independently
- **Partially inserted OOS value committed: no.**
  - Safety fact: the error reaches the heap insert as `S_ERROR` before the heap stub is built (heap_file.c:15625–15631; heap_oos.cpp:938–941), and the chunks already written carry undo records.
  - A partial chain can survive only if an upper caller ignores a non-zero error and commits. Even then the result is unreachable orphan chunks (wasted space), not a visible partial value.
  - This error class already existed in the base (re-fix `ER_INTERRUPTED`, `file_alloc` failure).
- **Caller returns NO_ERROR despite failure: no, for the return code.**
  - Safety fact: `ASSERT_ERROR_AND_SET` at 2256 and 2628 (error_manager.h:263–273) makes the code non-zero.
  - Exception: on the `file_get_sticky_first_page` NULL-sticky path in a release build, `er_errid()` is empty while the code is `ER_FAILED` (C2). Upper layers that rebuild the code from `er_errid()` only (I did not find one on the main insert path, and heap_oos.cpp:290 and locator_sr.c:7232 do it safely) would see `NO_ERROR`. F5 makes this path unreachable for a committed OOS file.
- The PR fixes the opposite problem: in the base, a failed initial header fix (for example `ER_INTERRUPTED` or `ER_LK_PAGE_TIMEOUT`) fell into `oos_alloc_page_with_reclaim` with the error still set (base `oos_find_best_page`, from `git show 7bfcaf7c8c:src/storage/oos_file.cpp`). The INSERT could then succeed with a stale error left in the error area.

## Commands run (outputs summarized inline)
- `git rev-parse HEAD; git merge-base HEAD 7bfcaf7c8c` → the pinned SHAs above; status clean
- `grep -n "CUBRID_UNIT_TEST_ENABLED|^#if|^#endif" src/storage/oos_file.cpp src/storage/oos_file.hpp` → guard ranges as listed in F7
- `grep -nE "^(836|4|1|1398) " msg/en_US.utf8/cubrid.msg` → 909: `836 LATCH ON PAGE(%1$d|%2$d) TIMEDOUT`; 76: `4 Has been interrupted.`; 1519: `1398 Internal error: out-of-row storage record metadata…`
- `grep -rn "oos_create_file (" src` → only heap_file.c:14563
- `grep -rn "oos_insert (|oos_insert_many (" src` → locator_sr.c:7230 and heap_oos.cpp:938
- `grep -rn ER_PAGE_LATCH_TIMEDOUT src` → page_buffer.c:8071 and 8105, fault_injection.c:575, all with 2 arguments
- I ran nothing that executes the code; no build or test, per instructions.

## Candidate findings

**C1. Zero-wait sessions now get latch-contention errors from the OOS stats header.**
- Proposed priority: **P3**. Behavior change, possibly intended. Execution evidence: none (source only, level 3).
- Location: oos_file.cpp:3218 (unconditional WRITE fix of the header in the helper), reached from 3249.
- How it happens:
  - `pgbuf_find_current_wait_msecs` returns `tdes->wait_msecs` (page_buffer.c:18089–18093). With `LK_ZERO_WAIT`, for example from `SET TRANSACTION LOCK TIMEOUT 0`, any wait on the latch fails at once with `ER_LK_PAGE_TIMEOUT` (page_buffer.c:7987–7990, 8112–8135).
  - Every OOS insert takes this per-file header page WRITE latch, so two concurrent OOS inserts into the same class from a zero-wait session will contend often.
  - Base: the INSERT grew the file and succeeded (bloat, with the stale error left set). Head: the INSERT fails with `ER_LK_PAGE_TIMEOUT`.
- This is consistent with zero-wait semantics. However, heap bestspace treats `ER_LK_PAGE_TIMEOUT` on its pages as benign contention (bestspace.cpp:747–756).
- The test name uses `ER_PAGE_LATCH_TIMEDOUT` (the infinite or >0 wait case, after `pgbuf_latch_timeout_msecs`), not the zero-wait `ER_LK_PAGE_TIMEOUT`.
- Question for the author: is failing the INSERT under zero-wait header contention intended? Cheapest decisive check: a unit test with two threads, one holding the header WRITE latch and the other inserting with `logtb_set_thread_wait_msecs (LK_ZERO_WAIT)`, comparing base and head.

**C2. NULL sticky page in release builds: error code returned with an empty error area.**
- Proposed priority: **P3**. Low impact, reachability argued unreachable. Execution evidence: none (level 3).
- Location: oos_file.cpp:3238–3244. `ASSERT_ERROR ()` is debug-only, and in release the callee has cleared the error area (F4).
- Callers still get `ER_FAILED` (F1). This only matters for diagnostics and for upper layers that rely on `er_errid()`.
- Possible fix: `er_set (… ER_HEAP_OOS_CORRUPTED_RECORD, 0)` when `err != NO_ERROR && er_errid () == NO_ERROR`, matching the stats-missing branch.

## Rejected hypotheses
- **Double unfix or leaked header at the re-fix:** rejected (F2). `hdr_page` is set to NULL before the sync, and the helper sets it to NULL or unfixes it on every failure.
- **`found_page` leaked when the re-fix fails:** rejected. `found_page` is non-NULL only on FOUND, which breaks out of the loop before the sync branch.
- **Spurious `ER_HEAP_OOS_CORRUPTED_RECORD` on a legitimate file:** rejected for committed files (F5).
  - One window exists: transaction T1 lazily creates the file (heap_file.c:14559–14588, `log_sysop_commit`, so its records remain undoable by T1) and then aborts. Rollback undoes `RVHF_STATS`, then the header `RVOOS_INSERT` (`oos_rv_undo_insert` 4586), then `RVFL_DESTROY` (file_manager.c:3863). A concurrent T2 that read `oos_vfid` before that rollback could see the header without its record.
  - This hazard predates the PR and matches `heap_ovf_find_vfid`. The base hit `assert(false)` in `oos_get_header_stats_ptr` (512–514) in debug and grew a file about to be destroyed in release. The head returns an error, which is no worse. I am reporting it separately as an unrelated old risk, not caused by this PR.
- **Test-hook ODR or link mismatch in non-unit-test builds:** rejected (F7).
- **Wrong `er_set` argument counts:** rejected (F7).
- **The stale error after `oos_stats_sync_bestspace` (ignored with `(void)`):** rejected. The sync clears every error it meets (`er_clear` at 880 and 933).
- **`pgbuf_fix` returning NULL with `NO_ERROR` on interrupt (the `case NO_ERROR: /* interrupt */` at page_buffer.c:2144):** that is a retry helper. Every pgbuf interrupt path sets `ER_INTERRUPTED` (2359, 5251, 5372, 6034, 8022). Even if one did not, `ASSERT_ERROR_AND_SET` in the helper yields `ER_FAILED`.

## Unresolved questions
1. Is C1, a hard failure under zero-wait contention on the OOS header, an intended behavior change? It is worth a short note in the PR description.
2. The re-fix failure path (3311) is not exercised by the new tests. The hook fires only on the first fix.
3. I did not trace every upper INSERT layer above `heap_attrinfo_transform_to_disk_internal` to see how it maps `S_ERROR` to an error code. This matters only for C2.

## Coverage
**Partial.** All six questions are answered from source at evidence level 2–3, with no execution evidence, because building and running tests were out of scope. The material safety facts F1–F3 are unproven by execution. The cheapest decisive check is to run the three new `OosGrowthSweepTest.HeaderFix*` tests in a unit-test build, plus the zero-wait contention test proposed under C1. Budget: about 40 tool calls, slightly over target.
