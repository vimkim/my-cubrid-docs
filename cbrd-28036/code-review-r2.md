# Code review round 2: CUBRID/cubrid#8958 (CBRD-28036) at head `7471135ac9`

**Goal:** review [CUBRID/cubrid#8958](https://github.com/CUBRID/cubrid/pull/8958) again at its new head, `7471135ac9`. Round 1 reviewed `9e26fa7f27` ([code-review.md](code-review.md)) and found no confirmed defect. This round checks the commit added since then. It also checks that the round-1 suggestions it addresses are fixed and that the PR has no regression.

**Result:** no confirmed defect in the inspected scope. The new commit fixes round-1 suggestions CF-1 (a test could miss a waiter) and CF-2 (a failed wait could report the wrong OS error). It also adds a 1-second limit on how long the interrupted waiter may take to respond. The commit changes no production behavior apart from the `errno` value on a failed-wait branch that valid input never reaches.

- **Verdict:** `no-confirmed-findings`. Confirmed findings by priority: P0 0, P1 0, P2 0, P3 0.
- **Follow-up review required:** no.
- **Linked TC PRs:** both still have no changed files and the same heads as in round 1. No TC change is needed. The rulebook checker passes. Keep the TC PRs open until the `/cubrid-pr-merge` handoff.

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | [#8958](https://github.com/CUBRID/cubrid/pull/8958) by `vimkim`, draft, base `develop` |
| Base (develop) | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` (unchanged since round 1) |
| Merge base | `64f49d205457b91858c125c99513f1e372ef15ef` |
| Head | `7471135ac9a88167e7e0691befe3495dea90a78a` |
| Previous reviewed head | `9e26fa7f27950b569a692274cec58ea34ac42a7f` |
| Incremental comparison | `git diff 9e26fa7f27950b569a692274cec58ea34ac42a7f 7471135ac9a88167e7e0691befe3495dea90a78a` (sha256 `d592dc009b8c504d31c40443bba299d0376bb1b1f743662b66aa9cc4b5dcb415`) |
| Full comparison | `git diff 64f49d205457b91858c125c99513f1e372ef15ef 7471135ac9a88167e7e0691befe3495dea90a78a` (sha256 `3d91dc8c6610c2bdcf00171e350c6693343774c5ea3b53b9faf02736b0307b37`) |
| Changed paths (incremental) | `src/storage/oos_file.cpp` (+9/-2), `unit_tests/oos/test_oos_growth_sweep.cpp` (+22/-11) |
| Changed paths (full PR) | `src/storage/oos_file.cpp` (+83/-16), `unit_tests/oos/test_oos_growth_sweep.cpp` (+155/-2) |
| TC PRs | [cubrid-testcases#4736](https://github.com/CUBRID/cubrid-testcases/pull/4736) `tc/pr-8958` @ `62e0fb922fb760e057dbe1212a30a171ccbbe37b` (0 files); [cubrid-testcases-private-ex#5465](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5465) `tc/pr-8958` @ `60600fb0f8de1b8dedf2c7c3d6123efa6f3f859b` (0 files) |
| Snapshot rechecked | 2026-12-05, before publication |

## Round-1 suggestions

Round 1 had no blocking findings, so this round has no blocking fix to verify. The table shows how the new commit handles each round-1 suggestion.

| Round 1 | New commit | Status |
|---|---|---|
| CF-1: tests read `oos_Test_reclaim_waiters` twice. The count drops to 0 each time the waiter wakes up to check for an interrupt, so the second read could miss a waiter | `wait_for_growth_waiter ()` now returns the count its spin loop saw, and the tests assert on that value. `ConcurrentGrowerWaitsForActiveSweep` keeps the loop's value too ([test_oos_growth_sweep.cpp:165-180, 271-282](https://github.com/CUBRID/cubrid/blob/7471135ac9a88167e7e0691befe3495dea90a78a/unit_tests/oos/test_oos_growth_sweep.cpp#L165-L180)) | Fixed. No test reads the count a second time. |
| CF-2: `er_set_with_oserror ()` printed a stale `errno` because `pthread_cond_timedwait ()` returns its error code | `oos_reclaim_wait_growth_locked ()` sets `errno = wait_error` before it returns `ER_CSS_PTHREAD_COND_TIMEDWAIT` ([oos_file.cpp:1838-1844](https://github.com/CUBRID/cubrid/blob/7471135ac9a88167e7e0691befe3495dea90a78a/src/storage/oos_file.cpp#L1838-L1844)) | Fixed. See D1. |
| CF-3: hardening for the case where `oos_reclaim_forget_file ()` erases an entry while a thread waits on it | Unchanged | Still optional. It cannot happen under DROP locking. |
| CF-4: the deadline uses `CLOCK_REALTIME` | Unchanged | Informational only. |
| C1, C2: problems in older code nearby | Unchanged | Not caused by this PR. |

## Checks on the new commit

| # | Safety fact | Evidence | Level | Result |
|---|---|---|---|---|
| D1 | `errno` still holds `wait_error` when `er_set_with_oserror ()` reads it. After the assignment, the code only leaves the loop (`err != NO_ERROR`), skips the `catch`, and calls `pthread_mutex_unlock ()`. glibc reports the result of that call in its return value and does not change `errno` on success. `er_set_internal ()` reads `errno` immediately after a thread-local context lookup | [oos_file.cpp:1842-1843, 1886-1908](https://github.com/CUBRID/cubrid/blob/7471135ac9a88167e7e0691befe3495dea90a78a/src/storage/oos_file.cpp#L1886-L1908); [error_manager.c:1465-1469](https://github.com/CUBRID/cubrid/blob/7471135ac9a88167e7e0691befe3495dea90a78a/src/base/error_manager.c#L1465-L1469) | 3 | holds |
| D2 | The production behavior is otherwise the same as in round 1. A wake-up or `ETIMEDOUT` still returns `NO_ERROR`. A failed wait still returns `ER_CSS_PTHREAD_COND_TIMEDWAIT`, and `oos_alloc_page_with_reclaim ()` still absorbs it. Interrupt handling and the claim loop are unchanged | incremental diff (one branch rewritten, one assignment added) | 3 | holds |
| D3 | The 1-second response limit does not make the test flaky. In 120 runs on one CPU shared with three busy loops, the slowest response was 286 ms. In the uncontended run it was 100 ms | [ctest-stress.txt](code-review-r2-evidence/ctest-stress.txt), [ctest-head.txt](code-review-r2-evidence/ctest-head.txt) | 4 | holds |
| D4 | The waiter count a spin loop returns is the count while this test's grower waits. Each test forces the lock held and starts exactly one grower, and earlier tests leave no waiter behind (their growers have returned) | test_oos_growth_sweep.cpp, see the reviewer report | 3 | holds |

Round 1 established safety facts S1 to S7 for the whole change: the lock admits one grower at a time, the interrupt check loses no wake-up, callers propagate the error, and recovery and vacuum cannot reach the check. The new commit changes none of the code those facts depend on, so they still hold.

HA: no log record or replication item changed.

## Linked TC PRs

| Repository | PR | Branch head | Changed files | Rulebook checker |
|---|---|---|---|---|
| CUBRID/cubrid-testcases | #4736 | `62e0fb922f` (same as round 1) | 0 | PASS, 0 errors, 0 warnings, 0 TC files |
| CUBRID/cubrid-testcases-private-ex | #5465 | `60600fb0f8` (same as round 1) | 0 | PASS, 0 errors, 1 warning (`rulebook-missing`: that repository has no `sql/rules/writing-rules.md`), 0 TC files |

The applicable rulebooks are `sql/AGENTS.md` and `sql/rules/*.md` in cubrid-testcases, at `origin/develop`.

Reviewer judgment:

- **No TC needed:** a SQL or shell TC cannot hold an OOS growth lock long enough to make a second grower wait. The SA-mode unit tests cover the bug path directly. This is unchanged from round 1.
- **Nothing to check:** without TC files, there are no labels, `Coverage:` lines, placement, or answer files to review.
- **TC PRs:** keep both Draft TC PRs open until the `/cubrid-pr-merge` handoff.

Checker output, verbatim ([tc-rules-check.txt](code-review-r2-evidence/tc-rules-check.txt)):

```text
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/develop --pr 8958 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8958 (62e0fb922f) vs origin/develop (merge-base 8cb80a6046)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases-private-ex/develop --pr 8958 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8958 (60600fb0f8) vs origin/develop (merge-base c639862082)
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

## Checks run

All checks ran in the review worktree at head `7471135ac9`, preset `debug_gcc`, with a scratch install at `~/.cub/install/CBRD-28036-pr-8958/debug_gcc`.

| Check | Command | Result |
|---|---|---|
| Build the rest and install | `cmake --build build_preset_debug_gcc -- -k 0` (incremental), then `cmake --install build_preset_debug_gcc` | `oos_file.cpp` (server and SA) and `test_oos_growth_sweep` rebuilt. The build fails only in the files that already failed in round 1, `test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp:1048,1096,1431`. The PR does not change them, and #8895 fixes them. Install: exit 0. [build-failures-preexisting.txt](code-review-r2-evidence/build-failures-preexisting.txt) |
| Focused unit test | `ctest --test-dir build_preset_debug_gcc -R '^test_oos_growth_sweep$' --output-on-failure -V` | Exit 0. All 19 GoogleTest cases pass, including `InterruptStopsAGrowerWaitingForTheGrowthLock` (100 ms) and `GrowerThatIgnoresInterruptsWaitsForTheRelease` (500 ms). |
| Stress test | 8 rounds of `GTEST_REPEAT=15 GTEST_FILTER='*Interrupt*:*ConcurrentGrower*:*IgnoresInterrupts*' taskset -c 3 ctest ... -R '^test_oos_growth_sweep$'`, with three `taskset -c 3` busy loops on the same CPU | All 8 rounds exit 0. 480 test runs, 0 failures. The interrupt response ranged from 139 to 286 ms against the 1000 ms limit. |
| Not run | A build without the fix, and live-server cancel or shutdown timing | Same scope as round 1. The new commit does not change what those checks would measure. |

## Non-blocking suggestions (not confirmed defects)

These items have not been reproduced. Each one either cannot happen with valid input or affects only how a test failure is reported. None of them blocks the merge. They come from the delta reviewer, and the coordinator checked each against the source.

1. **R2-1 (robustness of the CF-2 fix).** `oos_reclaim_wait_growth_locked ()` sets `errno`, and the caller relies on that value surviving its own `pthread_mutex_unlock ()` until `er_set_with_oserror ()` runs ([oos_file.cpp:1843, 1897, 1906](https://github.com/CUBRID/cubrid/blob/7471135ac9a88167e7e0691befe3495dea90a78a/src/storage/oos_file.cpp#L1897-L1906)). glibc does not change `errno` there (D1), but POSIX does not promise this. A sturdier form returns the wait's error code to the caller and sets `errno` immediately before `er_set_with_oserror ()`. Only the error log is affected: valid input never reaches this branch, and `oos_alloc_page_with_reclaim ()` clears the error and grows without the gate.
2. **R2-2 (test failure becomes a timeout; also true at round 1's head).** If the `ASSERT_EQ` at [test_oos_growth_sweep.cpp:303](https://github.com/CUBRID/cubrid/blob/7471135ac9a88167e7e0691befe3495dea90a78a/unit_tests/oos/test_oos_growth_sweep.cpp#L303) or the one at :307 fails, the test returns while the waiter is still blocked. The `std::async` future's destructor then waits for that thread, so ctest reports a 30-second TIMEOUT instead of the assertion message. A scope guard that releases the lock and raises the interrupt would turn the hang into a clean failure.
3. **R2-3 (also true at round 1's head).** `ConcurrentGrowerWaitsForActiveSweep` waits up to 1 s for the waiter thread to start ([:272](https://github.com/CUBRID/cubrid/blob/7471135ac9a88167e7e0691befe3495dea90a78a/unit_tests/oos/test_oos_growth_sweep.cpp#L272)), while the shared helper waits up to 5 s. Using the helper's deadline would be more tolerant of slow machines.

Round-1 suggestions CF-3 and CF-4 still apply as written in [code-review.md](code-review.md). So do the older nearby problems C1 and C2, which this PR did not cause.

## Coverage

See [code-review-r2-coverage.md](code-review-r2-coverage.md). Every hunk in the new commit has an owner and a result.

## Unverified risks and dropped candidates

| Reviewer | Candidates | Disposition |
|---|---|---|
| Delta Systems + Concurrency (sonnet) | P3 candidates: errno survival across unlock; ASSERT hang on failure; 1 s start deadline; 1000 ms response limit under heavy load | The first three are non-blocking suggestions R2-1 to R2-3. The 1000 ms limit was dropped: the reviewer rated a flake unlikely, and 120 contended runs peaked at 286 ms (D3). |
| Coordinator | Message 812 argument count; `errno` overwritten before `er_set_internal ()` reads it | Disproved from source. The message takes 0 arguments (`cubrid.msg:885`, en_US and ko_KR), and nothing between the assignment and the read writes `errno` (D1). |

No material unverified risk remains.

## Budget accounting

- **Mode:** bounded. No absolute budget was given, and no hard cap was enforced.
- **Agents:** 1 reviewer agent, with no retries. The commit changes 31 lines and changes production behavior only on the failed-wait branch. Round 1 had already covered the whole PR with two independent reviewers.
  - Delta Systems + Concurrency (sonnet): about 119k subagent tokens, 25 tool uses, 3.6 min, against a target of about 15 min.
- **Coordinator usage:** not measured.

## Artifacts

- [Round 1 report](code-review.md) (head `9e26fa7f27`)
- [Coverage table](code-review-r2-coverage.md)
- Reviewer report: [delta-systems-concurrency](code-review-r2-reviewers/delta-systems-concurrency.md)
- Evidence: [code-review-r2-evidence/](code-review-r2-evidence/) (build, unit test, stress test, TC checker output)
