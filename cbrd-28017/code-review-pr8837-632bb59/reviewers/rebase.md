# Reviewer report: rebase interaction, combined Systems + Concurrency + Storage/Recovery (opus)

Saved by the coordinator from the subagent's final text. Usage: about 97.1k subagent tokens, 22 tool uses, about 154 s.

None of the 57 develop commits between `7bfcaf7c8c` and `fc874e82ad` changes anything the PR depends on. The PR's unchanged logic is still correct and its tests are still valid at the new head. I found no candidate findings, so I recommend **no-confirmed-findings, rebase-neutral**.

## Pinned identity
- The `-a2` worktree HEAD is `632bb59a78ebe8faad1fb128734c3df4a7d4c94a`, and `git merge-base HEAD fc874e82ad` gives `fc874e82ad819596628c9503d260dfd7b7b0756a`. Both match the brief.
- `git log --oneline 7bfcaf7c8c..fc874e82ad | wc -l` gives 57, not the ~60 stated.
- `git diff --stat fc874e82ad HEAD` shows only the PR's three files: `src/storage/oos_file.cpp` (+130/−35 together with the other two), `src/storage/oos_file.hpp` (+4) and `unit_tests/oos/test_oos_growth_sweep.cpp` (+84). This matches `patch.diff`.
- I read the patch in full.

## What I inspected in the base range
Commits in the range that touch the paths of interest: `9ed79ff45c` (CBRD-28268), `db2840352a` (CBRD-28012), `2c48c513d8` (CBRD-28426), `f4c1a82107` (CBRD-27761), `53fe3632fb`, `c9a95c6377`, `a28b0c55f3`, `26c69b7c69` (CBRD-28377), `a09a504592` (CBRD-28062) and `18607263cc` (CBRD-28379).

Paths I diffed between `7bfcaf7c8c` and `fc874e82ad`:
- `oos_file.cpp`, `oos_file.hpp` and `page_buffer.c`, in full
- `error_code.h` and `cubrid.msg`, the changed lines
- `file_manager.c`, the hunk list plus `file_get_sticky_first_page`
- `heap_oos.cpp` and `locator_sr.c`, the changed lines
- `heap_file.c`, `query_executor.c`, `vacuum.c` and `vacuum_oos.cpp`, grepped for OOS insert and error-path changes
- every changed path under `unit_tests/`, plus the `unit_tests/oos/CMakeLists.txt` diff
- every change under `src/`, grepped for zero-wait settings

## Safety facts (evidence level 3: source diff and reading at the pinned SHAs)
- **S1: the code the PR touches is unchanged.** The base-range `oos_file.cpp` diff has hunks only at old lines 198 (a new test static), 3641–3669 (`oos_delete_chain` fault injection and the reclaim error hook), and 3796 and later (CBRD-28012/28377 reclaim intent, resolve and defer, and the dump format).
  - Nothing changes in `oos_find_best_page`, `oos_alloc_page_with_reclaim`, `oos_stats_sync_bestspace`, `oos_stats_find_page_in_bestspace`, `oos_get_header_stats_ptr`, the OOS insert functions or `oos_file_alloc_new`.
  - At head, `oos_find_best_page_fix_header` is at `oos_file.cpp:3190`, `oos_find_best_page` at :3242, and the re-fix after the sync scan at :3328.
- **S2: the callers are the same and still propagate the error.** At head the callers are `oos_insert_single_page_batch` (`oos_file.cpp:2256`), the single-record insert (:2628) and `bridge_oos_find_best_page` (:5023, unit tests only).
  - Each returns its error on `nullptr` through `ASSERT_ERROR_AND_SET`. No new caller appeared in the range.
  - Nothing new relies on the old fall-back to growth. The new reclaim-intent and defer code never calls the insert or best-page path.
- **S3: `file_get_sticky_first_page` is unchanged** (`file_manager.c:5771`). The base-range hunk at 5803 only adds `file_header_fix_conditional` after it.
  - A failed READ fix still sets an error, and a NULL sticky page still goes through `assert_release` and returns `ER_FAILED`. So the PR's handling of an empty error area (setting `ER_HEAP_OOS_CORRUPTED_RECORD`) is still needed and still correct.
