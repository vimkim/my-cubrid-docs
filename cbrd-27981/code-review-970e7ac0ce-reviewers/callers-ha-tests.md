**Verdict: no blocking defect found in the callers, HA or test-adequacy scope. Test execution is blocked, so none of the 8 new tests has run (T1–T8 below).**

## 1. Pinned identity
- `git rev-parse HEAD` returned `970e7ac0cef0818e9ec605588cb7d3502f773423`. The worktree `/home/vimkim/gh/cb/CBRD-27981-pr-8954` was clean.
- `gh-pr-info` reported PR #8954, base `develop`, head `CBRD-27981`, `headRefOid` equal to HEAD, state OPEN.
- The diff has three files: `src/storage/oos_file.cpp`, `src/storage/oos_file.hpp` (comments only) and `unit_tests/oos/test_oos_identity_stamp.cpp` (+305 lines).
- The task said 5 tests. The new class `OosReadDuringReclaimTest` has **8** tests (listing in section 8).

## 2. Paths inspected
- `src/storage/oos_file.cpp`: read path 2656–3162, insert path 2425–2640, reclaimer 3440–3762, test hook 202–204 and 5208–5220.
- `src/storage/oos_file.hpp` (whole diff).
- `src/storage/heap_oos.cpp`: 351–460, 616–694, 769–865.
- `src/storage/heap_oos_value_ref.cpp:108–125`.
- `src/storage/heap_file.c`: 12326–12395, 12730–12830, 12900–13060, and `heap_get_record_data_when_all_ready` at 8185–8225 and 33780–33830.
- `src/transaction/log_manager.c`: the CDC code at 11595–11640, 11776–11960 and 13572–14056.
- `src/transaction/flashback.c:1100–1160`.
- `src/transaction/log_applier.c`: 5215–5520 and the OOS cache.
- `src/transaction/locator_sr.c:7195–7255`.
- `src/storage/slotted_page.c` (`spage_get_record` and `spage_find_slot`), `src/storage/page_buffer.c:16518–16582`, `src/base/system_parameter.c:6215`, `src/storage/oos_log.hpp`.
- `unit_tests/oos/*` (the `oos_read` callers and header-tampering helpers) and `unit_tests/oos/CMakeLists.txt`.

## 3. Invariants checked and safety facts

**A. Callers**

- **SF-A1: the only callers of `oos_read` and `oos_read_many` are `heap_oos_value_ref::read_into` and `heap_oos_read_values`/`heap_oos_read_grouped_payloads`.** (level 2)
  - `grep` over `src` found exactly these. Everything else reaches them through them.
  - `read_into` is called only from `heap_attrvalue_read_oos_inline` (`heap_file.c:12380`) and the in-memory pending branch (`heap_oos.cpp:850`).
  - The expand path is `heap_record_replace_oos_oids` (`heap_oos.cpp:677`), reached from `heap_file.c:8202`, `8224` and `33803`.

- **SF-A2: no consumer uses the destination buffer after a failed read, so the partial output from a failed continuation is never consumed.** (level 2–3)
  - `heap_attrvalue_read_oos_inline` frees a heap-allocated buffer and sets `raw->data = NULL` (`heap_file.c:12381–12390`).
  - `heap_attrinfo_read_dbvalues_with_oos_prefetch` calls `heap_oos_free_grouped_payloads` unconditionally and only runs the value loop when `ret == NO_ERROR` (`heap_file.c:12938–12951`).
  - `heap_oos_read_values` failure returns `S_ERROR` before `heap_oos_compute_layout` and `heap_oos_build_record` run; its buffers are `std::vector`s released by RAII (`heap_oos.cpp:677–680`).
  - In `cdc_make_dml_loginfo`, the `exit:` label clears `old_values`, frees `new_values` and calls `heap_attrinfo_end` (`log_manager.c:14016–14054`).
  - Every parallel-scan caller checks the return value (`px_scan_slot_iterator.cpp:155`, `px_scan_index_leaf_slot_walker.cpp:581`).

- **SF-A3: `oos_read_many` with several requests fails the whole group, and no caller uses a per-request result.**
  - It returns at the first error. The group is all-or-nothing, matching SF-A2.

- **SF-A4: `ER_HEAP_OOS_CORRUPTED_RECORD` triggers no fatal or corruption-handling path.** (level 2)
  - The only other reference in `src` is the `call_stack_dump_error_codes[]` entry (`system_parameter.c:6229`). That list only controls a call-stack dump when `call_stack_dump_on_error` is enabled.
  - Severity is `ER_ERROR_SEVERITY`. Nothing marks the database corrupted, stops the server or stops vacuum.
  - Vacuum never calls these readers. A `grep` of `vacuum.c` and `vacuum_oos.cpp` for `heap_attrinfo`, `oos_read` and `heap_get_*` found nothing.

