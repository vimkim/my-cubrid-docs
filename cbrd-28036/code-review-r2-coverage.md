# Coverage — CUBRID/cubrid#8958 round 2 at 7471135ac9a88167e7e0691befe3495dea90a78a

Incremental scope: `git diff 9e26fa7f27950b569a692274cec58ea34ac42a7f 7471135ac9a88167e7e0691befe3495dea90a78a`. Round 1 ([code-review-coverage.md](code-review-coverage.md)) covers the full PR at `9e26fa7f27`.

| Path / hunk | Invariant | Primary owner | Second owner | Evidence | Result | Remaining |
|---|---|---|---|---|---|---|
| `oos_file.cpp` `oos_reclaim_wait_growth_locked ()` header comment | documents errno contract | Delta reviewer (sonnet) | Coordinator | source | ok | none |
| `oos_file.cpp` `oos_reclaim_wait_growth_locked ()` failed-wait branch (`errno = wait_error`) | errno survives to `er_set_with_oserror ()`; wake/timeout/failed-wait return codes unchanged | Delta reviewer (sonnet) | Coordinator (D1, D2) | source L3; build | ok | none |
| `test_oos_growth_sweep.cpp` `wait_for_growth_waiter ()` returns the observed count | no double read; value reflects this test's grower | Delta reviewer (sonnet) | Coordinator (D4, stress) | source L3; ctest 19/19; 480 contended runs | ok | none |
| `ConcurrentGrowerWaitsForActiveSweep` keeps loop value | same | Delta reviewer (sonnet) | Coordinator | same | ok | none |
| `InterruptStopsAGrowerWaitingForTheGrowthLock` response bound < 1000 ms | bound not flaky under contention | Delta reviewer (sonnet) | Coordinator (D3) | ctest L4: max 286 ms in 120 contended runs | ok | none |
| `GrowerThatIgnoresInterruptsWaitsForTheRelease` call-site change | same as helper | Delta reviewer (sonnet) | Coordinator | ctest | ok | none |
| Unchanged PR code (claim loop, interrupt check, callers, recovery/vacuum reachability, HA) | S1–S7 from round 1 | Round 1 reviewers | Coordinator (verified untouched by the delta) | `git diff` shows no other hunk | ok (carried) | none |
| Linked TC PRs (`tc/pr-8958` ×2) | rulebook; TC need | Coordinator | — | checker output; 0 files; same heads as round 1 | ok, no TC needed | keep open until /cubrid-pr-merge |

Not-applicable roles: Storage, Recovery, and HA were not reassigned. The delta changes no caller-visible behavior, log record, page layout, or replication path.
Shared challenge question: none this round. The delta has no cross-domain boundary risk. Round 1 covered the shared question with two independent reviewers.
