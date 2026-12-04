<!-- Saved verbatim by the coordinator from the in-process subagent's final text (model: opus, effort xhigh). -->
## Concurrency + Recovery review: PR #8954 (CBRD-27981), head 2096884a17

**Verdict:** I found no P0–P2 defect. The fix closes the gap where a reader overlapping a reclaim could return another chain's bytes. It does not reject valid data and adds no deadlock or new latch order. There are two P3 candidates, both documentation or diagnostics.

**Evidence limits:** everything here comes from reading source (evidence level 2–3). Per my instructions I built nothing and ran no tests or databases. The test results quoted below come from the author's investigation document; I did not replay them.

### 1. Pinned identity
```
$ git rev-parse HEAD                        -> 2096884a17d572f13416b03a29e95679e0172c0d   (matches pin)
$ git merge-base HEAD 64f49d2054...         -> 64f49d205457b91858c125c99513f1e372ef15ef   (matches pin)
$ git status --short                        -> (clean)
patch.diff: 626 lines, changes oos_file.cpp, oos_file.hpp, unit_tests/oos/test_oos_identity_stamp.cpp
```
OOS spec: `/home/vimkim/gh/cubrid-oos-context/OOS-CONTEXT.md`, SHA-256 `78b064ff…4198`. This is the same fingerprint the investigation document cites. I read §2–§4.

### 2. Paths inspected
- **Reader:** `src/storage/oos_file.cpp` 2669–2700 (`oos_fix_page_if_oos`), 2703–2880 (`oos_stale_page_read_error`, `oos_read_chunk_in_page`, `oos_read_within_page`, `oos_read_across_pages`, `oos_check_chunk_header`), 2952–3150 (`oos_read`, `oos_read_many`). Base version for comparison: `64f49d2054:oos_file.cpp` 2784–2846. Base used a plain `pgbuf_fix(OLD_PAGE)` at 2789 and `assert(idx == header.chunk_index)` at 2823, after the payload was already copied.
- **Reclaimer:** 3404–3760 (`oos_fix_expected_chunk`, `oos_collect_chain_prefix`, `oos_delete_chain`), 3841 (`oos_delete`), 4213–4370 (`oos_resolve_intent_vfid`, `oos_rv_reclaim_on_postpone`).
- **Insert paths:** 2189–2245 (`oos_insert`), 2247–2310 (`oos_insert_single_page_batch`), 2313–2410 (`oos_insert_many`), 2444–2545 (`oos_insert_across_pages`), 2549–2610 (`oos_insert_record_in_fixed_page`), 2613–2665 (`oos_insert_within_page`), 3159–3185 / 3327–3345 (page allocation and `oos_vpid_init_new`).
- **Recovery:** 3353–3393 (insert/delete logging), 4708–4784 (`oos_rv_delete_chunk`, `oos_rv_redo_delete`, `oos_rv_undo_insert`, `oos_rv_redo_insert`), `src/transaction/recovery.c` 888–925.
- **Page buffer:** `page_buffer.c` 16532–16580 (`pgbuf_fix_if_not_deallocated`) and 2585–2628 (deallocation check after the latch, on both the lock-free and normal paths). `disk_manager.c` 4309–4400 (`disk_is_page_sector_reserved`, `disk_is_sector_reserved`) and 1958–2060 (volume expansion releases the volume header before its I/O).
- **Log append:** `log_manager.c` 188 (`LOG_NEED_TO_SET_PAGE_LSA`) and 2578–2587 (appending sets the page LSA).
- **Callers:** `heap_oos.cpp` 445–456 and 855–866, `heap_file.c` 12379–12390, `heap_oos_value_ref.cpp` 105–125, `locator_sr.c` 7196–7240, `log_applier.c` 5328–5515.
- **Other:** the new unit tests, and the TLA+ model `/home/vimkim/.agents/skills/cubrid-verify-vacuum-slot-undo/model/VacuumSlotUndo.tla`. Its actions cover vacuum, the reclaimer, inserters, crash and recovery. **It has no reader actor**, so it says nothing about this PR's reader guarantee. I did not run it.

### 3. Invariants and safety facts