- **SF-A5: a continuation failure reaches the same consumer set as the head failure.**
  - The head-chunk path already returned this error and still does. No consumer sits behind a pre-existing head-failure guard.

- **SF-A6: debug asserts on the changed path.** (level 2)
  - The removed asserts (`idx == header.chunk_index`, `header.total_data_length == total`) became error returns.
  - `assert (oos_recdes.length >= OOS_RECORD_HEADER_SIZE)` is retained (`oos_file.cpp:2763`). It is reachable from a stale link only if a `PAGE_OOS` page holds a record shorter than 32 bytes. The only non-chunk record is `OOS_HDR_STATS`, which is well over 32 bytes: a VFID, 40 bytes of ints and floats, a VPID, 10 VPIDs and 10 `OOS_BESTSPACE` entries.
  - `assert (expected_index != 0 || writer.written () == 0)` is true by construction. Each head read uses a fresh writer in `oos_read` and in `oos_read_many`.
  - A missing slot is handled without assertion. `spage_find_slot` with `is_unknown_slot_check=true` returns NULL and `spage_get_record` returns `S_DOESNT_EXIST` (`slotted_page.c:3862–3880`).
  - A deallocated or retyped page goes through `pgbuf_fix_if_not_deallocated`, which maps `ER_PB_BAD_PAGEID` to a NULL page (`page_buffer.c:16550–16581`).

- **SF-A7: page fixes on the continuation path do not leak or deadlock.**
  - `oos_read_within_page` fixes one page via `oos_fix_page_if_oos` and releases it with `scope_exit`. A retyped page is unfixed inside the helper.
  - In `oos_read` and `oos_read_many`, the head page is unfixed before the continuation loop starts.
  - A reader therefore never holds two OOS pages, and the reclaimer also holds one OOS page at a time (`oos_delete_chain` 3661–3756). I found no latch cycle from the added continuation fixes.

- **SF-A8: termination and overflow.**
  - Every loop iteration needs `chunk_index == idx`, a non-empty payload and room in the writer. A cyclic link is now rejected by the index check as well as the empty-chunk check.

- **SF-A9: release-build compile risk.** (level 2)
  - `oos_error` is always active (`oos_log.hpp:156`), so `oos_stale_read_hint` is never unused. The retained and new asserts add no unused variables.
  - The coordinator's debug build compiled `oos_file.cpp` for `cubridsa` and `cubrid` and `test_oos_identity_stamp.cpp` without warnings in `build.log`. I did not exercise a release build.

- **SF-A10: intact chains cannot be falsely rejected by the new link-stamp check.** (level 3)
  - In `oos_insert_across_pages`, chunk i's `next_chunk_stamp` is the value `oos_insert_record_in_fixed_page` stored as chunk i+1's `identity_stamp` (`oos_file.cpp:2505–2531`). They are equal by construction, including when two chunks share a page and when logging is off.
  - `oos_insert_many` multi-chunk values also use `oos_insert_across_pages` (`oos_file.cpp:2364`).
  - Redo and undo restore the whole logged chunk image, stamps included (existing test `RecoveryCallbackWritesBackTheChunkImageStamp…`).
  - Unexecuted: T5 below exercises this, but I could not run it.

**B. HA, replication, CDC and format**

- **SF-B1: the log applier does not call `oos_read`, `oos_read_many` or any changed function.** (level 2)
  - `la_rebuild_oos_recdes` (`log_applier.c:5313–5520`) reassembles chunks from log pages in WAL order. It reads only `OOS_RECORD_HEADER.total_data_length` and `chunk_index` and ignores the next-chunk fields.
  - That is the "log applier validates `total_data_length`" comment in `oos_insert_across_pages` (`oos_file.cpp:2504`). It shares only the `OOS_RECORD_HEADER` struct definition and `OOS_RECORD_HEADER_SIZE` with the changed code, and both are unchanged.
  - On the slave, `locator_oos_insert_force` calls `oos_insert` (`locator_sr.c:7243`). That is the write path, which this PR does not touch, and it creates local chains with local stamps.

- **SF-B2: the PR changes no stored bytes and no log record format.** (level 2)
  - The `oos_file.hpp` diff contains only comment lines (a `grep` for non-comment `+/-` lines returned none).
  - The `oos_file.cpp` hunks all sit in the declarations and the read functions (about 2696–3120). None touch insert, delete, `oos_rv_*` or `RVOOS_*`.
  - The renamed static functions have no references outside `oos_file.cpp`. Only a comment at `unit_tests/oos/test_oos.cpp:763` mentions `oos_read_within_page`.

