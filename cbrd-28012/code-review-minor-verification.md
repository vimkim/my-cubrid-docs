# Code review (minor verification): CUBRID PR #8841 (CBRD-28012)

**Change:** resolve the OOS file of a non-MVCC reclaim intent at commit.

**Goal.** Verify the Option-A cleanup round of the `cubrid-pr-flow` self-review gate for [CUBRID/cubrid#8841](https://github.com/CUBRID/cubrid/pull/8841). The check confirms that the cleanup commit introduces no new P0, P1, or P2 regression. It does not reopen style nitpicks. The previous report is [code-review-attempt2.md](code-review-attempt2.md).

**Result.**
- The only incremental commit, `ce4266f58f`, is a 4-line test-only change. It fixes attempt-2 suggestion IN-1.
- No engine source changed.
- The focused OOS tests pass, including the latch-cycle test, which passed three times when run alone.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no** |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| New non-blocking suggestions | none |

## Pinned snapshot

| Field | Value |
|---|---|
| base_sha = merge_base_sha | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| head_sha | `ce4266f58fec17fd161ffa0e7dd5c23e3e75dcb6` |
| Previous reviewed head | `847d89978c1b9f6dfde16f1d17c5f3a259ddfbe8`, an ancestor; one commit apart |
| Incremental diff | `git diff 847d89978c1b9f6dfde16f1d17c5f3a259ddfbe8 ce4266f58fec17fd161ffa0e7dd5c23e3e75dcb6`: 1 file, +4/−1, SHA-256 `94f1487f…f45b` |
| Full diff | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 ce4266f58fec17fd161ffa0e7dd5c23e3e75dcb6`: 6 files, +313/−62, SHA-256 `ececcee8…d77e` |
| Snapshot date | 2026-11-30 |

The incremental diff changes only `unit_tests/oos/test_oos_vacuum_server.cpp`.

## Incremental change

In [`EagerIntentDoesNotWaitForAHeaderHeldByAPageAllocator`](https://github.com/CUBRID/cubrid/blob/ce4266f58fec17fd161ffa0e7dd5c23e3e75dcb6/unit_tests/oos/test_oos_vacuum_server.cpp#L1220-L1223), the wait for the latch cycle now also stops when the header-holder thread reaches `stage == 2`. That state means the holder ended without taking the heap header. `cycle_built` is then evaluated again after the wait.

## Safety analysis (coordinator, level 2–4)

- **The early exit cannot hide a built cycle.** Once the holder reaches `stage == 1`, it holds the header and blocks on the data page that the test thread holds. It cannot reach `stage == 2` until the test thread unfixes that page, which happens later.
  - If the wait returns because the cycle is built, re-evaluating `cycle_is_built ()` still returns true. The holder stays blocked, so the page still has a waiter.
  - If the wait returns because the holder reached `stage == 2` without `stage == 1`, then `pgbuf_ordered_fix` of the header failed. The test then reports `ASSERT_TRUE (cycle_built)` at once instead of after 30 s.
- **The rest of the test is unchanged.** The pass and fail conditions and the cleanup order are the same.
- **The attempt-2 check still applies.** Under the test's `LK_ZERO_WAIT`, the base header lookup fails fast with `ER_LK_PAGE_TIMEOUT`, so the test still catches a regression.
- **No engine source changed:** `git diff 847d89978c ce4266f58f --stat -- src` is empty.

## Status of earlier suggestions

| ID | Status |
|---|---|
| IN-1 | Fixed in this commit |
| N-3 | Declined by the author in this cleanup round |
| N-4 remainder | Declined by the author in this cleanup round |
| N-1, N-5 optional parts | Declined by the author in this cleanup round |

The author gave these reasons:
- **N-3 and N-4 remainder:**
  - The `HFID_IS_NULL` case calls `assert_release`, so a debug build cannot test it.
  - A header-read failure is hard to inject.
  - The DML+DROP rerun needs a crash-test fixture.
- **N-1 and N-5 optional parts:** `no_logging` is hidden, and the cycle there predates this change.

These are accepted as the author's decisions, and the items are not re-raised. Each was a non-blocking suggestion with no confirmed defect behind it.

## Verification

| Check | Command | Exit | Result |
|---|---|---|---|
| Build | `just build` (preset `debug_gcc`, `UNIT_TEST_OOS=ON`) | 0 | No warnings |
| Focused ctest | `ctest --test-dir build_preset_debug_gcc -R 'test_oos_vacuum_server\|test_oos_eager_diagnostics'` | 0 | 4/4 passed |
| New test alone, 3 runs | `test_oos_vacuum_server --gtest_filter=OosVacuumHeapSeamServer.EagerIntentDoesNotWaitForAHeaderHeldByAPageAllocator` | 0, 0, 0 | `[ OK ]` on every run |

The full OOS set (74/74) was last run by the coordinator at `847d89978c`, which has the same engine source. The author's run at this head also reports 74/74.

**Limits:**
- The early-exit path (the holder fails to fix the header) was not executed. It needs fault injection. A source argument covers it.
- Only a debug build was used.

## Coverage and budget

- **Coverage:** the coordinator reviewed the single changed hunk alone. No specialist agent was launched for a 4-line test-only change with no engine, recovery, concurrency, or HA surface.
- **Unchanged parts:** the rest of the patch is unchanged since attempts 1 and 2, and those conclusions carry over.
- **Budget:** bounded mode with no hard cap. 0 reviewer agents, and coordinator usage was not measured.
