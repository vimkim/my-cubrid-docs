# Code review (attempt 2): CUBRID PR #8841 (CBRD-28012)

**Change under review:** resolve the OOS file of a non-MVCC reclaim intent at commit.

## Goal and result

**Goal.** This is the second `cubrid-pr-flow` self-review round for [CUBRID/cubrid#8841](https://github.com/CUBRID/cubrid/pull/8841), at its new pinned head. It checks the follow-up commit against the [attempt-1 report](code-review.md), looks for regressions, and re-verifies the whole patch at the new head.

**Result.**
- The follow-up commit `847d89978c` changes only logging, comments, and one new SERVER_MODE test.
- It addresses attempt-1 suggestions N-1, N-2, and N-5 (documentation), plus the latch-cycle part of N-4.
- It introduces no defect.
- The new test reproduces the CBRD-28012 latch state and passes at head. In that same state the base header lookup fails at once with `ER_LK_PAGE_TIMEOUT`, so the test would fail fast if the old behaviour came back.
- The full OOS ctest set passes, 74/74.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no** |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Non-blocking suggestions | 4, see [below](#non-blocking-suggestions) |

## Pinned snapshot

| Field | Value |
|---|---|
| Repository | CUBRID/cubrid PR #8841, `CBRD-28012` → `develop` (open, draft) |
| base_sha = merge_base_sha | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| head_sha | `847d89978c1b9f6dfde16f1d17c5f3a259ddfbe8` |
| Previous reviewed head | `959cd7b7aba5d9e292cc3edf640574f6cfe4222a`, an ancestor of the new head, one commit apart |
| Incremental diff | `git diff 959cd7b7aba5d9e292cc3edf640574f6cfe4222a 847d89978c1b9f6dfde16f1d17c5f3a259ddfbe8`, SHA-256 `481bc3c5…2e43`, 3 files, +145/−9 |
| Full diff | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 847d89978c1b9f6dfde16f1d17c5f3a259ddfbe8`, SHA-256 `99c0db9f…94cd`, 6 files, +310/−62 |
| Snapshot date | 2026-11-30 |

The incremental diff touches `src/storage/heap_oos.cpp`, `src/storage/oos_file.cpp`, and `unit_tests/oos/test_oos_vacuum_server.cpp`.

Outside the incremental diff, the full patch is byte-identical to the attempt-1 snapshot. The reviewer confirmed this with `git diff … | diff -q - patch.diff`, exit 0. Three specialists reviewed that part in [attempt 1](code-review.md), and those conclusions carry over unchanged.

## Incremental change

1. **Comments in [`heap_oos.cpp`](https://github.com/CUBRID/cubrid/blob/847d89978c1b9f6dfde16f1d17c5f3a259ddfbe8/src/storage/heap_oos.cpp#L1062-L1083) and [`oos_file.cpp`](https://github.com/CUBRID/cubrid/blob/847d89978c1b9f6dfde16f1d17c5f3a259ddfbe8/src/storage/oos_file.cpp#L4011-L4018).**
   - The claim "the commit holds no heap page" is now qualified with "with logging on".
   - The hidden `no_logging` exception is documented.
   - This addresses N-1 and N-5.
2. **[`oos_resolve_intent_vfid`](https://github.com/CUBRID/cubrid/blob/847d89978c1b9f6dfde16f1d17c5f3a259ddfbe8/src/storage/oos_file.cpp#L4144-L4180).** Each failure branch now logs the heap:
   - `HFID_IS_NULL`;
   - a header read failure, which also logs its error code;
   - a heap with no OOS file, whose message now includes `hpgid`.

   The control flow and error codes are unchanged. This addresses N-2.
3. **New test [`OosVacuumHeapSeamServer.EagerIntentDoesNotWaitForAHeaderHeldByAPageAllocator`](https://github.com/CUBRID/cubrid/blob/847d89978c1b9f6dfde16f1d17c5f3a259ddfbe8/unit_tests/oos/test_oos_vacuum_server.cpp#L1134-L1252).**
   - A worker thread holds the heap header WRITE through `pgbuf_ordered_fix(PGBUF_ORDERED_HEAP_HDR)` and waits on a data page that the test thread holds WRITE.
   - Under `LK_ZERO_WAIT`, the test thread calls `heap_oos_delete_unreferenced`.
   - It asserts that the call returns without error, that the chain survives until commit, and that the commit reclaims it.
   - This addresses the latch-cycle part of N-4.

## Safety facts

| ID | Fact | Evidence | Level |
|---|---|---|---|
| A2-1 | The new `oos_error` lines do not change the error code or `er_errid` that the skip and fail-stop decision uses. | `oos_error` → `_er_log_debug` only formats and writes the log (`oos_log.hpp:156-157`, `error_manager.c:2040-2113`). The logging runs after `ASSERT_ERROR_AND_SET` and before `er_set`. The caller passes the local `error` explicitly. | 2 |
| A2-2 | The format strings match their arguments. | Conversion counts are 1/1, 5/5, and 4/4, with `(int)` casts. The current `test_oos_log` contains `OOS reclaim intent names heap 1\|704\|705, which has no OOS file; 1 chains are left`. | 4 |
| A2-3 | The new test builds the CBRD-28012 latch state, and the base behaviour fails it fast instead of hanging. | See below. | 4 |
| A2-4 | The test's worker thread is safe. | See below. | 2–3 |
| A2-5 | The incremental diff changes no engine behaviour beyond logging. | The `heap_oos.cpp` hunks are comments only. The test includes are SERVER_MODE only. The static check of the incremental diff is clean. | 2 |

**Evidence for A2-3:**
- Source path: `page_buffer.c:2330-2339` turns a zero wait into a conditional latch, and `page_buffer.c:7234-7265` rejects that latch with `ER_LK_PAGE_TIMEOUT`.
- Coordinator gdb probe, run inside the new test at `oos_log_heap_reclaim_intent` with the cycle built:
  - It printed `BASECALL-BEGIN wait_msecs=0`.
  - It then made the same call as the base: `heap_oos_find_vfid(thread_p, &heap_hfid, $v, false)`.
  - Result: `BASECALL heap_oos_find_vfid returned 0 er_errid=-76` (`ER_LK_PAGE_TIMEOUT`).
- A base build would therefore fail `EXPECT_EQ (error, NO_ERROR)` at once.
- The test does not pass vacuously: the commit reclaims the chain, which shows that an intent with refs was logged.

**Evidence for A2-4:**
- `logtb_set_thread_wait_msecs` writes only `thread_p->wait_msecs_override` (`log_tran_table.c:2702`).
- A fresh worker has `NULL_TRAN_INDEX`, so its interrupt check is false and its timeout retries.
- The override is restored before `recycle_context`.
- `callable_task` deletes itself.
- `destroy_worker_pool` joins the worker.
- The holder releases both pages on every path.

## Non-blocking suggestions

These are carried over or newly noted and do not block the merge. Under the no-oscillation rule they stay minor.

1. **IN-1 (new, test only).** If the latch cycle is never built, `wait_until` idles the full 30 s before `ASSERT_TRUE (cycle_built)`, because the predicate has no early exit on `stage == 2`. This adds diagnostic latency only. A normal run takes 25 ms against ctest `TIMEOUT 60`. Suggestion: exit early on `stage == 2` and shorten the deadline.
2. **N-3 (carried over, not addressed).** If `spage_get_record` fails in `heap_oos_find_vfid_internal`, the function returns `ER_FAILED` without calling `er_set`. That error is not classed as permanent, so a corrupt heap-header slot fail-stops again on every restart. The new log line now shows `(error -1)`, which helps triage.
3. **N-4 remainder (carried over).** Three cases are still untested:
   - the fail-stop branch of `oos_resolve_intent_vfid`;
   - the `HFID_IS_NULL` branch;
   - a restart rerun after DML followed by DROP or TRUNCATE in the same transaction.
4. **N-1 and N-5 optional parts (carried over).**
   - In the `no_logging` inline case there is no nowait lookup with skip.
   - There is no debug assertion that the thread holds no heap page.

   Only the documentation minimum was adopted, which is acceptable.

## Coverage and verification

**Coverage.** Each scope below has an owner and a status.

| Scope | Owner | Status |
|---|---|---|
| Incremental `oos_file.cpp` and `heap_oos.cpp` | incremental reviewer (opus, xhigh) | complete |
| New test: validity, safety, flakiness | incremental reviewer | complete |
| Mutation-equivalent check of the new test | coordinator (gdb probe) | complete |
| Build, ctest, static check | coordinator | complete |
| Rest of the patch | attempt-1 specialists: concurrency-systems (opus), recovery-ha (sonnet), storage-verify (sonnet) | unchanged and carried over |
| HA | — | not applicable, unchanged from attempt 1: no log record or replication change |

No shared challenge question was set this round. The incremental diff adds no cross-domain boundary.

**Checks run** (all on the head revision):

| Check | Command or artifact | Exit | Result |
|---|---|---|---|
| Build | `just build-and-install` (preset `debug_gcc`, `UNIT_TEST_OOS=ON`) | build 0; install deferred (75), then `just install` 0 | Built with no warnings in the changed files. Install was first deferred by a stale `cub_master` left over from the attempt-1 review run on private port 31523. It was stopped by verified PID. |
| Focused ctest | `ctest --test-dir build_preset_debug_gcc -R 'test_oos_vacuum_server\|test_oos_eager_diagnostics\|test_oos_reference_errors'` | 0 | 5/5 passed |
| Full OOS ctest | `ctest --test-dir build_preset_debug_gcc -j 3` | 0 | **74/74 passed** in 287.7 s |
| New test alone, 3 runs | `test_oos_vacuum_server --gtest_filter=OosVacuumHeapSeamServer.EagerIntentDoesNotWaitForAHeaderHeldByAPageAllocator` | 0, 0, 0 | `[ OK ]` each time |
| Base-call probe | `gdb -batch -x gdb_basecall.gdb --args test_oos_vacuum_server --gtest_filter=…` | 0 | Base lookup returned false with `ER_LK_PAGE_TIMEOUT` (-76) and no hang |
| Static check of the incremental diff | `cubrid-static-check --jobs 8 959cd7b7… 847d8997…` | 0 | cppcheck 0, clang-tidy 0, CPD 0, lizard 0 |

**Limits:**
- Only a debug build was run; there was no release build.
- No base binary was built. The mutation-equivalent check calls the base lookup inside the head build.
- The prior limits listed in attempt 1 still apply.

## Unverified risks and dropped candidates

- No material risk remains unverified.
- The reviewer left one question, Q2, which is low risk:
  - `log_append_postpone` also runs a postpone immediately when a non-active, non-aborted transaction has no open system operation.
  - The attempt-1 concurrency reviewer rejected that path for this intent, because postpone runners execute inside system operations.
- The reviewer's "test hangs if a future change forces the latch wait" remark is a note about how future failures would show up, not a defect.
- Dropped candidates: none.

## Budget accounting

- **Mode:** bounded, with no explicit limit and no hard cap.
- **Agents:** one reviewer (opus, xhigh), target ≤ 30 min. It finished in about 11 min of wall time and reported 176,077 tokens and 75 tool calls.
- **Coordinator:** usage unknown. It covered the build, ctest, the gdb probe, the static check, and publication.
- **Retries:** none.

## Artifacts

The local run directory holds the manifest, the verbatim reviewer report, the build, ctest, and gdb logs, and the static check output. It is not published: `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8841-847d89978c-a2/`.
