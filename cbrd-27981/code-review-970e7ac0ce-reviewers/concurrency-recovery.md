**Concurrency + Recovery review of PR #8954 (CBRD-27981), reader versus reclaimer.** I found no P0–P2 defect. I found two P3 observations and no regression for a live value. I executed no tests myself (the coordinator said not to); the one execution cited below is the coordinator's own run.

## 1. Identity and coverage

- `git rev-parse HEAD` printed `970e7ac0cef0818e9ec605588cb7d3502f773423`. `git status --short` was empty.
- `gh-pr-info` reported PR 8954, state OPEN, base `develop`, head ref `CBRD-27981`, head OID `970e7ac0ce…`.
- My commands were read-only: `git diff`, `grep`, `sed` and file reads. I did not build, configure, install or start anything.
- **Coverage: complete for the assigned scope, with one limit.** No real two-thread schedule was executed anywhere. The tests emulate partial-reclaim states one after another (see section 5).
- The unit-test results come from the coordinator's rerun. The first ctest run failed on `CUBRID_DATABASES must be set` and `cubrid: command not found` (`ctest-oos.log` lines 1–40). The rerun, after `reconfigure.log` at 13:10, passed `test_oos_identity_stamp`. Its raw output is currently in `/home/vimkim/gh/cb/CBRD-27981-pr-8954/build_preset_debug_gcc/Testing/Temporary/LastTest.log.tmp`, lines 251–362. That file is transient, so the coordinator should copy it into the evidence directory.
- The raw output reads: `[==========] 41 tests from 3 test suites ran. (143 ms total)` and `[  PASSED  ] 41 tests.` The 8 `OosReadDuringReclaimTest` cases all show `[       OK ]`, in a debug build with asserts on.

**Inspected paths** (all `src/storage/oos_file.cpp` unless noted):
- The reader: `oos_read_chunk_in_page`, `oos_read_within_page`, `oos_read_across_pages`, `oos_check_chunk_header`, `oos_read`, `oos_read_many` (2730–3162).
- The writers and reclaimers:
  - Insert: `oos_insert*` (2189–2652), `oos_insert_record_in_fixed_page` (2549–2610), `oos_log_insert_physical` (3366).
  - Reclaim: `oos_fix_expected_chunk`, `oos_collect_chain_prefix`, `oos_delete_chain`, `oos_delete` (3451–3868).
  - Page reclaim: `oos_try_reclaim_page_internal` (1595).
  - Recovery callbacks: `oos_rv_*` (4721–4798), `oos_rv_reclaim_on_postpone`.
- `src/transaction/recovery.c:888–899` (the `RVOOS_*` table).
- `src/storage/page_buffer.c`: `pgbuf_fix_if_not_deallocated_with_caller` (16532), `pgbuf_dealloc_page` (16318), `pgbuf_init_new_page` (16253), `pgbuf_set_lsa`, the deallocated-page branch (2589–2624).
- `src/storage/disk_manager.c:4309` (`disk_is_page_sector_reserved`).
- `src/transaction/log_manager.c`: `log_append_redo_crumbs`, `log_can_skip_redo_logging`.
- `src/storage/slotted_page.c`: `spage_get_record`, `spage_find_slot`.
- The `oos_read` callers in `heap_oos.cpp` and `heap_oos_value_ref.cpp`.
- The OOS spec (`OOS-CONTEXT.md` §2 and §4, ADR-0008).
- `unit_tests/oos/test_oos_identity_stamp.cpp` (the added tests).

## 2. Safety facts