- **S4: `pgbuf_fix` behaves the same for an unconditional WRITE latch.** The `page_buffer.c` changes in the range are:
  - CBRD-28379: a refused conditional request no longer sets `waiter_exists`; only an unconditional request does (`pgbuf_latch_bcb_upon_fix`, :6972).
  - CBRD-28426: when every waiter gave up before its wake-up, the last unfix places the void-zone BCB in an LRU list (`pgbuf_unlatch_bcb_upon_unfix`, :7337).
  - A fix in `pgbuf_is_page_fixed_by_thread`, which now walks `thrd_link`.
  - A new `pgbuf_holds_heap_or_btree_page`, debug builds only.

  None of these touches `pgbuf_timed_sleep`, the timeout error or how NULL-with-error is returned. If anything, CBRD-28426 makes the PR's "return the latch-timeout error" path safer, because a header BCB abandoned by timed-out waiters no longer stays in the void zone.
- **S5: the new debug assert cannot fire on the PR's path.** `pgbuf_holds_heap_or_btree_page` is asserted only in `fetch.c:818,1867`, `expr_compile.c:1623`, `query_opfunc.c:5785`, `xasl.h:657` and `query_executor.c:3876`. These are subquery and stored-procedure evaluation sites, not the OOS insert or best-page path.
- **S6: the error codes are unchanged.** The range only appends -1425, -1426 and -1427 and moves `ER_LAST_ERROR` to -1428. Nothing is renumbered.
  - `ER_HEAP_OOS_CORRUPTED_RECORD` is still -1398, and its message (line 1519 en_US, 1518 ko_KR) takes no arguments.
  - `ER_PAGE_LATCH_TIMEDOUT` is still -836 and takes two arguments (`LATCH ON PAGE(%1$d|%2$d) TIMEDOUT`), which matches the test hook's `er_set`.
  - `ER_INTERRUPTED` (-4) and `ER_GENERIC_ERROR` (-2) take no arguments.
- **S7: no zero-wait leaks into the OOS insert.** Under `src/`, the range adds `LK_FORCE_ZERO_WAIT` only in `bestspace.cpp`, which is the heap bestspace module, wrapped and restored around a single conditional fix. It also adds `pgbuf_force_latch_wait` in `btree.c`, again restored at once, plus the CBRD-28012 restore in `oos_rv_reclaim_on_postpone`.
  - `oos_file.cpp` neither includes nor calls the cubstorage bestspace module. Its only mention of `heap_stats_find_best_page` is a comment at :3297.
  - So attempt 1's M1 (zero-wait turns header contention into `ER_LK_PAGE_TIMEOUT`) is unchanged and no new zero-wait context reaches this path.
- **S8: no insert-path caller now swallows the error.**
  - `heap_oos.cpp`: the only changes are the threshold call `heap_oos_inline_target_size (class_oid)` (CBRD-28062) and the eager reclaim intent moving to `oos_log_heap_reclaim_intent` (CBRD-28012), which is a delete/update path and not an insert.
  - `locator_sr.c`: the changes are CBRD-28426 COPY-instead-of-PEEK during reevaluation, plus a comment.
  - `heap_file.c`: grepping the diff for `oos_insert`, `heap_oos_insert`, `oos_write` and `transform_to_disk` finds only the new unit-test bridge `bridge_heap_oos_write_inline`. The other OOS changes are threshold refactoring.
  - `vacuum.c` and `vacuum_oos.cpp`: these add `vacuum_is_oos_deferral` and `defer_transient`, which affect the reclaim consumer only.
- **S9: the PR's tests are still valid.**
  - `test_oos_growth_sweep.cpp` has no changes in the base range, so `simulate_hint_loss`, `insert_page_filling_record`, `count_user_pages`, `remove_file_and_commit` and `assert_value_intact` are byte-identical.
  - `insert_page_filling_record` calls `test_oos_utils::oos_insert_from_recdes` directly. That bypasses the heap demotion threshold, so CBRD-28062's `oos_trigger_threshold` cannot change it.
  - The test is still registered with `FIXTURES_REQUIRED OOS_DB RESOURCE_LOCK OOS_SHARED_UNITTESTDB TIMEOUT 30` (`CMakeLists.txt:364,377`).
  - `test_oos_boundaries` is new in the range and shares the same resource lock, so the tests are still serialized.
  - The PR's test statics (`oos_Test_fail_next_find_best_page_header_fix` and `oos_Test_find_best_page_header_fixes_to_skip`) sit next to the new `oos_Test_fail_reclaim_error` without clashing.
  - The tests abort after the failed insert. The CBRD-28012 commit-time reclaim only runs postpones at commit, and a failed insert logs no reclaim intent, so the abort is unaffected.

