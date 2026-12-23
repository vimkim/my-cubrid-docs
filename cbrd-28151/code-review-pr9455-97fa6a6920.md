# Code review: CUBRID PR #9455 (CBRD-28151), cleanup verification

**Goal:** check that the cleanup commit `97fa6a6920` on [CUBRID/cubrid#9455](https://github.com/CUBRID/cubrid/pull/9455) fixes the minor items of the [review at `f6b5bbd9cf`](code-review-pr9455-f6b5bbd9cf.md) and adds no regression.

**Result:** no confirmed finding in this change. F1 and N1 are fixed, and N2 is mostly covered. Follow-up review required: **no**. The review also confirmed one older defect in the same function, which should get its own issue (section 4).

## 1. Snapshot and verdict

| Field | Value |
| --- | --- |
| Incremental diff | `git diff f6b5bbd9cf206b2fa5647f5b1da960614d81a4ff 97fa6a692017fd8d42154fa250a530e42b6fce4b` (one commit) |
| Base and merge base | `5d86d4e3a3b9eae79ed458eca6377064eff3c9bb` (unchanged) |
| Head | `97fa6a692017fd8d42154fa250a530e42b6fce4b` |
| Delta SHA-256 | `68a5c1bdae6078da7b98f565646681870d34188e0d85faef73db9797ddb1aacf` |
| Full patch SHA-256 | `377f7027459620e0d329e35f04dc22f908f6355d17c503aefe01e214e38a1529` |
| Date | 2026-12-23 (Asia/Seoul) |
| Delta files | `log_applier.c`, `log_applier_stat_store.cpp`, `log_applier_stat_store.hpp`, and the unit test with its `CMakeLists.txt` |
| Verdict | `no-confirmed-findings`: P0 0, P1 0, P2 0, P3 0. `blocking_count` 0 |

## 2. Previous items

| Item | Status | Evidence |
| --- | --- | --- |
| F1 (P3): statistics rows lost with a failed commit | **Fixed** | [`la_apply_info_store ()`](https://github.com/CUBRID/cubrid/blob/97fa6a692017fd8d42154fa250a530e42b6fce4b/src/transaction/log_applier.c#L1987-L1996) clears the `stored` marks and the statistics interval when the commit fails |
| N1: no retry during the `ha_replica_time_bound` pause without the thread | **Fixed** | The [pause loop](https://github.com/CUBRID/cubrid/blob/97fa6a692017fd8d42154fa250a530e42b6fce4b/src/transaction/log_applier.c#L15089-L15101) now calls `la_coordinator_store_requested_apply_info ()` |
| N2: test gap | **Mostly covered** | The background request, the pause loop and the real statistics store are now tested. The calls from the main loop and from the `ha_replica_delay` loop are still checked by source only |

The fault probe of the previous review ran again on this head:

| Case, one failure injected | At `f6b5bbd9cf` | At `97fa6a6920` |
| --- | --- | --- |
| Thread, commit fails, records keep coming | 1 of 2 tasks in the worker row | 2 of 2 |
| Thread, commit fails, nothing published after | 1 of 2 | 2 of 2 |
| No thread, commit fails | 1 of 2 | 2 of 2 |
| Worker ends its last task before the failed store | state `applying` | state `idle` |
| Time-bound pause, no thread, UPDATE fails | position not stored | stored, `fail_counter` 1 |

All control cases without a commit failure passed on both heads.

## 3. Safety of the new code

Evidence levels: 3 = complete source argument, 4 = executed on the real code.

| Fact | Level |
| --- | --- |
| The marks and the interval are changed inside the section guarded by `la_sql_compile_mutex`, like every other access while the applier runs | 3 |
| The returned error does not change: a commit error stays -72, a server-down error becomes `ER_NET_CANT_CONNECT_SERVER` | 4 |
| The rewrite is bounded: with 4 workers, each failed try and the first good store wrote 4 rows, and later stores wrote none | 4 |
| The pause loop stores only what the store before the pause tried to store, so the position does not pass the bound | 3 |
| The pause loop does not let the held COMMIT be applied: a server-down error returns before the submission, and `applylogdb` connects again | 4 for the returned error, 3 for the callers |
| With a persistent failure and a 500 ms interval, the pause made 5 tries in 3 seconds. After a successful store it did no more database work | 4 |
| With the thread running, the new call does nothing | 4 |

## 4. Existing defect, not caused by this PR

**E1: `la_delay_replica ()` reads a freed string after a reconnect.** The function keeps the pointer to the `ha_replica_time_bound` string in a [static variable](https://github.com/CUBRID/cubrid/blob/97fa6a692017fd8d42154fa250a530e42b6fce4b/src/transaction/log_applier.c#L15036-L15059). When `applylogdb` connects again in the same process, `sysprm_load_and_init ()` loads the parameters again and frees that string. When the replica then reaches the time bound, the pause message prints the freed memory.

- **Reproduction:** AddressSanitizer reports `heap-use-after-free` in the `snprintf` of the pause message, freed in `sysprm_release_replaced_value ()`. The probe runs the real `la_delay_replica ()` and the real parameter reload. The result is the same at base `5d86d4e3a3` and at this head.
- **When:** replica mode with `ha_replica_time_bound` set, and at least one reconnect after the first COMMIT.
- **Impact:** mostly wrong text in one log message. The bound itself is kept as a parsed time and stays correct.
- **Relation to this PR:** the pause loop can now return when the server goes down, which adds one more way to get there. The older way, any server restart before the bound, exists without this PR.
- **Suggestion:** file it separately. Reading the parameter again for the message, or keeping a copy, fixes it.

## 5. Optional notes

No change is requested for these:

- No test covers the server-down return from the pause loop, or a failing statistics statement. The reviewer ran the first with a probe and got `ER_NET_CANT_CONNECT_SERVER`.
- The comment at `log_applier.c:1176` is 127 columns wide. The CI `code-style` check passes.

## 6. Coverage and checks

One reviewer (sonnet) covered systems, concurrency, HA and recovery for the delta and found no defect. The coordinator checked the delta independently. There was no second reviewer, because the delta has about 25 production lines.

| Check | Result |
| --- | --- |
| `ctest --no-tests=error -j4 -R '^test_log_applier'`, debug build | 4 of 4 passed |
| New unit test, 24 runs, 6 at a time | 24 passed. The reviewer also passed 60 random orders and 200 parallel runs |
| Mutations by the coordinator: remove the marks reset, the interval reset, the pause-loop call, or the background request | All 4 make the new test fail |
| `cubrid-static-check 5d86d4e3a3b9eae79ed458eca6377064eff3c9bb 97fa6a692017fd8d42154fa250a530e42b6fce4b` | Exit 0. cppcheck 0, clang-tidy 0, duplication 0, complexity flags 0 |
| `cubrid-tc-rules-check --pr 9455 --base origin/develop --fetch`, both testcase repositories | 0 errors, 0 warnings, 0 TC files. Both TC PRs still have no changed files |

**Limits:** no real HA pair was run, a server crash was only injected as an error code, and the applier without `MULTI_CONN_TO_A_SERVER` was not run. CI was still running for this head and is not part of the verdict.

**Budget:** bounded mode with no hard cap enforced. One reviewer, target 10 minutes; the harness reported about 8 minutes and 208k tokens. Coordinator usage was not measured.
