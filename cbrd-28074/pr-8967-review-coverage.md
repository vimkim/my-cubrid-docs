# Coverage: CUBRID/cubrid#8967 at 6fee3dfbf6f5f1e11642e4d9309a34fbde35b765

| Path / invariant | Primary owner | Second check | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/query/scan_manager.c` `scan_bound_oos_read_time ()` (new): min of two normalized timevals, page counts untouched | Coordinator (Systems) | Challenge seat (sonnet) Q5 | Source; `perfmon_update_min_timeval` `perf_monitor.h:1592`; unit test 5/5 pass (`evidence/ctest-read-time-bound.txt`) | Clear (level 4) | none |
| `src/query/scan_manager.h` declaration, SA/CS/server compile | Coordinator (Systems) | Challenge Q5 | `debug_gcc` build compiled `scan_manager.c` for `cubridsa` and `cubrid`; linked `libcubrid.so` and `test_oos_read_time_bound` (`evidence/configure-build.log`, `evidence/build-target-read-time-bound.txt`) | Clear (level 4) | none |
| `px_scan_trace_handler.cpp` `trace_handler::merge_stats ()` clamp: leader `elapsed_scan` complete at clamp time (safety fact A) | Coordinator (Concurrency) | Challenge Q1 (shared question) | All `manager::merge_stats ()` callers are rewind/end/close paths after `wait_for_workers ()`, outside the `scan_next_scan_local ()` timed window (`px_scan.cpp:108..1304, 2190-2212`; `scan_manager.c:5650-5780`) | Holds (level 3), both seats agree independently | none |
| `px_scan_trace_handler.cpp` `set_last_partition_stats ()` clamp: partition `elapsed_scan` complete (safety fact A, partition) | Coordinator | Challenge Q1 | Callers `query_executor.c:16920/16928` after `scan_end_scan`/`scan_close_scan`; `fast_switch` only for serial `S_INDX_SCAN` (`query_executor.c:13117-13122`) | Holds (level 3) | none |
| Clamp never lies inside a `since`..`now` delta window (safety fact B) | Coordinator | Challenge Q2 | Deltas use `thread_p->oos_read_stats` or per-`next ()` / batch snapshots only | Holds (level 3) | none |
| Downstream consumers keep `oos <= scan` (`xasl_merge_stats`, `accumulative_trace_storage::add_stats`, text/JSON printers, `query_dump.c` partition print) | Coordinator | Challenge Q3 | max/max merge in `xasl_iteration.cpp:89-123`; printers `scan_manager.c:11526, 11753` | Holds (level 3) | none |
| Printed `time` = `elapsed_scan - bitmap_heap_time` vs clamp bound `elapsed_scan` | Coordinator | Challenge Q4 | `scan_manager.c:11388, 11640`; bitmap OOS goes to `m_scan_fixes.oos_reads` (`px_scan_task.cpp:585-590`) | Ticket case (heap scan, `bitmap_heap_time == 0`) holds; bitmap-heap index scans remain a pre-existing gap (N-1) | optional follow-up, non-blocking |
| `unit_tests/oos/CMakeLists.txt`, `test_oos_read_time_bound.cpp` | Coordinator | Challenge Q5 | ctest exit 0 | Clear (level 4) | none |
| Storage / I/O / performance | Coordinator | — | Change adds one O(1) timeval compare per merge; no page, I/O, or lock change | Not applicable | none |
| Recovery / WAL / vacuum | Coordinator | — | No log record, page, or recovery path touched; trace statistics only | Not applicable | none |
| HA / replication / compatibility | Coordinator | — | Trace output is server-local text/JSON; no log, protocol, or disk format change | Not applicable | none |
| TC PRs cubrid-testcases#4745, cubrid-testcases-private-ex#5474 | Coordinator | — | 0 changed files; `cubrid-tc-rules-check` exit 0 on both (`evidence/tc-rules-check-*.txt`); rulebooks read on `origin/tc/pr-8967` | No TC change; justified (CTP masks trace digits; time checks are out of scope for functional TCs) | none |

Shared challenge question: "Is the leader's `elapsed_scan` complete at each clamp call, and can the clamp break any delta or later merge?" Owners: coordinator (claude-opus-5-5) and challenge seat (sonnet). Both concluded independently that it holds; the challenge seat's report is in `reviewer-challenge/report.md`.

Coverage limits:

- No runtime reproduction of the parallel-trace scenario was run in this review. The author's before/after manual repro is in the PR body and `my-cubrid-docs/cbrd-28074/analysis.md`; it was not replayed.
- cppcheck could not parse `px_scan_trace_handler.cpp` at either base or head (`evidence/static-check.md`).
- The full `just configure-build` failed at base-only code: `unit_tests/oos/test_oos_real_vacuum_server.cpp` and `test_oos_vacuum_server.cpp` call `heap_alloc_new_pages ()` with too few arguments. The PR does not touch either file or that function. The new test target was built on its own.
