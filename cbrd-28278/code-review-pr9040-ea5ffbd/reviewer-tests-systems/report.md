# Systems and tests review (tests-systems), PR #9040 delta ea5ffbdf0b vs 00bdddbcac

I found no new defect in the delta. I did not build, run any test, or touch the build dirs, install dirs or databases. All evidence below is source reading (L2/L3) unless stated. Every test verdict is pending the coordinator's run.

## 1. Pinned identity

- `git rev-parse HEAD` gives `ea5ffbdf0b1ffd2d2d133c738743227f160bd1b1`, which matches the pin.
- `git status --short` was empty at start.
- The incremental diff changes 8 files: 4 in `src/`, 4 in `unit_tests/oos/`.
- The worktree build is Debug (`build_preset_debug_gcc`, `-O0 -std=gnu++17`, `-DCUBRID_UNIT_TEST_ENABLED`, no `-Werror`). Release builds use `-Wall -Wextra -Werror` (`CMakeLists.txt:643-644`).

## 2. Paths inspected

- Tests:
  - `unit_tests/oos/test_oos_delete_server.cpp`
  - `unit_tests/oos/test_oos_reclaim.cpp`
  - `unit_tests/oos/test_oos_server.cpp`
  - `unit_tests/oos/sql/test_oos_sql_deferred_write.cpp`
  - the SQL fixture, `unit_tests/oos/sql/CMakeLists.txt`, and `unit_tests/oos/test_pgbuf_conditional_latch_server.cpp` (precedent)
- `src/storage/oos_file.cpp`: lines 1099-1203, 3480-3760, 3787-3999, 4096-4110, 4505-4640.
- Other source:
  - `src/storage/page_buffer.c`: conditional latch path.
  - `src/base/error_context.cpp` and `src/base/error_manager.c`: error stack.
  - `src/base/scope_exit.hpp`
  - `src/base/object_representation_sr.c`
  - `src/storage/heap_oos.cpp`, `src/storage/heap_file.h`, `src/storage/heap_file.c`
  - `src/transaction/locator_sr.c`
- Previous round's `report.md` and F1 probe patch (`evidence/f1-replay/`).

## 3. Test verdicts

### F1 regression: `FailedDeleteKeepsItsErrorWhenOosHeaderIsBusy`

The test exercises the fixed path and would fail on the defect. It has the same arrangement as the coordinator's L4 probe at 00bdddbcac, which printed `oos_delete_rc=-2 er_errid_after=0`.

Trace (`oos_file.cpp`):

1. **Chain shape.** `max_chunk + 50` bytes gives two chunks. Chunk 0 is a full-record chunk filling page A. The tail goes to page B (the existing tests say "each chunk of a multi-page value fills its own page").
2. **Counter 1.** `oos_consume_test_reclaim_failure` (:3691) lets the first call through (counter 1 to 0).
3. **Tail delete.** The tail delete at i=1 succeeds. `next_same_page` is false (:3986), so the page is finished.
4. **Pending update.** `oos_stats_record_delete` (:1150) sees page B empty. That is more than `OOS_DROP_FREE_SPACE`, so an update is pending.
5. **Failure.** The head step at i=0 fails with `ER_GENERIC_ERROR`.
6. **Flush.** `hdr_flusher` (:3808) runs `oos_stats_flush_header_updates`. That function has a non-empty list, so it passes the early return at :1103.
7. **Busy header.** Its conditional WRITE `pgbuf_fix` is refused. The worker holds a READ latch, the caller is not a holder, so the request is refused (`page_buffer.c:7102-7125`, :7253-7280).
8. **Error preserved.** `er_clear` at :1130 now runs on the pushed level (:1112). `er_stack_pop` restores `ER_GENERIC_ERROR` (`error_context.cpp:278-303`).

Remaining points:

- **Second `oos_delete`.** It runs while the header is still READ-held. Its flush is conditional too, so it cannot hang, and it checks that a busy header does not fail a reclaim.
- **Lifecycle** is sound:
  - The `release` promise has one setter, the `scope_exit` (`test_oos_delete_server.cpp:~496`).
  - The scope_exit is created only after `ASSERT_NE(pool)`, so there is no early return before it exists.
  - If `held_future.get()` yields false, the scope_exit still releases the worker.
  - `done` is set on all paths of the worker lambda.
  - Declaration order is `hdr_vpid`, promises/futures, pool, scope_exit. The scope_exit therefore runs first, `done_future.wait()` then `destroy_worker_pool` joins, and the promises die last.
  - The `tran_index = LOG_SYSTEM_TRAN_INDEX` hack matches `test_pgbuf_conditional_latch_server.cpp:84-91`. The only difference is that this test restores it at the lambda end instead of in a scope guard. That is fine because there is no early exit.
