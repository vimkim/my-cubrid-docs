# CBRD-28522 PR context

## Source and target

| Field | Value |
| --- | --- |
| Ticket | [CBRD-28522](https://jira.cubrid.org/browse/CBRD-28522) (Sub-task, Open, unassigned) |
| SOURCE_COMMIT | `529115135b1a1011a0defc179fe66522a72a1b56` |
| Base | `CUBRID/cubrid:develop` at `64f49d2054` (observed 2026-12-04) |
| Source repository / branch | `vimkim/cubrid` : `CBRD-28522` |
| Observed remote head | branch absent on `vk` before publication |
| Target repository | `CUBRID/cubrid` |
| Operation | create (Draft) |
| Proposed title | `[CBRD-28522] Register the OOS vacuum notification tests in ctest` |
| Docs branch / integration | `cbrd-28522-pr-body` -> `main` (Tier 1, `git-tier1-land`) |
| Body / context | `cbrd-28522/pr-body.md`, `cbrd-28522/pr-context.md` |

## Authorization (standing instruction)

Herdr Commander kickoff for Space w2YF, quoting the user (2026-12-04): "User authorized (2026-12-04): implement, verify locally, push branch to vk, open Draft PR to CUBRID/cubrid:develop, and run cubrid-pr-flow start --pr <N> --ticket <TICKET> --json (parallel /run all + self-review + Greptile, auto Ready on pass). [...] Never merge PRs, never mutate JIRA, never resolve review threads."

Proposed operations:

1. `git push vk CBRD-28522` (new branch, no force).
2. `gh pr create --repo CUBRID/cubrid --draft --base develop --head vimkim:CBRD-28522 --assignee vimkim --title "<proposed title>" --body-file cbrd-28522/pr-body.md`.
3. `cubrid-pr-flow start --pr <N> --ticket CBRD-28522 --parallel-ci --json`.
4. Docs integration of this directory (Tier 1, already authorized).

## Change

`unit_tests/oos/CMakeLists.txt` only: two new ctest entries on `test_oos_real_vacuum_server`.

- `test_oos_real_vacuum_notify`: 2 `OosRealVacuum` notification tests; `OOS_DB`, `RUN_SERIAL`, `TIMEOUT 60`.
- `test_oos_real_vacuum_latch_timeout_notify`: 3 `OosRealVacuumHeaderHeld` notification tests; same properties plus `ENVIRONMENT ${OOS_HEADER_HELD_ENV}`.

The tests came in squashed with #7990 (CBRD-26357), `68a9c7766f`; history gives no reason for leaving them out. All 5 pass, so none were removed or disabled.

## Dependency on PR #8895 (CBRD-28605)

- Without #8895, `just build` with `UNIT_TEST_OOS=ON` at `529115135b` fails: `too few arguments to function 'int heap_alloc_new_pages(..., cubstorage::bestspace*)'` at `test_oos_real_vacuum_server.cpp:1048,1096,1431` and `test_oos_vacuum_server.cpp:1243`.
- Decision: do not duplicate the 4-line #8895 fix. Verification ran with the #8895 diff applied as an uncommitted patch, then reverted before commit (`git status` clean except the committed CMake change).
- `.github/workflows/` has no `UNIT_TEST*` / `ctest` step, so gha-ci does not build the unit tests and is unaffected.

## Overlap with PR #8493 (CBRD-28281)

#8493 adds `test_oos_real_vacuum_update_notify` (`OosRealVacuumUpdateNotify.*`) at the same hunk (after `test_oos_real_vacuum_snapshots`) and in the same `set_tests_properties` list. Expect a trivial textual rebase conflict for whichever merges second.

## Verification (local, debug_gcc, UNIT_TEST_OOS=ON, #8895 applied temporarily)

- `cub-workenv init --no-db` for the worktree, then reconfigure (the OOS fixtures capture `CUBRID_DATABASES` at configure time).
- `ctest --no-tests=error --output-on-failure --verbose -R test_oos_real_vacuum`: 10/10 passed in 139 s.

| Entry | Result | Time |
| --- | --- | --- |
| oos_setup_db | Passed | 18.27 s |
| test_oos_real_vacuum_rows | Passed | 10.91 s |
| test_oos_real_vacuum_snapshots | Passed | 20.85 s |
| **test_oos_real_vacuum_notify** (new) | Passed | 9.99 s |
| test_oos_real_vacuum_latch_timeout | Passed | 24.45 s |
| test_oos_real_vacuum_latch_timeout_retry | Passed | 25.71 s |
| **test_oos_real_vacuum_latch_timeout_notify** (new) | Passed | 12.66 s |
| test_oos_real_vacuum_latch_timeout_shutdown | Passed | 3.81 s |
| test_oos_real_vacuum_reclaim_fault | Passed | 11.44 s |
| oos_cleanup_db | Passed | 1.01 s |

Per test: NotifyOlderThanBlockOldest… 2158 ms, NotificationOnlyBlock… 1335 ms, UpdateNotificationDeferred… 1645 ms, UpdateNotificationDeferralLeavesRest… 2844 ms, FailingHeapNotificationsCostOneLookupPerRun 4156 ms.

- `--repeat until-fail:5` on the two new entries: 5/5 runs each, 25/25 gtest OK, entry times 6.3–9.9 s and 8.7–12.6 s.
- `git diff --check`: clean. No C/C++ change, so code-style and `cubrid-static-check` do not apply.

## Coverage scan of other OOS executables

A scratch script compared every `TEST`/`TEST_F` with the `--gtest_filter` of each filtered ctest entry in `unit_tests/oos/CMakeLists.txt` and `unit_tests/oos/sql/CMakeLists.txt`. After this change:

- `test_oos_real_vacuum_server`: only the 3 `OosRealVacuumUpdateNotify.*` tests (owned by #8493) remain unregistered.
- `test_oos_workspace`: `OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord` is unregistered. Out of scope for CBRD-28522 (not run or analyzed); a candidate follow-up.

## OOS spec note (OOS-CONTEXT.md, sha256 78b064ff…, last updated 2026-11-30)

The two `OosRealVacuum` tests check §3/§4 (notification under the UPDATE's MVCCID, consumed by vacuum). The three `HeaderHeld` tests check the CBRD-27933/27953 deferral when the heap header lookup fails. §4 states the fail-stop rule for reclaim failures and the `ER_INTERRUPTED` exception, but does not describe this header-lookup deferral. This is a spec-coverage gap, not a conflict with the tests; recorded for the spec owner and not changed here.

## Publication results (2026-12-04)

- Body fingerprint for this attempt: sha256 `bbb44436e6d8ea90a4d9fe9dde4ab85580fb9890a9ae8f0dfa01e171c8239a1a`; material checker passed before the write.
- `git push vk CBRD-28522`: new branch, remote head `529115135b1a1011a0defc179fe66522a72a1b56` verified.
- Draft PR created: [CUBRID/cubrid#8952](https://github.com/CUBRID/cubrid/pull/8952), base `develop`, assignee `vimkim`, title as proposed. The uploaded body equals `pr-body.md` (same sha256).
- `cubrid-pr-flow start --pr 8952 --ticket CBRD-28522 --parallel-ci --json`: `status=started`; self-review attempt 1 in Herdr sub-tab `w2YF:t2` (verdict file `pr-8952-529115135b-verdict.json`); Greptile requested; CI `skipped_unit_tests` (the PR changes only `unit_tests/`, so no `/run` was posted).
- Static checks at creation: license, pr-style, code-style passed; cppcheck and TC Branch Sync in progress. No TC changes are needed, so `tc/pr-8952` PRs stay open untouched until the final merge handoff, and no reviewer is requested on them.

## Revision 2 (2026-12-04): stale workspace loader filter

Authorization: the user replied in Herdr Tab 1 (2026-12-04) "workspace 도 여기서 처리하고 진행하는건 어때", asking to handle the `test_oos_workspace` gap in this PR and continue.

- SOURCE_COMMIT: `6a8c149524cbd2e34d9ff8d65c88cef7536612ef` (adds `[CBRD-28522] Run the renamed OOS loader BIGONE test in ctest` on top of `529115135b`). Remote head before the push was `529115135b`; push verified `6a8c149524`.
- Cause: `test_oos_workspace_loader` filtered on `OosWorkspaceTest.LoaderRejectsOosBigoneButKeepsOrdinaryBigone`, which no test has. The test is now `OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord`. Both names first appear in the squashed `68a9c7766f` (#7990), so the rename itself is not in history. The fix replaces the stale name in the filter.
- Scanner extended to report stale filter names. After revision 2, over `unit_tests/oos` and `unit_tests/oos/sql`: unregistered = only the 3 `OosRealVacuumUpdateNotify.*` (#8493); stale = 0.
- Verification (debug_gcc, `UNIT_TEST_OOS=ON`, #8895 applied temporarily and reverted before commit): `ctest -R test_oos_workspace` 6/6 passed (loader 21.78 s, insert 13.06 s, storage_policy 19.71 s, update 21.04 s, load_failure 15.15 s, lob 23.52 s). `LoaderRejectsEveryBigoneUserRecord` 8951 ms. `--repeat until-fail:3` on `test_oos_workspace_loader`: 21.61, 21.45, 21.24 s, all passed.
- Title kept: `[CBRD-28522] Register the OOS vacuum notification tests in ctest` (no title change proposed; the body covers the loader fix).
- PR state at the push: Ready (pr-flow attempt 1 on `529115135b` gave `no-confirmed-findings` and opened it). pr-flow is restarted for the new head.