| ID | Safety fact | Evidence | Level |
|---|---|---|---|
| S1 | Writer invariant: in every chain, each link's `next_chunk_stamp` is exactly the `identity_stamp` stored in the chunk it points to. Its `chunk_index` is that chunk's position, and every chunk stores the same `total_data_length`. | See §5 | 3 |
| S2 | Different occupants of one slot carry different stamps when logging is on. A stamp is the page LSA read under the write latch (2577). Every OOS insert or delete is a logged page operation that moves the page LSA forward (`log_manager.c:2580-2587`; RVOOS_INSERT and RVOOS_DELETE are not pageless records). Re-initialising a page is logged as well (`oos_vpid_init_new` 3337). | Source | 2–3 |
| S3 | OOS records are never changed in place. In `oos_file.cpp`, the only slotted-page calls that change records are `spage_insert` (1200 header, 2593 chunk), `spage_delete` (3707, 4713) and `spage_insert_for_recovery` (4770). There is no `spage_update`. | grep output in §5 | 2 |
| S4 | The reader holds at most one OOS page latch at a time. It never asks for a latch while holding an OOS page latch. | `oos_read` unfixes the head at 2979 before `oos_read_across_pages` at 2988. Each `oos_read_within_page` unfixes through `scope_exit` before returning. `oos_read_many` closes the head-page block at 3115 before its continuation loop at 3117. | 3 |
| S5 | `oos_fix_page_if_oos` latches the volume header page and one sector-table page, both READ, and releases both before fixing the target page. It does this with no OOS page latched by the reader. It never touches the OOS file header page. | `disk_manager.c` 4309–4362 (unfix at exit) and the stab cursor unfix; reader call sites per S4 | 3 |
| S6 | Deallocation is detected after the latch is taken, so a page deallocated between the sector probe and the fix still comes back as NULL. | `page_buffer.c:2589-2621` (`OLD_PAGE_MAYBE_DEALLOCATED` unfixes and returns NULL with a warning, which `pgbuf_fix_if_not_deallocated` clears). The lock-free read path also goes to `fast_path` (2387). | 2 |
| S7 | Each chunk check (stamp, then index, then length) runs before `writer.append`, and none of the outcomes asserts. | 2763–2775, 2864–2896 | 2 |
| S8 | The read path writes no log and dirties no page. | No `log_append*` or `pgbuf_set_dirty` in 2703–3150 | 2 |

**Why a reader at page granularity sees only safe states (level 3):** at step k the reader looks at one page under a READ latch. Reclaimers, inserters and page reclaimers change that page only under a WRITE latch, so the reader always sees a whole page state. Its decision depends only on the link from step k−1 and that page state. The slot can be in five states:
- **(a)** The original chunk. With S2 and S3, this is the only state where the stamp matches, and the bytes are still the chain's own.
- **(b)** The slot is empty.
- **(c)** The slot was reused. With S2 the stamp differs.
- **(d)** The page was deallocated or retyped. `oos_fix_page_if_oos` returns NULL.
- **(e)** The page was reallocated as an OOS page. This reduces to (b) or (c).

Every state except (a) fails with `ER_HEAP_OOS_CORRUPTED_RECORD` before any byte of that chunk is copied. So every interleaving ends in one of two ways: the whole original value, or an error with only the chain's own leading bytes in `dest`.

The new single-threaded tests build states (b), (c), (d), a page retyped to PAGE_FTAB, and an intact 4-chunk chain. The author reports level 4 results for these in `/home/vimkim/gh/my-cubrid-docs/cbrd-27981/reader-overlap-analysis.md`, under "검증" (Verification). I did not replay them.

### 4. Schedules (chain C: head H at A.a with stamp sH; tail T at B.b with stamp sT; H's link is (B.b, sT))
Actors: R = reader with no snapshot (the non-MVCC `_db_ha_apply_info` scan, or CDC/flashback); D = `oos_delete_chain`; I = an inserter; P = `oos_try_reclaim_page_internal` / `oos_reclaim_empty_pages`.

- **S-1, deleted continuation**
  1. R: volume header R → stab R → release → A READ. H passes its checks, the payload is copied, the link is read, and A is unfixed.
  2. D collects A (READ) and B (READ), then fixes B WRITE, re-checks sT, logs RVOOS_DELETE, runs `spage_delete(b)`, and unfixes.
  3. R: volume header R → stab R → B READ. `spage_get_record` returns S_DOESNT_EXIST, giving -1398. `dest` holds only H's bytes.
  - Base code gave the same result.
