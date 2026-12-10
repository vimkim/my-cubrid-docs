# Code review: CUBRID/cubrid#9124 (CBRD-28276) — back off reruns of interrupted vacuum log blocks

Review of [CUBRID/cubrid#9124](https://github.com/CUBRID/cubrid/pull/9124) at a pinned head. It is the first `cubrid-pr-flow` self-review attempt, run with `cubrid-code-review`.

**Result: changes required.** One confirmed P2 defect, F1. When the vacuum master runs out of memory while recording a block's second or later interrupted run, the new fallback leaves that block stuck. It never runs again until the server restarts, and it pins log archive retention. The fix is local (a few lines in `vacuum_retry_schedule.hpp`). Four P3 items are non-blocking.

| Field | Value |
| --- | --- |
| Repository | `CUBRID/cubrid`, PR #9124 (`CBRD-28276` → `develop`), author `vimkim` |
| Comparison | `git diff 6d83da97f72bb59232e0db105e5f5410a8e1150e 16a127e3137e04e61a7b1aa09a99450ff0488610` (merge base → head) |
| Base (develop at snapshot) | `dd84074ab80659cbc9300d01b36803c032a7a06c` |
| Head | `16a127e3137e04e61a7b1aa09a99450ff0488610` |
| Merge base | `6d83da97f72bb59232e0db105e5f5410a8e1150e` |
| Patch SHA-256 | `49f8c77dce9845a7bff23948545f267db887df1cf32c0e9e0d34b5ed42e261ed` |
| Snapshot | 2026-12-10 (KST); the head and base were rechecked as unchanged before publication |
| Changed paths | `src/query/vacuum.c` (+96/−34), `src/query/vacuum_retry_schedule.hpp` (new, 182), `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/test_oos_real_vacuum_server.cpp`, `unit_tests/oos/test_oos_server_crash_recovery.cpp` (new), `unit_tests/oos/test_oos_vacuum_retry_schedule.cpp` (new) |
| Linked TC PRs | [cubrid-testcases#4942](https://github.com/CUBRID/cubrid-testcases/pull/4942) and [cubrid-testcases-private-ex#5687](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5687), both with 0 changed files |

## Verdict and follow-up

- **Verdict:** `changes-required`. There is 1 confirmed P2 defect (F1). Blocking count: 1.
- **Follow-up review required:** no further review of this snapshot. No material risk is left unresolved beyond F1. A fix for F1 produces a new head, which gets its own delta review through `cubrid-pr-flow`.
  - That delta review should check the corrected `on_interrupted`.
  - If a fault-injection test for F1 is added, the review should run it.

## What the change does

Before the PR, `vacuum_job_cursor` kept one `m_retry_blockid`: the earliest interrupted block. It rewound to that block at most once a second, with no limit on the number of reruns, and a worker logged two ERROR lines per interrupted run.

The PR replaces this with `vacuum_retry_schedule`, a `std::map<blockid, {runs, wait, next_run, running}>` owned by the vacuum master's cursor:

| Path | What it now does |
| --- | --- |
| `on_interrupted` | Called from `vacuum_data_mark_finished`. Doubles the block's wait from 1 s up to 300 s. |
| `on_started` | Marks the block `running`. |
| `on_vacuumed` | Erases the block from the schedule. |
| `forget_before (first_blockid)` | Trims the schedule up to the first block in vacuum data. |
| `force_data_update (true)` | Rewinds the cursor to `first_due`. |
| `is_cursor_entry_available` | Skips blocks that are still waiting. |

The master now logs the "is interrupted" line, at ERROR level only when the wait grows, about 10 lines for a lasting failure. If `std::map::emplace` throws `std::bad_alloc`, the schedule falls back to an "untracked" block that waits `FIRST_WAIT`. Nothing is persisted, and the vacuum data, WAL, and on-disk formats are unchanged.

## Confirmed findings

### F1 [P2]: a `bad_alloc` while recording a block's repeated interruption leaves the block stuck until restart

Two reviewers found this independently: R1-1 (systems, opus) and R2-1 (concurrency/recovery, opus).

- **Location:** [`vacuum_retry_schedule.hpp:59-84`](https://github.com/CUBRID/cubrid/blob/16a127e3137e04e61a7b1aa09a99450ff0488610/src/query/vacuum_retry_schedule.hpp#L59-L84). It is reached from these points:
  - `vacuum_retry_note_interrupted` ([vacuum.c:9423](https://github.com/CUBRID/cubrid/blob/16a127e3137e04e61a7b1aa09a99450ff0488610/src/query/vacuum.c#L9423))
  - `force_data_update` ([vacuum.c:9460-9483](https://github.com/CUBRID/cubrid/blob/16a127e3137e04e61a7b1aa09a99450ff0488610/src/query/vacuum.c#L9460-L9483))
  - `is_cursor_entry_available` ([vacuum.c:3571-3582](https://github.com/CUBRID/cubrid/blob/16a127e3137e04e61a7b1aa09a99450ff0488610/src/query/vacuum.c#L3571-L3582))
- **Mechanism:** `on_interrupted` calls `m_blocks.emplace (blockid, block_state {})`. In libstdc++ up to at least GCC 11, `map::emplace` (`_M_emplace_unique`) allocates the node before it looks up the key. So the call can throw `bad_alloc` even for a block already in the map.
  - CUBRID's global `operator new` ([memory_wrapper.cpp](https://github.com/CUBRID/cubrid/blob/16a127e3137e04e61a7b1aa09a99450ff0488610/src/base/memory_wrapper.cpp#L66-L88)) throws `std::bad_alloc` when `cub_alloc` returns NULL.
  - The catch only records `m_untracked_blockid = blockid`. It leaves the existing map entry with `running = true`, which `on_started` set when the master started this rerun.
- **Feasible schedule.** All steps run on the master thread M, except where the worker W acts.
  1. W reports block D interrupted, for example on `ER_OUT_OF_VIRTUAL_MEMORY`. M records `on_interrupted (D)`, giving `{runs=1, running=false}`.
  2. After 1 s, M rewinds to D, and `start_job_on_current_entry` runs `on_started (D)`, setting `running=true`.
  3. W reports D interrupted again. M's `emplace` throws `bad_alloc`, and the catch sets `m_untracked_blockid=D`. The map entry keeps `running=true`.
  4. On each later `force_data_update (true)`, `first_due` returns D through the untracked branch, and the cursor rewinds to D.
  5. `is_current_entry_due` → `is_due (D)` is false because `running` is true. D is skipped ("waits to run again. Skip.").
  6. `on_started (D)` is never reached again, so neither `running` nor the untracked marker ever clears. Steps 4-5 repeat on every master wakeup (`vacuum_master_interval_in_msecs` defaults to 10 ms).
- **Impact until the server restarts:**
  - D is never vacuumed.
  - `vacuum_Data`'s first block stays at or below D, so `keep_from_log_pageid` pins the log archives from D's first page onward. `oldest_unvacuumed_mvccid` stops advancing, and vacuum data pages accumulate.
  - Every master wakeup rewinds to D and rescans forward from it.
  - The one ERROR line for that interruption misreports `runs: 1` and a 1000 ms wait.
  - Later blocks still vacuum. Nothing is corrupted, and a restart clears the state because the schedule is in memory only.
- **Violated intent:** the header promises "Wait FIRST_WAIT before the earliest such block runs again, as without a schedule". The base code always reran interrupted blocks.
- **Attribution:** introduced by this PR. The map, the `running` flag, and the fallback are all new.
- **Reach:**
  - The trigger is a ~64-byte allocation failure on the master. Memory exhaustion is one of the very failures the PR targets, so the fallback runs exactly when memory is short.
  - The compiler matters:
    - Affected: GCC 11.5, the local dev preset (reproduced).
    - Affected: GCC 8 / devtoolset-8, used by the `cubridci/cubridci:develop` build image ([Dockerfile](https://github.com/CUBRID/cubridci/blob/develop/docker/ci/Dockerfile)). Its libstdc++ predates the lookup-first `emplace`.
    - Not affected: GCC 14 headers. R2 found that `map::emplace` there looks the key up before it allocates, and the bug did not reproduce.
- **Evidence.** These are levels on the evidence scale used in the review method (1 = assertion only, 5 = reproduction in a running server).
  - Level 4 for the state machine. The probes `#include` the pinned header and use a replacement `operator new` that fails on demand, as `memory_wrapper.cpp` does. The coordinator replayed both with system GCC 11.5.0 (`g++ -std=c++17 -O2`, exit 0).
    ```
    # R1 probe T2 (block interrupted, rerun started, interrupted again under OOM)
    is_due(5,t1) before start = 1
    alloc attempts during emplace of existing key = 1; returned runs=1 wait=1000
    24h later: is_due(5)=0 first_due=5 empty=0
    iter 0: first_due=5 is_due(5)=0
    iter 1: first_due=5 is_due(5)=0
    iter 2: first_due=5 is_due(5)=0

    # R2 minimal reproduction (GCC 11.5)
    operator new calls during on_interrupted(existing key)=1 runs=1 wait=1000
    t=6000ms first_due=6 is_due(6)=0
    t=3600000ms first_due=6 is_due(6)=0
    # same source with gcc-toolset-14: operator new calls=0 runs=2 wait=2000; t=60000ms is_due(6)=1
    ```
  - Level 3 for the master loop: source trace of `vacuum.c` at 3468, 3492-3497, 3576, 9387-9391, and 9474-9477.
  - R2 also built a model of `execute ()` and `force_data_update ()` around the real header:
    - With 400 blocks and no allocation failures, every block drained, and the longest wait was the 300 s cap.
    - In both trials that injected allocation failures, blocks never drained (`FAIL trial 3: not drained (data=394, schedule empty=0)`).
  - Not reproduced in a running server (level 5). That would need fault injection on the master's allocation.
- **Fix direction:**
  1. Do not allocate for an existing key: use `m_blocks.try_emplace (blockid)` or `find` before `emplace`. R1's probe showed that `try_emplace` on an existing key makes 0 allocations on GCC 11.
  2. In the catch, look the block up with `find` (which does not throw) and clear `running`, or erase the entry, so that `is_due` and `first_due` agree.
  3. Optionally, make `is_due` honour `m_untracked_next_run` for the untracked block.
  4. Add a unit test that fails one `operator new` on a block's second interruption and checks that the block runs again after about `FIRST_WAIT`. R3-4 notes the fallback has no test today.

### Minor (P3, non-blocking)

- **M1 (R3-1): the new backoff test fails about 0.4% of runs on a log timestamp artifact.**
  - `LastingFailureWaitsTwiceAsLongAfterEachRun` measures run gaps from the server log's `Time:` stamps ([test:1453](https://github.com/CUBRID/cubrid/blob/16a127e3137e04e61a7b1aa09a99450ff0488610/unit_tests/oos/test_oos_real_vacuum_server.cpp#L1453), assertion at [:2002](https://github.com/CUBRID/cubrid/blob/16a127e3137e04e61a7b1aa09a99450ff0488610/unit_tests/oos/test_oos_real_vacuum_server.cpp#L2002)).
  - `_er_log_debug_internal` takes the seconds from `time (NULL)` and the milliseconds from `gettimeofday` ([error_manager.c:2092-2101](https://github.com/CUBRID/cubrid/blob/16a127e3137e04e61a7b1aa09a99450ff0488610/src/base/error_manager.c#L2092-L2101)). In the first ~1 ms of a second, the stamp can therefore be one second early.
  - Observed once in 11 debug runs (`ms between runs: 1017 2014 3016`, `actual: 3016 vs 3990`). The raw server log has `15:05:33.992` followed by `15:05:33.001`; the true time of the second line was 15:05:34.001.
  - No CI workflow runs `ctest` (`docs/build.md`), so this is P3.
  - Fix direction: time the runs with `steady_clock` while polling, or tolerate a 1 s stamp error.
- **M2 (R1-2/R2): an interruption consumed at shutdown gets no ERROR line.**
  - In SERVER_MODE the worker now logs "stops before its end" at `WORKER|JOBS` level ([vacuum.c:4269](https://github.com/CUBRID/cubrid/blob/16a127e3137e04e61a7b1aa09a99450ff0488610/src/query/vacuum.c#L4269)).
  - A run that is interrupted for a reason other than shutdown, but finishes after the master has stopped, is consumed by `vacuum_finalize` → `vacuum_data_mark_finished (thread_p, NULL)` ([vacuum.c:1507](https://github.com/CUBRID/cubrid/blob/16a127e3137e04e61a7b1aa09a99450ff0488610/src/query/vacuum.c#L1507)). It then leaves only a warning-level line, which is not printed at the default `er_log_vacuum=1`.
  - The block persists and reruns after restart. Only diagnostics are affected.
- **M3 (R3-2): the restart test does not bound the time to reclaim.**
  - `restart_and_vacuum_waiting_block` ([crash_recovery:797](https://github.com/CUBRID/cubrid/blob/16a127e3137e04e61a7b1aa09a99450ff0488610/unit_tests/oos/test_oos_server_crash_recovery.cpp#L797)) only asserts that the block is reclaimed within 30 s, so a wait wrongly kept across the restart would still pass.
  - Asserting reclaim within less than the 2 s wait would test the "no wait after restart" claim.
- **M4 (R3-3): the new real-vacuum tests skip under `NDEBUG`, and `ctest` reports them as Passed.**
  - The removed test behaved the same way, so this is existing behaviour.
  - Fix direction: `SKIP_RETURN_CODE`, or a CMake comment noting the skip.

## Safety facts and effects outside the diff

| Fact | Owner | Evidence | Result |
| --- | --- | --- | --- |
| In SERVER_MODE only the vacuum master touches `m_retries`. The other `vacuum_data_mark_finished`/`update ()` callers pass NULL: SA `xvacuum` (vacuum.c:1145), SA shutdown (8829), and `vacuum_finalize` (1507) after the master daemon retires. | R1, R2 | Level 3, source (`vacuum.c:821-823`, `1412-1416`, `9465`) | Holds |
| `on_started` and `on_interrupted`/`on_vacuumed` run in order on one thread. The finished-job queue is drained whole on each call. | R2 | Level 3 (`vacuum.c:5137-5163`) | Holds |
| No stale schedule entry while the master runs: blocks leave vacuum data only through `mark_finished` (`on_vacuumed`), and `forget_before` trims below the first block. | R1, R2 (shared question) | Level 3 | Holds |
| Forward progress: a waiting block makes the loop `continue`, not `break`. After a scan `m_blockid` is `last+1`, not NULL, so `due < m_blockid` still rewinds. | R1, R2, coordinator | Level 3 (`vacuum.c:3487-3497`, `increment_blockid`) | Holds |
| Every block drains with the longest wait at the 300 s cap, when no allocation fails. | R2 | Level 4: model around the real header, 400 blocks, 3 trials | Holds |
| No WAL, vacuum data, or page format change. Boot still turns in-progress blocks into interrupted ones, and a new master starts with an empty schedule. | R2 | Level 2-3 (`vacuum.c:4736-4740`, `9401-9408`) | Holds |
| Log retention: `keep_from_log_pageid` is unchanged. A waiting block adds at most `MAX_WAIT` (300 s) of delay after its failure clears. | R2 | Level 2 (`vacuum.c:6720-6728`) | Holds; design trade-off stated in the PR |
| HA: not applicable. The schedule is process-local, the log applier has no `RVVAC`/vacuum handling, and vacuum has no HA-state branches. | R2 | Level 2 (grep) | N/A |
| Wait sequence 1, 2, 4, …, 256, 300 s. `wait_grew` is true through the first 300 s wait, giving 10 ERROR lines. No overflow. | R1 | Level 4 (probe T1) | Holds |
| `noexcept` members other than `on_interrupted` use only `find`, `erase`, and `lower_bound`, which do not allocate. The only allocating call, `emplace`, is caught. | R1 | Level 3 | Holds; see F1 for the catch's state |
| GNU indent policy: the new C++ sits inside the existing `INDENT-OFF` regions of `vacuum.c`. | R1 | Level 2 | Holds |
| Log macros: format specifiers and argument types match. `vacuum_er_log_error` only writes the debug log and sets no error. | R1, R2 | Level 2 | Holds |

## Coverage and verification

| Changed path / invariant | Reviewer (model) | Evidence | Result | Remaining |
| --- | --- | --- | --- | --- |
| `vacuum_retry_schedule.hpp`: arithmetic, `noexcept`, `bad_alloc` fallback | R1 systems + storage (opus) | Probes on the real header, replayed by the coordinator | F1 | Fix for F1 |
| `vacuum.c`: logging changes, SA/SERVER variants, indent policy | R1 | Source plus compile flags (`compile_commands.json`) | M2 | None |
| `vacuum.c`: cursor, master loop, `mark_finished`, `update` (thread ownership, progress, recovery, retention) | R2 concurrency + recovery + HA (opus) | Source trace plus model probe | F1 (same root cause), M2 | None |
| HA | R2 | Grep of the log applier and HA state | Not applicable | None |
| `unit_tests/oos/*` and CMake registration | R3 tests + build (sonnet) | Builds and `ctest` runs | M1, M3, M4 | None |
| Shared question: can the schedule diverge from vacuum data? | R1 and R2, independently | Both found the same F1 path. Both cleared stale entries and NULL-retries consumers. | Agreement | None |
| Linked TC PRs | Coordinator | `cubrid-tc-rules-check` and diff inspection | 0 files; nothing to judge | None |

Checks actually run:

| Check | Revision / config | Result |
| --- | --- | --- |
| `just configure-build-and-install`, preset `vimkim_debug_gcc_unit` (GCC 11.5) | head `16a127e313` | Pass. `vacuum.c` builds for SA and SERVER with no warnings. |
| `ctest --no-tests=error` on the 4 affected tests: `test_oos_vacuum_retry_schedule`, `…_latch_timeout_retry`, `…_latch_timeout_backoff`, `test_oos_server_vacuum_restart` | head, debug | 8/8 passed (38 s) |
| The same 4 tests, 5 iterations | head, debug | 4 passed; iteration 5 failed in `…_backoff` (M1) |
| The same 4 tests on 2 pinned cores with 8 busy loops, 2 iterations | head, debug | Passed; gaps `1016 2011 4012` |
| `ctest -R 'vacuum\|crash\|retry'` | head, debug | 19/19 passed |
| Full `ctest` | head, debug | **94/94 passed** (464 s) |
| `ctest -j8` on the vacuum and crash tests | head, debug | 10/10 passed |
| Release-style `-O2 -DNDEBUG -Werror -Wall -Wextra` compile of `vacuum.c` (SA and SERVER) and the three test sources | head | Pass |
| PR tests against the pre-fix engine (base source plus the PR's tests) | base `6d83da97f7` | Backoff test fails (`10 vs 4` runs, gaps ~1017 ms); the restart test fails. The new tests take the bug path. |
| F1 probes (R1 T2, R2 `emplace_existing`), replayed by the coordinator | header at head, GCC 11.5 | Reproduced (see F1) |
| `cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 9124 --base origin/develop --fetch` | `tc/pr-9124` `4dcf99022f` vs develop (merge base `e2cc911dba`) | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked`, exit 0 |

Limits:
- F1 is not reproduced in a running server.
- ASan, optdebug, and clang unit-test builds were not run. The full release `ctest` build was blocked by an unrelated existing `-Werror=sign-compare` in `unit_tests/oos/sql/test_oos_sql_visible_version.cpp:567`, which this PR does not touch.
- No benchmark was run with many blocks interrupted at once. R1's open performance question: with k blocks whose waits end at different moments, rewinds could exceed the base's one per second. Each rewind costs a `search ()` and a forward scan. This is modelled as low cost and not measured.
- SA-mode vacuum with the schedule has no test. SA never consults `is_due`, so its behaviour is unchanged by source.

### Linked TC PRs

Both TC PRs (`tc/pr-9124`) were opened by `cubrid-tc-sync-bot` as Drafts against `develop` and have **0 changed files**. The rulebooks (`sql/AGENTS.md` and `sql/rules/*.md` on `cubrid-testcases` `origin/develop`, and `shell/AGENTS.md` and `shell/rules/*.md` on `cubrid-testcases-private-ex`) therefore have no TC to apply to. Label truth, bug path, placement, and file split are not applicable.

The engine change is verified by `unit_tests/oos` GoogleTest cases. No SQL or shell TC change is required. The TC PRs stay open until the final merge handoff, per the testcase lifecycle. Checker output:

```
cubrid-tc-rules-check origin/tc/pr-9124 (4dcf99022f) vs origin/develop (merge-base e2cc911dba)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

## Unverified risks and dropped candidates

- **Unverified, low:** if `bad_alloc` repeats on new keys more often than once a second, `m_untracked_next_run` keeps moving later, and an untracked block behind the cursor waits for as long as that lasts (R1). This is bounded by the allocation failures and clears with them. It is not material.
- **Design trade-off, not a defect:** once a lasting failure clears, a block may wait up to 300 s before it reruns. This delays space reclaim and archive purge, including for short-lived `ER_VACUUM_OOS_RECLAIM_DEFERRED` latch timeouts. The PR states this choice in its Purpose section.
- **Pre-existing, not attributed to this PR:** a failed `vacuum_log_prefetch_vacuum_block` returns before `vacuum_finished_block_vacuum` (vacuum.c ~3760-3765). The block then stays `job_in_progress`, and the outstanding-job count is never decremented (R2). The schedule mirrors this with `running=true` and does not loop on it.
- **Dropped or rejected:**
  - R1: stale entries; a rewind to an absent block; the untracked block running without a wait when the cursor reaches it from behind (same as base); unbounded memory growth.
  - R2: the NULL `m_blockid` comparison; a waiting block stopping the master; server code waiting on `vacuum_Data.is_empty ()`; races on `m_retries`.
  - R3: hung test children; CPU contention timing; the `-j8` overlap.
  - All of these were disproven at level 3 or 4.
- **Duplicates:** R1-1 and R2-1 are one root cause (F1). R1-2 and R2's logging note are one item (M2). R3-4 (no test for the fallback) is folded into F1's fix direction.

## Budget accounting

- **Mode:** bounded, the default. No absolute budget was supplied, and no hard cap was enforced; the prompts set targets only, so an overshoot was possible.
- **Agents:** 3 in-process reviewers plus the coordinator. There were no retries and no continuation agents.

| Seat | Model | Target | Reported | Subagent tokens (harness) |
| --- | --- | --- | --- | --- |
| R1 | opus | ~40 min | ~35 min (4.4 min wall clock) | 106 k |
| R2 | opus | ~45 min | ~45 min (11 min wall clock) | 152 k |
| R3 | sonnet | ~60 min | ~40 min (36 min wall clock, builds included) | 365 k |

- **Coordinator:** usage not measured. It covered probe replays, TC checks, adjudication, and publication.
- **Targets:** met for all seats.

## Artifacts

- Reviewer reports, evidence, probes, and logs are kept in the local run directory `~/.local/state/cubrid-code-review/runs/pr-9124-16a127e313/`. Its contents are `reviewer-systems/`, `reviewer-concurrency-recovery/`, `reviewer-tests/`, `coordinator/` (replays), `manifest.md`, and `tc-rules-check-cubrid-testcases.txt`.
- The essential evidence is quoted above.
