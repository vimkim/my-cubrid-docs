<!-- Saved verbatim by the coordinator from the in-process subagent's final text (model: sonnet, effort xhigh). -->
# Systems + Storage/performance review: PR #8954 (CBRD-27981)

## 1. Summary

I found no P0–P2 defect. Three of the five new tests fail or abort on the pre-fix engine and pass on the pinned head, so they exercise the new paths. I list four P3 items: a leftover assert that contradicts a comment, test coverage gaps, an unmeasured performance cost, and log noise inherited from the base.

The `ctest` command you specified cannot pass in this environment, for a reason unrelated to the PR (section 6). I ran the same test binary against a scratch runtime instead.

## 2. Pinned identity and scope

- **Identity.** `git rev-parse HEAD` returned `2096884a17d572f13416b03a29e95679e0172c0d`, which matches the pin. `git status --short` is empty, before and after my runs. `gh-pr-info` returned PR 8954, `headRefName` `CBRD-27981`, `baseRefName` `develop`, state OPEN.
- **Read in full.**
  - `src/storage/oos_file.cpp`: every hunk, plus the callees `oos_fix_page_if_oos`, `oos_insert_across_pages`, `oos_insert_record_in_fixed_page`, `oos_fix_expected_chunk`, `oos_collect_chain_prefix`, `oos_delete_chain`, `oos_rv_redo_insert`.
  - `src/storage/oos_file.hpp`.
  - `unit_tests/oos/test_oos_identity_stamp.cpp`, new hunk and fixtures.
- **Callees and callers followed.**
  - `src/storage/page_buffer.c`: `pgbuf_fix_if_not_deallocated_with_caller`, `pgbuf_fix` (deallocated-page switch), `pgbuf_lockfree_fix_ro`, `pgbuf_get_page_ptype`, `pgbuf_check_bcb_page_vpid`.
  - `src/storage/disk_manager.c`: `disk_is_page_sector_reserved`, `disk_is_sector_reserved`, `disk_get_volheader_internal`.
  - `src/storage/slotted_page.c`: `spage_get_record`, `spage_find_slot`, `spage_is_unknown_slot`.
  - `src/base/byte_span_writer.hpp`, `src/base/error_manager.h` (`assert_release`), `src/storage/oos_log.hpp`.
  - `src/storage/heap_oos_value_ref.cpp` and `src/storage/heap_oos.cpp` (callers of `oos_read` and `oos_read_many`).
- **Design note.** `/home/vimkim/gh/my-cubrid-docs/cbrd-27981/reader-overlap-analysis.md`. I read it after forming my own conclusions, and used it only to compare claims.

## 3. Invariants and safety facts

Evidence levels follow the shared method (1 = assertion only, 2 = source locations, 3 = complete path argument, 4 = executed probe or test, 5 = reproduction in a running database).

