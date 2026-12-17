# Code review: CUBRID/cubrid#9222 (CBRD-28819)

Review goal: check [CUBRID/cubrid#9222](https://github.com/CUBRID/cubrid/pull/9222) at pinned head `a2b8179de87c59a7eaa8df9285384fa0e32c4d62` ([CBRD-28819](https://jira.cubrid.org/browse/CBRD-28819)). Since the previous review (`87d7563995`), one commit addresses that review's two `P3` findings, `C1` and `T1`.

**Result: no confirmed defect. Both earlier findings are fixed, and the fixes were run against the pinned head.**

- **`C1` is fixed.** The review's release-build probe now passes 2/2. The deleted row is removed during the reruns, while the header of the deferred heap is still held. At `87d7563995` the row stayed until the end.
- **`T1` is fixed.** The DROP test now pauses the narrowed rerun until the DROP commits. With the 3-second delay that failed it 2/2 at `87d7563995`, it now passes 3/3 in a release build.
- **Merge conflict, not a code defect:** the head does not merge with current `develop` (`1d194dc695`). Merging `develop` in will create a new head, and that head needs its own review. See [Branch state](#branch-state).

## Verdict and follow-up

| Item | Engine #9222 | TC #5057 (`cubrid-testcases`) | TC #5804 (`cubrid-testcases-private-ex`) |
|---|---|---|---|
| Verdict | `no-confirmed-findings` | Not applicable (0 changed files) | Not applicable (0 changed files) |
| Blocking (`P0`-`P2`) | 0 | 0 | 0 |
| Non-blocking (`P3`) | 0 | 0 | 0 |
| Follow-up review of this snapshot | **no** | no | no |
| Formal GitHub review | Not submitted: the reviewer account is the PR author | - | - |

No material risk is left unverified. The head that resolves the `develop` conflict will need its own review. That review covers a new snapshot, not unfinished work on this one.

## Pinned identity

| Field | Value |
|---|---|
| Head | `a2b8179de87c59a7eaa8df9285384fa0e32c4d62` |
| Base (`develop`, as GitHub reports it) and merge base | `42aec946738449b72535292a5a1ce6c4aed3ed21` (the same commit) |
| Previous reviewed head | `87d756399565912bfcd980aaafac31e340ccaa6b` |
| Comparison | `git diff 42aec946738449b72535292a5a1ce6c4aed3ed21 a2b8179de87c59a7eaa8df9285384fa0e32c4d62` |
| Incremental | `git diff 87d756399565912bfcd980aaafac31e340ccaa6b a2b8179de87c59a7eaa8df9285384fa0e32c4d62` (4 files, `+84 / -7`) |
| Patch SHA-256 | `5a64c373e7ae63010edbc877da7300730ba99c3e30c63a73f3201c19fe6b60b7` (7 files, `+1361 / -42`) |
| Public TC head (#5057) | `262ecc5dbe3e7400fbf2ba7903e4853eb256eb90` (unchanged) |
| Private TC head (#5804) | `abd61f48391f468eff6b4d210b9a8b24d6ff16f0` (unchanged) |
| Snapshot date | 2026-12-17 (Asia/Seoul); base and head rechecked before publication |

## What changed since `87d7563995`

| File | Change |
|---|---|
| `src/query/vacuum.c`, `src/query/vacuum.h` | `vacuum_heap_page` gets an optional output parameter, `had_ignored_error`. `vacuum_heap` clears `can_narrow` when it is set. A test-only hook runs before a narrowed rerun; it is compiled only with `CUBRID_UNIT_TEST_ENABLED`. |
| `src/storage/heap_file.c` | `heap_vacuum_all_objects` passes `NULL` for the new parameter. |
| `unit_tests/oos/test_oos_real_vacuum_server.cpp` | The DROP test uses the hook to drop the heap while the narrowed rerun waits. |

## Prior findings

### C1 (`P3`): fixed

**Fix.** [`vacuum_heap_page`](https://github.com/CUBRID/cubrid/blob/a2b8179de87c59a7eaa8df9285384fa0e32c4d62/src/query/vacuum.c#L1926-L1931) sets `*had_ignored_error` before the release build swallows a record failure. [`vacuum_heap`](https://github.com/CUBRID/cubrid/blob/a2b8179de87c59a7eaa8df9285384fa0e32c4d62/src/query/vacuum.c#L1636-L1643) checks the flag before anything else, so a later slot that resets `error_code` to `NO_ERROR` no longer hides the failure.

**Replay.** The same probe as last round, [pr-9222-c1-probe.patch](pr-9222-c1-probe.patch), on `release_gcc_unit`. The test holds the second overflow page of a deleted `REC_BIGONE` row until its delete fails once. Then it frees the page, keeps the other heap's header held for three more interrupted runs, and reads the row's slot type.

| Engine | Result | Slot type during the reruns | Final slot type | Narrowed reruns |
|---|---|---|---|---|
| `87d7563995` (previous review) | Failed 2/2 | `5` (`REC_BIGONE`, still there) | `5` | 4 |
| `a2b8179de8` (this head) | **Passed 2/2** | `6` (removed) | `6` | 3 |

- **Raw output:** `PROBE block=10 failures=1 runs_interrupted=4 narrowed_reruns=3 big_type_after_reruns=6 big_type_final=6 (REC_BIGONE=5) tail_type_final=6`, and the same with `block=17` on the second run.
- **Reading:** the run with the failed record no longer narrows, so the next run is a full rerun and removes the row. Narrowing only starts after that, which accounts for 3 narrowed reruns instead of 4.

**All paths checked.** Two reviewers on different models went through every exit of `vacuum_heap_page` independently. The `continue` after `assert_release (false)` is the only place where a record failure is swallowed and the function still returns normally. Every other failure is returned to `vacuum_heap`, which already clears `can_narrow`. Both reviewers also rechecked the B-tree, LOB, OOS-notification and object-collection paths of `vacuum_process_log_block` and found no swallowed failure that keeps `can_narrow` true.

**No regression.** The flag can only make a block rerun in full, which is what base always does. The `NULL` passed by `heap_file.c` is checked at both writes.

### T1 (`P3`): fixed

**Fix.** The test installs a hook that blocks the worker inside [`vacuum_oos_retry_filter_prepare_block`](https://github.com/CUBRID/cubrid/blob/a2b8179de87c59a7eaa8df9285384fa0e32c4d62/src/query/vacuum.c#L9746-L9752) for this block. The block cannot finish before the DROP commits, so the dropped-file skip is always the path the test sees.

**Replay.**

| Run | Result |
|---|---|
| 3 s delay added between the header release and `xheap_destroy` (`release_gcc_unit`, this head) | **Passed 3/3** (`6.5`-`6.9 s` each). The same change failed 2/2 at `87d7563995`. |
| Unmodified test (`debug_gcc_unit`) | Passed 30/30 in a loop; one `-V` run shows `[ OK ]`, not skipped |

**The hook cannot block the DROP.**
- **The paused worker does not count as active.** The hook runs before the log loop, while `worker->state` is still `VACUUM_WORKER_STATE_INACTIVE`. That state is set at `vacuum.c:4163` and changed only at `:3857`.
- **So the dropper does not wait for it.** [`vacuum_get_worker_min_dropped_files_version`](https://github.com/CUBRID/cubrid/blob/a2b8179de87c59a7eaa8df9285384fa0e32c4d62/src/query/vacuum.c#L4729-L4738) skips inactive workers, so `vacuum_notify_all_workers_dropped_file` does not wait.
- **The worker holds nothing.** It has no page latch, no sysop and no dropped-files mutex at that point.
- **Measured:** the debug run paused for about 140 ms, not the 20 s hook timeout.

**Not in production builds.** The hook, its atomic and its setter are all inside `#if defined (CUBRID_UNIT_TEST_ENABLED)`. CMake defines that macro only when unit tests are built (`CMakeLists.txt:843-846`).

## Safety facts

Unless a level is given, each fact is a source argument (level 3).

| Fact | Evidence |
|---|---|
| A narrowed rerun skips only records that an earlier run finished. | Both reviewers found no exception at this head. The `C1` probe passed (level 4). |
| A swallowed record failure clears narrowing even when a later slot succeeds. | `vacuum.c:1640-1643` runs before the deferral check and does not depend on `error_code`. |
| The new parameter is safe for the other caller. | `heap_file.c:33919` passes `NULL`, and both writes check for `NULL` (`vacuum.c:1738`, `:1928`). |
| The test hook cannot block a DROP or keep a latch held. | The worker is inactive and holds nothing; the debug pause was about 140 ms (level 4). |
| Crash recovery and HA are unaffected. | The delta adds no log record. The retry filter lives only in memory. |

## Coverage and verification

Per-file coverage and the command log: [pr-9222-review-coverage.md](pr-9222-review-coverage.md).

| Check at `a2b8179de8` | Result |
|---|---|
| `debug_gcc_unit` build and install | Passed |
| Vacuum-related OOS `ctest`, debug | Passed 25/25 (`144 s`) |
| DROP test, debug, `--repeat until-fail:30` | Passed 30/30 |
| `release_gcc_unit` build with the probe patch | Passed |
| `C1` probe, release | Passed 2/2 |
| DROP test with a 3 s delay, release | Passed 3/3 |
| Vacuum-related OOS `ctest`, release (probe build) | Passed 25/25 |
| `cubrid-static-check` | 0 new findings |
| `cubrid-tc-rules-check` (public TC PR) | Exit 0, output below |

```text
cubrid-tc-rules-check origin/tc/pr-9222 (262ecc5dbe) vs origin/develop (merge-base 67e411d086)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

**About the release build.** It carries the probe patch. That patch adds the probe test, raises the suite's 60 s timeout cap, and works around an existing `-Werror=sign-compare` error in `unit_tests/oos/sql/test_oos_sql_visible_version.cpp:567`. That file comes from `develop`, not from this PR. In that build the DROP test also has the 3 s delay.

**Testcase PRs.** Both `tc/pr-9222` branches are unchanged since the last review. They hold only the initial commit and a `develop` merge, and change 0 files. The `sql/AGENTS.md` rulebook was read. There is no label, Coverage line, placement or answer file to judge. The change is internal to vacuum, and no SQL result shows it, so the unit tests are the right place for it. The rulebook says to close an unused Draft TC PR. The user's policy overrides that: both TC PRs stay open until the final merge handoff.

**Missing evidence, not a defect:** no permanent test covers the `C1` path. The flag can only be set in a release build, because a debug build stops at `assert_release (false)`. The probe also needs more than the suite's 60 s cap.

**Not run:** the other OOS tests, the SQL, medium and shell suites, and CI. CI did not build this head because of the merge conflict.

## Branch state

The head conflicts with current `develop` (`1d194dc695`, 95 commits after the merge base). `git merge-tree` reports conflicts in `src/query/vacuum.c`, `src/query/vacuum.h` and `src/storage/heap_file.c`. The [CI analysis](ci-analysis.md) also lists `unit_tests/oos/CMakeLists.txt`. gha-ci run [49993849945](https://github.com/CUBRID/cubrid/actions/runs/49993849945) stopped in its `merge` job and built nothing.

This does not change the findings for this snapshot. The conflict is in the files this PR changes. The CI analysis names [CBRD-28276] (`450e05e2e4`, #9124) as the `develop` change to check against. The review of the merged head should therefore recheck the narrowing rules after the merge, not only the conflict hunks.

## Pre-existing issue (not caused by this PR)

**Release builds can retry a failing heap page in a tight loop.** Both reviewers found this independently from source (level 2). In [`vacuum_heap`](https://github.com/CUBRID/cubrid/blob/a2b8179de87c59a7eaa8df9285384fa0e32c4d62/src/query/vacuum.c#L1683-L1690), the release-only `continue` after a page-level error does not advance `page_ptr`. A page error that repeats every time would make the worker retry the same page until shutdown. The code dates from 2018 (`2cf06f6906d`) and is the same in base. This PR clears `can_narrow` before that `continue`, so narrowing is not affected. A separate issue could track it. The cheapest check is a release probe that makes `vacuum_heap_prepare_record` fail every time.

## Dropped candidates

- **Core reviewer (Opus):** 7 hypotheses rejected with source evidence. Examples: a failure followed by a deferral on the same page; an old filter entry plus a `bad_alloc` fallback; the empty-page reclaim at `end`; the hook blocking a dropper.
- **Core and test reviewer (Sonnet):** 5 engine hypotheses rejected. All test-timing questions were answered: the log offset, a hook timeout, the first run pausing, and another block hitting the hook.
- **Not counted as a finding:** the Sonnet reviewer's concern about other tests that wait for 3 interrupted runs within 18 s on a heavily loaded host. Those tests are unchanged since the last review and passed in both builds here.

## Budget accounting

- **Mode:** bounded, with a target of about 25 minutes per reviewer. No hard cap was enforced.
- **Agents:** 2, with no retry. Core engine on Opus: about 155k tokens in 5 minutes. Core and tests on Sonnet: about 258k tokens in 10 minutes. Both seats answered the shared question.
- **Coordinator:** ran the builds and all replays. Its usage is unknown.
- **Discarded run:** the first release `ctest` failed in setup because the probe worktree's runtime environment was not initialized. It is not counted as evidence.

## Previous snapshots

- `87d756399565912bfcd980aaafac31e340ccaa6b` (2026-12-16): `no-confirmed-findings` with two `P3` findings, `C1` and `T1`. Both are fixed at this head. [Report](https://github.com/vimkim/my-cubrid-docs/blob/5ec5b530013a48d4117bb2ed7013bf356750e04f/cbrd-28819/pr-9222-review.md), [coverage](https://github.com/vimkim/my-cubrid-docs/blob/d9fa1825dc02b3b13a6254ae2f29f134a8d26f91/cbrd-28819/pr-9222-review-coverage.md).
- `bc6b9834446963ff63fe3f3e5194c760ed9038b3` (2026-12-15) and `90903b807b640a2394e4fb4e6b08704babc0f6c1` (2026-12-14): `no-confirmed-findings`. They are summarized in the reports linked above.
