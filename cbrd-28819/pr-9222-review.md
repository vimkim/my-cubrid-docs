# Code review: CUBRID/cubrid#9222 (CBRD-28819)

Review goal: check [CUBRID/cubrid#9222](https://github.com/CUBRID/cubrid/pull/9222) at pinned head `87d756399565912bfcd980aaafac31e340ccaa6b` ([CBRD-28819](https://jira.cubrid.org/browse/CBRD-28819)). The only change since the previous review (`bc6b983444`) is a merge of `develop`.

**Result: no blocking defect. Two low-impact (`P3`) findings, both reproduced.**

- **`C1` (engine, release builds):** a narrowed rerun can skip a heap record whose vacuum failed. The deleted row and its overflow pages then stay allocated. Base retries the record in the same scenario.
- **`T1` (test only):** the new DROP test fails if vacuum reruns between the header release and the DROP commit. This confirms the open Greptile `P2` thread.

The `develop` merge is clean and changes nothing the PR depends on.

## Verdict and follow-up

| Item | Engine #9222 | TC #5057 (`cubrid-testcases`) | TC #5804 (`cubrid-testcases-private-ex`) |
|---|---|---|---|
| Verdict | `no-confirmed-findings` (no `P0`-`P2`) | Not applicable (0 changed files) | Not applicable (0 changed files) |
| Blocking (`P0`-`P2`) | 0 | 0 | 0 |
| Non-blocking (`P3`) | 2 (`C1`, `T1`) | 0 | 0 |
| Follow-up review required | **no** | no | no |
| Formal GitHub review | Not submitted: the reviewer account is the PR author | - | - |

No material risk is left unverified. A fix for `C1` would change engine code, so the new head needs its own check.

## Pinned identity

| Field | Value |
|---|---|
| Head | `87d756399565912bfcd980aaafac31e340ccaa6b` |
| Base (`develop`) and merge base | `42aec946738449b72535292a5a1ce6c4aed3ed21` (the same commit) |
| Previous reviewed head / its merge base | `bc6b9834446963ff63fe3f3e5194c760ed9038b3` / `7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e` |
| Comparison | `git diff 42aec946738449b72535292a5a1ce6c4aed3ed21 87d756399565912bfcd980aaafac31e340ccaa6b` |
| Patch SHA-256 | `2f11dd8b66b5d2358cd0f528d732ea6cb3e0f0a263b7d6eae3cd6039d6797fc7` (5 files, `+1280 / -38`) |
| Public TC head (#5057) | `262ecc5dbe3e7400fbf2ba7903e4853eb256eb90` |
| Private TC head (#5804) | `abd61f48391f468eff6b4d210b9a8b24d6ff16f0` |
| Snapshot date | 2026-12-16 (Asia/Seoul); base and head rechecked before publication |

## What changed since `bc6b983444`

- **The PR's own patch is unchanged.** The old and new PR patches are identical apart from `index` lines and hunk offsets.
- **The merge has no manual resolution.** `git merge-tree` of both parents gives the same tree as the merge commit.
- **`develop` did not touch** `vacuum.c`, `vacuum_oos.cpp` or `test_oos_real_vacuum_server.cpp`. It did change `oos_file.cpp`, `heap_file.c` and `unit_tests/oos/CMakeLists.txt`, which the integration review covers below.

## Confirmed findings

### C1 (`P3`): a narrowed rerun skips a record whose vacuum failed

**Location:** the swallowed error at [`vacuum.c:1914-1930`](https://github.com/CUBRID/cubrid/blob/87d756399565912bfcd980aaafac31e340ccaa6b/src/query/vacuum.c#L1914-L1930) and the narrowing condition at [`vacuum.c:9749`](https://github.com/CUBRID/cubrid/blob/87d756399565912bfcd980aaafac31e340ccaa6b/src/query/vacuum.c#L9749).

**Conditions.** All of these must hold:

1. The build is a release build. Debug builds stop at `assert_release (false)`.
2. One heap in the log block is deferred on OOS.
3. A record of another heap fails inside `vacuum_heap_page` with an error other than `ER_INTERRUPTED` or `ER_OUT_OF_VIRTUAL_MEMORY`. The probe uses a page latch timeout in `heap_ovf_delete`.
4. A later slot on the same page succeeds.

**What happens.** A release build continues with the next slot, and that slot overwrites `error_code` with `NO_ERROR`. `vacuum_heap_page` then reports success, so `vacuum_heap` never clears `can_narrow`. The filter stores only the deferred heap, the reruns skip the failed record, and the block is marked vacuumed.

**Broken intent.** The PR description says the filter is not updated when `vacuum_heap` meets an error other than an OOS deferral. The comment in `vacuum_oos_retry_filter.hpp` says all other heaps of the block have completed.

**Reproduction.** `release_gcc_unit` build, same probe test, two engines:

| Engine | Result | Failed deletes | Interrupted runs | Narrowed reruns | Final type of the deleted row |
|---|---|---|---|---|---|
| PR head (`src/` unmodified) | **Failed 2/2** | 1 | 4 | 4 | `5` (`REC_BIGONE`, still there) |
| Base `vacuum.c` | Passed 2/2 | 1 | 4 | 0 | `6` (removed) |

- **Expected:** once the overflow page is free again, a rerun removes the row.
- **Actual on the PR head:** `PROBE block=10 failures=1 runs_interrupted=4 narrowed_reruns=4 big_type_after_reruns=5 big_type_final=5 (REC_BIGONE=5) tail_type_final=6`
- **Injected failure:** `LATCH ON PAGE(...) TIMEDOUT` (`ER -836`) in `heap_ovf_delete`, called from `vacuum_heap_page`. The probe holds the second overflow page to cause it.
- **Control build:** base `vacuum.c` plus a stub for the bridge function that the PR's test file references.
- **Probe:** [pr-9222-c1-probe.patch](pr-9222-c1-probe.patch), applied to the PR head. It raises the suite's 60 s timeout cap and works around one unrelated compile error (see [Pre-existing issue](#pre-existing-issue)). The unit tests load the installed library, so run `just build-and-install`, not only `just build`, after each engine change. Then run `ctest -V -R '^probe_c1$'`.

**Why `P3`.**

- The effect is leaked space. MVCC still hides the deleted row, so queries return correct results.
- The trigger needs a rare record-level failure in a block that also has an OOS deferral. The default page latch timeout is 300 s; the probe sets 2 s.
- Without a deferral, base leaks the same record. The PR removes a retry that base gave only by accident of the full rerun.

**Suggested fix.** Let `vacuum_heap_page` tell its caller that it swallowed a record failure, for example through an optional output parameter, and clear `can_narrow` in `vacuum_heap`. `heap_file.c:33919` also calls `vacuum_heap_page`.

**Correction to the previous report.** It listed this path as a pre-existing `NDEBUG` edge case. The swallowed error is pre-existing, but losing the retry is new in this PR.

### T1 (`P3`): the DROP test depends on timing

**Location:** [`DroppedDeferredHeapCompletesBlockAndClearsFilter`](https://github.com/CUBRID/cubrid/blob/87d756399565912bfcd980aaafac31e340ccaa6b/unit_tests/oos/test_oos_real_vacuum_server.cpp#L2637-L2649).

The test releases the heap header, then destroys the heap and commits. If vacuum reruns the block in between, it finishes the reclaim normally. The log then has no `Skip vacuuming based on` line and the test fails, although the engine is correct.

| Run | Result |
|---|---|
| 3 s delay added between the header release and `xheap_destroy` (release build) | **Failed 2/2** at the `Skip vacuuming based on` check (line 2649): `actual: 0 vs 1` |
| Unmodified test (debug build) | Passed 40/40 |

The natural failure rate is therefore low, but a loaded CI host can widen the window. **Suggested fix:** add a test synchronization point that keeps vacuum from finishing the block before the DROP is registered, or accept both valid outcomes.

This is the open [Greptile thread](https://github.com/CUBRID/cubrid/pull/9222#discussion_r4915051725).

## Safety facts

Two core reviewers on different models answered the same question independently: was every record that a narrowed rerun skips already vacuumed by an earlier run? **Both found `C1` as the only exception.** The facts below are source arguments (level 3) unless noted.

| Fact | Evidence |
|---|---|
| Other failures block narrowing. | B-tree, LOB, object collection and page errors clear `can_narrow`. Log-read errors and shutdown leave `log_loop_complete` false. |
| A repeated deferral cannot lose a heap. | The new set is a subset of the old one, because only kept records can defer. Two-heap test passed (level 4). |
| A stale entry stays correct after another error. | Everything outside the set was already done, and vacuuming a kept heap again has the same effect as a base full rerun. |
| Two workers cannot run one block together. | The filter is updated before the finished job is published to the master. |
| Crash recovery is unaffected. | The filter is memory only. After a restart the block reruns in full. |
| Filter limits fall back safely. | Above 4096 blocks or 256 heaps, the block reruns in full. Unit test passed (level 4). |
| The `develop` merge adds no misclassified error. | `vacuum_is_oos_deferral` accepts the same two codes, and their producers are unchanged. |
| No new log record type escapes the filter. | `recovery.h`, `mvcc.h` and `log_record.hpp` have no `develop` change. |
| The CMake merge keeps both sides. | No test entry is missing or duplicated. 25/25 vacuum-related tests passed (level 4). |

**HA: not applicable.** The PR changes no log record, replication item or protocol.

## Coverage and verification

Per-file coverage and the command log: [pr-9222-review-coverage.md](pr-9222-review-coverage.md).

| Check at `87d7563995` | Result |
|---|---|
| `debug_gcc_unit` build and install | Passed |
| Vacuum-related OOS `ctest` | Passed 25/25, no skipped case (`116.26 s`) |
| `cubrid-static-check` | 0 new findings |
| `cubrid-tc-rules-check` (public TC PR) | Exit 0, output below |
| `release_gcc_unit` build | Failed on a file outside this PR; passed with a one-line workaround |

```text
cubrid-tc-rules-check origin/tc/pr-9222 (262ecc5dbe) vs origin/develop (merge-base 67e411d086)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

**Testcase PRs.** Both `tc/pr-9222` branches hold only the initial commit and a `develop` merge, so there is no label, Coverage line or placement to judge. The behavior is internal to vacuum, and the unit tests above cover it.

**Not run:** the other 74 of the 99 registered tests in the debug build, the full OOS suite in a release build, and local SQL, medium and shell suites. At publication time the PR's `test_sql_by_cci` job had failed and `test_shell` was pending. This review did not analyze CI results.

## Notes that need no change

- **LOB blocks may not narrow (source only).** A full rerun tries to delete the LOB file again, gets an error because it is gone, and clears `can_narrow`. The result is correct and costs the same as base.
- **An empty page gets one removal attempt (source only).** Base could retry the removal of an unrelated heap's empty page during a full rerun. Only space is affected.
- **The PR also fixes an old bug (source only).** Resetting `*is_file_dropped` at the start of `vacuum_process_log_record` stops a LOB deletion from being skipped after a dropped-file record. The PR description could mention it.

## Pre-existing issue

`release_gcc_unit` does not compile at this head: `unit_tests/oos/sql/test_oos_sql_visible_version.cpp:567` fails with `-Werror=sign-compare`. The file comes from `develop` and is not part of this PR.

## Dropped candidates

- **Integration reviewer:** 4 hypotheses rejected with source evidence.
- **Core reviewer (Opus):** 3 rejected. `C1` confirmed.
- **Core reviewer (Sonnet):** 7 rejected. `F1` is the same defect as `C1`; `F2` is the empty-page note above.

## Budget accounting

- **Mode:** bounded, with time targets of 25 to 30 minutes per reviewer. No hard cap was enforced.
- **Agents:** 3 (integration on Opus, core on Opus, core on Sonnet), each finished in under 11 minutes with no retry.
- **Usage reported by the harness:** about 220k, 273k and 266k tokens. Coordinator usage is unknown.

## Previous snapshots

- `bc6b9834446963ff63fe3f3e5194c760ed9038b3` (2026-12-15): `no-confirmed-findings`. All six earlier `P3` notes and two Greptile comments were fixed. [Report](https://github.com/vimkim/my-cubrid-docs/blob/7d70bb5b650ab5f3ba03eef7a2d20d70eaafd5d6/cbrd-28819/pr-9222-review.md), [coverage](https://github.com/vimkim/my-cubrid-docs/blob/7d70bb5b650ab5f3ba03eef7a2d20d70eaafd5d6/cbrd-28819/pr-9222-review-coverage.md).
- `90903b807b640a2394e4fb4e6b08704babc0f6c1` (2026-12-14): `no-confirmed-findings` with six `P3` notes. Summarized in the report linked above.