- **S-2, slot reuse (ABA)**
  1. Steps 1–2 as in S-1. B's LSA is now L_del, which is greater than sT.
  2. I: header page W, then B with a conditional W latch. The new stamp is LSA(B), which is at least L_del. `spage_insert` reuses slot b, the insert is logged, and B is unfixed.
  3. R: B READ. The stamp ≠ sT, so -1398 comes back before the copy.
  - Base code returned I's bytes with NO_ERROR when the index and length matched. The new test `ReadDeliversNoBytesOfAChainThatReusedTheContinuationSlot` covers this.
- **S-3, page deallocated**
  1. After S-1, B is empty. P takes B WRITE (conditional), calls `file_dealloc`, commits the sysop, and B's page type becomes PAGE_UNKNOWN.
  2. R: the sector is still reserved, so `OLD_PAGE_MAYBE_DEALLOCATED` hits PAGE_UNKNOWN after the latch and returns NULL. R reports -1398 through `oos_stale_page_read_error`.
  - Base code: a debug build asserted at `page_buffer.c:2604`; a release build returned ER_PB_BAD_PAGEID.
- **S-4, page reused as PAGE_FTAB:** the page-type check under the latch gives -1398. The page is never parsed as a slotted page.
- **S-5, chain of 3 or more chunks with tail-first deletion:** D deletes the tail first, so the chunks still present always form a prefix starting at the head. R reads forward. It either reads every chunk before D's first delete reaches it, which returns the correct old value of a chain already decided dead, or it meets the first missing chunk and reports -1398.
- **S-6, rollback of an insert (undo deletes the head first):** this is covered by the same states (b), (c) and (e).

**Deadlock:** none. By S4 and S5, R never waits while holding an OOS or disk page latch. The only latch a caller may hold is a heap page READ latch in PEEK scans. The resulting order heap → disk → OOS matches vacuum's order: heap WRITE, then `oos_fix_expected_chunk` → `oos_fix_page_if_oos`. D and I never fix a heap page while holding an OOS page; `oos_insert` releases its page through `auto_unfix` before the heap insert. The postpone reclaimer runs with `pgbuf_force_latch_wait` and no interrupts. It cannot be starved, because R holds a READ latch only for the length of a memcpy.

The PR adds no new latch kind. The head read already did the same volume-header and stab fixes; the PR repeats them once per continuation chunk. The volume header is released before expansion I/O (`disk_manager.c` ~2039 `pgbuf_set_dirty_and_free`, then `fileio_expand_to` at 2057), so these fixes have no long stall.

### 5. Shared challenge question: can the new checks reject valid live data?
**Independent answer: No (level 3).**

The link stamp is written in exactly one place, and it is a copy of the value stored in the chunk:
```
$ grep -n "next_chunk_stamp\|identity_stamp_out = \|stamped_header\|chunk_identity_stamp" src/storage/oos_file.cpp
2469:  LOG_LSA next_chunk_stamp = NULL_LSA;
2505:      OOS_RECORD_HEADER header{total_data_length, i, next_chunk_oid, next_chunk_stamp, NULL_LSA};
2508:      LOG_LSA chunk_identity_stamp = NULL_LSA;
2510:					   chunk_identity_stamp);
2527:      next_chunk_stamp = chunk_identity_stamp;
2577:  stamped_header.identity_stamp = *pgbuf_get_lsa (page_ptr);
2580:  int err = oos_prepend_header (src, stamped_header, oos_recdes);
2608:  identity_stamp_out = stamped_header.identity_stamp;
(other hits are readers: 2843, 2987, 3104, 3576)
```

**1. Producing the stamp.** At 2577 the stamp goes into the record image that is inserted at 2593 and logged with the same `oos_recdes` at 2607 (`oos_log_insert_physical` logs `recdes->data`). Line 2608 returns that same value. Line 2527 copies it into the next link, which is written at 2505 and is itself part of the next logged image. The chunk index is `i` and the length is `src.size()` for every chunk (2505). The reader expects index `idx` starting at 1 (2819) and the full `dest.size()` as length (2988, 3123). Before this PR those two checks already existed, as an assert followed by an error (base 2823–2833); the PR only moves them before the copy.

**2. Every insert path goes through 2549.**
- `oos_insert` reaches it through 2215 (single chunk, NULL link) or 2444.
- `oos_insert_many` reaches it through 2364 (`oos_insert_across_pages`) or 2270 (single-page batch, NULL link).
- The HA applier and replica call `oos_insert` (`locator_sr.c:7235`). The slave stamps its own chunks; `log_applier.c:5488-5490` explicitly removes the master's header.
- The heap layer calls `oos_insert_many` (`heap_oos.cpp:937`).
- Only `oos_file.cpp` writes chunk headers: `grep OOS_RECORD_HEADER src/` finds no other writer.