- **Weakness (C1).** The test never asserts that the two chunks are on different pages. If layout changed so both chunks shared a page, no pending update would exist and the test would pass vacuously without the fix.

### M3: `ForgedSamePageChainsAreReclaimedTailFirstAndTheRerunFinishes`

This reaches the same-page loop. `forge_link` yields chains with `s1` as the continuation of `s0`.

- `oos_delete` of `s0` takes the head-probe path (no known header) and then the known-head walk, so the chain collected is [s0, s1] (`max_chunks` = 2 for a 50-byte value).
- Deletion loop at i=1:
  - Page P is fixed through `oos_fix_expected_chunk`.
  - The chunk is deleted.
  - `next_same_page` is true (:3986), so P stays fixed.
- Deletion loop at i=0: `oos_probe_chunk_on_fixed_page` runs (:3937), and `next_same_page` is false, so the page is finished.
- `emptied.empty()` is correct because `s2` and `s3` remain on the page.
- The injected failure at i=0 leaves the page held and modified. The `page_unfixer` finishes and unfixes it.
- The rerun finds the tail slot empty, deletes `s2`, and the page empties, giving `emptied.size() == 1`.

It would catch a premature unfix, lost `page_modified` handling, and cross-chain deletion.

### M3 second half: `BatchStaleStampOnTheHeldPageDeletesNothingTheStampDoesNotName`

This routes through the batch context's held-page path.

- Three refs means `refs.size() > 1`, which selects `oos_reclaim_batch_context`. A sysop commit runs the postpone, the same pattern as `BatchIntentReclaimsSamePageSingleChunkAndMixedChains`.
- `s0` goes through the else branch (single chunk) and becomes `m_held_page`.
- `stale_of_s1` hits the held-page branch (:4555). `oos_probe_chunk_on_fixed_page` returns `OOS_CHUNK_STAMP_MISMATCH` on a live slot, so the ref is skipped and the held page stays held.
- `s2` is deleted through the held page.

This fixes the old weakness, where `stale` was processed after `s0` was already gone and only tested `SLOT_EMPTY`. Removing the early return after the mismatch would make `s1` get deleted, and the test would fail.

### M4: `UpdateScancacheOosPrepGateCachesAndResets`

It now distinguishes a memo hit from a recompute. The first call fills the memo and returns `needs_prep == false`, which proves the early-return conditions did not apply.

- **Force-outline mutation.** Setting `oos_prep_has_force_outline = true` makes a hit return true, while a recompute from the catalog returns false and overwrites the field. The test asserts true and that the field is unchanged.
- **Repr-id mutation.** Setting `oos_prep_repr_id = saved + 1` makes a hit return true (record id differs from the cached id), while a recompute returns false. The test asserts true and that the id is unchanged.

The "older representation" is only simulated by `repr_id + 1`, so M4 is resolved for hit versus recompute but only partly for a real older representation.

### SQL test `UpdateOverEightColumnsDemotesAndReusesStubs` (VARCHAR to BIT VARYING, count 4)

- `SHOW HEAP OOS` `num_recs` is a live walk of the OOS data pages, not header estimates (`oos_file.hpp:299-301`). The exact counts are therefore deterministic.
- Existing tests already assert exact counts (:1597, :1637, :1681).
- The count of 4 assumes one chunk per ~6-13 KB value. That holds on the default-page `unittestdb`, created with no page-size flag (`setup_unittestdb.sh:57`). It would break on the 4K `oosserialdb`, but this binary does not use it.
- The assertion that the count stays 4 after the small-column UPDATE is the new "reuses stubs" check. I could not execute it. It is the one assertion in the delta with real risk of failing for a behavioral reason.

### `scope_exit` cleanup in the SQL tests

The cleanup lambdas are correct.

- `scope_exit`'s destructor is `noexcept(noexcept(f()))`.
- The `noexcept` lambdas run on every exit, including an early `ASSERT_*` return.
- `exec_sql` and `db_commit_transaction` are C APIs that return codes. The only throw source would be a client-side `bad_alloc`, which is negligible.
- In the memo test, `end_scan` and `free_forced_area` are declared later, so they run before the `DROP`.
- `DROP TABLE IF EXISTS` with errors ignored is safe on every path.

### `test_oos_server.cpp` (`lookup_result` moved before the pool)

The old order destroyed `result` before the pool joined. When the lookup was blocked behind the READ latch, the worker would write `result.ok` / `result.found` / `result.done` after `result` was destroyed (use-after-scope). Now the order is `result`, pool, `destroy_pool`, header fix, `unfix_hdr`.

- At scope exit `unfix_hdr` releases the latch, `destroy_pool` joins the worker, and `result` dies last.
- `destroy_heap` is declared earlier, so it also runs after the join.

## 4. Source delta checks

