# Recovery + HA reviewer report: CUBRID PR #9033 (CBRD-28312)

<!-- Saved verbatim by the coordinator from the in-process subagent's final text (sonnet / xhigh). HTML entities decoded. -->

Coverage: **complete** for assigned items 1–5. No change-introduced defect was found in recovery or HA. One P3 side observation (RH-1) is outside my assigned paths.

## 1. Pinned identity (verified)
- Checkout: `/home/vimkim/gh/cb/CBRD-28312-pr-9033`. `git rev-parse HEAD` gave `2a3afdeaf918412d3dfae67b2cdb214da55b6b0f`. `git status --short` was empty.
- Merge base `git rev-parse e228a2a9d0` gave `e228a2a9d0342c4c0c04950932300f467a1d3a5c`.
- `gh-pr-info` returned PR 9033, OPEN, `headRefName` CBRD-28312, `baseRefName` develop, `headRefOid` equal to the pinned head. `AGENTS.md` and `/home/vimkim/my-cubrid/CUBRID.md` exist. `AGENTS.user.md` is absent (skipped).
- This is a review checkout, so I did not commit or push anything. I did not build the engine, run cmake or ctest, or modify the source checkout.
- CI context from `gh pr checks`: debug and release builds pass. The test suites were still pending when I looked.

## 2. Paths inspected
- `src/storage/oos_file.cpp` (pack, unpack, the three `oos_log_*_intent` functions and wrappers, `oos_insert_record_in_fixed_page`, `oos_prepend_header`, `oos_insert`, `oos_insert_many`, `oos_insert_across_pages`, `oos_log_insert_physical`, `oos_rv_reclaim_on_postpone`, `oos_rv_update_drop_on_postpone`).
- `src/storage/heap_oos.cpp` (publish, finalize, collect_dropped_refs, delete_unreferenced, log_update_drop, begin_insert_publication, insert_serialized_values).
- `src/storage/heap_file.c` (`heap_recdes_get_oos_refs_impl` and overloads, oos_plan and candidate vectors, transform, serialize, prepare_oos_insert_requests, insert_to_oos).
- `src/storage/heap_pending_record.*`, `oos_small_vector.hpp`, `oos_util.*`, `mem_block.hpp`, `record_descriptor.cpp`, `thread_entry*`.
- `src/transaction/locator_sr.c` (producers and consumers of `oos_oids`, the replica apply path, `locator_finalize_oos_record`), `log_manager.c` (`log_append_postpone`), `log_append.cpp`, `log_postpone_cache.cpp`.
- Callers in `src/query/vacuum_oos.cpp` and `src/query/vacuum.c`, and the OOS unit tests that call the changed APIs.

## 3. Safety facts

**Item 1: WAL and postpone payload bytes**
- **S1.1** Base and head `oos_pack_reclaim_intent` differ only in signature and parameter types. Both do `memset` of the header, `resize` to `prefix + sizeof(header) + n*sizeof(oos_chain_ref)`, `memcpy` the header at `prefix`, then `memcpy` the refs. Both zero-fill the resized bytes: `std::vector::resize` value-initialises, and `oos_small_vector::resize` placement-news `T()` (`oos_small_vector.hpp:168-194`). Evidence level 4 (probe A, model).
- **S1.2** The update-drop prefix is `memcpy`'d after pack (`oos_file.cpp:4142`). The prefix bytes are zero before that `memcpy` in both versions. `oos_update_drop_prefix` is a single `MVCCID` with no padding.
- **S1.3** `oos_chain_ref` is OID (8 bytes) plus LOG_LSA (a 48+16 bit field pair, 8 bytes), so it has no padding. The header is 60 bytes, so the inline 320-byte buffer holds up to 16 refs (15 with the prefix) and spills to a heap `std::vector` beyond that. Probe A shows no size or bytes differ across the spill boundary.
- **S1.4** `log_append_postpone` copies the payload before returning:
  - `prior_lsa_alloc_and_copy_data` → `prior_lsa_copy_redo_data_to_node` mallocs and `memcpy`s (`log_append.cpp:551-570`).
  - `log_postpone_cache::add_redo_data` `memcpy`s again (`log_postpone_cache.cpp:132-137`).
  - The no-logging and skip-redo branches call the redo function synchronously and then `log_append_redo_data`, which copies (`log_manager.c:3018-3066`).
  - The stack payload therefore cannot outlive its use. Level 3.
