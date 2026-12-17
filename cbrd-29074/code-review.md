# Code review: CUBRID/cubrid#9311 (CBRD-29074) — OOS stub offset bounds checks

Review goal: find defects in PR #9311, "[CBRD-29074] Fix integer overflow in OOS stub offset bounds checks", at the pinned head. The PR rewrites the bounds checks that find an OOS inline stub and lay out an OOS-expanded record so that corrupted 4-byte offsets cannot overflow `int` into a passing check.

**Result: `no-confirmed-findings`.** No P0, P1 or P2 defect was found. Four P3 non-blocking notes cover test labels, test hygiene, diagnostics and a duplicated check. The PR's new unit tests ran against the real engine library at the head and at the base. At the head, all 10 tests in `test_oos_boundaries` pass. At the base, the new stub-locator test fails, because an overflow input is accepted with `NO_ERROR`, and the new expand test crashes with SIGSEGV. The change therefore fixes the defect the tests describe. **Follow-up review required: no.**

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR [#9311](https://github.com/CUBRID/cubrid/pull/9311), draft, base `develop` |
| Base SHA | `7a6644047007a95435ab391dd8bece98b1b256b4` |
| Head SHA | `a92596334464a47f647410d5e7588cf2340fac62` |
| Merge base | `5c72a93aeeed1fe71a15cfe12c815349552c0ae7` |
| Comparison | `git diff 5c72a93aeeed1fe71a15cfe12c815349552c0ae7 a92596334464a47f647410d5e7588cf2340fac62` |
| Patch SHA-256 | `2bec8455e7b3a3c93b547875672b339013d7b7c0aa03a8fe05b5e90ed2eb3e9e` |
| Changed files | `src/storage/heap_file.c` (+5/−3), `src/storage/heap_oos.cpp` (+18/−6), `unit_tests/oos/test_oos_boundaries.cpp` (+127/−0); no renames, deletions, submodule or binary changes |
| Linked TC PRs | [cubrid-testcases#5176](https://github.com/CUBRID/cubrid-testcases/pull/5176) at `beb52348d4`, [cubrid-testcases-private-ex#5922](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5922) at `88d190a3cd`; both have 0 changed files |
| Snapshot rechecked | Before the comment was posted, the PR had moved to base `a121b471cc39812e3fa97768223e949a0306d9d5`, head `1107f595d3def3dcfe6e9194fab514ef2747458d`. See [PR movement after the snapshot](#pr-movement-after-the-snapshot). |
| Specification | JIRA CBRD-29074. Its definition of done: reject case 1 and case 2, keep the results for a valid stub and a truncated stub, and cover the four inputs with an OOS unit test. |

## What changed

1. **`heap_recdes_get_oos_inline_stub()`** ([heap_file.c:13136-13144](https://github.com/CUBRID/cubrid/blob/a92596334464a47f647410d5e7588cf2340fac62/src/storage/heap_file.c#L13136-L13144)) replaces three checks:
   - `next_offset - this_offset != 24` becomes `next_offset != this_offset + 24`.
   - `header_size + next_offset > length` becomes `this_offset > length - header_size - 24`.
   - The start bound is now evaluated before `this_offset + 24`.
2. **`heap_oos_parse_stubs()`** ([heap_oos.cpp:720-737](https://github.com/CUBRID/cubrid/blob/a92596334464a47f647410d5e7588cf2340fac62/src/storage/heap_oos.cpp#L720-L737)) now locates each OOS stub, Internal LOB stubs included, through `heap_recdes_get_oos_inline_stub()` before reading it. Before, it read at `header + offset` without a check, so with an `INT_MIN` offset `heap_oos_read_stub()` read about 2 GiB before the record.
3. **`heap_oos_compute_layout()`** ([heap_oos.cpp:829-852](https://github.com/CUBRID/cubrid/blob/a92596334464a47f647410d5e7588cf2340fac62/src/storage/heap_oos.cpp#L829-L852)) compares offsets before it subtracts them: `first_off >= src_vot_bytes`, `next_off >= this_off`, and `next_off <= src_length - src_header_size`.

The PR changes no locks, log records, recovery behavior, on-disk format or error codes.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`, with `blocking_count = 0`.
- **Follow-up review required: no.** All planned coverage is complete, and no material safety fact is unverified. The open items are optional P3 cleanups.
- **Formal GitHub review:** none was submitted. The PR author (`vimkim`) is the authenticated reviewer account, and GitHub does not let an author approve or request changes on their own PR. The Korean summary comment is the last GitHub write.

## Confirmed findings

None at P0, P1 or P2.

### Minor, non-blocking findings (P3)

| ID | Location | Note | Suggested action |
|---|---|---|---|
| T1 | [test_oos_boundaries.cpp:300](https://github.com/CUBRID/cubrid/blob/a92596334464a47f647410d5e7588cf2340fac62/unit_tests/oos/test_oos_boundaries.cpp#L300) | The case label "start offset 24 below the wrap" does not match its value. `2147483640` is 8 below 2^31, and 24 is the stub width. The comment on the line above is correct. | Rename it, for example to "start offset whose end wraps", or use `2147483624`, the first value whose `+24` wraps. |
| T2 | [test_oos_boundaries.cpp:312](https://github.com/CUBRID/cubrid/blob/a92596334464a47f647410d5e7588cf2340fac62/unit_tests/oos/test_oos_boundaries.cpp#L312) | `ASSERT_EQ (stub, …)` compares `char *` values. When it fails, gtest prints a `char *` as a C string and so dereferences what may be an out-of-record pointer. The return-code assertion just before it fails first in every realistic regression, so the exposure is small. | Compare as `(const void *)`. |
| T3 | `test_oos_boundaries.cpp` (new tests) | Test-coverage gaps; the arithmetic is covered by the reviewers' model runs, not by ctest. No new test sends an Internal LOB stub through `heap_oos_parse_stubs()`. No test reaches the `first_off < src_vot_bytes` branch directly; the `INT_MIN` case is rejected earlier. No overflow case uses `location > 0`, 1- or 2-byte offset tables, or an MVCC header. | Optional extra cases. |
| T4 | [heap_oos.cpp:731](https://github.com/CUBRID/cubrid/blob/a92596334464a47f647410d5e7588cf2340fac62/src/storage/heap_oos.cpp#L731), `heap_oos_parse_stubs()` | Each ordinary stub is now located twice: directly, and again inside `heap_oos_parse_inline_ref()`. The `endptr - ptr < 24` guard in `heap_oos_read_stub()` is now redundant. The new failure branch reports `oid_Null_oid` in its error message. The cost is O(1) per OOS column, next to the OOS page reads (judged from the code, not measured). | Optional: pass the located stub into the parser. Small test-hygiene items: `<initializer_list>` is not included directly, and the `setrlimit` result is not cast to `(void)`. |

## Safety facts and effects outside the diff

| Behavior | Fact that makes it safe | Source | Evidence level |
|---|---|---|---|
| The rewritten locator check evaluates no signed overflow | `heap_recdes_has_valid_header()` guarantees `header_size ∈ {8,16,24,32} ≤ length`, so `length - header - 24 ≥ -24`. `heap_recdes_read_var_offsets()` bounds `location`. `this + 24` is reached only after `this ≤ length - header - 24` (short-circuit `||`). | heap_file.c:13109-13146, 38400 | 3, plus 4 (UBSan/`-ftrapv` models over 4-byte boundary grids, every 2-byte value and every 1-byte value; 0 overflows) |
| A record without overflow gets the same result | Without overflow, both versions accept exactly when `next == this + 24` and `this + 24 ≤ length - header`. | algebra | 3, plus 4: the verbatim extracted function at base and head, against shimmed macros, on all 3 offset widths and 8 MVCC header sizes, with 0 mismatches. The int64 oracle model found 0 mismatches in about 259M checks. |
| No record the engine writes is rejected, Internal LOB stubs included | The writer `heap_attrinfo_transform_variable_to_disk()` emits exactly `OR_OOS_INLINE_SIZE` bytes for every OOS-flagged entry of every kind, at offsets past the offset table (≥ `(n_var+1)*offset_size`). `heap_oos_validate_disk_record()` already sends every OOS stub (`OR_OOS_KIND_ANY`) through the same locator on insert and update. | heap_file.c:17695-17740, 34091, 34591; heap_oos.cpp:64 | 3 |
| `compute_layout` and `write_record` stay within `[0, src_length)` | First `first_off ≥ src_vot_bytes ≥ 0`. Then by induction `this_off ≤ next_off ≤ src_length - header`. Both callers run `parse_stubs` first, and the locator enforces a stub width of 24. | heap_oos.cpp:823-870, 1027-1053, 1132-1137 | 3, plus a layout model (0 range violations) |
| A failed locator call leaves no stale pointer | `*stub_out = NULL` on entry, and every caller checks the return code or handles NULL. | heap_file.c:13111; callers at heap_file.c:13253, 14030, 15468, 15814, 38445; locator_sr.c:18589, 18725, 18786, 18840; heap_oos_value_ref.cpp:53 | 3 |
| The error contract seen by consumers is unchanged | `parse_stubs` sets one `ER_HEAP_OOS_BAD_INLINE_HEADER` and returns it. `heap_oos_expand_record_with()` and `heap_record_replace_oos_oids()` return as before. The CDC consumer `cdc_expand_oos_record()` passes the error code on. | heap_oos.cpp:1011-1060, 1100-1140; log_manager.c:14545 | 2–3 |

One release-build behavior changes, and only for corrupt records. A corrupt Internal LOB stub whose width is not 24 used to reach `assert_release(src_val_len == OR_OOS_INLINE_SIZE)` in `compute_layout`, which only logs a notification under NDEBUG. It now fails earlier with `ER_HEAP_OOS_BAD_INLINE_HEADER`. No writer produces such a stub, so this is intended hardening.

The following areas are not applicable. The change is a pure in-memory bounds check on a record image that the caller already copied or latched:
- **Concurrency:** no shared state, lock or latch changes.
- **Recovery:** no log record, undo, redo or vacuum interaction changes.
- **HA:** no replication or log format changes. The CDC consumer only propagates the error.

## Coverage and verification

Coverage by path and invariant: [code-review-coverage.md](code-review-coverage.md).

### Checks run

| Check | Revision and configuration | Result | Evidence |
|---|---|---|---|
| Build `test_oos_boundaries` | head `a925963344`, preset `debug_gcc_unit` (GCC, debug, `UNIT_TEST_OOS=ON`) | passed (`ninja test_oos_boundaries`, exit 0) | run directory `evidence/build-test_oos_boundaries-head.log` |
| `ctest -R '^test_oos_boundaries$' -V` (with the `oos_setup_db`/`oos_cleanup_db` fixture) | head, debug | **passed: 10/10 tests**, including `CorruptedFourByteOffsetsNearIntMaxDoNotLocateAStubOutsideTheRecord` and `ExpandRejectsCorruptedFourByteOffsetsInsideTheRecord` (whose `EXPECT_DEATH` matched the `assert_release` message); ctest exit 0 | `evidence/ctest-test_oos_boundaries-head-verbose.log` |
| Attribution replay: the same test file on base sources | merge base `5c72a93aee` engine sources + head `test_oos_boundaries.cpp`, debug, linked to the base `libcubridsa` | **failed as expected:** `test_oos_boundaries.cpp:311` received `NO_ERROR` (0) instead of `ER_FAILED` (−1) for the case "end offset near INT_MAX". `ExpandRejects…` then ended in **SegFault**. ctest exit 8. | `evidence/ctest-test_oos_boundaries-base-verbose.log` |
| `cubrid-static-check 7a66440470 a925963344` | head compile database | 0 new findings from clang-tidy (bugprone-*), CPD or lizard. cppcheck is **incomplete**: `heap_file.c` timed out after 180 s (exit 3). The CCN of `heap_oos_parse_stubs` rose from 8 to 9; nothing was flagged. | `evidence/static-check.md` |
| Arithmetic models (reviewer probes, stand-ins rather than production code) | old and new expressions | New expressions: 0 UBSan or `-ftrapv` reports, 0 mismatches against an exact int64 oracle, 0 out-of-record ranges. Old expressions: overflow on both JIRA inputs, plus 643,761 false accepts (stub check) and 956,964 false accepts (layout check) in the overflow region. | reviewer evidence directories |
| Extracted-function harness | verbatim `heap_recdes_read_var_offsets`, `heap_recdes_has_valid_header` and `heap_recdes_get_oos_inline_stub` from `git show` at base and head, with shimmed macros | Base at -O0 and -O2 returns `rc=0` for the three overflow inputs, with stubs 2147483628 to 2147483652 bytes past a 16-byte record. Head returns `rc=-1` with a NULL stub. Valid layouts match on every width and header size. | `reviewer-callers-tests/evidence/harness_*.out` |
| Release (NDEBUG) branch of the death test | not run | **not run.** From the source: NDEBUG `assert_release` only calls `er_set` with a notification, after which `compute_layout` returns `ER_FAILED`, which is what the test expects. | `error_manager.h:189-193` |

The base attribution run used a disposable detached worktree at the merge base. The test runs used a disposable copy of an install prefix built from the same head, with its own `CUBRID_DATABASES`. The test binary loads the `libcubridsa` of the build tree under test: the head build for the head run and the base build for the base run, checked with `ldd`.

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
- I read the rulebooks, `sql/AGENTS.md`, `sql/rules/*.md`, `shell/AGENTS.md` and `shell/rules/*.md`, at `origin/develop`. Neither TC PR changes a file, so there is no label, Coverage line, placement, file split or answer file to judge, and **no rulebook breach**.
- The defect can only be reached through a corrupted record image. The engine PR body says so and explains why no SQL or shell TC was added. The issue's definition of done asks for an OOS unit test, which the PR supplies. The shell rule "write in the TC PR why you leave any scenario out" applies to scenarios a TC leaves uncovered. Here the scenario is covered by the unit test and the reason is in the engine PR.
- By the user's testcase lifecycle policy, both TC PRs stay open until the final merge handoff (`/cubrid-pr-merge`).

### Limitations

- cppcheck did not finish on `heap_file.c` (timeout). The other analyzers and both reviewers covered the changed function.
- The NDEBUG branch of `ExpandRejectsCorruptedFourByteOffsetsInsideTheRecord` was checked from the source only.
- No end-to-end server reproduction with a corrupted heap page. The fixed paths take a record image, and the unit tests call them directly.
- The base-side result of `ExpandRejects…` step 2 (the `INT_MIN` offset) depends on whether memory about 2 GiB below the buffer is mapped. The head behavior is deterministic.

## PR movement after the snapshot

When I rechecked before posting the PR comment, the PR had moved:

| | Reviewed snapshot | Live PR at recheck |
|---|---|---|
| Base | `7a6644047007a95435ab391dd8bece98b1b256b4` | `a121b471cc39812e3fa97768223e949a0306d9d5` |
| Head | `a92596334464a47f647410d5e7588cf2340fac62` | `1107f595d3def3dcfe6e9194fab514ef2747458d` |
| Merge base | `5c72a93aeeed1fe71a15cfe12c815349552c0ae7` | `a121b471cc39812e3fa97768223e949a0306d9d5` |

The findings above apply to the reviewed snapshot. I ran a narrow source-level delta check; I did not restart the review:

- **The PR's own change is identical.** `git diff a121b471cc 1107f595d3` has the same SHA-256 as the reviewed patch (`2bec8455…3e9e`), and `git range-diff 5c72a93aee..a925963344 a121b471cc..1107f595d3` reports `=`. The move is a rebase onto newer `develop` (8 commits).
- **The reviewed functions are unchanged.** `src/storage/heap_file.c` and `src/storage/heap_oos.cpp` do not change between the two merge bases.
- **No new callers.** `git grep -c` counts of `heap_recdes_get_oos_inline_stub`, `heap_oos_expand_record_with`, `heap_record_replace_oos_oids`, `heap_oos_parse_inline_ref` and `heap_oos_parse_inline_stub` under `src/` are the same at both merge bases.
- **New `develop` code.** It changes `locator_sr.c`, `log_manager.c` and OOS unit tests (`test_oos_repl_retry.cpp`, `test_oos_sql_log_cache.cpp`), and adds a client-side writer of OOS stubs. It cannot change the result: the new check accepts exactly the same records as the old one for every input that does not overflow (see *Safety facts*). So any record the old check accepted is still accepted.
- **Not done at the new head:** I did not rebuild or rerun `test_oos_boundaries` at `1107f595d3`. The PR CI on the new head covers that. The conclusion does not depend on it, because the change and the functions it touches are byte-identical.

**Delta conclusion:** no new finding. The verdict for the reviewed snapshot stands, and no further code review of the change is needed. Only the new head's CI result is outstanding, as for any PR.

### Handoff, if a new coordinator resumes

- Goal: review of PR #9311 at the pinned head `a92596334464a47f647410d5e7588cf2340fac62`. It is complete, with verdict `no-confirmed-findings`.
- Unresolved IDs: none. The P3 notes T1 to T4 are optional.
- Only for a further push that changes the patch: pin the new base and head, compare the patch with `2bec8455…3e9e`, and review only the hunks that differ, plus their callers.

## Unverified risks and dropped candidates

- **Unverified material risks:** none.
- **Reviewer candidates.** The Systems + Storage reviewer raised 2 P3 items, merged into T4. The Callers + Tests reviewer raised 4 P3 items, which became T1, T2, T3 and part of T4. No candidates were dropped. Both reviewers answered the shared question independently and came to the same conclusion with no counterexample.
- **Rejected hypotheses:**
  - "The locator's `(location+2)*offset_size` bound rejects LOB stubs or records with a padded offset table": refuted by the writer's layout.
  - "`next != this + 24` overflows near `INT_MAX`": refuted by the short-circuit order.
  - "`compute_layout` runs without `parse_stubs`": refuted, because both callers run `parse_stubs` first.
  - "The new `er_set` is reported twice": refuted, because the function returns right after it.
  - "2-byte negative offsets": refuted by the lower-bound checks.
- **Pre-existing issues outside the diff, informational and not attributed to this PR:**
  - `heap_oos_expand_record_with()` and `heap_record_replace_oos_oids()` read `OR_GET_OFFSET_SIZE` and `OR_HEADER_SIZE` before checking that `length ≥ OR_MVCC_MIN_HEADER_SIZE`. A 1–3 byte record flagged as OOS could over-read the 4-byte header word.
  - `heap_file.c:13242` subtracts unvalidated 4-byte offsets (`next_off - this_off == 0`), as does `:13289` on the non-OOS SET/BFILE path.
  - `heap_oos.cpp:545` calls `reserve(capacity + 1)` before any validation.

  All of these need a corrupted page or log image.

## Budget accounting

- **Mode:** bounded, the default. The user gave no absolute budget, so there was no hard cap, and targets were not enforced.
- **Agents:** 2 reviewers, launched once each with no retries:
  - Systems + Storage (opus), target about 25 minutes. Actual: 457 s and 111k subagent tokens (as reported by the harness).
  - Callers + Tests (sonnet), target about 20 minutes. Actual: 960 s and 226k subagent tokens.
- **Coordinator:** two `test_oos_boundaries` builds (head and base), three ctest runs, static check, TC checker and consolidation. Coordinator token usage was not measured.
- Both reviewers finished within their scope. Their time targets were met or slightly exceeded (the second reviewer took about 16 minutes against a 20-minute target).
- Five roles were combined into two agents because the change is small and local. Concurrency, Recovery and HA were marked not applicable, with the reasons given above.

## Artifacts

- This report and [code-review-coverage.md](code-review-coverage.md).
- Local run directory, for raw logs and reviewer evidence: `~/.local/state/cubrid-code-review/runs/pr-9311-a925963344/`. It holds `manifest.md`, `patch.diff`, `reviewer-*/report.md`, `reviewer-*/evidence/` and `evidence/`.
