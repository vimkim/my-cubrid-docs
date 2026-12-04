# Review report: CUBRID PR #8952 (CBRD-28522), round 2

Goal: review [CUBRID/cubrid#8952](https://github.com/CUBRID/cubrid/pull/8952) at its pinned head `6a8c149524`. This is the second round. The first round reviewed `529115135b` ([round-1 report](../code-review-pr8952-5291151/report.md)) and found no defects. Since then, the PR added one commit. That commit fixes a stale test name in the `test_oos_workspace_loader` ctest filter.

Result: **no-confirmed-findings**. The new filter name matches the current test `OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord`. Before this commit, no ctest entry ran that test. Now the six `test_oos_workspace_*` filters select all 13 `OosWorkspaceTest` cases, and each case runs once. A coordinator replay on a debug build passed the changed loader entry and the two notification entries from round 1. Each test ran and passed; none was skipped.

- Snapshot: base `64f49d205457b91858c125c99513f1e372ef15ef` (develop), head `6a8c149524cbd2e34d9ff8d65c88cef7536612ef`. The merge base equals the base. Patch sha256 (`git diff base head`): `4035194bed3bf93d5c7f315e0423d1f6d4cda2777d4ea910435ca1f557fa10b4`.
- Comparison: `git diff 64f49d205457b91858c125c99513f1e372ef15ef 6a8c149524cbd2e34d9ff8d65c88cef7536612ef` (1 file, +20/−3: `unit_tests/oos/CMakeLists.txt`).
- Incremental comparison: `git diff 529115135b1a1011a0defc179fe66522a72a1b56 6a8c149524cbd2e34d9ff8d65c88cef7536612ef` (1 file, +1/−1).
- Verdict: `no-confirmed-findings`. Follow-up review required: **no**.
- Coverage: complete ([coverage.md](coverage.md)). Manifest: [manifest.md](manifest.md).
- Linked TC PRs: [cubrid-testcases#4730](https://github.com/CUBRID/cubrid-testcases/pull/4730) and [cubrid-testcases-private-ex#5459](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5459) have the same heads as in round 1 and change no files. The rulebook checker passed with 0 files.

## Prior round

Round 1 had no confirmed findings and no blocking items, so this round has nothing to recheck as a fix. The round-1 hunks (lines 411–418, 434, and 462–470 at this head) are unchanged in the delta. The coordinator ran their two ctest entries again at this head, and both passed (see [Checks run](#checks-run)). The round-1 notes INFO-1 (#8895 build dependency) and INFO-2 (merge-order conflict with #8493) still apply. #8895 is still open.

## Confirmed findings

None.

## What changed in round 2 and why it is safe

| Change | Fact that makes it safe | Evidence |
| --- | --- | --- |
| The `oos_workspace_loader_filter` name `OosWorkspaceTest.LoaderRejectsOosBigoneButKeepsOrdinaryBigone` becomes `OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord` ([CMakeLists.txt:555](https://github.com/CUBRID/cubrid/blob/6a8c149524cbd2e34d9ff8d65c88cef7536612ef/unit_tests/oos/CMakeLists.txt#L555)) | The new name is a `TEST_F` in the same binary ([test_oos_workspace.cpp:285](https://github.com/CUBRID/cubrid/blob/6a8c149524cbd2e34d9ff8d65c88cef7536612ef/unit_tests/oos/test_oos_workspace.cpp#L285)). The old name matches no test in the binary. It was already stale at the base: #7990 (`68a9c7766f`) added the test under its current name and the filter under the old name. Before this commit, the loader entry ran only 2 of its 3 intended tests, and the third ran nowhere. | `--gtest_list_tests` with the old filter lists 2 tests; with the new filter it lists 3 ([evidence/per_filter.txt](evidence/per_filter.txt)) |
| No test runs twice and no test is lost | The six `test_oos_workspace_*` filters list 13 names. Each name appears once, and together they equal the binary's 13 tests. | [evidence/per_filter.txt](evidence/per_filter.txt) |
| The entry keeps its properties (`TIMEOUT 60`; no DB fixture, no `RUN_SERIAL`) | The test uses the same `OosWorkspaceTest` fixture as its two sibling tests. Per the file comment, each case owns a private registry and database. The entry now takes 22.35 s against `TIMEOUT 60`. The PR body measured 21.2–21.8 s over 4 runs. | [evidence/ctest-replay.md](evidence/ctest-replay.md) |
| No other filter is stale | A scan matched every positive pattern of every `--gtest_filter` entry in `unit_tests/oos` (17 entries, 53 patterns) and `unit_tests/oos/sql` (4 entries, 29 patterns) against `--gtest_list_tests` of its binary. Every pattern matched. | [evidence/stale-filter-scan.txt](evidence/stale-filter-scan.txt) |

Effects outside the diff: none in engine code. Only `ctest` reads these entries. The gha-ci engine pipeline does not build unit tests (PR body). The delta changes no engine, testcase, or test source.

Specification conformance: the delta stays within the purpose of CBRD-28522, which is to make ctest run OOS unit tests that no filter selected. The PR body was updated in its Purpose, Implementation, and Remarks sections to describe the loader-filter fix and its measurements. The change follows the "Adding a Test" rules of `unit_tests/oos/AGENTS.md`.

## Unverified risks and informational notes

None of these notes is a defect of this PR, and none blocks the merge.

- **INFO-1 (pre-existing build dependency, carried over):** at this base, a `-DUNIT_TEST_OOS=ON` build fails to compile `test_oos_real_vacuum_server.cpp` and `test_oos_vacuum_server.cpp` (`heap_alloc_new_pages` arity). #8895 (CBRD-28605, still open) fixes it. The PR body states this.
- **INFO-2 (merge-order conflict, carried over):** #8493 edits the same spot in `CMakeLists.txt`. Whichever PR merges second must resolve a textual rebase conflict. The PR body states this.
- **Note (not a finding):** `test_oos_workspace_loader` has no `RUN_SERIAL` and now runs about 22 s. Under a heavily parallel `ctest -j`, its distance from `TIMEOUT 60` is smaller than in the serial replay. Its sibling entries already share this setup, and the measured margin is about 2.7×. No change is suggested.
- Untested configuration: release (`NDEBUG`) build. The changed entry does not depend on fault injection, so this is not a material gap.

Dropped candidates: none. The coordinator checked and cleared these questions: whether the new name exists, whether a duplicate run occurs through another `test_oos_workspace_*` filter, whether another `OosWorkspaceTest` case is still unselected, whether any other filter in `unit_tests/oos` or `unit_tests/oos/sql` is stale, and the timeout headroom of the larger loader entry.

## Linked testcase PRs

| Repository | PR | Head | Changed files | Result |
| --- | --- | --- | --- | --- |
| CUBRID/cubrid-testcases | [#4730](https://github.com/CUBRID/cubrid-testcases/pull/4730) (draft, base develop) | `18e6f843edd493d2d83c164b17b334227bdee1b7` (unchanged since round 1) | 0 (ahead 1 commit, empty tree diff) | Nothing to judge against the rulebook |
| CUBRID/cubrid-testcases-private-ex | [#5459](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5459) (draft, base develop) | `a8c6847318fe2d1aa60bbd3b6154250de580f1a6` (unchanged since round 1) | 0 (ahead 1 commit, empty tree diff) | Nothing to judge against the rulebook |

The coordinator read the rulebook first: `sql/AGENTS.md` at `origin/develop` of cubrid-testcases, with the `sql/rules/test-perspectives.md` and `sql/rules/writing-rules.md` listing, and the `shell/AGENTS.md` and `shell/rules/` listing of private-ex. Checker output ([evidence/tc-rules-check.txt](evidence/tc-rules-check.txt)):

```
$ cubrid-tc-rules-check --repo <cubrid-testcases checkout> --pr 8952 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8952 (18e6f843ed) vs origin/develop (merge-base 8cb80a6046)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit 0
```

Neither TC PR has a label, Coverage line, placement, or answer file to check. The engine change touches only the ctest registration of C++ unit tests, so no SQL or shell TC is needed. Under the personal policy, both draft TC PRs stay open until the final `/cubrid-pr-merge` handoff. That policy overrides the repository rule to close a Draft TC PR that has no TC changes.

## Checks run

| Check | Revision / configuration | Result | Artifact |
| --- | --- | --- | --- |
| Incremental and full diff inventory, source read of the changed hunk and the `OosWorkspaceTest` cases | head `6a8c149524` | 1 path, fully read | this report |
| History of the stale name: `git log -G"LoaderRejects" <base> -- unit_tests/oos/{test_oos_workspace.cpp,CMakeLists.txt}` | base `64f49d2054` | stale since #7990 (`68a9c7766f`) | — |
| `test_oos_workspace --gtest_list_tests` with the old filter, the new filter, and no filter; plus the union of the 6 workspace filters | debug_gcc build of the clean author worktree at head | old filter: 2 tests; new filter: 3; union: 13 of 13, each once | [evidence/per_filter.txt](evidence/per_filter.txt) |
| Stale-name scan of all filters in `unit_tests/oos` and `unit_tests/oos/sql` | same build | 82 patterns, 0 unmatched | [evidence/stale-filter-scan.txt](evidence/stale-filter-scan.txt) |
| `ctest -V -R '^test_oos_workspace_loader$\|^test_oos_real_vacuum_(latch_timeout_)?notify$'` | same build, per-worktree scratch install and DB | exit 0; 5/5 ctest entries passed (including 2 fixtures); 8/8 gtest `[ OK ]`, 0 skipped | [evidence/ctest-replay.md](evidence/ctest-replay.md) |
| `cubrid-tc-rules-check … --pr 8952 --base origin/develop --fetch` | cubrid-testcases `tc/pr-8952` `18e6f843ed` | PASS, 0 files | [evidence/tc-rules-check.txt](evidence/tc-rules-check.txt) |
| GitHub compare `develop...tc/pr-8952` | both TC repos | 0 files changed | [evidence/tc-public-compare.json](evidence/tc-public-compare.json), [evidence/tc-private-ex-compare.json](evidence/tc-private-ex-compare.json) |
| `cubrid-static-check` | — | not run: the change has no C/C++ | — |
| Base/head recheck before publication | — | unchanged | — |

## Budget accounting

Bounded mode; no absolute budget was given. Reviewer agents: **0**. The delta is one line in one CMake file. No engine code, concurrency, storage, recovery, or HA path is involved. So the coordinator covered all roles as one test-infrastructure seat (see [coverage.md](coverage.md)). No shared challenge was assigned, because the change has no consequential boundary risk. No hard cap was enforced. Coordinator usage was not measured, and per-agent attribution does not apply.