- **`has_oos_force_outline` removal.**
  - The only reader of the field is `heap_oos.cpp:151`.
  - It gets its `repr` from `heap_classrepr_get (..., NULL_REPRID, ...)`.
  - `or_get_classrep` maps `NULL_REPRID`, or a repid equal to the current one, to `or_get_current_representation`, which still sets the flag (`object_representation_sr.c:2602-2605`).
  - `or_get_old_representation` calloc's its attributes (:3043) and never assigns `oos_storage` (assignments exist only at :2522-2535, in the current-representation function). The enum default is 0, which is not `FORCE_OUTLINE`.
  - So the removed block was dead and its removal is behavior-neutral.
- **`oos_stats_record_delete` and `oos_reclaim_finish_page`.**
  - Both now take the pending list by reference.
  - Their only callers pass a vector: `oos_file.cpp:3727`, :3872, :3910, :3945, :3991, :4523.
  - Previously `pending_hdr_updates` was never NULL, so removing the direct-update branch is equivalent.
- **Error-stack scoping.** `oos_stats_add_bestspace` does not throw (it uses `mht_*`, `malloc`, a pthread mutex), so the unscoped push/pop at :1160-1162 cannot leak a level. The flush's early return (:1103) happens before the push. Both flush call sites (:3812, :4535) are covered.
- **Known-head parameter lifetimes.**
  - `known_head_header` points at either `probed_head_header` (a stack local valid for the whole call) or the batch's local `header` (valid across the `oos_delete_chain` call).
  - `assert (known_head_header->chunk_index == 0)` holds because all three producers check `chunk_index != 0` first (:3846, :4565, :4590).
  - The parameter is also used outside the assert, so the release build has no unused-variable issue.
  - Default arguments appear only on the forward declaration at :103-106, and on the definition of `oos_collect_chain_prefix`, which has no prior declaration.
- **Comments (M7).** Both new comments are accurate. They say the real guarantee is the scan cache being scoped to one request, plus `reset_oos_prep`. Callers of `reset_oos_prep` are `heap_scancache_start_internal`, `heap_scancache_reset_modify`, `heap_scancache_quick_start_internal`, `heap_scancache_quick_end`, `heap_scancache_switch_class` (`heap_file.c:7172, 7208, 7375, 7389, 7504, 7573, 7666`), and the root-class update/delete sites at `locator_sr.c:7675` and `:8504`. One nuance: the locator sites reset the scan cache passed to the class-record update, which is the root-heap scan cache. The invalidation that matters for an instance scan cache comes from the start, reset and switch resets. The comment is literally true but could be over-read as sufficient.
- **Performance of the added push/pop.** Each push is an `er_message` with an inline buffer plus a deque node allocation, once per finished page and once per flush. This follows from code only, not measurement, and is negligible next to the latch, log append and `spage_delete` per chunk.

## 5. Candidate findings

No P0 to P2. None of the items below is a source defect.

| ID | Priority | Statement | Location | Evidence | Fix direction |
|---|---|---|---|---|---|
| C1 | P3 (test-strength, optional) | The F1 test does not assert that the head and tail chunks are on different pages. With a same-page layout there is no pending update, the flush returns early, and the test would pass without the fix. | `unit_tests/oos/test_oos_delete_server.cpp`, after `peek_oos_header` (~:477) | L2 trace plus the prior L4 probe, which confirmed the layout at 00bdddbcac. | Add `ASSERT_NE (head_header.next_chunk_oid.pageid, ref.head_oid.pageid)`. |
| C2 | P3 (unproven, low probability) | In a release `-Werror` build, `-Wmaybe-uninitialized` could fire on the uninitialized `OOS_RECORD_HEADER probed_head_header;` (:3815). It is now read through `head_hdr_for_walk` in the inlined `oos_collect_chain_prefix`. The previous head read the same object after the same `probe != PRESENT` early return, so the pattern is not new. Not compiled. | `src/storage/oos_file.cpp:3815-3880`, :3605-3627 | None executed. | If it warns, initialize with `{}`. |

Residual untested branches, not findings:

- Same-page STAMP_MISMATCH inside the `oos_delete_chain` loop.
- The batch held-page branch where the held-page ref is a multi-chunk head (`oos_file.cpp:~4573-4578`). Naturally unreachable, because a multi-chunk head fills its page, so it needs forging.

## 6. Prior items

