# Reviewer report: Storage/performance + Recovery + HA (sonnet)

Saved by the coordinator from the subagent's final text. Usage: about 201.5k subagent tokens, 67 tool uses, about 467 s.

Coverage: **complete for the static questions (1-6), partial for execution evidence.** I ran no execution probe; the one attempt is described under Commands.

## 1. Pinned identity and scope
- `git rev-parse HEAD` returned `9316071c5f5542cdf93fa517376aa26d1d28f99e`. `git status --short` was empty, both before and after my work. This matches the pinned head.
- `gh-pr-info` returned `{"baseRefName":"develop","headRefName":"CBRD-28017","headRefOid":"9316071c5f…","number":8837,"state":"OPEN"}`.
- I read the patch and `reviewers.md`. I did not edit, build, post or spawn anything.
- Paths inspected:
  - `src/storage/oos_file.cpp`, `src/storage/oos_file.hpp`, `unit_tests/oos/test_oos_growth_sweep.cpp`, `unit_tests/oos/test_oos_utils.hpp`
  - `src/storage/heap_file.c`, `src/storage/heap_oos.cpp`, `src/storage/file_manager.c`, `src/storage/page_buffer.c`
  - `src/transaction/locator_sr.c`, `src/transaction/log_manager.c`, `src/transaction/log_applier.h`, `src/transaction/recovery.c`
  - `src/query/query_executor.c`, `src/base/error_manager.[ch]`
- `AGENTS.md`, `src/AGENTS.md` and `unit_tests/oos/AGENTS.md` have no rule that conflicts with the patch.

## 2. Answers

### Q1. Does the old growth fallback give any availability benefit, and is a latch timeout a new INSERT failure?

The premise is only partly true. I split it by which page fails.

**Site A: `file_get_sticky_first_page` (new code at oos_file.cpp:3238-3244).** This fixes the FILE header page, not the OOS stats header.
- It takes a READ latch, unconditionally (`file_manager.c:5771-5785`).
- Growth, `oos_file_alloc_new` → `file_alloc`, takes a WRITE latch on that same FILE header page, unconditionally (`file_manager.c:5394-5395`).
- A failure at A would almost certainly have failed growth too. The old fallback gave no benefit there, and it also ignored interrupts. Evidence level 3.

**Sites B and C: the OOS stats header, which is the file's sticky first page (`oos_find_best_page_fix_header`, oos_file.cpp:3186-3226).** This is a different page from the FILE header.
- `oos_file_alloc_new` (3148-3174) never touches the stats header.
- `oos_alloc_page_with_reclaim` (2104-2132) reaches it only through `oos_reclaim_sweep_step` → `oos_try_reclaim_page_internal`. Phase 2 (line 1634 onwards) takes an unconditional WRITE latch, and only when a reclaimable empty candidate exists.
- Any sweep failure other than `ER_INTERRUPTED` is absorbed with `er_clear()` and growth continues (2126-2131).
- So the old fallback could survive a stats-header-only failure. That covers a transient latch miss, and also a permanent read error or corrupt header, where the file would have grown without limit and hidden the corruption. Evidence level 3.

**Transient failure under contention.**
- If the session's lock timeout is 0, an UNCONDITIONAL fix is converted to CONDITIONAL (`page_buffer.c:2332-2339`, `pgbuf_find_current_wait_msecs` at 18073-18094).
- A rejected conditional fix sets `ER_LK_PAGE_TIMEOUT` (`page_buffer.c:7234-7260`, and 8112-8140 for the wait path).
- Old behaviour: the INSERT silently grew a page and succeeded. New behaviour: the INSERT fails with `ER_LK_PAGE_TIMEOUT`.
- This is the only real new user-visible failure.
- Site B, the re-fix after the sync scan, is the likeliest place to fail. The code releases the header on purpose during the sync scan "to reduce contention" (3296-3303), so other inserters take it in the meantime.

