# Review report: CUBRID PR #8952 (CBRD-28522)

Goal: review [CUBRID/cubrid#8952](https://github.com/CUBRID/cubrid/pull/8952) at its pinned head. The PR registers five OOS vacuum notification unit tests of `test_oos_real_vacuum_server` in ctest. Before it, no ctest `--gtest_filter` selected them, so ctest never ran them.

Result: **no-confirmed-findings**. The two new ctest entries select exactly the five intended tests. They copy the fixture and environment of their sibling entries, and they do not run any test twice. They leave out only the three `OosRealVacuumUpdateNotify.*` tests, which #8493 registers. A coordinator replay ran all five tests on a debug build and all passed; none was skipped.

- Snapshot: base `64f49d205457b91858c125c99513f1e372ef15ef` (develop), head `529115135b1a1011a0defc179fe66522a72a1b56`. The merge base equals the base. Patch sha256: `e561f4da997d548897805c28108805b3985dcbc45fcd0b079d837d650b1f1657`.
- Comparison: `git diff 64f49d205457b91858c125c99513f1e372ef15ef 529115135b1a1011a0defc179fe66522a72a1b56` (1 file, +19/−2: `unit_tests/oos/CMakeLists.txt`).
- Verdict: `no-confirmed-findings`. Follow-up review required: **no**.
- Coverage: complete ([coverage.md](coverage.md)). Manifest: [manifest.md](manifest.md).
- Linked TC PRs: [cubrid-testcases#4730](https://github.com/CUBRID/cubrid-testcases/pull/4730) and [cubrid-testcases-private-ex#5459](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5459) change no files. The rulebook checker passed with 0 files.

## Confirmed findings

None.

## What changed and why it is safe

| Change | Fact that makes it safe | Evidence |
| --- | --- | --- |
| New entry `test_oos_real_vacuum_notify` with filter `OosRealVacuum.NotifyOlderThanBlockOldestKeepsBlockOrderAndDrains:OosRealVacuum.NotificationOnlyBlockIsProducedAndVacuumed` ([CMakeLists.txt:411-418](https://github.com/CUBRID/cubrid/blob/529115135b1a1011a0defc179fe66522a72a1b56/unit_tests/oos/CMakeLists.txt#L411-L418)) | Both names exist as `TEST_F` cases ([test_oos_real_vacuum_server.cpp:573](https://github.com/CUBRID/cubrid/blob/529115135b1a1011a0defc179fe66522a72a1b56/unit_tests/oos/test_oos_real_vacuum_server.cpp#L573), [:625](https://github.com/CUBRID/cubrid/blob/529115135b1a1011a0defc179fe66522a72a1b56/unit_tests/oos/test_oos_real_vacuum_server.cpp#L625)). The filter selects exactly these two. | `--gtest_list_tests` per filter ([evidence/per_filter.txt](evidence/per_filter.txt)) |
| The entry joins the `FIXTURES_REQUIRED OOS_DB RUN_SERIAL TRUE TIMEOUT 60` list of `test_oos_real_vacuum_rows` and `_snapshots` ([:433-436](https://github.com/CUBRID/cubrid/blob/529115135b1a1011a0defc179fe66522a72a1b56/unit_tests/oos/CMakeLists.txt#L433-L436)) | It uses the same `OosRealVacuum` fixture as those two entries. `unit_tests/oos/AGENTS.md` requires `OOS_DB` and `RUN_SERIAL TRUE` for SERVER tests and a `TIMEOUT` of 1–60 s. | Generated `CTestTestfile.cmake` properties; replay passed in 2.33 s |
| New entry `test_oos_real_vacuum_latch_timeout_notify` with the three `OosRealVacuumHeaderHeld.Update…`/`FailingHeapNotifications…` tests ([:462-470](https://github.com/CUBRID/cubrid/blob/529115135b1a1011a0defc179fe66522a72a1b56/unit_tests/oos/CMakeLists.txt#L462-L470)) | The tests exist ([:1830](https://github.com/CUBRID/cubrid/blob/529115135b1a1011a0defc179fe66522a72a1b56/unit_tests/oos/test_oos_real_vacuum_server.cpp#L1830), [:1867](https://github.com/CUBRID/cubrid/blob/529115135b1a1011a0defc179fe66522a72a1b56/unit_tests/oos/test_oos_real_vacuum_server.cpp#L1867), [:1914](https://github.com/CUBRID/cubrid/blob/529115135b1a1011a0defc179fe66522a72a1b56/unit_tests/oos/test_oos_real_vacuum_server.cpp#L1914)). The entry gets `ENVIRONMENT "${OOS_HEADER_HELD_ENV}"`. Without that environment, `OosRealVacuumHeaderHeld::SetUp` skips the test (latch timeout > 10 s) or fails it in a debug build (no FI 800000) ([:1238-1251](https://github.com/CUBRID/cubrid/blob/529115135b1a1011a0defc179fe66522a72a1b56/unit_tests/oos/test_oos_real_vacuum_server.cpp#L1238-L1251)). | Replay with `-V`: all three `[ OK ]`, none `SKIPPED`; the deferral counts match the assertions |
| The entry joins the latch-timeout `set_tests_properties` list ([:475-480](https://github.com/CUBRID/cubrid/blob/529115135b1a1011a0defc179fe66522a72a1b56/unit_tests/oos/CMakeLists.txt#L475-L480)) | The properties match the sibling `_latch_timeout` and `_retry` entries. The one-worker setting (`CUBRID_VACUUM_WORKER_COUNT=1`) matters for `UpdateNotificationDeferralLeavesRestOfBlockToVacuum`, which checks that a deferred notification does not hold back the rest of its block. | Replay passed in 7.32 s |
| No test runs twice; no other test is lost | The union of all `test_oos_real_vacuum_server` filters has no duplicates. The only unselected cases are the three `OosRealVacuumUpdateNotify.*` tests, which the PR body and the JIRA issue leave to #8493 (CBRD-28281). The wildcards `OosRealVacuumHeaderHeld.Shutdown*` and `OosRealVacuumReclaimFault.*` do not match the new names. | [evidence/per_filter.txt](evidence/per_filter.txt) |

Effects outside the diff: none in engine code. Only `ctest` reads these entries. The gha-ci engine pipeline does not build unit tests (PR body). No engine, testcase, or test source changes.

Specification conformance: the change meets the CBRD-28522 definition of done (register the five tests and pass them in a debug build's ctest). It follows the "Adding a Test" rules of `unit_tests/oos/AGENTS.md`: `add_test` with `TIMEOUT` ≤ 60 and the sibling fixture properties.

## Unverified risks and informational notes

Neither note is a defect of this PR, and neither blocks the merge.

- **INFO-1 (pre-existing build dependency):** at this base, a `-DUNIT_TEST_OOS=ON` build fails to compile `test_oos_real_vacuum_server.cpp` and `test_oos_vacuum_server.cpp` (`heap_alloc_new_pages` arity). #8895 (CBRD-28605, still open) fixes it. This PR does not cause or worsen the failure. Until #8895 merges, the new entries cannot be built from develop alone. The PR body states this.
- **INFO-2 (merge-order conflict):** #8493 edits the same spot in `CMakeLists.txt`. Whichever PR merges second must resolve a textual rebase conflict. The PR body states this.
- **Note (not a finding):** `FailingHeapNotificationsCostOneLookupPerRun` waits up to 120 s internally ([:1946](https://github.com/CUBRID/cubrid/blob/529115135b1a1011a0defc179fe66522a72a1b56/unit_tests/oos/test_oos_real_vacuum_server.cpp#L1946)), more than the entry's `TIMEOUT 60`. If that test regresses, ctest reports a timeout instead of the assertion message. The registered sibling `FailingHeapCostsOneLookupPerRun` has the same pattern ([:1742](https://github.com/CUBRID/cubrid/blob/529115135b1a1011a0defc179fe66522a72a1b56/unit_tests/oos/test_oos_real_vacuum_server.cpp#L1742)), and AGENTS.md caps `TIMEOUT` at 60. No change is suggested.
- Untested configuration: release (`NDEBUG`) build. There, `OosRealVacuumHeaderHeld` waits out the real 2000 ms latch timeout instead of failing at once through FI. From the test's structure the estimated run time is well under 60 s, but this was not measured. `unit_tests/oos/AGENTS.md` names `debug`/`optdebug` as the supported OOS unit-test modes.

Dropped candidates: none. The coordinator checked and cleared these questions: a misspelled filter name, a duplicate run through a wildcard, a missing environment that would silently skip the HeaderHeld tests, a fixture mismatch, and ctest timeout headroom (measured 2.3 s and 7.3 s against 60 s).

## Linked testcase PRs

| Repository | PR | Head | Changed files | Result |
| --- | --- | --- | --- | --- |
| CUBRID/cubrid-testcases | [#4730](https://github.com/CUBRID/cubrid-testcases/pull/4730) (draft, base develop) | `18e6f843edd493d2d83c164b17b334227bdee1b7` | 0 (ahead 1 commit, empty tree diff) | Nothing to judge against the rulebook |
| CUBRID/cubrid-testcases-private-ex | [#5459](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5459) (draft, base develop) | `a8c6847318fe2d1aa60bbd3b6154250de580f1a6` | 0 (ahead 1 commit, empty tree diff) | Nothing to judge against the rulebook |

The reviewer read the rulebook first: `sql/AGENTS.md` with `sql/rules/test-perspectives.md` and `sql/rules/writing-rules.md` at `origin/develop` of cubrid-testcases, and the `shell/AGENTS.md`/`shell/rules/` listing of private-ex. Checker output ([evidence/tc-rules-check.txt](evidence/tc-rules-check.txt)):

```
$ cubrid-tc-rules-check --repo <cubrid-testcases checkout> --pr 8952 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8952 (18e6f843ed) vs origin/develop (merge-base 8cb80a6046)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit 0
```

Neither TC PR has a label, Coverage line, placement, or answer file to check. The engine change touches only ctest registration of C++ unit tests, so no SQL or shell TC is needed. Under the personal policy, both draft TC PRs stay open until the final `/cubrid-pr-merge` handoff. That policy overrides the repository rule "close the Draft TC PR when no TC changes".

## Checks run

| Check | Revision / configuration | Result | Artifact |
| --- | --- | --- | --- |
| Diff inventory and source read of all hunks, fixtures, and the five test bodies | head `529115135b` | 1 path, fully read | this report |
| `test_oos_real_vacuum_server --gtest_list_tests --gtest_filter=<f>` for each of the 8 filters, plus a union and duplicate check | debug_gcc build of the clean author worktree at head | each filter selects exactly its intended tests; no duplicates; unselected = 3 `OosRealVacuumUpdateNotify.*` | [evidence/per_filter.txt](evidence/per_filter.txt) |
| `ctest -N -R test_oos_real_vacuum` | same build | 10 entries including the 2 new ones and the fixtures; `CTestTestfile.cmake` line refs match head | — |
| `ctest -R '^test_oos_real_vacuum_(latch_timeout_)?notify$'` (twice, once `-V`) | same build, per-worktree scratch install and DB | exit 0; 4/4 passed; 5/5 gtest `[ OK ]`, 0 skipped | [evidence/ctest-replay.md](evidence/ctest-replay.md) |
| `cubrid-tc-rules-check … --pr 8952 --base origin/develop --fetch` | cubrid-testcases `tc/pr-8952` `18e6f843ed` | PASS, 0 files | [evidence/tc-rules-check.txt](evidence/tc-rules-check.txt) |
| GitHub compare `develop...tc/pr-8952` | both TC repos | 0 files changed | [evidence/tc-public-compare.json](evidence/tc-public-compare.json), [evidence/tc-private-ex-compare.json](evidence/tc-private-ex-compare.json) |
| `cubrid-static-check` | — | not run: the change has no C/C++ | — |
| Base/head recheck before publication | — | unchanged | — |

## Budget accounting

Bounded mode (no absolute budget was given). Reviewer agents: **0**. The change is one CMake file with 19 added lines, and no engine code, concurrency, storage, recovery, or HA path is involved. So the coordinator covered all roles as one test-infrastructure seat (see [coverage.md](coverage.md)). No shared challenge was assigned, because there is no consequential boundary risk. No hard cap was enforced. Coordinator usage was not measured; per-agent attribution does not apply.
