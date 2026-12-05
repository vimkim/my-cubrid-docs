# CBRD-27981: disposition of the code review's non-blocking items (PR #8954)

Last modified: 2026-12-05 (Asia/Seoul).

Source: [code-review.md](code-review.md) for PR [CUBRID/cubrid#8954](https://github.com/CUBRID/cubrid/pull/8954) at head `2096884a17`. The review had 0 confirmed findings and 6 non-blocking (P3) items. On 2026-12-05 the user approved Option A: apply the items worth applying, with no scope expansion. The resulting commit is `970e7ac0ce` on `vimkim/cubrid:CBRD-27981`.

## Disposition

| Item | Decision | What changed / why not |
| --- | --- | --- |
| N1: the `oos_read` contract states "never delivers another chain's bytes" without its condition | **Applied** | `oos_file.hpp`: the `oos_read` contract now says the guarantee holds "as long as the chain was written with logging enabled", and why (identity stamps are unique across slot reuse only for logged writes). This matches the `oos_delete` contract in the same header. The paragraph was reflowed to 100 columns. |
| N2: the minimum-length `assert` runs before the stamp check, but the comments say identity comes first | **Applied (comments)** | The `assert` stays. It cannot fire on a reader-reclaim overlap: the page type is checked under the latch, and every record of an OOS page (a chunk, or the header page's stats record) is longer than a chain header. So reaching it means on-disk corruption, which is what the reclaimer's `oos_fix_expected_chunk` also asserts (`assert_release`). Two comments were corrected. In `oos_file.hpp`: "identity is compared before the occupant's position and length; only the minimum record size is checked first". At the `assert` in `oos_read_chunk_in_page`: why it is asserted while the identity, position and length checks are not. |
| N3: no tests for three cases (wrong continuation position or length with a matching stamp; a chain of 3+ chunks; a later request of a grouped read) | **Applied (3 tests)** | Added to `OosReadDuringReclaimTest` in `unit_tests/oos/test_oos_identity_stamp.cpp`, with a helper `write_chunk_header`: **(1)** `ContinuationWithTheLinkStampButAWrongPositionOrLengthIsRejected`: the tail keeps its link stamp, but `chunk_index` is set to 5, then `total_data_length` is set to +1. Both reads fail with -1398 and deliver no tail byte. After the header is restored, the same chain reads back whole. **(2)** `ReadOfAThreeChunkChainPassesTheIntactPrefixAndFailsAtTheDeletedTail`: a 3-chunk chain whose reclaim stops after the tail delete. The read accepts link 1 (to the intact middle chunk) and fails at link 2. **(3)** `GroupedReadFailsWhenALaterRequestMeetsADeletedContinuation`: `oos_read_many` with [intact chain, half-reclaimed chain] fails with -1398. The second buffer holds only fill and its own head bytes, and the intact chain still reads back alone. |
| N4: a legal reader-reclaim overlap is logged like corruption | **Applied (log text only)** | The error code stays `ER_HEAP_OOS_CORRUPTED_RECORD`, as CBRD-26950 and the JIRA completion condition require (end with -1398, no retry). The three `oos_error` lines a stale read can produce (page gone, empty slot, stamp mismatch) now include a hint from the new `oos_stale_read_hint (chunk_index)`. Chunk 0 gives "stale reference". Chunk 1 and later give "stale continuation link, the chain may be under a concurrent reclaim". The call-stack dump on -1398 (`call_stack_dump_error_codes`) is unchanged: changing it would affect every OOS corruption report, so it is out of scope. |
| N5: the CDC producer retries the same LSA forever on -1398 | **Not applied (pre-existing, out of scope)** | The base code already loops this way once a reclaim completes and the head is gone. The PR only turns the overlap window, which used to give a wrong value or an assert, into the same stall. CBRD-26939 (#8913) removes this OOS read from CDC. Fixing the CDC retry loop is a separate change to `log_manager.c`. |
| N6: each continuation chunk costs 2 more page fixes (sector-reservation probe) | **Not applied (out of scope, required by spec)** | OOS spec §2 requires continuation fixes to tolerate deallocated or retyped pages like the head fix. Skipping the probe would bring back a release-build read of a destroyed file's page. CBRD-28187 tracks a cheaper probe, and its result would apply here too. Not measured. |

## Verification (debug_gcc, local)

Commit `970e7ac0ce` (on top of `2096884a17`), debug_gcc preset, GCC:

| Check | Result |
| --- | --- |
| Build (`-k 0`) | Only `test_oos_vacuum_server` and `test_oos_real_vacuum_server` fail to compile. They are broken on develop (`heap_alloc_new_pages` arity, CBRD-28605, fixed by #8895) and the commit does not touch them. |
| `test_oos_identity_stamp` | **41/41 passed** (38 before plus the 3 new tests) |
| Full OOS ctest (`-R oos`, the 2 broken binaries excluded) | **73/73 passed** (295 s, installed libraries) |
| Branches the new tests reach (SA-mode OOS log) | `length mismatch at chunk 1` and `chunk index mismatch: expected 1` are hit now (the review saw 0 hits for the continuation length branch). Every `chunk 1` stale-read line carries the hint "stale continuation link, the chain may be under a concurrent reclaim". |
| Code style (CI astyle options; lefthook codestyle) | No changes |
| Static check (cppcheck, clang-tidy, CPD, lizard; merge base `64f49d2054` to `970e7ac0ce`) | 0 findings, no flagged complexity growth |

A first full-suite run had 1 timeout (`test_oos_trigger_threshold`). The cause was a `cub_master` left over from the previous day's ctest run in this worktree, which held the install environment. After that process was stopped, the test passed (29.7 s), and so did the full rerun above.

## Not changed

- Error codes, the on-disk/log format, the latch order, and the read algorithm. The commit changes comments, three `oos_error` format strings and tests only.
- The PR description. Its Remarks already cover the cost (N6). Whether to add a sentence for N4/N5 is left to the author.