| # | Safety fact | Evidence | Level |
|---|---|---|---|
| S1 | A chunk's bytes never change between insert and delete. The only writers are `spage_insert` (2593), `spage_insert_for_recovery` (4783, redo of the logged image) and `spage_delete` (3720, 4726). There is no `spage_update`. The one header-page insert at 1200 is the stats record. Each chunk is read and checked under one page READ latch (`oos_read_within_page` 2810 to unfix 2821), and the next link is copied from that latched, checked header (`oos_read_across_pages` 2855–2856). So a chunk whose (OID, stamp) matches is exactly the chunk written for that link. | source | 3 |
| S2 | Under logging, two occupants of one (page, slot) never carry the same stamp. Stamp = `*pgbuf_get_lsa(page)` read under the write latch before the insert's log append (2577). The insert's own log record then sets the page LSA to a strictly newer LSA (`log_append_redo_crumbs` → `pgbuf_set_lsa`). A delete, dealloc or init also logs and advances it. A page that is deallocated and reallocated goes through `oos_vpid_init_new`, which logs `RVPGBUF_NEW_PAGE` (3350), and `pgbuf_init_new_page` (16260), which logs `RVPGBUF_INIT_NEW_PAGE`. The first stamp after reallocation is therefore at least the LSA of that fresh record, which is greater than any earlier LSA of the page. Uniqueness needs only that each insert is logged. The delete does not need to log: `RVOOS_DELETE` and `RVPGBUF_DEALLOC` happen to log anyway, but the insert's own advance already separates two incarnations. | source; supported by the `SuccessiveOccupants…` and `ReadDeliversNoBytesOfAChainThatReusedTheContinuationSlot` cases (the latter asserts `occupant.identity_stamp != tail.identity_stamp`) | 3, partly 4 |
| S3 | The reader holds at most one chunk-page latch at a time. In `oos_read` the head page is unfixed in the `{…}` block (2986–2992) before `oos_read_across_pages` runs (3001). In `oos_read_many` the head-page scope ends at 3128 and the continuations start at 3130. Inside `oos_fix_page_if_oos`, the volume-header and sector-table READ latches are taken and released inside `disk_is_page_sector_reserved` (4336, 4362–4365) before the OOS page is fixed. The reclaimer also holds at most one page. `oos_collect_chain_prefix` unfixes at 3551 before the next fix. `oos_delete_chain` holds one write latch per iteration (3678, `scope_exit` at 3689). It tries the header page in `oos_stats_update` only with a conditional latch (1118–1120). The reader waits unconditionally on one OOS page (R) and holds nothing else it could be waited on for. Any outer caller latch, such as a heap page, adds the same wait the head fix already had before this PR. | source | 2–3 |
| S4 | Nothing re-inserts a deleted chunk. `RVOOS_DELETE` has a NULL undo in `recovery.c:894–899` (redo-only). `RVOOS_INSERT` undo (`oos_rv_undo_insert`, 4758) only deletes. The only `spage_insert_for_recovery` is the redo of the exact logged chunk image (4783). `AbortAfterAMultiChunkReclaimRestoresNoChunk` and `InterruptedReclaimLeavesTheUntouchedChainWithItsStampForARerun` pass. | source; coordinator run | 2 and 4 |
| S5 | Every chunk written by a supported path passes the new checks (see the Q1 answer). | source; `IntactMultiChunkChainReadsBackThroughEveryLink` and the rest of the suite pass | 3 and 4 |

## 3. Interleavings (question 1)

Take a chain c0@P0.s0 [S0], c1@P1.s1 [S1], c2@P2.s2 [S2]. Reader R reads c0 under the P0 READ latch and unfixes it. The reclaimer W runs `oos_collect_chain_prefix` and then deletes c2, c1, c0, each under that page's WRITE latch (3661–3756). Each step is atomic with respect to the other actor because of the page latch.

| Schedule | Result |
|---|---|
| A: R reads c0; W deletes c2; R reads c1, then c2 | R reads c1 (live, stamp S1 matches). At c2, `spage_get_record` returns `S_DOESNT_EXIST` and R fails with `ER_HEAP_OOS_CORRUPTED_RECORD` (2737–2746) before any copy. `dest` holds only c0 and c1 payload, which belong to the chain `ref` names. |
| B: as A, then another transaction reuses (P2,s2) for chain Y | The stamp differs, because S_Y is at least the page LSA after c2's insert log, which is greater than S2. The check at 2883 fails before copy. |
| C1: P2 emptied; reader runs before the deallocation commit | The page is alive and the slot empty, so R fails with the same error as A. |
| C2: P2 deallocated | `ptype == PAGE_UNKNOWN`, so `oos_fix_page_if_oos` returns NULL (page_buffer.c 2611–2623, or the sector probe says invalid) and R fails in `oos_stale_page_read_error`. |
| C3: P2 reallocated as OOS and refilled at the same slot | The stamp is greater (S2). R fails at the stamp check. |
| C4: P2 reallocated as a non-OOS page | `ptype != PAGE_OOS`, so the page pointer is NULL (2688–2695) and R fails. |
| D: W finishes c0 first, then R reaches c1 | Same outcomes as A, B and C. |
| E: R passes c0 and c1, then W deletes c2 | Success when R got c2 before the delete. The bytes are the original chain's, because chunks are immutable (S1). |
| G: R holds P1 READ while W wants P1 WRITE | W waits only for R's memcpy. R holds no other latch and waits for nothing. No cycle. |