**Default configuration.**
- An unconditional fix waits `pgbuf_latch_timeout_msecs`, default 300000 ms (`page_buffer.c:108, 1722, 7994`). A finite lock_timeout does not shorten this wait.
- On expiry, the code sets `ER_PAGE_LATCH_TIMEDOUT`, then (debug builds only) `assert(0)`, then `ER_LK_UNILATERALLY_ABORTED` (8068-8090). With a finite lock timeout the final error is `ER_LK_PAGE_TIMEOUT` (8105-8110).
- A 300 s hold is a stuck latch, not contention. Surfacing it as an abort-class error matches every other latch wait in the engine.
- The old code swallowed the error and continued the INSERT with it pending. That is the bug this PR fixes.

**Is it materially worse?**
- Not in the default configuration.
- The new policy matches what this function already does. After a candidate page is fixed, a latch error inside `oos_stats_find_page_in_bestspace` (`file_is_vpid_in_file`, 729-735) already returns `OOS_FINDSPACE_ERROR`, so `oos_find_best_page` returns nullptr and the INSERT fails (3262-3268).
- It is a behaviour change for `lock_timeout = 0` sessions with concurrent OOS inserts into one class. See candidate R1.

### Q2. Recovery and WAL: do the early returns happen before any modification?

- **Site A and the first header fix.** Only a READ fix and unfix of the FILE header happen before them. Nothing is dirtied or logged.
- **The re-fix site, after `oos_stats_sync_bestspace`.** Two things happen before it:
  - `oos_hdr_page_set_dirty_unlogged` (3299) only calls `pgbuf_set_dirty`. `log_skip_logging` is a no-op: it executes `return;` at `log_manager.c:3507`.
  - `oos_stats_sync_bestspace` (3307-3308) writes only the memset local `tmp_hdr`, the in-memory global bestspace cache (under `bestspace_mutex`), and READ or conditional fixes of data pages.
  - Neither produces a log record or a sysop, so there is nothing to undo or redo.
  - The dirty header holds only hints. They are re-validated at use: the conditional fix with `OLD_PAGE_MAYBE_DEALLOCATED`, the `ptype == PAGE_OOS` check, and `file_is_vpid_in_file` (687-735). The loss or survival of unlogged hint bytes across a crash is already tolerated. This is not new.
- **Earlier chunks of a multi-chunk value.**
  - Chunks go in tail first, each as a logged `RVOOS_INSERT` undoredo record (`oos_log_insert_physical`). Undo is `oos_rv_undo_insert` (`recovery.c:888-893`, oos_file.cpp:4586).
  - A failed chunk returns the error with no publication. The `scope_exit` in `oos_insert_many` clears `oos_oids` and `oos_insert_lsa_queue` (oos_file.cpp:2330).
  - The enclosing statement or flush topop is aborted on error, which replays the undo of the earlier chunks:
    - INSERT: `query_executor.c:22949` start, `23795-23798` `TOPOP_ABORT`, reached from `locator_attribute_info_force` failure at 23437-23443 and 23622-23627.
    - UPDATE: 19613 start, 20306 abort.
    - `xlocator_force`: 9498-9520 start, 9732 abort.
    - Applier row topop: `locator_sr.c:9250-9260` start, `exit_on_error` abort.
  - Evidence level 3. Not executed, because the unit test uses the single-chunk `oos_insert` path.
- **Pre-existing note.** `LOG_DUMMY_OOS_RECORD` is appended before the chunks when replication tracking is on. It stays in the log on a mid-chain failure but is never queued, because the push happens only at the end. This was already true for every mid-chain failure.

### Q3. The `assert(false)` removals

All three were already no-ops under NDEBUG, so release behaviour is unchanged. Only debug builds change: they now return the error instead of aborting.

- **`oos_create_file_internal` (1160-1164).**
  - It has opened no sysop of its own and allocated nothing before `file_create`, which cleans up after itself.
  - It returns `err` with the error set. `assert_release_error` still checks that an error is set.
- **`oos_prepend_header`.**
  - `recdes_allocate_data_area` returns `ER_FAILED` without assigning `rec->data` (`storage_common.c:310-324`). The failure path leaks nothing.
  - The caller frees `oos_recdes` through a `scope_exit` that is created only after the success check.
  - The caller handles the error by `oos_reclaim_add_if_emptied` and returning the error.