| # | Safety fact | Level | Evidence |
|---|---|---|---|
| F1 | Every continuation page is fixed through `oos_fix_page_if_oos`. Its result is `NO_ERROR` with a NULL page when the sector is released, the page is deallocated, or the type is not `PAGE_OOS`. Any other failure, including `ER_INTERRUPTED` and I/O errors, returns its own error. | 4 | Source: `pgbuf_fix_if_not_deallocated_with_caller` clears only `ER_PB_BAD_PAGEID`. The deallocated page is detected by `ptype == PAGE_UNKNOWN` in `pgbuf_fix` (`page_buffer.c` ~2603–2625) and never asserts for `OLD_PAGE_MAYBE_DEALLOCATED`. Executed: deallocated-page and `PAGE_FTAB` tests pass on the PR library and abort on the pre-fix library (section 5). |
| F2 | After a NO_ERROR+NULL return, the error state is clean and nothing is latched. | 3 | The `ER_PB_BAD_PAGEID` warning set by `pgbuf_fix` is `er_clear()`ed inside `pgbuf_fix_if_not_deallocated`. The `DISK_INVALID` and retyped paths set no error. The retyped path unfixes with `pgbuf_unfix_and_init`. `oos_stale_page_read_error` then sets `ER_HEAP_OOS_CORRUPTED_RECORD`. |
| F3 | Identity stamp is checked before any payload copy, and before the occupant's chunk index and length are interpreted. | 4 | `oos_read_chunk_in_page` runs `oos_check_chunk_header` before `writer.append`. The slot-reuse test returns NO_ERROR on the pre-fix engine and `ER_HEAP_OOS_CORRUPTED_RECORD` on the PR engine. See P3-S1 for the one thing interpreted earlier. |
| F4 | `expected_length` is identical to the old value. | 3 | `oos_read`: `static_cast<int>(dest.size())`. The old code used `static_cast<int>(writer.remaining())` on a fresh writer, which equals `dest.size()`. `oos_read_many`: `static_cast<int>(requests[j].dest.size())`. The continuation path is unchanged and already used `dest.size()`. |
| F5 | The int narrowing is safe. | 3 | `oos_read_many` rejects `dest.size() > INT_MAX` up front. `heap_oos_value_ref::parse` bounds the stub length by `DB_MAX_STRING_LENGTH`. `oos_read` itself has no INT_MAX guard, which is unchanged by this PR. |
| F6 | The new `assert (expected_index != 0 || writer.written () == 0)` cannot fire. | 3 | The head is read with `expected_index == 0` only from `oos_read` (a fresh writer) and `oos_read_many` (a fresh writer per request). Continuations use index ≥ 1. |
| F7 | A matching stamp, index and length with an oversized payload cannot overflow `dest`. | 3 | `byte_span_writer::append` returns false without a partial copy when `n > remaining()`, and the code maps that to `ER_HEAP_OOS_CORRUPTED_RECORD`. `payload_len = length - 32` is non-negative because the length check precedes it. |
| F8 | Cyclic or empty chunks terminate. | 3 | A cycle fails the `chunk_index != expected_index` check on the second visit. Each non-empty chunk consumes writer capacity, and the 0-byte guard is retained. |
| F9 | The page is unfixed on every path. | 3 | `oos_read_within_page` has no early return between a successful fix and the `scope_exit`. In `oos_read` and `oos_read_many` the head `scope_exit` is in an inner block that closes before the continuations loop. The reader holds at most one OOS page at a time. |
| F10 | `oos_check_chunk_header` and `oos_read_chunk_in_page` throw nothing. | 2 | `oos_read_across_pages` has no throwing STL calls. `oos_read_many` keeps its `std::bad_alloc` catch around `continuations.push_back`. |
| F11 | No remaining assert is reachable on the overlap path. | 3 | In `spage_is_unknown_slot`, `assert_release` is compiled to `assert` only when `NDEBUG` is undefined. In that case the branch actually compiled is `er_log_debug` with no assert. In release builds it sets a notification-severity `ER_FAILED_ASSERTION` error. The old `assert (idx == header.chunk_index)` and `assert (header.total_data_length == ...)` in `oos_read_across_pages` are gone. Only the length assert in P3-S1 remains. |
| F12 | A valid chain written by this code never has a link stamp that differs from the next chunk's stamp. | 3 | `oos_insert_across_pages` is the only writer of multi-chunk chains. `next_chunk_stamp = chunk_identity_stamp`, which is the same `stamped_header.identity_stamp` stored in the chunk by `oos_insert_record_in_fixed_page`. Single-chunk values write `NULL_LSA`. `oos_rv_redo_insert` restores the logged image including the header. `next_chunk_stamp` has been in the header since the OOS feature commit `68a9c7766f`, so there is no pre-stamp on-disk layout. NULL stamps compare equal, so no-logging chains still read. |
| F13 | There is no new latch-order edge. | 3 | The sector probe fixes the volume header and sector-table pages and unfixes them before the data page is fixed. The head page is already unfixed. The continuation path therefore takes the same latch classes, in the same order, as the head path already did before this PR, including under a caller's heap-page latch. |
| F14 | `oos_error` format strings match their arguments. | 3 | `oos_error` has no `printf` attribute, so the compiler does not check it. I counted every new call by hand: the stale-page, slot-empty, stamp, index, length and empty-chunk messages all match. |
| F15 | The change compiles in both modes. | 4 | `build.log`: `oos_file.cpp.o` built for `sa/cubridsa` (line 1202) and `cubrid/cubrid` (line 2098) with no OOS warnings. The test object is built too. The `NDEBUG` variant was not built. In it the two `assert`s compile out and no variable becomes unused. |

