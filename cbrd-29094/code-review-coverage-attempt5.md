# Coverage: CUBRID/cubrid#9305 review, attempt 5 (head `aba82601a7`)

Comparison: full PR `git diff 3d41155f12ea968a2e2ff547ff21ad1d1be7dd56 aba82601a7cab2701617eacf9971b6a6570d0111` and incremental delta `git diff 3f035fc20bd2f15c207fa9791f636fac5541fdee aba82601a7cab2701617eacf9971b6a6570d0111`. Main report: [code-review-attempt5.md](code-review-attempt5.md).

| Path / invariant | Reviewer / provenance | Evidence at `aba82601a7` | Result | Remaining action |
|---|---|---|---|---|
| `src/communication/network_interface_cl.c`: `file_dump_file_list` `memset (reply, 0, OR_ALIGNED_BUF_SIZE (a_reply))` | Coordinator (delta) | Source & `OR_ALIGNED_BUF_*` macro check, SA & CS `-Werror` debug/release syntax check, `codestyle.sh` | **pass** (prior `N1` resolved) | none |
| `src/storage/file_io_backup.c`: `fileio_create_backup_read_tasks` extraction & `fileio_start_backup_thread` rollback | Coordinator (delta); Backup (attempt 3) | Source equivalence check, `SERVER_MODE` preprocessor check (`:2084`), SA & SERVER `-Werror` debug/release syntax check, `codestyle.sh`, `cubrid-static-check` (CCN 4→6, exit 0); FI 100103 replay carried from attempt 3 | **pass** (prior `N3` resolved) | none |
| `src/base/alloc_error.hpp` & `unit_tests/alloc_error/{CMakeLists.txt,test_alloc_error.cpp,test_main.cpp}`: `2008 Search Solution` line removal | Coordinator (delta); Systems (attempt 3/4) | Diff inspection, `test_alloc_error` debug + `-O2 -DNDEBUG` (13 cases, 45 assertions), `codestyle.sh`, GitHub `license` CI pass | **pass** (prior `N4` resolved) | none |
| `src/AGENTS.md`, `unit_tests/AGENTS.md`, `unit_tests/CMakeLists.txt`, `{cs,sa,cubrid}/CMakeLists.txt`, `src/base/fault_injection.{c,h}` | Carried from attempt 3/4 | Unchanged since `3f035fc20b`; `git merge-tree` against `origin/develop` clean (`exit=0`) | **pass** | none |
| `src/storage/file_manager.c`, `src/communication/network_interface_sr.cpp`, `src/executables/util_cs.c`, `fileio_restore_volume` | Carried from attempt 3/4 | Unchanged since `b88ecd4737`; `cubrid-static-check` at `aba82601a7` (`exit=0`); FI 200005 replay carried from attempt 3 | **pass**; `N2` wording, `PRE-1`–`PRE-3` tracked | note `S_ERROR` in CBRD-29116 |
| Recovery / undo-redo and HA | Carried from attempt 3/4 | Unchanged since `b88ecd4737`; no log records, replication items, or HA consumers touched | **not applicable** | none |
| Linked TC PRs (`#5170`, `#5916`) | Coordinator at `aba82601a7` | `cubrid-tc-rules-check` PASS (`exit=0`), 0 changed files in both PRs | **pass** (no TC change needed) | keep open until `/cubrid-pr-merge` |
