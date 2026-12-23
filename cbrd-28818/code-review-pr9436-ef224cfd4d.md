# Code review: CUBRID PR #9436 at `ef224cfd4d` (CBRD-28818)

**Question:** does [PR #9436](https://github.com/CUBRID/cubrid/pull/9436) make the Release build (`-Werror`) pass with GCC 8, 11 and 14 without changing engine behavior, after the second `develop` merge and the `eval_prop` fix?

**Answer:** yes, with bison 3.0.5 (3.0.4 for GCC 8.5). No defect was found, and the point that hornetmj raised is fixed.

| Field | Value |
| --- | --- |
| Verdict | `no-confirmed-findings`: P0 0, P1 0, P2 0, P3 0 |
| Follow-up review required | No |
| Developer decision required | No, see [Review rounds](#review-rounds) |
| Head | `ef224cfd4d000e4903954e3d964cb20b8bd664c1` |
| Base and merge base | `9c63c1786c5d0f3a98191eaa5bf4c2f4b5d7c528` (`develop`) |
| Comparison | `git diff 9c63c1786c5d0f3a98191eaa5bf4c2f4b5d7c528 ef224cfd4d000e4903954e3d964cb20b8bd664c1`, 42 files, +136/-86, SHA-256 `a42c818bb1df33562a71e5ed8c4ca713c67eb55de309328cee30b09505a570b4` |
| Review date | 2026-12-23 (Asia/Seoul), attempt 4 |
| Previous review | [`f7e87e51d0`, attempt 3](code-review-pr9436-f7e87e51d0.md) |
| Author | `vimkim`. The reviewing account is the same, so no formal GitHub review is submitted |

## Change since the previous review

| Commit | Content | Result |
| --- | --- | --- |
| `0c0cec1542` | Merges four `develop` commits (86 files) | Correct: no conflict and no manual edit |
| `ef224cfd4d` | Defines `CATCH_CONFIG_NO_POSIX_SIGNALS` in `unit_tests/eval_prop/test_eval_prop_main.cpp` | Correct and needed |

- **The PR's changes in the other 41 files are the same** as in the previous review, line for line.
- **The `eval_prop` fix works.** The test came from `develop` (#8688), and hornetmj [asked for the define](https://github.com/CUBRID/cubrid/pull/9436#discussion_r5032110424). On glibc 2.34, the file without it fails at `catch.hpp:10763` with GCC 11.5 and 14.2. With it, both compile, and the test passes in the three builds made on this host.
- **No other built test lacks the define.** Only `memory_monitor` does, and its `add_subdirectory` is commented out.

### Interaction with the merged code

`develop` (CBRD-28608) now copies four strings out of CAS shared memory in [`broker_monitor.c`](https://github.com/CUBRID/cubrid/blob/ef224cfd4d000e4903954e3d964cb20b8bd664c1/src/broker/broker_monitor.c#L1104) with `strncpy_bufsize`. A CAS can rewrite these strings during the copy, and this PR changes that macro from `strncpy ()` to `strnlen ()` and `memcpy ()`.

The combination is safe:

- Each source has the same size as its destination, and the macro reads at most size - 1 bytes.
- The end of the destination is always set to zero, whatever the CAS writes in the meantime.
- A probe with the head's `porting.h` made 20 million copies while another thread cleared and rewrote the source. No copy was unterminated or written past its end.

This is the only place where the merged code uses something that the PR changes.

### Newer `develop` commits

`develop` moved four commits further, to `6249fbd06d`, during the review. They add two unit tests, the same situation that caused the `eval_prop` failure. They merge without conflict and touch no file of this PR. Every changed source file, 13 objects per compiler, compiles in the merged tree with the Release flags of GCC 11.5 and 14.2, without errors or warnings. They were not linked or run.

## Findings

None at this head.

**F-02 of the previous review is closed by decision.** With RHEL 9's bison 3.7.4, the GCC 11.5 Release build fails in the generated `csql_grammar.c`, on `develop` too. The author kept this outside the PR. The PR description and CBRD-28818 now state the bison 3.0.5 requirement, and a comment on CBRD-29049 asks to cover the 3.7.4 failure there.

## Review rounds

This is the fourth round, but there is no open disagreement or design trade-off. The first request (`bbbf6e8d8e`) was replaced by round 2 before it finished.

| Round | Head | What it found | State |
| --- | --- | --- | --- |
| 2 | `ba41e7c96a` | F-01 (P3), missing guidance in `unit_tests/AGENTS.md` | Fixed |
| 3 | `f7e87e51d0` | F-02 (P3), bison 3.7.4 | Out of scope by decision |
| hornetmj | `f7e87e51d0` | `eval_prop` lacks the Catch2 define after a merge | Fixed. The thread is still open for the reviewer |

This round was needed because `develop` was merged in and brought a new test, not because of a dispute. A new Catch2 main file on `develop` can break the glibc 2.34 build again until this PR is merged.

## Verification

All results are from a detached worktree at the pinned head. Release means `RelWithDebInfo` with `UNIT_TESTS=ON`, `-O2 -DNDEBUG -Wall -Wextra -Werror`, and no added warning suppression.

| Check | bison | Result |
| --- | --- | --- |
| Release, GCC 14.2.1, bundled libraries included | 3.0.5 | Passed, 0 GCC warnings |
| Release, GCC 11.5.0, bundled libraries included | 3.0.5 | Passed, 0 GCC warnings |
| Release, GCC 8.5.0 (Rocky Linux 8 container), all unit tests linked | 3.0.4 | Passed, 0 GCC warnings |
| Debug, GCC 11.5.0 | 3.0.5 | Passed, 1 GCC warning in `packer.hpp`, which the PR does not change |
| Release `ctest`, GCC 14.2.1 build | 3.0.5 | 138 tests: 133 passed, 3 skipped, 2 failed (existing failures, see below) |
| Debug `ctest`, GCC 11.5.0 build | 3.0.5 | 138 tests: 137 passed, 1 failed (existing failure, see below) |
| `test_writeset`, run apart from `ctest` in both builds | | All 58 cases passed |

### Failing tests that the PR did not cause

| Test | Evidence |
| --- | --- |
| `test_oos_vacuum_server` | Fails at `test_oos_vacuum_server.cpp:361` with -1 instead of -1396, as in the previous review. CBRD-29089 (PR #9389, open) tracks this defect. The PR does not change the test |
| `test_oos_reference_errors`, case `GrowthFailureDiscardsPartialOutput`, Release only | The base version of the test file, linked with the head library, fails in the same case |

### CI

[Run 51331244530](https://github.com/CUBRID/cubrid/actions/runs/51331244530) tests this head merged with `develop` `e72c343`. At the time of this report both builds and `test_medium` had passed, and `test_shell`, `test_sql` and `test_sql_by_cci` were still running. CI does not affect this verdict.

### Static analysis

`cubrid-static-check 9c63c1786c5d0f3a98191eaa5bf4c2f4b5d7c528 ef224cfd4d000e4903954e3d964cb20b8bd664c1`, with the GCC 11.5 compile database, exited 3.

| Check | New findings |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (`bugprone-*`) | 0, incomplete |
| Duplicated code (PMD CPD) | 0 |
| Function complexity (lizard) | 0 flagged. The largest growth is +2 (`logwr_reinit_copylog`, `set_auto_increment_serial_name`) |

**Coverage limit:** clang-tidy could not fully analyze `src/query/numeric_opfunc.c`. It rejects variable length arrays there (19 errors, first at line 2145), in the base as well as the head.

### Testcase PRs

[cubrid-testcases#5332](https://github.com/CUBRID/cubrid-testcases/pull/5332) and [cubrid-testcases-private-ex#6097](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6097) both have 0 changed files, so there is no testcase to judge against the rulebooks.

```text
cubrid-tc-rules-check origin/tc/pr-9436 (67869cdb46) vs origin/develop (merge-base 3381560207)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped

cubrid-tc-rules-check origin/tc/pr-9436 (74d14ced09) vs origin/develop (merge-base 5afeb33632)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

## Coverage

| Scope | Reviewer | Result |
| --- | --- | --- |
| The merge, semantic conflicts with `develop`, the `eval_prop` fix, and one fresh pass over the whole patch | Delta reviewer (sonnet) | Complete, no candidate finding |
| The 40 files whose changes are the same as in attempt 2 | Two reviewers of attempt 2 (opus, sonnet) | Complete. The [safety facts](code-review-pr9436-ba41e7c96a.md#safety-facts) still apply |
| Builds, unit tests, static analysis, probes, newer `develop` commits | Coordinator | Complete |

The delta reviewer rejected nine failure hypotheses, among them changed password hash input, checkpoint and backup header bytes, and long legal serial names. It also noted that `csql` copies a file name onto itself when `;read` or `;write` has no argument. `develop` does the same with `strncpy ()`. A probe with the new macro kept the string intact for every length from 0 to 4,095.

**Not verified:**

- Windows was not compiled.
- SQL, medium, shell and HA regression suites were not run in this review.
- No broker, `cub_master` or HA pair was run. The changes there rest on source arguments and the probe above.

These limits are optional evidence and do not require another review.

## Budget

Bounded mode without a hard cap. One reviewer ran once with a target of about 20 minutes. It took 7 minutes and used about 186,000 tokens. Coordinator usage was not measured.
