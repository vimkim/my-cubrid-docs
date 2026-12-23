# Code review: CUBRID PR #9436 at `f7e87e51d0` (CBRD-28818)

**Question:** does [PR #9436](https://github.com/CUBRID/cubrid/pull/9436) make the Release build (`-Werror`) pass with GCC 8, 11 and 14 without changing engine behavior, now that `develop` is merged in?

**Answer:** yes, with bison 3.0.5, the version that the repository's build guide installs. No blocking defect was found, and the P3 finding of the previous review is fixed. There is one new P3: with RHEL 9's own bison 3.7.4, the GCC 11.5 Release build still fails. `develop` fails in the same way without the PR.

| Field | Value |
| --- | --- |
| Verdict | `no-confirmed-findings` for blocking severities: P0 0, P1 0, P2 0, P3 1 |
| Follow-up review required | No |
| Head | `f7e87e51d0bae792cb8824a4cb0978e31f19ad4c` |
| Base and merge base | `637375a93ca788a2aeae93dfd77fd6b49ae00e86` (`develop`) |
| Comparison | `git diff 637375a93ca788a2aeae93dfd77fd6b49ae00e86 f7e87e51d0bae792cb8824a4cb0978e31f19ad4c`, 41 files, +135/-86, SHA-256 `a2a8484af547ed958a4569892161d63068c25150a9bcbde310cabc4060fee6e1` |
| Review date | 2026-12-23 (Asia/Seoul), attempt 3 |
| Previous review | [`ba41e7c96a`, attempt 2](code-review-pr9436-ba41e7c96a.md) |
| Author | `vimkim`. The reviewing account is the same, so no formal GitHub review is submitted |

## Change since the previous review

| Commit | Content | Result |
| --- | --- | --- |
| `569fca7dec` | Names `CATCH_CONFIG_NO_POSIX_SIGNALS` in `unit_tests/AGENTS.md:46` | Fixes F-01 |
| `f7e87e51d0` | Merges nine `develop` commits (59 files) | Correct |

- **F-01 is fixed.** A main file written from the new sentence compiles with GCC 11.5 and 14.2 on glibc 2.34. One written from the old sentence still fails at `catch.hpp:10763`. Every built file that defines `CATCH_CONFIG_MAIN` or `CATCH_CONFIG_RUNNER` has the define.
- **The merge had one conflict.** `develop` deleted `unit_tests/log_recovery/test_no_logging_index_judgment.cpp` (CBRD-28926), and the PR had added one define to it. The merge keeps the deletion and contains no other manual edit. Nothing at the head refers to the deleted test.
- **The PR's changes in the other 39 files are the same** as in the previous review, line for line.
- **No semantic conflict was found.** `develop` and the PR both change `heap_file.c`, `file_io_backup.c` and `log_page_buffer.c`, but in unrelated functions and structures. `develop` adds no new use of the helpers or signatures that the PR changes.

## Findings

### F-02 (P3, build): the GCC 11.5 Release build fails with RHEL 9's bison 3.7.4

- **Location:** the generated `csql_grammar.c`, in `yyresolveLocations ()`, through `YYLLOC_DEFAULT` at [`src/parser/csql_grammar.y:495`](https://github.com/CUBRID/cubrid/blob/f7e87e51d0bae792cb8824a4cb0978e31f19ad4c/src/parser/csql_grammar.y#L495). The PR does not change this file.
- **Error:** `'yyrhsloc' may be used uninitialized [-Werror=maybe-uninitialized]`. It is a false positive: the code fills the array before it reads it.
- **Consequence:** on RHEL 9 with only the distribution's GCC 11.5 and bison 3.7.4, the Release build still stops. The ticket names RHEL 9 developers as the affected group.
- **Why it is not blocking:** the PR does not cause it, `docs/install_build_requirements.md` installs bison 3.0.5, and with that version the build passes. CMake accepts any version from 3.0.0, so nothing warns the developer.
- **Reproduction:** the Release compile command of `csql_grammar.c`, run for the `SA`, `CS` and multi-connection `CS` libraries. All three give the same result:

| bison | GCC 11.5, base | GCC 11.5, head | GCC 14.2, base | GCC 14.2, head |
| --- | --- | --- | --- | --- |
| 3.0.5 | pass | pass | pass | pass |
| 3.7.4 | **fail** | **fail** | pass | pass |

- **Suggested action:** choose one. State in the PR and the ticket that the GCC 11 result needs bison 3.0.5 and leave the rest to a follow-up such as CBRD-29049, or fix it here.
- **Correction to the previous review:** its GCC 11.5 and 14.2 builds used bison 3.0.5, and the report did not say so.

## Verification

All results are from a detached worktree at the pinned head. Release means `RelWithDebInfo` with `UNIT_TESTS=ON`, `-O2 -DNDEBUG -Wall -Wextra -Werror`, and no added warning suppression.

| Check | bison | Result |
| --- | --- | --- |
| Release, GCC 14.2.1, bundled libraries included | 3.0.5 | 0 compiler errors, 0 GCC warnings |
| Release, GCC 11.5.0 | 3.0.5 | 0 compiler errors, 0 GCC warnings |
| Release, GCC 11.5.0 | 3.7.4 | **failed**, see F-02 |
| Release, GCC 8.5.0 (Rocky Linux 8 container), all unit tests linked | 3.0.4 | 0 compiler errors, 0 GCC warnings |
| Debug, GCC 11.5.0 | 3.7.4 | passed |
| Release `ctest`, GCC 14.2.1 build | 3.0.5 | 137 tests: 132 passed, 3 skipped, 2 failed (existing failures, see below) |
| Debug `ctest`, GCC 11.5.0 build | 3.7.4 | 137 tests: 136 passed, 1 failed (existing failure, see below) |
| `test_writeset`, run apart from `ctest` in both builds | | All 58 cases passed |

The GCC 11.5 row with bison 3.0.5 continued in the build directory of the failed 3.7.4 run. The parser was generated again and everything that had not been built was built.

### Failing tests that the PR did not cause

| Test | Evidence |
| --- | --- |
| `test_oos_vacuum_server` | Fails at `test_oos_vacuum_server.cpp:361` with -1 instead of -1396. This is the defect tracked by CBRD-29089 (PR #9389, open). The PR does not change the test |
| `test_oos_reference_errors`, case `GrowthFailureDiscardsPartialOutput`, Release only | The base version of the test file, compiled against the head library, fails in the same case |

### Notes on the test runs

- The first `ctest` runs are discarded. The build trees had been configured without the installed `bin` directory in `PATH`, so the database setup could not find `cubrid`. The results above come from complete runs after that was corrected.
- `test_writeset` ran as four groups side by side. The stress case `F5`, which did not finish in the Debug build in the previous review, passed there in 361 s. That open item is closed.

### Static analysis

`cubrid-static-check 637375a93ca788a2aeae93dfd77fd6b49ae00e86 f7e87e51d0bae792cb8824a4cb0978e31f19ad4c`, with the GCC 11.5 compile database, exited 3.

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
cubrid-tc-rules-check origin/tc/pr-9436 (dce127d5e5) vs origin/develop (merge-base bebd9d6213)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped

cubrid-tc-rules-check origin/tc/pr-9436 (1b837cd7c7) vs origin/develop (merge-base 0f80f8922d)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

## Coverage

| Scope | Reviewer | Result |
| --- | --- | --- |
| Merge resolution, semantic conflicts with `develop`, the guide change, and one fresh pass over the whole patch | Delta reviewer (sonnet) | Complete, no candidate finding |
| The 39 files whose changes are the same as before | Two reviewers of attempt 2 (opus, sonnet) | Complete. The [safety facts](code-review-pr9436-ba41e7c96a.md#safety-facts) still apply |
| Builds, unit tests, static analysis, the bison matrix, replay of F-01 | Coordinator | Complete |

The delta reviewer tried to break the patch with 11 failure hypotheses, among them stored password hashes, checkpoint records, backup labels and legal long names. Source arguments rejected all of them.

**Not verified:**

- Windows was not compiled.
- SQL, medium, shell and HA regression suites were not run in this review. CI for this head was requested separately and was still running.
- No broker, `cub_master` or HA pair was run, so the changes there rest on source arguments.
- Bison versions other than 3.0.4, 3.0.5 and 3.7.4 were not tried.

These limits are optional evidence and do not require another review.

**Leftover in `develop`, outside this PR:** message 1404 in `msg/en_US.utf8/cubrid.msg` and the Korean copy still names the removed `--no-logging-index` option.

## Budget

Bounded mode without a hard cap. One reviewer ran once with a target of about 20 minutes. It took 6 minutes and used about 197,000 tokens. Coordinator usage was not measured.
