# Code review round 2: CUBRID/cubrid#9124 (CBRD-28276) — back off reruns of interrupted vacuum log blocks

Delta review of [CUBRID/cubrid#9124](https://github.com/CUBRID/cubrid/pull/9124) at a new pinned head. It is the second `cubrid-pr-flow` self-review attempt, run with `cubrid-code-review`. The [round-1 report](code-review.md) (head `16a127e313`) found one blocking defect, F1, and four P3 items, M1-M4.

**Result: no blocking defect.** F1 is fixed. Probes against the real header show that a repeated interruption under memory exhaustion no longer allocates, on GCC 8.5, 11.5 and 14.2, and that the block becomes due after its wait. A model of the vacuum master drains every block in about 132,000 trials. The same model with the round-1 header strands blocks in most trials. M1, M3 and M4 are addressed, and M2 is narrowed. Three new P3 items are confirmed, all limited to the new unit test or to diagnostics, and none blocks merge.

| Field | Value |
| --- | --- |
| Repository | `CUBRID/cubrid`, PR #9124 (`CBRD-28276` → `develop`), author `vimkim`, Draft |
| Comparison | `git diff 6d83da97f72bb59232e0db105e5f5410a8e1150e d4ef610062dc9af73edfc490673e8613f16cda10` (merge base → head) |
| Delta since round 1 | `git diff 16a127e3137e04e61a7b1aa09a99450ff0488610 d4ef610062dc9af73edfc490673e8613f16cda10`: commits `f3e74ed97d` (F1 fix) and `d4ef610062` (logging at shutdown, test timing, restart bound, skip reporting). The new head fast-forwards the round-1 head, +200/−30 in all 6 PR files. |
| Base (develop at snapshot) | `dd84074ab80659cbc9300d01b36803c032a7a06c` (unchanged since round 1) |
| Head | `d4ef610062dc9af73edfc490673e8613f16cda10` |
| Merge base | `6d83da97f72bb59232e0db105e5f5410a8e1150e` (unchanged) |
| Patch SHA-256 | full `2a7159f72e6620d14ff923a8ecd93298a32bdbf25df728f85bd863486bb9d174`; delta `a4b7615762c6163160d3629e6701381630f5c03a907bbb29db0a7411af5096f0` |
| Snapshot | 2026-12-10 (KST); the head and base were rechecked as unchanged before publication |
| Linked TC PRs | [cubrid-testcases#4942](https://github.com/CUBRID/cubrid-testcases/pull/4942) and [cubrid-testcases-private-ex#5687](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5687), both still with 0 changed files |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. There is no confirmed P0, P1 or P2 defect. Blocking count: 0. Three confirmed P3 items (N1-N3) and two unverified low risks (R1, R2) are non-blocking.
- **Follow-up review required:** no. No material risk is left unresolved. The P3 items can be fixed in this PR or later. A new head still gets its own delta review through `cubrid-pr-flow`.

## Prior findings

| ID | Round-1 finding | Delta change | Status | Evidence |
| --- | --- | --- | --- | --- |
| F1 [P2] | `bad_alloc` in `on_interrupted` for a block already in the map left it `running` and untracked, never run again | [`on_interrupted`](https://github.com/CUBRID/cubrid/blob/d4ef610062dc9af73edfc490673e8613f16cda10/src/query/vacuum_retry_schedule.hpp#L60-L91) uses `lower_bound` and calls `emplace_hint` only for a missing key. [`is_due`](https://github.com/CUBRID/cubrid/blob/d4ef610062dc9af73edfc490673e8613f16cda10/src/query/vacuum_retry_schedule.hpp#L133-L141) makes the untracked block wait `FIRST_WAIT`. Two fault-injection unit tests were added. | **Fixed** | Level 4, replayed (see below) |
| M1 [P3] | Backoff test flaked on `Time:` stamps that can be 1 s early | `watch_interrupted_runs` polls the log every 5 ms and timestamps lines with `steady_clock` | Addressed: 22/22 runs passed, plus 4 under CPU stress. The tolerance is still narrow (R1 below). | R2 loops |
| M2 [P3] | An interruption consumed by `vacuum_finalize` at shutdown left no ERROR line | The worker logs at ERROR when shutdown has been requested ([vacuum.c:4268](https://github.com/CUBRID/cubrid/blob/d4ef610062dc9af73edfc490673e8613f16cda10/src/query/vacuum.c#L4265-L4285)) | Narrowed. A race window of about one master wakeup remains (R2 below). | Level 3 source trace |
| M3 [P3] | Restart test did not bound the time to reclaim | Requires reclaim within 2000 ms of the boot (`EXIT_RESTART_KEPT_WAIT`) | Addressed: 20 ms in all 23 runs, including 12x CPU oversubscription | R2 loops |
| M4 [P3] | Tests that skip under `NDEBUG` reported as Passed | `SKIP_REGULAR_EXPRESSION` on `test_oos_real_vacuum_latch_timeout_backoff` | Addressed for the only test that skips a whole run. A gtest probe shows ctest then reports `***Skipped`. | R2 skip probe |

### F1 verification

- **Probe on the real header:** a replacement `operator new` throws `std::bad_alloc` on demand, as [`memory_wrapper.cpp`](https://github.com/CUBRID/cubrid/blob/d4ef610062dc9af73edfc490673e8613f16cda10/src/base/memory_wrapper.cpp#L66-L88) does when `cub_alloc` returns NULL. R1 (opus) ran it on three compilers, and the coordinator replayed it on GCC 11.5:
  ```
  # new header (GCC 8.5.0, 11.5.0, 14.2.1: identical, exit 0)
  T1 existing key under OOM: allocs tried=0 runs=2 wait=2000 grew=1 untracked=-1
     is_due(5,t1+1999ms)=0 is_due(5,t1+2s)=1 first_due(t1+2s)=5 first_due(t1+24h)=5
  T2 missing key under OOM: tried=1 map size=0 untracked=7 runs=1 wait=1000
     is_due(7,+999)=0 is_due(7,+1000)=1 first_due(+1000)=7
  checks failed: 0
  # round-1 header: GCC 8.5 and 11.5 exit 1 (allocs tried=1 ... is_due(5,t1+2s)=0, 8 checks fail); GCC 14.2 exit 0
  ```
  The GCC 8.5 run, in a local Rocky 8 container, confirms that the CI-class toolchain had F1. Round 1 had only inferred that.
- **Master model:** R1 and R2 each built a model of the master loop around the real header. They worked independently, as the shared challenge required. The models cover the queue drain, `forget_before`, the rewind to `first_due`, the forward scan that skips blocks that are not due, `on_started`, and mid-iteration updates, with injected allocation failures.

  | Model | Header | Trials | Stranded / not drained | Note |
  | --- | --- | --- | --- | --- |
  | R1 (GCC 8.5, 11.5, 14.2; modes: random failures, 60 s allocation storm, 400-700 s lasting failures) | head | ≈ 4,600 | 0 | 0 allocations for an existing key; waits reach the 300 s cap |
  | R1 | round 1 | 700 | 675 | invariant breaks `running mismatch`, `untracked N has map state` |
  | R2 (64 configurations, calm or lasting phase after 60 s of faults) | head | 128,000 | 0 stuck, 0 dropped | |
  | R2 | round 1 | 19,200 | 11,660 stuck | |
  | Coordinator replay of R1 model (GCC 11.5, 200 trials, seed 101) | head / round 1 | 200 / 200 | 0 / 196 | exit 0 / exit 1 |

- **Unit tests:** `BlockInterruptedAgainNeedsNoMemory` and `BlockWithoutMemoryForItsStateRunsAgainAfterOneSecond` pass at head (9/9). Against the round-1 header they fail 2 of 9 (`tried Which is: 1`, `run.wait 1000 vs 2000`, `is_due(BLOCK, now+999ms) Expected: false`). The coordinator replayed both runs. On GCC 14, plain `map::emplace` does not allocate for an existing key, so that toolchain would not catch a regression to it. This is informational only.

## Confirmed findings (all P3, non-blocking)

### N1 [P3]: the new schedule unit test does not compile in a release build with unit tests

- **Location:** [`test_oos_vacuum_retry_schedule.cpp:62-72`](https://github.com/CUBRID/cubrid/blob/d4ef610062dc9af73edfc490673e8613f16cda10/unit_tests/oos/test_oos_vacuum_retry_schedule.cpp#L62-L72), the replaced `operator delete` overloads that call `std::free`.
- **Reproduction:** compile with the flags that [`CMakeLists.txt:642-644`](https://github.com/CUBRID/cubrid/blob/d4ef610062dc9af73edfc490673e8613f16cda10/CMakeLists.txt#L642-L644) adds for Release and RelWithDebInfo builds (`-O2 -g -DNDEBUG -Wall -Werror -Wextra …`, GCC 11.5). The compile exits 1:
  ```
  test_oos_vacuum_retry_schedule.cpp:70:13: error: 'void free(void*)' called on pointer returned from a mismatched allocation function [-Werror=mismatched-new-delete]
  ```
  The coordinator replayed it at head (exit 1). The round-1 version of the same file compiles with exit 0.
- **Reach:** only a release build with `UNIT_TEST_OOS=ON`. CI workflows set no `UNIT_TEST*` option, so CI is unaffected. That configuration already fails at the merge base on `unit_tests/oos/sql/test_oos_sql_visible_version.cpp:567` (`-Werror=sign-compare`), so this adds a second break to an already broken configuration.
- **Fix direction:** R2 verified in a scratch copy that marking both `operator delete` overloads `__attribute__ ((noinline))` compiles with exit 0. A `#pragma GCC diagnostic` placed before the namespace did not help.

### N2 [P3]: the same test binary aborts under AddressSanitizer

- **Reproduction:** build the test with `-fsanitize=address -O1`. The run exits 1 with `AddressSanitizer: alloc-dealloc-mismatch (operator new vs free)`, and all 9 tests of the binary abort, not only the new ones. The coordinator replayed it.
- **Mechanism:** gtest's `stable_sort` calls `std::get_temporary_buffer`. That allocates with libasan's `operator new (size_t, std::nothrow_t)`, which the test does not replace. The buffer is then freed through the test's sized `operator delete`, which calls `free`.
- **Reach:** low. The `asan_*` presets set `UNIT_TEST_OOS=OFF`.
- **Fix direction:** also replace `operator new (std::size_t, const std::nothrow_t &)` and `operator delete (void *, const std::nothrow_t &)`. R2 verified 9/9 passing under ASan with that change.

### N3 [P3]: the out-of-memory fallback can rerun some blocks before the wait it logs, and a storm of failures keeps pushing back the earliest one

- **Location:** the untracked fallback at [`vacuum_retry_schedule.hpp:80-90`](https://github.com/CUBRID/cubrid/blob/d4ef610062dc9af73edfc490673e8613f16cda10/src/query/vacuum_retry_schedule.hpp#L80-L90) and its log line in `vacuum_retry_note_interrupted`. Both R1 and R2 found it.
- **Mechanism:**
  - (a) The fallback keeps only the earliest block whose state could not be allocated. A later such block has no record, so `is_due` is true for it. A sweep started by another due block can rerun it before 1 s, although the ERROR line said "runs again in 1000 ms at the earliest". R2's trace has block 2 starting 900 ms after its interruption.
  - (b) Every failure on a new key sets `m_untracked_next_run = now + FIRST_WAIT`, even when the marker does not change. In R1's model, through a 60 s storm of failures the earliest untracked block waited 61,040 ms, and it ran within one wait after the storm ended.
- **Reach and impact:** only while the master's own small allocations fail. Every block still drains. An early rerun is no more frequent than the merge base's behaviour of rerunning at each sweep. Part (b) is the round-1 "unverified, low" item, now measured. Both parts come from code that predates this delta.
- **Fix direction (optional):** set `m_untracked_next_run` only when the marker changes. Word the fallback's log line as an estimate.

## Unverified risks (non-blocking)

- **R1 (test timing, from R2's T3):** the backoff test's lower tolerance of 50 ms is narrow for the first gap.
  - One of 22 runs measured 990 ms for a 1000 ms wait, a 40 ms margin. The server log's own gaps never fell below 1012 ms.
  - Likely cause: the first line can be written before the watch starts, so the measured gap 1 is short by that offset. Poll jitter was at most 9 ms.
  - A slower host could fail a correct engine. Not reproduced as a failure.
  - Next check: start the watch before the log is filled, or widen the tolerance to about 250 ms. That still separates 1/2/4 s waits from the pre-fix ≈1017 ms constant gap.
- **R2 (shutdown logging, from R1's C1):** two windows remain.
  - A worker can read "no shutdown" just before `request_shutdown`. The master then registers the shutdown at its next `check_shutdown ()` without draining the queue, so `vacuum_finalize` consumes the run with only a WARNING line. This is the M2 gap, narrowed to about one master wakeup.
  - In the opposite order, a run can get two ERROR lines: one from the worker, and one from the master if it drains before registering.
  - Diagnostics only. The block stays interrupted in vacuum data and reruns after restart. Source trace only (level 3).
  - The shutdown branch also has no test assertion.
- **Restart bound strength (M3):** a correct engine stays well under the bound: reclaim took 20 ms against 2000 ms in all 23 runs. The bound would catch a wait kept across the boot, but by itself it cannot fail the pre-fix engine, which also reclaims at once after restart. The pre-fix failure in that test comes from its "is interrupted (" count, as round 1 showed.

## Safety facts for the delta

| Fact | Owner | Evidence | Result |
| --- | --- | --- | --- |
| `lower_bound` does not allocate. `emplace_hint` gives the strong guarantee for one insert, so on `bad_alloc` the map is unchanged. | R1 | Level 4 (probe T2: `map size=0`) | Holds |
| The untracked marker never has a map state and is never `running`. A state appears only through `on_interrupted` after a run, and `on_started` clears the marker first. | R1, R2 | Level 3 plus level 4 invariant (0 failures) | Holds; the new `is_due` branch cannot mask `running` |
| `is_due` is never called with `NULL_BLOCKID`. Its only caller, `is_current_entry_due`, uses a loaded cursor and short-circuits on `empty ()`. | R1 | Level 3 | Holds; `is_due (NULL_BLOCKID)` can now be false, but nothing reaches it |
| The new `is_due` branch makes the forward scan skip the untracked block until its wait ends, where it used to run at once. The block is picked up later through `first_due`. | R1, R2 | Level 4 (model: 25,775 skips, 0 not drained; mutation without the branch doubles early starts) | Intended |
| The worker's shutdown branch is SERVER_MODE only. SA keeps the unconditional ERROR line. GNU indent (2.2.11, `-l120 -lc120`) leaves `vacuum.c` unchanged, and astyle leaves the header unchanged. | R1 | Level 2, executed formatters | Holds |
| The test's global `operator new` replacement does not conflict at link time: the test links `cubridsa`, and `memory_wrapper.cpp` is only in `libcubrid`. | R2 | Level 3 (`nm`, `build.ninja`) | Holds (see N1 and N2 for build variants) |
| HA, WAL, vacuum data and page formats: unchanged since round 1. The delta touches only the in-memory schedule, a log line and tests. | Coordinator | Level 2 | N/A |

## Coverage and verification

Coverage detail is in `coverage.md` in the run directory.

| Path / invariant | Reviewer (model) | Evidence | Result |
| --- | --- | --- | --- |
| `vacuum_retry_schedule.hpp` delta: F1 fix and `is_due` branch | R1 systems + concurrency + recovery (opus) | Probes on 3 compilers; master model | F1 fixed; N3 |
| `vacuum.c` delta: shutdown logging, SA/SERVER, indent | R1 | Source trace; formatters | R2 risk |
| Shared question: can allocation failures leave a block never rerun, or run it before its wait? | R1 (opus) and R2 (sonnet), independently | Two independent models on the real header | Agreement: never stranded; early reruns only for non-earliest untracked blocks (N3) |
| `unit_tests/oos/*` and CMake | R2 tests + build (sonnet) | Build, ctest, loops, stress, standalone bug-path and ASan builds | N1, N2, R1 risk; M1, M3, M4 addressed |
| Linked TC PRs | Coordinator | `cubrid-tc-rules-check`, diff inspection | 0 files |
| HA | Not applicable | Delta is process-local in-memory state and tests, as round 1 found | N/A |

Checks actually run:

| Check | Revision / config | Result |
| --- | --- | --- |
| `just configure-build-and-install`, preset `debug_gcc_unit` (GCC 11.5, Debug, `UNIT_TEST_OOS=ON`) | head | Pass, 1811/1811 steps; no warnings in changed files |
| 4 affected tests (`test_oos_vacuum_retry_schedule`, `…latch_timeout_retry`, `…latch_timeout_backoff`, `test_oos_server_vacuum_restart`) | head, debug | 8/8 passed |
| Backoff test ×15, restart test ×10, plus stress runs on 2 cores with 8 and with 24 busy loops | head, debug | 22/22 and 23/23 passed. Gaps 990-1019 / 2012-2018 / 4010-4023 ms. Reclaim 20 ms. |
| `ctest -R 'vacuum\|crash\|retry'` | head, debug | 24/24 passed |
| Full `ctest` | head, debug | **94/94 passed** (468 s) |
| F1 probe, new and round-1 header × GCC 8.5 / 11.5 / 14.2; coordinator replay on GCC 11.5 | header at head and at `16a127e313` | New: exit 0 on all. Old: exit 1 on GCC 8.5 and 11.5. Replay matched. |
| Master models (R1, R2) and coordinator replay of R1's | header at head and at `16a127e313` | Head: 0 stranded. Round-1 header: most trials stranded. |
| New unit tests, standalone, against head and round-1 header (coordinator replayed) | test at head | 9/9 passed; round-1 header: 2 failed |
| Release `-Werror` compile of `test_oos_vacuum_retry_schedule.cpp` (coordinator replayed) | head; file at `16a127e313` | Head exit 1 (N1); round-1 file exit 0 |
| ASan run of the schedule test (coordinator replayed) | head | exit 1 (N2); with nothrow forms replaced: 9/9 |
| GNU indent 2.2.11 on `vacuum.c`, astyle on the header | head | No change |
| `cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 9124 --base origin/develop --fetch` | `tc/pr-9124` `4dcf99022f` vs develop | PASS, 0 files, exit 0 |

Limits:
- No running-server reproduction of an out-of-memory master. F1, N3 and R2 rest on the real header with fault injection (level 4) and on source traces.
- Not run: UBSan (`libubsan` missing), clang and optdebug builds, a release-build run of the skip behaviour, and a GCC 8 build of the engine.

### Linked TC PRs

Both TC PRs (`tc/pr-9124`) are bot Drafts against `develop` with **0 changed files**: cubrid-testcases#4942 at `4dcf99022f`, cubrid-testcases-private-ex#5687 at `a1dfe0ad03`. The rulebooks were read: `sql/AGENTS.md` and `sql/rules/{test-perspectives,writing-rules}.md` on cubrid-testcases `origin/develop`, and `shell/AGENTS.md` and `shell/rules/*.md` on cubrid-testcases-private-ex `origin/develop`. With no TC file, they have nothing to apply to, so label truth, bug path, placement and file split are not applicable.

The engine change is verified by `unit_tests/oos` GoogleTest cases. No TC change is required, and the TC PRs stay open until the final merge handoff. Checker output:

```
cubrid-tc-rules-check origin/tc/pr-9124 (4dcf99022f) vs origin/develop (merge-base e2cc911dba)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

## Dropped and pre-existing items

- **Rejected (R1):** F1 still present on any compiler; a stranded block under any failure sequence; the untracked branch masking `running`; `forget_before` clearing a live marker; `NULL_BLOCKID` reaching `is_due`; formatter drift; iterator or complexity regressions. All were disproven at level 3 or 4.
- **Rejected (R2):** a log-line pattern mismatch; partial-line and truncation handling; window and timeout arithmetic; restart-bound flakiness; link conflicts from the `operator new` replacement; SKIP regex semantics.
- **Duplicates:** R1 C2 and R2 T4 are one root cause, N3. R1 C1 is the narrowed M2, kept as risk R2.
- **Pre-existing, not attributed to this PR (R2, source only, level 2):**
  - A mid-iteration `force_data_update ()` can readjust the cursor to X+1 before `increment_blockid ()` moves it to X+2, skipping X+1 until a later rewind.
  - The release unit-test build already fails at the merge base (see N1).
- **Greptile:** the round-1 Greptile P1 thread on F1 was answered and is resolved.

## Budget accounting

- **Mode:** bounded, the default. No absolute budget was supplied, and no hard cap was enforced. The prompts set targets only.
- **Agents:** 2 in-process reviewers plus the coordinator. There were no retries.

| Seat | Model | Target | Reported | Subagent tokens (harness) |
| --- | --- | --- | --- | --- |
| R1 systems + concurrency + recovery | opus | ~35 min | ~35 min (15.5 min wall clock) | 156 k |
| R2 tests + build | sonnet | ~50 min | ~34 min (35 min wall clock, builds included) | 305 k |

- **Coordinator:** usage not measured. It covered replays, TC checks, adjudication and publication.
- **Targets:** met.
- **Scale:** the delta is 2 commits, so 2 seats replaced round 1's 3. HA stayed not applicable.

## Environment notes

- The `vimkim_debug_gcc_unit` preset no longer exists after `my-cubrid` commit `1f20d58`. R2 switched the review checkout to `debug_gcc_unit` (`.env`, `.cub-workenv`), which is git-ignored.
- R2 stopped a stray `cub_master` started by ctest with `cubrid service stop`, and an idle Gradle daemon left by the round-1 build.
- No tracked file changed.

## Artifacts

- The local run directory is `~/.local/state/cubrid-code-review/runs/pr-9124-d4ef610062-a2/`. It contains `manifest.md`, `patch.diff`, `incremental.diff`, `reviewer-systems-concurrency/` and `reviewer-tests/` (reports and evidence), `coordinator/` (replays), and `tc-rules-check-cubrid-testcases.txt`.
- The essential evidence is quoted above.