**3. No relocation or in-place update (S3).** Slotted-page compaction moves bytes but keeps the slot id and the bytes. The only chain walkers are the reader (2842) and the reclaimer (3575).

**4. Recovery.**
- Redo of RVOOS_INSERT inserts the exact logged image, stamps included (`oos_rv_redo_insert` 4757–4784, through `spage_insert_for_recovery`).
- Undo of RVOOS_INSERT is a delete (4745).
- RVOOS_DELETE is redo-only, with a NULL undo function (`recovery.c:894-899`; `oos_log_delete_physical` uses `log_append_redo_data`). Nothing writes a deleted chunk back, and the old RVOOS_DELETE undo through `spage_insert_for_recovery` no longer exists.
- `RVVAC_HEAP_RECORD_VACUUM` undo touches heap records only.

**5. No-logging loads.** A stamp may repeat because the page LSA does not advance, but the link still equals the stamp because 2527 copies it byte for byte. NULL compared with NULL succeeds: `LSA_EQ` compares the fields, and NULL_LSA equals NULL_LSA. The loop ends on `OID_ISNULL(next_chunk_oid)` (2820), not on the stamp. A chain loaded without logging and reclaimed later with logging on is still protected, because the logged delete moves the page LSA past the repeated stamp.

**6. Legacy layouts.** `next_chunk_stamp` exists from the first OOS commit on this line (`git log -S next_chunk_stamp -- oos_file.hpp` → `68a9c7766f [CBRD-26357] … (#7990)`). Boot refuses databases from other storage formats (`boot_sr.c:2362` `disk_check_storage_format`; `DISK_STORAGE_FORMAT_REVISION 2`). No supported database has chains without link stamps.

**7. False "page gone" or wrong page type on a live chunk page.** This cannot happen. The sectors of a live file are reserved. Live data pages are PAGE_OOS (`oos_vpid_init_new` 3332). `oos_page_is_reclaimable_empty` deallocates only pages that are empty under the WRITE latch (1548).

Corroboration: since ADR-0008 the reclaimer has made the same link-stamp walk (3561–3576). Mismatched link stamps on live chains would already have shown up as orphaned chunks in the reclaim tests.

### 6. Recovery check
- **During restart recovery:** no reader runs. User queries, CDC and the HA applier start only after recovery. `RVOOS_RECLAIM_POSTPONE` reruns finish while committed-with-postpone transactions are being completed, before clients connect. The read path writes no log (S8).
- **After a crash part-way through a reclaim:** durable state before the crash: RVOOS_DELETE for the tail is flushed and the head's is not. After redo: the head is present and the tail is gone. Postpone reclaims are rerun to completion before any reader can start. The vacuum notification consumer may leave the head and a prefix online until its log block runs again (the CBRD-28377 deferral). The only readers that can still reach such a chain are CDC and flashback, through log images; no MVCC snapshot is older than the UPDATE that dropped the chain. Those readers now get -1398 (states b, c, d).
- **Asserts left on that path:**
  - `assert(oos_recdes.length >= OOS_RECORD_HEADER_SIZE)` at 2751 cannot fire. Every record on a PAGE_OOS page is at least 32 bytes: chunks are 32 bytes plus at least 1, and `OOS_HDR_STATS` is much larger.
  - `assert(expected_index != 0 || writer.written() == 0)` covers the head only, and is an internal invariant.

### 7. Candidate findings

**CR-1: P3, documentation precision**
- **Location:** `src/storage/oos_file.hpp:233-246`, the `oos_read` contract in the changed hunk.
- **Failure:** the contract says a read "never delivers another chain's bytes" and fails at the first reused continuation "instead of returning bytes of another chain", with no condition attached. That guarantee rests on stamps being unique across slot reuse. Spec §2 ("Accepted logging policy") and `oos_insert_record_in_fixed_page` Invariant 2 make that uniqueness a guarantee for logged operations only. The reclaimer's contract in the same header says "as long as the chain was written with logging enabled"; the `oos_check_chunk_header` comment mentions the no-logging case.
- **Reachability:** reuse during a no-logging run (`log_is_no_logging()`, i.e. SA loaddb). In that mode a reader cannot overlap the reuse anyway, so no user impact.
- **Change's role:** it extends the unconditional wording to continuation chunks.
- **Fix:** add "for chains written with logging enabled (see the stamp invariants in oos_file.cpp)" to the `oos_read` contract.
- **Evidence:** level 2. No execution needed.