- **SF-B3: CDC and flashback reach the changed read path, but only through the head-failure error path.** (level 2–3)
  - `cdc_make_dml_loginfo` calls `heap_attrinfo_read_dbvalues` on undo and redo record images from the log (`log_manager.c:13675`, `13736`). If a stub there is stale, `oos_read` is called with the stale reference.
  - A flashback error goes back to the client (`flashback.c:1127–1135`).
  - The CDC producer loop's behavior on a non-ignorable error is the candidate in section 6.

**C. Tests**

- **SF-C1: the hook behaves as the tests assume.** (level 2)
  - `oos_test_fail_reclaim_after_chunk_deletes(1)` lets the first present chunk (the tail) through, because the counter drops from 1 to 0 and the delete runs.
  - At the next present chunk the counter is 0, so it resets to -1 and returns `ER_GENERIC_ERROR` before any delete (`oos_file.cpp:3694–3716`).
  - A rejected chunk is released by `scope_exit`. So a real `oos_delete` stops exactly after the tail delete, leaving the head (and the middle chunk in the 3-chunk case) alive.
  - The same hook pattern is used in `test_oos_reclaim.cpp` (lines 224, 254, 315, 348).

- **SF-C2: slot reuse is plausible.**
  - OOS pages are `ANCHORED` (`oos_file.cpp:3347`), so a freed slot is reused. T2 asserts the reuse explicitly with `ASSERT_TRUE (OID_EQ …)`, so a failure would be loud, not silent.

- **SF-C3: teardown.**
  - `TearDown` resets the hook, then runs `oos_remove_file` and a commit, as the base fixture does.
  - T4 releases its metadata page via `release_metadata_page`.
  - T6 restores the tampered header. Precedent for unlogged header edits exists in `test_oos_reclaim.cpp:129–132`.
  - `main` sets `break_on_failure = true`, so a failing test aborts the process and leaves no state for later tests.

**D. Existing tests and renames**
- No unit test, doc or source references the removed asserts or the renamed functions (SF-B2).
- The existing `oos_read` callers use intact chains or length mismatches, or poll for "gone". The length-mismatch tests (`test_oos_boundaries.cpp:144`, `test_oos.cpp:777`) still fail at the head check before any byte is copied, as before.
- The poll predicates `oos_unreadable` (`test_oos_real_vacuum_server.cpp:462`) and `chain_live` (`test_oos_update_reuse_server.cpp:399`) treat any non-`NO_ERROR` as "gone". They are not hurt by the new errors.

## 4. Commands and outputs

**Command 1.** Run by me; it only lists tests and does not boot a database or run ctest.
```
cd /home/vimkim/gh/cb/CBRD-27981-pr-8954 && timeout 60 direnv exec . build_preset_debug_gcc/bin/test_oos_identity_stamp --gtest_list_tests --gtest_filter='OosReadDuringReclaimTest.*'
```
Output:
```
OosReadDuringReclaimTest.
  ReadThatPassesTheHeadFailsAtTheDeletedContinuation
  ReadDeliversNoBytesOfAChainThatReusedTheContinuationSlot
  ReadFailsCleanlyAtADeallocatedContinuationPage
  ReadFailsCleanlyAtAContinuationPageReusedAsFileMetadata
  IntactMultiChunkChainReadsBackThroughEveryLink
  ContinuationWithTheLinkStampButAWrongPositionOrLengthIsRejected
  ReadOfAThreeChunkChainPassesTheIntactPrefixAndFailsAtTheDeletedTail
  GroupedReadFailsWhenALaterRequestMeetsADeletedContinuation
EXIT=0
```
- The binary is `build_preset_debug_gcc/bin/test_oos_identity_stamp` (mtime 13:05:54).
- I did not run the tests, per your instruction not to run ctest or start databases.

**Command 2.** The coordinator's `evidence/ctest-oos.log` ends `EXIT=8`.
- `test_oos_sql_log_cache` and `oos_setup_db` failed with `The directory in $CUBRID is invalid. (/home/vimkim/.cub/install/CBRD-27981-pr-8954/debug_gcc)` and `CUBRID_DATABASES must be set`.
- `test_oos_identity_stamp` is `Not Run` (`Failed test dependencies: oos_setup_db`).
- No new test ran in that log, so every test-behavior claim here is source-level (evidence 2–3, not 4).