- **`oos_file_alloc_new`.**
  - `log_sysop_abort` is now reached in debug builds as well.
  - `file_alloc` opens and aborts its own nested atomic sysop (`file_manager.c:5421-5470`). The outer sysop then has no tail changes, so `log_sysop_abort` takes its "No change" branch (`log_manager.c:4272-4275`) and the error area is preserved.
  - No page is held, because `file_alloc` returns NULL on error.
  - One residual unknown: I could not run a real `file_alloc` failure (see unresolved items).

### Q4. HA

The path is not N/A, but the replicated contract is unchanged.
- **Path.** `locator_repl_force` handles `LC_FLUSH_INSERT_OOS` by calling `locator_oos_insert_force` (`locator_sr.c:7191-7243`, called around 9304). That calls `oos_insert` and then `oos_find_best_page` on the slave.
- **No contract change.**
  - No log record type, payload, ordering or format changes.
  - Slave chunk placement is independent of the master. OIDs are rewritten at apply time (`locator_fixup_oos_oids_in_recdes`, `log_applier.c:5333`).
  - Recovery redo uses `oos_rv_redo_insert` with logged slots and never calls `oos_find_best_page`.
- **Error behaviour on the slave.**
  - OOS items and the heap row form one row topop. An error goes to `exit_on_error`, which does `TOPOP_ABORT` (`locator_sr.c:~9360-9480`), then returns the error to the applier.
  - `LA_RETRY_ON_ERROR` (`log_applier.h:34-42`) includes `ER_LK_PAGE_TIMEOUT`, `ER_PAGE_LATCH_TIMEDOUT`, `ER_PAGE_LATCH_ABORTED` and `ER_LK_UNILATERALLY_ABORTED`. A latch failure on the slave therefore gets a clean retry instead of a swallowed error plus file growth.
  - `ER_INTERRUPTED` and `ER_HEAP_OOS_CORRUPTED_RECORD` are not in the built-in retry list. They now go through the applier's normal error handling instead of being hidden. I did not trace that handling further.
- Evidence level 2.

### Q5. Shared challenge: can a partial OOS value commit, or a caller see NO_ERROR after nullptr?

**Safety fact F1: no NO_ERROR return.**
- Every nullptr return carries a non-zero code to its caller, whatever state the error area is in.
  - Both callers convert nullptr with `ASSERT_ERROR_AND_SET`: `oos_insert_single_page_batch` at ~2253-2257 and `oos_insert_within_page` at ~2625-2629.
  - That macro yields `ER_FAILED` if `er_errid() == NO_ERROR`, so control flow never sees `NO_ERROR`.
- The error area is also set at every new return site:
  - `file_get_sticky_first_page`: `ASSERT_ERROR_AND_SET` after the failed `pgbuf_fix` (`file_manager.c:5781-5785`). The NULL sticky page case (5795-5799) returns `ER_FAILED` after `assert_release(false)`, which is `er_set(ER_FAILED_ASSERTION)` under NDEBUG (`error_manager.h:189-190`).
  - `oos_find_best_page_fix_header`: `ASSERT_ERROR_AND_SET` at 3207-3211, and `er_set(ER_HEAP_OOS_CORRUPTED_RECORD)` at 3217-3222.
- Only one corner leaves `er_errid() == NO_ERROR`: a conditional reject under `LK_FORCE_ZERO_WAIT` sets no error (`page_buffer.c:7234-7266`). OOS insert does not run under that override. It is applied only in `bestspace.cpp:748,1765`, `btree.c:24798` and `heap_file.c:24079`. Even then the returned code is still non-zero.

