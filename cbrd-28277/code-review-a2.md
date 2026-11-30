# Code review: CUBRID PR #8843 (CBRD-28277), attempt 2: OOS final-review small fixes

**Goal.** This is the second self-review gate for [CUBRID/cubrid#8843](https://github.com/CUBRID/cubrid/pull/8843), "[CBRD-28277] Fix small defects from the OOS final review". The gate pinned head `9a70ba9222`. The incremental change since attempt 1 (`cfa352de6d`) was reviewed first. It answers attempt 1's three non-blocking suggestions (S-1 to S-3 in [code-review.md](code-review.md)).

**Result.** The review found **no confirmed defect** at the pinned head, and nothing blocks the merge.
- **S-1 is fixed.** A corrupted occupied OOS slot now fails with `ER_HEAP_OOS_CORRUPTED_RECORD`, so the committed reclaimer reports and skips the chain instead of fail-stopping on every restart.
- **S-2 is fixed.** The new assert holds in every reachable state, and the full OOS unit suite runs it in a Debug build.
- **S-3 is mostly fixed.** The empty-continuation and out-of-range probes now have a test. The `ER_REPL_ERROR` branch still has none.
- **Minor items.** Four remain (M-1 to M-4).

> **The PR moved after this snapshot.** It was rebased onto develop `26c69b7c69` (new head `d41a5420e0`). `git range-diff` shows all seven commits are content-identical (`=`). The four new develop commits touch two of this PR's files, including the OOS reclaim error handling in `oos_file.cpp` (CBRD-28377). The current head needs a delta review; see [PR movement](#pr-movement-after-the-snapshot).

| Item | Value |
|---|---|
| Repository / PR | CUBRID/cubrid #8843 (draft, author vimkim, head `vimkim/cubrid:CBRD-28277` → `develop`) |
| Comparison | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 9a70ba9222478807762e70afd1274c5cce836ec4` |
| Incremental comparison | `git diff cfa352de6d9ab4e7220ff5713c34fd4bbd8202a2 9a70ba9222478807762e70afd1274c5cce836ec4` (2 commits: `1cd44b43cf`, `9a70ba9222`; 2 files, +62/−4) |
| base SHA | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| head SHA | `9a70ba9222478807762e70afd1274c5cce836ec4` |
| merge-base SHA | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` (same as base) |
| Patch SHA-256 | full `59eeeb1f9ecb5398e237870f883e359087669e4a60ae30e1d4b6faf503d626e4`; incremental `e56dd3c60d77d4b56dfb323ce9255f988cf62c3b4e3df266c72fa60847d65e92` |
| Changed paths | 7 files, +152/−23, all modified. 5 are byte-identical to attempt 1 |
| Snapshot date | 2026-11-30 (KST) |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required for the reviewed snapshot:** **no**. No material unverified risk remains within `7bfcaf7c8c..9a70ba9222`.
- **For the current PR head:** a delta review of the rebase is required before merge. The rebase is patch-identical, but the base change touches the same reclaim error-handling code. This is a PR-movement item, not a finding about the reviewed code.

## Status of attempt-1 items

| Attempt-1 item | Status at `9a70ba9222` | Evidence |
|---|---|---|
| S-1: a corrupted occupied slot causes an `ER_SP_UNKNOWN_SLOTID` fail-stop loop | **Fixed.** `oos_fix_expected_chunk` maps a `spage_get_record` failure on a slot that `oos_is_slot_empty` reports occupied to `ER_HEAP_OOS_CORRUPTED_RECORD` (`oos_file.cpp:3479-3490`). Both reclaim callers of `oos_delete` send that code to `oos_reclaim_skip_if_permanent` (`oos_file.cpp:4121`). | Level 3 from R1 and R2 independently (Q1). The branch itself was not executed (M-1). |
| S-2: assert the slot invariant in `oos_is_slot_empty` | **Fixed** (`oos_file.cpp:3424-3437`). | Level 3 from both reviewers (Q2), plus level 4 for the states the Debug ctest exercises. |
| S-3: test gaps | **Mostly fixed.** The new test `EmptyContinuationAndOutOfRangeSlotProbesLeaveTheErrorLogClean` (`test_oos_eager_diagnostics.cpp:653`) covers the empty continuation slot and the out-of-range slotid. The `ER_REPL_ERROR` branch is still untested (M-4). | Executed, passed. |

## Confirmed findings

None.

## Minor findings (P3-level or cleanup, non-blocking)

1. **M-1: the new corrupted-slot branch has no test.** R1-a and R2-C1 found this independently.
   - **Gap:** the new test guards the probe paths that already worked at `cfa352de6d`. Nothing executes the `ER_HEAP_OOS_CORRUPTED_RECORD` mapping.
   - **Suggested test:** forge an occupied chunk slot's `offset_to_record` to a non-zero invalid value (below `sizeof(SPAGE_HEADER)`, or past the slot array) under a write latch. That value avoids the new debug assert. Then assert:
     - `oos_delete` returns `ER_HEAP_OOS_CORRUPTED_RECORD` with the page unfixed;
     - the reclaimer skips the chain without calling the fail-stop hook (`oos_test_set_reclaim_fail_stop_hook`).
2. **M-2: `oos_chunk_exists` still returns the raw `ER_SP_UNKNOWN_SLOTID` for the same corrupted slot** (`oos_file.cpp:3767`), while `oos_fix_expected_chunk` now returns `ER_HEAP_OOS_CORRUPTED_RECORD`. Only unit tests call `oos_chunk_exists` (coordinator grep), so the mismatch has no runtime effect. Aligning the two is optional.
3. **M-3: the comment overstates when a skipped chain was rejected.** The comments at `oos_file.cpp:3834` and `:4117` say a malformed chain is "rejected before anything is modified". That is false when the corruption is first seen in the write-latch pass of `oos_delete_chain`, after tail chunks were deleted. The consequence matches the design: the linked prefix leaks and a rerun skips it again. The same was already true of the existing record-length branch, so this predates the delta. The fix is a wording change.
4. **M-4 (carried from S-3): the `ER_REPL_ERROR` branch in `repl_log_insert_internal` is still untested.** Reaching it needs a release build, because the `assert (false)` placed before it fires in debug builds.

## Safety facts and effects outside the diff

| # | Behavior changed / consumer | Fact that makes it safe | Owner | Evidence |
|---|---|---|---|---|
| G1 | Error code for an occupied but unreadable slot in `oos_fix_expected_chunk` | With PEEK, `spage_get_record` fails only through `spage_is_unknown_slot` (`slotted_page.c:4524`): slot out of range, `offset_to_record` 0 or below the header, or the offset past the slot array. `oos_is_slot_empty` has already excluded out-of-range slots. On an ANCHORED OOS page, every insert sets `offset_to_record = offset_to_free_area`, which is at least the header size. Every delete sets offset 0 together with a deleted type in the same latched step. An offset of 0 on a live slot occurs only inside one latched spage call. A failure on an occupied slot therefore requires corruption. | R1 (opus), R2 (sonnet), independently | 3 |
| G2 | Consumers of the new `ER_HEAP_OOS_CORRUPTED_RECORD` | Only `oos_delete_chain` calls `oos_fix_expected_chunk`: in the collect pass (READ latch) and the delete pass (WRITE latch). The callers of `oos_delete` are `oos_rv_reclaim_on_postpone` (`:4147`) and `oos_reclaim_notified_chains` (`:4331`). Both send this code to `oos_reclaim_skip_if_permanent`, which reports the chain, calls `er_clear`, and continues. When every reference is skipped, an empty log record keeps the sysop non-empty. No other code handles this error specially; the only other mention is `call_stack_dump_error_codes`. The consequence is a leaked chain whose owner delete is already committed: no data loss and no false success. | R1, R2 | 3 |
| G3 | The new assert (`offset_to_record != 0 \|\| deleted`) | Same slot-state argument as G1. `spage_collect_statistics` (`slotted_page.c:1019-1021`) already asserts the same invariant for every OOS page in debug builds. Code outside `oos_file.cpp` never writes a `PAGE_OOS` slot array; a grep finds only type switches in `page_buffer.c` and `slotted_page.c`. | R1, R2, coordinator grep | 3, and 4 for the states the Debug ctest exercises (G5) |
| G4 | Error hygiene in the new branch | `er_set (ER_HEAP_OOS_CORRUPTED_RECORD)` replaces the error that `spage_get_record` set, so no stale error survives. Removing `ASSERT_ERROR_AND_SET` is correct because the code now sets its own error. The page is unfixed before the error is set, which is harmless. | R1, R2 | 2 |
| G5 | Execution | Debug build (`CMAKE_BUILD_TYPE=Debug`). `ctest -R oos` passed 73/73 in the SA tests. After installing this head's server binaries, the server tests passed and two timeouts passed on an isolated rerun (see below). Every OOS probe and delete in the suite runs through the new assert. | coordinator | 4 |

Cleared by execution: G3 and G5 for the reachable states the suite covers. G1 and G2 rest on complete source arguments that two models made independently. No material unproven safety fact remains.

## Coverage and verification

See [code-review-a2-coverage.md](code-review-a2-coverage.md). The incremental files had complete coverage from two independent reviewers on both shared questions. The five unchanged files keep attempt 1's coverage.

Checks run, all at `9a70ba9222` in `/home/vimkim/gh/cb/CBRD-28277-pr-8843` (clean, preset `debug_gcc`):

| Check | Command | Result |
|---|---|---|
| Build | `just build` | passed (exit 0) |
| Static check | `cubrid-static-check 7bfcaf7c8c… 9a70ba9222…` | exit 0. No new cppcheck, clang-tidy, clone, or complexity findings. All 5 changed .c/.cpp files were fully analyzed this time; attempt 1 had cppcheck timeouts. |
| OOS ctest run 1 | `ctest -R oos --output-on-failure` | 73/73 passed. The SA-linked tests (`libcubridsa` from the build tree) ran this head. `just install` was deferred (exit 75) because a stale `cub_master` from attempt 1 was holding the review install environment, so the 9 server-mode tests still ran attempt-1 binaries. |
| Eager diagnostics, verbose | `ctest -R '^test_oos_eager_diagnostics$' -V` | 12/12 passed, including both new probe tests |
| OOS ctest run 3, after a clean install | `cubrid service stop`, then `just install` (exit 0), then `ctest -R oos` | 71/73. The server-mode tests, including `test_oos_server_crash_recovery`, passed with this head's server. `test_oos_concurrent_insert_1` (60 s limit) and `test_oos_sql_deferred_write_preparation` (30 s limit) timed out while the host load average was about 57. |
| Timeout rerun | `ctest -R 'test_oos_concurrent_insert_1$\|test_oos_sql_deferred_write_preparation$'` | Both passed (10.2 s and 8.3 s) at load average about 13. The timeouts are attributed to host load. |

Not run: a release build, which is needed for M-4 and for the release-only path of the S-1 mapping; HA fault injection; a build or test of the rebased head.

## Unverified risks and dropped candidates

- No material unverified risk in the reviewed snapshot.
- **Debug versus release on a corrupted page.** For corruption with offset 0, the new assert fires in debug builds before the skip path can run. Corruption with other bad offsets reaches the skip path in both builds. This follows CUBRID's practice of asserting on corruption in debug builds and is not a defect.
- **Dropped counts.** R1: 5 hypotheses disproven, 3 kept as M-1 to M-3. R2: 3 disproven, 2 kept (merged into M-1 and M-3). R2's open questions (outside writers of `PAGE_OOS`, callers of `oos_chunk_exists`) were resolved by a coordinator grep.

### Pre-existing defects (carried from attempt 1; not attributable to this PR)

P-1 (OOS replication items may carry a non-PK key, from #7990), P-2 (a `class_name` leak in `replication.c` when the TDE algorithm lookup fails), and P-3 (a value leak in `heap_attrvalue_get_key` when the prefix-index branch runs out of memory) are unchanged. See [code-review.md](code-review.md#pre-existing-defects-not-attributable-to-this-pr-consider-separate-tickets).

## PR movement after the snapshot

The PR was rechecked before publication.

| | Reviewed snapshot | Live PR |
|---|---|---|
| base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` | `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` |
| head | `9a70ba9222478807762e70afd1274c5cce836ec4` | `d41a5420e06d5d90dff3b6ba624777889535d5e0` |

- **Kind of change:** a rebase onto develop. `git range-diff 7bfcaf7c8c..9a70ba9222 26c69b7c69..d41a5420e0` marks all seven commits `=`.
- **New develop commits:**
  - `18607263cc` CBRD-28379, conditional latch
  - `a09a504592` CBRD-28062, configurable OOS trigger threshold, touching `heap_file.c`
  - `c0eea28d87` CBRD-28404, log writer
  - `26c69b7c69` CBRD-28377, defer the OOS notification reclaim on a timed-out wait, touching `oos_file.cpp`
- **Possible interaction:** CBRD-28377 adds `oos_reclaim_error_is_transient`, an error class that the notification consumer defers instead of fail-stopping. It also makes the failure-injection error configurable (`oos_Test_fail_reclaim_error`), which the new test relies on through `oos_test_fail_reclaim_after_chunk_deletes`.
- **First look (level 2, not reviewed):** `ER_HEAP_OOS_CORRUPTED_RECORD` is not in the transient set and still goes to `oos_reclaim_skip_if_permanent`. The injected error defaults to `ER_GENERIC_ERROR`, which the new test expects.
- **Next check:** review `d41a5420e0` against `26c69b7c69`. Confirm in `oos_reclaim_notified_chains` the order of the skip check, the transient check and the fail-stop. Confirm that every test which sets the injected error resets it. Rerun `ctest -R oos` at the new head.

## Budget accounting

- **Mode:** bounded. The user set no absolute budget, and no hard cap was enforced. The per-reviewer targets were prompt targets only.
- **Agents:** 2 reviewers (R1 opus, R2 sonnet). No retries, continuation agents or nested agents.

  | Reviewer | Tokens (harness-reported) | Tool calls | Target |
  |---|---|---|---|
  | R1 | ~110k | 24 | ~25 |
  | R2 | ~165k | 29 | ~25 |

  R2 went past its target by about 4 calls.
- **Coordinator usage:** not measured. The reservation covered the build, three ctest runs and a focused rerun, the static check, greps, the movement analysis, and publication.
- **Account allowance telemetry:** unavailable.
