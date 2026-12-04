# CBRD-28273 PR draft context

Resume metadata for `pr-body.md`. Not uploaded.

- Ticket: CBRD-28273 (Sub-task of CBRD-26978; follow-up of CBRD-28073 / PR #8514)
- Source repository/branch: `vimkim/cubrid` `CBRD-28273`
- SOURCE_COMMIT: `a2bdd0e3c7faf948620d00515f30fc9f44660ce9`
- Base: `CUBRID/cubrid` `develop` at `64f49d2054`
- Observed remote head before publication: branch `CBRD-28273` absent on `vk`
- Target repository: `CUBRID/cubrid`; operation: `create` (no existing PR for the branch)
- Proposed title: `[CBRD-28273] Add tests for OOS stub reuse and DDL merge in serial writes`
- Docs: task branch `cbrd-28273-pr`, integration branch `main`; body `cbrd-28273/pr-body.md`, context `cbrd-28273/pr-context.md`; no separate explanation

## Proposed operations

1. Push `CBRD-28273` to `vk` (`github.com/vimkim/cubrid`).
2. Create a Draft PR `vimkim:CBRD-28273` -> `CUBRID/cubrid:develop`, assignee `vimkim`, body from `pr-body.md`.
3. Hand off to `cubrid-pr-flow start --pr <N> --ticket CBRD-28273 --json`.
4. No TC change: the auto-created `tc/pr-<N>` PRs stay unchanged and open; no `hornetmj` request.

Docs integration runs under the Tier 1 workflow for `my-cubrid-docs`.

## Authorization

Standing instruction in the Herdr Commander kickoff (2026-12-04): "User authorized (2026-12-04): implement,
verify locally, push branch to vk, open Draft PR to CUBRID/cubrid:develop, and run cubrid-pr-flow start --pr <N>
--ticket <TICKET> --json (parallel /run all + self-review + Greptile, auto Ready on pass). Assign hornetmj on
changed tc/pr-<N> PRs only if not already requested/approved; never re-request APPROVED reviewers. Never merge
PRs, never mutate JIRA, never resolve review threads."

## Local verification (2026-12-04, debug_gcc, UNIT_TEST_OOS=ON)

- `ctest -R test_oos_sql_serial`: `test_oos_sql_serial`, `test_oos_sql_serial_rollback`, `test_oos_sql_serial_keep_form` passed.
- Full ctest: 76 of 82 passed; the 6 not run belong to `test_oos_real_vacuum_server`, which does not compile on
  `develop` `64f49d2054` (`heap_alloc_new_pages ()` gained a `bestspace` argument in #8251; fix in open PR #8895).
  `test_oos_vacuum_server` has the same compile error and was excluded.
- Mutations, each built and installed, then reverted:
  - M1 `heap_attrinfo_keep_column_form ()` leaves `reused_stub` unfilled: both stub tests fail (stub changed, stub names no chain, comment unreadable, NEXT VALUE error -1396).
  - M2 `serial_row_write_keep_value ()` returns before the merge: both DDL tests fail (`current_val` 1, next value 11).
  - M3 the merge uses `heap_attrinfo_transform_to_disk ()`: both DDL tests fail (HAS_OOS, comment IS_OOS, OOS records +1).
- Pitfall: the test binary loads `libcubridsa` from `LD_LIBRARY_PATH` (the installed library), not its build RUNPATH,
  so a mutation must be installed before the test sees it.
- CI limit: `gha-ci` runs no ctest, so the test does not run in PR CI (open point from the CBRD-28273 JIRA comment).

## Execution record

- 2026-12-04: docs draft landed on `my-cubrid-docs` main (`09e4a07df23c`).
- Pushed `CBRD-28273` to `vk`; remote head verified `a2bdd0e3c7faf948620d00515f30fc9f44660ce9`.
- Created Draft PR https://github.com/CUBRID/cubrid/pull/8953 (assignee `vimkim`, base `develop`); uploaded body sha256 matches `pr-body.md`
  (decoded body `08d264f4...ef31f`, file `d12c795c...6758`).
- `cubrid-pr-flow start --pr 8953 --ticket CBRD-28273 --json`: status `started`, review sub-tab `w2YG:t2` (attempt 1),
  Greptile requested, CI `skipped_unit_tests` (the PR changes only `unit_tests/`).
- TC: `CUBRID/cubrid-testcases#4731` (`tc/pr-8953`) auto-created, empty Draft; private-ex TC PR still being created at
  the time of record. No TC change, so no `hornetmj` request; keep both open until `/cubrid-pr-merge`.
- Static checks at record time: code-style, license, pr-style, memory-monitor-check pass; cppcheck and Check TC PRs pending.
