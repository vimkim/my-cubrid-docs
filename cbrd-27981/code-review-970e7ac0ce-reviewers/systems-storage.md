## Systems + Storage/performance review: PR #8954 (CBRD-27981)

**Coverage: partial.** The source analysis of my assigned paths is complete. No test has run against the new code: the coordinator's OOS ctest run listed `test_oos_identity_stamp` as Not Run, because its `oos_setup_db` fixture failed. Every claim that depends on execution is therefore at level 3 at most, except the struct sizes (level 4).

**Bottom line:** I found no defect introduced by this change. There is one P3 performance question, based on a cost model and not measured.

### Pinned identity
- `git rev-parse HEAD` = `970e7ac0cef0818e9ec605588cb7d3502f773423`. The merge base with `64f49d20…` is `64f49d205457b91858c125c99513f1e372ef15ef`. The worktree is clean.
- Diff: `src/storage/oos_file.cpp` (+227/−110 across hunks), `src/storage/oos_file.hpp` (comments only), and `unit_tests/oos/test_oos_identity_stamp.cpp` (+305).

### Paths inspected
- `oos_file.cpp`: `oos_read`, `oos_read_many`, `oos_read_across_pages`, `oos_read_within_page`, `oos_read_chunk_in_page`, `oos_check_chunk_header`, `oos_stale_read_hint`, `oos_stale_page_read_error`, `oos_fix_page_if_oos`.
- Insert paths: `oos_insert`, `oos_insert_many`, `oos_insert_single_page_batch`, `oos_insert_across_pages`, `oos_insert_record_in_fixed_page`, `oos_insert_within_page`, `oos_prepend_header`, and header page creation (~1170–1210).
- Recovery: `oos_rv_redo_insert`, `oos_rv_undo_insert`, `oos_rv_delete_chunk`, `oos_vpid_init_new`.
- Reclaimer: `oos_fix_expected_chunk`, `oos_collect_chain_prefix`.
- `oos_file.hpp`: `oos_record_header`, `oos_chain_ref`, `oos_hdr_stats`.
- Outside the assigned files:
  - `page_buffer.c`: `pgbuf_fix_if_not_deallocated_with_caller` at 16532, the PAGE_UNKNOWN switch at 2595–2624, the debug validation at 2315 and `pgbuf_is_valid_page` at 11992.
  - `disk_manager.c`: `disk_is_page_sector_reserved*` at 4294–4400, `disk_get_volheader_internal`, `disk_stab_cursor_fix`.
  - `slotted_page.c`: `spage_get_record`, `spage_get_record_data`, `spage_find_slot`, `spage_is_unknown_slot` at 4569.
  - Also: `byte_span_writer.hpp`, `error_manager.h` (`assert_release`), `oos_log.hpp`, the `recovery.c` RVOOS entries, the `log_applier.c` merged header at 5490, and the `heap_oos.cpp` callers of `oos_read_many`.

### Invariants and safety facts

**1. The head's expected length equals the old `writer.remaining()` in every path (level 3).**
- The old code asserted `writer.written()==0` and passed `static_cast<int>(writer.remaining())`. `remaining()` is `_dest.size() - _written` (`byte_span_writer.hpp:56-59`), so on a fresh writer it equals `dest.size()`.
- The new code passes `static_cast<int>(dest.size())` in `oos_read` (2966) and `static_cast<int>(requests[j].dest.size())` in `oos_read_many` (3108–3109). Both writers are freshly built from that same span.
- The continuation expected length is also unchanged: `expected_length` in `oos_read`, and `request.dest.size()` in `oos_read_many`.
- The int truncation for `dest.size() > INT_MAX` is the same before and after. `oos_read` has no INT_MAX guard, but that is not a regression.

**2. Aggregate initialization matches the struct field order (level 4 for the layout).**
- DWARF in the built `libcubrid.so.11.5` shows `struct oos_chain_ref { OID head_oid; LOG_LSA identity_stamp; }`. So `{ next_chunk_oid, next_chunk_stamp }` (3000, 3117) is correct.
- `oos_read_continuation { request, next_ref, head_payload_size }` matches its nested brace initialization at 3117–3118.

**3. Pages are unfixed on every path (level 3).**
- `oos_read_within_page` returns before any `scope_exit` when the fix fails or returns NULL. `oos_fix_page_if_oos` itself unfixes a page that is not PAGE_OOS.
- When the page is live, the `scope_exit` calls `pgbuf_unfix_and_init_after_check` on every return.
- The head page is unfixed (end of the block scope in `oos_read`, end of the group scope in `oos_read_many`) before any continuation is fixed. At most one OOS page is fixed at a time, as before.
- `oos_read_many` keeps its earlier behavior on partial failure. Completed requests stay filled. The failing request holds only bytes of chunks that passed the stamp check, because the check runs before the copy. The callers (`heap_oos.cpp:451`, `:861`) discard the buffers on error.