| Item | Status | Basis |
|---|---|---|
| F1 | Resolved at source. New test matches the L4 probe. | Push/pop in the flush, a shielded `oos_stats_record_delete`, and a regression test. The new test has not yet been seen to pass at ea5ffbdf0b. |
| M3 | Resolved, both halves. | Run pending. |
| M4 | Resolved for hit versus recompute (both gate fields). Partial for a real older-representation record (only simulated). | Run pending. |
| M5 | Resolved, three parts. | The `has_oos_force_outline` block was dead. The direct-update branch is removed. The `oos_delete_chain` doc comment now sits above its definition (:3752-3786). |
| M6 | Resolved for the three named items. | `scope_exit` drops for `t_wide16` and `t_oos_forced`, and `result` moved before the pool. Minor residuals: the F1 test leaves its OOS file, consistent with sibling tests in the file. The new SQL test uses `ASSERT_EQ(get_int_column…)` before `db_query_end`, which leaks the result handle only when that assert fails (existing tests use `EXPECT_EQ`). |
| M7 | Resolved by comments, accurate. See the nuance in section 4. | |

## 7. Cleared risks

- **`oos_delete_chain` is not left with a stale `pending_hdr_updates` alias.** `hdr_updates` is a reference selected once and used consistently (:3804-3806). `hdr_flusher` captures `local_hdr_updates` and `owns_hdr_updates`, both declared before it.
- **`noexcept` safety of the new scope guards.** The new `pop_error` lambda is `noexcept`. The existing `hdr_flusher` is a potentially-throwing destructor, as before. A push `bad_alloc` is theoretical and follows the codebase's usual treatment.
- **Worker pool constructor call in the F1 test.** The `thread_create_worker_pool (1, 1, "oos-hdr-holder", thread_get_entry_manager ())` form compiled in the prior probe (L4, exit 0) and matches the precedent test.
- **Worker thread and `thread_p` sharing.** Not an issue. The worker uses its own entry.
- **Conditional header fix can deadlock the test.** It cannot: the flush fix is conditional, and nothing else in `oos_delete` takes the header unconditionally.

## 8. Proposed probes for the coordinator

All run in `/home/vimkim/gh/cb/CBRD-28278-pr-9040`. The first three are expected to pass.

```
ctest --test-dir build_preset_debug_gcc -R '^test_oos_delete_server$' --output-on-failure
ctest --test-dir build_preset_debug_gcc -R '^test_oos_reclaim$' --output-on-failure
ctest --test-dir build_preset_debug_gcc -R '^(test_oos_server|test_oos_sql_deferred_write_updates)$' --output-on-failure
```

1. **Mutation check for F1 (optional, in a throwaway copy).** Comment out the push and `scope_exit` at `oos_file.cpp:1111-1116`, rebuild `test_oos_delete_server`, and expect `EXPECT_EQ (stacked, rc)` to fail with rc=-2 and stacked=0. The prior-head output is at `/home/vimkim/.local/state/cubrid-code-review/runs/pr-9040-00bdddbcac-a1/evidence/f1-replay/ctest-excerpt.txt`.
2. **Mutation check for M3b.** In `delete_ref` at `oos_file.cpp:~4556-4560`, drop the `probe != OOS_CHUNK_PRESENT` early return. Expect `BatchStaleStampOnTheHeldPageDeletesNothingTheStampDoesNotName` to fail with "a stale stamp on the held page deleted another chunk".
3. **Release warning probe for C2.** It writes only to the scratchpad, not the build dir. The compile command is derived from `compile_commands.json` with the `-MT`, `-MF`, `-MD` and `-o` options stripped, then `-O2 -DNDEBUG -UCUBRID_UNIT_TEST_ENABLED -Werror -o <scratch>/oos_file.rel.o` added, with `-O0` replaced.

   ```
   cd build_preset_debug_gcc && python3 -I -c 'import json,shlex; e=[x for x in json.load(open("compile_commands.json")) if x["file"].endswith("src/storage/oos_file.cpp")][0]; a=shlex.split(e["command"]); o=[]; s=0
   for t in a:
       if s: s-=1; continue
       if t in ("-MT","-MF","-o"): s=1; continue
       if t in ("-MD","-MMD","-O0"): continue
       o.append(t)
   print(shlex.join(o+["-O2","-DNDEBUG","-UCUBRID_UNIT_TEST_ENABLED","-Werror","-o","/mnt/nvme/data-5/tmp/claude-1000/s/584703959690/scratchpad/oos_file.rel.o"]))' | bash
   ```

   The command printed by the Python was not executed.

## 9. Unresolved questions

- Does the `UpdateOverEightColumns…` assertion that the OOS count stays 4 after the small-column UPDATE hold? The count is a live walk and the test name implies stub reuse, but it was not run.
- Is the reset in `locator_sr.c` acceptable as documented, given that the user-class memo is protected mainly by scan-cache lifetime and the class-switch resets? I treated it as a documentation nuance only.

## 10. Coverage and budget

Coverage is **complete** for the assigned scope: every item in the assignment was inspected at source level. Execution evidence is blocked by the instruction not to build or run tests; the probes above cover it. Budget status: about 45 tool calls, within the roughly 40-call target (slightly over), no agents spawned, nothing written to the repo or posted.