- **Same stamp on a reused slot:** with logging on, the schedules above never produce one (S2). With `log_No_logging` set (`log_append_redo_crumbs` early return) the page LSA does not advance, so equal stamps are possible. That is the documented policy (the comment at 2561–2572 and `OOS-CONTEXT.md` §2). SA `loaddb --no-logging` is single-process, so no concurrent reader exists.
- **LSA continuity across deallocate and reallocate:** a `NEW_PAGE` fix on a buffer miss resets the page LSA to NULL (`fileio_init_lsa_of_page`, page_buffer.c ~9354). The init functions then log, and the page LSA becomes the new record's LSA before any chunk is stamped.

## 4. Latch order and abort cases (questions 2 and 3)

- **Question 2:** the head page is unfixed before any continuation in both `oos_read` and `oos_read_many`. S3 gives the detail. The new per-continuation sector probe takes the same transient volume-header and sector-table READ latches the head fix already took. I found no new wait-for edge.
- **Question 3, rollback of the reclaimer:** it cannot be rolled back. The chunk deletes run in a commit postpone with redo-only records. A failure is a fail-stop and the restart reruns the postpone (`oos_reclaim_fail_stop` at 4290, 4322, 4345). A reader can only see the partial state (head intact, tail gone) of a value that was already declared dead. There is no reinsertion with the original header (S4).
- **Question 3, rollback of the inserter:** the undo of `RVOOS_INSERT` deletes the chunks, head first. A reader that copied the stub of an uncommitted row now gets a clean error at whichever chunk is missing. Before, it got an assert or foreign bytes.
- **Restart:** recovery has no concurrent readers. After restart, the rerun of `oos_rv_reclaim_on_postpone` calls `oos_delete` (4335) and re-walks the intact prefix by the same stamp rule.

## 5. Question 4: can a reader of a live value now get the error?

I found no such case. The new checks fail only when a chunk is absent, deallocated, retyped, carries a different stamp, sits at the wrong index, or has the wrong length. On a live, intact chain none of those is true (Q1).

- **Live chain, intact (any reader):** it reads as before.
- **MVCC reader with an older snapshot, old version:** `RVOOS_NOTIFY_VACUUM` is consumed only once no active snapshot predates the UPDATE's MVCCID (ADR-0008 decision 2, `OOS-CONTEXT.md` §3). The old chain is never reclaimed while that reader can reach it.
- **Replacement during UPDATE:** there is no in-place rewrite of a chunk. A new chain is inserted and the old one is dropped by postpone. A reader of the old stub sees the old chain intact until it is reclaimed.
- **A reader that races the reclaim of a dead value:** it gets the error, which the task accepts. Before the PR the same reader could pass the head and then read foreign bytes or hit the assert.
- **Callers:** `heap_oos.cpp:451, 861` and `heap_oos_value_ref.cpp:122` propagate the error and discard the partial `dest`. `heap_file.c:12379` frees the buffer on error.

## 6. Q1 answer: can a live, intact chain fail the new checks?

No. I found no path that can, with these safety facts:

