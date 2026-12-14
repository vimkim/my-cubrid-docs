# CBRD-28819 PR draft context

Companion record for [pr-body.md](pr-body.md). Not uploaded.

## Identity

- Ticket: [CBRD-28819](https://jira.cubrid.org/browse/CBRD-28819) (`Open` when the draft was written, 2026-12-14)
- Scope: Narrow interrupted vacuum log block reruns caused solely by OOS lookup/reclaim deferrals to the deferred heap VFID(s) only, using an in-memory per-block filter (`vacuum_oos_retry_filter`).
- Source repository and branch: `vimkim/cubrid`, branch `CBRD-28819`
- Base: `CUBRID/cubrid` `develop` (merge base `7f707af0cea0c2bccf2afa1bcb5fd24de16b9b9e`)
- `SOURCE_COMMIT`: `90903b807b640a2394e4fb4e6b08704babc0f6c1`
- Commit: `90903b807b` (`[CBRD-28819] Retry only OOS-deferred heaps in interrupted vacuum log blocks`)
- Observed remote head before publication: branch `CBRD-28819` absent on `vk` (`git ls-remote --heads vk CBRD-28819` empty, 2026-12-14); no PR for `vimkim:CBRD-28819` on `CUBRID/cubrid`.

## Proposal

- Target repository: `CUBRID/cubrid`; operation: `create`
- Proposed title: `[CBRD-28819] Retry only OOS-deferred heaps in interrupted vacuum log blocks`
- Operations:
  1. Push `CBRD-28819` (`SOURCE_COMMIT`) to `vk` (`github.com/vimkim/cubrid`), new branch, no force.
  2. `gh pr create --repo CUBRID/cubrid --draft --base develop --head vimkim:CBRD-28819 --assignee vimkim --title ... --body-file cbrd-28819/pr-body.md`
  3. JIRA transition intentionally skipped (`CBRD-28819` is `Open`; never auto-triage `Open` issues).
  4. Do NOT run `/run all`, `cubrid-pr-flow start`, `gh pr ready`, or reviewer requests yet (explicit user boundary).
- Docs integration: authorized by the user's Tier 1 workflow for `my-cubrid-docs` via `git-tier1-land`.

## Authorization

User instruction of 2026-12-14 (Stage 2 kickoff):

> User approved ~/.local/state/confirmed-issue-flow/CBRD-28819/plan.md. Proceed with Stage 2 implementation in /home/vimkim/gh/cb/CBRD-28819: implement the in-memory OOS deferred-heap retry filter, build with CMAKE_BUILD_PARALLEL_LEVEL=8 (-j8; dev2 total budget 40/40), run ctest + focused shell regression + cubrid-static-check, push branch without force and open a Draft PR (NO /run all or Ready transition yet, NO direct human pings, and do not force invalid JIRA transitions on Open CBRD-28819). Report commit SHA, test/static-check evidence, and Draft PR URL.

## Design summary

- `src/query/vacuum_oos_retry_filter.hpp` (new, header-only): `vacuum_oos_retry_filter` storing `std::map<std::int64_t, std::vector<VFID>>` protected by a leaf `std::mutex` (`MAX_TRACKED_BLOCKS = 4096`, `MAX_HEAPS_PER_BLOCK = 256`). All mutators/queries are `noexcept` and fall back to untracked full-block reruns on OOM, cap overflow, or null VFIDs.
- `src/query/vacuum.c`:
  - `vacuum_boot` / `vacuum_finalize`: `vacuum_Oos_retry_filter.clear ()`.
  - `vacuum_oos_retry_filter_prepare_block`: retrieves deferred heap VFIDs for interrupted non-partial blocks (`VACUUM_ER_LOG_WORKER | VACUUM_ER_LOG_JOBS`).
  - `vacuum_process_log_record_should_skip`: after advancing `worker->drop_files_version`, skips any record that is neither an MVCC heap operation nor `RVOOS_NOTIFY_VACUUM` for one of the deferred heaps (skipping `vacuum_is_file_dropped`, `vacuum_copy_data_from_log`, and `log_unzip`).
  - `vacuum_heap` & `vacuum_oos_note_deferred_heap`: records deferred `vfid` on `ER_VACUUM_OOS_LOOKUP_DEFERRED` and sets `can_narrow = false` on any non-deferral error.
  - `vacuum_oos_retry_filter_finish_block`: erases on `vacuum_complete`, updates/narrows only when `log_loop_complete && can_narrow && vacuum_is_oos_deferral (error_code) && !run_deferred_heaps.empty ()`.
  - `bridge_vacuum_oos_retry_filter_tracked_count` (`CUBRID_UNIT_TEST_ENABLED`): unit-test cleanup observer.
- `unit_tests/oos/`: `test_oos_vacuum_retry_filter.cpp` (7 tests) + 4 `OosRealVacuumHeaderHeld` cases in `test_oos_real_vacuum_server.cpp` (`test_oos_real_vacuum_narrow_retry`).

## Verification evidence (at `90903b807b`)

- Build: `debug_gcc_unit` preset configured, built, and installed with `CMAKE_BUILD_PARALLEL_LEVEL=8` (exit 0).
- `ctest` (full suite on `90903b807b`): **93/93 (100% passed)** in 406.89 s (including `test_oos_vacuum_retry_filter` 7/7 and `test_oos_real_vacuum_narrow_retry` 4/4).
- Focused shell regression (native `cubrid-testkit`, `TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1`, `cubrid-testcases-private-ex/develop` at `3b9ccc89b`, `commit_match=yes`):
  - `cbrd_27780`: `RUNNER_EXIT=0`, `verify` `total=1 success=1 fail=0`
  - `cbrd_27781`: `RUNNER_EXIT=0`, `verify` `total=1 success=1 fail=0`
  - `cbrd_27966`: `RUNNER_EXIT=0`, `verify` `total=1 success=1 fail=0`
  - `cbrd_27966_1`: `RUNNER_EXIT=0`, `verify` `total=1 success=1 fail=0`
- Code style: `.github/workflows/codestyle.sh` and `lefthook` pre-commit hook passed cleanly on all modified/added C/C++ files.
- `cubrid-static-check origin/develop HEAD` (`7f707af0ce`..`90903b807b`):

| Check | New | Time | Disposition |
| --- | --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 16 s | Clean |
| clang-tidy (bugprone-*) | 0 | 5 s | Clean |
| Duplicated code (PMD CPD, 100+ tokens) | 0 | 8 s | Clean |
| Function complexity (lizard) | 0 | 0 s | Clean (extracted 4 helpers so `vacuum_process_log_block` +1, `vacuum_process_log_record` +2, `vacuum_heap` +1) |

## Execution record

2026-12-14, under the Stage 2 instruction above:

1. Material checker passed; uploaded body SHA-256 `db49aae61ddc13393944a20d0dc9a9bce825e3a2ac23ad97295058050f011d79`.
2. Source push (no force): `vk` `CBRD-28819` created at `90903b807b640a2394e4fb4e6b08704babc0f6c1`.
3. Draft PR created: [CUBRID/cubrid#9222](https://github.com/CUBRID/cubrid/pull/9222), base `develop`, assignee `vimkim`, `isDraft: true`, `headRefOid: 90903b807b640a2394e4fb4e6b08704babc0f6c1`.
4. JIRA transition skipped (`CBRD-28819` is `Open`); `/run all`, `cubrid-pr-flow start`, and `gh pr ready` were not triggered per boundary.