**Replay recipe for the coordinator.** Not executed by me.
- Follow `unit_tests/oos/AGENTS.md` ("Running"):
  1. Set scratch `CUBRID` and `CUBRID_DATABASES`, and put `$CUBRID/bin` first in `PATH`.
  2. Run `cmake --build build_preset_debug_gcc --target install`.
  3. Run `ctest --test-dir build_preset_debug_gcc --no-tests=error -R test_oos_identity_stamp --output-on-failure`.
- The binary has `TIMEOUT 60` (`unit_tests/oos/CMakeLists.txt:380`). Record the duration, since 8 multi-chunk tests were added.
- **Differential probe.** Build a separate worktree at base `64f49d2054`, copy the head `test_oos_identity_stamp.cpp` into it, build and run only `OosReadDuringReclaimTest.*`.
  - Predicted base behavior from reading the pre-PR code: T2 returns `NO_ERROR` with the follower's 'B' bytes. T3 and T4 abort in debug or give `ER_PB_BAD_PAGEID`, or read a non-slotted page. T6 aborts in debug on the removed assert.
  - T1, T5, T7 and T8 should pass on the base. The deleted-slot (`S_DOESNT_EXIST`) branch already existed.

## 5. Test-adequacy assessment (all by source reading; none executed)

| Test | Bug path claimed | Verdict |
|---|---|---|
| T1 `ReadThatPassesTheHead…DeletedContinuation` | freed slot | Uses the real reclaimer via the hook. It checks the head survives, the tail is gone and both APIs return the error. It is a regression guard only, because the base already returned the error for an empty slot. |
| T2 `…ReusedTheContinuationSlot` | reused slot, same shape | **Discriminates against the base.** The follower's tail has the same index and length, so only the link stamp tells them apart. The test asserts slot reuse, same length, index 1 and a different stamp. `find_first_not_of("?A")` is non-vacuous: foreign 'B' bytes would fail it. It also reads the follower back whole. |
| T3 `…DeallocatedContinuationPage` | deallocated page | Discriminates. The tail sits on its own page, it commits, runs `oos_reclaim_empty_pages` and asserts `page_is_deallocated`. |
| T4 `…ReusedAsFileMetadata` | retyped page | Discriminates. The `PAGE_FTAB` page is filled with 0x5A, which is neither '?' nor 'A', so a copy of it would be detected. Intactness is asserted before and after, and the page is released. |
| T5 `IntactMultiChunk…EveryLink` | negative control | Reads 4 chunks with a non-uniform pattern through both APIs. It guards against a false reject of an intact chain. |
| T6 `…LinkStampButAWrongPositionOrLength` | position and length checks | Valid, but in release the base also returned the error. Only the debug assert differs. It restores the header, then re-reads the whole chain. |
| T7 `…ThreeChunkChain…` | intact prefix then deleted tail | Partially weak, see P3-1. |
| T8 `GroupedRead…LaterRequest…` | group with two requests | Covers a partially filled group and checks that the second buffer holds no foreign byte. |

- **`oos_read_many` continuation coverage:** every failing case calls `read_grouped` (one request), so the grouped continuation loop is covered for each failure mode. T8 covers two requests on different head pages. Not covered: two or more requests sharing one head page with a failing entry in the continuation vector.
- **Vacuous assertions:** none found. The "no foreign bytes" check only bites where a foreign byte is non-'A', which is T2 and T4. The other tests rely on the return-code and `er_errid` assertions.

## 6. Candidate findings

None is a defect that blocks the PR. All are P3 and all are unexecuted.

**P3-1: T7 cannot tell a failure at the middle chunk from a failure at the tail.**
- Location: `unit_tests/oos/test_oos_identity_stamp.cpp:702–734`.
- Preconditions: none; this is a property of the test.
- Source argument: the payload is uniform 'A', both failure points give the same error, and the output check only forbids bytes other than '?' and 'A'. So "passes the intact prefix" is claimed but not asserted. T5 would catch a false reject of an intact link, so the practical risk is low.
- Attribution: this change (new test). Evidence level 2. Reproduction: not executed.
- Suggested direction: use `make_repeated_pattern_string` and assert that the first `2*max_chunk` bytes of `out` equal the payload prefix and the rest stay '?'.

**P3-2: no test where several requests share one head page and one continuation fails.**
- Location: `oos_read_many` continuation vector, `oos_file.cpp:3115–3151`.
- Reproduction: not executed. A suggested test is two small-head, two-chunk values on one page, with the first value's tail reclaimed. Evidence level 2.

