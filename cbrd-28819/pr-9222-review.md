# Code review: CUBRID/cubrid#9222 (CBRD-28819)

Review goal: review [CUBRID/cubrid#9222](https://github.com/CUBRID/cubrid/pull/9222) at pinned head `087150b523fdae20e4f4e6eb3f5a406f23c84588` ([CBRD-28819](https://jira.cubrid.org/browse/CBRD-28819)) after merging current `develop` (`a06e9f5af550cb0b2c9dcd0d049ddb0deb0a54b5`) and sizing narrow-retry test wait windows for `CBRD-28276` back-off.

**Result: no confirmed defect (`no-confirmed-findings`, 0 blocking findings, 0 confirmed `P3` defects; 2 non-blocking minor notes).**

- **Merge conflict resolved cleanly.** Merging `origin/develop` (`8c0b4267d6`, then `087150b523`) resolved all conflicts across `src/query/vacuum.c`, `src/query/vacuum.h`, `src/storage/heap_file.c`, and `unit_tests/oos/CMakeLists.txt` without breaking narrowing invariants across `CBRD-26929` (Internal LOB), `CBRD-28276` (exponential block back-off), or `CBRD-28281` (OOS page reuse).
- **Back-off test waits updated (`75078f27eb`).** [`next_rerun_window_sec`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/unit_tests/oos/test_oos_real_vacuum_server.cpp#L1471-L1476) sizes post-release wait windows to match `vacuum_retry_schedule` exponential back-off.
- **Local verification passes on PR scope.** `debug_gcc_unit` built and installed cleanly, `cubrid-static-check` reported 0 new findings, `cubrid-tc-rules-check --fetch` exited 0 on both linked TC PRs (`0` changed TC files), and all 6 PR #9222 vacuum tests (plus `test_oos_vacuum_retry_schedule` and `test_oos_real_vacuum_latch_timeout_backoff`) passed in `ctest` (27/28 passed; the single failure in `test_oos_vacuum_server` is pre-existing on `develop` in an untouched path).

## Verdict and follow-up

| Item | Engine #9222 | TC #5057 (`cubrid-testcases`) | TC #5804 (`cubrid-testcases-private-ex`) |
|---|---|---|---|
| Verdict | `no-confirmed-findings` | Not applicable (`0` changed files) | Not applicable (`0` changed files) |
| Blocking (`P0`-`P2`) | 0 | 0 | 0 |
| Non-blocking (`P3` / minor notes) | 0 confirmed `P3` (2 minor notes) | 0 | 0 |
| Follow-up review of this snapshot | **no** | no | no |
| Formal GitHub review | Not submitted: the reviewer account is the PR author | - | - |

No unresolved spec/design trade-off or material unverified risk blocks this snapshot.

## Pinned identity

| Field | Value |
|---|---|
| Head | `087150b523fdae20e4f4e6eb3f5a406f23c84588` |
| Base (`develop`, as GitHub reports it) and merge base | `a06e9f5af550cb0b2c9dcd0d049ddb0deb0a54b5` (the same commit) |
| Previous published review head | [`a2b8179de87c59a7eaa8df9285384fa0e32c4d62`](https://github.com/vimkim/my-cubrid-docs/blob/019c713951d8e6810a0886323aa3ca0fd7ada909/cbrd-28819/pr-9222-review.md) (attempt 4 `75078f27eb1c6a724e9c2c483e0d529cb2d0422e` was superseded by `087150b523`) |
| Comparison | `git diff a06e9f5af550cb0b2c9dcd0d049ddb0deb0a54b5 087150b523fdae20e4f4e6eb3f5a406f23c84588` |
| Full patch SHA-256 | `821544477174db4f444631bf60abbb1c07bf63441a44c1f4163bf745c0420128` (7 files, `+1377 / -43`) |
| Public TC head (`#5057`, `tc/pr-9222`) | `f94681bd5a9121f140a9c3cfde0500c92a0d2339` (base `d2e27f8dfd0262be643ff337d629e681c2b32fd2`, `0` changed files) |
| Private TC head (`#5804`, `tc/pr-9222`) | `e2b79df3ceb49c7221c3df25fd79f26ac6f48913` (base `9233e79b5a3dd1d7154afab20bf15a6d84e6fa04`, `0` changed files) |
| Snapshot date | 2026-12-21 (Asia/Seoul); base and head rechecked before publication |

## What changed since `a2b8179de8`

| Commit | Change |
|---|---|
| `8c0b4267d6` | Merged `origin/develop` (`939fdaea32`), resolving conflicts in `src/query/vacuum.c`, `src/query/vacuum.h`, `src/storage/heap_file.c`, and `unit_tests/oos/CMakeLists.txt` (integrating `CBRD-26929` `VACUUM_HEAP_OOS_FILES`, `CBRD-28276` `vacuum_retry_schedule`, `CBRD-28281` OOS page reuse, and `CBRD-29134`). |
| `75078f27eb` | `[CBRD-28819] Size narrow-retry test waits by the interrupted-block back-off`: added `next_rerun_window_sec` in `unit_tests/oos/test_oos_real_vacuum_server.cpp` and applied it to post-release wait windows in the first three narrow-retry tests. |
| `087150b523` | Cleanly merged `origin/develop` (`a06e9f5af5`). |

## Post-merge narrowing and concurrency verification

Two reviewers independently traced the merged engine paths against `CBRD-26929`, `CBRD-28276`, and `CBRD-28281`:

- **Internal LOB (`CBRD-26929`) VFID parity:** [`vacuum_heap_prepare_oos_vfid`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/src/query/vacuum.c#L2455-L2510) resolves both `oos_vfid` and `internal_lob_vfid` together and defers under the **heap** `vfid` (`vacuum_heap` at [`src/query/vacuum.c:1685-1689`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/src/query/vacuum.c#L1685-L1689)). On the notification side, [`oos_rv_update_drop_on_postpone`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/src/storage/oos_file.cpp#L5189-L5193) logs `RVOOS_NOTIFY_VACUUM` with `addr.vfid = &header.heap_hfid.vfid` for both ordinary OOS and `OOS_RECLAIM_INTERNAL_LOB`, matching the filter check in [`vacuum_process_log_record_should_skip`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/src/query/vacuum.c#L10122-L10142). `vacuum_heap_page` guards both writes to `had_ignored_error` for `heap_vacuum_all_objects` (`NULL`) and initializes `oos_files_from_caller = (oos_files != NULL)` ([`src/query/vacuum.c:1780-1827`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/src/query/vacuum.c#L1780-L1827), [`src/storage/heap_file.c:35345-35350`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/src/storage/heap_file.c#L35345-L35350)).
- **Swallowed Release errors still clear narrowing:** Every swallowed error path in [`vacuum_process_log_block`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/src/query/vacuum.c#L3970-L4110) (`vacuum_collect_heap_objects`, B-tree operations, `es_delete_file`) and [`vacuum_heap`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/src/query/vacuum.c#L1681-L1712) (`had_ignored_error` checked before `ER_VACUUM_OOS_LOOKUP_DEFERRED`, and non-deferral page errors) clears `can_narrow`.
- **Exponential back-off (`CBRD-28276`) synchronization & lifetime:** [`vacuum_oos_retry_filter_finish_block`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/src/query/vacuum.c#L4204-L4212) runs before `vacuum_finished_block_vacuum` enqueues completion to the vacuum master, establishing a strict happens-before edge before `vacuum_data_mark_finished` updates `m_retries` and redispatches the block. `set_job_in_progress ()` preserves `VACUUM_BLOCK_FLAG_INTERRUPTED`, so `was_interrupted` stays `true` until completion erases the block via `on_vacuumed`.
- **OOS page reuse (`CBRD-28281`):** `VACUUM_OOS_EMPTIED_PAGES` and `vacuum_oos_reclaim_empty_pages` were cleanly removed in the merge; retried chain deletes remain idempotent via identity stamps.

## Non-blocking minor notes

1. **New-file license header formatting (`CBRD-29134`):** [`src/query/vacuum_oos_retry_filter.hpp:1-4`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/src/query/vacuum_oos_retry_filter.hpp#L1-L4) and [`unit_tests/oos/test_oos_vacuum_retry_filter.cpp:1-4`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/unit_tests/oos/test_oos_vacuum_retry_filter.cpp#L1-L4) keep an empty ` *` comment line above `Copyright 2016 CUBRID Corporation` (legacy `apache_src2.txt` template). `.github/workflows/check.yml`'s `license` job passes with `apache_src2.txt`, though [`docs/pull-requests.md:10`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/docs/pull-requests.md#L10) specifies `apache_src4.txt` (no blank line) for new files added after 11.4.
2. **Release-mode wait slack in `TwoDeferredHeapsNarrowToRemainingHeapThenFinish`:** [`unit_tests/oos/test_oos_real_vacuum_server.cpp:2641-2644`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/unit_tests/oos/test_oos_real_vacuum_server.cpp#L2641-L2644) calls `next_rerun_window_sec (block, 4)` for `ran_one` right after releasing `w1` while `w2` is still held. In Release builds (`FI_INSERTED(800000) == 0`), `h1_reclaimed` can return while the worker is still blocked for `CUBRID_PAGE_LATCH_TIMEOUT_IN_MSECS` (2000 ms in `OOS_HEADER_HELD_ENV`) on `w2`, consuming 2 s of the 4 s slack before the back-off timer starts. It passes with ~2 s margin under the configured 2000 ms timeout; adding `ceil(latch_timeout_msecs / 1000)` to `slack_sec` would harden it against larger timeouts.

## Safety facts

Unless a level is given, each fact is a source argument (level 3).

| Fact | Evidence |
|---|---|
| A narrowed rerun skips only records that an earlier run finished, including Internal LOB (`CBRD-26929`) and Release-mode error paths. | Both reviewers confirmed `can_narrow` clearing and heap-VFID keying across `vacuum.c`, `vacuum_oos.cpp`, and `oos_file.cpp`; all 6 PR vacuum tests pass in `debug_gcc_unit` (level 4). |
| `vacuum_Oos_retry_filter` updates happen-before any master redispatch under `CBRD-28276` back-off and clear on completion, shutdown, and boot. | `vacuum_oos_retry_filter_finish_block` precedes `vacuum_finished_block_vacuum`; `vacuum_boot`, `vacuum_stop_master`, and `vacuum_finalize` call `clear ()`. |
| `vacuum_heap_page` handles both `vacuum_heap` (`oos_files == NULL`, `&had_ignored_error`) and `heap_vacuum_all_objects` (`&oos_files`, `NULL`). | `vacuum.c:1780, 1818-1827, 1978`; `heap_file.c:35345-35350`. |
| Crash recovery and HA are unaffected. | The PR adds no log record, disk format, or `VACUUM_DATA_ENTRY` change; `vacuum_Oos_retry_filter` is in-memory only. |

## Coverage and verification

Per-file coverage and the full command log: [pr-9222-review-coverage.md](pr-9222-review-coverage.md).

| Check at `087150b523` | Result |
|---|---|
| `just configure-build-and-install` (`debug_gcc_unit`) | Exit 0; clean configure, build, and install |
| `cubrid-static-check a06e9f5af550cb0b2c9dcd0d049ddb0deb0a54b5 087150b523fdae20e4f4e6eb3f5a406f23c84588` (after `just clangd-refresh`) | Exit 0; 0 new cppcheck, 0 clang-tidy, 0 CPD clones, 0 complexity flags |
| `ctest --test-dir build_preset_debug_gcc_unit --no-tests=error --output-on-failure -R "vacuum\|oos_db"` | 27/28 passed (`183.46 s`); all 6 PR #9222 tests passed (`test_oos_vacuum_retry_filter`, `test_oos_real_vacuum_narrow_retry_{heap,notify,two_heaps,dropped_heap,reclaim_fault}`), plus `test_oos_vacuum_retry_schedule` and `test_oos_real_vacuum_latch_timeout_backoff`. 1 pre-existing `develop` failure in `test_oos_vacuum_server` (`HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute`, `-1` vs `-1396`), untouched by PR #9222. |
| GitHub `check.yml` + `TC Merge Gate` (`gh pr checks 9222`) | 6/6 passed (`Check TC PRs`, `code-style`, `cppcheck`, `license`, `memory-monitor-check`, `pr-style`); `gha-ci` running at snapshot time |
| `cubrid-tc-rules-check` (`CUBRID/cubrid-testcases`, `#5057`) | Exit 0 (`0` TC files) |
| `cubrid-tc-rules-check` (`CUBRID/cubrid-testcases-private-ex`, `#5804`) | Exit 0 (`0` TC files) |

```text
cubrid-tc-rules-check origin/tc/pr-9222 (f94681bd5a) vs origin/develop (merge-base d2e27f8dfd)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

```text
cubrid-tc-rules-check origin/tc/pr-9222 (e2b79df3ce) vs origin/develop (merge-base 9233e79b5a)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

**Testcase PRs:** Both `tc/pr-9222` PRs (`CUBRID/cubrid-testcases#5057`, `CUBRID/cubrid-testcases-private-ex#5804`) hold only `develop` merges with 0 changed TC files. Both `sql/AGENTS.md` (from `cubrid-testcases` `origin/develop`) and `shell/AGENTS.md` (from `cubrid-testcases-private-ex` `develop`) were read. Because the change only narrows internal vacuum reruns with no SQL-visible behavioral change, the OOS C++ unit tests are the appropriate verification surface. Per `CUBRIDQA-1742` (`tc-pin`), both Draft TC PRs stay open until the engine PR merges.

**Not run locally at `087150b523`:** Release unit-test execution (`release_gcc_unit`; previously executed at `a2b8179de8` with `C1` probe 2/2 and 3s-delay DROP test 3/3) and the full `test_sql`, `test_medium`, `test_shell`, and `test_sql_by_cci` suites (running in `gha-ci`).

## Pre-existing issues (not caused by this PR)

- **`test_oos_vacuum_server` failure on `develop` (`a06e9f5af5`):** `OosVacuumCodePathServer.HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute` ([`unit_tests/oos/test_oos_vacuum_server.cpp:361`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/unit_tests/oos/test_oos_vacuum_server.cpp#L361)) expects `ER_HEAP_OOS_BAD_INLINE_HEADER` (`-1396`) and receives `-1`; neither `heap_recdes_get_oos_refs` nor `test_oos_vacuum_server.cpp` is modified by PR #9222.
- **Release-mode page-error loop in `vacuum_heap` (carried forward from prior review):** In [`src/query/vacuum.c:1716-1729`](https://github.com/CUBRID/cubrid/blob/087150b523fdae20e4f4e6eb3f5a406f23c84588/src/query/vacuum.c#L1716-L1729), the Release-only `continue` after a page-level error does not advance `page_ptr`. This PR clears `can_narrow` before that branch, so narrowing is unaffected.

## Dropped candidates

- **Core Vacuum Systems Reviewer (`Gemini Neon (XHigh)`):** 5 hypotheses rejected with source evidence (`oos_unpack_reclaim_intent` OOM leaving `heap_hfid_out` null; slot-1 Release error followed by slot-2 lookup deferral on the same page; narrowed rerun aborted before finishing losing remaining deferred heaps; `m_retries.forget_before` leaving stale filter entries; CMake header registration).
- **Concurrency & Test Reviewer (`Gemini Hydrogen (High)`):** 3 hypotheses rejected (back-off sizing in Tests 4 and 5; stale `interrupted_runs(block)` under-sizing `next_rerun_window_sec` in Tests 1, 2, and `h1_window`/`h2_window` of Test 3; CI `license` job rejection).

## Budget accounting

- **Mode:** bounded, no hard cap enforced.
- **Agents:** 2 specialist reviewers (`Gemini Neon (XHigh)` for Core Vacuum Systems; `Gemini Hydrogen (High)` for Concurrency & Tests), 0 retries. Both answered the shared post-merge narrowing safety challenge independently. Token consumption for subagents is unmeasured/unknown in this harness.
- **Coordinator:** ran `debug_gcc_unit` configure/build/install, `just clangd-refresh`, `cubrid-static-check`, `ctest` (28 vacuum/OOS DB tests), and both `cubrid-tc-rules-check --fetch` checks.

## Previous snapshots

- `a2b8179de87c59a7eaa8df9285384fa0e32c4d62` (2026-12-17): `no-confirmed-findings` (`C1` and `T1` fixed and replayed; flagged `develop` merge conflict). [Report](https://github.com/vimkim/my-cubrid-docs/blob/019c713951d8e6810a0886323aa3ca0fd7ada909/cbrd-28819/pr-9222-review.md), [coverage](https://github.com/vimkim/my-cubrid-docs/blob/019c713951d8e6810a0886323aa3ca0fd7ada909/cbrd-28819/pr-9222-review-coverage.md).
- `87d756399565912bfcd980aaafac31e340ccaa6b` (2026-12-16): `no-confirmed-findings` with two `P3` findings (`C1`, `T1`). [Report](https://github.com/vimkim/my-cubrid-docs/blob/5ec5b530013a48d4117bb2ed7013bf356750e04f/cbrd-28819/pr-9222-review.md), [coverage](https://github.com/vimkim/my-cubrid-docs/blob/d9fa1825dc02b3b13a48d26f29f134a8d26f91/cbrd-28819/pr-9222-review-coverage.md).
- `bc6b9834446963ff63fe3f3e5194c760ed9038b3` (2026-12-15) and `90903b807b640a2394e4fb4e6b08704babc0f6c1` (2026-12-14): `no-confirmed-findings`.