- **S1.5** The consumers `oos_unpack_reclaim_intent` (`oos_file.cpp:3969-4003`), `oos_rv_reclaim_on_postpone` (:4303), `oos_rv_update_drop_on_postpone` (:4424), the notify path (:4520) and :4622 are byte-identical to base (`diff unpack.base.inc unpack.head.inc` is empty). They read with `memcpy`, so they do not depend on the payload's alignment. Level 2–3.
- **S1.6** The `std::vector` wrapper overloads forward `refs.data()` and `refs.size()` unchanged. Overload resolution for the call shapes in `unit_tests/oos` (`{ref}`, `{a,b}`, a vector, `cspan()`) is unambiguous; only a bare `{}` would be ambiguous and no call site uses it. Level 4 (probe C).

**Item 2: OOS record bytes**
- **S2.1** Fast path and `oos_prepend_header` both write `memcpy(stamped_header, OOS_RECORD_HEADER_SIZE)` followed by `memcpy(src)`. The header is 32 bytes with no padding. The stamp is read from the page LSA before the buffer is built, in the same order as base (`oos_file.cpp:2577-2578`).
- **S2.2** The redo log record uses `recdes_p->type`, `recdes_p->length` and `recdes_p->data` as crumbs (`oos_file.cpp:3365-3385`). It does not use `area_size`. `length` equals `src.size() + 32` in both paths. The crumbs are copied inside `log_append_undoredo_crumbs`, so nothing keeps a pointer into the stack buffer after return.
- **S2.3** `spage_insert` does not read `area_size`. In `slotted_page.c` only `spage_get_record` (:3910, :3916) uses it. The fast path sets `area_size` to 16384 where base set it to the exact length. This is safe.
- **S2.4** The fast path covers every chunk, because `max_chunk + 32` fits in `IO_MAX_PAGE_SIZE` (16 KB, `storage_common.h:93`). The `oos_prepend_header` fallback and its free are kept for anything larger.
- **S2.5** The undo crumb (`undo_vfid`) and the redo layout `{type, record}` are unchanged. The RVOOS_INSERT consumers (`oos_rv_undo_insert`, `oos_rv_redo_insert`, and the HA applier at `log_applier.c:4125` and `:5449`) therefore see the same bytes. Level 3.

**Item 3: HA replication ordering**
- **S3.1** `heap_oos_publish_reused_in_order` is called only from `heap_oos_finalize_record`, which runs on the master. The replica apply path calls `locator_insert_force` with `pending == nullptr`, which goes to `heap_oos_validate_disk_record`.
- **S3.2** Producers read `thread_p->oos_oids` by index (`locator_sr.c:10661`, `:11495`) and emit one repl item per entry: reused → `RVREPL_OOS_REUSE`; null OID → `RVREPL_DUMMY_OOS_RECORD`; otherwise `RVREPL_OOS_INSERT`.
- **S3.3** The consumer `locator_fixup_oos_oids_in_recdes` (`locator_sr.c:17325-17445`) walks stubs in attribute order and requires the count to match exactly.
- **S3.4** The new empty-`oos_oids` fast path is equivalent for every valid state:
  - `heap_oos_begin_insert_publication` clears `oos_oids` at the start of finalize (`heap_oos.cpp:917`).
  - `oos_insert_many` publishes at least one entry per request: a head OID for single-chunk values, or a boundary marker plus head for multi-chunk values (`oos_file.cpp:2173`, `:2540`).
  - On error it clears `oos_oids` (`oos_cleanup_insert_publication_state_on_error`).
  - So an empty `oos_oids` at publish time means every column was reused, which the fast path handles identically to the slow path.
- **S3.5** The only state where the fast path differs from base is empty `oos_oids` with a non-reused column. In base this is an assert plus out-of-bounds read (`inserted[0]` of an empty vector). In head it asserts in debug builds and silently publishes reused entries in release. Source argument S3.4 shows it is unreachable, so this is not a regression.
- **S3.6** Copy-then-`clear()` gives the same sequence as `swap`, and `reserve` can throw only where base could already throw. All of `publish_reused_in_order`, `values.push_back` and `requests.reserve` run inside finalize's `try`, which catches `std::bad_alloc`.
- **S3.7** `values` is never modified after request pointers are taken: `values.push_back` happens only in the attribute loop (`heap_oos.cpp:~290-295`); `requests` is then built from `&value.result.*` after the loop ends, preceded by `requests.reserve(values.size())`; `values` is a never-moved local, so its inline and heap storage addresses are stable; `requests` holds only copies of the `oos_buffer`, which points at pending-owned memory, not into `values`.
- **S3.8** Exhaustive model check, probe B: n = 1..11 columns, each reused, single-chunk, or multi-chunk (boundary + head), 261,625 reused-containing cases. Base and head produce identical sequences, including the `reused` flag, and both match an independent attribute-order oracle. Level 4, model only: the function text is verbatim from `git show`, but the thread entry, OID and LOG_LSA types are stand-ins with the real layouts.
- **S3.9** The PR adds no new record kinds or fields. `oos_published_ref` is unchanged, so no new NULL or default-valued readers exist. The nested-FK swap at `locator_sr.c:11377-11401` swaps the whole `std::vector` and is unchanged.

