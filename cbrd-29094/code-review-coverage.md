# Coverage: CUBRID/cubrid#9305 at bace2190b64c812226f913d4478b1c5ca166f646

| Path / invariant | Primary reviewer (model) | Invariant checked | Evidence (level) | Result | Remaining action |
|---|---|---|---|---|---|
| `src/base/alloc_error.hpp` | systems (opus) | `new_nothrow`/`catch_alloc_error` semantics across SERVER/SA/CS/ASan, debug/release; include order; exception pass-through; caller location; ER -3 vararg width | unit test -O0/-O2/ASan, include-order probe (4); `memory_wrapper.cpp`, `error_manager.c` (2) | cleared; M5 nit | none |
| `src/base/fault_injection.{c,h}` | systems | unique IDs, lookup order, compiled out in release | `tu_compile.txt` (4), source (2) | cleared; M7 coverage gap | none |
| `{cs,cubrid,sa}/CMakeLists.txt` | systems | header listed in all three libraries | diff (2) | cleared | none |
| `unit_tests/CMakeLists.txt`, `unit_tests/alloc_error/*` | systems, coordinator replay | off by default; builds; exercises every claimed path; not flaky | coordinator build and run at -O0/-O2 (4), ASan (4) | pass, 41/12 | none |
| `src/AGENTS.md`, `unit_tests/AGENTS.md` | coordinator, systems | guidance matches helper behavior | source (2) | consistent | none |
| `file_io_backup.c` `fileio_start_backup_thread` | backup (opus), systems (opus) | early-return cleanup, no reader started, LOG_CS not held, allocator pairing, lambda equivalence, push ordering | source (3), allocation probes (4) | cleared; M1, M4 | M1 as a separate issue |
| `file_io_backup.c` `fileio_restore_volume` | backup, systems | strong guarantee of the insert; `goto error` matches neighboring exits | library probe (4), source (3) | cleared; runtime not exercised | none |
| `file_manager.c` tracker walk | filetracker (sonnet), systems | `page_fhead` unfixed once; `file_tracker_map` unfixes and propagates; no deletion after error; latch order; SA parity | source (3) | cleared; M2, M3, M7 | none |
| Shared Q1: backup early-error caller cleanup | backup (opus) + systems (opus), independent | callers, LOG_CS, flags, pool, later backups | source (3) | both: clean, except old keys-file swallow (M1) | model diversity reduced (same model) |
| HA | backup | no log, protocol or format change | source (3) | not applicable | none |
| TC PRs `tc/pr-9305` (cubrid-testcases#5170, private-ex#5916) | coordinator | rulebook; changed files | `cubrid-tc-rules-check` PASS (4) | 0 changed files | none |

Not covered: runtime fault-injection replay, restore OOM path at runtime, MSVC/Windows, UBSan.
