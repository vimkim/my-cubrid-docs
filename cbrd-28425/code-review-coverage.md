# Coverage of the review of CUBRID/cubrid#9648

Head `33bd87bace54230f40458a06023f4d6a6715674b`, merge base `7f1767eed26263371890d4f2281150834dc70d08`. Findings are in the [report](code-review.md).

| Path | Reviewer | What had to hold | Evidence | Result |
|---|---|---|---|---|
| `cubrid/CMakeLists.txt`, `sa/CMakeLists.txt` | Systems | No other target lists the deleted file | Source, builds | Pass |
| `src/transaction/wait_for_graph.c`, `wait_for_graph.h` | Systems | Never compiled, no reference left | Source, builds | Pass |
| `src/transaction/lock_manager.c` | Systems and concurrency | Deadlock detection unchanged | Source, builds | Pass |
| `src/transaction/log_tran_table.c` | Systems and concurrency | Error and shutdown paths unchanged | Source, builds | Pass |
| `src/thread/critical_section.h`, `critical_section.c` | Both (shared question) | Every use of an index behaves as before | Source, two server runs per build | **R-1** |
| `src/storage/system_catalog.h` | Both | No definition or caller | Source, link | Pass |
| `src/transaction/AGENTS.md` | Storage, recovery, HA | Text matches the code | Source | Pass |
| `unit_tests/resource_tracker/test_restrack_main.cpp` | Systems | Test is correct and passes | Source, `ctest` in debug | Pass |

| Domain | Result |
|---|---|
| Recovery | Not applicable. No log record or disk structure holds a critical section index or a removed symbol. |
| HA and protocol compatibility | Not applicable. No replication item or request carries the index. |
| Storage and performance | No page, record, I/O or locking path changes. |
| Concurrency | Lock identity, order and ownership do not depend on the number. `WFG` was never entered. |

Not executed: the demote and promote paths of R-1, and a release server.
