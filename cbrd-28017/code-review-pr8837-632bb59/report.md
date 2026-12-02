# Code review: CUBRID PR #8837 (CBRD-28017), attempt 3, head `632bb59a78`

**Goal:** re-review [CUBRID/cubrid#8837](https://github.com/CUBRID/cubrid/pull/8837), "[CBRD-28017] Fix OOS best-page search ignoring header access errors", at the new head. This is the self-review gate of `cubrid-pr-flow`, attempt 3.

**Most consequential result:** no confirmed defect.

Head `632bb59a78` is the attempt-2 head `9d4dd29372` rebased onto a newer `develop`. The PR's own changes are byte-identical to the reviewed version: the 218 added and removed lines match exactly, and `git range-diff` shows only context-line differences. The 57 base commits pulled in by the rebase do not change any code the PR depends on. Every OOS test that could be built passes, including all 5 new `Header*` tests.

One finding does not belong to this PR. `develop` itself, at both the PR's merge base and its current base, fails to compile two OOS vacuum unit tests when `UNIT_TEST_OOS=ON`. Open PR [#8895](https://github.com/CUBRID/cubrid/pull/8895) already tracks it.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`
- **Follow-up review required:** no.
  - The rebase is content-neutral for the PR's lines.
  - The base interaction was checked from source (level 3), and the PR's tests ran on the new base (level 4).
  - The remaining minor note, M1, is optional wording.
  - The develop compile break is pre-existing and tracked by #8895. It is not caused by this PR.

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid, PR #8837 (draft; author vimkim; base `develop`, head branch `CBRD-28017`) |
| Base SHA (PR `baseRefOid`) | `09a34bf50ca317cba348ee11144a18094b6ddddf` |
| Merge-base SHA | `fc874e82ad819596628c9503d260dfd7b7b0756a` |
| Head SHA | `632bb59a78ebe8faad1fb128734c3df4a7d4c94a` (PR commits `e793b2788c`, `632bb59a78`) |
| Full comparison | `git diff fc874e82ad819596628c9503d260dfd7b7b0756a 632bb59a78ebe8faad1fb128734c3df4a7d4c94a` (SHA-256 `4c5160bfd98b7f8c113adba8b75aeb3f5af27b2c76b52fcae4e581bea2d09e5e`; 3 files, +183/−35) |
| Previously reviewed | merge base `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` → head `9d4dd29372b6a82b43d0546e68a2d2a298ae9e0c` ([attempt 2 report](../code-review-pr8837-9d4dd29/report.md)) |
| Review date | 2026-12-02 |

## Incremental review across the rebase

`9d4dd29372` is not an ancestor of the new head, so the requested literal diff `9d4dd29372..632bb59a78` mixes in the whole `develop` movement: 199 files, of which the PR owns only three. The review therefore separated two questions.

1. **Did the PR's own changes change?** No.
   - `git range-diff 7bfcaf7c8c..9d4dd29372 fc874e82ad..632bb59a78` pairs both commits.
   - The only differences are context lines next to the PR's hunks. For example, the base added `oos_Test_fail_reclaim_error` beside the PR's test statics.
   - The added and removed lines of `git diff 7bfcaf7c8c 9d4dd29372` and `git diff fc874e82ad 632bb59a78` are byte-identical: 218 lines each, and `diff` exits 0.
   - So the findings and safety facts of attempts 1 and 2 still apply to the PR's lines.
2. **Do the 57 base commits change anything the PR depends on?** No. A dedicated reviewer checked this (opus, [report](reviewers/rebase.md)), at evidence level 3. The base commits examined included CBRD-28012, -28377, -28062, -28268, -27761, -28379 and -28426.

| ID | Safety fact |
|---|---|
| S1 | The functions the PR touches are unchanged in the base range: `oos_find_best_page`, `oos_alloc_page_with_reclaim`, `oos_stats_sync_bestspace`, `oos_stats_find_page_in_bestspace`, `oos_get_header_stats_ptr` and the insert path. The base range's `oos_file.cpp` hunks are confined to test statics, `oos_delete_chain` fault injection, and the reclaim intent, resolve and defer code. |
| S2 | No new caller of `oos_find_best_page`. Both callers still turn `nullptr` into an error with `ASSERT_ERROR_AND_SET`, at [oos_file.cpp:2256](https://github.com/CUBRID/cubrid/blob/632bb59a78ebe8faad1fb128734c3df4a7d4c94a/src/storage/oos_file.cpp#L2256) and [:2628](https://github.com/CUBRID/cubrid/blob/632bb59a78ebe8faad1fb128734c3df4a7d4c94a/src/storage/oos_file.cpp#L2628). Nothing depends on the old fall-back to growth. |
| S3 | `file_get_sticky_first_page` is unchanged, so the M2 handling of an empty error area is still needed and still correct. |
| S4 | `pgbuf_fix` behaves the same for an unconditional WRITE latch. CBRD-28379 changes only the conditional `waiter_exists` handling. CBRD-28426 only moves abandoned void-zone BCBs into LRU on unfix, which if anything makes the PR's latch-timeout path safer. |
| S5 | The new debug assert from CBRD-28426, `pgbuf_holds_heap_or_btree_page`, fires only at subquery and SP evaluation sites, never on the OOS insert path. |
| S6 | No error code was renumbered. `ER_HEAP_OOS_CORRUPTED_RECORD` is still -1398 with no arguments, and `ER_PAGE_LATCH_TIMEDOUT` is still -836 with 2 arguments. |
| S7 | The new `LK_FORCE_ZERO_WAIT` uses (in the heap bestspace module and btree) are scoped and restored, and do not reach the OOS header fix. M1 is unchanged. |
| S8 | No caller on the insert path now swallows the error. The `heap_oos.cpp`, `locator_sr.c` and vacuum changes are on the threshold, reclaim and reevaluation paths. `heap_file.c` was screened by grep for OOS insert symbols, with no hunk on that path. |
| S9 | The PR's tests are still valid. `test_oos_growth_sweep.cpp` and its helpers are unchanged in the base range, `insert_page_filling_record` writes to OOS directly (not through the CBRD-28062 threshold), and the fixture and resource lock are unchanged. |

## Confirmed findings

None attributed to the PR.

## Minor findings (non-blocking)

- **M1 (carried over from attempts 1 and 2, optional).** The PR remarks could name the zero-wait case: with `lock_timeout = 0`, contention on the OOS stats header latch fails the INSERT with `ER_LK_PAGE_TIMEOUT`. The behavior matches the trade-off the PR already declares. Unchanged by the rebase (S7).

## Pre-existing issue in the base (not caused by this PR)

- **B1: `develop` does not compile two OOS vacuum unit tests when `UNIT_TEST_OOS=ON`.**
  - **What fails:** `unit_tests/oos/test_oos_vacuum_server.cpp:1243` and `unit_tests/oos/test_oos_real_vacuum_server.cpp:1048,1096,1431` call `heap_alloc_new_pages` with 5 arguments.
  - **Why:** CBRD-27761 (`f4c1a82107`) added a sixth parameter, `cubstorage::bestspace *` (`heap_file.h:878-879`).
  - **Where it occurs:** at both the merge base `fc874e82ad` and the current base `09a34bf50c`, which is also the current `origin/develop` tip. The PR does not touch either file.
  - **Already tracked:** open PR [#8895](https://github.com/CUBRID/cubrid/pull/8895), "[CBRD-28012] Pass the bestspace argument in the OOS vacuum unit tests".
  - **Effect on this review:** the standard `just configure-build-and-install` stops with exit 1. The workaround is described under Coverage and verification.

## Coverage and verification

See [coverage.md](coverage.md), the [rebase reviewer report](reviewers/rebase.md), and the test excerpts in [evidence/test-results.md](evidence/test-results.md).

Coordinator checks ran on head `632bb59a78`, preset `debug_gcc` (GCC Debug, `UNIT_TEST_OOS=ON`), in the detached review worktree `~/gh/cb/CBRD-28017-pr-8837-a2`, which this review session created.

| Check | Command | Result |
|---|---|---|
| Standard build and install | `direnv exec . just configure-build-and-install` | **Failed (exit 1)** because of the pre-existing B1. The only failing objects were `test_oos_vacuum_server.cpp.o` and `test_oos_real_vacuum_server.cpp.o`. |
| Build everything else | `ninja -C "$CUBRID_BUILD_DIR" -k 0` (keep going; full log kept) | The same 2 objects failed; every other target was built. Run in the disposable review worktree only, to gather evidence despite B1. |
| Install | `cubrid-build-coordinator install 60` | passed. A leftover `cub_master` from this session's attempt-2 tests was stopped first. |
| OOS ctest, serial | `ctest -R oos` | 73/80 passed, including `test_oos_growth_sweep`, which was rebuilt at this head. **All 7 failures** (`test_oos_vacuum_server` ×1, `test_oos_real_vacuum_*` ×6) run the two binaries B1 prevents from rebuilding. Those executables were stale leftovers built at 22:21 for attempt 2 on the old base, and they ran against the new base's libraries. Not attributable to the PR. |
| New tests, run directly | `bin/test_oos_growth_sweep --gtest_filter='OosGrowthSweepTest.Header*'` | passed, 5/5 (`HeaderFix*` ×3, `HeaderRefix*` ×2) |

The attempt-2 gdb probe established that the `HeaderRefix*` tests fail at the re-fix after the sync scan. The rebase leaves the PR's lines and the test file unchanged, so the probe was not repeated.

**Not run:**
- the 7 vacuum-server tests at this head, blocked by B1;
- a release build;
- a zero-wait contention probe (M1);
- full CI. `/run all` is handled by `cubrid-pr-flow`, and B1 may affect any CI job that builds the OOS unit tests until #8895 merges.

## Unverified risks and dropped candidates

- **Material unverified risks:** none.
- **Rebase reviewer, 0 candidates.** Rejected hypotheses H1-H7, each with evidence in the reviewer report:
  - a new caller relies on the old growth fall-back;
  - `pgbuf_fix` now reports errors differently;
  - error codes were renumbered;
  - a zero-wait setting leaks into the OOS path;
  - the CBRD-28062 threshold bypasses the test helper;
  - the new debug assert fires on the OOS path;
  - the CBRD-28012 and -28377 reclaim changes interact with the abort test.
- **Limit:** the `heap_file.c` base diff (6.5k lines, mostly CBRD-27761) was screened by grep, not read line by line. The new-base ctest run of the OOS insert tests (`test_oos`, `test_oos_server`, the SQL suites) gives execution coverage of that path.

## Budget accounting

- **Mode:** bounded. No absolute budget was given, and no hard cap was enforced.
- **Agents:** 1 rebase reviewer, model `opus`. Target about 25 tool calls or 20 minutes. Measured: about 97.1k subagent tokens, 22 tool uses, about 2.6 minutes. Target met. No retries.
- **Coordinator:** usage not measured. It covered the rebase analysis, the build (failed and keep-going), install, ctest, the direct test run and publication.
- **Account allowance:** not observed.