## 4. Performance (code-derived and model-based; nothing measured)

Per continuation chunk, before the PR: one `pgbuf_fix` and unfix of the data page.

After the PR, each continuation chunk adds:
- `disk_is_page_sector_reserved`: the volume-header page fix (`disk_get_volheader`), then the sector-table page fix (`disk_is_sector_reserved`) because OOS pages lie above `sys_lastpage`. Both are READ latch.
- Two `logtb_set_check_interrupt` and two `logtb_set_thread_wait_msecs` calls.
- `pgbuf_fix` with `OLD_PAGE_MAYBE_DEALLOCATED` on the data page, which costs the same as `OLD_PAGE` because the deallocation test is one `ptype` compare.
- `pgbuf_get_page_ptype`.

So each continuation goes from 1 to 3 page-buffer fix/unfix pairs. That matches the design document's count of 4 to 6 fetches for a 2-chunk value, and the chain's total goes from `3 + N` to `3 * (1 + N)` for `N` continuations. `PSTAT_PB_NUM_FETCHES` and the SQL-trace `oos_read_stats.fetches` rise accordingly.

Model-based concerns, to be treated as open questions:
- The two extra pages are the same hot buffer-control blocks for every OOS read on a volume. `pgbuf_lockfree_fix_ro` is a CAS on one latch word per fix. It falls back to the BCB-mutex slow path whenever `fcnt == 0`, which is likely when readers are sparse.
- Contention on those two blocks is the open question. I have no benchmark. A decisive check would be a parallel scan of a table with a multi-chunk OOS column, base vs PR, in a release build, comparing fetch counts and time.
- The design document defers cheaper probing to CBRD-28187, and notes that skipping the probe for continuations only would reintroduce a release-build read of a destroyed file's page.

## 5. Commands run

All evidence files are under `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8954-2096884a17/reviewer-systems/evidence/`.

**A. The ctest you authorized, as specified.** `ctest --test-dir .../build_preset_debug_gcc -R test_oos_identity_stamp --output-on-failure`, saved in `ctest-run1.txt`. **Exit status 8.**
```
1/3 Test #2: oos_setup_db .......***Failed 0.02 sec
oos_db_common.sh: line 33: CUBRID_DATABASES: CUBRID_DATABASES must be set
2/3 Test #30: test_oos_identity_stamp ***Not Run  (Failed test dependencies: oos_setup_db)
3/3 Test #3: oos_cleanup_db ....***Failed 0.02 sec
```

**B. Same test through ctest, against a scratch runtime** (`ctest-scratch-run.txt`, script `run_oos_ctest.sh`). I copied `~/.cub/install/CBRD-27981/debug_gcc` to the scratchpad `runtime/`, excluding `databases`, `log`, `var` and `tmp`. I ran the repo's fixture scripts by hand, then ran ctest with `-FA '.*'` so the baked fixture tests do not run. `LD_LIBRARY_PATH` put the build tree's `sa` first.
```
== identity: HEAD 2096884a17d572f13416b03a29e95679e0172c0d
setup_exit=0     (CUBRID 11.5.0 (11.5.0.3238) (64 debug build))
1/1 Test #30: test_oos_identity_stamp .... Passed 1.61 sec
100% tests passed, 0 tests failed out of 1      ctest_exit=0
cleanup_exit=0
```

**C. New tests, directly against the PR library** (`direct-pr-new-tests.txt`, `run_direct.sh pr`). `ldd` resolved `libcubridsa.so.11.5` to `build_preset_debug_gcc/sa/`. **Exit status 0.**
```
[  OK ] OosReadDuringReclaimTest.ReadThatPassesTheHeadFailsAtTheDeletedContinuation (3 ms)
[  OK ] ...ReadDeliversNoBytesOfAChainThatReusedTheContinuationSlot (4 ms)
[  OK ] ...ReadFailsCleanlyAtADeallocatedContinuationPage (6 ms)
[  OK ] ...ReadFailsCleanlyAtAContinuationPageReusedAsFileMetadata (9 ms)
[  OK ] ...IntactMultiChunkChainReadsBackThroughEveryLink (4 ms)
[  PASSED  ] 5 tests.
```

