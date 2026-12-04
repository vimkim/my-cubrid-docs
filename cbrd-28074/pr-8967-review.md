# Code review: CUBRID/cubrid#8967 (CBRD-28074) and TC PRs #4745, #5474

**Goal:** review the fix that keeps a parallel heap scan's `oos time` within the scan's `time` in SQL trace, at the pinned head, and the linked TC PRs.

**Main result:** no confirmed defect. The clamp runs only after the leader's last `next ()` for each scan opening and partition. It never falls inside a delta window, and every later merge keeps `oos <= scan`. The new unit test builds and passes. Both TC PRs carry no change, which is justified: CTP masks trace numbers, so no SQL answer file can see this fix.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. Confirmed findings: 0 (P0 0, P1 0, P2 0, P3 0).
- **Follow-up review required:** no. Two non-blocking notes (N-1, N-2) and one pre-existing build break of the base (N-3) are listed below. None of them blocks this PR.

## Pinned scope

| Item | Value |
|---|---|
| Engine PR | [CUBRID/cubrid#8967](https://github.com/CUBRID/cubrid/pull/8967), author vimkim, head branch `CBRD-28074`, draft |
| base (develop) | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` |
| head | `6fee3dfbf6f5f1e11642e4d9309a34fbde35b765` |
| merge base | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` |
| Comparison | `git diff a76b0c0f689b3148eb70d63901817872bfbdd3ce 6fee3dfbf6f5f1e11642e4d9309a34fbde35b765` (patch sha256 `342b7332…92757d40`) |
| Changed paths | `src/query/parallel/px_scan/px_scan_trace_handler.cpp` (+3), `src/query/scan_manager.c` (+16), `src/query/scan_manager.h` (+1), `unit_tests/oos/CMakeLists.txt` (+5/−1), `unit_tests/oos/test_oos_read_time_bound.cpp` (+129, new) |
| TC PRs | [cubrid-testcases#4745](https://github.com/CUBRID/cubrid-testcases/pull/4745) `517e5469e86c97920af0a962bee410fbca51d047` (0 files); [cubrid-testcases-private-ex#5474](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5474) `5900d9fc77ee0fc43383e0a210c96283569ff4f0` (0 files) |
| Specification | [CBRD-28074](https://jira.cubrid.org/browse/CBRD-28074); [analysis](analysis.md) |
| Snapshot | 2026-12-04 21:49 KST; base and head rechecked unchanged before publication |

## What changed and why it is safe

`scan_bound_oos_read_time ()` ([`scan_manager.c:11362-11368`](https://github.com/CUBRID/cubrid/blob/6fee3dfbf6f5f1e11642e4d9309a34fbde35b765/src/query/scan_manager.c#L11362-L11368)) lowers `oos_reads.elapsed` to `elapsed_scan` when it is larger. It is called right after the workers' longest OOS time is added:

- at the scan level, in `trace_handler::merge_stats ()` ([`px_scan_trace_handler.cpp:153-155`](https://github.com/CUBRID/cubrid/blob/6fee3dfbf6f5f1e11642e4d9309a34fbde35b765/src/query/parallel/px_scan/px_scan_trace_handler.cpp#L153-L155));
- at the partition level, in `accumulative_trace_storage::set_last_partition_stats ()` ([`px_scan_trace_handler.cpp:337-338`](https://github.com/CUBRID/cubrid/blob/6fee3dfbf6f5f1e11642e4d9309a34fbde35b765/src/query/parallel/px_scan/px_scan_trace_handler.cpp#L337-L338)).

Safety facts, each checked independently by two seats (coordinator and a challenge reviewer on a different model):

| ID | Safety fact | Evidence | Level |
|---|---|---|---|
| S-A | The leader's `elapsed_scan` is complete when the clamp runs. | `manager::merge_stats ()` has three kinds of caller: rewind (`scan_reset_scan_block_parallel_*`), close (`scan_close_parallel_*`), and `manager::end ()` from `scan_end_parallel_*`. Each runs after `wait_for_workers ()` and outside the timed window of `scan_next_scan_local ()` ([`scan_manager.c:5650-5780`](https://github.com/CUBRID/cubrid/blob/6fee3dfbf6f5f1e11642e4d9309a34fbde35b765/src/query/scan_manager.c#L5650-L5780)). `set_last_partition_stats ()` runs at `query_executor.c:16920/16928`, after `scan_end_scan`/`scan_close_scan` of the partition; the no-close `fast_switch` applies only to a serial `S_INDX_SCAN` ([`query_executor.c:13117-13122`](https://github.com/CUBRID/cubrid/blob/6fee3dfbf6f5f1e11642e4d9309a34fbde35b765/src/query/query_executor.c#L13117-L13122)). | 3 |
| S-B | The clamp never lowers a value between a delta's `since` and `now`. | Deltas read `thread_p->oos_read_stats` (never clamped) or `SCAN_STATS` snapshots that span one `next ()` or one serial batch stretch (`scan_manager.c:5668-5776`, `query_executor.c:18474-18508`). S-A puts the clamp outside both. | 3 |
| S-C | No later merge raises `oos` above the scan time again. | `xasl_merge_stats ()` takes the max of both `elapsed_scan` and `oos.elapsed` ([`xasl_iteration.cpp:89-123`](https://github.com/CUBRID/cubrid/blob/6fee3dfbf6f5f1e11642e4d9309a34fbde35b765/src/xasl/xasl_iteration.cpp#L89-L123)), which keeps `max(oos) <= max(scan)`. A re-opened scan adds to both totals and is clamped again against the cumulative scan time. | 3 |
| S-D | The bound matches the printed value for the ticket's scan. | Printed `time` is `TO_MSEC (elapsed_scan) - TO_MSEC (bitmap_heap_time)` (`scan_manager.c:11388, 11640`). `bitmap_heap_time` is 0 for a heap scan, and `TO_MSEC` is monotone on normalized timevals. | 3 |
| S-E | The helper is correct for the timeval edge cases. | Unit test, 5/5 pass: clamp, keep, equal, seconds before microseconds, zero (`ctest -R '^test_oos_read_time_bound$'`, exit 0). | 4 |

Effects outside the diff: OOS `fetch`/`ioread`, serial scans, and the `mergeable list`/`buildvalue` gathers are unchanged in value. For those gathers the leader waits inside its scan, so the clamp does nothing. Parallel index and list scans share the same `trace_handler` and get the same bound. When trace is off, `elapsed_scan` is 0 and the clamp zeroes `oos.elapsed`, but nothing prints it.

Storage I/O, recovery/WAL/vacuum, and HA do not apply: the change touches only server-local trace statistics. It changes no page, log record, lock, protocol, or disk format.

## Confirmed findings

None.

## Non-blocking notes

- **N-1 (pre-existing, outside the ticket's scope).** For an index scan that reads the heap through a bitmap, OOS reads in the heap step go to `m_scan_fixes.oos_reads` ([`px_scan_task.cpp:585-590`](https://github.com/CUBRID/cubrid/blob/6fee3dfbf6f5f1e11642e4d9309a34fbde35b765/src/query/parallel/px_scan/px_scan_task.cpp#L585-L590)). They are printed on the index line, whose `time` excludes `bitmap_heap_time`. So `oos time` can still exceed that line's `time`, serial or parallel. The clamp bounds against `elapsed_scan`, not `elapsed_scan - bitmap_heap_time`. The ticket covers only the row-by-row heap scan, and the JIRA description notes that index scans do not use row-by-row gather. Source-only (level 3), not reproduced. If wanted, a follow-up can decide whether the OOS part of a bitmap scan belongs to the index line or to the heap line.
- **N-2 (test scope).** The unit test checks the helper only. No automated test checks the two call sites, because CTP masks trace digits and the rulebook keeps time checks out of functional TCs. The author's manual before/after repro covers the call sites (`analysis.md`). It was not replayed in this review.
- **N-3 (pre-existing build break of the base, unrelated).** With `UNIT_TEST_OOS=ON`, `unit_tests/oos/test_oos_real_vacuum_server.cpp:1048,1096,1431` and `test_oos_vacuum_server.cpp:1243` call `heap_alloc_new_pages ()` with too few arguments (`heap_file.h:886`), so `just configure-build` fails. The PR changes neither file nor that function.

## TC review

- `cubrid-tc-rules-check --repo <cubrid-testcases checkout> --pr 8967 --base origin/develop --fetch`:

  ```
  cubrid-tc-rules-check origin/tc/pr-8967 (517e5469e8) vs origin/develop (merge-base 8cb80a6046)
  PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
  Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
  exit=0
  ```

- Same checker on the `cubrid-testcases-private-ex` checkout:

  ```
  cubrid-tc-rules-check origin/tc/pr-8967 (5900d9fc77) vs origin/develop (merge-base c639862082)
  sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
  PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
  Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
  exit=0
  ```

  The warning is expected: that repository holds shell TCs and has no SQL rulebook.

- Rulebooks read on `origin/tc/pr-8967`: `AGENTS.md`, `sql/AGENTS.md`, `sql/rules/test-perspectives.md`, `sql/rules/writing-rules.md`; `AGENTS.md`, `shell/AGENTS.md`, `shell/rules/test-perspectives.md`, `shell/rules/writing-rules.md`.
- Judgment: both TC branches equal their initialization commits, with no diff to `develop`. There are no labels, Coverage lines, placements, or answer files to judge.
  - No TC change is required. The fix changes only numbers that CTP masks as `?` in `show trace` (sql test-perspectives, "Check a plan or a trace by its lines and their shape, not by a number in it").
  - The shell rulebook puts elapsed-time checks in `shell_perf`, not in functional shell TCs.
  - The PR reports that the existing trace TCs `cbrd_28011` and `cbrd_26722_list` pass locally.
- The repository rulebook says to close a Draft TC PR that carries no change. The user's personal CUBRID policy overrides it: such TC PRs stay open until the final `/cubrid-pr-merge` handoff. This is not a finding.

## Checks run

Coverage by path and invariant: [pr-8967-review-coverage.md](pr-8967-review-coverage.md). The `evidence/` artifacts below are kept in the reviewer's local run directory; their decisive output is quoted in this report.


| Check | Command | Result | Artifact |
|---|---|---|---|
| Build (debug_gcc, full) | `direnv exec . just configure-build` | Failed only in base-only OOS vacuum unit tests (N-3); `scan_manager.c` (sa, server) and `px_scan_trace_handler.cpp` compiled; `libcubrid.so` linked | `evidence/configure-build.log` |
| Build of the new test | `cmake --build build_preset_debug_gcc --target test_oos_read_time_bound` | exit 0 | `evidence/build-target-read-time-bound.txt` |
| Unit test | `ctest -R '^test_oos_read_time_bound$' -V` | 5/5 pass, exit 0 | `evidence/ctest-read-time-bound.txt` |
| Static check | `cubrid-static-check a76b0c0f68 6fee3dfbf6` | Nothing new (cppcheck, clang-tidy, CPD, lizard). cppcheck could not parse `px_scan_trace_handler.cpp` at base or head (coverage limit) | `evidence/static-check.md` |
| TC rules | `cubrid-tc-rules-check … --pr 8967 --fetch` (both repos) | exit 0, 0 TC files | `evidence/tc-rules-check-*.txt` |
| Runtime trace repro | not run | — | author's repro in `analysis.md` |

## Unverified risks and dropped candidates

- Unverified risks: none material. N-1 is pre-existing and source-only.
- Dropped by the challenge seat (5), all disproven by source:
  - a clamp inside a timed delta window;
  - a leader `next ()` after the merge;
  - `xasl_merge_stats` raising `oos` again;
  - `scan_next_parallel_*` merging by itself;
  - timeval normalization UB.
- Its open question about `fast_switch` for parallel index scans was closed by the coordinator: `qexec_can_switch_index_partition ()` requires `S_INDX_SCAN`.
- The challenge seat also raised "trace off zeroes `oos.elapsed`". This is informational and not printed, so it was dropped.

## Budget

Bounded mode with no hard cap. Two agents ran: the coordinator (claude-opus-5-5) and one independent challenge seat (sonnet; 31 tool calls, about 135k subagent tokens, as reported by the harness). There were no retries. Coordinator usage was not measured. Five-role coverage was combined into these two seats because the change is 20 lines of engine code in one trace-statistics path. Storage, Recovery, and HA are not applicable for the reasons given above.
