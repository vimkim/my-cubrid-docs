# Coverage: PR #8952 round 2 (head 6a8c149524)

| Path / hunk | Owner | Invariant | Evidence | Result | Remaining action |
| --- | --- | --- | --- | --- | --- |
| `unit_tests/oos/CMakeLists.txt:555` (round-2 delta: loader filter name) | Coordinator (test-infrastructure seat) | Each ctest filter name matches a test in its binary; every `OosWorkspaceTest` case runs once | `--gtest_list_tests` per filter and union; ctest replay | Pass | None |
| `unit_tests/oos/CMakeLists.txt:411-418, 434, 462-470, 478` (round-1 hunks, unchanged in the delta) | Coordinator | Round 1: filters select exactly the 5 notification tests with the sibling fixture and environment | Round-1 report; ctest replay of both entries at this head | Pass | None |
| All filters in `unit_tests/oos` and `unit_tests/oos/sql` (outside the diff) | Coordinator | No filter names a missing test | Stale-name scan: 82 patterns, 0 unmatched | Pass | None |
| TC PRs `tc/pr-8952` (cubrid-testcases #4730, private-ex #5459) | Coordinator | Rulebook compliance of changed TCs | `cubrid-tc-rules-check` PASS with 0 files; GitHub compare: 0 files | Not applicable (no files) | None |

Roles not applicable, with the reason from the code: Systems (no C/C++ change), Concurrency, Storage and performance, Recovery, and HA (no engine path changes; only ctest reads these entries).

Shared challenge: none assigned. The delta has no cross-domain boundary risk. No second independent check was needed.