**4. Errors are set consistently (level 3).**
- A NULL page from the deallocation-tolerant fix has its ER_PB_BAD_PAGEID warning cleared (`page_buffer.c:16574-16580`). `oos_stale_page_read_error` then sets ER_HEAP_OOS_CORRUPTED_RECORD.
- A retyped page sets no error, and the caller sets ER_HEAP_OOS_CORRUPTED_RECORD.
- An empty or out-of-range slot: `spage_get_record` sets ER_SP_UNKNOWN_SLOTID, which the OOS error then overrides.
- I/O and interrupt errors propagate with their own codes, as before.

**5. The `assert(oos_recdes.length >= OOS_RECORD_HEADER_SIZE)` cannot fire on a stale link (sizes level 4, argument level 3).**
- DWARF: `sizeof(OOS_RECORD_HEADER)=32`, `sizeof(OOS_HDR_STATS)=264`.
- Only three code paths write to OOS pages:
  - `spage_insert` of chunks: always REC_HOME with `src_len + 32` bytes (2154).
  - The header stats record: 264 bytes, slot 0 (1194–1209).
  - `spage_insert_for_recovery` of the byte-exact logged image (4783).
- There is no `spage_update` in `oos_file.cpp`.
- No chunk has an empty payload. `oos_insert` and `oos_insert_many` reject `size()==0`. `oos_insert_across_pages` uses ceil division, so its tail chunk holds at least 1 byte. Every chunk is therefore at least 33 bytes.
- The page type is checked under the latch before the slotted-page header is read. `oos_vpid_init_new` sets the type and runs `spage_initialize` under the write latch, so a reader never sees a half-initialized page.
- Deallocation sets PAGE_UNKNOWN (asserted in the dealloc recovery path near `page_buffer.c:16460`).
- With PEEK, `spage_get_record` returns only S_SUCCESS or S_DOESNT_EXIST. S_DOESNT_FIT and S_ERROR occur only in COPY mode (3912–3933).
- Freed slots on an ANCHORED page have offset `SPAGE_EMPTY_OFFSET`. `spage_is_unknown_slot` (4587) turns that into S_DOESNT_EXIST, so REC_DELETED_WILL_REUSE and REC_MARKDELETED slots are never returned as records.
- A stale link to slot 0 of another file's header page (a reused page) reads the 264-byte stats record:
  - The stamp is taken from stats bytes 24–31 (`num_high_best`, `num_substitutions`). `identity_stamp` sits at offset 0x18 per DWARF.
  - That stamp is then checked against a real page LSA, then against the chunk index (VFID.volid plus padding), then against the length (VFID.fileid).
  - A false accept needs all three to match by chance.

**6. Loop termination and cycle protection are not weakened (level 3).**
- The old checks after the copy (`idx == chunk_index`, `total == expected`) were debug asserts plus a release error. They now run as errors before the copy, inside `oos_check_chunk_header`. Removing the asserts drops no condition. It only drops the debug crash, which a stale link could trigger.
- A cycle back to an earlier chunk fails the strictly increasing `chunk_index` check.
- Each iteration must also append at least 1 byte (the empty-chunk check at 2846) to a writer of finite capacity, and `append` fails on overrun.

**7. Debug and release behavior**

| Situation | Before (debug) | Before (release) | After (both builds) |
|---|---|---|---|
| Stale link to a reused slot | Crashed on the debug index/length assert | Returned ER_HEAP_OOS_CORRUPTED_RECORD, after copying the reused slot's payload into `dest` | Stamp-check error before any copy |
| Stale link to a deallocated page | `assert(false)` (`page_buffer.c:2603`), or the page-validation assert on an unreserved sector (12010) | ER_PB_BAD_PAGEID | ER_HEAP_OOS_CORRUPTED_RECORD |
| Stale link to a retyped page | Read the page as a slotted page with no type check | Same as debug | Rejected by the type check |

There are now two debug-only extras:
- Debug builds run the sector probe twice per chunk: once in `pgbuf_fix_if_not_deallocated`, and again in the FETCH page validation inside `pgbuf_fix`.
- The new assert `expected_index != 0 || writer.written()==0` holds by construction.

### Q1: Can a live, intact chain fail the new continuation checks?
No. Evidence is level 3; the execution check is pending.

**The safety fact:** the stamp stored in a link and the stamp stored in the chunk it names come from the same variable, and nothing rewrites a chunk header after insert.