**D. Full binary and ordering checks** (`direct-pr-full-shuffle.txt`, `run_shuffle.sh`). All exit status 0.
- Default order: `[  PASSED  ] 38 tests.`
- `--gtest_shuffle --gtest_repeat=5`: 38 tests passed in each of the 5 runs.
- New tests with `--gtest_repeat=30`: `30 [  PASSED  ] 5 tests.`

**E. Negative control: same binary, pre-fix engine library** (`direct-base-control.txt`, `run_direct.sh base`, one test per process).
- Library: `~/.cub/install/CBRD-28273/debug_gcc/lib/libcubridsa.so.11.5`. That worktree's HEAD is `a2bdd0e3c7`, a tests-only commit on `64f49d2054`.
- Provenance checks: `git diff --stat 64f49d2054 a2bdd0e3c7 -- src` is empty and the worktree is clean. The library embeds version `11.5.0.3237-64f49d2`. It contains the old message `head page deallocated or no longer an OOS page` and not the new `page of chunk %d deallocated`.
- The PR library contains the new message and not the old one, checked with `grep -a`.
- This is another session's install, not a rebuild of the merge base by me.

| Test | Pre-fix engine | Exit |
|---|---|---|
| `ReadThatPassesTheHeadFailsAtTheDeletedContinuation` | OK | 0 |
| `ReadDeliversNoBytesOfAChainThatReusedTheContinuationSlot` | `read_scalar (ref, length, out)` was `0`, expected `-1398`, at `test_oos_identity_stamp.cpp:1532`, then core dump | 133 |
| `ReadFailsCleanlyAtADeallocatedContinuationPage` | `page_buffer.c:2604: pgbuf_fix_debug ... Assertion 'false' failed`, core dump | 134 |
| `ReadFailsCleanlyAtAContinuationPageReusedAsFileMetadata` | `slotted_page.c:3871: spage_get_record ... Assertion '(page_header_p)->offset_to_free_area < SPAGE_DB_PAGESIZE' failed`, core dump | 134 |
| `IntactMultiChunkChainReadsBackThroughEveryLink` | OK | 0 |

This matches the author's before/after table in the design document. The two passing controls are expected: the deleted-slot case already produced the error before the PR, and the intact chain must read back on both.

**F. Branch-hit counts** in the PR-library error log (`error-log-branch-counts.txt`):
```
identity stamp mismatch at chunk 1 : 74
slot of chunk 1 holds no record : 74
page of chunk 1 deallocated or no longer an OOS page : 148
chunk index mismatch : 12      (existing non-head tests)
length mismatch at chunk : 0   (no test in this binary reaches it)
ER_PB_BAD_PAGEID / Invalid page : 0
```
The log accumulates across all runs in that directory, including the base-library runs. The new message texts only come from the PR library.

I did not run the other OOS unit-test binaries (`test_oos`, `test_oos_boundaries` and the rest). Only `test_oos_identity_stamp` was built, and I was told not to build others. The design document reports 75/75 passing for the suite excluding the two files that do not compile; I did not replicate that.

## 6. Environment finding for the coordinator's replay

The ctest command as written fails for an environment reason, not a PR reason.
- `unit_tests/oos/CMakeLists.txt` bakes `$ENV{CUBRID}`, `$ENV{CUBRID_DATABASES}` and `$ENV{PATH}` into the `oos_setup_db` and `oos_cleanup_db` commands at configure time. The build ran in a build-only direnv (`Runtime: build-only`), so `CUBRID_DATABASES` was empty.
- No `cubrid` utility or installed runtime exists for this worktree (`bin/` holds only `cci_applier`, `gencat` and the test binary).

To replay: run `bash .../evidence/run_oos_ctest.sh` (it uses the scratchpad runtime at `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-27981-pr-8954/5744b00d-a5a2-479d-8b4b-760577b175ff/scratchpad/runtime`, which is still there). The scripts `run_direct.sh` and `run_shuffle.sh` are in the same evidence directory.

