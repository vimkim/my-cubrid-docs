# Code Review Report: CUBRID/cubrid#9059 (CBRD-26971)

- **Repository:** `CUBRID/cubrid`
- **Pull Request:** [#9059](https://github.com/CUBRID/cubrid/pull/9059) — `[CBRD-26971] Record the end of a sub-transaction in m_event_type instead of overwriting m_last_completed_mvccid`
- **Author:** `hornetmj`
- **Related Tickets:** `CBRD-26971`, `CBRD-28865` (shares the identical 1-line fix)
- **Review Date:** 2026-12-28 (`Asia/Seoul`)
- **Comparison Mode:** Merge-base (`git diff 6a31cab206a2fc33b36c22c1681801bff8e3308e...fed035cc51492b9fadd4f528f90ad2f6e4a8450b`)
- **Base SHA:** `6a31cab206a2fc33b36c22c1681801bff8e3308e` (`develop`)
- **Head SHA:** `fed035cc51492b9fadd4f528f90ad2f6e4a8450b` (`CBRD-26971-commit-stats`)
- **Merge-Base SHA:** `6a31cab206a2fc33b36c22c1681801bff8e3308e`

## Verdict and Follow-up

- **Verdict:** `no-confirmed-findings`
- **Confirmed Findings:** `0` (`P0: 0`, `P1: 0`, `P2: 0`, `P3: 0`), `blocking_count: 0`
- **Follow-up Review Required:** `no`
- **Formal GitHub Review Decision:** `APPROVE` (zero blocking findings remain; all applicable coverage for the pinned snapshot is complete)

The original PR scope (moving global unique statistics updates and logging out of `m_active_trans_mutex`) was superseded when [`CUBRID/cubrid#9050`](https://github.com/CUBRID/cubrid/pull/9050) (`3ccf8d3519b7f45785996275c6115f1bd293af8a`) merged into `develop` on 2026-12-14. After resolving the `develop` merges (`928e44faec`, `fed035cc51`) in favor of `develop`, the entire net diff of `#9059` against `6a31cab206a2fc33b36c22c1681801bff8e3308e` is a single 1-line bug fix in [`mvcctable::complete_sub_mvcc`](https://github.com/CUBRID/cubrid/blob/fed035cc51492b9fadd4f528f90ad2f6e4a8450b/src/transaction/mvcc_table.cpp#L579-L601) (`+1 / -1` in `src/transaction/mvcc_table.cpp`).

## Author Response Verification (Since 2026-12-23)

Following `vimkim`'s 2026-12-23 comment noting that `cbrd_28114.sql` had been fixed in `CUBRID/cubrid-testcases#5111`, asking to inspect `test_sql_by_cci` on re-run, and deferring the identical `CBRD-28865` fix to `#9059`, the author responded with:

1. **1 commit (`fed035cc51`, 2026-12-24):** Merged `develop` (`6a31cab206`) into `CBRD-26971-commit-stats`. Direct diff verification confirms the merge introduced no extra changes outside `develop`; the net PR diff remains solely the 1-line change from commit `eec35d8cd9`.
2. **4 PR comments + 1 inline thread reply:**
   - Confirmed `cbrd_28114.sql` and `test_sql_by_cci` fixes in `develop` / `cubrid-testcases#5111` and `#5318`, and confirmed that the identical 1-line fix for `CBRD-28865` will merge via `#9059`.
   - Triggered `/run all` and `/run rerun` to re-verify CI against updated `develop` and testcase `develop` tips (`gha-ci: build (debug)`, `build (release)`, `test_medium`, `test_sql`, and `test_sql_by_cci` all passed on `fed035cc51`; `test_shell` failed).
   - Replied on 2026-12-27 to `hgryoo`'s outdated inline thread on `src/transaction/log_tran_table.c:4372` explaining that the entry-locking code was dropped after `#9050` merged and asking `hgryoo` to resolve the thread.

## Confirmed Findings

None. Zero defects were found within the inspected scope (`src/transaction/mvcc_table.cpp`).

## Non-Blocking Minor Observations

- **Stale PR description body:** The PR body still describes the pre-`#9050` global unique statistics mutex refactor (`logtb_tran_lock_global_unique_stats`, etc.) rather than the remaining 1-line fix in `complete_sub_mvcc`. Updating the PR description or squash commit message before merge is recommended for history clarity, but does not block code approval.
- **Open review thread & CI status (outside code-review `APPROVE`):** `hgryoo`'s outdated thread on `src/transaction/log_tran_table.c` remains open awaiting `hgryoo` to close it, and `gha-ci: test_shell` failed on `fed035cc51`. Both must be handled separately per merge/CI policy before merging.

## Safety Facts and Effects Outside the Diff

| Item | Changed Behavior & Contract | Safety Fact & Pinned Evidence | Evidence Level |
|---|---|---|---|
| Informational field assignment in [`mvcctable::complete_sub_mvcc`](https://github.com/CUBRID/cubrid/blob/fed035cc51492b9fadd4f528f90ad2f6e4a8450b/src/transaction/mvcc_table.cpp#L590-L595) | Previously line 592 assigned `m_current_trans_status.m_last_completed_mvccid = mvccid` and line 593 immediately overwrote `m_last_completed_mvccid` with `mvcc_trans_status::SUBTRAN` (`2`), leaving `m_event_type` untouched. The fix sets `m_current_trans_status.m_event_type = mvcc_trans_status::SUBTRAN`, matching [`mvcctable::complete_mvcc`](https://github.com/CUBRID/cubrid/blob/fed035cc51492b9fadd4f528f90ad2f6e4a8450b/src/transaction/mvcc_table.cpp#L535-L537). | Both `m_last_completed_mvccid` (`MVCCID`) and `m_event_type` (`mvcc_trans_status::event_type`) are declared `// just for info` in [`mvcc_table.hpp`](https://github.com/CUBRID/cubrid/blob/fed035cc51492b9fadd4f528f90ad2f6e4a8450b/src/transaction/mvcc_table.hpp#L41-L56). Repo-wide search across `src/` and `unit_tests/` confirms zero runtime consumers read either field; only `mvcc_table.cpp` initializes and copies them in [`next_tran_status_finish`](https://github.com/CUBRID/cubrid/blob/fed035cc51492b9fadd4f528f90ad2f6e4a8450b/src/transaction/mvcc_table.cpp#L513-L520). | Level 3 / Level 4 |
| Concurrency & lock discipline in [`mvcctable::complete_sub_mvcc`](https://github.com/CUBRID/cubrid/blob/fed035cc51492b9fadd4f528f90ad2f6e4a8450b/src/transaction/mvcc_table.cpp#L579-L601) | Mutates `m_current_trans_status.m_event_type` instead of `m_last_completed_mvccid` during sub-transaction completion. | Mutation happens inside `std::unique_lock<std::mutex> ulock (m_active_trans_mutex)` (`mvcc_table.cpp:584-598`), after `next_trans_status_start` increments `m_version` and before `next_tran_status_finish` copies the fields to `m_trans_status_history[next_index]` and stores `m_trans_status_history_position`. `m_active_mvccs` bitset updates, `m_version` ordering, and `m_current_status_lowest_active_mvccid` are unchanged. | Level 3 |
| Callers of `logtb_complete_sub_mvcc` | All callers enter via [`logtb_complete_sub_mvcc`](https://github.com/CUBRID/cubrid/blob/fed035cc51492b9fadd4f528f90ad2f6e4a8450b/src/transaction/log_tran_table.c#L5958-L5978) (`src/query/query_executor.c:26354`, `src/query/dblink_2pc_daemon.c:787`, and OOS unit tests). | Signature (`void complete_sub_mvcc (MVCCID mvccid)`) and caller contract (`MVCCID_IS_VALID (mvccid)` assert, `lock_unlock_transaction_mvccid` order) are unchanged. | Level 3 / Level 4 |

## Verification and Coverage

See [pr-9059-review-coverage.md](pr-9059-review-coverage.md) for the complete subsystem coverage matrix.

| Check | Revision / Mode | Command / Source | Result |
|---|---|---|---|
| Net PR diff inspection | `6a31cab206...fed035cc51` | `git diff 6a31cab206a2fc33b36c22c1681801bff8e3308e...fed035cc51492b9fadd4f528f90ad2f6e4a8450b` | 1 file (`src/transaction/mvcc_table.cpp`), `+1 / -1` |
| Static analysis (`cubrid-static-check`) | `6a31cab206`..`fed035cc51` (`build_preset_debug_gcc` compile DB) | `cubrid-static-check --compile-db ... 6a31cab206a2fc33b36c22c1681801bff8e3308e fed035cc51492b9fadd4f528f90ad2f6e4a8450b` | Exit 0 — 0 new findings (`cppcheck`: 0, `clang-tidy`: 0, PMD CPD: 0, `lizard`: `complete_sub_mvcc` CCN 1, Length 23) |
| Dual-mode C++17 syntax/compile check | `fed035cc51` (`SA_MODE` and `SERVER_MODE`) | `g++ ... -fsyntax-only src/transaction/mvcc_table.cpp` with `-DSA_MODE` and `-DSERVER_MODE` flags | Exit 0 for both `SA_MODE` and `SERVER_MODE` (0 warnings/errors) |
| Repo-wide consumer search | `fed035cc51` | `rg -n 'm_event_type\|m_last_completed_mvccid\|complete_sub_mvcc\|SUBTRAN' .` | Confirmed 0 runtime readers of `m_event_type` or `m_last_completed_mvccid` |
| GitHub CI (`gha-ci` & lint checks) | `fed035cc51` | `gh api repos/CUBRID/cubrid/commits/fed035cc51.../check-runs` & `statuses` | Passed: `build (debug)`, `build (release)`, `test_medium`, `test_sql`, `test_sql_by_cci`, `code-style`, `cppcheck`, `license`, `memory-monitor-check`, `pr-style`, `Check TC PRs`. Failed: `gha-ci: test_shell` |

## Unverified Risks and Dropped Candidates

- **Unverified risks:** None. No safety invariants depend on runtime behavior of `m_event_type` or `m_last_completed_mvccid`.
- **Dropped candidates:** None.
- **Pre-existing / separate items:** `gha-ci: test_shell` failure on `fed035cc51` and the linked testcase PR `CUBRID/cubrid-testcases-private-ex#5595` (for the pre-`#9050` concurrent unique-stats regression coverage) are outside this 1-line code diff's correctness verdict.

## Budget Accounting

- **Budget mode:** Bounded (no explicit user ceiling; no hard cap enforced; overshoot is possible in principle).
- **Actual agent count:** 1 (combined Coordinator + Systems/Concurrency pass; scaled down from 5 specialist seats due to the 1-line informational-field diff; Storage/Performance, Recovery, and HA marked N/A with code-based justification).
- **Retries:** 0.
- **Telemetry:** Account-wide usage attribution is unavailable per assignment.
