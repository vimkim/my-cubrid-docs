# Code review: CUBRID PR #8837 (CBRD-28017), head `9316071c5f`

**Goal:** review [CUBRID/cubrid#8837](https://github.com/CUBRID/cubrid/pull/8837), "[CBRD-28017] Fix OOS best-page search ignoring header access errors". This is the self-review gate of `cubrid-pr-flow`, attempt 1.

**Most consequential result:** no confirmed defect. The change does what it claims. When the OOS stats header cannot be accessed, `oos_find_best_page` now returns that error instead of growing the file. Every caller turns the `nullptr` into a non-zero error, and no latch, sysop, or partial value is left behind. The new tests pass on a debug build.

One intended behavior change needs attention. In a session with `lock_timeout = 0`, a concurrent OOS INSERT can now fail with `ER_LK_PAGE_TIMEOUT` when another thread holds the header latch. The PR body already lists this as an accepted trade-off. Two other notes are minor, non-blocking items.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`
- **Follow-up review required:** no. Every changed path was covered. The material safety facts are backed by source arguments from two independent reviewers (evidence level 3), and the new tests ran on the pinned head (level 4). No material risk remains unresolved. The minor items below are optional improvements.

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid, PR #8837 (draft; author vimkim; base `develop`, head branch `CBRD-28017`) |
| Base SHA | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Merge-base SHA | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Head SHA | `9316071c5f5542cdf93fa517376aa26d1d28f99e` |
| Comparison | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 9316071c5f5542cdf93fa517376aa26d1d28f99e` |
| Patch SHA-256 | `e26b36f6c1f6f925497b0310541262088a4ad656d652f3bf836665a745b3a629` |
| Changed paths | `src/storage/oos_file.cpp` (+77/−33), `src/storage/oos_file.hpp` (+3), `unit_tests/oos/test_oos_growth_sweep.cpp` (+53). No renames, deletions, submodules, or binary files. |
| Review date | 2026-11-30 |

## What changed

- New helper `oos_find_best_page_fix_header ()` ([oos_file.cpp:3187](https://github.com/CUBRID/cubrid/blob/9316071c5f5542cdf93fa517376aa26d1d28f99e/src/storage/oos_file.cpp#L3187)). It fixes the OOS stats header page with an unconditional WRITE latch and reads the stats record. On failure it returns the error and holds no page. A header without a stats record returns `ER_HEAP_OOS_CORRUPTED_RECORD`.
- `oos_find_best_page ()` ([3229](https://github.com/CUBRID/cubrid/blob/9316071c5f5542cdf93fa517376aa26d1d28f99e/src/storage/oos_file.cpp#L3229)) returns `nullptr` with the error set at three places:
  - when `file_get_sticky_first_page` fails;
  - when the first header fix fails;
  - when the header re-fix after `oos_stats_sync_bestspace` fails.

  Previously all three fell back to `oos_alloc_page_with_reclaim` (file growth). The re-fix used to propagate only `ER_INTERRUPTED`.
- Three `assert (false)` calls were removed after real runtime failures, in `oos_create_file_internal`, `oos_prepend_header` and `oos_file_alloc_new`. The `assert_release_error` check and the error return stay.
- A unit-test-only hook makes the next header fix fail, plus three tests for `ER_INTERRUPTED`, `ER_PAGE_LATCH_TIMEDOUT` and `ER_GENERIC_ERROR`.

## Confirmed findings

None.

## Minor findings (non-blocking)

**M1. Zero-wait sessions can fail an OOS INSERT on header latch contention.** This is an intended behavior change. Both reviewers found it independently (C1 and R1).
- **Where:** the unconditional WRITE fix in `oos_find_best_page_fix_header` ([3210](https://github.com/CUBRID/cubrid/blob/9316071c5f5542cdf93fa517376aa26d1d28f99e/src/storage/oos_file.cpp#L3210)), reached from the first fix (3249) and the re-fix (3311).
- **How it fails:** with `lock_timeout = 0`, `pgbuf_fix` turns an unconditional latch into a conditional one (`page_buffer.c:2332-2339`). A busy header then fails with `ER_LK_PAGE_TIMEOUT`.
- **Base behavior:** the INSERT fell through to `oos_alloc_page_with_reclaim`, which absorbs any non-interrupt sweep failure with `er_clear ()` ([2124-2129](https://github.com/CUBRID/cubrid/blob/9316071c5f5542cdf93fa517376aa26d1d28f99e/src/storage/oos_file.cpp#L2124)). `file_alloc` latches a different page (the file-manager header), so the INSERT grew the file and succeeded, with the stale error still set.
- **Most likely site:** the re-fix after the sync scan, because the header is deliberately released during the scan.
- **Default configuration:** an infinite lock timeout waits `pgbuf_latch_timeout_msecs` (300 s) and then ends with an abort-class error. Like every other latch wait, that is a stuck latch, not contention.
- **Assessment:** the PR body declares this trade-off ("인터럽트뿐 아니라 latch timeout, I/O 오류도 전달합니다. 일시적 latch timeout에서 INSERT가 실패할 수 있습니다"). It fits zero-wait semantics, and the function already behaves this way for latch errors inside `oos_stats_find_page_in_bestspace` (`OOS_FINDSPACE_ERROR`). Not blocking.
- **Optional:** name the zero-wait case (`ER_LK_PAGE_TIMEOUT`) in the PR remarks. If the team wants zero-wait INSERTs to keep working, absorb `ER_LK_PAGE_TIMEOUT` only at the re-fix site and fall through to growth. `ER_INTERRUPTED`, abort-class errors, I/O errors and corruption would still propagate.
- **Evidence:** level 3 (source path). No zero-wait contention probe was run.

**M2. NULL sticky page in a release build: an error code with an empty error area.** This is a diagnostic nit on an unreachable path.
- **Where:** [3238-3244](https://github.com/CUBRID/cubrid/blob/9316071c5f5542cdf93fa517376aa26d1d28f99e/src/storage/oos_file.cpp#L3238).
- **How it happens:** for a NULL sticky page, `file_get_sticky_first_page` calls `assert_release (false)` and returns `ER_FAILED`. Under NDEBUG that macro sets `ER_FAILED_ASSERTION` with `ER_NOTIFICATION_SEVERITY` (`error_manager.h:188-189`), and notification severity clears the error area (`error_manager.c:1584-1587`). `ASSERT_ERROR ()` is debug-only.
- **Effect:** callers still get a non-zero code, because `ASSERT_ERROR_AND_SET` yields `ER_FAILED`. Only the error message is empty.
- **Reachability:** a committed OOS file always has a sticky header with a stats record (see F5), so this path cannot be reached.
- **Optional:** when `er_errid () == NO_ERROR`, set `ER_HEAP_OOS_CORRUPTED_RECORD`, as the missing-stats branch already does.
- **Not counted as P3:** it has no reachable consequence and cannot be executed.

**M3. The tests do not reach the re-fix site or other uncommon paths.** This is missing evidence, not a defect.
- **Not covered:**
  - The hook fires only on the first header fix. The test file never reaches the sync branch, because `num_other_high_best / num_pages` stays below `OOS_BESTSPACE_SYNC_THRESHOLD`. So the re-fix failure at 3311 is not exercised.
  - The `oos_hdr == NULL` branch, which is release-only because `oos_get_header_stats_ptr` asserts first in debug.
  - Partial-chain abort for a multi-chunk value.
  - The `oos_insert_many` batch path.
- **Why this is acceptable:** the re-fix site calls the same helper, and both reviewers established its failure path from source: no page is held, and it returns `nullptr` (level 3).
- **Optional:** let the hook fail the Nth fix, and seed the file so the sync branch runs.

## Safety facts and effects outside the diff

| ID | Safety fact | Owner(s) | Pinned source | Evidence | Result |
|---|---|---|---|---|---|
| F1 | A `nullptr` from `oos_find_best_page` always reaches the caller as a non-zero code. Nothing treats `nullptr` as "grow" or "retry". | both (shared question) | `ASSERT_ERROR_AND_SET` at oos_file.cpp:2256 and 2628; error_manager.h:263-273. Callers: `oos_insert`/`oos_insert_many` → `heap_oos_insert_serialized_values` (heap_oos.cpp:938-941) → `heap_attrinfo_insert_to_oos` (heap_file.c:14871-14876). `heap_oos.cpp:290` and `locator_sr.c:7230-7239` re-derive the code safely. | 3, plus 4 (new tests assert the returned code and `er_errid ()`) | Cleared |
| F2 | No latch is held after an error return: no leaked or double-unfixed header, and no leaked `found_page`. | systems/concurrency | helper 3187-3222 sets both outputs to NULL; re-fix 3299-3315 unfixes before the sync; `found_page` is non-NULL only on FOUND, which breaks out of the loop | 3; 4 (tests run in debug with page-fix checks, and the retry INSERT after the failure succeeds) | Cleared |
| F3 | The early returns happen before any logged change. The re-fix site follows only an unlogged hint dirty plus an in-memory cache sync. | storage/recovery | `oos_hdr_page_set_dirty_unlogged` (3299); `oos_stats_sync_bestspace` writes local `tmp_hdr` and the global cache | 3 | Cleared |
| F4 | No partially inserted OOS value can commit. Chunks already written are undoable `RVOOS_INSERT`, the heap stub is never built (heap_file.c:15625-15631), and the statement or flush topop is aborted. | both (shared question) | query_executor.c:23795-23798; locator_sr.c topop `exit_on_error`; `oos_insert_many` cleanup via `scope_exit` (2330-2338) | 3 | Cleared. This error class already existed in the base (re-fix `ER_INTERRUPTED`, `file_alloc` failure). |
| F5 | A committed OOS file always has a sticky header with a stats record, so `ER_HEAP_OOS_CORRUPTED_RECORD` is not a spurious regression. | both | `oos_create_file_internal` creates the header and record in one sysop (1170-1229); `heap_oos_find_vfid_internal` wraps creation and publication in a sysop (heap_file.c:14559-14588) | 2-3 | Cleared. A pre-existing window, a concurrent reader during the rollback of a lazily created file, predates this PR. The base asserted or grew a file about to be destroyed; the head returns an error, which is no worse. |
| F6 | Removing `assert (false)` hides no programming error. `assert_release_error (er_errid () != NO_ERROR)` remains at all three sites, and the release behavior is unchanged. | both | 1158-1164, 2142-2149, 3156-3164; `log_sysop_abort` takes the no-change branch after `file_alloc` aborts its own nested sysop | 2-3 | Cleared |
| F7 | The test hook exists only under `CUBRID_UNIT_TEST_ENABLED`, consistently in the static, setter, declaration and use. The `er_set` argument counts match `cubrid.msg`. | systems | guards at oos_file.cpp 173-223 and 4812-5104, oos_file.hpp 302-358; `ER_PAGE_LATCH_TIMEDOUT` takes 2 args (msg 836) | 2; build passes | Cleared |
| HA | The applier calls `oos_insert` (`locator_repl_force` → `locator_oos_insert_force`). No log record, payload, or ordering changes. Latch errors are in `LA_RETRY_ON_ERROR`, so the slave retries cleanly instead of swallowing the error and growing the file. | storage/recovery/HA | locator_sr.c:7191-7243; log_applier.h:34-42 | 2 | No contract change. How the applier handles a non-retried `ER_INTERRUPTED` or `ER_HEAP_OOS_CORRUPTED_RECORD` was not traced; these are pre-existing error classes. |

## Coverage and verification

See [coverage.md](coverage.md), the reviewer reports ([systems-concurrency.md](reviewers/systems-concurrency.md), [storage-recovery-ha.md](reviewers/storage-recovery-ha.md)), and the test excerpts in [evidence/test-results.md](evidence/test-results.md). Every changed path has an owner and a result. The shared challenge question went to both reviewers (opus and sonnet), who answered it independently. Both cleared it with matching safety facts F1 and F4.

Checks run by the coordinator, on head `9316071c5f`, preset `debug_gcc` (GCC Debug with `UNIT_TEST_OOS=ON`), in worktree `~/gh/cb/CBRD-28017-pr-8837`:

| Check | Command | Result |
|---|---|---|
| Configure and build | `direnv exec . just configure-build` | passed (exit 0, 1783/1783 targets) |
| Install and runtime init | `direnv exec . just build-and-install`, then `cub-workenv init` | passed |
| OOS ctest, attempt 1 | `ctest -R oos -j4` | **Inconclusive** (environment). The DB fixtures failed because `CUBRID_DATABASES` was unset: no runtime had been initialized. |
| OOS ctest, attempt 2 | `ctest -R oos` | **Inconclusive** (environment). `CUBRID_DATABASES` is baked in at configure time, and the build had been configured before the runtime init. |
| OOS ctest, attempt 3, after reconfigure | `ctest -R oos` (serial) | 71/73 passed, including `test_oos_growth_sweep`. Two tests, `test_oos_workspace_storage_policy` and `test_oos_workspace_lob`, hit the fixed 60 s ctest `TIMEOUT` while the host load average was 246 on 80 cores. Neighboring workspace tests took 48-58 s. |
| Workspace timeout recheck | `bin/test_oos_workspace` with the same 4 test names, run directly with a 400 s limit | **passed**, 4/4, 9.8-12.2 s each. The timeouts were caused by host load, not by this change. |
| New tests, verbose | `ctest -V -R "oos_setup_db\|oos_cleanup_db\|test_oos_growth_sweep"` | passed. `HeaderFixInterruptFailsInsertWithoutGrowth`, `HeaderFixLatchTimeoutFailsInsertWithoutGrowth` and `HeaderFixGenericErrorFailsInsertWithoutGrowth` all OK; 19/19 in the binary. |

Not run:
- the new tests against the base, for attribution. The PR body reports that they fail on the base with `NO_ERROR`. No defect needed attribution.
- a release build (`-Werror`). Both reviewers checked that the new `assert` and `ASSERT_ERROR` calls compile out without leaving unused variables.
- a zero-wait contention probe (M1).
- `cubrid-static-check`.
- full CI. `/run all` is triggered separately by `cubrid-pr-flow`.

## Unverified risks and dropped candidates

- **Material unverified risks:** none.
- **Dropped or merged candidates:**
  - Systems/concurrency, 2 candidates. C1 merged into M1. C2 became M2, kept as non-blocking because it is unreachable and cannot be executed.
  - Storage/recovery/HA, 2 candidates. R1 merged into M1. R2 became M3 (missing evidence).
  - Rejected hypotheses, with evidence in the reviewer reports:
    - double unfix or leaked header at the re-fix
    - `found_page` leak
    - a spurious corrupted-record error on a legitimate file
    - ODR or link mismatch from the test hook
    - wrong `er_set` arity
    - a stale error from the ignored `oos_stats_sync_bestspace` result (the sync clears its own errors)
    - unlogged state needing undo
    - `log_sysop_abort` clearing the error
    - a replication format change
- **One reviewer disagreement, resolved by the coordinator:**
  - The two reviewers disagreed on whether `assert_release (false)` leaves an error set in release builds.
  - Source shows `ER_NOTIFICATION_SEVERITY`, and `er_set` clears notification-severity errors (`error_manager.c:1584-1587`).
  - The systems reviewer is correct, and M2 follows from that.
- **Pre-existing:** a concurrent reader of a lazily created OOS file during its creator's rollback can see a header without a stats record (F5). This is unrelated to this PR and not filed here.

## Budget accounting

- **Mode:** bounded. No absolute budget was given, and no hard cap was enforced.
- **Targets:** about 30 tool calls or 25 minutes per reviewer.
- **Agents:** 2 reviewers, model `opus` and model `sonnet`, from the pstack `interrogate reviewers` pool. No retries.
- **Measured from the harness:**

| Reviewer | Subagent tokens | Tool uses | Wall time | Target |
|---|---|---|---|---|
| systems/concurrency (opus) | about 118.6k | 48 | about 4.8 min | tool-call target exceeded |
| storage/recovery/HA (sonnet) | about 201.5k | 67 | about 7.8 min | tool-call target exceeded |

- **Coordinator:** usage not measured. The overshoot went to tracing the zero-wait latch conversion and the applier and executor topop paths that the assigned questions required.
- **Account allowance:** not observed.