`ctest` and the new-test runs did not modify the source checkout, and git status is empty. `ctest` wrote its `Testing/` log into `build_preset_debug_gcc`, as expected. My runs wrote their error logs into the scratchpad `run/` directory. No server processes were started by me; the three `cub_master` processes visible predate this session (Nov 12 and Dec 3).

## 7. Candidate findings

None reached P2.

### S-1: leftover debug assert, and a comment that overstates the stamp-first ordering (proposed P3)

- **Location.** `src/storage/oos_file.cpp`, `oos_read_chunk_in_page`, about lines 2742–2752 (the lines between the `S_DOESNT_EXIST` check and the header `memcpy`); the claim is in the `oos_check_chunk_header` and `oos_read_chunk_in_page` comments.
- **Failure.** `assert (oos_recdes.length >= OOS_RECORD_HEADER_SIZE)` runs before the stamp check. The occupant's record length is interpreted first, and in a debug build it can abort. This contradicts the comments "Nothing here is asserted" and "Identity is compared before any other property of the current occupant is interpreted".
- **Reachability.** On a valid `PAGE_OOS` page every record is a `REC_HOME` chunk with a 32-byte header (`oos_rv_redo_insert` asserts `REC_HOME`; `oos_insert_record_in_fixed_page` is the only normal insert). The assert fires only on real on-disk corruption. A reused slot cannot trigger it. This is a documentation and consistency nit, not a reachable defect.
- **Not a regression.** It is pre-existing for the head. The PR now applies it to continuations.
- **Direction.** Keep only the runtime check, as in `oos_fix_expected_chunk`, or amend the comments to say the length is read first.
- **Level 3. Disproof attempt:** looked for any non-chunk record type on `PAGE_OOS` pages; found none.

### S-2: test coverage gaps, none blocking (proposed P3)

- **Chunk index.** No test makes a continuation carry a matching stamp but the wrong `chunk_index`. The new `expected_index` parameterisation for index ≥ 1 is covered only by the intact 4-chunk test, which passes through indices 1–3.
- **Total length.** The `total_data_length` mismatch branch (`length mismatch at chunk`) has 0 hits in the identity-stamp binary, for the head and for continuations. Head length mismatch is covered elsewhere (`test_oos.cpp` ~796 and `OosBoundaries.CallerLengthOneByteEitherSideRejectsAndPreservesStoredBytes`), but I did not run those binaries.
- **Mid-chain and grouped reads.** There is no test for a deleted or reused slot mid-chain (index ≥ 2). A deleted tail of a 3+ chunk chain would be the natural case. All failure tests use 2-chunk chains. No test has a multi-request grouped read where only a later request fails in its continuation.
- **Failure mode, not pass mode.** `insert_and_reclaim_tail_only (payload, ref, tail)` is a `void` helper that uses `ASSERT_*`. A fatal failure returns only from the helper, so the test body continues with default-initialised `oos_chain_ref ref, tail`. In debug that is likely to abort rather than report a clean failure. The same pattern exists in older tests (for example `oos_chain_ref stale;`).
- **Cleanup.** In the metadata-page test, a failing `ASSERT` before `release_metadata_page` leaves a `PAGE_FTAB` page in the file. The fixture's own comment says this can collide with the next test's allocations. It affects the failure path only, and the pattern matches the existing metadata tests.
- **Slot placement.** The slot-reuse test depends on best-space choosing the freed tail's page and the first free slot id. It asserts the layout it needs (`ASSERT_TRUE (OID_EQ (&follower_head.next_chunk_oid, &tail.head_oid))`), so a future change fails loudly rather than silently passing.
- **State and ordering.** The global reclaim-failure hook is disarmed after use and in `TearDown`. The 5-run shuffled and 30× repeats found no order dependence or leaked state.
- **Cheapest decisive check for the gaps.** Reuse the unlogged `corrupt_chunk_index` pattern from `test_oos_reclaim.cpp` on a continuation, and add a 3-chunk variant of the tail-deleted test. I did not write these probes, because that needs a compile and I was told not to build.

### S-3: performance, open question (proposed P3)

- **What changes.** Each continuation chunk adds two cached-page fixes (section 4). This follows from code and the design document's count, not from a benchmark.
- **Open.** Whether the contention concern shows up under a parallel multi-chunk scan.

