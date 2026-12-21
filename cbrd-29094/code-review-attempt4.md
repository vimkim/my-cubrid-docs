# Code review: CUBRID/cubrid#9305 (CBRD-29094), attempt 4 (head `3f035fc20b`)

This review covers [CUBRID/cubrid#9305](https://github.com/CUBRID/cubrid/pull/9305) at pinned head `3f035fc20b` (commit date 2026-12-21 20:14:04 +0900). `cubrid-pr-flow` requested this run as attempt 2 for PR `#9305` following [attempt 3 at head `b88ecd4737`](code-review-attempt3.md). Earlier rounds reviewed `bace2190b6` ([code-review.md](code-review.md)) and `dbb0e0042f` ([code-review-attempt2.md](code-review-attempt2.md)). Because the incremental diff `b88ecd4737..3f035fc20b` touches only 4 files (`+34/-12`), this round verifies the incremental fixes directly against pinned source, re-runs static analysis, codestyle, debug/release syntax checks, preprocessing, unit tests, `origin/develop` mergeability, and linked TC PR checks at `3f035fc20b`, and carries forward the runtime fault-injection evidence from [attempt 3](code-review-attempt3.md) for the unchanged engine paths.

**Result.** Zero confirmed findings (`P0`: 0, `P1`: 0, `P2`: 0, `P3`: 0; `blocking_count`: 0). Prior finding `F1` (`P3`, `new_nothrow` reporting `alloc_error.hpp` instead of the caller's location) and the GCC 8.5 `test_alloc_error` failure (`std::vector<char>::max_size () + 1` wrapping to `0`) are both resolved. Four non-blocking notes (`N1`–`N4`) and three pre-existing follow-up defects (`PRE-1`–`PRE-3`) remain.

## Verdict and follow-up

| Field | Value |
|---|---|
| Verdict | `no-confirmed-findings` (no blocking defect) |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| `blocking_count` | 0 |
| Follow-up review required | **no**. Both delta fixes (`new_nothrow` caller location and `std::vector<int>` for GCC 8.5) are verified at `3f035fc20b`, no regressions were introduced, and all assigned invariants remain satisfied. |
| Linked TC PRs | [cubrid-testcases#5170](https://github.com/CUBRID/cubrid-testcases/pull/5170) and [cubrid-testcases-private-ex#5916](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5916) both have 0 changed files. `cubrid-tc-rules-check` passes (see [Linked testcase PRs](#linked-testcase-prs)). |
| Formal GitHub review | Not submitted. The PR author (`vimkim`) is the authenticated account, and GitHub forbids `APPROVE`/`REQUEST_CHANGES` on one's own PR. |

## Pinned scope

| Item | Value |
|---|---|
| Head | `3f035fc20bd2f15c207fa9791f636fac5541fdee` |
| Base (`origin/develop` at snapshot) | `1f32e2d3516be2a2bf0ba20ae097b18d24333039` |
| Merge base (PR `baseRefOid`) | `3d41155f12ea968a2e2ff547ff21ad1d1be7dd56` |
| Prior reviewed head | `b88ecd4737945afbd3b23f0eeaced6abb90e851a` |
| Full PR comparison | `git diff 3d41155f12ea968a2e2ff547ff21ad1d1be7dd56 3f035fc20bd2f15c207fa9791f636fac5541fdee`: 16 files, +710/-29, patch sha256 `38fae45ac436b7bb7f7de5bf3bc14e0a1ae7e9e6bb3823aad9a7bb0197037df7` |
| Incremental delta | `git diff b88ecd4737945afbd3b23f0eeaced6abb90e851a 3f035fc20bd2f15c207fa9791f636fac5541fdee`: 4 files (`src/AGENTS.md`, `src/base/alloc_error.hpp`, `src/storage/file_io_backup.c`, `unit_tests/alloc_error/test_alloc_error.cpp`), +34/-12, patch sha256 `a4c551a910b788ec8cfd640edefff395e467f5339badf8e589eeb6fcc0ebf010` |
| Develop drift | `3d41155f12..1f32e2d351` touches `src/AGENTS.md`, `src/base/fault_injection.{c,h}`, `src/communication/network_interface_sr.cpp`, `src/executables/util_cs.c`, and `src/storage/file_manager.c` in unrelated regions (e.g., `fault_injection.h` adds `800002` and `900001`, non-overlapping with the PR's `100103` and `200005`; `CBRD-29134` updated new-file license header guidance in `src/AGENTS.md` without conflicting lines). `git merge-tree --write-tree origin/develop 3f035fc20b` exits `0` (`4dde9e0a49201ab040d3563be1263e6cadeb3f25`). |
| Snapshot | `2026-12-21T20:14:35+09:00` (Asia/Seoul). Base and head rechecked before publication. |

Changed paths (full PR): `src/base/alloc_error.hpp` (new), `src/base/fault_injection.{c,h}`, `src/storage/file_manager.c`, `src/storage/file_io_backup.c`, `src/communication/network_interface_sr.cpp`, `src/executables/util_cs.c`, `src/AGENTS.md`, `unit_tests/AGENTS.md`, `unit_tests/CMakeLists.txt`, `unit_tests/alloc_error/{CMakeLists.txt,test_alloc_error.cpp,test_main.cpp}`, and `{cs,sa,cubrid}/CMakeLists.txt`. No binaries, submodules, renames, or deletions.

## Prior-round resolution (`b88ecd4737` → `3f035fc20b`)

1. **Prior F1 (P3, `new_nothrow` caller location) — Resolved.**
   - `cubmem::new_nothrow` ([src/base/alloc_error.hpp:134](https://github.com/CUBRID/cubrid/blob/3f035fc20bd2f15c207fa9791f636fac5541fdee/src/base/alloc_error.hpp#L134)) now takes leading `(const char *file, int line, Args &&... args)` parameters and passes `(file, line)` to `set_out_of_memory_error (sizeof (T), file, line)` ([line 154](https://github.com/CUBRID/cubrid/blob/3f035fc20bd2f15c207fa9791f636fac5541fdee/src/base/alloc_error.hpp#L154)). Using explicit leading `ARG_FILE_LINE` parameters matches CUBRID's convention (`er_set`) and avoids variadic-template trailing-default issues and variadic-macro template-comma pitfalls.
   - `git grep -n new_nothrow 3f035fc20b` confirms every call site and doc reference was updated: [src/storage/file_io_backup.c:2100](https://github.com/CUBRID/cubrid/blob/3f035fc20bd2f15c207fa9791f636fac5541fdee/src/storage/file_io_backup.c#L2100), [src/AGENTS.md:52](https://github.com/CUBRID/cubrid/blob/3f035fc20bd2f15c207fa9791f636fac5541fdee/src/AGENTS.md#L52), header comment ([src/base/alloc_error.hpp:34](https://github.com/CUBRID/cubrid/blob/3f035fc20bd2f15c207fa9791f636fac5541fdee/src/base/alloc_error.hpp#L34)), and all tests in [unit_tests/alloc_error/test_alloc_error.cpp](https://github.com/CUBRID/cubrid/blob/3f035fc20bd2f15c207fa9791f636fac5541fdee/unit_tests/alloc_error/test_alloc_error.cpp).
   - **Evidence (level 4):** Preprocessed `SERVER_MODE` `file_io_backup.c` expands to `cubmem::new_nothrow<cubthread::entry_callable_task> (".../src/storage/file_io_backup.c", 2100, [session_p] ...)` while `new (std::nothrow) T (...)` inside `alloc_error.hpp` stays unrewritten by `memory_wrapper.hpp`. New unit test `"new_nothrow reports the caller's location"` ([test_alloc_error.cpp:284-300](https://github.com/CUBRID/cubrid/blob/3f035fc20bd2f15c207fa9791f636fac5541fdee/unit_tests/alloc_error/test_alloc_error.cpp#L284-L300)) passes for both `operator new (std::nothrow)` failure and constructor `std::bad_alloc`.

2. **GCC 8.5 `test_alloc_error` failure (`beyondykk9` / `hornetmj`) — Resolved.**
   - [unit_tests/alloc_error/test_alloc_error.cpp:189](https://github.com/CUBRID/cubrid/blob/3f035fc20bd2f15c207fa9791f636fac5541fdee/unit_tests/alloc_error/test_alloc_error.cpp#L189) replaces `std::vector<char> v;` with `std::vector<int> v;`.
   - On libstdc++ 8 (GCC 8.5), `std::vector<T>::max_size ()` returns `allocator_traits::max_size () = SIZE_MAX / sizeof (T)`. For `char`, `SIZE_MAX + 1` wrapped to `0`, making `v.reserve (0)` a no-op. For `int` (`sizeof (int) >= 2`, here `4`), `max_size () <= SIZE_MAX / 4`, so `v.max_size () + 1` never wraps to `0` and exceeds `max_size ()` on both libstdc++ 8 (`SIZE_MAX / 4`) and GCC 9+ (`PTRDIFF_MAX / 4`), throwing `std::length_error`.
   - **Evidence (level 4):** `test_alloc_error` compiled with `-std=c++17 -Wall -Wextra -Werror -Wno-unused -Wno-unused-parameter` on GCC 11.5.0 passes all **13 test cases / 45 assertions** in both debug (`-g`) and release (`-O2 -DNDEBUG`). (GCC 8.5 itself is not installed on this host; the non-wraparound invariant holds by type-size arithmetic above, and `hornetmj` previously verified `std::vector<int>` on GCC 8.5 in review feedback.)

## Confirmed findings

None (`P0`: 0, `P1`: 0, `P2`: 0, `P3`: 0).

## Non-blocking notes

- **N1 (client/server version skew; source only).** Carried from attempt 3: `cleanfiledb` now inspects `file_dump_file_list`'s return value; a newer client talking to an older server receives the old 4-byte reply, leaving the trailing error word in `reply` uninitialized (`network_interface_cl.c:13125-13142`, `network_cl.c:3555-3563`). Zero-initializing `reply` is a low-cost defensive hardening if mixed-patch installs are supported.
- **N2 (SA_MODE wording).** Carried from attempt 3: in `SA_MODE`, `outfp` is the real output stream, so partial list lines written before an error remain printed before `cleanfiledb` prints the error and exits `EXIT_FAILURE`. The PR body's "does not print a list cut short" holds for CS mode.
- **N3 (complexity).** `cubrid-static-check` at `3f035fc20b` still flags `fileio_start_backup_thread`: CCN `4 -> 12` (`+8`), length `37 -> 86` (`+49`). Extracting task creation and rollback into a static helper remains optional.
- **N4 (new-file license header convention from `CBRD-29134`).** After `CBRD-29134` (`#9312`) landed on `develop`, new files omit `Copyright 2008 Search Solution Corporation` (`docs/pull-requests.md`, `src/AGENTS.md`). The four new files in this PR (`src/base/alloc_error.hpp`, `unit_tests/alloc_error/{CMakeLists.txt,test_alloc_error.cpp,test_main.cpp}`) still include that line. The CI `license` job passes because `apache_src.txt` remains accepted; removing the Search Solution line is optional.

## Older defects on the same paths (not attributable to this PR)

| ID | Defect | Status |
|---|---|---|
| PRE-1 | `file_is_valid_heap_file` (`file_manager.c:11693-11712`) treats any `heap_get_class_record` result other than `S_SUCCESS` as "invalid class", including `S_ERROR` from I/O, page-fix, or allocation failures, allowing `cleanfiledb -c` to delete live files. | Follow-up [CBRD-29116](https://jira.cubrid.org/browse/CBRD-29116). Ensure `CBRD-29116` aborts the walk on `S_ERROR`. |
| PRE-2 | `logpb_backup` ignores every `fileio_backup_volume` error for the TDE keys volume (`log_page_buffer.c:8893-8899`), leaving an orphan `FILE_START`. | Tracked in [CBRD-29131](https://jira.cubrid.org/browse/CBRD-29131). |
| PRE-3 | `push_task` returns `void`; a stopped pool retires the task without running it or can throw from `std::deque`. | Tracked in [CBRD-29121](https://jira.cubrid.org/browse/CBRD-29121). |

## Safety facts and effects outside the diff

The delta `b88ecd4737..3f035fc20b` changes only `new_nothrow`'s signature (forwarding `file, line`), its backup call site (`file_io_backup.c:2100`), `src/AGENTS.md`, and `test_alloc_error.cpp`. It does not modify `file_manager.c`, `network_interface_sr.cpp`, `util_cs.c`, `fault_injection.{c,h}`, or `fileio_start_backup_thread`'s allocation/rollback/push logic.

| # | Safety fact | Owner / provenance | Evidence (level) |
|---|---|---|---|
| S1–S4, S6–S9 | Tracker walk unfix on error (S1), `-c` no partial deletion (S2), 8-byte `NET_SERVER_CLEANFILEDB_DUMP_FILE_LIST` reply (S3), `fileio_start_backup_thread` rollback without starting readers (S4), lambda lifetime/inline storage (S6), `restoredb` map insert rollback (S7), HA non-applicability (S8), release build `FI_TEST` elision (S9). | Carried from [attempt 3](code-review-attempt3.md) (`b88ecd4737`), delta verified non-impacting at `3f035fc20b`. | Attempt-3 level-5 FI 200005 / FI 100103 / no-FI replays + level-3 source arguments (`S7` unexecuted, no FI hook); `3f035fc20b` `-Werror` syntax checks confirm zero compilation issues across SA/SERVER/CS. |
| S5 | `new_nothrow` allocator pairing and caller location forwarding in `file_io_backup.c` | Coordinator at `3f035fc20b` | Level 4: `SERVER_MODE` preprocessed `file_io_backup.c` shows `cubmem::new_nothrow<cubthread::entry_callable_task> (".../src/storage/file_io_backup.c", 2100, ...)` and `new (std::nothrow) T (...)` unrewritten by `memory_wrapper.hpp`. `test_alloc_error` verifies `(file, line)` forwarding and `std::bad_alloc`/`std::length_error` translation. |

## Coverage and verification

Full per-path table: [code-review-coverage-attempt4.md](code-review-coverage-attempt4.md).

### Checks run at `3f035fc20b`

| Check | Command / setup | Result |
|---|---|---|
| `test_alloc_error` (Catch2 v2.11.3, GCC 11.5.0) | Compiled `unit_tests/alloc_error/{test_main.cpp,test_alloc_error.cpp}` in temp dir with `-std=c++17 -Wall -Wextra -Werror -Wno-unused -Wno-unused-parameter` using `-g` (debug) and `-O2 -DNDEBUG` (release); Catch2 include from `CBRD-29089` build tree | **Pass** in both modes: `All tests passed (45 assertions in 13 test cases)`, exit 0 (`evidence/unit-test-run.txt`) |
| Syntax & `-Werror` compile check | `compile_commands.json` flags + `-fsyntax-only -Werror` in debug and `-O2 -DNDEBUG` for `file_io_backup.c` (SA, SERVER), `file_manager.c` (SA, SERVER), `network_interface_sr.cpp` (SERVER), `util_cs.c` (SA, CS) | **Pass**, exit 0 for every TU/mode (`evidence/syntax-and-preproc.txt`) |
| `SERVER_MODE` preprocessor check | `g++ ... -DSERVER_MODE ... -E -P file_io_backup.c` | **Pass**: caller `"src/storage/file_io_backup.c", 2100` forwarded; `new (std::nothrow)` not macro-rewritten (`evidence/syntax-and-preproc.txt`) |
| Code style | `.github/workflows/codestyle.sh` on `alloc_error.hpp`, `file_io_backup.c`, `test_alloc_error.cpp` | **Pass**: 0 diff lines (`evidence/codestyle-check.txt`) |
| `cubrid-static-check` | `cubrid-static-check 3d41155f12ea968a2e2ff547ff21ad1d1be7dd56 3f035fc20bd2f15c207fa9791f636fac5541fdee --compile-db build_preset_debug_gcc/compile_commands.json` | cppcheck `0`, clang-tidy `0`, clones `0`; 1 complexity flag (`fileio_start_backup_thread` CCN 4→12, N3); exit 1 expected from complexity threshold (`evidence/static-check.md`) |
| `origin/develop` mergeability & FI IDs | `git merge-tree --write-tree origin/develop 3f035fc20b` + `git show` on `fault_injection.h` | **Pass**, exit 0 (`4dde9e0a49`), no semantic overlap or FI ID collision |
| GitHub CI checks on `3f035fc20b` | `gh pr checks 9305 --repo CUBRID/cubrid` | `Check TC PRs`, `code-style`, `cppcheck`, `license`, `memory-monitor-check`, `pr-style` all **pass**; `Greptile Review` pending |
| Linked TC PR rules | `cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/develop --pr 9305 --base origin/develop --fetch` | **Pass**, exit 0 (`evidence/tc-rules-check.txt`) |

### Limits

- `test_alloc_error` was run with GCC 11.5.0 locally (GCC 8.5 is not installed on this host; non-wraparound of `std::vector<int>::max_size () + 1` holds by `sizeof(int) > 1` and was previously verified on GCC 8.5 by `hornetmj`).
- Runtime FI 200005 / FI 100103 replays were not re-executed at `3f035fc20b`; they are carried forward from [attempt 3](code-review-attempt3.md) because `b88ecd4737..3f035fc20b` changes only the `ARG_FILE_LINE` arguments passed to `new_nothrow` in `file_io_backup.c` and leaves `file_manager.c`, `network_interface_sr.cpp`, `util_cs.c`, and `fault_injection.{c,h}` untouched.
- `restoredb` map-insert failure has no FI hook and remains source-checked at level 3.

## Linked testcase PRs

| PR | Base | Changed files | Rules check |
|---|---|---|---|
| [CUBRID/cubrid-testcases#5170](https://github.com/CUBRID/cubrid-testcases/pull/5170) (`tc/pr-9305`, `097607a06c`) | `develop` | 0 | PASS (output below) |
| [CUBRID/cubrid-testcases-private-ex#5916](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5916) (`tc/pr-9305`, `f802dea492`) | `develop` | 0 | nothing to check |

```
cubrid-tc-rules-check origin/tc/pr-9305 (097607a06c) vs origin/develop (merge-base fdb2eccda0)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

Both TC PRs have 0 changed files, so there are no labels, Coverage lines, answer files, placements, or premises to review. Because these error paths are reachable only via debug fault injection, testing lives in `unit_tests/alloc_error` and [fi-runtime-check.sh](fi-runtime-check.sh). Keep both TC PRs open until `/cubrid-pr-merge`.

## Budget accounting

- **Mode:** bounded. No explicit budget ceiling was given and no hard cap was enforced, so overshoot is possible.
- **Agents:** 1 coordinator (`Gemini Neon (High)`) performing direct incremental verification and carrying forward unchanged-file evidence from attempt 3's 3-reviewer run. Zero subagent retries or continuations.
- **Usage:** Measured account-wide quota attribution is unavailable because other sessions share the account (`unknown`).

## Artifacts

- Local run directory: `~/.local/state/cubrid-code-review/pr-9305-3f035fc20b/` (`manifest.md`, `patch.diff`, `delta.diff`, `files.txt`, `report.md`, `coverage.md`, `comment.md`, `verdict.json`, and `evidence/{tc-rules-check.txt,static-check.md,codestyle-check.txt,unit-test-run.txt,syntax-and-preproc.txt}`).
- Essential verification results are summarized inline in this report.
