# CBRD-28820 PR #9275 review coverage (93de184f0a)

Companion of [code-review.md](code-review.md). All paths are at `93de184f0ab5a18923eb21a873f91ffe1854a242`, and the TC is at `b0d56fb2b3ad4c3ce3e1df1640fcdf580b21bbaf`.

| Path | Owner | What must hold | Evidence | Result |
| --- | --- | --- | --- | --- |
| `src/base/fault_injection.c`, `.h` | Engine | Off unless the code is listed; no group or release change; client build compiles | Source, debug and release builds, static check | Holds |
| `src/query/vacuum_oos.cpp`, `.hpp` | Engine | Injection and hook run before any intent is logged; no change outside test builds | Source, builds, 30 runs | Holds |
| `unit_tests/oos/CMakeLists.txt` | Engine | The test is registered with its environment and skips in release | ctest run, source | Holds. I did not run the skip itself. |
| `unit_tests/oos/test_oos_real_vacuum_server.cpp`, new test | Engine, testcase (shared question) | Fails without the CBRD-27858 ordering; passes on a correct engine | Reverted build, two delay builds | First part holds. E-1 and E-2 limit the second. |
| Same file, helpers moved to the base fixture | Engine | Other tests behave as before | All 12 other `real_vacuum` ctests passed | Holds |
| `shell/_40_guava/cbrd_28820/cases/cbrd_28820.sh` | Testcase | Reaches its paths; follows the rulebook | Debug and release runs, trace, rulebook read | T-1, T-2, T-3 |
| `cubrid-testcases` `tc/pr-9275` | Coordinator | No change | Checker, PR file list | Nothing to review |

## Roles

| Role | Status |
| --- | --- |
| Systems, concurrency, storage, recovery | Combined in the engine reviewer. Complete by source; the coordinator ran the builds and tests. |
| HA | Not applicable: no log record, replication item, or reader changes. |

## Checks

| Check | Result |
| --- | --- |
| Debug unit-test build and install | Passed |
| Release build and install (`-Werror`) | Passed |
| Release unit-test build of `libcubrid` and `test_oos_real_vacuum_server` | Passed |
| `ctest -R real_vacuum` (debug) | 13 tests and 2 fixtures passed |
| New test repeated in the ctest environment | 30 of 30 passed |
| Shell TC, debug and release | 13 of 13 OK on each |
| Static check (cppcheck, clang-tidy, duplicate code, complexity) | 0 new findings |
| `cubrid-tc-rules-check` on both repositories | 0 errors, 0 warnings |
| Vacuum slot-undo model | Not run: the script is out of sync with the base as well |
| Other OOS ctests, `test_oos_vacuum_server` | Not run. The PR body says that it already fails on develop. |