1. **Chunk bytes are never rewritten after insert (S1).** The only writers are the three listed in S1, and the logged redo image is the same record that is on the page.
2. **The link carries exactly the stamp that was stored.** In `oos_insert_across_pages`, `next_chunk_stamp` is initialised to NULL_LSA for the tail (2469). Each chunk is built with the previous `next_chunk_oid` and `next_chunk_stamp` (2505) and inserted by `oos_insert_within_page` (2509). The carry-forward at 2526–2527 uses `chunk_identity_stamp`. That value comes from `identity_stamp_out = stamped_header.identity_stamp` (2608), which is the very header value stored in `oos_recdes` (2580) and passed to both `spage_insert` (2593) and the log (2607). So the link stamp always equals the stored chunk's own stamp, whatever the page LSA did.
3. **A chunk sharing a page with its predecessor is safe.** The loop writes the tail first. If chunk i lands on the page of chunk i+1, its stamp is the LSA after i+1's logged insert. The link still equals what was stored.
4. **The batch path writes single-chunk values only.** `oos_insert_many` sends chains larger than `max_chunk_size` to `oos_insert_across_pages` (2361–2365) and `oos_insert_single_page_batch` only handles small ones (header link NULL, 2270). Neither rewrites a header.
5. **Redo restores the logged image.** `oos_rv_redo_insert` (4770–4798) uses the logged type and data, so the stamp comes back unchanged. No other code restores a chunk.
6. **No-logging mode is self-consistent.** The stamp may repeat, but the stored link equals the stored stamp by (2), so a live chain still passes.
7. **Position and length match by construction.** `chunk_index` is `i` (2505). `total_data_length` is the full source length in every chunk (2505). Callers pass the full length: `dest.size()` in `oos_read` and `oos_read_many` (2971, 3136). The head already enforced the same length.
8. **A NULL stamp is an ordinary value.** The read loop ends on `OID_ISNULL(next_chunk_oid)`, not on the stamp (2849).
9. **No debug assert fires on a live chain.** `assert (expected_index != 0 || writer.written () == 0)` holds because heads use a fresh writer. `assert (oos_recdes.length >= OOS_RECORD_HEADER_SIZE)` holds for every record on an OOS page. A chunk is header plus a non-empty payload. The one other kind of record, the stats record on the header page, is `sizeof(OOS_HDR_STATS)`, which is far above 32 bytes.

The live-chain tests (`IntactMultiChunkChainReadsBackThroughEveryLink`, the existing 33 tests of that binary) pass in the coordinator's run.

## 7. Candidate findings

Neither is a code defect. Neither needs a fix before merge.

**C1, P3 (documentation consistency).**
- **Where:** `oos_try_reclaim_page_internal` comment, `oos_file.cpp:1588–1592`. This text is unchanged by the PR.
- **What:** it says "readers reach OOS chunk pages only via the head OOS OIDs … vacuum empties a chain's pages only after the owning version is invisible to every active snapshot — no reader can legally be walking them."
- **Why it matters:** the PR now states that snapshot-less readers can overlap the reclaim. The comment justifies not using `OLD_PAGE_PREVENT_DEALLOC` on a premise the PR contradicts.
- **Safety:** the code stays safe, because the overlapped reader uses the dealloc-tolerant fix and the reclaimer's conditional write fix skips a latched page.
- **Fix direction:** reword to "an overlapping snapshot-less reader may exist, and it is handled by the tolerant fix".
- **Evidence:** level 2. Not executed. Introduced by the interaction with this PR's stated premise, not by a code change.

**C2, P3 (operational observation).**
- **What:** a benign overlap now surfaces as a statement error `ER_HEAP_OOS_CORRUPTED_RECORD`, and `oos_error` always writes ERROR-level lines to the server log (`oos_log.hpp:154`).
- **Mitigation present:** the PR adds a hint string.
- **Why there is no retry:** there is none at this layer because `oos_read` has no heap reference to re-read the stub.
- **Scope:** only the MVCC-disabled and CDC readers named in the PR can hit it.
- **Evidence:** level 2. Not executed. Informational, with no suggested change.

## 8. Cleared risks and rejected hypotheses

- **Foreign bytes through a reused slot (logged mode):** rejected by S1 and S2, schedule table, level 3 plus the test results above.
- **Assert on a deallocated continuation page:** rejected. `pgbuf_fix_if_not_deallocated` and the `PAGE_OOS` check run before `spage_get_record`. `ReadFailsCleanlyAtADeallocatedContinuationPage` and `…ReusedAsFileMetadata` passed in a debug build.
- **Reader and reclaimer deadlock:** rejected (S3).
- **Stamp reuse via NEW_PAGE init or LSA reset:** rejected. Reset only happens before logged init records.
- **Stale link into the header-page stats record:** it would hit a record of at least 32 bytes, so no assert, and the stamp, index and length all have to match. That is not a practical collision.
- **Cyclic link loops forever:** now strictly bounded. `chunk_index` must equal the incrementing `idx`, and the empty-chunk check and the writer-overflow check are still there.
- **Compatibility with older chunk formats:** the base already writes the 32-byte header with link stamps, so this PR adds no new on-disk requirement.
- **Undo reinserting a chunk with its original header:** does not exist (S4).

## 9. Unresolved questions

