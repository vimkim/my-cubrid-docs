# Coverage: CUBRID/cubrid#9305 review, attempt 3 (head `b88ecd4737`)

Comparison: `git diff 3d41155f12ea968a2e2ff547ff21ad1d1be7dd56 b88ecd4737945afbd3b23f0eeaced6abb90e851a`. Main report: [code-review-attempt3.md](code-review-attempt3.md).

| Path / invariant | Primary reviewer | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `src/base/alloc_error.hpp`: `catch_alloc_error` result, catch order, pass-through, caller location | Systems (opus) | Catch2 12 cases (debug and release), source | pass | none |
| `src/base/alloc_error.hpp`: `new_nothrow` and the `memory_wrapper` macro and allocator pairing | Systems; Backup (second look) | preprocessor output, source | pass; F1 (P3, logs the header location) | optional fix of F1 |
| `src/base/fault_injection.{c,h}` (100103, 200005) | Systems | source; both replays fired | pass | none |
| `unit_tests/alloc_error/*`, `unit_tests/CMakeLists.txt`, `unit_tests/AGENTS.md`, `{cs,sa,cubrid}/CMakeLists.txt` | Systems | manual build and run; debug build | pass | none |
| `src/AGENTS.md` guidance | Coordinator | read; matches the CUBRID.md exception policy | pass | none |
| `file_manager.c` tracker walk: page fixes on the new error returns (**shared question**) | Systems (opus) + Concurrency (sonnet), independently | both at level 3; coordinator FI 200005 replay at level 5 | pass | none |
| `file_manager.c` `-c`: no deletion from a partial set; no WAL or sysop before the error | Concurrency | source plus replay | pass | none |
| `file_manager.c` `file_is_valid_heap_file` treating `S_ERROR` as invalid | Concurrency, Systems | source (2) | PRE-1, older defect | note in CBRD-29116 |
| `network_interface_sr.cpp` reply layout and error ordering; client `network_interface_cl.c` / `network_cl.c` | Concurrency | source plus replay (error text reaches stderr) | pass; N1 (version skew) | optional zero-init |
| `util_cs.c` `cleanfiledb` exit paths, SA_MODE | Concurrency | source plus replay (exit 1) | pass; N2 (wording) | none |
| `file_io_backup.c` `fileio_start_backup_thread`: creation-failure rollback, no reader started, caller cleanup | Backup (opus) | actor schedule (3); coordinator FI 100103 replay (5) | pass; N3 (complexity) | optional refactor |
| `file_io_backup.c` task ownership after push; push failure | Backup | source (2) | PRE-3, older defect (CBRD-29121) | none |
| TDE keys volume error ignored (orphan header) | Backup | source plus the replay log order | PRE-2, older defect (CBRD-29131) | none |
| `file_io_backup.c` `fileio_restore_volume` map insert and `goto error` | Systems + Backup | source (3); compiles | pass, not executed | none (no FI hook) |
| HA: log records, replication, protocol consumers | Backup | source (2) | not applicable | none |
| Performance: backup start path | Backup | source (2) | negligible (one small `malloc` per volume) | none |
| Linked TC PRs (#5170, #5916) | Coordinator | `cubrid-tc-rules-check` PASS; 0 files | no TC change needed | keep open until the final merge handoff |

Not applicable: recovery and undo/redo. The change adds no log record and does not change any recovery path. The `-c` delete phase is unchanged and runs only after a walk that succeeds.

Missing independent checks: none for the shared question. The backup-cleanup question had a single owner (Backup); the coordinator's runtime replay serves as the second check.
