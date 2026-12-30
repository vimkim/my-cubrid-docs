# CBRD-29468 PR Draft Context

- Ticket: `CBRD-29468` (`https://jira.cubrid.org/browse/CBRD-29468`, relates `CBRD-27350`, `CBRD-29469`)
- Operation: `create`
- Target repository: `CUBRID/cubrid`
- Base branch: `develop`
- Source repository / branch: `vk` (`vimkim/cubrid`) / `CBRD-29468`
- Remote head before push: absent (branch not yet pushed to `vk`)
- `SOURCE_COMMIT`: `bc2643d4d9ca7fa937f87aacac5f858cc8863dee`
- Proposed title: `[CBRD-29468] Destroy auxiliary files on heap creation rollback`
- Assignee: `vimkim`
- Docs branch / integration branch: `docs/cbrd-29468` -> `main`
- Repo-relative doc paths:
  - `cbrd-29468/pr-body.md`
  - `cbrd-29468/pr-context.md`
  - `cbrd-29468/README.md`
- Proposed operations:
  1. Validate and land `cbrd-29468/` docs to `my-cubrid-docs` `main` via `git-tier1-land`.
  2. Push `CBRD-29468` (`bc2643d4d9ca7fa937f87aacac5f858cc8863dee`) to `vk`.
  3. Create Draft PR (`--draft --assignee vimkim`) targeting `CUBRID/cubrid` `develop`.
  4. Transition workflow (`cubrid-wf transition CBRD-29468 DRAFT_PR`) and JIRA (`Confirmed` -> `Analysis` via `Start Analysis`).
- Static check (`cubrid-static-check origin/develop HEAD` on `bc2643d4d9`):
  - `cppcheck`: 0 new
  - `clang-tidy`: 0 new
  - `PMD CPD`: 0 new
  - `lizard`: 0 flagged (`heap_create_internal` CCN 21 / 231 -> 237; `heap_rv_undo_create_aux_files` new CCN 10 / 86 lines; `oos_bestspace_drop_file` CCN 2 / 9 -> 10)
- Shell TC (`CUBRID/cubrid-testcases-private-ex` `shell/_06_issues/_26_2h/cbrd_29468`, commit `ec7c6369e`):
  - Pre-fix (`6d1faa4905`): NOK on bug verdicts (3, 5, 7, 9, 11, 13, 15, 16, 19); OK on baseline/controls (1, 2, 4, 6, 8, 10, 12, 14, 17, 18, 20)
  - Post-fix (`bc2643d4d9`): `debug_gcc_unit` 20/20 OK, `release_gcc` 20/20 OK