1. **No real two-thread run.** The tests build the post-reclaim state sequentially. That is equivalent to a concurrent schedule because every chunk read is atomic under its latch and the head is deleted last (S1). A multi-thread stress test would need extra thread entries in the unit-test harness, and I did not write one.
2. **Sector probe to fix gap.** There is a window between the sector probe in `pgbuf_fix_if_not_deallocated` and the actual fix. It is pre-existing and shared with the head fix and the reclaimer's own `oos_fix_expected_chunk`. I did not look for a case where the sector is unreserved in that window.
3. **No-logging mode** can repeat stamps, as the policy states. I did not check whether any server-mode path runs with `log_No_logging` set.
4. **The MVCC-disabled reader premise** (it holds no instance lock during `oos_read`) is outside my scope. The HA reviewer should confirm it.
5. **Perf note for the storage and performance reviewer:** each continuation chunk now costs the sector probe, two cached volume-page fixes (stated in the new comments).

## 10. Probe for coordinator replay (not compiled, not executed)

It covers the one placement the PR's tests do not hit: a continuation page that is deallocated, reallocated to the same file and refilled at the same OID. It is meant to be appended inside `OosReadDuringReclaimTest` in a scratch copy, not in the worktree.

```cpp
TEST_F (OosReadDuringReclaimTest, ProbeReadFailsAtAContinuationPageReallocatedAndRefilledByAFollower)
{
  const std::size_t chunk = bridge_oos_get_max_chunk_size_within_page ();
  const std::string reclaimed_payload (2 * chunk - 50, 'A');
  const std::string follower_payload (reclaimed_payload.size (), 'B');
  const std::size_t length = reclaimed_payload.size () + 1;
  oos_chain_ref ref, tail;
  insert_and_reclaim_tail_only (reclaimed_payload, ref, tail);
  const VPID tail_page = { tail.head_oid.pageid, tail.head_oid.volid };
  ASSERT_EQ (xtran_server_commit (thread_p, false), TRAN_UNACTIVE_COMMITTED);
  std::vector<VPID> candidates = { tail_page };
  ASSERT_EQ (oos_reclaim_empty_pages (thread_p, oos_vfid, candidates), NO_ERROR);
  ASSERT_TRUE (page_is_deallocated (tail_page));

  oos_chain_ref follower;
  ASSERT_EQ (insert_with_stamp (oos_vfid, follower_payload, follower.head_oid, follower.identity_stamp), NO_ERROR);
  const OOS_RECORD_HEADER follower_head = peek_chunk_header (follower.head_oid);
  if (!OID_EQ (&follower_head.next_chunk_oid, &tail.head_oid))
    {
      GTEST_SKIP () << "follower tail did not land on the reclaimed tail slot";
    }
  ASSERT_FALSE (page_is_deallocated (tail_page));
  const OOS_RECORD_HEADER occupant = peek_chunk_header (tail.head_oid);
  EXPECT_FALSE (LSA_EQ (&occupant.identity_stamp, &tail.identity_stamp));
  EXPECT_TRUE (LSA_LT (&tail.identity_stamp, &occupant.identity_stamp)) << "page LSA must not regress across realloc";
  expect_both_reads_fail_cleanly (ref, length, 'A');
  std::string out;
  ASSERT_EQ (read_scalar (follower, length, out), NO_ERROR);
  EXPECT_STREQ (out.c_str (), follower_payload.c_str ());
}
```

- **Run:** after the coordinator rebuilds `test_oos_identity_stamp`, run `cd /home/vimkim/gh/cb/CBRD-27981-pr-8954 && direnv exec . ctest --test-dir build_preset_debug_gcc -R '^test_oos_identity_stamp$' --output-on-failure`.
- **Expected:** all pass, or the new case skips with the message above.
- **If it fails:** a failure of the `LSA_LT` line would break S2's monotonic-LSA claim across reallocation. A failure of `expect_both_reads_fail_cleanly` would mean a continuation-slot reuse leaks bytes.

**Files.** The change is in `/home/vimkim/gh/cb/CBRD-27981-pr-8954/src/storage/oos_file.cpp`, `/home/vimkim/gh/cb/CBRD-27981-pr-8954/src/storage/oos_file.hpp` and `/home/vimkim/gh/cb/CBRD-27981-pr-8954/unit_tests/oos/test_oos_identity_stamp.cpp`.