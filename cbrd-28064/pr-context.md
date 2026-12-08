# CBRD-28064 PR Context

- **JIRA**: https://jira.cubrid.org/browse/CBRD-28064
- **Branch**: `CBRD-28064` (fork `vimkim`, base `origin/develop` `e228a2a9d0`)
- **Commit**: `576206120b` (`[CBRD-28064] Reuse OOS read buffers and reduce per-value read cost`)
- **Changed Files**:
  - `src/query/heap_attrinfo.h`
  - `src/storage/heap_file.h`
  - `src/storage/heap_file.c`
  - `src/storage/heap_oos.hpp`
  - `src/storage/heap_oos.cpp`
  - `src/storage/heap_oos_value_ref.hpp`
  - `src/storage/oos_file.cpp`
  - `unit_tests/oos/sql/test_oos_sql_crud.cpp`
- **Performance Report**: `cbrd-28064/perf-report.md`
- **PR Body**: `cbrd-28064/pr-body.md`
