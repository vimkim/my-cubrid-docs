# Code review: CUBRID/cubrid#9311 (CBRD-29074) at head 0e785523b7

Review goal: find defects in PR #9311, "[CBRD-29074] Fix integer overflow in OOS stub offset bounds checks", at the pinned head `0e785523b7`. This round follows the review of `1107f595d3`. That commit is byte-identical to `a925963344`, the commit the [previous report](code-review.md) reviewed. The new commit is `0e785523b7`, "Locate each OOS stub once on expand and test the first-offset check". It addresses that report's P3 notes T1–T4.

**Result: `no-confirmed-findings`.** No P0, P1 or P2 defect was found, and the new commit changes no behavior:

- A side-by-side probe ran the previous and the new code over 2.3M random records. Results, error codes and error arguments matched in every case.
- At the head, all 10 tests in `test_oos_boundaries` pass.
- With the first-offset check disabled, the new death-test case fails. So the new test catches the check it was written for.

The four previous P3 notes are resolved, apart from some optional coverage gaps. Two P3 notes remain, both optional. **Follow-up review required: no.**

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR [#9311](https://github.com/CUBRID/cubrid/pull/9311), draft, base `develop` |
| Base SHA | `a121b471cc39812e3fa97768223e949a0306d9d5` |
| Head SHA | `0e785523b71adc9907b6246d9125a8c1950d3fba` |
| Merge base | `a121b471cc39812e3fa97768223e949a0306d9d5` |
| Comparison | `git diff a121b471cc39812e3fa97768223e949a0306d9d5 0e785523b71adc9907b6246d9125a8c1950d3fba`, patch SHA-256 `7b0474b0…2abc1a` |
| Incremental delta | `git diff 1107f595d3def3dcfe6e9194fab514ef2747458d 0e785523b71adc9907b6246d9125a8c1950d3fba`, SHA-256 `a5fa5ae3…6b5`. `git range-diff` shows commit 1 (`1107f595d3`) unchanged (`=`) and commit 2 (`0e785523b7`) new. |
| Changed files (whole PR) | `src/storage/heap_file.c` (+5/−3), `src/storage/heap_oos.cpp` (+59/−27), `unit_tests/oos/test_oos_boundaries.cpp` (+147/−0); no renames, deletions, submodule or binary changes |
| Changed files (delta) | `src/storage/heap_oos.cpp`, `unit_tests/oos/test_oos_boundaries.cpp`. `heap_file.c` and `object_representation.h` are byte-identical to `1107f595d3`. |
| Linked TC PRs | [cubrid-testcases#5176](https://github.com/CUBRID/cubrid-testcases/pull/5176) at `beb52348d4`, [cubrid-testcases-private-ex#5922](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5922) at `88d190a3cd`. Both have 0 changed files. |
| Snapshot rechecked | Base and head were unchanged when rechecked before publication. |
| Specification | JIRA CBRD-29074. Its definition of done: reject case 1 and case 2, keep the results for a valid stub and a truncated stub, and cover the four inputs with an OOS unit test. The previous round confirmed this for the first commit. |

## What the new commit changes

1. **`heap_oos_read_stub()`** ([heap_oos.cpp:607-630](https://github.com/CUBRID/cubrid/blob/0e785523b71adc9907b6246d9125a8c1950d3fba/src/storage/heap_oos.cpp#L607-L630)) now takes the stub pointer that `heap_recdes_get_oos_inline_stub()` already located. It reads the stub through a 24-byte `OR_BUF` (`or_init (&buf, stub, OR_OOS_INLINE_SIZE)`). Before, the buffer ended at the record end, and an `endptr - ptr < 24` guard came first.
2. **New static `heap_oos_decode_located_stub()`** ([heap_oos.cpp:1226-1259](https://github.com/CUBRID/cubrid/blob/0e785523b71adc9907b6246d9125a8c1950d3fba/src/storage/heap_oos.cpp#L1226-L1259)) is the decode body split out of `heap_oos_parse_inline_stub()`. The latter now locates the stub and calls it ([heap_oos.cpp:1200-1217](https://github.com/CUBRID/cubrid/blob/0e785523b71adc9907b6246d9125a8c1950d3fba/src/storage/heap_oos.cpp#L1200-L1217)).
3. **`heap_oos_parse_stubs()`** ([heap_oos.cpp:726-771](https://github.com/CUBRID/cubrid/blob/0e785523b71adc9907b6246d9125a8c1950d3fba/src/storage/heap_oos.cpp#L726-L771)) decodes an ordinary OOS stub directly from the field it located. It no longer calls `heap_oos_parse_inline_ref()`, which located the same field a second time. On failure it sets `ER_HEAP_OOS_BAD_INLINE_HEADER` with the OID itself, as `heap_oos_parse_inline_ref()` did.
4. **`heap_oos_compute_layout()`**: the first-offset `assert_release` now carries the message "first VOT offset inside the offset table".
5. **`test_oos_boundaries.cpp`** has these test changes:
   - The case label was renamed to "start offset whose end wraps" (T1).
   - Pointers are now compared as `const void *` (T2).
   - `<initializer_list>` is included, and the `setrlimit` result is cast to `(void)` (T4).
   - A shared `expect_layout_rejected` lambda was added.
   - A new case reaches the `first_off < src_vot_bytes` branch directly (T3). Its first entry, `4`, lies inside the 12-byte offset table, and its OOS stub at location 1 is valid.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`, with `blocking_count = 0`.
- **Follow-up review required: no.** All planned coverage is complete, and no material safety fact is unverified. The open items are optional P3 notes.
- **Formal GitHub review:** none was submitted. The PR author (`vimkim`) is the authenticated reviewer account, and GitHub does not let an author approve or request changes on their own PR. The Korean summary comment is the last GitHub write.

## Status of the previous P3 notes

| ID | Previous note | Status at `0e785523b7` |
|---|---|---|
| T1 | Case label "start offset 24 below the wrap" did not match `2147483640` | **Resolved:** renamed to "start offset whose end wraps" (`test_oos_boundaries.cpp:301`). |
| T2 | `ASSERT_EQ` on `char *` would print an out-of-record pointer as a C string | **Resolved:** compared as `(const void *)` (`:314-315`). |
| T3 | Coverage gaps | **Partly resolved:** a direct `first_off < src_vot_bytes` case was added and checked by mutation. The remaining gaps are carried as N1. |
| T4 | Each ordinary stub located twice; redundant `endptr - ptr < 24` guard; `oid_Null_oid` in the error; test hygiene | **Resolved:** each stub is located once, and the guard is gone. `<initializer_list>` and `(void) setrlimit` were added. The `oid_Null_oid` in the locator-failure error is kept on purpose: no stub was read, so there is no OID. The new comment says so. |

## Confirmed findings

None at P0, P1 or P2.

### Minor, non-blocking notes (P3)

| ID | Location | Note | Suggested action |
|---|---|---|---|
| N1 | `test_oos_boundaries.cpp` | Coverage gaps carried from T3 remain. No test sends an Internal LOB stub through `heap_oos_parse_stubs()`. There is no overflow case at `location > 0`, no 1- or 2-byte offset table, no MVCC header, and no variant with an `INT_MIN` first offset. Fuzzing (below) covers the 4-byte, MVCC-header and Internal LOB cases, but ctest does not. The new first-offset case guards the rewritten check. Base sources reject that record too, with a different assert message, so the case is not a regression test for the overflow itself. | Optional extra cases. |
| N2 | [heap_oos.cpp:1206-1209, 1236-1239](https://github.com/CUBRID/cubrid/blob/0e785523b71adc9907b6246d9125a8c1950d3fba/src/storage/heap_oos.cpp#L1200-L1243); `test_oos_boundaries.cpp:367` | `heap_oos_parse_inline_stub()` initializes its outputs, and `heap_oos_decode_located_stub()` initializes them again. The first set is still needed for the locator-failure return, so this is harmless. The `[&]` capture of `expect_layout_rejected` is broader than it needs to be. | No action needed. |

## Safety facts and effects outside the diff

| Behavior | Fact that makes it safe | Source | Evidence level |
|---|---|---|---|
| `heap_oos_parse_stubs()` gives the same results as at `1107f595d3` | The second locator call in the old path used the same `RECDES` and index. The locator is a pure function of the record bytes, so it returned the same `stub` the first call had already validated. The decode body is textually identical. The failure `er_set` uses the same error id and the same `oos_refs[i].head_oid`. `stub_kind` is overwritten with the value it already held, and nothing reads it afterwards. | heap_oos.cpp:726-771, 1200-1259, 1267-1275 | 4: a side-by-side harness ran both versions on the same records, with the functions extracted verbatim from `git show` and built against real headers in a debug build. 2,000,000 random records gave 0 mismatches in return code, `er_set` id and arguments, and outputs, plus 0 mismatches in 34M+ `parse_inline_stub` calls. The coordinator's replay, 300,000 records with seed 11, also gave 0 mismatches. A copy altered to report `oid_Null_oid` was caught (1,344 and 8,277 mismatches), so the harness can see the difference. |
| The 24-byte `OR_BUF` never underflows for a stub the locator accepts | `or_get_oos_stub()` reads `or_get_oid` (8 bytes) and two `or_get_bigint` (8 bytes each), exactly 24 bytes. These readers have only a debug `assert(ptr + N <= endptr)` and no error/longjmp path. The old `endptr` was the record end, at or past `stub + 24`, so no input reads differently. `OR_GET_VAR_OFFSET` masks the low 2 bits, so the stub stays 4-byte aligned. | object_representation.h:1557, 1853, 1956, 2697 | 3, plus 4 (debug asserts held in the probes) |
| The callers of `heap_oos_parse_inline_stub()` are unaffected | It still initializes its outputs before the locator. A locator failure returns `ER_FAILED` with a NULL OID, a NULL stamp, `kind = OOS` and `length = 0`, as before. | heap_file.c:15809, 21060, 38462; heap_oos.cpp:115, 1187 | 4 (sentinel-filled outputs compared over every `expect_kind` and `loc ∈ [-1, n_var]`) |
| No record the engine writes is rejected | The writer starts values after the offset table (`first_off ≥ src_vot_bytes`), and each OOS entry is followed by exactly `OR_OOS_INLINE_SIZE` bytes. Offsets increase and end at the value end. The client writer (`load_object.c:532-538`) does the same. The delta changes neither acceptance nor rejection, so the previous round's clearance of `1107f595d3` carries over. | heap_file.c:17651-17720; load_object.c:505-540 | 3, plus 4 for the valid expansion in the probe and the passing `StoredVotBoundariesAndExpandedValuesPreserveMixedRows` |
| No corrupted 4-byte offset makes expansion read or copy outside the record | **Stub reads:** the locator bounds each stub to `[header + (location+2)*offset_size, length − 24]`, with comparisons that cannot overflow. Reads are capped at 24 bytes. **Copies:** `compute_layout` enforces `first_off ≥ src_vot_bytes` and, for each pair, `this_off ≤ next_off ≤ length − header`. So the fixed/bitmap copy and every inline copy stay inside `[record, record + length)`. | heap_oos.cpp:826-876, 940-995; heap_file.c:13109-13146 | 3 for the copy bounds, plus 4 from fuzzing at the head. ASan, with exact-size buffers: 3 × 300,000 records, 0 reports. valgrind against the head `libcubridsa`: 156,000 records over 6 runs, MVCC header sizes 8–32, n_var 1–3, 0 errors. 1- and 2-byte widths are covered by argument only. |
| The first-offset check is necessary, and the new test case catches it | The locator inspects only OOS-flagged entries, so it cannot see a non-OOS first entry at offset 4. Without the check, `fixed_bitmap_bytes = −8`, and the expansion silently overwrites the destination offset table and returns `rc = 0`. With an `INT_MIN` first entry, the result is an invalid read or write, or SIGSEGV. | heap_oos.cpp:826-840 | 4: the reviewer probe gave `rc = 0` and a corrupt 21-byte record. The coordinator's mutant ctest is below. |

Concurrency, recovery and HA are not applicable. The delta changes only static decode helpers and tests. The PR as a whole remains a pure in-memory bounds check on a record image the caller already copied or latched. It changes no lock, latch, log record, undo or redo, replication or on-disk format. The CDC consumer `cdc_expand_oos_record()` only passes the error code on, as before.

## Coverage

| Path / invariant | Reviewer (model) | Evidence | Result |
|---|---|---|---|
| `heap_oos.cpp`: `heap_oos_read_stub`, `heap_oos_parse_stubs`, `heap_oos_parse_inline_stub`, `heap_oos_decode_located_stub`, `heap_oos_parse_inline_ref`; equivalence to `1107f595d3` | Systems + Storage (opus) | Differential harness, ASan, syntax compile under the SA and SERVER flags | Pass |
| `or_get_oos_stub` read width and the 24-byte `OR_BUF` | Systems + Storage | Source trace, debug asserts in the probes | Pass |
| Callers of `heap_oos_parse_inline_stub` (`heap_file.c:15809, 21060, 38462`; `heap_oos.cpp:115, 1187`) | Systems + Storage | Sentinel-output equality | Pass |
| `heap_oos_compute_layout` first-offset branch; the new death-test case | Callers + Tests (sonnet), coordinator | Hand trace of the helper bytes, probe against the head lib, coordinator mutant ctest | Pass |
| `test_oos_boundaries.cpp`: labels, casts, lambda captures, `record.length`, death-test regexes, NDEBUG branch, registration | Callers + Tests | Recomputed arithmetic, gtest `ContainsRegex` semantics, the NDEBUG `assert_release` macro spliced into a copy of `heap_oos.cpp`, `CMakeLists.txt:59, 380-381` | Pass. The test file's NDEBUG branch was not compiled. |
| `heap_file.c` `heap_recdes_get_oos_inline_stub` | Previous round. Unchanged in the delta. | `git diff --quiet 1107f595d3 0e785523b7 -- src/storage/heap_file.c` exit 0 | Carried |
| **Shared challenge**, answered independently by both seats: after the delta, can a record the engine writes be rejected, or can a corrupted 4-byte offset still make expansion read or copy outside the record? | Systems + Storage (opus); Callers + Tests (sonnet) | Opus: the differential probe shows no change in acceptance, plus the writer argument and ASan fuzz. Sonnet: the writer argument plus valgrind fuzz against the real head lib. | Both answered no, with no counterexample |
| Concurrency, Recovery, HA | none (not applicable) | See the reason above | N/A |
| Linked TC PRs | coordinator | Checker and rulebook reading (below) | Pass |

## Checks run

| Check | Revision and configuration | Result | Evidence |
|---|---|---|---|
| Configure and build `test_oos_boundaries` | head `0e785523b7`, preset `debug_gcc_unit` (GCC, debug, `UNIT_TEST_OOS=ON`) | Passed (exit 0) | run dir `evidence/build-test_oos_boundaries-head*.log` |
| Full build and install into a disposable prefix (needed by the `oos_setup_db` fixture) | head, debug | Passed after switching to JDK 17. The first attempt failed only in the Gradle `pl_build` step, because the host's default JDK 27 is not supported by Gradle 8.1. This is an environment problem, not the PR. A stale prefix copied from the previous run failed `createdb` on a `prm_Def` size mismatch, so it was replaced. | `evidence/build-all-head*.log`, `evidence/install-head.log` |
| `ctest --no-tests=error -R '^test_oos_boundaries$' -V` (with the `oos_setup_db`/`oos_cleanup_db` fixture) | head, debug | **Passed, 10/10**, including `CorruptedFourByteOffsetsNearIntMaxDoNotLocateAStubOutsideTheRecord` and `ExpandRejectsCorruptedFourByteOffsetsInsideTheRecord`. Both `EXPECT_DEATH` messages matched. ctest exit 0. | `evidence/ctest-test_oos_boundaries-head-verbose.log` |
| Mutant ctest: the head with `if (false && first_off < state->src_vot_bytes)` | disposable detached worktree at the head, debug | **Failed as expected:** `test_oos_boundaries.cpp:379` → "Death test: expand_without_core () Result: failed to die." This came from the new call at `:397`. The other 9 tests passed. ctest exit 8. | `evidence/mutant-first-off.diff`, `evidence/mutant-ctest-verbose.log` |
| `cubrid-static-check a121b471cc 0e785523b7` | head compile database | 0 new findings from cppcheck (finished this time, 51 s), clang-tidy (bugprone-*), CPD and lizard. CCN: `heap_oos_parse_inline_stub` 9→2, `heap_oos_read_stub` 7→6, new `heap_oos_decode_located_stub` 8. Nothing was flagged. | `evidence/static-check.md` |
| Coordinator replay of the Systems differential harness | the reviewer's binaries | `diff_harness 11 300000`: 0 mismatches, exit 0. `diff_harness_mutant 11 50000`: 1,344 mismatches, exit 1, as designed. | `evidence/replay-diff_harness*.txt` |
| Reviewer probes against the head `libcubridsa` | debug | `valid` → rc 0, 25-byte expansion. `intmax_end` → assert at `:848`. `new_first4`, `first0`, `firstneg` and `firstintmin` → assert at `:835` with the new message. The coordinator read the raw output. | `reviewer-tests/evidence/run_head.txt` |
| Release (NDEBUG) branch of the death test | not built | **Not run as a build.** The reviewer spliced the NDEBUG `assert_release` macro into a copy of head `heap_oos.cpp`: `intmax_end` and `new_first4` gave `rc = -1`, and `valid` gave `rc = 0`, which is what the test's NDEBUG branch expects. | `reviewer-tests/evidence/run_ndassert.txt` |

All runtime checks used a disposable install prefix with its own `CUBRID_DATABASES` under the run directory. No shared install or database was touched.

### Linked testcase PRs

- `cubrid-tc-rules-check --repo <cubrid-testcases develop worktree> --pr 9311 --base origin/develop --fetch`:
  ```
  cubrid-tc-rules-check origin/tc/pr-9311 (beb52348d4) vs origin/develop (merge-base fda811f6d6)
  PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
  Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
  exit=0
  ```
- The same command on `cubrid-testcases-private-ex`:
  ```
  cubrid-tc-rules-check origin/tc/pr-9311 (88d190a3cd) vs origin/develop (merge-base 918bf363ba)
  PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
  Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
  exit=0
  ```
- I read the rulebooks at `origin/develop` before judging: `sql/AGENTS.md`, `sql/rules/test-perspectives.md` and `sql/rules/writing-rules.md`, then `shell/AGENTS.md`, `shell/rules/test-perspectives.md` and `shell/rules/writing-rules.md`.
- Neither TC PR changes a file, and both head SHAs are the same as in the previous round. There is no label, Coverage line, placement, file split, premise comment, known wrong result or answer file to judge, so there is **no rulebook breach**.
- The defect can only be reached through a corrupted record image. The engine PR body explains why no SQL or shell TC was added. The issue's definition of done asks for an OOS unit test, which this PR supplies and extends.
- Both rulebooks say to close an unchanged Draft TC PR. The user's personal testcase lifecycle policy overrides that: both TC PRs stay open until the final merge handoff (`/cubrid-pr-merge`), where `tc-branch-finalize` closes empty ones.

### Limitations

- The test file's NDEBUG branch was not built. It was checked through the macro splice and the source.
- 1- and 2-byte offset widths are covered by argument and the unchanged locator, not by fuzzing.
- There was no end-to-end server reproduction with a corrupted heap page. The fixed paths take a record image, and the unit tests and probes call them directly.
- UBSan was unavailable on the host (`libubsan.so` is missing). ASan and valgrind were used instead.

## Unverified risks and dropped candidates

- **Unverified material risks:** none.
- **Reviewer candidates:**
  - Systems + Storage raised 2 P3 style items (S1, S2). S1 became N2. S2, the `const char *` to `(char *)` cast, was dropped: it matches existing code at `heap_oos.cpp:718, 1019, 1123` and gives no warning under the project flags.
  - Callers + Tests raised 3 P3 observations (O1 to O3). O1 and O2 became N1, and O3 became part of N2.
  - Neither reviewer raised a P0–P2 candidate.
- **Rejected hypotheses:**
  - "The narrower 24-byte `OR_BUF` underflows for a valid stub": refuted, because exactly 24 bytes are read.
  - "Overwriting `stub_kind` changes control flow": refuted, because nothing reads it afterwards.
  - "The ordinary-stub failure reports a different OID": refuted by probe equality and the mutant detection.
  - "The new death-test record is rejected before `compute_layout`": refuted by the fetch trace and the assert line.
  - "Reassigning `bytes` leaves `record.data` dangling, or `record.length` stale": refuted.
  - "The death-test regex contains metacharacters": refuted.
- **Pre-existing issues outside the diff** (informational, unchanged, not attributed to this PR):
  - `heap_oos_parse_vot()` calls `reserve(capacity + 1)` before validating. A header larger than the record gives a negative capacity, and the resulting `std::length_error` escapes the catch, which handles only `bad_alloc`.
  - A 1–3 byte OOS-flagged record can over-read the header word.

  The previous report listed both. Both need a corrupted page or log image.

## Budget accounting

- **Mode:** bounded, the default. The user gave no absolute budget, so there was no hard cap, and targets were not enforced.
- **Agents:** 2 reviewers, launched once each with no retries:
  - Systems + Storage (opus), target about 20 minutes. Actual: 468 s and 112,807 subagent tokens (as reported by the harness). Target met.
  - Callers + Tests (sonnet), target about 20 minutes. Actual: 657 s and 201,067 subagent tokens. The reviewer itself estimated about 30 minutes, with optional fuzzing as the cause, so the target was slightly exceeded or unverifiable.
- **Coordinator:** two builds (the head unit target with the full install, and the mutant unit target), two ctest runs, static check, TC checkers, harness replay and consolidation. Coordinator token usage was not measured.
- Five roles were combined into two agents because the delta is small and local. Concurrency, Recovery and HA were marked not applicable, with the reason given above.

## Artifacts

- This report. The previous snapshot is [code-review.md](code-review.md), which reviewed `a925963344` and is identical to `1107f595d3`.
- Local run directory, with raw logs and reviewer evidence: `~/.local/state/cubrid-code-review/runs/pr-9311-0e785523b7-a3/`. It holds `manifest.md`, `patch.diff`, `delta.diff`, `reviewer-*/report.md`, `reviewer-*/evidence/` and `evidence/`.
