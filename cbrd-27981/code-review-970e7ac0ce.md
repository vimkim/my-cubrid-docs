# Code review: CUBRID/cubrid#8954 (CBRD-27981) at head `970e7ac0ce`, attempt 1

**Goal.** Review PR [#8954](https://github.com/CUBRID/cubrid/pull/8954), "[CBRD-27981] Check the link stamp of every OOS continuation chunk", at the pinned head `970e7ac0ce` for `cubrid-pr-flow`. This head adds the clean-up commit `970e7ac0ce` (see [p3-disposition.md](p3-disposition.md)) on top of `2096884a17`, which [code-review.md](code-review.md) reviewed. This report reviews the whole PR diff again at the new head. It does not review only the delta.

**Result.** No confirmed defect. Three specialist reviewers and the coordinator's test replay agree on four points:

- A reader that overlaps the tail-first reclaimer now fails with `ER_HEAP_OOS_CORRUPTED_RECORD` at the first deleted, reused, deallocated or retyped continuation chunk. It copies no byte of that chunk.
- A live, intact chain is never rejected. The link stamp and the chunk stamp are the same variable at insert time, and nothing rewrites a chunk header after insert.
- The reader still holds at most one OOS page latch, so the change adds no latch order.
- No stored byte or log format changes.

The review found three new non-blocking items, M1–M3.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no**. The applicable coverage is complete, and no material unverified risk remains ([Unverified risks](#unverified-risks-and-dropped-candidates)). |
| Confirmed findings | P0 0 / P1 0 / P2 0 / P3 0 |
| Non-blocking items | 3 new (M1–M3). N5 and N6 are carried over from the earlier review. |
| TC PRs | Both have 0 changed files. The rulebook checker passes in both repositories (exit 0). |
| Formal approval | Not submitted: the PR author (`vimkim`) is the authenticated account. |

## Snapshot

| Field | Value |
|---|---|
| Repository | `CUBRID/cubrid` |
| PR | [#8954](https://github.com/CUBRID/cubrid/pull/8954), Draft, author and assignee `vimkim`, `CBRD-27981` → `develop` |
| Base (develop) | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` |
| Head | `970e7ac0cef0818e9ec605588cb7d3502f773423` |
| Merge base | `64f49d205457b91858c125c99513f1e372ef15ef` |
| Comparison | `git diff 64f49d205457b91858c125c99513f1e372ef15ef 970e7ac0cef0818e9ec605588cb7d3502f773423` |
| Patch SHA-256 | `cf241b337e63ebc2dd26df5fff10cd2677813a56dc7367fe32741eabd22dd4e9` |
| Changed paths | `src/storage/oos_file.cpp` (+125/−102), `src/storage/oos_file.hpp` (+16/−8, comments only), `unit_tests/oos/test_oos_identity_stamp.cpp` (+305). There are no renames, deletions, submodules or binary files. |
| Snapshot time | 2026-12-05 13:01 KST. Base and head were rechecked as unchanged before publication. |
| Testcase PRs | [CUBRID/cubrid-testcases#4732](https://github.com/CUBRID/cubrid-testcases/pull/4732) (head `8d94c16d64`) and [CUBRID/cubrid-testcases-private-ex#5461](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5461) (head `9feec96802`). Both are Draft, based on `develop`, with 0 changed files. |

## What the change does

Before the change, `oos_read` and `oos_read_many` checked only the head chunk: its page, slot and identity stamp. Continuation chunks were fixed with a plain `pgbuf_fix` and read without a stamp check. Each chunk's `chunk_index` and `total_data_length` were asserted only after its payload had been copied. Some readers hold no snapshot or latch that orders them against the reclaim: MVCC-disabled `_db_ha_apply_info` reads that overlap applylogdb's commit reclaim, and CDC and flashback decoding log images. Such a reader could pass the head check while the reclaimer, which deletes tail first (ADR-0008), was removing the rest of the chain. The reader could then:

- copy another chain's bytes out of a reused slot, with no error in a release build;
- assert on a deallocated page in a debug build (`ER_PB_BAD_PAGEID` in release);
- read a retyped page as a slotted page.

After the change, every continuation chunk takes the same path as the head:

- [`oos_read_within_page`](https://github.com/CUBRID/cubrid/blob/970e7ac0cef0818e9ec605588cb7d3502f773423/src/storage/oos_file.cpp#L2806-L2825) fixes the page with the deallocation-tolerant `oos_fix_page_if_oos`, then checks the page type under the latch.
- [`oos_check_chunk_header`](https://github.com/CUBRID/cubrid/blob/970e7ac0cef0818e9ec605588cb7d3502f773423/src/storage/oos_file.cpp#L2877-L2910) compares the identity stamp with the link stored in the previous chunk (`next_chunk_oid`, `next_chunk_stamp`). It then checks `chunk_index` and `total_data_length`, all before the payload is copied.
- [`oos_read_across_pages`](https://github.com/CUBRID/cubrid/blob/970e7ac0cef0818e9ec605588cb7d3502f773423/src/storage/oos_file.cpp#L2830-L2860) carries the link forward. This is the check the reclaimer's `oos_collect_chain_prefix` already makes.

## Confirmed findings

None.

## Non-blocking items

None of these blocks the merge. Each item is a clean-up the author may choose to make.

1. **M1 (test strength): T7 does not check that the read accepted the intact middle chunk.** [`ReadOfAThreeChunkChainPassesTheIntactPrefixAndFailsAtTheDeletedTail`](https://github.com/CUBRID/cubrid/blob/970e7ac0cef0818e9ec605588cb7d3502f773423/unit_tests/oos/test_oos_identity_stamp.cpp#L1695-L1727) says "the first [link] names an intact chunk and must be accepted". The test then calls only `expect_both_reads_fail_cleanly (ref, length, 'A')`. The payload is all `'A'`, and a failure at link 1 or at link 2 returns the same error. So the test would also pass if the read wrongly rejected the intact middle chunk. `IntactMultiChunkChainReadsBackThroughEveryLink` already covers a false rejection of an intact link, so the practical risk is low. Suggestion: use a position-dependent payload and assert that `out` holds the first two chunks' bytes, followed by fill. Reviewer: callers-ha-tests (P3-1). The coordinator confirmed the gap by reading the test.
2. **M2 (comment consistency): one unchanged comment still has the premise the PR removes.** The comment on [`oos_try_reclaim_page_internal`](https://github.com/CUBRID/cubrid/blob/970e7ac0cef0818e9ec605588cb7d3502f773423/src/storage/oos_file.cpp#L1588-L1592) says readers reach chunk pages "only after the owning version is invisible to every active snapshot — no reader can legally be walking them". The PR shows that snapshot-less readers can walk them, and it corrected the same premise in the read-path comments. The code stays safe: such a reader uses the tolerant fix, and the page reclaimer's conditional write fix skips a latched page. Suggestion: reword it to "a snapshot-less reader can overlap; it is handled by the deallocation-tolerant fix on every chunk". Reviewer: concurrency-recovery (C1).
3. **M3 (PR description): the test counts are stale.** The PR body says `OosReadDuringReclaimTest` has 5 tests and that `test_oos_identity_stamp` passed 38/38. At `970e7ac0ce` the class has 8 tests and the binary passes 41/41 (coordinator replay below). Suggestion: update the Implementation and Test Plan lines.

Carried over from [code-review.md](code-review.md) and left as recorded in [p3-disposition.md](p3-disposition.md):

- N5: the CDC producer retries the same LSA on -1398. This is pre-existing, and CBRD-26939 (#8913) removes the read.
- N6: each continuation chunk now costs two cached page fixes for the sector probe. This estimate comes from a model and was not measured. OOS spec §2 requires the probe, and CBRD-28187 tracks a cheaper one.

This review found nothing that changes those dispositions. The systems reviewer estimated N6 again: a fully cached 1 MiB value goes from about 67 to about 195 page fixes per read, and the cost is negligible when chunks come from disk.

## Safety facts and effects outside the diff

| Safety fact | Owner | Source | Evidence |
|---|---|---|---|
| **Q1. The link stamp equals the stamp stored in the chunk it names, for every supported writer.** The only multi-chunk writer is `oos_insert_across_pages` (reached from `oos_insert` and `oos_insert_many`). It writes tail first and carries `next_chunk_stamp = chunk_identity_stamp` ([2505–2527](https://github.com/CUBRID/cubrid/blob/970e7ac0cef0818e9ec605588cb7d3502f773423/src/storage/oos_file.cpp#L2505-L2527)). That value is the `identity_stamp_out` of `oos_insert_record_in_fixed_page`, which is the same header value it passes to `spage_insert` and the log ([2577–2608](https://github.com/CUBRID/cubrid/blob/970e7ac0cef0818e9ec605588cb7d3502f773423/src/storage/oos_file.cpp#L2577-L2608)). Nothing rewrites a chunk after insert: there is no `spage_update`, RVOOS_INSERT redo restores the logged image, and RVOOS_DELETE is redo-only. With logging off, stamps can repeat, but the link still equals the stored stamp. | systems-storage, concurrency-recovery (shared question; independent results agree) | `oos_file.cpp`, `recovery.c:888-899` | Level 3 source argument. Level 4 by execution: `IntactMultiChunkChainReadsBackThroughEveryLink` (4 chunks, both APIs) and the multi-chunk tests in `test_oos`, `test_oos_boundaries` and `test_oos_reclaim` pass. |
| **Logged writes give distinct stamps to two occupants of one slot.** A stamp is the page LSA before the insert is logged. The insert's own log record moves the page LSA forward. Deallocation and reallocation log `RVPGBUF_NEW_PAGE` and `RVPGBUF_INIT_NEW_PAGE` before any chunk is stamped. | concurrency-recovery | `oos_file.cpp:2577`, `oos_vpid_init_new`, `page_buffer.c` `pgbuf_init_new_page` | Level 3. Level 4 for slot reuse inside one page (`ReadDeliversNoBytesOfAChainThatReusedTheContinuationSlot` asserts the stamps differ). Reallocation followed by a refill at the same OID was not executed (see the unverified risks). |
| **The reader holds at most one OOS page latch.** The head page is unfixed before the continuation loop in `oos_read` (block scope ending at 2992) and in `oos_read_many` (group scope ending at 3128). The sector probe takes the volume header and sector table latches and releases them before the data page is fixed. The reclaimer also holds one page at a time. | concurrency-recovery, systems-storage | `oos_file.cpp:2986-3001, 3128-3130`, `disk_manager.c:4309-4365` | Level 3 |
| **The retained `assert (oos_recdes.length >= OOS_RECORD_HEADER_SIZE)` cannot fire on a stale link.** `sizeof (OOS_RECORD_HEADER)` is 32 and `sizeof (OOS_HDR_STATS)` is 264, read from DWARF in the debug build. Every chunk has a non-empty payload. The page type is checked under the latch before slotted-page access. With PEEK, `spage_get_record` returns only `S_SUCCESS` or `S_DOESNT_EXIST`. | systems-storage, callers-ha-tests | [`oos_file.cpp:2763`](https://github.com/CUBRID/cubrid/blob/970e7ac0cef0818e9ec605588cb7d3502f773423/src/storage/oos_file.cpp#L2763), `slotted_page.c` `spage_get_record` / `spage_is_unknown_slot` | Level 4 for the sizes (gdb). Level 3 for the argument. The debug-build tests for deallocated and retyped pages pass without asserting. |
| **The refactor preserves the head's expected length.** The old value was `writer.remaining ()` on a fresh writer. The new value is `dest.size ()` in both APIs. The `oos_chain_ref` brace initializers match the field order `{head_oid, identity_stamp}` (DWARF). | systems-storage | `oos_file.cpp:2971, 3000, 3108-3118` | Level 4 for the layout, level 3 for the rest |
| **Callers discard partial output and treat -1398 as an ordinary error.** The only callers are `heap_oos_value_ref::read_into` and `heap_oos_read_values` / `heap_oos_read_grouped_payloads`. Each one frees or drops its buffers on error. `ER_HEAP_OOS_CORRUPTED_RECORD` has `ER_ERROR_SEVERITY` and appears only in the `call_stack_dump_error_codes` list. Vacuum does not call these readers. | callers-ha-tests | `heap_file.c:12379-12390, 12938-12951`, `heap_oos.cpp:451, 677, 861`, `system_parameter.c:6229` | Level 2–3 |
| **HA does not share the changed code.** The applylogdb rebuild `la_rebuild_oos_recdes` reassembles chunks from WAL pages and reads only `total_data_length` and `chunk_index`. The slave writes through the untouched `oos_insert`. The PR changes no stored or logged bytes: the header diff is comments only, and no insert, delete or `oos_rv_*` hunk changed. | callers-ha-tests | `log_applier.c:5313-5520`, `locator_sr.c:7243` | Level 2 |
| **A reader of a live value cannot newly get the error.** An old chain is reclaimed only after no active snapshot predates the deleting MVCCID (ADR-0008). UPDATE inserts a new chain and drops the old one by postpone; it never rewrites a chunk in place. The new checks fail only for an absent, deallocated, retyped or re-stamped chunk. | concurrency-recovery | OOS spec §3, ADR-0008, `oos_file.cpp` | Level 3 |

Reader-reclaim interleavings examined (concurrency-recovery). Each one is atomic per page latch. The result is either success with the chain's own bytes, or the error before any byte of that chunk is copied.

| Interleaving | Result |
|---|---|
| Tail deleted after the head check | Error at the empty slot |
| The slot then reused by another chain | Stamp mismatch |
| The page emptied, then deallocated | Error at the empty slot, or the tolerant fix returns NULL |
| The page reallocated as OOS and refilled | Stamp mismatch |
| The page reallocated as another page type | Type check |
| The reader passes a chunk before it is deleted | Success; chunks never change |
| Latch wait between the reader and the reclaimer | No cycle: each side holds at most one page |

## Coverage and verification

Coverage table: [code-review-970e7ac0ce-coverage.md](code-review-970e7ac0ce-coverage.md). Specialist reports, as returned: [code-review-970e7ac0ce-reviewers/](code-review-970e7ac0ce-reviewers/).

| Check (coordinator, unless noted) | Revision and configuration | Result |
|---|---|---|
| Build: `just configure-build`, then `ninja -k 0` | head, `debug_gcc` (GCC, ccache) | Two targets fail: `test_oos_vacuum_server` and `test_oos_real_vacuum_server` (`heap_alloc_new_pages` arity). These files are unchanged by the PR. The same pre-existing break was recorded at `2096884a17` (CBRD-28605, fixed by #8895). Every other target builds. |
| `ctest -R oos -E vacuum_server` (installed with `cmake --install`, `cub-workenv init --no-db`, then reconfigure so the test environment gets `CUBRID_DATABASES`) | head, `debug_gcc` | **72/78 passed.** The 6 failures are `Not Run` tests whose binary `test_oos_real_vacuum_server` could not be built. `test_oos_identity_stamp` passed **41/41**, including all 8 `OosReadDuringReclaimTest` cases. `test_oos`, `test_oos_boundaries`, `test_oos_delete` and `test_oos_reclaim` passed. |
| `cubrid-static-check 64f49d2054 970e7ac0ce` | merge base to head | 0 new cppcheck, clang-tidy (bugprone) or CPD findings. Lizard: no function over the growth threshold (`oos_read_chunk_in_page` +4 lines; `oos_read_across_pages` CCN 6 → 4). |
| gdb DWARF layout (systems-storage reviewer) | head debug `libcubrid.so` | `sizeof (OOS_RECORD_HEADER)=32`, `sizeof (OOS_HDR_STATS)=264`, `oos_chain_ref {head_oid, identity_stamp}` |
| `cubrid-tc-rules-check --pr 8954 --base origin/develop --fetch` | `cubrid-testcases` `tc/pr-8954` `8d94c16d64` | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked`, exit 0 |
| Same checker | `cubrid-testcases-private-ex` `tc/pr-8954` `9feec96802` | `PASS: 0 error(s), 1 warning(s)`, exit 0. The warning is `rulebook-missing`: the shell repository has no `sql/rules/writing-rules.md`, which is expected. |

Not run:

- A release build.
- A run of the new tests against the base `oos_file.cpp` (the "before" behavior). The PR body and [reader-overlap-analysis.md](reader-overlap-analysis.md) record that run, and the earlier review replayed it at `2096884a17`. Execution was the same in this round, so it was not repeated.
- A real two-thread schedule. The tests build each partial-reclaim state in sequence. That is equivalent to the concurrent schedule because each chunk read is atomic under its page latch and the head is deleted last.
- A performance measurement of N6.

### Testcase PRs

The rulebooks were read at `origin/develop`:

- `cubrid-testcases`: `AGENTS.md`, `sql/AGENTS.md`, `sql/rules/test-perspectives.md`, `sql/rules/writing-rules.md`.
- `cubrid-testcases-private-ex`: `AGENTS.md`, `shell/AGENTS.md`, `shell/rules/test-perspectives.md`, `shell/rules/writing-rules.md`.

Neither TC PR changes a file, so there is no label, Coverage line, placement, file split or answer file to judge. The fix is a race between a snapshot-less reader and the reclaimer's partial state:

- The SQL rulebook ("What sql TCs cannot check") sends concurrency checks to isolation TCs.
- A shell TC cannot stop the reclaimer between two chunk deletes.
- The engine unit tests drive the real reclaimer through its test hook (`oos_test_fail_reclaim_after_chunk_deletes`) and reach every failure branch.

So the missing TC is not a rulebook breach. Both rulebooks say to close an unchanged Draft TC PR. The user's policy overrides this: keep both TC PRs open until the final merge handoff (`/cubrid-pr-merge`).

## Unverified risks and dropped candidates

No material unverified risk remains. Items not executed:

| Item | Owner | Status | Next check (optional) |
|---|---|---|---|
| Page LSA keeps increasing when a continuation page is deallocated, reallocated to the same file and refilled at the same OID | concurrency-recovery | Level 3 source argument: re-initialization is logged before any stamp. The head path has relied on the same fact since CBRD-26950. | The probe test in [the concurrency-recovery report](code-review-970e7ac0ce-reviewers/concurrency-recovery.md#10-probe-for-coordinator-replay-not-compiled-not-executed), run in a scratch copy |
| N6 cost on cached multi-chunk reads under parallel scans | systems-storage | Model only | Time `oos_read` of a 1 MiB value, base against head, release build, 1 and N threads |
| A grouped read where several requests share one head page and one continuation fails | callers-ha-tests (P3-2) | Not tested. The single-request grouped path is covered for every failure mode, and a two-request group on different head pages is covered (T8). | An extra `oos_read_many` case |

Dropped or merged candidates, by reviewer:

- **systems-storage:** 1 candidate (S-1, cost). Merged into the carried-over N6. 7 hypotheses rejected with evidence: expected-length drift, initializer order, page leak, a reachable length assert, lost cycle protection, a false rejection of an intact chain, and a new latch order.
- **concurrency-recovery:** 2 candidates. C1 was kept as M2. C2 (benign overlap reported as -1398) duplicates N4 of the earlier review, and its log hint was applied in `970e7ac0ce`. 8 hypotheses rejected.
- **callers-ha-tests:** 4 candidates. P3-1 was kept as M1. P3-2 is listed as an untested case above. P3-3 duplicates the carried-over N5 (pre-existing). P3-4 duplicates N4, already handled. 10 hypotheses rejected.

Pre-existing behavior, not attributed to this change:

- In a release build, `spage_is_unknown_slot` writes an `ER_FAILED_ASSERTION` notification for an empty slot. A stale head reference already triggered it.
- `pgbuf_fix_if_not_deallocated` has a debug race window between its sector probe and the fix. The window is generic to that function and is shared with the head path and the reclaimer.

## Budget

| Field | Value |
|---|---|
| Mode | Bounded (the user gave no absolute budget). Per-reviewer targets of about 60 tool calls, set in the prompt only. **No hard cap was enforced.** |
| Agents | 3, no retries: systems-storage (Opus, xhigh), concurrency-recovery (Sonnet, xhigh), callers-ha-tests (Sonnet, xhigh). Pool from pstack `interrogate reviewers: opus, sonnet`. |
| Measured usage | Reported by the harness. systems-storage: 49 tool calls, ~169k tokens, 7.7 min. concurrency-recovery: 63 tool calls, ~269k tokens, 10.8 min. callers-ha-tests: 91 tool calls, ~276k tokens, 9.7 min. callers-ha-tests overshot its 60-call target. |
| Coordinator | Build, install, ctest replay, static check, TC checks, adjudication, publication. Not measured. |
| Telemetry | No account allowance telemetry was available, so no allowance percentage is claimed. |

The reviewers reported coverage as `partial` only because test execution was pending when they finished. The coordinator then ran the decisive tests (41/41 and 72/78 above), which closes that gap for the safety facts that depend on execution.
