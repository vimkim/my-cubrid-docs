# CBRD-29494 PR Draft Context

- Ticket: `CBRD-29494` (`https://jira.cubrid.org/browse/CBRD-29494`, relates `CBRD-28582`)
- Operation: `update` (Draft PR `#9651` body refresh after rebase onto `origin/develop`)
- PR URL: `https://github.com/CUBRID/cubrid/pull/9651` (`isDraft: true`)
- Target repository: `CUBRID/cubrid`
- Base branch: `develop`
- Source repository / branch: `vk` (`vimkim/cubrid`) / `CBRD-29494`
- `SOURCE_COMMIT`: `1da5ff608feaa9f8e6bde6f51c70e9de2311df16` (rebased from `3629f7fbab10b76d1564a5fe02c3d82b7137cc21` onto `a352115ccd`)
- Title: `[CBRD-29494] Preserve caller thread state when external task runs inline`
- Docs branch / integration branch: `docs/cbrd-29494-rebase` -> `main`
- Repo-relative doc paths:
  - `cbrd-29494/pr-body.md`
  - `cbrd-29494/pr-context.md`
  - `cbrd-29494/README.md`
- Static check (`cubrid-static-check origin/develop HEAD` on `1da5ff608f`):
  - `cppcheck`: 0 new
  - `clang-tidy`: 0 new
  - `PMD CPD`: 0 new
  - `lizard`: 0 flagged (`css_execute_external_task_inline` CCN 5 / length 28; `css_push_external_task` CCN 1 -> 2, length 4 -> 12)
- Completed operations:
  1. Rebased `CBRD-29494` onto `origin/develop` (`a352115ccd`), re-verified `just build-and-install`, `just ctest`, `cubrid-static-check`, and `debug -DUNIT_TEST_THREAD=ON` `ctest` (4/4 pass).
  2. Force-with-lease pushed `1da5ff608feaa9f8e6bde6f51c70e9de2311df16` to `vk`.
  3. Validated `cbrd-29494/pr-body.md` via `check-pr-material.sh --existing-body` and landed to `my-cubrid-docs` `main`.
  4. Updated PR `#9651` body via `gh pr edit 9651` and verified `cubrid-pr-tc-base-check --pr 9651` + `cubrid-pr-flow start --pr 9651 --ticket CBRD-29494`.