**Item 4: dropped refs**
- **S4.1** The `heap_recdes_get_oos_refs_impl` template body is identical to the base function. `diff getrefs.base.txt getrefs.head.txt` shows only the signature line. `ER_HEAP_OOS_BAD_INLINE_HEADER` still goes through `oos_refs.clear(); return err;`. The function-try-block catch is kept, and `push_back` can now throw only on spill (more than 8 refs).
- **S4.2** `heap_oos_collect_dropped_refs` differs only in container type and `.cspan()`. The `dropped_out.push_back` loop stays inside its try/catch for `bad_alloc`, and every caller drops `dropped_refs` on a non-`NO_ERROR` return. `oos_refs_contain_head_oid` has an identical body behind a span.
- **S4.3** `vacuum_oos.cpp:176/193` still passes `OOS_REF_VECTOR` and calls the vector overloads, so the vacuum REMOVE path behaves as before.
- **S4.4** The OOS demote-candidate selection is deterministic regardless of container. `std::sort` uses a total order with an index tiebreak (`heap_file.c:~15020`), so the set of OOS-selected columns, and therefore the stubs replicated, is unchanged.
- **S4.5** Container behaviour: a differential run of the real `oos_small_vector.hpp` against `std::vector` (probe D) found 0 failures. It covered push_back, clear, reserve, resize, iteration and move over the inline-to-heap transition, for Pod, NSDMI, char and uint8_t types at capacities 1, 4, 8, 16 and 320, built with ASan. UBSan was not usable on this host (`libubsan` missing). Level 4.

**Item 5: abort, rollback, crash, vacuum**
- **S5.1** The diff touches no call to `log_append_*`, `pgbuf_*`, `spage_*`, `log_sysop_*` or any recovery index (grep of added/removed `src/` lines for `log_append|log_|pgbuf_|spage_|vacuum|prior_|postpone|RV…_|sysop|topop|repl_|LSA` hit only the `oos_log_*` wrapper and signature lines, the reused-entry `NULL_LSA` constant, and one `er_set` size change). `oos_insert_record_in_fixed_page` still does `spage_insert` then `oos_log_insert_physical` (:2615-2628).
- **S5.2** Vacuum and slot reuse are untouched. No change in `vacuum*.c`, `slotted_page.c`, `log_*`, `recovery*` or `file_manager`. The undo of RVOOS_INSERT and the reclaim postpone consumers are byte-identical, and the payload bytes feeding RVOOS_RECLAIM_POSTPONE and RVOOS_UPDATE_DROP_POSTPONE are identical (S1.1–S1.5). The formal-verification skill is not needed.
- **S5.3** The new per-thread scratch is memory only, so it adds no durable state and no restart state.
- **S5.4** Heap record bytes: the logged length comes from `recdes->length`. `area_size` is read only by asserts that require `area_size >= length + MVCCID` (`heap_file.c:28138`, `:28320`). A 16 KB scratch satisfies these. A larger record triggers `resize_buffer` onto a dedicated block, and the do-while loop rebuilds the record from scratch (`heap_file.c:~16190`). Old buffers came from `new char[]`, which is also uninitialized (`mem_block.cpp:34-41`), so stale bytes beyond `length` are not a new class of nondeterminism.

## 4. Commands and decisive results
All probes live under `/home/vimkim/.local/state/cubrid-code-review/runs/pr-9033-2a3afdeaf9-a1/reviewer-recovery-ha/evidence/`. Compiler: g++ 11.5.0, `-std=c++17`, `-fsanitize=address`, `-I src/base -I src/storage`.

