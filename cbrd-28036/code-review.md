# Code review: CUBRID/cubrid#8958 (CBRD-28036): the OOS growth-lock waiter checks for interrupts

**Goal:** review [CUBRID/cubrid#8958](https://github.com/CUBRID/cubrid/pull/8958) at the pinned head. The PR makes a thread that waits for another grower's OOS growth lock stop on query cancel, query timeout, and server shutdown.

**Result:** no confirmed defect in the inspected scope. The interrupted waiter returns `ER_INTERRUPTED` without the lock. It leaves the holder's growth state unchanged, and every production caller chain propagates the error. The three new unit tests and the 16 existing tests pass at the pinned head. The new wait tests also passed 480 repeated runs on one CPU shared with three busy loops.

- **Verdict:** `no-confirmed-findings`. Confirmed findings by priority: P0 0, P1 0, P2 0, P3 0.
- **Follow-up review required:** no. No material unverified risk remains. The non-blocking suggestions below are optional.
- **Linked TC PRs:** both are unchanged (0 files). No TC change is needed. The rulebook checker passes. Keep the TC PRs open until the `/cubrid-pr-merge` handoff.

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | [#8958](https://github.com/CUBRID/cubrid/pull/8958) by `vimkim`, draft, base `develop` |
| Base (develop) | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` |
| Merge base | `64f49d205457b91858c125c99513f1e372ef15ef` |
| Head | `9e26fa7f27950b569a692274cec58ea34ac42a7f` |
| Comparison | `git diff 64f49d205457b91858c125c99513f1e372ef15ef 9e26fa7f27950b569a692274cec58ea34ac42a7f` |
| Patch sha256 | `7a7a7b0c58dbf37d355242e673de2c951857865afad8e5b56f8983dcab48bbc9` |
| Changed paths | `src/storage/oos_file.cpp` (+76/-16), `unit_tests/oos/test_oos_growth_sweep.cpp` (+142/-0) |
| TC PRs | [cubrid-testcases#4736](https://github.com/CUBRID/cubrid-testcases/pull/4736) `tc/pr-8958` @ `62e0fb922fb760e057dbe1212a30a171ccbbe37b` (0 files); [cubrid-testcases-private-ex#5465](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5465) `tc/pr-8958` @ `60600fb0f8de1b8dedf2c7c3d6123efa6f3f859b` (0 files) |
| Snapshot rechecked | 2026-12-04, before publication: base and head unchanged |

## What changed

The change is in [`oos_reclaim_claim_growth ()`](https://github.com/CUBRID/cubrid/blob/9e26fa7f27950b569a692274cec58ea34ac42a7f/src/storage/oos_file.cpp#L1855-L1902).

**Before:** the function waited with an untimed `pthread_cond_wait ()` until the holder of the file's growth lock released it.

**After:** the waiter does the following:

- It checks the transaction's interrupt once before each wait, through `logtb_is_interrupted (thread_p, true, ...)` with `bestspace_mutex` released (`oos_reclaim_is_interrupted_unlocked ()`).
- It waits in `pthread_cond_timedwait ()` for at most 100 ms (`oos_reclaim_wait_growth_locked ()`).
- On an interrupt it leaves the loop with `ER_INTERRUPTED` and `claimed == false`. It sets the error after it unlocks the mutex.
- A thread whose `logtb_get_check_interrupt ()` is false skips the check and keeps waiting, as before.
- A failed timed wait reports `ER_CSS_PTHREAD_COND_TIMEDWAIT`. Message 812 takes no arguments. As before, `oos_alloc_page_with_reclaim ()` absorbs this error and grows without the gate.

## Safety facts and effects outside the diff

| # | Safety fact | Evidence | Level | Result |
|---|---|---|---|---|
| S1 | The growth lock stays single-flight: `sweep_in_progress` is set only on the claim branch, which requires `err == NO_ERROR`, and every non-`NO_ERROR` exit leaves `claimed == false` | [oos_file.cpp:1865-1884](https://github.com/CUBRID/cubrid/blob/9e26fa7f27950b569a692274cec58ea34ac42a7f/src/storage/oos_file.cpp#L1865-L1884). Test `InterruptStopsAGrowerWaitingForTheGrowthLock` shows the lock stays held after the interrupted waiter leaves: the next grower waits until the release | 4 | holds |
| S2 | No map reference survives the unlocked interrupt check or the timed wait: `state` is looked up again in each iteration | oos_file.cpp:1867, 1878-1880 | 3 | holds |
| S3 | No wakeup is lost: a release that broadcasts during the unlocked check is seen by the `continue`, which reads the predicate again | oos_file.cpp:1371-1380, 1878-1880 | 3 | holds |
| S4 | A consumed interrupt is always reported and propagated: `er_set (ER_INTERRUPTED)` runs after the unlock. `oos_alloc_page_with_reclaim ()` returns `nullptr` without `er_clear ()`. `oos_find_best_page ()`, `oos_insert_within_page ()`, and `oos_insert_single_page_batch ()` return the error | oos_file.cpp:1893-1896, 2179-2181, 2314-2319, 2686-2691. Test asserts `errid == ER_INTERRUPTED` and that the flag was cleared | 4 | holds |
| S5 | Threads that must not fail cannot reach the check: vacuum workers have `check_interrupt == false` (vacuum.c:783, 938). Undo, restart recovery, and postpone run with a non-active tdes, for which `logtb_is_interrupted_tdes ()` returns false (log_tran_table.c:3116). Recovery handlers do not allocate through this path | Source, plus test `GrowerThatIgnoresInterruptsWaitsForTheRelease` | 3-4 | holds |
| S6 | Callers handle `ER_INTERRUPTED` without partial state. INSERT and UPDATE fail before the heap write (`locator_finalize_oos_record ()`). loaddb aborts its sysop. HA apply aborts its topops and restarts from the last commit. A partial multi-chunk chain is undone per chunk through `RVOOS_INSERT` undo. Repl items are produced only after a successful heap write | Storage/recovery/HA reviewer chains A-F | 3 | holds; the same failure position already existed through `pgbuf_fix ()` and `file_alloc ()` |
| S7 | Shutdown reaches the waiter: shutdown and client stop raise the transaction interrupt | server_support.c:433, 2441 | 2 | holds; PR claim confirmed |

HA: no log record kind, format, or field changed. An interrupted master INSERT produces no repl item for its partial chain. The HA field-reader check is not applicable.

## Linked TC PRs

| Repository | PR | Branch head | Changed files | Rulebook checker |
|---|---|---|---|---|
| CUBRID/cubrid-testcases | #4736 | `62e0fb922f` | 0 | PASS, 0 errors, 0 warnings, 0 TC files |
| CUBRID/cubrid-testcases-private-ex | #5465 | `60600fb0f8` | 0 | PASS, 0 errors, 1 warning (`rulebook-missing`: that repository has no `sql/rules/writing-rules.md`), 0 TC files |

Rulebooks read: `sql/AGENTS.md` and `sql/rules/*.md` (cubrid-testcases), and `shell/AGENTS.md` (private-ex), at `origin/develop`.

Reviewer judgment:

- **No TC needed:** a SQL or shell TC cannot hold an OOS growth lock for a fixed time to put a second grower in the wait. The SA-mode unit tests cover the bug path directly. The PR body states that the wait-interrupt test fails on the engine without the fix.
- **No checks apply:** with no TC files, there are no labels, `Coverage:` lines, placement, or answer files to judge.
- **TC PR lifecycle:** keep both Draft TC PRs open until the `/cubrid-pr-merge` handoff. Do not close them earlier.

Checker output, verbatim:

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

All checks ran in the review worktree at head `9e26fa7f27`, preset `debug_gcc`, with a scratch install at `~/.cub/install/CBRD-28036-pr-8958/debug_gcc`.

| Check | Command | Result |
|---|---|---|
| Configure and build | `direnv exec . just configure-build` | Exit 1. The only failures are in `unit_tests/oos/test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp:1048,1096,1431`: `too few arguments to function heap_alloc_new_pages`. The PR does not change these files (`git diff --quiet` against the merge base). The PR body records this develop breakage and its fix in #8895 (CBRD-28605). Not attributable to this PR. |
| Build the rest and install | `cmake --build build_preset_debug_gcc -- -k 0`, then `cmake --install build_preset_debug_gcc` | Build: the same two objects fail and nothing else. Install: exit 0. |
| Focused unit test | `ctest --test-dir build_preset_debug_gcc --no-tests=error -R '^test_oos_growth_sweep$' --output-on-failure -V` | Exit 0. 19/19 GoogleTest cases pass: `InterruptStopsAGrowerWaitingForTheGrowthLock` (129 ms), `InterruptRaisedBeforeTheWaitStopsTheGrowerAtOnce` (2 ms), `GrowerThatIgnoresInterruptsWaitsForTheRelease` (526 ms), and the 16 existing cases. |
| Stress for CF-1 (counter dip) | 8 rounds of `GTEST_REPEAT=15 GTEST_FILTER='*Interrupt*:*ConcurrentGrower*' taskset -c 3 ctest ... -R '^test_oos_growth_sweep$'`, with three `taskset -c 3` busy loops on the same CPU | 8/8 rounds exit 0; 480 test runs, 0 failures. An earlier single run with `GTEST_REPEAT=40` exceeded the test's ctest `TIMEOUT 30` under load after about 36 passing iterations, with no assertion failure. |
| Not run | A build without the fix (the PR body reports that the wait-interrupt test fails there) | Skipped: S1 to S4 are established on the head, and the base behavior (an untimed wait) follows directly from the diff. |

## Non-blocking suggestions (not confirmed defects)

These items are unreproduced, cannot be reached in practice, or are informational. None of them blocks the merge.

1. **CF-1 (test robustness).** `oos_Test_reclaim_waiters` now counts only the time a thread spends inside `pthread_cond_timedwait ()`. Every 100 ms it drops to 0 for the interrupt-check window. `wait_for_growth_waiter ()` and the existing `ConcurrentGrowerWaitsForActiveSweep` read the count twice: once in the spin loop and again in the assertion. A preemption between the two reads can land in a dip and fail `EXPECT_EQ (..., 1)`. This did not reproduce in 480 contended runs. Optional fix: count the waiter across the whole wait loop in `oos_reclaim_claim_growth ()`, or assert on the value the spin loop saw.
2. **CF-2 (diagnostics).** `er_set_with_oserror ()` appends `strerror (errno)`, but `pthread_cond_timedwait ()` returns its error code and does not set `errno`, and the code discards `wait_error`. It cannot be reached with a valid timespec, and existing CUBRID code (`page_buffer.c`, `thread_entry.cpp`) has the same pattern.
3. **CF-3 (hardening).** The 100 ms wakeup lets a waiter recreate an entry that `oos_reclaim_forget_file ()` erased while the holder is still growing. Only `oos_remove_file ()` erases entries, during heap destroy (DROP or the destruction of a newly created heap), and that excludes concurrent DML on the class. Not reachable in practice. Optional hardening: broadcast in `forget_file`, or keep entries whose `sweep_in_progress` is set.
4. **CF-4 (informational).** The deadline uses `CLOCK_REALTIME` (`gettimeofday ()` with a default condition variable). A backward clock step delays the interrupt check, but the release broadcast still wakes the waiter. Other CUBRID timed waits behave the same way.

## Pre-existing issues found nearby (not attributable to this PR)

- **C1 (P3 candidate, source only).** In [`oos_find_best_page ()` lines 3247-3258](https://github.com/CUBRID/cubrid/blob/9e26fa7f27950b569a692274cec58ea34ac42a7f/src/storage/oos_file.cpp#L3247-L3258), when the first header-page `pgbuf_fix ()` fails, the function falls through to allocation. An `ER_INTERRUPTED` that the fix consumed can therefore be lost: the insert succeeds with a stale error in the context. The re-fix at 3324-3331 does check `ER_INTERRUPTED`. Suggested follow-up issue: return `nullptr` on `ER_INTERRUPTED` at 3247-3258.
- **C2 (P3 candidate, source only).** `oos_file_alloc_new ()` (3214-3224) hits `assert (false)` on any `file_alloc ()` failure, including `ER_INTERRUPTED` from its internal page fix, so a debug server aborts. This PR returns before `oos_file_alloc_new ()` and is not affected.
- **Build.** At this merge base, `test_oos_vacuum_server` and `test_oos_real_vacuum_server` do not compile (see Checks run). The fix is #8895.

## Coverage

See [code-review-coverage.md](code-review-coverage.md). Every changed hunk has an owner and a result. Both reviewers answered the shared question independently, each with "no" on all three parts.

Limits:

- The partial multi-chunk rollback after an interrupt is established from source (level 3), not executed end to end. That failure position already existed through `pgbuf_fix ()` and `file_alloc ()`.
- No measurement was made on a live server.

## Unverified risks and dropped candidates

| Reviewer | Candidates | Disposition |
|---|---|---|
| Systems + Concurrency (opus) | CF-1 to CF-4 | All are non-blocking suggestions. CF-1 did not reproduce in 480 runs. CF-2 to CF-4 cannot be reached or are informational. |
| Storage + Recovery + HA (sonnet) | C1, C2 | Pre-existing; reported separately. |
| Coordinator | Message 812 argument count, vacuum assert, thread_p NULL | Disproved from source: 0 arguments; `check_interrupt` guard; `LOG_FIND_THREAD_TRAN_INDEX` handles NULL. |

No material unverified risk remains.

## Budget accounting

- **Mode:** bounded. No absolute budget was given, and no hard cap was enforced.
- **Agents:** 2 reviewer agents, with no retries.
  - Systems + Concurrency (opus): about 101k subagent tokens, 21 tool uses, 4.7 min.
  - Storage + Recovery + HA (sonnet): about 223k subagent tokens, 73 tool uses, 9.3 min.
- **Coordinator usage:** not measured.
- **Targets:** each reviewer had a target of about 25 minutes. Both met it.

## Artifacts

- [Coverage table](code-review-coverage.md)
- Reviewer reports: [systems-concurrency](code-review-reviewers/systems-concurrency.md), [storage-recovery-ha](code-review-reviewers/storage-recovery-ha.md)
- Evidence: [code-review-evidence/](code-review-evidence/) (unit test summary, stress summary, TC checker output)
