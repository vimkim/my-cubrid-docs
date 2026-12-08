# Recovery review report: CUBRID PR #9040 (CBRD-28278), OOS reclaim paths

(Saved verbatim by the coordinator from the reviewer's final text; HTML entities decoded. Reviewer: sonnet, effort xhigh.)

## 1. Pinned identity
- Repo `/home/vimkim/gh/cb/CBRD-28278-pr-9040`. `git rev-parse HEAD` returned `00bdddbcacdda69da8f566e5176abf3104e8acd6`, which matches the pin. `git status` was clean.
- `gh-pr-info` found PR #9040: open, base `develop`, head `CBRD-28278`, `headRefOid` equal to the pin. I did not push, build or run tests. I spawned no agents. The source was read-only and I wrote nothing into the repo.
- Comparison base: `e228a2a9d0342c4c0c04950932300f467a1d3a5c`.
- I read the patch via `git diff e228a2a9d0 HEAD -- src/storage/oos_file.cpp` and base text via `git show e228a2a9d0:src/storage/oos_file.cpp`.

## 2. Inspected paths (file:line at the pinned head)

`src/storage/oos_file.cpp`:
- `oos_log_delete_physical` (3458-3468)
- `oos_read_chunk_header_on_fixed_page` / `oos_probe_chunk_on_fixed_page` (3497-3546)
- `oos_fix_expected_chunk` (3563-3596)
- `oos_collect_chain_prefix` (3612-3684)
- `oos_consume_test_reclaim_failure` (3720-3749)
- `oos_reclaim_finish_page` (3751-3780)
- `oos_delete_chain`: header-flusher setup (3799-3811), fast path (3813-3874), same-page loop (3892-3991)
- `oos_delete` (4088-4103). It only logs a debug line, defaults the sink, and copies the outcome. It has no validation, no perf stats and no interrupt checks.
- `oos_reclaim_fail_stop` / `skip_if_permanent` / `error_is_transient` / `defer_notification` (4375-4454)
- `oos_reclaim_batch_context` (4494-4640)
- `oos_rv_reclaim_on_postpone` (4659-4792)
- `oos_reclaim_notified_chains` (4908-5046)
- header-hint code: `oos_stats_flush_header_updates` (1101-1139), `oos_stats_record_delete` (1141-1221), `oos_reclaim_empty_pages` header purge (~1773-1798)
- `oos_find_best_page` (3262-3400), `oos_rv_delete_chunk` / `oos_rv_redo_delete` (5189-5206)

Outside the file:
- `log_append_redo_crumbs` (`log_manager.c:2629-2705`)
- `log_execute_run_postpone` (`log_manager.c:8939-9010`)
- `log_skip_logging` (`log_manager.c:3541`)
- `recovery.c:894-920` and `recovery.h:299-343`
- `fault_injection.c/.h`
- `vacuum_oos.cpp:261-290` and `vacuum.c:3889-3935`, `8475`
- `page_buffer.c:2347-2355`
- `memory_hash.c:1735-1850`
- `error_manager.c:1244`

Tests: `unit_tests/oos/test_oos_reclaim.cpp` (existing tests and the two new ones at 443-515), plus the `test_oos_*` diffs in the patch.

## 3. Invariants, safety facts, evidence level

No probe was executed. The coordinator owns the build, so all levels below are source-based (2-3).

### Invariant 1: WAL ordering in both new paths (level 3)

Safety facts:
- **Every delete is still logged first.** All three delete sites call `oos_log_delete_physical` immediately before `spage_delete`, then `pgbuf_set_dirty`: fast path 3854-3863, loop 3967-3976, batch `delete_ref` ~4614-4627. A page latch is held continuously from the stamp proof to the delete.
- **The log record is redo-only, one per chunk.** `log_append_redo_data (RVOOS_DELETE, addr, 0, NULL)` at 3467. `RV_fun[RVOOS_DELETE]` has a NULL undo function (`recovery.c:894-899`).
- **Page LSA advances per record.** `log_append_redo_crumbs` calls `pgbuf_set_lsa (page, start_lsa)` on every append (`log_manager.c:2688-2694`). A held page therefore carries the LSA of its latest delete record.
- **No flush can see a half-applied delete.** The LSA is set before `spage_delete` under the same write latch, so no flush can observe "LSA(k) set but slot k not yet deleted". Redo of `RVOOS_DELETE` is skipped when the page LSA is at least the record LSA. So the sequence "delete #j on page, flush, delete #j+1, crash" redoes only #j+1.
- **Stamp uniqueness is preserved.** The insert path (`oos_file.cpp:2623-2646`) documents that every chunk delete must be its own log record to keep slot incarnations distinguishable by stamp. The PR keeps one record per chunk, so that precondition holds.
- **Sysop and postpone context are unchanged.** `log_execute_run_postpone` runs the postpone as `log_sysop_start` + redofun + `log_sysop_end_logical_run_postpone` (`log_manager.c:8994-9006`). The whole batch is one sysop, as before. Vacuum runs outside any sysop; deletes use its system tdes, as before.
- **Log order is byte-identical to base.** Refs are processed in intent order. Within a chain the order is tail first, head last. The same-page loop only retains the latch between consecutive deletes.

### Invariant 2: crash and restart idempotence (level 3)

Durable log sequence for an intent of refs R1..Rn:
- `RVOOS_RECLAIM_POSTPONE`, then commit-with-postpone, then the postpone run: sysop start, `RVOOS_DELETE` x k, then `LOG_SYSOP_END_LOGICAL_RUN_POSTPONE`.
- Log order is sequential, so a durable `RVOOS_DELETE` implies the commit-with-postpone is durable. WAL for the data page forces the log up to the delete record's LSA.

| Crash point | Durable state | What recovery reads | Outcome (identical to base) |
|---|---|---|---|
| CP0: before the first delete record is durable | commit-with-postpone durable (or the txn rolls back and chains stay live); chunk pages unchanged | analysis finds the txn committed-with-postpone, reruns the postpone from `RVOOS_RECLAIM_POSTPONE` | all refs reclaimed on rerun |
| CP1: k single-chunk deletes logged and durable, page not flushed | records 1..k in the log; page LSA below record k | redo applies deletes 1..k (`oos_rv_redo_delete`, `spage_delete`); rerun postpone | refs 1..k give SLOT_EMPTY, or PAGE_GONE if the page was reallocated; refs k+1..n are reclaimed |
| CP2: page flushed between deletes j and j+1 of a held-page run | page LSA = LSA(j), slots 1..j deleted | redo skips records at or below LSA(j) and applies the rest | no double delete; each record applies at most once |
| CP3: multi-chunk chain, tail deleted, head intact | linked prefix, head intact | rerun collects the prefix and deletes it | `oos_collect_chain_prefix` + `oos_fix_expected_chunk` as before |
| CP4: all deletes durable, sysop end absent | pages deleted, no end record | the incomplete sysop is rolled back; RVOOS_DELETE has no undo, so deletes persist. Rerun then sees every ref skipped. | `skipped_count + malformed_count == refs.size()` appends `LOG_DUMMY_GENERIC`, so the sysop is non-empty |
| CP5: header best[] hint flushed or not | unlogged (`oos_hdr_page_set_dirty_unlogged`, and `log_skip_logging` is a no-op) | not read by recovery | no durable effect |

Skip outcomes:
- **Held-page probe cannot see PAGE_GONE.** `oos_probe_chunk_on_fixed_page` reuses `oos_read_chunk_header_on_fixed_page` (3497-3528), the same code `oos_fix_expected_chunk` uses for SLOT_EMPTY, corrupt length and STAMP_MISMATCH. It never sees PAGE_GONE, because the page was verified as `PAGE_OOS` by `oos_fix_page_if_oos` (2754-2777) at fix time. A deallocation or retype of a page needs that page's write latch (`oos_reclaim_empty_pages` fixes the page with a WRITE latch to deallocate it), and the batch holds it continuously.
- **The first ref on each page always takes the full fix path.** That path handles PAGE_GONE, and so does the delegated multi-chunk path.
- **Label differs from base only in a race window.** A slot already deleted by this batch is SLOT_EMPTY. In base it could be STAMP_MISMATCH if another transaction reused the slot between deletes. Both are non-RECLAIMED skips, counted equally.

### Invariant 3: error semantics (level 3, with one divergence, see R-1)

- **Same classification order.** The batch loops in `oos_rv_reclaim_on_postpone` and `oos_reclaim_notified_chains` use the same order as the singleton branches: ER_INTERRUPTED, then permanent skip (`er_clear`, continue), then transient defer, then fail-stop. Every early return releases the held page: ER_INTERRUPTED (5021), fail-stop (4757, 5038), defer via `flush_header_updates` (5032). A normal exit flushes (4772, 5043). The destructor is a safety net.
- **No latch-order change.** The batch never holds a data page while fixing another: every fresh fix is preceded by `release_held_page()`. The header conditional latch is now taken after the data page is released.
- **Corrupt-chunk errors release the page.** Corrupt-record and `chunk_index != 0` errors on the held page call `release_held_page()` first.
- **FI and test hooks.**
  - `FI_INSERTED` only tests the configured fault id list (`fault_injection.c:386-390`); it has no side effects. In release builds it expands to `0`.
  - With the head-fix timeout FI configured (debug builds only), `delete_ref` and `oos_delete_chain` skip every optimization. `FI_TEST` then always returns `ER_CSS_PTHREAD_COND_TIMEDOUT` at the head, as in base. FI tests therefore exercise the old shape, not the fast path. The `head_fi_active` guards are dead in practice.
  - `oos_consume_test_reclaim_failure` runs once per PRESENT chunk after the stamp proof and before logging, in all three delete sites, matching the old hook position and count.
- **Interrupt checks.** `pgbuf_fix` checks interrupts only when `logtb_get_check_interrupt` is true (`page_buffer.c:2347`). Vacuum workers run with it false (`vacuum.c:783`) and the postpone sets it false (4681). So skipping fixes for held-page probes drops no checks.
- **Singleton versus batch.** The `refs.size () <= 1` and `> 1` branches are structurally equivalent apart from R-1. Empty intents and `skipped_count` accounting (including the dummy record rule) are unchanged.

## 4. Rejected hypotheses

| Hypothesis | Why rejected |
|---|---|
| Holding a page across deletes breaks LSA or WAL order | LSA is set per append under a continuous latch (see Invariant 1). |
| The held-page probe misses PAGE_GONE | A held, write-latched page cannot be deallocated or retyped. The first ref per page uses the full fix. |
| Emptied-page hints are missed or duplicated | `oos_reclaim_add_if_emptied` and the emptied push run at release under the latch (3762-3763). A page empties once; later refs to it can only skip. |
| Deferred header best[] flush leaves harmful stale entries | `oos_stats_find_page_in_bestspace` Phase C re-validates with `OLD_PAGE_MAYBE_DEALLOCATED`, a `PAGE_OOS` check and `file_is_vpid_in_file` (704-757). Flush and the unlogged page are hints only. |
| Latch-order deadlock from the held page | At most one data page is held. It is released before every other fix. The header fix is conditional. `oos_reclaim_fix_candidate` and Phase C are zero-wait. |
| Duplicate or stale refs double-delete or hit the wrong chain | Every delete re-proves the stamp under the write latch. A duplicate ref finds an empty slot or a different stamp and skips. |
| The batch loses `oos_delete` checks | `oos_delete` does nothing beyond a debug line, sink defaulting and outcome copy (4088-4103). See section 7. |

## 5. Candidate findings

### R-1 (proposed P3): the header-hint flush clears the failing delete's error on unwind of a singleton reclaim

- **Statement.** `oos_stats_flush_header_updates` calls `er_clear ()` when the conditional header fix fails (1119-1124). For a singleton reclaim (`refs.size () <= 1`, which includes all single-ref intents) `oos_delete_chain` owns its pending updates. It flushes them from the `scope_exit hdr_flusher` destructor (3805-3811), which also runs when the function returns an error. If earlier chunks of the same chain already queued hints and the header latch is busy, `er_clear ()` wipes the error the function is returning. The return code stays correct, but `er_errid ()` becomes `NO_ERROR`.
- **Location.** `oos_file.cpp:1119-1124`, `3799-3811`. Changed hunk: the new `oos_stats_flush_header_updates` and `hdr_flusher`.
- **Preconditions.**
  - A multi-chunk chain; the tail chunk's page is emptied, so freespace exceeds `OOS_DROP_FREE_SPACE` (about 30% of a page) and a hint is queued.
  - A later chunk then fails: a fix error (latch timeout, ER_INTERRUPTED from `pgbuf_timed_sleep`), `spage_delete` failure, or an injected failure.
  - The OOS header page is write-latched by another thread at that moment. Every OOS insert (`oos_find_best_page`, 3267-3279) and every growth sweep (`oos_reclaim_empty_pages`) latches it, so this is not rare under concurrent OOS load.
- **Invariant violated.** "Error semantics exactly as before." In base, `er_clear` on a busy header ran only after a successful delete, never with an error pending.
- **Source argument.** `er_clear` clears the current error level (`error_manager.c:1244`). `pgbuf_fix` with a conditional latch that fails only because of contention sets no error, so `er_clear` is purely destructive here. Consumers: `vacuum_check_shutdown_interruption` does `ASSERT_ERROR ()` on the returned code (`vacuum.c:8475`). In a debug build, an ER_INTERRUPTED return with the error stack cleared would assert. Release builds are unaffected. The transient-defer path sets a new error. Fail-stop and permanent-skip paths use the return code only.
- **Reproduction.** Not executed. Needs a SERVER_MODE test with a second thread holding the OOS header page write latch while the main thread runs `oos_delete` on a 2-chunk chain with `oos_test_fail_reclaim_after_chunk_deletes (1)`. The SA-mode fixtures cannot create a conflicting latch holder from one thread. Expected, if the defect is real: `oos_delete` returns `ER_GENERIC_ERROR` but `er_errid () == NO_ERROR`. Base returns with `er_errid () == ER_GENERIC_ERROR`.
- **How introduced.** The base path updated the header inline after a successful delete. The new flush is attached to scope exit.
- **Impact and fix direction.** Low: debug-assert or diagnostics only. Fix: flush hints only on the success path, or preserve the pending error around the flush (`er_stack_push` / `er_stack_pop`, as `oos_reclaim_fix_candidate` does at ~1595).
- **Evidence level 2.** Unproven by execution. I attempted to disprove it by checking the batch paths: they do not flush on error (5021, 5038), and `defer` sets its own error, so only the singleton path is affected. Coordinator replay: not started.

## 6. Unverified risks and coverage gaps

U-1. **Performance of multi-chunk chains (code-derived, not measured).**
- The fast-path probe write-latches the head page for chains with more than one chunk, then unfixes it. The batch adds a second probe before delegating (4553-4560), so the head page is fixed four times where base fixed it twice.
- Skips (PAGE_GONE, SLOT_EMPTY, STAMP_MISMATCH on the head) now take a WRITE latch instead of the READ latch `oos_collect_chain_prefix` used.
- Cheapest decisive check: count `pgbuf_fix` calls (`PSTAT_PB_NUM_FETCHES`) around 1000 multi-chunk intents on base versus head. Not P-rated.

U-2. **The same-page loop in `oos_delete_chain` is effectively dead for chains written by production code, and untested.**
- A non-tail chunk is page-sized (`oos_get_max_chunk_size_within_page`, 2538-2585, and the test comment "each chunk of a multi-page value fills its own page"). The tail goes to a shared page (via bestspace), which cannot be the page of its full-size predecessor.
- `BatchIntentReclaimsSamePageSingleChunkAndMixedChains` builds a 2-chunk chain on two different pages, with the tail likely on the singles' page, so the loop's hold branch is not exercised. Its `stale` ref hits SLOT_EMPTY, not STAMP_MISMATCH, because `singles[0]` was already deleted in the batch. Held-page STAMP_MISMATCH is therefore untested.
- The code reads as correct to me. Proposed tests below.

U-3. **Fragility of the new test's last assertion.** `EXPECT_EQ (reused_page_chain[0].head_oid.pageid, shared_pageid)` at `test_oos_reclaim.cpp:~478` depends on bestspace hash chain order (`mht_put_internal` inserts at the bucket head). Tracing by hand, the final first entry is the shared page, and the same trace holds for base. Unverified; coordinator should run the test.

U-4. **Release build.** `FI_INSERTED` expands to `0`, so `head_fi_active` is a constant false. I do not expect a `-Werror` issue, but I did not compile.

Non-defect observation: the large `oos_delete_chain` doc comment (3686-3719) now sits above `oos_consume_test_reclaim_failure`, not above `oos_delete_chain` (3782).

### Proposed probes (unrun; to add to `unit_tests/oos/test_oos_reclaim.cpp`)

Inside the anonymous namespace, after `corrupt_chunk_index`:

```cpp
  /* Rewrites a chunk's link fields in place, unlogged: forges a chain whose chunks share one page. */
  void
  forge_link (const OID &oid, int chunk_index, const OID &next_oid, const LOG_LSA &next_stamp)
  {
    VPID vpid = {oid.pageid, oid.volid};
    PAGE_PTR page_ptr = pgbuf_fix (thread_p, &vpid, OLD_PAGE, PGBUF_LATCH_WRITE, PGBUF_UNCONDITIONAL_LATCH);
    ASSERT_NE (page_ptr, nullptr);
    RECDES rec;
    ASSERT_EQ (spage_get_record (thread_p, page_ptr, oid.slotid, &rec, PEEK), S_SUCCESS);
    OOS_RECORD_HEADER header;
    std::memcpy (&header, rec.data, OOS_RECORD_HEADER_SIZE);
    header.chunk_index = chunk_index;
    header.next_chunk_oid = next_oid;
    header.next_chunk_stamp = next_stamp;
    std::memcpy (rec.data, &header, OOS_RECORD_HEADER_SIZE);
    pgbuf_set_dirty (thread_p, page_ptr, FREE);
  }
```

Test A: same-page loop, clean run, failure, rerun.
```cpp
TEST_F (OosReclaimTest, ForgedSamePageChainsAreReclaimedTailFirstAndTheRerunFinishes)
{
  std::vector<std::vector<oos_chain_ref>> s (4);
  for (int i = 0; i < 4; ++i)
    {
      insert_chain (oos_vfid, 1, s[i]);
      ASSERT_EQ (s[i][0].head_oid.pageid, s[0][0].head_oid.pageid);
    }
  /* chain X = s0 -> s1, chain Y = s2 -> s3, all on one page */
  forge_link (s[1][0].head_oid, 1, oid_Null_oid, NULL_LSA);
  forge_link (s[0][0].head_oid, 0, s[1][0].head_oid, s[1][0].identity_stamp);
  forge_link (s[3][0].head_oid, 1, oid_Null_oid, NULL_LSA);
  forge_link (s[2][0].head_oid, 0, s[3][0].head_oid, s[3][0].identity_stamp);
  ASSERT_EQ (xtran_server_commit (thread_p, false), TRAN_UNACTIVE_COMMITTED);

  std::vector<VPID> emptied;
  oos_delete_outcome outcome = OOS_DELETE_OUTCOME_UNKNOWN;
  ASSERT_EQ (oos_delete (thread_p, oos_vfid, s[0][0], &emptied, &outcome), NO_ERROR);
  EXPECT_EQ (outcome, OOS_DELETE_RECLAIMED);
  EXPECT_FALSE (chunk_is_present (s[0][0]));
  EXPECT_FALSE (chunk_is_present (s[1][0]));
  EXPECT_TRUE (chunk_is_present (s[2][0])) << "chain X's reclaim touched chain Y";
  EXPECT_TRUE (chunk_is_present (s[3][0]));
  EXPECT_TRUE (emptied.empty ());

  oos_test_fail_reclaim_after_chunk_deletes (1);
  EXPECT_EQ (oos_delete (thread_p, oos_vfid, s[2][0], NULL, NULL), ER_GENERIC_ERROR);
  er_clear ();
  EXPECT_TRUE (chunk_is_present (s[2][0]));
  EXPECT_FALSE (chunk_is_present (s[3][0]));

  ASSERT_EQ (oos_delete (thread_p, oos_vfid, s[2][0], &emptied, &outcome), NO_ERROR);
  EXPECT_EQ (outcome, OOS_DELETE_RECLAIMED);
  ASSERT_EQ (emptied.size (), 1u);
  EXPECT_EQ (emptied[0].pageid, s[2][0].head_oid.pageid);
}
```

Test B: held-page stamp mismatch in the batch path.
```cpp
TEST_F (OosReclaimTest, BatchStaleStampOnTheHeldPageDeletesNothingTheStampDoesNotName)
{
  std::vector<std::vector<oos_chain_ref>> s (3);
  for (int i = 0; i < 3; ++i)
    {
      insert_chain (oos_vfid, 1, s[i]);
      ASSERT_EQ (s[i][0].head_oid.pageid, s[0][0].head_oid.pageid);
    }
  ASSERT_EQ (xtran_server_commit (thread_p, false), TRAN_UNACTIVE_COMMITTED);
  oos_chain_ref stale_of_s1 = s[1][0];
  stale_of_s1.identity_stamp.offset++;
  const OID owner = OID_INITIALIZER;
  log_sysop_start (thread_p);
  ASSERT_EQ (oos_log_reclaim_intent (thread_p, oos_vfid, owner, 0, "unit test",
  { s[0][0], stale_of_s1, s[2][0] }), NO_ERROR);
  log_sysop_commit (thread_p);
  EXPECT_FALSE (chunk_is_present (s[0][0]));
  EXPECT_TRUE (chunk_is_present (s[1][0])) << "a stale stamp on the held page deleted another chunk";
  EXPECT_FALSE (chunk_is_present (s[2][0]));
  ASSERT_EQ (oos_delete (thread_p, oos_vfid, s[1][0], NULL, NULL), NO_ERROR);
}
```

Replay (from a debug or optdebug build with `-DUNIT_TEST_OOS=ON`, scratch install per `unit_tests/oos/AGENTS.md`):
- `ctest --test-dir <build_dir> --no-tests=error -R '^test_oos_reclaim$' --output-on-failure`, or
- `<build_dir>/unit_tests/oos/test_oos_reclaim --gtest_filter='OosReclaimTest.Forged*:OosReclaimTest.Batch*'`

Both tests should also pass on the base commit. They are regression guards, so a base run is a useful control. No result exists yet.

## 7. Shared challenge question: equivalence of the batch path and the single-chunk fast path with the old path

**Answer: yes, with respect to checks and side effects, apart from the R-1 error-stack divergence.**

| Old behavior | Now |
|---|---|
| `oos_delete`: debug trace, `emptied_vpids` default to the thread-local sink, outcome copy (4088-4103) | The batch constructor defaults the sink identically (4500). The debug lines are not emitted for held-page skips (diagnostic only). |
| `oos_delete_chain`: null head OID returns `ER_HEAP_OOS_INVALID_ARGUMENT` | `delete_ref` delegates to `oos_delete_chain` for a null OID (4534-4538), which returns the same error. |
| No `oos_vfid` validation, no interrupt checks, no perf stats | Nothing was dropped. |
| `oos_collect_chain_prefix` head checks: `oos_fix_expected_chunk` (page-if-not-deallocated, `PAGE_OOS`, slot present, record length, stamp), `chunk_index == 0`, next-pointer end, plus walk-only checks | Fast path and batch use the same `oos_fix_expected_chunk` / `oos_probe_chunk_on_fixed_page` and the same `chunk_index != 0` rejection with the same error. The walk checks (`max_chunks` bound, `push_back` OOM) are vacuous for a single-chunk head, so nothing is lost. A head with a non-NULL next pointer is delegated to the unchanged generic path, which still validates the whole chain before any delete. |
| The head was read under READ latch, then re-proven under WRITE | The stamp is proven once, under the WRITE latch that deletes. |

No leak, double delete or wrong-chain delete follows from this.

## 8. Coverage and budget
- **Coverage: complete for the assigned source paths** (all four reclaim paths, the logging, and the touched tests), by source reading only. No executed probe supports any claim, and no evidence files were persisted.
- **Budget:** about 50 tool calls, no agents, no build or test runs.
