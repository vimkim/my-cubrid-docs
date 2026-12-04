# Code review: CUBRID/cubrid#8954 (CBRD-27981), attempt 1

**Goal.** Review PR [#8954](https://github.com/CUBRID/cubrid/pull/8954), "[CBRD-27981] Check the link stamp of every OOS continuation chunk", at a pinned head with specialist reviewers. Find defects in the change that makes OOS readers check every continuation chunk (page, identity stamp, position and length) against the previous chunk's link.

**Result.** No confirmed defect. Three reviewers worked independently, and the coordinator reran the tests. All agree on three points:

- A reader that overlaps the tail-first reclaimer can no longer return another chain's bytes. It no longer hits a page-buffer or slotted-page assert either. It now fails with `ER_HEAP_OOS_CORRUPTED_RECORD`.
- Live chains are not falsely rejected.
- The change adds no new latch order.

The review lists six non-blocking items below. Two of them are pre-existing.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no**. Coverage is complete. No material unverified risk remains (see [Unverified risks](#unverified-risks-and-dropped-candidates)). |
| Confirmed findings | P0 0 / P1 0 / P2 0 / P3 0 |
| Non-blocking items | 6 (see [Non-blocking items](#non-blocking-items)) |

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid`. Head repository `vimkim/cubrid`, branch `CBRD-27981`. Draft, opened by `vimkim`. |
| Base (`develop`) | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` |
| Head | `2096884a17d572f13416b03a29e95679e0172c0d` |
| Merge base | `64f49d205457b91858c125c99513f1e372ef15ef` |
| Comparison | `git diff 64f49d205457b91858c125c99513f1e372ef15ef 2096884a17d572f13416b03a29e95679e0172c0d` |
| Patch | 3 files, +314/-106. SHA-256 `bc33b17cfb517880f65b8736afe32cc50fea9866e756c21b563e8c49cd6c47c2`. |
| Changed paths | `src/storage/oos_file.cpp` (M), `src/storage/oos_file.hpp` (M, comments only), `unit_tests/oos/test_oos_identity_stamp.cpp` (M, +5 tests) |
| Snapshot time | 2026-12-04 20:55 KST. The base and head were rechecked before publication; neither had changed. |
| TC PRs | [CUBRID/cubrid-testcases#4732](https://github.com/CUBRID/cubrid-testcases/pull/4732) (`tc/pr-8954`, 0 changed files). No `tc/pr-8954` PR exists in `cubrid-testcases-private-ex`. |

## What the change does

- **Before.** `oos_read` and `oos_read_many` checked only the head chunk's identity stamp. They then followed `next_chunk_oid` with a plain `pgbuf_fix`, and asserted the chunk index and length only *after* copying the payload. Tail-first reclaims ([ADR-0008](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27981/reader-overlap-analysis.md)) can overlap readers that hold no snapshot, no heap page latch and no instance lock. Two examples: non-MVCC `_db_ha_apply_info` joins and subqueries, and CDC or flashback decoding log images. Such a reader can pass the head check and then hit one of three states:
  - A reused continuation slot: the reader returned the other chain's bytes with `NO_ERROR`.
  - A deallocated page: a debug build hit the assert in `pgbuf_fix_debug`; a release build returned `ER_PB_BAD_PAGEID`.
  - A page retyped as file metadata: the reader hit the `spage_get_record` assert.
- **After.** `oos_read_within_page` fixes every continuation page through `oos_fix_page_if_oos`. Before any payload copy, `oos_check_chunk_header` (renamed from `oos_check_head_header`) checks three things in order:
  1. The chunk's identity stamp equals the previous chunk's `next_chunk_stamp`.
  2. `chunk_index` equals the expected index.
  3. `total_data_length` equals the caller's length.

  Every mismatch returns `ER_HEAP_OOS_CORRUPTED_RECORD` without asserting.

## Confirmed findings

None.

## Non-blocking items

None of these blocks the merge. Items 1–3 are cheap clean-ups the author may choose to make. Items 4–6 are observations to record.

1. **N1 (documentation): the `oos_read` contract states the guarantee without its condition.** The `oos_read` contract in [`oos_file.hpp`](https://github.com/CUBRID/cubrid/blob/2096884a17d572f13416b03a29e95679e0172c0d/src/storage/oos_file.hpp#L233-L246) says a read "never delivers another chain's bytes". That rests on identity stamps being unique across slot reuse, which holds only for logged writes. The OOS spec §2 and the comment on `oos_insert_record_in_fixed_page` say so, and the `oos_delete` contract in the same header adds "as long as the chain was written with logging enabled". No reader can overlap a reuse during a no-logging (SA loaddb) run, so users see no impact. Suggestion: add the same "written with logging enabled" qualifier. Reviewer: concurrency-recovery (CR-1).
2. **N2 (comment consistency): one occupant property is checked before the stamp.** `oos_read_chunk_in_page` still checks `assert (oos_recdes.length >= OOS_RECORD_HEADER_SIZE)` before the stamp check. The new comments say "identity is compared before any other property of the current occupant is interpreted" and "nothing here is asserted". The assert is unreachable on a valid `PAGE_OOS` page: every record there is a chunk of at least 33 bytes or the 32-byte-plus `OOS_HDR_STATS`, and `oos_fix_page_if_oos` rejects other page types. It predates this PR for the head; the PR extends it to continuation chunks. Suggestion: keep the runtime check and drop the assert, as `oos_fix_expected_chunk` does, or reword the comment. Reviewer: systems (S-1).
3. **N3 (test coverage).** The five new tests cover four cases: a deleted slot, a reused slot, a deallocated page and a page reused as `PAGE_FTAB`, all on 2-chunk chains, plus an intact 4-chunk chain. Three cases have no test:
   - A continuation chunk whose stamp matches but whose `chunk_index` or `total_data_length` is wrong. The continuation `length mismatch` branch had 0 hits in the error log.
   - A chain of 3 or more chunks whose middle chunk is deleted or reused after the reader passes the earlier chunks.
   - A grouped `oos_read_many` in which a later request fails inside its continuation.

   A cheap way to add these: put the `corrupt_chunk_index` pattern from `test_oos_reclaim.cpp` on a continuation, and add a 3-chunk tail-deleted variant. Reviewers: systems (S-2) and concurrency-recovery.
4. **N4 (diagnostics): a legal reader-reclaim overlap is reported as corruption.** Such an overlap now ends with "out-of-row storage record metadata is inconsistent or corrupted" and an `oos_error` line. `ER_HEAP_OOS_CORRUPTED_RECORD` is in `call_stack_dump_error_codes` ([`system_parameter.c:6229`](https://github.com/CUBRID/cubrid/blob/2096884a17d572f13416b03a29e95679e0172c0d/src/base/system_parameter.c#L6229)), so each occurrence also dumps a call stack. On a deleted slot, `spage_get_record` also sets `ER_SP_UNKNOWN_SLOTID`. The reclaimer's `oos_fix_expected_chunk` clears that error; the reader does not. This follows the CBRD-26950 policy and the JIRA completion condition (end with -1398, no retry). Suggestion: a distinct log message for a link mismatch at chunk k>0 would help triage, and one sentence in the PR description would help too. Reviewers: all three (CR-2, S-4, O-1).
5. **N5 (pre-existing): the CDC producer retries the same LSA forever on -1398.** When `cdc_make_dml_loginfo` fails on an OOS reference in a log image, the `error:` path of `cdc_log_extract` resets `process_lsa` to the same record ([`log_manager.c:11746-11767`](https://github.com/CUBRID/cubrid/blob/2096884a17d572f13416b03a29e95679e0172c0d/src/transaction/log_manager.c#L11746-L11767)). The producer loop then `continue`s on every error outside `CDC_IS_IGNORE_LOGINFO_ERROR`, with no backoff ([`log_manager.c:11880-11893`](https://github.com/CUBRID/cubrid/blob/2096884a17d572f13416b03a29e95679e0172c0d/src/transaction/log_manager.c#L11880-L11893)). The base code already loops this way once a reclaim completes and the head is gone. The PR turns the overlap window, which used to give a silently wrong value or an assert, into the same stall. CBRD-26939 (#8913) removes this OOS read from CDC. The coordinator confirmed the loop at source level only; it was not executed. Suggestion: note it in the PR description as a known consequence until #8913 lands. Reviewer: ha-consumers (HC-1).
6. **N6 (performance, model-based and unmeasured).** Each continuation chunk now costs three page-buffer fix/unfix pairs instead of one: the volume header and sector-table probes of `pgbuf_fix_if_not_deallocated`, plus the data page. Both probe pages are cached and READ-latched, and each is released before the data page is fixed. The PR's Remarks state this cost, and CBRD-28187 tracks a cheaper probe for the head path. OOS spec §2 requires continuation fixes to tolerate deallocated or retyped pages the same way the head fix does. Skipping the probe for continuations would bring back a release-build read of a destroyed file's page. Contention under a parallel multi-chunk scan was not measured. Reviewer: systems (S-3).

## Safety facts and effects outside the diff

| Safety fact | Owner | Evidence | Level |
|---|---|---|---|
| **No false rejection.** For every chain the in-tree writers produce, each link's `next_chunk_stamp` equals the next chunk's stored `identity_stamp`. Every chunk carries `chunk_index = i` and the same `total_data_length`. | Shared challenge: concurrency-recovery (opus) and ha-consumers (sonnet), independently | The only writer of the link is `oos_insert_across_pages`, which copies `chunk_identity_stamp` from the same `stamped_header.identity_stamp` that goes into the stored and logged image (`oos_file.cpp:2505,2527,2577,2593,2607-2608`). There is no `spage_update` and no relocation of OOS records. Redo of `RVOOS_INSERT` reinserts the logged image, stamps included. `RVOOS_DELETE` is redo-only. HA replicas build chains with their own `oos_insert`. No-logging NULL or repeated stamps still match by value. `next_chunk_stamp` has been in the layout since develop's first OOS commit `68a9c7766f`, and no release branch contains OOS. Execution: all 7 OOS read-path suites pass at the head (see below). | 4 |
| **No foreign bytes.** With logging on, two occupants of one slot never carry the same stamp. | concurrency-recovery | Each stamp is the page LSA under the write latch. Every OOS insert, delete and page init is logged and advances the page LSA. Execution: the reused-slot test returns -1398 at the head and `NO_ERROR` with the foreign bytes on the base library. | 4 |
| **Errors, not asserts, on a deallocated or retyped continuation page.** | systems | `pgbuf_fix_if_not_deallocated` detects deallocation after the latch, and the page type is checked before slotted-page access. Execution: at the head both tests pass; on the base library they abort at `page_buffer.c:2604` and `slotted_page.c:3871`. | 4 |
| **No new latch order and no deadlock.** | concurrency-recovery, systems | The reader holds at most one OOS page latch at a time. The head page is unfixed before the walk in both `oos_read` and `oos_read_many`. The volume header and sector-table probes are released before the data page is fixed. The continuation path takes the same latch classes the head path already took. | 3 |
| **Callers discard partial buffers on error.** | ha-consumers | `heap_oos.cpp:451-456`, `heap_oos.cpp:861-865` with `heap_file.c:12938-12950`, and `heap_file.c:12379-12392` all return the error and free or ignore the buffer. No caller special-cases -1398 or `ER_PB_BAD_PAGEID` from the attribute read. | 3 |
| **No change to the on-disk, log or replication format.** | ha-consumers | The `.hpp` diff is comments only. The `.cpp` diff adds no log append, no slotted-page write and no struct change. applylogdb never calls `oos_read`: it rebuilds values from log pages and reinserts them locally. | 3 |

Consumers whose behaviour changes: non-MVCC non-fixed scans of `_db_ha_apply_info` and `_db_serial` fail the statement. Flashback fails the request. CDC stalls (N5). `checkdb` reports `DISK_ERROR` instead of possibly computing keys from foreign bytes. The HA delay daemon, DML index maintenance, client fetch, unloaddb, the statistics sampler and compactdb are protected by latches or locks and are unaffected. The [ha-consumers report](#reports) has the full reader table, with 15 rows.

## Coverage and verification

Coverage is in [code-review-coverage.md](code-review-coverage.md). Every changed path had an owner, and every assignment completed.

Checks the coordinator ran itself (debug_gcc preset, GCC, head `2096884a17`):

| Check | Command | Result |
|---|---|---|
| Configure and full build | `just configure && just build` | **Failed**, for reasons unrelated to the PR. `unit_tests/oos/test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` do not compile: `heap_alloc_new_pages` has too few arguments. The PR does not touch these files (`git diff --quiet 64f49d2054 HEAD -- …`), and the PR description already notes that develop has this breakage (fixed by #8895). `oos_file.cpp` compiled cleanly for `cubridsa` and `cubrid`. |
| Targeted build | `cmake --build build_preset_debug_gcc --target test_oos_identity_stamp test_oos test_oos_boundaries test_oos_reclaim test_oos_no_logging test_oos_server test_oos_delete` | Passed |
| New tests and full binary, at the head | `ctest -R '^test_oos_identity_stamp$' -FA '.*'` against a scratch runtime copy, with the build tree's `libcubridsa` first in `LD_LIBRARY_PATH` | Passed. The systems reviewer also ran all 38 tests 5 times in shuffled order, and the 5 new tests 30 times; all passed. |
| Negative control on the base library | The same test binary with `libcubridsa` `11.5.0.3237-64f49d2`, which is the merge-base engine; source diff against `64f49d2054` under `src` is empty | Reused-slot test: `read_scalar` returned `0` where `-1398` was expected (rc 133). Deallocated-page test: `page_buffer.c:2604: pgbuf_fix_debug: Assertion 'false' failed` (rc 134). The coordinator reproduced both; they match the systems reviewer's table and the author's. |
| Existing OOS read-path suites, at the head | `ctest -R '^(test_oos\|test_oos_boundaries\|test_oos_reclaim\|test_oos_delete\|test_oos_server\|test_oos_no_logging\|test_oos_identity_stamp)$' -FA '.*'` with fixtures set up by hand | 7/7 passed. On the first run `test_oos_server` timed out because the scratch runtime's Java PL server failed to start. With `stored_procedure=no` in the scratch `cubrid.conf` it passed in 18.4 s. |
| TC rulebook checker | `cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 8954 --base origin/develop --fetch` | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked` (exit 0) |

Not run:

- Release (`NDEBUG`) build. The source argument covers it: the two `assert`s compile out and no variable becomes unused.
- A concurrent stress run of a reader against the reclaimer. The interleavings were argued from source at level 3; the deterministic tests reproduce each intermediate state.
- A CDC session (N5).
- A performance benchmark (N6).
- The other OOS binaries (`test_oos_sql_*`, crash recovery). gha-ci covers these.

### TC review

`tc/pr-8954` in `CUBRID/cubrid-testcases` (#4732, head `8d94c16d64`) has no changed files compared with `origin/develop` (`8cb80a6046`). `cubrid-testcases-private-ex` has no `tc/pr-8954` PR. Nothing needed review against `sql/AGENTS.md` and `sql/rules/*.md`.

The bug path is a reader overlapping a reclaim. That depends on interleaving and cannot be reached deterministically from SQL, so the engine PR's unit tests (`OosReadDuringReclaimTest`) are the right place for it. They drive the real reclaimer through its existing test hook, which stops it after deleting the tail chunk. Checker output:

```
cubrid-tc-rules-check origin/tc/pr-8954 (8d94c16d64) vs origin/develop (merge-base 8cb80a6046)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

Keep the TC PRs open until the final merge handoff (`/cubrid-pr-merge`).

## Unverified risks and dropped candidates

There is no material unverified risk. The remaining source-only items:

- The fixed-scan protection of `_db_serial` and the HA applier's own `_db_ha_apply_info` query depends on the plan staying a single-table PEEK scan. This was checked by sampling code only. It is unchanged by this PR: the PR only changes the outcome of an overlap, from foreign bytes or an assert to an error.
- N5 and N6, described above.

Dropped or rejected candidates, by reviewer:

- **concurrency-recovery: 8 rejected.**
  - ABA with an equal stamp: rejected under logging.
  - Page reallocated to another OOS file: the stamp differs.
  - A sector released between the probe and the fix: the type is checked after the latch.
  - Deadlock or new latch order.
  - Loss of the debug asserts on continuation index and length: this is a deliberate policy that matches the head check and the reclaimer.
  - `oos_read_many` length.
  - Callers using `dest` after an error.
  - No-logging NULL stamps.
- **systems: 7 rejected.**
  - Assert on a deallocated or retyped continuation: the test is executed.
  - Silent wrong data from slot reuse: the test is executed.
  - False rejection.
  - Payload overflow, `size_t` to `int` narrowing, and cyclic or 0-byte chunks.
  - Missing unfix on an exit path.
  - New latch-order edge.
  - Partial `dest` content.
- **ha-consumers: 10 rejected.** These are listed in its report, §10: log or replication change, applylogdb reading OOS, partial buffers, a caller handling `ER_PB_BAD_PAGEID`, vacuum, latch pattern, no-logging stamps, legacy layout, page-type false rejection and `oos_chain_ref` initializer order.

No candidate was disproven after being proposed as a defect. Each candidate above was rejected with source or execution evidence before it became a finding.

## Budget accounting

| Item | Value |
|---|---|
| Mode | Bounded. The user set no absolute budget, so no hard cap was enforced. Targets were set by prompt only. |
| Agents | 3 specialists, no retries or continuations: systems (sonnet, xhigh), concurrency-recovery (opus, xhigh) and ha-consumers (sonnet, xhigh). The model pool came from pstack `interrogate reviewers`. |
| Target and measured duration | Target 45–60 min each. Measured wall time: systems ≈ 12.6 min, concurrency-recovery ≈ 11.4 min, ha-consumers ≈ 13.5 min. |
| Token usage | Reported by the harness: systems ≈ 242k, concurrency-recovery ≈ 231k, ha-consumers ≈ 334k subagent tokens. Coordinator usage is unknown. |
| Targets | Met on wall time. No overshoot observed. |

## Reports

Each specialist's full report was saved as returned:

- [Systems + Storage/performance](code-review-reviewers/systems.md)
- [Concurrency + Recovery](code-review-reviewers/concurrency-recovery.md)
- [HA + consumers/compatibility](code-review-reviewers/ha-consumers.md)

Raw logs and probe scripts are kept in the local run directory `~/.local/state/cubrid-code-review/runs/pr-8954-2096884a17/` and are not published.