| Probe | Result (exit 0 for each) | Files |
|---|---|---|
| A, pack payload bytes: verbatim `oos_pack_reclaim_intent` from base (`std::vector`) vs head (template, with `oos_small_vector<char,320>` and `std::vector`); n_refs 0–40, prefix 0 and 8, three op_ctx variants, poisoned stack and VFID/HFID padding | `-O0`: `cases=246 mismatches=0`; `-O2`: `cases=246 mismatches=0` | `probeA/probeA.cpp`, `common.hpp`, `run-O0.txt`, `run-O2.txt` |
| B, publish ordering (S3.8) | `-O0` and `-O2`: `cases=261625 base-vs-head mismatches=0 oracle(attribute-order) mismatches=0` | `probeB/probeB.cpp`, `run-O0.txt`, `run-O2.txt` |
| C, overload resolution | `{ref}=2 {a,b}=2 vector=2 small.cspan=1`; bare `{}` is ambiguous, not used in the tree | `probeC/overload.cpp`, `amb.cpp`, `run.txt` |
| D, container differential | `container differential: fails=0` | `probeD/diff_container.cpp`, `run.txt` |

Verbatim extracts used by the probes: `extract/pack.{base,head}.inc`, `pub.{base,head}.inc`, `unpack.{base,head}.inc`, `getrefs.{base,head}.txt` and `getrefs.diff`. These are models: function text verbatim, surrounding types stand-ins with real layouts.

## 5. Candidate findings

**RH-1 (proposed P3, source-only, `unproven`): payload leak on out-of-memory in the legacy OOS insert path**
- **Location:** `src/storage/heap_file.c:15318-15351`, `heap_attrinfo_prepare_oos_insert_requests`, with its caller `heap_attrinfo_insert_to_oos` (:15380-15440).
- **Preconditions:** the record has 9 or more OOS-selected columns, the caller passes no pending record (the legacy path), and an allocation fails.
- **Failure:** after a successful `heap_attrinfo_serialize_oos_value`, `payload.data` is a freshly malloc'd buffer. `payloads->push_back (payload)` can now throw `std::bad_alloc` when it spills past 8 entries. The exception is caught in `heap_attrinfo_insert_to_oos`, which frees only the buffers already recorded in `payloads`. The buffer held in the local `payload` is leaked.
- **Introduced by:** the PR. Base called `payloads.reserve(num_values)` before any allocation, so `push_back` could not throw.
- **Impact:** one leaked value buffer, only on OOM. It does not affect WAL, replication or recovery.
- **Fix direction:** free `payload.data` if `payloads->push_back` throws, or `reserve` first inside the try as base did.
- **Evidence:** level 2, source reading only. Reachability of the legacy path not established. Routing: outside my assigned paths; forward to the systems reviewer.

No P0–P2 recovery or HA defects.

## 6. Cleared risks and rejected hypotheses
- Postpone payload bytes differ (padding, prefix, uninitialized bytes): cleared by S1.1–S1.3 and probe A.
- Stack payload dangling after return: rejected by S1.4.
- Alignment of the payload in log consumers: rejected by S1.5.
- OOS chunk record differs, or `area_size` used by `spage_insert` or the log: rejected by S2.1–S2.3.
- Pointer into the stack buffer retained after `oos_insert_record_in_fixed_page` returns: rejected (crumbs copied synchronously, `oos_recdes` local).
- Replication order changes for mixes of reused, single-chunk and multi-chunk columns: rejected by S3.8 (model) plus S3.1–S3.4.
- Swap vs copy-and-clear changes consumers: rejected.
- `values` reallocates after request pointers are taken: rejected by S3.7.
- New record kind or field with NULL or default readers: not applicable.
- Dropped-ref sets or error behaviour change: rejected by S4.1–S4.2.
- Vacuum or slot-reuse interaction: not touched (S5.2).
- Abort, rollback or restart change in logging: rejected by S5.1.
- Replica path uses the changed publish function: rejected (S3.1).
- `locator_insert_force` `received` null when neither `from_copyarea` nor `from_workspace`: cleared (`locator_sr.c:6773-6792`).

## 7. Unresolved questions and suggested engine-level checks (not run by this reviewer)
1. HA end-to-end with a mix of reused and new OOS columns including a multi-chunk value (CBRD-27230 / CBRD-26950 cases); gha-ci shell and sql suites were pending at snapshot time.
2. Crash recovery unit tests (`test_oos_server_crash_recovery.cpp`, `test_oos_real_vacuum_server.cpp`) against head. Payload bytes already shown identical.
3. Whether RH-1 is reachable.
4. Base drift (`mem_block.hpp`, CBRD-28399 `bad_block_alloc`): confirm the `~extensible_block`/`freemem` guard semantics after the merge.

## 8. Budget
Within the targeted one focused pass (about 45 minutes). No sub-agents were spawned.
