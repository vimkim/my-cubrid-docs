# Code review: CUBRID PR #8837 (CBRD-28017), attempt 2, head `9d4dd29372`

**Goal:** re-review [CUBRID/cubrid#8837](https://github.com/CUBRID/cubrid/pull/8837), "[CBRD-28017] Fix OOS best-page search ignoring header access errors", at the new head. This is the self-review gate of `cubrid-pr-flow`, attempt 2.

**Most consequential result:** no confirmed defect. The new commit `9d4dd29372` addresses two of the three non-blocking notes from [attempt 1](../code-review-pr8837-9316071/report.md), M2 and M3, and introduces no regression:
- **M2:** a lost OOS header now reports `ER_HEAP_OOS_CORRUPTED_RECORD` instead of leaving the error area empty.
- **M3:** new tests now fail the header re-fix after the bestspace sync. A gdb probe shows the re-fix is the call that fails.

All 73 OOS ctest tests pass.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`
- **Follow-up review required:** no. The delta is fully covered and backed by execution evidence. The production change is a single `er_set` on an error path. The safety facts from attempt 1 are unaffected.
- **Attempt 1 had no blocking findings.** The only remaining note, M1, is a non-blocking documentation suggestion (below).

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid, PR #8837 (draft; author vimkim; base `develop`, head branch `CBRD-28017`) |
| Base SHA | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Merge-base SHA | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Head SHA | `9d4dd29372b6a82b43d0546e68a2d2a298ae9e0c` |
| Previously reviewed head | `9316071c5f5542cdf93fa517376aa26d1d28f99e` (an ancestor of the new head; one new commit) |
| Incremental comparison | `git diff 9316071c5f5542cdf93fa517376aa26d1d28f99e 9d4dd29372b6a82b43d0546e68a2d2a298ae9e0c` (SHA-256 `7fe9258e9ba765a12d99b313141d1b776f67a401736ddc796e72fe79f94a68fd`) |
| Full comparison | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 9d4dd29372b6a82b43d0546e68a2d2a298ae9e0c` (SHA-256 `791c7a965db908e936d11d5ad0a50d4f50e21f3cf5e75617001a3fcef76ec7ed`) |
| Changed paths (delta) | `src/storage/oos_file.cpp` (+25/−5), `src/storage/oos_file.hpp` (+4/−3), `unit_tests/oos/test_oos_growth_sweep.cpp` (+31/−4) |
| Review date | 2026-12-02 |

## What the delta changes

1. **Production change, M2.** In `oos_find_best_page` ([oos_file.cpp:3250-3260](https://github.com/CUBRID/cubrid/blob/9d4dd29372b6a82b43d0546e68a2d2a298ae9e0c/src/storage/oos_file.cpp#L3250)), `ASSERT_ERROR ()` after a failed `file_get_sticky_first_page` is replaced. If the error area is empty, the code now sets `ER_HEAP_OOS_CORRUPTED_RECORD`. A NULL sticky first page fails through `assert_release`, which in a release build sets only a notification and so clears the error area.
2. **Test hook.** `oos_test_fail_next_find_best_page_header_fix (int error, int fixes_to_skip = 0)` can let the first N header fixes succeed. `NO_ERROR` disarms it. Everything stays under `CUBRID_UNIT_TEST_ENABLED`.
3. **Tests, M3.**
   - `simulate_hint_loss (vfid, true)` sets the header estimates to `num_pages = 1` and `num_other_high_best = 1`. That forces the sync branch.
   - New tests `HeaderRefixInterruptFailsInsertWithoutGrowth` and `HeaderRefixLatchTimeoutFailsInsertWithoutGrowth` fail the re-fix.
   - The helper disarms the hook before any assertion.

## Status of the attempt 1 notes

| ID | Attempt 1 note | Status at `9d4dd29372` | Evidence |
|---|---|---|---|
| M1 | A `lock_timeout = 0` session can fail an OOS INSERT with `ER_LK_PAGE_TIMEOUT` when another thread holds the stats-header latch. This is an intended trade-off. | Unchanged; still non-blocking. The PR remarks already accept INSERT failure on a latch timeout. The zero-wait case is still not named explicitly (optional). | Not re-litigated |
| M2 | A NULL sticky page in a release build gave an error code with an empty error area. | **Fixed.** | Delta reviewer S1-S7. The only other empty-error source is `pgbuf_fix` under `LK_FORCE_ZERO_WAIT`, which no caller sets around the OOS insert path (S3, S4). Message 1398 takes no arguments in en_US and ko_KR (S5). The removed `ASSERT_ERROR` lost no debug check, because both callee paths already assert in debug (S6). |
| M3 | The re-fix failure path was not tested. | **Fixed.** | Delta reviewer S11-S16, plus the coordinator's gdb probe below (level 4) |

## Confirmed findings

None.

## Minor findings (non-blocking)

- **M1 (carried over, optional).** The PR remarks could name the zero-wait case, where `lock_timeout = 0` turns header latch contention into `ER_LK_PAGE_TIMEOUT`. There is no change in substance from attempt 1.

The delta reviewer's optional note N1 asked whether `HeaderRefix*` might pass by failing the first fix instead of the re-fix. The coordinator's gdb probe disproved it by execution (see below), so it is not carried forward.

## Safety facts and effects outside the diff

- **Production effect.** The only production change is the M2 `er_set` (delta reviewer S8). It runs only when `file_get_sticky_first_page` fails and the error area is empty. In practice that means a lost header in a release build.
  - Interrupts and latch timeouts already set their own error, and the `er_errid () == NO_ERROR` guard leaves them unchanged.
  - Callers still convert `nullptr` to a non-zero error with `ASSERT_ERROR_AND_SET` (S7).
  - Evidence level 3.
- **Hook isolation.** The new static, setter, declaration and hook logic all sit inside `CUBRID_UNIT_TEST_ENABLED` guards. The default argument appears only in the declaration. The only callers are the tests (S8, S9). Evidence level 4: grep, plus a successful build.
- **Test determinism.** The forced estimates are written unlogged, so they survive the abort. The retry then runs two sync rounds and grows to 3 pages deterministically (S14, S15). Each test removes its own file, so nothing leaks to later tests (S16). Level 3, plus level 4 from the passing runs.
- **Attempt 1 safety facts F1-F7 and the HA analysis** cover code this delta does not touch. They still hold.

## Coverage and verification

See [coverage.md](coverage.md), the [delta reviewer report](reviewers/delta.md), and the test excerpts in [evidence/test-results.md](evidence/test-results.md).

Coordinator checks ran on head `9d4dd29372`, preset `debug_gcc` (GCC Debug, `UNIT_TEST_OOS=ON`), in a detached review worktree `~/gh/cb/CBRD-28017-pr-8837-a2`. The attempt 1 ticket worktree was left at `9316071c5f`.

| Check | Command | Result |
|---|---|---|
| Prepare, configure, build, install, runtime init, reconfigure | `prepare-build`; `just configure-build-and-install`; `cub-workenv init`; `just configure-build` | passed (exit 0) |
| Full OOS ctest, serial | `ctest -R oos` | **passed, 73/73** (host load average about 92 at the start of the run) |
| Re-fix probe (gdb breakpoints on `oos_find_best_page_fix_header` and `oos_stats_sync_bestspace`) | `gdb -batch -x refix-probe.gdb --args bin/test_oos_growth_sweep --gtest_filter=OosGrowthSweepTest.<test>` | **passed.** See the trace below. |
| All new tests, run directly | `bin/test_oos_growth_sweep --gtest_filter='OosGrowthSweepTest.Header*'` | passed, 5/5 |

**Re-fix probe trace.**
- **`HeaderRefixInterruptFailsInsertWithoutGrowth`:** `fix, | fix, sync, fix, | fix, sync, fix, sync, fix`.
  - The first `fix` is the setup INSERT.
  - The failing INSERT does one fix (skipped by the hook), then the sync scan, then the re-fix. The injected error hits the re-fix, and the INSERT stops there: no further sync, no growth.
  - The retry INSERT then runs two sync rounds and grows.
- **`HeaderFixInterruptFailsInsertWithoutGrowth`:** `fix, fix, fix`, with no sync. The first fix fails.
- Together these show that the two test families reach different failure sites.

**Not run:**
- a release build;
- a zero-wait contention probe (M1, carried over);
- `cubrid-static-check`;
- full CI. `/run all` is handled by `cubrid-pr-flow`.

## Unverified risks and dropped candidates

- **Material unverified risks:** none.
- **Delta reviewer, 0 candidates proposed.** Rejected hypotheses, each with evidence in the reviewer report:
  - a misleading "corrupted record" error under zero-wait;
  - "corrupted record" hiding an interrupt;
  - a default-argument mismatch;
  - the hook leaking into later tests;
  - the unlogged header change breaking the retry;
  - the re-fix never being reached;
  - hidden production changes;
  - an over-long line.
- **N1:** disproven by the coordinator's gdb probe.
- **Missing independent challenge:** the delta had one reviewer seat. The shared question from attempt 1 (no partial commit, no `NO_ERROR` after `nullptr`) was answered by two seats then. This delta does not touch that code, apart from the `er_set` on the lost-header path.

## Budget accounting

- **Mode:** bounded. No absolute budget was given, and no hard cap was enforced.
- **Agents:** 1 delta reviewer, model `opus`. Target about 25 tool calls or 20 minutes. Measured: about 88.0k subagent tokens, 22 tool uses, about 3 minutes. Target met. No retries.
- **Coordinator:** usage not measured. It covered a fresh build in the detached worktree, the ctest run, the gdb probe, and publication.
- **Account allowance:** not observed.