**CR-2: P3, diagnostics or open question (not a defect)**
- **Behaviour:** a normal overlap between a reader and a reclaim now ends in `ER_HEAP_OOS_CORRUPTED_RECORD` plus `oos_error` lines. Before, it gave foreign bytes, an assert, or ER_PB_BAD_PAGEID. The error code is in `call_stack_dump_error_codes` (`system_parameter.c:6229`), and operators cannot tell this race from real corruption.
- **Context:** this follows the existing CBRD-26950 policy for stale head references and the JIRA definition of done ("end with -1398, no retry").
- **Suggestion, optional:** a distinct `oos_error` wording or counter for "link mismatch at chunk k>0" would help triage. Coordinator's call whether to raise it.

I found no P0, P1 or P2 candidates.

### 8. Cleared risks and rejected hypotheses
- **H1, ABA where the reused stamp equals the old link stamp:** rejected under logging by S2. Deallocating and reallocating a page keeps the LSA moving forward because `RVPGBUF_NEW_PAGE` is logged at 3337. The remaining exposure, an exact LSA collision after offline log recreation (spec Invariant 3), is the same as the head check already has and is not new.
- **H2, page reallocated to another OOS file:** the page type is PAGE_OOS, but the stamp differs (S2), so the read fails. A reused page that becomes the new file's header page, slot 0 holding `OOS_HDR_STATS`, needs `file_destroy` to release sectors first, and its bytes 24–32 would have to equal the link stamp. Negligible, and the head read has the same exposure.
- **H3, a sector released between the sector probe and the fix:** the page type is checked after the latch (S6). This window was already there for the head fix.
- **H4, deadlock or a new latch order:** rejected (S4, S5, §4).
- **H5, loss of debug asserts for real continuation corruption (stamp matches, index or length does not):** this is a deliberate policy. It matches the head check and `oos_collect_chain_prefix` 3550–3557. No-logging stamp repeats make "stamp matches" insufficient to prove corruption.
- **H6, `oos_read_many` continuation lengths:** the expected length is the full `dest.size()` (3123) and the writer is a subspan (3120). Both are consistent with the head check.
- **H7, callers using `dest` after an error:** all three paths free the buffer or propagate the error: `heap_file.c:12380-12389`, `heap_oos.cpp:451-455`, `heap_oos.cpp:861-864`.
- **H8, no-logging NULL stamps:** consistent, as shown in §5 item 5.

### 9. Open questions and cheapest decisive checks
1. **Replay the 5 new tests (unproven by me):**
   - Run `ctest -R test_oos_identity_stamp` on a debug build at 2096884a17.
   - Revert only `oos_file.{cpp,hpp}` to 64f49d2054 and rerun. Put the build tree's `sa` first in `LD_LIBRARY_PATH`; the author's first base run silently used the installed library.
   - Expected: on base, the reuse test fails with rc 0 and the two page tests abort at `page_buffer.c:2604` and `slotted_page.c:3871`. At head, all pass.
2. **Confirm S1 under real workloads:** read the PR's gha-ci SQL, shell and medium OOS suites once they finish. Any mismatch between a link stamp and its chunk would show up as -1398 on ordinary multi-chunk reads.
3. **Optional extra coverage:** a 3-chunk chain with `oos_test_fail_reclaim_after_chunk_deletes(1)` and `(2)`, asserting the reader fails and that `dest` holds only chunk 0 (and chunk 1) bytes. No test today has a reader that passes an intact middle chunk and then fails.
4. **For the HA reviewer, out of my scope:** CDC behaviour when `heap_attrinfo_read_dbvalues` returns -1398. This already happens on base for fully reclaimed heads; CBRD-26939 (#8913) removes the path.

### 10. Coverage and budget
- **Interleavings** (reader against the reclaimer, inserters, page deallocation and rollback undo): **complete** at source level (level 3); no concurrent execution.
- **Link-stamp invariant across all writers, including recovery redo and undo, the HA replica, no-logging and legacy layouts:** **complete** at level 3.
- **Recovery** (restart, part-way reclaim, errors not asserts): **complete** at level 2–3.
- **Execution evidence:** none by me, because the instructions forbid build and run. The new-test results are the author's and not replayed.
- **TLA+ model:** read only, not run. It has no reader actor.
- **Budget:** within the ~60-minute target. I stopped once the assigned invariants had enough evidence.
