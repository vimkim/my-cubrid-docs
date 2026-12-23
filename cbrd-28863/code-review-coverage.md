# Review coverage: CUBRID/cubrid#9447 at `837e2d64e4`

This table supports [code-review.md](code-review.md). "Systems" covered C++ correctness, concurrency, storage and performance. "Recovery" covered recovery, stand-alone mode and HA. The coordinator ran every build and database probe.

| Path or invariant | Owner | Evidence | Result |
| --- | --- | --- | --- |
| `src/query/vacuum_block_data_queue.hpp` | Systems; replay by coordinator | Source, stress program, sanitizers, two mutants | No defect |
| `src/query/vacuum.c`: producer, stopped state, notices | Systems and Recovery | Source, server probe, ctest | No defect |
| `src/query/vacuum.c`: finalize, `xvacuum`, boot recovery | Recovery | Source, restart probes | CR-1, N-1; PRE-1 is older |
| `src/query/vacuum.h` | Systems | Source; test hooks only under `CUBRID_UNIT_TEST_ENABLED` | No defect |
| `src/transaction/log_append.cpp` | Recovery and Systems | Source, debug run in the stopped state | No defect |
| `src/base/error_code.h`, `msg/en_US.utf8`, `msg/ko_KR.utf8` | Systems and coordinator | Codes, IDs and arguments compared; both messages seen in a server log | No defect; wording in CR-1 |
| `unit_tests/oos/CMakeLists.txt` | Coordinator | Configured and run | No defect |
| `unit_tests/oos/test_vacuum_block_data_queue.cpp` | Systems and coordinator | Run | No defect |
| `unit_tests/oos/test_vacuum_block_handoff_server.cpp` | Recovery and coordinator | Run in two languages | CR-2 |
| Unchanged readers and writers of the log header fields | Recovery | `log_recovery.c`, `log_page_buffer.c`, `log_manager.c`, `log_writer.c`, `boot_sr.c` traced | No defect |
| HA replication and log format | Recovery | Source | Not affected |

Shared question for both reviewers, answered independently: can any path lose a refused or overflowed block? Both answered no for a running server. Recovery added the two exceptions CR-1 and PRE-1; Systems found PRE-1 on its own.

Not covered: a real out-of-memory condition, backup and restore during a stop, performance measurement, and a release build of the exact pinned commit.
