# Coverage — CUBRID/cubrid#8963 @ 179ecf35a19b2ee9cdfc90eee8f3d83e6928879b

| Path / invariant | Primary | Second (shared question) | Evidence | Result | Remaining action |
| --- | --- | --- | --- | --- | --- |
| `src/storage/storage_common.h` (new `SPACEDB_OOS_FILE`; renumbering of SYSTEM, TEMP and TOTAL) | R1 systems (opus) | R2 storage (sonnet) | Source grep for every enum user (S3, S6); unit test `OosCategorySitsBetweenHeapAndSystem` | Safe | none |
| `src/storage/file_manager.c` `file_tracker_item_spacedb` (FILE_OOS -> OOS) and the `file_spacedb` total | R2 | R1 | FILE_OOS is never temp (S5, Inv. B); total loop (S4, Inv. C); `OosFileIsCountedUnderOosNotHeap` PASS; replay output, where `-` equals the row sums | Safe | none |
| `src/executables/util_cs.c` labels and `static_assert` | R1 | — | C++ compile in `sa/` and `cs/` (S1); formatter run (S2); build; `cbrd_27350` checks 1 and 8-12 | Safe | none |
| `or_pack_spacedb`, `or_unpack_spacedb`, `netcl_spacedb` and `netsr_spacedb` (unchanged code; the count grows) | R1 | R2 | `PackUnpackKeepsEveryFileCategory` PASS; `cbrd_27350` check 13 (`-S` equals `-C`); `release_string.c` rules (S7) | Safe within the same build. Unreleased mixed builds misparse (M2, P3). | none |
| `unit_tests/oos/CMakeLists.txt` and `test_oos_spacedb.cpp` | R1 | — | ctest 3/3 PASS; AGENTS.md conventions checked | Pass | style notes only |
| SHARED QUESTION: consumers of the enum order, the count or the `spacedb -p` row layout | R1 | R2 | Engine, cm_common, cubridmanager (pinned fetch), cubridtray, both CI TC repos | One break: `cbrd_20644` (F1, reproduced). CM drops the row (M1). | Fix the TC (F1) |
| TC `issue_11161_volume` answers (private-ex) | coordinator | R2 | Focused run 7/7 OK | Pass | Explain the change in the TC PR (F3) |
| TC `cbrd_27350` (new) | coordinator | — | Focused run 15/15 OK; manual rulebook review | Pass, with rulebook breaches F2 and F3 | Fix F2 and F3 |
| TC `cbrd_20644` (existing, unchanged) | coordinator | R1 + R2 (source) | Focused run 4/15 NOK; SA replay output | **Breaks (F1)** | Update on `tc/pr-8963` |
| cubrid-testcases (SQL) `tc/pr-8963` | coordinator | R2 | Checker: 0 files; grep found no consumer | No change needed | Keep the TC PR open until `/cubrid-pr-merge` |
| cubrid-testcases-private | R2 | coordinator | Full `git grep` of `origin/develop` `b34c97215c` (R2 addendum): one `spacedb -p` caller (`longcase/.../issue_9576`), output not parsed | Safe | none |
| Concurrency, recovery, HA | n/a | — | Read-only report: no log, latch or replication change (the read latch in `file_tracker_item_spacedb` is unchanged) | Not applicable | none |
| Release build | — | — | not run | Gap | Rulebook requires a release-build TC run (F3) |