## Commands and key outputs
- `git rev-parse HEAD` printed `632bb59a78eb…`. `git merge-base HEAD fc874e82ad` printed `fc874e82ad81…`.
- `git diff --stat 7bfcaf7c8c fc874e82ad -- <paths>`: `oos_file.cpp` +238 lines changed, `page_buffer.c` 60, `file_manager.c` 516, `heap_file.c` 6507, `test_oos_growth_sweep.cpp` not listed (unchanged).
- `git diff 7bfcaf7c8c fc874e82ad -- src/storage/oos_file.cpp`: the hunk headers are listed under S1.
- `grep -n "^1398 \|^836 " msg/en_US.utf8/cubrid.msg`: `1398 Internal error: out-of-row storage record metadata is inconsistent or corrupted.` and `836 LATCH ON PAGE(%1$d|%2$d) TIMEDOUT`.
- `grep -rn pgbuf_holds_heap_or_btree_page src`: the six assert sites under S5, none in storage or OOS code.
- `git diff 7bfcaf7c8c fc874e82ad -- src | grep LK_FORCE_ZERO_WAIT|pgbuf_force_latch_wait`: only the `bestspace.cpp` and `btree.c` scoped sites and the restore in `oos_file.cpp`.
- `grep "cubstorage\|bestspace.hpp" src/storage/oos_file.cpp`: no match (exit 1).

## Candidate findings
None.

## Rejected hypotheses
- **H1: a new caller relies on the old fall-back to growth when the header fix fails.** Rejected: the callers and the bridge are unchanged (S2), and the new reclaim code never allocates through `oos_find_best_page`.
- **H2: CBRD-28379 or CBRD-28426 changed how `pgbuf_fix` reports errors for an unconditional WRITE latch, for example returning NULL without an error.** Rejected: only conditional `waiter_exists` handling and the placement of abandoned void-zone BCBs changed (S4).
- **H3: the error codes were renumbered, or the arguments of message 1398 changed.** Rejected (S6).
- **H4: CBRD-27761's heap bestspace zero-wait leaks into the OOS header fix.** Rejected: the setting is scoped and restored, and the OOS code doesn't use that module (S7).
- **H5: CBRD-28062's threshold makes `insert_page_filling_record` stop going through OOS.** Rejected: the helper inserts into the OOS file directly (S9).
- **H6: the new debug assert from CBRD-28426 fires on the OOS insert path.** Rejected (S5).
- **H7: CBRD-28012's commit-time reclaim or CBRD-28377's deferral interacts with the failed-insert-then-abort test.** Rejected: neither runs on an insert, and the abort path is unchanged (S9).

## Unresolved questions
- Nothing was run. I did not build or run tests after the rebase, per the brief. All evidence is source reading (level 3). Execution evidence (level 4–5) depends on the build running in `-a2`, which should rerun `test_oos_growth_sweep` and `test_oos_bestspace`.
- The `heap_file.c` diff (6.5k lines, mostly CBRD-27761) was screened by grep for OOS insert and error-path symbols, not read line by line. A level-3 confirmation that the attrinfo-to-disk to OOS insert error propagation is unchanged would need a targeted read, but the grep found no hunks on that path.

## Coverage
- **Complete:** `oos_file.cpp` and `.hpp`, `page_buffer.c`, `error_code.h` and `cubrid.msg`, `file_get_sticky_first_page`, `heap_oos.cpp`, `locator_sr.c`, the zero-wait sweep over all of `src`, the growth-sweep test file and helpers, and the OOS `CMakeLists.txt`.
- **Screened by grep:** `heap_file.c`, `query_executor.c`, `vacuum.c`, `vacuum_oos.cpp`, and the other new `file_manager.c` hunks (conditional file-header fix and data-sector collection).
- **Not inspected:** the 47 or so commits that touch none of the paths of interest (SQL, PL, connection placement, etc.).
- I read the attempt-2 report only after forming this view. Its M1 note (wording only) still stands unchanged, and M2 and M3 are still fixed by the PR's unchanged lines.

The base-range diff I wrote for analysis is at `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-28017-pr-8837/5fb15602-5c29-4959-acd2-57b91a7532f5/scratchpad/base.diff`.
