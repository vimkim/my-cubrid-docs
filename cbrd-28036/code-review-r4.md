# Code review round 4: CUBRID/cubrid#8958 (CBRD-28036) at head `07b141210b` (rebase onto develop `7c02f03bcb`)

**Goal:** review [CUBRID/cubrid#8958](https://github.com/CUBRID/cubrid/pull/8958) at its new head, `07b141210b`. The previous round reviewed `d4d22c8ead` ([code-review-r3.md](code-review-r3.md)). Check that no blocking defect remains and that the new head adds no regression.

**Result:** no confirmed defect in the inspected scope. The new head only rebases the same three commits onto newer develop. The PR's patch is byte-identical to round 3, and none of the upstream commits it picked up touch the OOS growth path. At the rebased head, the build, unit tests, stress test, and wider OOS ctest set give the same results as before.

- **Verdict:** `no-confirmed-findings`. Confirmed findings by priority: P0 0, P1 0, P2 0, P3 0.
- **Follow-up review required:** no. No earlier round had a blocking defect, and the rebase adds none.
- **Linked TC PRs:** both branches only gained a bot merge from develop. Their content diff against develop is empty (0 changed files), so no TC change is needed. The rulebook checker passes. Keep both TC PRs open until the `/cubrid-pr-merge` handoff.

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | [#8958](https://github.com/CUBRID/cubrid/pull/8958) by `vimkim`, base `develop` |
| Base (develop) | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` (was `a76b0c0f68` in rounds 1 to 3) |
| Merge base | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` |
| Head | `07b141210bf374bbe5df98f7f17701f0728b22d7` |
| Previous reviewed head | `d4d22c8ead73ddc7f92379e7c1fa8bb39c8638fe` (merge base `64f49d205457b91858c125c99513f1e372ef15ef`) |
| Full comparison | `git diff 7c02f03bcbb62165edde8970b5f4dce16ea41f6a 07b141210bf374bbe5df98f7f17701f0728b22d7` (sha256 `0fc57dedefe7f14c3e949874b8882a450ff737c6dc62c2e08bd77db2fb3cb375`, the same as round 3) |
| Changed paths | `src/storage/oos_file.cpp`, `unit_tests/oos/test_oos_growth_sweep.cpp` (same content as round 3) |
| TC PRs | [cubrid-testcases#4736](https://github.com/CUBRID/cubrid-testcases/pull/4736) `tc/pr-8958` @ `44023b4d28` (0 files); [cubrid-testcases-private-ex#5465](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5465) `tc/pr-8958` @ `9cc35df060` (0 files) |
| Snapshot rechecked | 2026-12-05, before publication |

## The incremental diff is a rebase

The literal diff `d4d22c8ead..07b141210b` is large (about 149 KB), because it contains the upstream develop commits that the rebase picked up. The PR's own change is unchanged:

- **Commits unchanged:** `git range-diff 64f49d2054..d4d22c8ead 7c02f03bcb..07b141210b` maps all three commits with `=`, which means their content is unchanged: `9e26fa7f27` → `085266542e`, `7471135ac9` → `8f4d9f6d4f`, `d4d22c8ead` → `07b141210b`.
- **Patch identical:** `git diff <merge base> <head>` has the same sha256 in round 3 and round 4 (`0fc57ded…b375`).
- **Upstream commits picked up** (`64f49d2054..7c02f03bcb`):
  - [CBRD-28289] disk compatibility revert (#8933)
  - [CBRD-28520] class statistics columns (#8853)
  - [CBRD-28482] CAS statement cache (#8811)
  - [CBRD-28177] ROWNUM-alias range filter (#8934)
- **What those commits change near the PR:**
  - In storage and transaction code, they change only the catalog and statistics files, `boot_sr.c`, and an added `lock_class_has_conflicting_holder ()` in `lock_manager.c`.
  - The upstream diff has no reference to `oos_`, `bestspace`, `logtb_is_interrupted`, `check_interrupt`, or `heap_alloc_new_pages`, and it changes no file under `unit_tests/oos`.

Evidence: [rebase-identity.txt](code-review-r4-evidence/rebase-identity.txt).

**Interaction with the new base:**
- **Earlier conclusions still hold:** the PR's safety facts depend on the growth-lock code, the interrupt functions, the callers of `oos_alloc_page_with_reclaim ()`, and the vacuum and recovery paths. The rebase changes none of them, so S1 to S7 (round 1), D2 to D4 (round 2), and V1 to V3 (round 3) still hold.
- **CF-3 (DROP-lock argument):** the new `lock_manager.c` function only adds a query and does not change lock compatibility, so the argument behind round 1's CF-3 is unchanged.

## Earlier findings

| Item | Status |
|---|---|
| Blocking defects (rounds 1 to 3) | None existed |
| CF-1, CF-2, R2-1, R2-3 | Fixed in the PR (rounds 2 and 3); the rebase preserved the fixes |
| R2-2 (test failure becomes a ctest TIMEOUT instead of the assert message) | Unchanged, non-blocking |
| CF-3, CF-4, older nearby problems C1 and C2 | Unchanged, non-blocking (see [code-review.md](code-review.md)) |

## Linked TC PRs

| Repository | PR | Branch head | Changed files | Rulebook checker |
|---|---|---|---|---|
| CUBRID/cubrid-testcases | #4736 | `44023b4d28`, a bot merge of develop (was `62e0fb922f`) | 0; `git diff origin/develop...origin/tc/pr-8958` is empty | PASS, 0 errors, 0 warnings, 0 TC files |
| CUBRID/cubrid-testcases-private-ex | #5465 | `9cc35df060`, a bot merge of develop (was `60600fb0f8`) | 0; the same diff is empty | PASS, 0 errors, 1 warning (`rulebook-missing`: that repository has no `sql/rules/writing-rules.md`), 0 TC files |

The rulebooks are `sql/AGENTS.md` and `sql/rules/*.md` in cubrid-testcases, at `origin/develop`.

Reviewer judgment:

- **No TC needed:** a SQL or shell TC cannot hold an OOS growth lock long enough to make a second grower wait. The SA-mode unit tests cover the bug path.
- **No labels or answer files to check:** with no TC files, there are no labels, `Coverage:` lines, placement, or answer files to review.
- **The bot merges are not TC changes:** they only sync each branch with the testcase baseline.

Checker output, verbatim ([tc-rules-check.txt](code-review-r4-evidence/tc-rules-check.txt)):

```text
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/develop --pr 8958 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8958 (44023b4d28) vs origin/develop (merge-base c0e3b6aa90)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases-private-ex/develop --pr 8958 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8958 (9cc35df060) vs origin/develop (merge-base 57e5665dbe)
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

## Checks run

All checks ran in the review worktree at head `07b141210b`, using preset `debug_gcc` and the scratch install at `~/.cub/install/CBRD-28036-pr-8958/debug_gcc`.

| Check | Command | Result |
|---|---|---|
| Build and install | `cmake --build build_preset_debug_gcc -- -k 0` (1243 steps, rebuilding the upstream changes), then `cmake --install build_preset_debug_gcc` | `test_oos_growth_sweep` links. The build still fails only in `test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp:1048,1096,1431`. The PR does not change these files, and #8895, which fixes them, is not yet in develop. Install: exit 0. [build-failures-preexisting.txt](code-review-r4-evidence/build-failures-preexisting.txt) |
| Focused unit test | `ctest --test-dir build_preset_debug_gcc -R '^test_oos_growth_sweep$' --output-on-failure -V` | Exit 0. All 19 GoogleTest cases pass. |
| Wider OOS set (new base) | `ctest --test-dir build_preset_debug_gcc -R '^test_oos' -E vacuum_server --output-on-failure` | 72 of 78 pass. The other 6 are "Not Run" because their binary, `test_oos_real_vacuum_server`, does not compile (see the build row). The PR body reports the same result. [ctest-head.txt](code-review-r4-evidence/ctest-head.txt) |
| Stress test | 8 rounds of `GTEST_REPEAT=15 GTEST_FILTER='*Interrupt*:*ConcurrentGrower*:*IgnoresInterrupts*' taskset -c 3 ctest ... -R '^test_oos_growth_sweep$'`, with three `taskset -c 3` busy loops on the same CPU | All 8 rounds exit 0. 480 test runs, 0 failures. The interrupt response took 139 to 307 ms, against the 1000 ms limit. [ctest-stress.txt](code-review-r4-evidence/ctest-stress.txt) |
| Not run | The failed-wait branch, and cancel or shutdown timing on a live server | Same limits as in earlier rounds. |

## Non-blocking suggestions (not confirmed defects)

- **R2-2 (carried):** if the `ASSERT_EQ` at test_oos_growth_sweep.cpp:293 or :297 fails, the test returns while the waiter is still blocked. The `std::async` future destructor then waits, so the failure shows up as a ctest TIMEOUT instead of the assertion message. A scope guard that releases the lock and raises the interrupt would fix this.
- **Carried from round 1:** CF-3, CF-4, and the older nearby problems C1 and C2, which this PR did not cause.

## Coverage

| Scope | Owner | Evidence | Result |
|---|---|---|---|
| PR patch identity across the rebase | Coordinator | range-diff `=` ×3; identical patch sha256 | ok |
| Upstream changes that could interact with the PR (storage, transaction, thread, OOS tests, CMake) | Coordinator | upstream diff stat and symbol search (0 hits) | ok, no interaction |
| Behavior at the rebased head | Coordinator | build; ctest 19/19; OOS set 72/78 (6 pre-existing Not Run); 480 runs under CPU contention | ok |
| PR code (unchanged by the rebase) | Rounds 1 to 3 reviewers | earlier reports | ok (carried) |
| Linked TC PRs | Coordinator | checker output; empty content diff | ok, no TC needed |

**Coverage limit:** this round had no independent reviewer. The PR's patch is byte-identical to the one reviewed in rounds 1 to 3, which had independent reviewers (opus and sonnet in round 1, sonnet in round 2). Rebase interaction was checked mechanically and by running the tests again.

## Unverified risks and dropped candidates

No new candidates and no material unverified risk.

## Budget accounting

- **Mode:** bounded, with no absolute budget given and no hard cap enforced.
- **Agents:** 0 reviewer agents. The coordinator did the rebase-identity check, the upstream-interaction check, and all test runs.
- **Coordinator usage:** not measured.

## Artifacts

- Earlier rounds: [round 1](code-review.md) (`9e26fa7f27`), [round 2](code-review-r2.md) (`7471135ac9`), [round 3](code-review-r3.md) (`d4d22c8ead`)
- Evidence: [code-review-r4-evidence/](code-review-r4-evidence/) (rebase identity, build, unit tests, stress test, TC checker output)