- **Same variable.** `oos_insert_record_in_fixed_page` sets `stamped_header.identity_stamp = *pgbuf_get_lsa(page_ptr)` (2577). It writes that value into the record image (2581 via `oos_prepend_header`) and returns the same value as `identity_stamp_out` (2614). `oos_insert_across_pages` writes chunks tail first and assigns `next_chunk_stamp = chunk_identity_stamp` (2527). The next chunk it writes (index i−1) carries that value in its header `{total_data_length, i, next_chunk_oid, next_chunk_stamp, NULL_LSA}` (2505). So for every link, the stored stamp is exactly the stamp of the chunk it names. `total_data_length` is the same in every chunk, and `chunk_index` counts up from 0 at the head.
- **Only one path writes multi-chunk chains.** `oos_insert_across_pages` is reached from `oos_insert` (2222) and `oos_insert_many` (2364). `oos_insert_single_page_batch` writes only single-chunk records `{len, 0, NULL OID, NULL_LSA, NULL_LSA}`.
- **No header rewrite after insert.** The only page writers in `oos_file.cpp` are `spage_insert`, `spage_delete`, `spage_insert_for_recovery`, and `spage_initialize`.
  - RVOOS_INSERT redo reinserts the logged image byte for byte, stamp and link included (4770–4790).
  - RVOOS_INSERT undo deletes the chunk.
  - RVOOS_DELETE is redo-only, with no undo (`recovery.c:894-899`), so nothing ever restores a chunk image with different bytes.
  - The HA slave strips the merged header (`log_applier.c:5488-5490`), and the slave's own `oos_insert` issues fresh stamps on a consistent chain.
- **Chunks on the same page.** A full chunk is `DB_ALIGN_BELOW(spage_max_record_size(), 8)` bytes, so it needs an empty page. Under the current insert path no two chunks of one chain share a page. If they ever did, each chunk would still get its own pre-append page LSA, and the link would still match.
- **Logging disabled.** Stamps may repeat, but link and chunk still hold the same value. That case can produce a false negative (a documented precondition), never a false positive.
- **Corroboration.** The reclaimer already applies the identical link-stamp check to every continuation (`oos_fix_expected_chunk` 3494, `oos_collect_chain_prefix` 3588–3589). If links on live chains mismatched, multi-chunk reclaim would already leak chunks.
- **Rollback.** Undo removes the head first, because the head was logged last. A reader that then fails at a continuation is reading a dead chain, so the error is correct.

**Still unproven:** the execution check. `IntactMultiChunkChainReadsBackThroughEveryLink` and the existing multi-chunk read tests (`test_oos`, `test_oos_boundaries`, `test_oos_reclaim`) have not run.

### Commands run
1. Pinned identity (cwd: the worktree), exit 0:
   `git rev-parse HEAD; git merge-base HEAD 64f49d20…; git status --short; git diff --stat …`
   ```
   970e7ac0cef0818e9ec605588cb7d3502f773423
   64f49d205457b91858c125c99513f1e372ef15ef
    src/storage/oos_file.cpp | 227 +++++++++++----------
    src/storage/oos_file.hpp |  24 ++-
    unit_tests/oos/test_oos_identity_stamp.cpp | 305 +++++++
   ```
2. Struct layout from the debug build's DWARF (cwd: the worktree), exit 0 (the printed EXIT is that of the `tail` pipe; gdb printed every value):
   `timeout 120 gdb -batch -nx -ex 'p sizeof(OOS_RECORD_HEADER)' -ex 'p sizeof(OOS_HDR_STATS)' -ex 'p sizeof(oos_chain_ref)' -ex 'ptype oos_chain_ref' -ex 'p &((OOS_RECORD_HEADER*)0)->identity_stamp' -ex 'p &((OOS_RECORD_HEADER*)0)->next_chunk_stamp' build_preset_debug_gcc/cubrid/libcubrid.so.11.5`
   ```
   $1 = 32
   $2 = 264
   $3 = 16
   type = struct oos_chain_ref { OID head_oid; LOG_LSA identity_stamp; }
   $4 = (LOG_LSA *) 0x18
   $5 = (LOG_LSA *) 0x10
   ```
3. I read the coordinator's `evidence/ctest-oos.log` (mtime 13:09:36) and ran no ctest myself:
   ```
   2/78 Test #2: oos_setup_db ...***Failed
   oos_db_common.sh: line 33: CUBRID_DATABASES: CUBRID_DATABASES must be set
   7/78 Test #30: test_oos_identity_stamp ...***Not Run
   ```
   `build.log` ends with "Build failed. Installation was not attempted. EXIT=1". Every DB-fixture OOS test is Not Run, so none of the new tests have run.

### Candidate findings