### S-4: log noise on a now-routine path (proposed P3, observation inherited from the base)

- **What happens.** In a release build a legal overlap hit on a deleted slot sets the following before the OOS code replaces the final error with `ER_HEAP_OOS_CORRUPTED_RECORD`:
  - `spage_is_unknown_slot`'s `assert_release` sets a notification-severity `ER_FAILED_ASSERTION`.
  - `spage_get_record` sets an error-severity `ER_SP_UNKNOWN_SLOTID`.
  - `oos_error` writes an additional line.
- **Inconsistency.** The reclaimer's `oos_fix_expected_chunk` calls `er_clear()` in the same situation. The reader does not.
- **Status.** Pre-existing for the head. The final error code is correct. I classify it as observation only.

## 8. Cleared risks and rejected hypotheses

- **Debug assert on a deallocated or retyped continuation page.** Rejected, with execution evidence.
  - The pre-fix engine aborts at `pgbuf_fix_debug:2604` and at `spage_get_record:3871`.
  - The PR engine returns `ER_HEAP_OOS_CORRUPTED_RECORD` on both.
  - Limit: the debug-build assert in `pgbuf_check_bcb_page_vpid` (page-id mismatch, outside crash recovery) is not reachable through a link read from a live, stamped head. That is a source argument only.
- **Silent wrong data from a reused continuation slot.** Rejected.
  - The pre-fix engine returned NO_ERROR with the follower's bytes. The PR engine fails before any payload copy.
  - The stamp-uniqueness assumption holds only while logging is on. The existing comment on `oos_insert_record_in_fixed_page` documents that no-logging loads can repeat stamps.
- **False rejection of a valid chain** (the shared challenge assigned to other reviewers). I found none from the systems side.
  - Only `oos_insert_across_pages` writes multi-chunk chains, and its stored and linked stamps are the same variable.
  - Recovery redo restores the header image.
  - The intact 4-chunk chain reads back through scalar and grouped reads.
  - Not covered: a chain that crash recovery redoes, then reads. The existing test `RecoveryCallbackWritesBackTheChunkImageStampIncluded` covers the callback, not an end-to-end multi-chunk read, and I did not execute a crash probe.
- **Payload overflow, `size_t` to `int` narrowing, and cyclic or empty chunks.** Cleared (section 3, F5–F8).
- **Scope exits and unfix on every path.** Cleared (F9).
- **New deadlock or latch-order edge.** Cleared (F13).
- **Partial `dest` on error.** The header comment's claim ("bytes of the chain ref names, never bytes of another chain") holds under the same stamp-uniqueness assumption, since every copied chunk passed the stamp, index and length checks first. Callers (`heap_oos_value_ref::read_into`, `heap_oos_expand`, `heap_oos_read_grouped_payloads`) return the error and discard the buffers. A group failure leaves earlier requests complete and later ones untouched.

## 9. Open questions

1. **Performance.** Does the extra probe per continuation chunk measurably affect a parallel multi-chunk scan? (S-3.)
2. **Hit path.** Should the reader `er_clear()` after `S_DOESNT_EXIST`, as the reclaimer does, so a legal overlap does not log two error-severity lines (S-4)? It is cosmetic.
3. **Provenance of the control library.** My base library is another worktree's install of the merge-base engine plus a tests-only commit. If the coordinator wants a strict control, it should rebuild `libcubridsa` from `64f49d2054`; the result should match the table above.
4. **Other OOS binaries.** `test_oos`, `test_oos_boundaries` and the rest were not built or run (see section 5).

## 10. Coverage and budget

- **Coverage: complete** for the assigned source and test hunks, with one limit. Only the debug build was exercised, because only that build exists; the `NDEBUG` variant was reasoned about from source (level 3), not compiled. Items 1–7 of the assignment are all covered.
- **Budget.** About 55 minutes of work, within the 45–60 minute target. No nested agents. Nothing posted or pushed. The source checkout was not modified; `git status` is empty at HEAD `2096884a17`.
- **Scratch use.** The scratchpad holds roughly 490 MB (the runtime copy, `baselib` symlink, `run/` logs). Probe scripts are in the evidence directory.
