# Code review: CUBRID PR #9617 at `2df52a77b1` (CBRD-28818)

**Question:** does [PR #9617](https://github.com/CUBRID/cubrid/pull/9617) fix the GCC 14 Release (`-Werror`) build failure in `src/sp/pl_executor.cpp` without introducing defects or changing runtime behavior?

**Answer:** yes. Removing `std::move` around the prvalue `pack_data_block (error)` clears `-Werror=pessimizing-move` under GCC 14.2.1 Release while preserving identical C++17 value, ownership, and error-handling semantics. No defect was found.

| Field | Value |
| --- | --- |
| Verdict | `no-confirmed-findings`: P0 0, P1 0, P2 0, P3 0 |
| Follow-up review required | No |
| Developer decision required | No |
| Head | `2df52a77b1ff5cac5dc71ac9266f813080fcca69` |
| Base | `1a438515fc1c2e40671256cb79288aa5cd263b5b` (`develop`) |
| Merge base | `ba3bd0ef6c4df2fe232b1dfd0241ae7eae6b5657` |
| Comparison | `git diff ba3bd0ef6c4df2fe232b1dfd0241ae7eae6b5657 2df52a77b1ff5cac5dc71ac9266f813080fcca69`, 1 file, +1/-1, SHA-256 `c9362b4973738b8f27b43a0577cb5073ec5a151a100d4c285f5dc88adfef1691` |
| Review date | 2026-12-29 (Asia/Seoul), attempt 1 |
| Author | `vimkim`. The reviewing account is the same, so no formal GitHub review is submitted |

## Scope and change summary

This review covers `CUBRID/cubrid#9617` (`[CBRD-28818] Fix GCC 14 release build failure in pl_executor.cpp`), intended for engine reviewers and `cubrid-pr-flow`. The diff modifies one line in [`executor::callback_change_exec_rights ()`](https://github.com/CUBRID/cubrid/blob/2df52a77b1ff5cac5dc71ac9266f813080fcca69/src/sp/pl_executor.cpp#L1148):

```diff
-    cubmem::block blk = std::move (pack_data_block (error));
+    cubmem::block blk = pack_data_block (error);
```

That line was introduced in `#7566` (`a9ef05ae13`, CBRD-26072) after `#9436` (`ba3bd0ef6c`) fixed the earlier GCC 8/11/14 Release failures. Under Linux Release/RelWithDebInfo flags (`-Wall -Werror ... -Wextra`, [`CMakeLists.txt`](https://github.com/CUBRID/cubrid/blob/2df52a77b1ff5cac5dc71ac9266f813080fcca69/CMakeLists.txt#L644-L646)), `-Wall` enables `-Wpessimizing-move`, which GCC 14 promotes to a build-stopping error when `std::move` wraps a temporary prvalue.

## Confirmed findings

None (`P0: 0`, `P1: 0`, `P2: 0`, `P3: 0`).

## Safety facts and effects outside the diff

| Behavior / Consumer | Safety fact | Owner & Pinned Locations | Evidence Level & Tested Conditions | Remaining Uncertainty |
| --- | --- | --- | --- | --- |
| `blk` initialization, ownership, and cleanup in `executor::callback_change_exec_rights ()` | Under C++17 (`-std=c++17` / `/std:c++17`, [`CMakeLists.txt`](https://github.com/CUBRID/cubrid/blob/2df52a77b1ff5cac5dc71ac9266f813080fcca69/CMakeLists.txt#L236)), [`pack_data_block ()`](https://github.com/CUBRID/cubrid/blob/2df52a77b1ff5cac5dc71ac9266f813080fcca69/src/communication/network_callback_sr.hpp#L43-L50) returns a `cubmem::block` prvalue directly into `blk` via guaranteed copy elision. [`cubmem::block`](https://github.com/CUBRID/cubrid/blob/2df52a77b1ff5cac5dc71ac9266f813080fcca69/src/base/mem_block.hpp#L58-L77) is a two-field (`dim`, `ptr`) non-RAII move-only struct whose move constructor ([`mem_block.hpp`](https://github.com/CUBRID/cubrid/blob/2df52a77b1ff5cac5dc71ac9266f813080fcca69/src/base/mem_block.hpp#L265-L272)) has no side effects beyond copying and zeroing the source; `new char[]` (`STANDARD_BLOCK_ALLOCATOR`), `send_data_to_java (blk)` (`const cubmem::block &`), `blk.freemem ()` (`delete[]`), and exception boundaries remain identical. | Systems + Coordinator; [`pl_executor.cpp`](https://github.com/CUBRID/cubrid/blob/2df52a77b1ff5cac5dc71ac9266f813080fcca69/src/sp/pl_executor.cpp#L1125-L1158), [`network_callback_sr.hpp`](https://github.com/CUBRID/cubrid/blob/2df52a77b1ff5cac5dc71ac9266f813080fcca69/src/communication/network_callback_sr.hpp#L43-L50), [`mem_block.hpp`](https://github.com/CUBRID/cubrid/blob/2df52a77b1ff5cac5dc71ac9266f813080fcca69/src/base/mem_block.hpp#L265-L311) | Level 4 (GCC 14.2.1 & GCC 11.5.0 Release compile of `cubridsa` and `cubrid` `pl_executor.cpp` objects passed with 0 warnings; GCC 14.2.1 base compile failed at line 1148 with `-Werror=pessimizing-move`) | Runtime PL/CSQL execution of `callback_change_exec_rights` is not replayed locally; covered by C++17 language guarantees and source equivalence. |
| Remaining `pack_data_block` and `std::move` sites in `src/sp/` & CUBRID GNU indent style | All 10 other `pack_data_block` call sites in `src/sp/` already omit `std::move`; all 5 remaining `std::move` sites in `src/sp/` operate on lvalues (`payload_blk`, `blk`, `m_session_connections.front()`, `conn`, `compile_response.correlation_uses`). Line 1148 uses 4-space indentation and GNU space before `(` matching sibling line 1185. | Systems + Coordinator; [`pl_executor.cpp`](https://github.com/CUBRID/cubrid/blob/2df52a77b1ff5cac5dc71ac9266f813080fcca69/src/sp/pl_executor.cpp#L1148), [`pl_session.cpp`](https://github.com/CUBRID/cubrid/blob/2df52a77b1ff5cac5dc71ac9266f813080fcca69/src/sp/pl_session.cpp#L342) | Level 3 (`rg` audit across `src/sp/` and `src/`, byte-level indent check) + Level 4 (`cubrid-static-check` cppcheck/CPD/lizard/head clang-tidy clean) | Other subsystems outside `src/sp/` were not compiled locally in this review. |

*Pre-existing note (unchanged by this PR):* if `m_stack->send_data_to_java (blk)` throws `cubmem::bad_block_alloc`, `blk.freemem ()` is skipped because `cubmem::block` has no destructor. This matches every other `callback_*` method in `src/sp/pl_executor.cpp` and is not introduced or altered by PR #9617.

## Unverified risks and dropped candidates

- **Unverified risks:** None (`0`).
- **Dropped candidates:** `0` candidates dropped. The Systems reviewer formulated and disproved 5 hypotheses (`H1` non-trivial `block` move constructor side effects, `H2` return type mismatch from `pack_data_block`, `H3` altered `is_valid ()`/`error` behavior, `H4` pre-C++17 build configuration, `H5` remaining prvalue `std::move` in `src/sp/`).

## Newer `develop` commits

Between merge base `ba3bd0ef6c` and PR base `1a438515fc`, `develop` advanced by 2 commits (`67058e4b56` `[CBRD-29333]` and `1a438515fc` `[CBRD-29328]`), touching only `src/optimizer/*` and `src/storage/page_buffer.{c,h}`. `git merge-tree --write-tree --merge-base=ba3bd0ef6c4df2fe232b1dfd0241ae7eae6b5657 1a438515fc1c2e40671256cb79288aa5cd263b5b 2df52a77b1ff5cac5dc71ac9266f813080fcca69` exited `0` (resulting tree `2bfd8e2b9e30d8970d55b63b2a6e4c3fafd1ea35`) with zero conflicts and zero semantic overlap.

## Verification

All coordinator checks ran against a clean checkout at `2df52a77b1ff5cac5dc71ac9266f813080fcca69` using out-of-tree Release builds (`RelWithDebInfo`, `-O2 -DNDEBUG -Wall -Wextra -Werror`, `WITH_CCI=true`, `SUPPORT_XA=true`, `UNIT_TESTS=OFF`, `bison 3.0.5`).

| Check | Configuration / Revision | Result |
| --- | --- | --- |
| GCC 14.2.1 Release compile (`cubridsa` & `cubrid` `pl_executor.cpp` objects) | Head `2df52a77b1`, `/opt/rh/gcc-toolset-14/root/usr/bin/g++` | Passed (`EXIT=0`, 0 warnings) |
| GCC 14.2.1 Release base failure repro (`ba3bd0ef6c:src/sp/pl_executor.cpp`) | Merge base `ba3bd0ef6c`, exact `cubridsa` flags without ccache | Failed as expected (`EXIT=1`, `error: moving a temporary object prevents copy elision [-Werror=pessimizing-move]` at line 1148) |
| GCC 11.5.0 Release compile (`cubridsa` & `cubrid` `pl_executor.cpp` objects) | Head `2df52a77b1`, `/usr/bin/g++` | Passed (`EXIT=0`, 0 warnings) |
| Mergeability with `develop` (`1a438515fc`) | `git merge-tree --write-tree` | Passed (`EXIT=0`, tree `2bfd8e2b9e30d8970d55b63b2a6e4c3fafd1ea35`) |

```text
/tmp/review-pr-9617/pl_executor_base.cpp: In member function ‘int cubpl::executor::callback_change_exec_rights(cubthread::entry&, packing_unpacker&)’:
/tmp/review-pr-9617/pl_executor_base.cpp:1148:35: error: moving a temporary object prevents copy elision [-Werror=pessimizing-move]
 1148 |     cubmem::block blk = std::move (pack_data_block (error));
      |                         ~~~~~~~~~~^~~~~~~~~~~~~~~~~~~~~~~~~
/tmp/review-pr-9617/pl_executor_base.cpp:1148:35: note: remove ‘std::move’ call
cc1plus: all warnings being treated as errors
```

### Static analysis

`cubrid-static-check` ran with the GCC 11.5 Release compile database on `1a438515fc..2df52a77b1` (merge base `ba3bd0ef6c`, 1 changed file: `src/sp/pl_executor.cpp`) and exited `3`:

| Check | New findings | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 24 s |
| clang-tidy (`bugprone-*`) | 0, **incomplete** | 12 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of `src`) | 0 | 18 s |
| Function complexity (lizard) | 0 flagged (`cubpl::executor::callback_change_exec_rights`, CCN 5, length 31) | 1 s |

**Coverage limit (exit 3):** `clang-tidy` could not compare base vs. head cleanly because base `src/sp/pl_executor.cpp` failed to parse with `1` compile error at line `1148` (`moving a temporary object prevents copy elision`). On head `2df52a77b1`, `src/sp/pl_executor.cpp` parsed with `0` compile errors and `0` `bugprone-*` findings (`0 head findings not compared`).

### Testcase PRs

Both linked testcase PRs have `0` changed files against `develop`, so there is no testcase content to judge against the `sql/` or `shell/` rulebooks:

- [CUBRID/cubrid-testcases#5551](https://github.com/CUBRID/cubrid-testcases/pull/5551) (`tc/pr-9617`, `ec165b1843cb9ee4042df1f55a0bb29474da96f1`)
- [CUBRID/cubrid-testcases-private-ex#6336](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6336) (`tc/pr-9617`, `100bab62a27c165f8ae54d19ba04d2984572f030`)

```text
cubrid-tc-rules-check origin/tc/pr-9617 (ec165b1843) vs origin/develop (merge-base 0b41f45f0d)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.

cubrid-tc-rules-check origin/tc/pr-9617 (100bab62a2) vs origin/develop (merge-base e650aa0b77)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

### CI snapshot

At review time, GitHub checks (`code-style`, `cppcheck`, `license`, `memory-monitor-check`, `pr-style`, `Check TC PRs`, `Greptile Review`) and `gha-ci` [run 52461343481](https://github.com/CUBRID/cubrid/actions/runs/52461343481) `build (debug)` and `build (release)` passed; `test_medium`, `test_sql`, `test_sql_by_cci`, and `test_shell` were still `PENDING`. CI results do not alter this code-review verdict.

## Coverage and limits

| Role / Scope | Reviewer / Owner | Result |
| --- | --- | --- |
| Systems (`src/sp/pl_executor.cpp`, `network_callback_sr.hpp`, `mem_block.{hpp,cpp}`, `CMakeLists.txt`, `ba3bd0ef6c..1a438515fc`) | Systems reviewer (`research`, `Gemini Neon (High)`) | Complete, 0 candidate findings |
| Out-of-tree GCC 14.2.1 / 11.5.0 Release compiles, GCC 14 base failure repro, `cubrid-static-check`, `cubrid-tc-rules-check`, `git merge-tree` | Coordinator | Complete (with static-check exit 3 base-parse limit documented above) |
| Concurrency, Storage and performance, Recovery, HA | Marked N/A | Code-based exclusion: 1-line prvalue `std::move` removal in `callback_change_exec_rights ()` alters no locks, I/O, WAL/undo, or replication |

**Not verified locally in this review:**

- Full binary linking (`cub_server`, `cubridsa`, unit tests), Debug build, GCC 8.5, and Windows MSVC builds were not executed locally (PR #9617 description reports local GCC 11.5/14.2 full Release builds and `test_json_builder`/`test_eval_prop` at tree-identical `90a62138ae`; `gha-ci` `build (debug)` and `build (release)` also passed).
- `ctest`, `test_sql`, `test_medium`, `test_shell`, and live `callback_change_exec_rights ()` runtime execution were not run locally.
- `cubrid-static-check` exited `3` for `clang-tidy` base-vs-head comparison because the unpatched base line fails to compile under `-Wpessimizing-move`.

These limits do not leave an unverified material risk for this 1-line copy-elision fix; `Follow-up review required: no`.

## Budget accounting

- **Budget mode:** Bounded (default; no hard spending cap was enforced by the harness).
- **Planned & actual agents:** `1` specialist reviewer (`research`, `Gemini Neon (High)`), `0` retries, plus coordinator verification.
- **Targets vs. outcome:** Reviewer target ~10 min read-only inspection (met; 1 call, no subagent expansion). Coordinator verification reservation covered GCC 14.2.1/11.5.0 object compiles, base repro, `cubrid-static-check`, `cubrid-tc-rules-check`, adjudication, and publication.
- **Usage telemetry:** Token and quota usage per agent is unavailable from this harness (`unknown`).
