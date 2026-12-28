# Code review: CUBRID PR #9436 at `bcb1396bef` (CBRD-28818)

**Question:** does [PR #9436](https://github.com/CUBRID/cubrid/pull/9436) still make the Release build (`-Werror`) pass with GCC 8, 11 and 14 without changing engine behavior, after the fourth `develop` merge and the `test_json_builder` fix?

**Answer:** yes, with bison 3.0.5 (3.0.4 for GCC 8.5). No defect was found. All four builds compiled and linked every target, unit tests included.

| Field | Value |
| --- | --- |
| Verdict | `no-confirmed-findings`: P0 0, P1 0, P2 0, P3 0 |
| Follow-up review required | No |
| Developer decision required | No, see [Review rounds](#review-rounds) |
| Head | `bcb1396bef655b08808e97389b5ac98cc031750c` |
| Base and merge base | `111a57718ab7c9e478e3d1cbf40fa3fc17934187` (`develop`) |
| Comparison | `git diff 111a57718ab7c9e478e3d1cbf40fa3fc17934187 bcb1396bef655b08808e97389b5ac98cc031750c`, 44 files, +145/-88, SHA-256 `dead87496ba8636146d71aea9432c458fd5cd34bfd9fe3a02681e8743851a69a` |
| Review date | 2026-12-28 (Asia/Seoul), attempt 6 |
| Previous review | [`d246195406`, attempt 5](code-review-pr9436-d246195406.md) |
| Author | `vimkim`. The reviewing account is the same, so no formal GitHub review is submitted |

## Change since the previous review

| Commit | Content | Result |
| --- | --- | --- |
| `c1d67d502a` | Merges 12 `develop` commits, with one conflict in `src/thread/thread_manager.cpp` | Correct |
| `bcb1396bef` | Defines `er_clear ()` in the `json_builder` unit test | Correct and needed |

The PR's changed lines in the other 43 files are the same as in the previous review.

### The merge

The conflict was in [`alloc_entries ()`](https://github.com/CUBRID/cubrid/blob/bcb1396bef655b08808e97389b5ac98cc031750c/src/thread/thread_manager.cpp#L95), as the previous review expected. The resolution keeps the PR's comment, assert and cast, and drops the private heap area that #9330 (CBRD-28848) removed. No other file has a manual edit, and nothing of the removed area is left.

The cast is still needed. Without it, this file does not compile with the Release flags of GCC 14.2 (`-Walloc-size-larger-than`).

### `er_clear ()` in `test_json_builder`

Since #9330, `src/base/json_builder.cpp` calls `er_clear ()`. This test builds that file without an engine library, so it no longer linked. The failure comes from `develop`, not from this PR: the version of the test file on `develop` fails to link with `er_clear` as the only missing symbol.

[The new definition](https://github.com/CUBRID/cubrid/blob/bcb1396bef655b08808e97389b5ac98cc031750c/unit_tests/json_builder/test_json_builder.cpp#L30) is an empty function.

- It has the same signature and C linkage as the declaration in `src/base/error_manager.h`.
- It hides nothing that the test checks. All four calls in `json_builder.cpp` run only after a failed memory allocation, and the test causes none. With an `er_clear ()` that aborts, all 13,191 assertions still pass.
- The other unit tests that link no engine library have no such problem. Every unit test links with all three compilers.

### Interaction with the merged code

No semantic conflict was found.

- #9330 changes memory handling, but `calloc ()`, `malloc ()` and `free ()` still pair correctly in `ux_internal_lob_read ()` and `process_pl ()`. Those programs use the plain allocator.
- The one new use of a macro that the PR changes is a `strncpy_bufsize` in debug-only code of `query_executor.c`. Its destination is a 256-byte array, and the Debug build compiles it.
- `develop` now chooses between two buffers in `tp_domain_resolve_value ()`. The PR's lines there still replace the address of the local variable and leave the other case alone.

## Findings

None at this head. No finding from an earlier round is open.

One comment on `develop` is out of date, and the PR does not touch it: [`unit_tests/json_builder/CMakeLists.txt`](https://github.com/CUBRID/cubrid/blob/bcb1396bef655b08808e97389b5ac98cc031750c/unit_tests/json_builder/CMakeLists.txt#L20) still says that `json_builder.cpp` needs nothing from the engine. This has no effect on the build, and is not counted as a finding of this PR.

## Newer `develop` commits

`develop` moved 4 commits further, to `f4df07e71b`. They merge without a conflict and change no file that the PR changes. In that merge, every source file they change compiles without errors or warnings with the Release flags of GCC 14.2 and 11.5 (50 objects per compiler). Nothing was linked or run, and files that only include a changed header were not compiled.

## Review rounds

This is the sixth round, and there is no open disagreement or design trade-off.

| Round | Head | What it found | State |
| --- | --- | --- | --- |
| 2 | `ba41e7c96a` | F-01 (P3), missing guidance in `unit_tests/AGENTS.md` | Fixed |
| 3 | `f7e87e51d0` | F-02 (P3), bison 3.7.4 | Out of scope by decision |
| hornetmj | `f7e87e51d0` | `eval_prop` lacks the Catch2 define after a merge | Fixed, thread resolved |
| 4 | `ef224cfd4d` | Nothing | |
| 5 | `d246195406` | Nothing, but a new conflict with `develop` | Resolved by `c1d67d502a` |
| 6 | `bcb1396bef` | Nothing | |

Rounds 3 to 6 were needed because `develop` was merged in, not because of a dispute. New code on `develop` broke this build three times in that period: `eval_prop`, `ux_internal_lob_read ()` and `test_json_builder`. This can happen again until the PR is merged and CI builds this configuration.

**Correction to the previous review:** its check of the newer `develop` commits compiled the changed sources but did not link them, so it did not find the `test_json_builder` failure, which #9330 had already caused at that point. The same limit applies to the check of the 4 newer commits above.

## Verification

All results are from a detached worktree at the pinned head. Release means `RelWithDebInfo` with `UNIT_TESTS=ON`, `-O2 -DNDEBUG -Wall -Wextra -Werror`, and no added warning suppression.

| Check | bison | Result |
| --- | --- | --- |
| Release, GCC 14.2.1, bundled libraries included | 3.0.5 | Passed, 0 GCC warnings |
| Release, GCC 11.5.0, bundled libraries included | 3.0.5 | Passed, 0 GCC warnings |
| Release, GCC 8.5.0 (Rocky Linux 8 container) | 3.0.4 | Passed, 0 GCC warnings |
| Debug, GCC 11.5.0 | 3.0.5 | Passed. GCC warns in `packer.hpp` and `log_recovery.c`, which the PR does not change |
| Release `ctest`, GCC 14.2.1 build | 3.0.5 | 143 tests: 139 passed, 3 skipped, 1 failed (existing failure, see below) |
| Debug `ctest`, GCC 11.5.0 build | 3.0.5 | 143 tests: 143 passed |
| `test_writeset`, run apart from `ctest` in both builds | | Passed |
| `test_json_builder` and `test_eval_prop`, GCC 11.5.0 Release build | 3.0.5 | Passed (13,191 and 380 assertions) |

**The failing test:** `test_oos_reference_errors`, case `GrowthFailureDiscardsPartialOutput`, in the Release build only. The PR did not cause it: the `develop` version of the test file, linked with the head library, fails in the same case.

`test_oos_vacuum_server` failed in the previous reviews and now passes in both builds. #9389 (CBRD-29089) fixed it on `develop`.

### CI

[Run 52282533534](https://github.com/CUBRID/cubrid/actions/runs/52282533534) tests this head. At about 20:52 on 2026-12-28, both builds, `test_medium`, `test_sql` and `test_sql_by_cci` had passed, and `test_shell` was still running. CI does not affect this verdict.

### Static analysis

`cubrid-static-check 111a57718ab7c9e478e3d1cbf40fa3fc17934187 bcb1396bef655b08808e97389b5ac98cc031750c`, with the GCC 11.5 compile database, exited 3.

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
cubrid-tc-rules-check origin/tc/pr-9436 (853314be12) vs origin/develop (merge-base 416a2dd024)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped

cubrid-tc-rules-check origin/tc/pr-9436 (c5bfad8b8a) vs origin/develop (merge-base 6af3f2e033)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

## Coverage

| Scope | Reviewer | Result |
| --- | --- | --- |
| The merge, semantic conflicts with `develop`, and the `er_clear ()` definition | Delta reviewer (sonnet) | Complete, no candidate finding |
| The files whose changes are the same as in attempt 2 | Two reviewers of attempt 2 (opus, sonnet) | Complete. The [safety facts](code-review-pr9436-ba41e7c96a.md#safety-facts) still apply |
| Builds, unit tests, static analysis, probes, newer `develop` commits | Coordinator | Complete |

The coordinator repeated the reviewer's `er_clear ()` probes and tested the cast separately. The reviewer rejected five failure hypotheses, among them a leftover of the heap area and a broken pairing of `calloc ()` and `free ()`.

**Not verified:**

- Windows was not compiled.
- HA regression suites were not run. SQL, medium and shell run only in CI.
- No broker, `cub_master` or HA pair was run, and `ux_internal_lob_read ()` was not called by a driver. The claims there rest on source arguments.
- The GCC 11.5 and 8.5 Release builds were not run through the full `ctest`.

These limits are optional evidence and do not require another review.

## Budget

Bounded mode without a hard cap. One reviewer ran once with a target of about 15 minutes. It took 11 minutes and used about 203,000 tokens. Coordinator usage was not measured.
