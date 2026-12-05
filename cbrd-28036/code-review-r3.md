# Code review round 3 (minor-fix check): CUBRID/cubrid#8958 (CBRD-28036) at head `d4d22c8ead`

**Goal:** check the commit that [CUBRID/cubrid#8958](https://github.com/CUBRID/cubrid/pull/8958) added after round 2 ([code-review-r2.md](code-review-r2.md), head `7471135ac9`). The commit addresses round 2's non-blocking suggestions. This round confirms that it adds no P0, P1, or P2 regression. It does not reopen style suggestions that the commit leaves alone.

**Result:** no confirmed defect in the inspected scope. The commit fixes R2-1 and R2-3 and makes no other behavior change. R2-2 is unchanged and stays a non-blocking suggestion.

- **Verdict:** `no-confirmed-findings`. Confirmed findings by priority: P0 0, P1 0, P2 0, P3 0.
- **Follow-up review required:** no.
- **Linked TC PRs:** both are unchanged, with the same heads as in rounds 1 and 2 and 0 changed files. The rulebook checker passes and no TC is needed. Keep both TC PRs open until the `/cubrid-pr-merge` handoff.

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | [#8958](https://github.com/CUBRID/cubrid/pull/8958) by `vimkim`, base `develop` |
| Base (develop) | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` (unchanged since round 1) |
| Merge base | `64f49d205457b91858c125c99513f1e372ef15ef` |
| Head | `d4d22c8ead73ddc7f92379e7c1fa8bb39c8638fe` |
| Previous reviewed head | `7471135ac9a88167e7e0691befe3495dea90a78a` |
| Incremental comparison | `git diff 7471135ac9a88167e7e0691befe3495dea90a78a d4d22c8ead73ddc7f92379e7c1fa8bb39c8638fe` (sha256 `87c480a560ac3f8a3714e31010a704cefef2f57430981045e140cbd66621b950`) |
| Full comparison | `git diff 64f49d205457b91858c125c99513f1e372ef15ef d4d22c8ead73ddc7f92379e7c1fa8bb39c8638fe` (sha256 `0fc57dedefe7f14c3e949874b8882a450ff737c6dc62c2e08bd77db2fb3cb375`) |
| Changed paths (incremental) | `src/storage/oos_file.cpp` (+8/-6), `unit_tests/oos/test_oos_growth_sweep.cpp` (+3/-13) |
| Changed paths (full PR) | `src/storage/oos_file.cpp` (+85/-16), `unit_tests/oos/test_oos_growth_sweep.cpp` (+152/-9) |
| TC PRs | [cubrid-testcases#4736](https://github.com/CUBRID/cubrid-testcases/pull/4736) `tc/pr-8958` @ `62e0fb922f` (0 files); [cubrid-testcases-private-ex#5465](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5465) `tc/pr-8958` @ `60600fb0f8` (0 files) |
| Snapshot rechecked | 2026-12-05, before publication |

## Round 2 suggestions

| Round 2 | New commit | Status |
|---|---|---|
| R2-1: the `errno` value set in `oos_reclaim_wait_growth_locked ()` had to survive the caller's `pthread_mutex_unlock ()` | The wait now returns its error code through the out-parameter `int &os_error`. `oos_reclaim_claim_growth ()` sets `errno = os_error` immediately before `er_set_with_oserror ()`, after the unlock ([oos_file.cpp:1822, 1842, 1864, 1890, 1906-1908](https://github.com/CUBRID/cubrid/blob/d4d22c8ead73ddc7f92379e7c1fa8bb39c8638fe/src/storage/oos_file.cpp#L1861-L1911)) | Fixed. See V1. |
| R2-2: when `ASSERT_EQ` fails, the test hangs until ctest's 30-second TIMEOUT instead of showing the assertion message | Unchanged ([test_oos_growth_sweep.cpp:293, 297](https://github.com/CUBRID/cubrid/blob/d4d22c8ead73ddc7f92379e7c1fa8bb39c8638fe/unit_tests/oos/test_oos_growth_sweep.cpp#L293-L298)) | Still a non-blocking suggestion. It affects only how a test failure is reported. |
| R2-3: `ConcurrentGrowerWaitsForActiveSweep` gave the waiter 1 s to start, while the helper allowed 5 s | `wait_for_growth_waiter ()` became a template over the future's result type. The test now calls the helper instead of its own loop, so it uses the helper's 5-second deadline ([:168-182, 272](https://github.com/CUBRID/cubrid/blob/d4d22c8ead73ddc7f92379e7c1fa8bb39c8638fe/unit_tests/oos/test_oos_growth_sweep.cpp#L168-L182)) | Fixed. See V3. |

## Checks on the new commit

| # | Safety fact | Evidence | Level | Result |
|---|---|---|---|---|
| V1 | When `er_set_with_oserror ()` reads `errno`, it holds the code returned by the failed wait. `os_error` starts at 0. Only the failed-wait branch writes it, and it is read only when `err` is neither `NO_ERROR` nor `ER_INTERRUPTED`. Only a failed wait produces that value: the `bad_alloc` path leaves `err == NO_ERROR`. Nothing runs between the `errno` assignment and the read in `er_set_internal ()` (error_manager.c:1469, checked in round 2) | oos_file.cpp:1864, 1842, 1904-1908 | 3 | holds |
| V2 | Production behavior is otherwise the same as in round 2. Wake-up and timeout return `NO_ERROR`. A failed wait returns `ER_CSS_PTHREAD_COND_TIMEDWAIT`, which `oos_alloc_page_with_reclaim ()` still clears before growing without the gate. Interrupt handling, the claim loop, and the place where the mutex is released are unchanged | incremental diff | 3 | holds |
| V3 | `ConcurrentGrowerWaitsForActiveSweep` keeps what it checks: one waiter is seen, and the waiter has not returned yet. The only difference is the longer deadline for the waiter to start. The template accepts both `std::future<claim_result>` and the future returned by `oos_test_reclaim_sweep_step ()`, and the build compiled both | test_oos_growth_sweep.cpp:168-182, 266-275; build log | 3-4 | holds |

The round 1 safety facts S1 to S7 and the round 2 facts D1 to D4 rest on code that this commit leaves alone, apart from V1, which replaces D1. HA: no log record or replication item changed.

## Linked TC PRs

| Repository | PR | Branch head | Changed files | Rulebook checker |
|---|---|---|---|---|
| CUBRID/cubrid-testcases | #4736 | `62e0fb922f` (unchanged) | 0 | PASS, 0 errors, 0 warnings, 0 TC files |
| CUBRID/cubrid-testcases-private-ex | #5465 | `60600fb0f8` (unchanged) | 0 | PASS, 0 errors, 1 warning (`rulebook-missing`: that repository has no `sql/rules/writing-rules.md`), 0 TC files |

Rulebook judgment, unchanged from rounds 1 and 2:

- **No TC needed:** a SQL or shell TC cannot hold an OOS growth lock long enough to make a second grower wait. The SA-mode unit tests cover the bug path.
- **Nothing for a reviewer to judge:** without TC files, there are no labels, `Coverage:` lines, placement, or answer files to check.

Checker output, verbatim ([tc-rules-check.txt](code-review-r3-evidence/tc-rules-check.txt)):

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

These checks ran in the review worktree at head `d4d22c8ead`, preset `debug_gcc`, with the scratch install at `~/.cub/install/CBRD-28036-pr-8958/debug_gcc`.

| Check | Command | Result |
|---|---|---|
| Build and install | `cmake --build build_preset_debug_gcc -- -k 0` (incremental), then `cmake --install build_preset_debug_gcc` | `oos_file.cpp` (server and SA) and `test_oos_growth_sweep` rebuilt without errors. The only failures are the same as in earlier rounds, in `test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp`. Those files are unchanged by this PR, and #8895 fixes them. Install: exit 0. [build-failures-preexisting.txt](code-review-r3-evidence/build-failures-preexisting.txt) |
| Focused unit test | `ctest --test-dir build_preset_debug_gcc -R '^test_oos_growth_sweep$' --output-on-failure -V` | Exit 0. All 19 GoogleTest cases pass. [ctest-head.txt](code-review-r3-evidence/ctest-head.txt) |
| Stress test | 8 rounds of `GTEST_REPEAT=15 GTEST_FILTER='*Interrupt*:*ConcurrentGrower*:*IgnoresInterrupts*' taskset -c 3 ctest ... -R '^test_oos_growth_sweep$'`, with three `taskset -c 3` busy loops on the same CPU | All 8 rounds exit 0. 480 test runs, 0 failures. The interrupt response took 138 to 283 ms, under the 1000 ms limit. [ctest-stress.txt](code-review-r3-evidence/ctest-stress.txt) |
| Not run | The failed-wait branch, and live-server cancel or shutdown timing | A valid deadline cannot make the wait fail, so V1 rests on the source alone. Live-server timing was out of scope, as in earlier rounds. |

## Non-blocking suggestions (not confirmed defects)

- **R2-2 (carried):** if the `ASSERT_EQ` at test_oos_growth_sweep.cpp:293 or :297 fails, the test returns while the waiter is still blocked. The `std::async` future's destructor then waits, so ctest reports a TIMEOUT instead of the assertion message. A scope guard that releases the lock and raises the interrupt would fix this. Only failure reporting is affected.
- **Carried from round 1:** the CF-3 hardening, the CF-4 note about the clock, and the older nearby problems C1 and C2, which this PR did not cause. See [code-review.md](code-review.md).

## Coverage

| Hunk | Owner | Evidence | Result |
|---|---|---|---|
| `oos_reclaim_wait_growth_locked ()`: signature, comment, `os_error` out-parameter | Coordinator | source; build | ok (V1, V2) |
| `oos_reclaim_claim_growth ()`: `os_error` local, call site, `errno = os_error` before `er_set_with_oserror ()` | Coordinator | source; build; ctest | ok (V1, V2) |
| `wait_for_growth_waiter ()` template | Coordinator | build; ctest 19/19; 480 runs under CPU contention | ok (V3) |
| `ConcurrentGrowerWaitsForActiveSweep` uses the helper | Coordinator | same | ok (V3) |
| PR code this commit leaves unchanged | Rounds 1 and 2 | `git diff` shows no other hunk | ok (carried) |
| Linked TC PRs | Coordinator | checker output; 0 files | ok, no TC needed |

**Coverage limit:** no independent reviewer seat this round. The commit has 30 lines. It moves one `errno` assignment past the mutex unlock, replaces a copied test loop with the shared helper, and changes no locking, error code, caller, log record, or replication path. Rounds 1 and 2 had independent reviewers (opus and sonnet).

## Unverified risks and dropped candidates

No new candidates and no material unverified risk.

## Budget accounting

- **Mode:** bounded. No absolute budget was given, and no hard cap was enforced.
- **Agents:** 0 reviewer agents. The coordinator reviewed the code and ran the checks.
- **Coordinator usage:** not measured.

## Artifacts

- Earlier rounds: [round 1](code-review.md) (`9e26fa7f27`), [round 2](code-review-r2.md) (`7471135ac9`)
- Evidence: [code-review-r3-evidence/](code-review-r3-evidence/) (build, unit test, stress test, TC checker output)