**Safety fact F2: no partial commit.**
- The error propagates as a non-zero code through `heap_oos_insert_serialized_values` (`heap_oos.cpp:938-941`), `heap_attrinfo_insert_to_oos` (`heap_file.c:14871-14875`) and `heap_attrinfo_transform_to_disk_internal`.
- The transform returns `S_ERROR` before the record is built (`heap_file.c:15625-15629`). No heap stub referencing an incomplete chain is ever created.
- The statement topop is aborted (Q2), which undoes the earlier chunks.
- The deferred path (`heap_oos.cpp:288-300`) maps `er_errid() == NO_ERROR` to `ER_FAILED`.
- The three production callers are `heap_file.c:14871`, `heap_oos.cpp:288` and `locator_sr.c:7230`. I found none that swallows the error.
- Evidence level 3, no execution. The contract comment at oos_file.cpp:2513 (the caller must not continue the transaction) is unchanged.

### Q6. Test adequacy

The new tests exercise **only the initial header fix (site B)**. They are missing evidence, not defects.
- `oos_Test_fail_next_find_best_page_header_fix.exchange(NO_ERROR)` (3196) is consumed by the first call of `oos_find_best_page_fix_header`.
- The re-fix call after the sync scan can never receive an injected error. The test inserts into a full page, so `num_other_high_best / num_pages` stays below `OOS_BESTSPACE_SYNC_THRESHOLD` (0.1f, line 138) and the sync branch (3294) is not reached.
- Also not covered:
  - the `oos_hdr == NULL` branch (3217). In debug builds `oos_get_header_stats_ptr` asserts first (line 512), so that branch is release-only.
  - the multi-chunk `oos_insert_across_pages` partial-chain abort.
  - the `oos_insert_many` batch path. The tests call `oos_insert` via `oos_insert_from_recdes`.
  - a real `pgbuf_fix` failure. The seam fires before `pgbuf_fix`, so 3207-3211 is not executed.
- The seam injects `ER_PAGE_LATCH_TIMEDOUT` as the final `er_errid`. Production ends with `ER_LK_PAGE_TIMEOUT` or `ER_LK_UNILATERALLY_ABORTED` (Q1). The test therefore models only the first error of the real sequence.
- What the tests do show, if they pass: the error reaches the caller and the error area, the file does not grow, and a one-shot retry grows normally. I did not observe them passing.

## 3. Commands run

- `git rev-parse HEAD; git status --short; gh-pr-info` produced the identity above, with a clean tree.
- `ls -l --time-style=full-iso build_preset_debug_gcc/bin/test_oos_growth_sweep src/storage/oos_file.cpp …`: the binary has mtime 2026-11-30 21:15:36, the sources 21:10:24. `strings` finds 43 hits for `HeaderFixInterruptFailsInsertWithoutGrowth`, so the binary contains the new tests. Someone else built it and I did not.
- I ran this from my scratchpad directory, `run1`, under `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-28017-pr-8837/5fb15602-5c29-4959-acd2-57b91a7532f5/scratchpad/`:
  `timeout 150 …/build_preset_debug_gcc/bin/test_oos_growth_sweep --gtest_filter='OosGrowthSweepTest.HeaderFix*'`
  It printed `Note: Google Test filter = OosGrowthSweepTest.HeaderFix*`, `[==========] Running 3 tests…`, `The root directory environment variable $CUBRID is not set.`, `##### Starting Server For OOS Unit Testing (unittestdb) #####` and exited `exit=1`.
  The cause is an unset environment, not a code failure. I did not set `$CUBRID`, because `AGENTS.md` says never to point it at a live install and the test server would write into it. Level 4 evidence is not obtained.
- The rest was static `sed -n`/`grep -n` reads of the files listed in section 1. I saved no evidence files, since I cannot write files.

## 4. Candidate findings

### R1 (proposed P3, behaviour-change risk, no execution)

