# Code review: CUBRID PR #8843 (CBRD-28277), attempt 3: rebase delta

**Goal.** This is a user-approved delta review of the rebased [CUBRID/cubrid#8843](https://github.com/CUBRID/cubrid/pull/8843) at head `d41a5420e0`. It follows the attempt-2 handoff. Attempt 2 ([code-review-a2.md](code-review-a2.md)) found the same seven commits clean on the old base `7bfcaf7c8c`. This review asks only whether those commits behave differently on top of the four new develop commits.

**Result.** The review found **no confirmed defect**, and the rebase introduced nothing that blocks the merge. `git range-diff` shows all seven commits are content-identical. A source review of how they interact with CBRD-28377, CBRD-28062, CBRD-28379 and CBRD-28404 found no change in behavior. At this head, the Debug build passed, the static check found nothing new, and `ctest -R oos` passed 76/76 against this head's installed server.

| Item | Value |
|---|---|
| Repository / PR | CUBRID/cubrid #8843 (draft, author vimkim, head `vimkim/cubrid:CBRD-28277` → `develop`) |
| Comparison | `git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e d41a5420e06d5d90dff3b6ba624777889535d5e0` |
| base SHA | `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` |
| head SHA | `d41a5420e06d5d90dff3b6ba624777889535d5e0` |
| merge-base SHA | `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` (same as base) |
| Patch SHA-256 | `76047ebcb34210f7fe543357c4f7498157bf1bca500bccf343ef48d394c588c3` |
| Base delta | `git diff 7bfcaf7c8c… 26c69b7c69…`: 4 develop commits, 26 files (sha256 `ddb5d28b…`) |
| Range-diff | `7bfcaf7c8c..9a70ba9222` vs `26c69b7c69..d41a5420e0`: 7/7 commits `=` |
| Snapshot date | 2026-12-01 (KST) |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** **no**. The rebase delta is covered, the PR's own logic was reviewed in attempts 1 and 2, and no material unverified risk remains.

## Confirmed findings

None.

## Minor findings (carried, non-blocking)

The code is identical to attempt 2, so attempt 2's minor items still apply unchanged:
- **M-1:** no test runs the corrupted-slot branch.
- **M-2:** `oos_chunk_exists` still returns `ER_SP_UNKNOWN_SLOTID` for a corrupted slot.
- **M-3:** the comment "rejected before anything is modified" is too strong.
- **M-4:** the `ER_REPL_ERROR` branch is untested.

See [code-review-a2.md](code-review-a2.md#minor-findings-p3-level-or-cleanup-non-blocking). The pre-existing defects P-1 to P-3 are also unchanged.

## Interaction with the new develop commits

| Develop commit | Overlap | Fact that makes the rebase safe | Evidence |
|---|---|---|---|
| `26c69b7c69` CBRD-28377: defer the OOS notification reclaim on a timed-out wait | `oos_file.cpp`: reclaim error handling, test hooks, FI head-fix timeout | **Error order.** `oos_reclaim_notified_chains` checks skip-if-permanent first, then the new transient deferral, then fail-stop (`oos_file.cpp:4399/4403/4410` and `:4473/4477/4486`). `oos_rv_reclaim_on_postpone` has no transient branch. The PR's `ER_HEAP_OOS_CORRUPTED_RECORD` is not in `oos_reclaim_error_is_transient`, so it is still skipped: never deferred forever and never fail-stopped.<br>**Empty-slot probe.** It never calls `spage_get_record`, so it leaves no `ER_SP_UNKNOWN_SLOTID` behind for the transient check to misread.<br>**Deferred reruns.** After the FI head-fix timeout, a rerun follows the head's link into a deleted, out-of-range, page-gone or reused slot. The PR's probe handles each case silently. Before the PR, such a rerun logged `ER_FAILED_ASSERTION`/`ER_SP_UNKNOWN_SLOTID` in release builds, so CBRD-28377 makes the PR more useful.<br>**Test hook.** The one-argument `oos_test_fail_reclaim_after_chunk_deletes (n)` now forwards to `(n, ER_GENERIC_ERROR)` (`oos_file.cpp:5105-5116`). Every use by the PR's test therefore resets the injected error. The two-argument callers are in separate test executables. | R1 level 3. Coordinator spot check of the error order and the hook (`coordinator/coord-spotcheck.txt`). `test_oos_real_vacuum_latch_timeout*`, `test_oos_real_vacuum_reclaim_fault`, `test_oos_reclaim` and `test_oos_eager_diagnostics` passed (level 4). |
| `a09a504592` CBRD-28062: configurable OOS trigger threshold | `heap_file.c` | The threshold decides which columns move to OOS, not record layout or alignment. VOT offsets are measured from a header of 8, 16 or 24 bytes, and the existing 4-byte alignment assert after every value (`heap_file.c:15447`) still holds. The PR's VOT flag-bit asserts therefore hold for any threshold. `load_object.c` does not read the threshold. The PR calls none of the changed signatures (`heap_oos_inline_target_size (const OID *)`, `oos_reclaim_notified_chains (…, defer_transient)`). | R1 level 3; build passed |
| `18607263cc` CBRD-28379: conditional-latch `waiter_exists` | none (`page_buffer.c`) | The PR adds no latch calls. Its probes run after an unchanged `oos_fix_page_if_oos`. | R1 level 2 |
| `c0eea28d87` CBRD-28404: log writer concurrency slot | `thread_entry.cpp` (the PR edits `thread_entry.hpp`) | The removed member `m_skip_end_resource_tracks_in_recycle` has no reference in develop's hunk or anywhere in `src`, and the build passed. | R1 level 2, build (level 4) |

## Coverage and verification

See [code-review-a3-coverage.md](code-review-a3-coverage.md).

All checks ran at `d41a5420e0` in `/home/vimkim/gh/cb/CBRD-28277-pr-8843` (clean, preset `debug_gcc`, `CMAKE_BUILD_TYPE=Debug`):

| Check | Command | Result |
|---|---|---|
| Static check | `cubrid-static-check 26c69b7c69… d41a5420e0…` | exit 0. No new cppcheck, clang-tidy, clone or complexity findings. All 5 .c/.cpp files were fully analyzed. |
| Build | `just build` | passed |
| Install | `cubrid service stop`, then `just install` | passed; installed `libcubrid.so` was built at this head (2026-12-01 00:38) |
| OOS suite | `ctest -R oos --output-on-failure` | **76/76 passed** (develop added 3 tests). The load average at start was about 109, and there were no timeouts. |
| Eager diagnostics, verbose | `ctest -R '^test_oos_eager_diagnostics$' -V` | 12/12, including `EmptySlotProbeLeavesTheErrorLogClean` and `EmptyContinuationAndOutOfRangeSlotProbesLeaveTheErrorLogClean` |

Not run:
- a release build (still needed for M-4);
- HA fault injection;
- develop-only tests whose names fall outside the `oos` filter, such as `test_pgbuf_conditional_latch_server`. They test develop commits, not this PR.

## Unverified risks and dropped candidates

- No material unverified risk remains.
- R1 disproved 2 hypotheses: (1) the rebase changes how a chain is skipped after a partial delete; (2) the debug assert fires on a slot that recovery re-created. It kept 0.

## Budget accounting

- **Mode:** bounded. The user set no absolute budget, and no hard cap was enforced.
- **Agents:** 1 reviewer, R1 on opus, at about 115k tokens and 24 tool calls against a target of about 25. No retries or nested agents.
- **Independent check:** this round had no second, independent seat, as the handoff planned. The PR's own logic already had two-model coverage in attempt 2.
- **Coordinator usage:** not measured. Account telemetry is unavailable.