**P3-3: CDC producer retries the same LSA without backoff on any non-ignorable error.**
- Location: `log_manager.c:11883–11891` (`cdc_loginfo_producer_execute`), with the `error:` label of `cdc_log_extract` (about 11745) resetting `process_lsa` to the current LSA.
- Preconditions: a CDC log image whose OOS chain is stale. `cdc_make_dml_loginfo` then returns `ER_HEAP_OOS_CORRUPTED_RECORD`, which is not one of the three `CDC_IS_IGNORE_LOGINFO_ERROR` codes (`log_manager.c:191–194`).
- Attribution: pre-existing for a stale head, and CDC OOS handling is an acknowledged TODO (`log_manager.c:12580`, `13116`). The PR only extends the same outcome to stale continuation links, which previously gave wrong bytes in release or an assert in debug. Evidence level 3 (source path). Reproduction: not executed.
- Suggested direction: handle it in the CDC OOS work, not in this PR.

**P3-4: a benign overlap is reported as an error with "corrupted" text.**
- Location: `oos_file.cpp` (`oos_stale_page_read_error`, the `S_DOESNT_EXIST` branch, `oos_check_chunk_header`).
- Impact: the user-visible message is "Internal error: out-of-row storage record metadata is inconsistent or corrupted" (`msg/en_US.utf8/cubrid.msg:1519`). `oos_error` is always active and writes to the server error log (`oos_log.hpp:153–157`), and the code is in the call-stack-dump list. Operators or monitoring may read an expected overlap as corruption.
- Attribution: the log hint was added in this PR and softens it. The message and severity are inherited from the head case. This follows the PR's stated no-retry design. Evidence level 2.

## 7. Cleared risks and rejected hypotheses

| Hypothesis | Result |
|---|---|
| An intact chain is falsely rejected by the link-stamp check | Rejected: SF-A10, also with no-logging, since the link and stored stamps are equal by construction. |
| A consumer keeps partial output after a failed continuation | Rejected: SF-A2. |
| A consumer treats `ER_HEAP_OOS_CORRUPTED_RECORD` as fatal | Rejected: SF-A4. |
| The continuation fix leaks a page latch or creates a latch cycle | Rejected: SF-A7. |
| Release build breaks on the removed asserts or an unused helper | Rejected at source level: SF-A9. A release build was not run. |
| The log applier shares the changed read code | Rejected: SF-B1. |
| The PR changes on-disk or log bytes | Rejected: SF-B2. |
| Existing unit tests depend on the removed asserts or renamed functions | Rejected: none found (D). |
| Vacuum is affected as a reader | Rejected: vacuum has no `oos_read` or record-expand call. |
| The retained `assert (length >= header size)` can fire on a stale link | Rejected: the header-page stats record is over 32 bytes and no other record type lives on a `PAGE_OOS` page. |

## 8. Unresolved questions
1. **Runtime evidence for all 8 tests is missing.** The coordinator's ctest run had no `$CUBRID` install and no `CUBRID_DATABASES`, so nothing ran. Section 4 has the replay and differential recipe.
2. **Release-build compile and `-Werror`** were not run; only the debug build was inspected.
3. **Whether a blocked 60-second budget holds** with 8 more multi-chunk tests is unknown until the run.
4. **Whether the overlap is actually reachable for `_db_ha_apply_info`** (an MVCC-disabled class with an OOS column) belongs to the concurrency reviewer. I checked only the consumer side.
5. **Performance:** each continuation chunk now pays `disk_is_page_sector_reserved` (two cached volume-page fixes). The PR's own comments state this. It is for the storage and performance reviewer.

## 9. HA applicability decision
**Not applicable to the HA protocol, log or on-disk contracts, with one qualification.** The qualification is that the changed read code runs in master and slave `cub_server` for ordinary reads, which includes the MVCC-disabled `_db_ha_apply_info` reads the PR targets.
- The applylogdb applier rebuilds OOS values from WAL pages and never calls the changed functions (SF-B1).
- Its slave-side writes go through the untouched `oos_insert` write path (`locator_oos_insert_force`).
- The PR changes no record format and no shared field. The HA role's "readers of NULL or default fields" check does not apply, since no new record kind or field value exists.
- The one new reader of an existing field is `next_chunk_stamp`. It is always set together with a non-null `next_chunk_oid` and null together with a null OID (`oos_file.cpp:2468–2469`, `2505`, `2526–2527`).

## 10. Coverage and budget
Coverage: **partial.** Scopes A, B and D are complete at source level (evidence 2–3). Scope C is complete by reading, but no test was executed, so there is no level 4 evidence.

I used about 60 tool calls and ran nothing that builds, configures, installs, or starts a server or database. No files were written inside the worktree.