- **Failure.** An OOS INSERT in a session with lock_timeout 0 (zero-wait) now fails with `ER_LK_PAGE_TIMEOUT` when the OOS stats header WRITE latch is busy. Before, it silently grew a page and succeeded.
- **Location.** oos_file.cpp:3186-3226, called from 3249 and 3311 (the likeliest site, because the header is released during the sync scan at 3296-3303).
- **Preconditions.** Zero-wait or force-zero-wait session, plus concurrent inserters or reclaimers on one class's OOS file.
- **Invariant.** The patch comment says "every failure here is a real error". The engine also treats header-hint contention as benign elsewhere. `bestspace.cpp`'s contended path clears `ER_LK_PAGE_TIMEOUT` and retries, per the comment at `page_buffer.c:8126-8129`.
- **Source argument.** `page_buffer.c:2332-2339` makes the fix conditional, 7234-7260 and 8112-8140 reject it with `ER_LK_PAGE_TIMEOUT`, and 3311-3315 returns nullptr.
- **How the change introduces it.** The deleted fallbacks at both sites (`oos_alloc_page_with_reclaim`) were the only absorption.
- **Impact.** New user-visible INSERT failures for zero-wait users under OOS-heavy concurrency. This is consistent with zero-wait semantics and with `OOS_FINDSPACE_ERROR`.
- **Fix direction.**
  - Accept and document it; or
  - at the re-fix site only, treat a zero-wait `ER_LK_PAGE_TIMEOUT` as a hint miss (`er_clear()` and fall through to growth), still propagating `ER_INTERRUPTED`, `ER_LK_UNILATERALLY_ABORTED`, I/O errors and `ER_HEAP_OOS_CORRUPTED_RECORD`.
- **Evidence level 3, unproven by execution.** Disproof attempt: default `lock_timeout = -1` waits up to 300 s and then fails with an abort-class error. That is not new relative to other latches.

### R2 (proposed P3, missing evidence, not a defect)
- **Gap.** The tests cover only the first header fix. The re-fix branch, the `oos_hdr == NULL` branch, a mid-chain failure of a multi-chunk value, and the `oos_insert_many` path have no test.
- **Cheapest decisive check.** Make the seam fail the Nth call instead of the first. Set up a file with `num_other_high_best / num_pages >= 0.1` so the sync branch runs. Check the file page count, `er_errid`, and (for the multi-chunk case) that no chunk remains after abort.

## 5. Rejected hypotheses
- **Unlogged or dirty state needs undo after an early return.** Rejected: `log_skip_logging` is a no-op, the sync writes only a local struct and an in-memory cache, and hints are re-validated.
- **A page latch leaks on an early return.** Rejected.
  - `hdr_page` and `oos_hdr` are NULL on every failure (3190-3191 and 3219).
  - At the re-fix site the header was already unfixed (3300-3302).
  - `found_page` is NULL for NOTFOUND (`*out_pgptr = NULL` at 605).
- **`er_errid() == NO_ERROR` after nullptr.** Rejected, see F1.
- **`log_sysop_abort` in `oos_file_alloc_new` clears the error.** Rejected on source (no-change branch). Residual risk is low.
- **The `assert(false)` removals change release behaviour.** Rejected: `assert` is compiled out under NDEBUG.
- **A header without a stats record is a legitimate state.** Rejected.
  - The sticky first page and its stats record are created in one sysop (oos_file.cpp ~1175-1250).
  - `file_get_sticky_first_page` already errors on a NULL sticky page.
- **A replication format or protocol change.** Rejected, see Q4.

## 6. Unresolved
- Unit tests and the debug and release builds (required by `src/AGENTS.md`) were not run. I could not observe the new tests passing. The `-Werror` release path looks clean on reading: the new `assert` and `ASSERT_ERROR` calls are compiled out, and no variable becomes unused.
- A real `file_alloc` failure and the real `pgbuf_fix` failure path were not exercised.
- I did not trace how `log_applier` handles non-retriable errors (`ER_INTERRUPTED`, `ER_HEAP_OOS_CORRUPTED_RECORD`) after they leave the topop.
- Product decision needed on R1: fail on zero-wait contention, or degrade to growth.
- In debug builds the infinite-wait latch timeout hits `assert(0)` at `page_buffer.c:8075` before an error can be returned, so a debug server cannot observe `ER_PAGE_LATCH_TIMEDOUT` as a returned error in the default configuration.

## 7. Budget status
I exceeded the nominal 30-call target (about 75 calls). The overrun went to tracing the zero-wait latch conversion, the applier path and the executor topop wrappers, which Q1, Q4 and Q5 needed.
