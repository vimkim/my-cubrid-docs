# Code review: CUBRID/cubrid#8905 (CBRD-28388)

> Reviewed head `0b8dffe63ee6` on 2026-12-03; delta to `10f9ff390099` checked (see [Head moved during review](#head-moved-during-review-delta-to-10f9ff390099)) (Claude Code, `cubrid-code-review`). The `evidence/...` paths below are in the local run directory `/home/vimkim/.local/state/cubrid-code-review/pr-8905-0b8dffe63ee6/` and are not kept in this repository.

**[CBRD-28388] Run every enabled C/C++ unit test under ctest and make the tests report failures** by InChiJun.

- PR: https://github.com/CUBRID/cubrid/pull/8905
- Comparison: merge base `86811ab6d29691a9044dbf080a211d712034320d` → head `0b8dffe63ee6a43a9eb058364b953a4be7997e43`. The base branch `develop` was `5fd4f3a5a033370c2b7ac39aa7aecb279ec4239e` at the snapshot.
- Diff command: `git diff 86811ab6d29691a9044dbf080a211d712034320d 0b8dffe63ee6a43a9eb058364b953a4be7997e43`. The diff's sha256 is `b7f72e5d…941b`.
- Size: 29 files, +270/-124. Only `unit_tests/` and `docs/build.md` change; no engine source under `src/` changes.
- Snapshot taken 2026-12-03.

## Verdict

- **Verdict:** `changes-required`, with P3 items only. Nothing blocks the merge. The suggested GitHub event is `COMMENT`.
- **Follow-up review required:** no. The confirmed items are low-impact test-reliability issues, and every coverage row has a result.

The review checked three things: that the registrations are complete, that the registered tests really report failures, and that the CMake conditions are correct. All three hold:

- Every enabled module registers every executable it builds.
- All 15 newly registered tests pass in both debug and RelWithDebInfo (NDEBUG). In release, `test_resource_tracker` is Skipped by design (exit 77).
- An injected failure in `test_string_buffer` exits 1.

The most important problem: one test the PR newly registers, `test_log_prior_inflight`, fails intermittently when CPU is scarce. Because ctest now runs it, ctest can report a spurious failure.

## Confirmed findings

### F1 (P3): `test_log_prior_inflight`, newly registered, fails intermittently under CPU scarcity

- **Where:** `unit_tests/log_prior_inflight/test_inflight_ring.cpp:336`. The check is `err += check (hit.load () > 0, "the readers did hit something ...")`, and it fails in the case `"window ring, keep-up, 1 reader"` (`:372`). The registration is at `unit_tests/log_prior_inflight/CMakeLists.txt:51-52`.
- **Mechanism:** the verdict needs the single reader to observe a key while that key is inside a window one slot deep. Scheduling decides whether that happens. With few CPUs, the reader can make 0 hits, and the test then returns 1.
- **Probe and coordinator replay** (debug build at the pinned head):
  - Command: `taskset -c <c>,<c+1> build/debug/bin/test_log_prior_inflight`. It ran 20 times, as 10 concurrent instances in each of 2 batches, every instance pinned to its own CPU pair.
  - Host: 80-core, shared, load average about 20 before the runs. The load was much higher during the runs, because the uncapped readers of each instance added to it.
  - Result: 2 of 20 runs exit 1, with `window ring, keep-up, 1 reader: 0 hits ...` and then `FAILED: the readers did hit something`. The other 18 runs exit 0, with 1-reader hit counts from 10 to 1279.
  - Evidence: `evidence/lpi/run_1_4.out` and `evidence/lpi/run_1_8.out`.
  - The harness reviewer reproduced it independently, once in about 22 pinned runs.
  - Unpinned runs passed: `evidence/ctest-debug-head.log` and `evidence/ctest-release-head.log`.
- **Attribution:** the test code dates from CBRD-27048 (`68bf13886a`) and is unchanged here. This PR exposes the flakiness: it puts the test under `ctest`, where `-j` runs and CPU-limited containers (where `hardware_concurrency ()` reports the host's cores but the quota is small) produce exactly this condition.
- **Related cost:** the multi-reader cases start `hardware_concurrency ()` readers with no cap (`:357`), which is 80 threads on this host. The PR capped `test_lockfree cqueue` (8) and `test_memory_alloc` (24) for the same reason but not this test.
- **Fix direction:**
  - Make the hit requirement robust: let the reader keep scanning until it has a hit or the producer finishes, or relax the `hit > 0` requirement for the 1-reader keep-up case.
  - Cap the reader count the same way the cqueue and memory_alloc tests are capped.
  - Alternatively, defer registering this test to a follow-up.

### F2 (P3): `test_lockfree` accepts an unknown hashmap sub-option and exits 0 without running anything

- **Where:** `unit_tests/lockfree/test_main.cpp:68-91`. With `opt == 3` and an `argv[2]` that matches nothing, `do_functional` and `do_performance` both stay false.
- **Replay:** `build/debug/bin/test_lockfree hashmap bogus` exits 0 with no output (`evidence/lockfree-bogus.txt`).
- **Attribution:** the parser predates the PR. The three argument sets the PR registers (`cqueue`, `freelist`, `hashmap short`) are correct, so this is a latent false pass: a typo in a later edit to `add_test` would pass silently.
- **Fix direction:** return non-zero for an unrecognized mode or sub-option.

## Non-blocking suggestions (source-level, not reproduced as a defect)

- **S1. Exit status can wrap to 0.** `test_log_prior_inflight` `main` returns the sum of failed checks (`test_main.cpp:31`), so exactly 256, 512, … failures exit 0. The new `unit_tests/AGENTS.md:19` says "Count failures and return them", which spreads this pattern. The new tests themselves (monitor, resource_tracker, string_buffer) correctly return 1. Suggest the wording "return non-zero (for example 1)" and `return err != 0;`.
- **S2. `test_thread` `run ()` checks nothing** (`unit_tests/thread/test_manager.cpp:83-99`).
  - If `thread_create_worker_pool` or `create_daemon` returns NULL, `destroy_*` silently ignores it, and nothing confirms that the daemon looped.
  - The only verdicts are that `prepare` succeeded and that nothing crashed. In debug, the manager destructor's `m_available_entries_count == m_max_threads` assert does catch a leaked pool (`evidence/thread-null-probe.txt`).
  - Consider checking both pointers and that `dummy_exec::execute` ran.
- **S3. The `$CUBRID` wording in AGENTS.md is imprecise** (`unit_tests/AGENTS.md:37`).
  - With `$CUBRID` unset, both tests print "The root directory environment variable $CUBRID is not set."
  - "is invalid" appears only for a path that does not exist.
  - An existing empty directory is enough for `test_packing`.
  - `test_resource_tracker` needs only the `msg/` catalogs; with an empty directory it aborts in `er_init`.
  - The OOS tests pass `CUBRID` through `ENVIRONMENT` (`unit_tests/oos/CMakeLists.txt:105`). The new tests rely on the caller's environment instead. Either approach works; the doc should state the requirement exactly.
- **S4. memory_alloc leak checks are debug-only.** The `count_private_allocators` check and the resource-tracker check are compiled only into debug builds, so in release `test_memory_alloc` does not detect leaks. This follows from the debug-only counters and is correct, but AGENTS.md documents only the `test_resource_tracker` skip.
- **S5. Leftover `assert (false)`** in `unit_tests/object_factory/test_object_factory.cpp:46,54,62` contradicts the new "do not check with assert" rule. It is harmless, because each one follows `res = -1`.

## Safety facts and effects outside the diff

| Changed behavior | Safety fact | Evidence |
|---|---|---|
| `temp_extend` now treats its argument as the new total size | `extensible_block::extend_by` calls the allocator with `dim + additional` (`src/base/mem_block.hpp:371-374`) | L2 source; L4: the test passes, and an injected suffix corruption gives exit 1 (systems reviewer gdb probe) |
| After `stack` reset, `memmove` into a possibly overlapping block | No extension happens after a reset in the current test text: `temp_extend` is hit exactly 6 times, all in iteration 1 | L4 gdb hit count (systems reviewer). The hazard is latent and could only cause a false failure, never a false pass (C2 of the systems report) |
| `test_thread` uses the global manager | `initialize_thread_entries` calls `lf_initialize_transaction_systems` (`src/thread/thread_manager.cpp:397`). Teardown follows the order in `boot_sr.c:4005-4006` followed by `cubthread::finalize`. Nothing is destroyed twice. | L3 + L4 (debug and release runs exit 0) |
| `test_resource_tracker` calls `er_init` | `_er_log_debug` asserts that the error manager is initialized | L3 + L4 |
| `custom_assert` replaces `assert` | `std::abort ()` in every build (`unit_tests/common/test_debug.hpp`); no converted `assert` had side effects; the packing `=` → `==` fix is correct | L2-L3 |
| Release compile and run | RelWithDebInfo (`-DNDEBUG`): all 14 targets compile; 14 tests pass and 1 is Skipped | L4: `evidence/build-release.log`, `evidence/ctest-release-head.log` |
| Registration completeness | All 20 enabled modules register every executable they build. `add_test` comes after the platform `if` blocks, and the targets are unconditional. | L4 for the 13 configured modules (`CTestTestfile.cmake`); L2 for oos, system_catalog and 5 Catch2 modules |

Engine behavior is unchanged, because no file under `src/` changes. There is no effect on recovery, the log, pages or HA.

## Coverage and verification

See [Coverage table](#coverage-table) below.

Checks run by the coordinator at head `0b8dffe63ee6`:

| Check | Command | Result | Artifact |
|---|---|---|---|
| Debug configure and build, 13 modules | `cmake --preset debug_gcc -B <run>/build/debug -DUNIT_TEST_{MEMORY_ALLOC,STRING_BUFFER,LOCKFREE,LOG_PRIOR_INFLIGHT,THREAD,PACKING,OBJECT_FACTORY,RESOURCE_TRACKER,MONITOR,DOUBLE_WRITE_BUFFER,JSON_BUILDER,BESTSPACE_MAP,STREAM_SESSION}=ON`, then `cmake --build ... --target <14 test targets>` | exit 0 | `evidence/build.log` |
| Debug ctest of the 15 new tests | `CUBRID=<scratch> ctest --no-tests=error -j4 -R '^(...)$'` | 15/15 passed | `evidence/ctest-debug-head.log` |
| Release (RelWithDebInfo, NDEBUG) build | `cmake --preset release_gcc -B <run>/build/release <same options>` | exit 0 | `evidence/build-release.log` |
| Release ctest | same as debug | 14 passed, `test_resource_tracker` Skipped | `evidence/ctest-release-head.log` |
| F1 replay | 20 runs with 2-CPU pinning | 2 runs exit 1 | `evidence/lpi/` |
| F2 replay | `test_lockfree hashmap bogus` | exit 0 | `evidence/lockfree-bogus.txt` |
| S2 probe | gdb forces `dummy_pool` and `daemon` to NULL | debug: "successful" is printed, then the manager destructor assert aborts | `evidence/thread-null-probe.txt` |
| Static check | `cubrid-static-check <merge-base> <head>` | nothing to check (no `src/` C/C++ files changed) | `evidence/static-check.md` |

The scratch `$CUBRID` holds copies of `conf`, `msg`, `locales` and `timezones` from the develop debug_gcc install.

Not run:

- `oos`, `system_catalog`, and the five previously registered Catch2 modules. They are unchanged except for docs.
- The full-suite `ctest -j` timing.
- Windows. The PR's CMake changes are platform-independent.

## Dropped and rejected candidates

- **Systems reviewer (opus):**
  - C1 is reported as S2.
  - C2 (string_buffer overlap) is a latent hazard. It is unreachable today (proven at L4) and could only cause a false failure, so it was dropped as a defect.
  - C3 (`$CUBRID` dependency) is merged into S3.
- **Harness reviewer (sonnet):**
  - C1 became F1.
  - C2 became F2.
  - C3 became S1.
  - C4 became S3.
  - C5 became S5.
  - C6 (missing TIMEOUT on five Catch2 modules that were already registered) was dropped: it predates the PR, and the ctest default applies.
- **Disproven hypotheses:**
  - The test can pass falsely on a wrong-block affix check.
  - Teardown destroys the lock-free transaction systems twice.
  - The release `-Werror` build breaks (refuted by the release build).
  - The held-entry hashmap check is flaky: 0 of 50 runs failed (harness reviewer).

## Budget accounting

- Mode: bounded, with no hard cap enforced.
- Agents: 2 reviewers (opus systems, sonnet harness) plus the coordinator.
- Targets were about 40 tool calls per reviewer:
  - Systems used 58 tool calls (about 136k subagent tokens).
  - Harness used about 105 tool calls (about 234k subagent tokens).
  - Both exceeded the target, mainly on executed probes.
- Coordinator usage was not measured. Two builds ran in the background on the shared host.
- The roles Concurrency, Storage, Recovery and HA were marked not applicable, because the change is test- and doc-only.


## Head moved during review: delta to `10f9ff390099`

When the review was finishing, the PR head was `10f9ff390099a914146f0737bf08e526d692f0ca`, no longer `0b8dffe63ee6`. Two commits were added:

- **`1e7c96731e`** merges develop `5fd4f3a5a033` into the branch. The new merge base is `5fd4f3a5a033370c2b7ac39aa7aecb279ec4239e`.
- **`10f9ff3900`** adds `connection/` to the Catch2 row of the `unit_tests/AGENTS.md` table.

Delta review was source-only. No new build was made.

- **The PR's own diff is unchanged.** The two diffs below are identical except for the `connection/` table row and the CMake hunk offsets:
  - `git diff 5fd4f3a5a033 10f9ff390099`, the PR's own diff against the new merge base
  - `git diff 86811ab6d 0b8dffe63ee6`
- **`connection/` is registered.** The module came in from develop (CBRD-28270, #8740). It is enabled by `UNIT_TEST_CONNECTION` and registered with `add_test(NAME test_connection ...)` at `unit_tests/connection/CMakeLists.txt:50`. It uses Catch2 and sets no TIMEOUT, like the other Catch2 modules registered before this PR. The table row is accurate.
- **No line moved.** Every file cited in F1, F2 and S1-S5 is byte-identical at both heads, except `unit_tests/AGENTS.md`. Lines 19 and 37 of that file are unchanged. The cited line numbers therefore hold at `10f9ff390099`.

The findings and the verdict carry over to `10f9ff390099`. No further review is required for this delta.

## Coverage table

| Path group | Owner | Invariant | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| `unit_tests/CMakeLists.txt`, `*/CMakeLists.txt` (13 modules) | harness (sonnet) + coordinator | every built executable is registered with a TIMEOUT; `add_test` is reachable on all platforms; the option is declared | generated `CTestTestfile.cmake`, debug and release builds | pass | — |
| `unit_tests/lockfree/*` | harness + systems | registered modes select the functional tests; a failure exits non-zero; `custom_assert` is safe in threads | debug and release runs; bogus-argument replay | pass; F2 (pre-existing parser) | — |
| `unit_tests/log_prior_inflight/*` | harness + coordinator | a newly registered test is deterministic and reports failure | 20 pinned-run replay | F1 (flake), S1 | author decision |
| `unit_tests/memory_alloc/*` | systems + harness | `global_error` is kept; the NDEBUG guard; thread cap | source and runs | pass; S4 | — |
| `unit_tests/string_buffer/*` | systems | correct block checked; allocator size contract; `ERR` gives exit 1; `-Wformat-security` | gdb injection and hit count; release build | pass; latent hazard noted | — |
| `unit_tests/monitor/*` | systems | `new[]`/`delete[]` pairing; failure count gives exit 1 | source and runs | pass | — |
| `unit_tests/resource_tracker/*` | systems + harness | `er_init` required; SKIP 77 in release | runs (debug pass, release Skipped) | pass; S3 | — |
| `unit_tests/thread/*` | systems | global manager init and teardown order | source, runs, gdb probe | pass; S2 | — |
| `unit_tests/packing/*` | systems + harness | `custom_assert`; `=`→`==`; buffer initialized | source and runs | pass | — |
| `unit_tests/AGENTS.md`, `docs/build.md` | harness | docs match CMake | source | pass; S1/S3 wording | — |
| bestspace_map, double_write_buffer, json_builder, stream_session, object_factory (CMake only) | harness + coordinator | registration | ctest runs | pass | — |

### Shared challenge question

The question: does a failing check exit non-zero in both debug and release? Both reviewers answered independently.

- **Systems (opus):** yes for string_buffer, monitor, memory_alloc and packing. resource_tracker skips in release. thread has no verdict in `run ()`.
- **Harness (sonnet):** found no registered test where a failed verdict exits 0. It flagged the parser typo (F2), the wraparound (S1), and the debug-only leak checks (S4).
- **Agreement:** both agree on the substantive answer.

### Not applicable

Concurrency, Storage/perf, Recovery and HA do not apply. No file under `src/` changes, and nothing touches log records, pages, locks or replication.

### Not covered

- Unconfigured modules (oos, system_catalog, btree_sort_merge, log_recovery, radix_sort, scope_exit, worker_pool_elastic) were checked by source only. The PR changes only their docs.
- Windows builds were not checked.
- The full-suite `ctest -j` wall time was not measured.