**S-1 (proposed P3; source-only performance concern, cost model, not measured): each continuation chunk now costs three page-buffer fixes instead of one.**
- **Location:** `oos_file.cpp` `oos_read_within_page` (the new call to `oos_fix_page_if_oos`), which calls `pgbuf_fix_if_not_deallocated` → `disk_is_page_sector_reserved`.
- **What it adds:** a fix of the volume header page (`disk_get_volheader_internal`), a fix of the sector-table page (`disk_stab_cursor_fix`), and save/restore of the interrupt flag and wait time (`logtb_set_*`).
- **Model, cached workload:** a chunk carries about 16 KB of payload (16 KB pages).
  - A 1 MiB value has about 65 chunks. Fixes per read go from about 67 to about 195, roughly 2.9×.
  - A two-chunk value goes from 4 fixes to 6.
  - An uncontended hit fix/unfix costs about 0.1–0.3 µs, against about 1–2 µs to copy each 16 KB chunk. Estimated CPU overhead on fully cached large-value reads is about 10–40%. It is negligible when chunks are read from disk.
  - The volume-header page is shared by every OOS read on that volume, so many concurrent readers would hit the same page-buffer latch counter. I have not quantified that contention.
- **Visible side effect:** PSTAT_PB_NUM_FETCHES and the SQL trace's OOS and scan "fetch" counts rise by 2 per continuation chunk.
- **Attribution:** introduced by this change. The head already paid this cost since CBRD-26950; continuations did not.
- **Mitigating fact:** the probe matters for correctness. Sectors are released only when a file is destroyed, and pages in a released sector can keep a stale PAGE_OOS image. Without the probe, debug FETCH validation would assert on such a page.
- **Suggested direction:** only if a benchmark shows it matters, e.g. probe only when `pgbuf_fix(OLD_PAGE_MAYBE_DEALLOCATED)` cannot rule the page in. This is a design trade-off, not a required fix.
- **Next check:** time `oos_read` of a 1 MiB value (cached) on base versus head, at 1 and N threads, in a release build. Also have the TC/test reviewer check whether any testcase answer file records trace fetch counts for multi-chunk OOS values.
- **Evidence level:** 2–3. Not executed.

### Cleared risks and rejected hypotheses
- **Expected length differs from the old `remaining()` value:** rejected (fact 1).
- **Brace-initialization order swaps OID and stamp:** rejected (fact 2, from DWARF).
- **Page leak or double unfix on the new error paths:** rejected (fact 3).
- **The length assert is reachable through a stale link:** rejected (fact 5). This includes the header-page stats record, REC_DELETED_WILL_REUSE and REC_MARKDELETED slots, empty payloads, and S_DOESNT_FIT/S_ERROR under PEEK.
- **Lost cycle protection:** rejected (fact 6).
- **False positive on intact chains:** rejected by source argument (Q1). Execution is pending.
- **Latch-order risk from the new volume-header and sector-table fixes:** no new risk. No page is held when a continuation is fixed, and the head path already made these fixes.

### Pre-existing behavior, not caused by this change
- **Release-build notification on freed slots.** In release builds, `spage_is_unknown_slot` (`slotted_page.c:4579-4590`) logs an ER_FAILED_ASSERTION notification for an empty or out-of-range slot. A stale link to a freed continuation slot, now described as an expected race outcome, triggers it. The old continuation path and stale-head reads already did.
- **Debug race window in `pgbuf_fix_if_not_deallocated`.** Between its sector probe and the debug FETCH validation, a concurrent file destroy could release the sector and trip `pgbuf_is_valid_page`'s assert. This window is generic to that function. The PR narrows the continuation path's exposure, which used to have no probe at all.
- **`oos_error` output.** It goes to `_er_log_debug`, so it only appears when `er_log_debug` is enabled.

### Unresolved questions
1. Execution evidence is missing. Replay once the OOS DB fixture works; it needs an installed `$CUBRID` and `CUBRID_DATABASES`, e.g. after `source .cub-workenv/env.sh` following an install:
   `cd /home/vimkim/gh/cb/CBRD-27981-pr-8954 && direnv exec . ctest --test-dir build_preset_debug_gcc -R '^(oos_setup_db|test_oos_identity_stamp|test_oos|test_oos_boundaries|test_oos_reclaim|test_oos_delete|oos_cleanup_db)$' --output-on-failure`
   - Expected: all pass, in particular `OosReadDuringReclaimTest.*`, which covers intact 4-chunk chains, link stamp equal to chunk stamp, and stale continuation cases.
   - The current blocker is the build failure (EXIT=1, which the coordinator attributes to the vacuum test targets this PR does not touch). Installation was never attempted, so the fixture has nothing to run against.
2. S-1 needs a measurement and a TC trace-count check.

### Budget
About 35 tool calls. Coverage is **partial** only because the Q1 safety fact still lacks execution evidence. The source analysis is complete.