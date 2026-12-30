# CBRD-29494 PR Draft Context

- Ticket: `CBRD-29494` (`https://jira.cubrid.org/browse/CBRD-29494`, relates `CBRD-28582`)
- Operation: `create` (Draft PR)
- Target repository: `CUBRID/cubrid`
- Base branch: `develop`
- Source repository / branch: `vk` (`vimkim/cubrid`) / `CBRD-29494`
- Observed remote head: branch does not yet exist on `vk`
- `SOURCE_COMMIT`: `3629f7fbab10b76d1564a5fe02c3d82b7137cc21`
- Proposed title: `[CBRD-29494] Preserve caller thread state when external task runs inline`
- Docs branch / integration branch: `docs/cbrd-29494` -> `main`
- Repo-relative doc paths:
  - `cbrd-29494/pr-body.md`
  - `cbrd-29494/pr-context.md`
  - `cbrd-29494/README.md`
- Static check (`cubrid-static-check origin/develop HEAD` on `3629f7fbab`):
  - `cppcheck`: 0 new
  - `clang-tidy`: 0 new
  - `PMD CPD`: 0 new
  - `lizard`: 0 flagged (`css_execute_external_task_inline` CCN 5 / length 28; `css_push_external_task` CCN 1 -> 2, length 4 -> 12)
- Proposed operations (standing autonomous authorization via `cubrid-vimkim.md`):
  1. Validate `cbrd-29494/pr-body.md` and land `cbrd-29494/` to `my-cubrid-docs` `main` via `git-tier1-land`.
  2. Push `CBRD-29494` (`3629f7fbab10b76d1564a5fe02c3d82b7137cc21`) to `vk`.
  3. Create Draft PR on `CUBRID/cubrid` (`--draft --base develop --head vimkim:CBRD-29494 --assignee vimkim`).
  4. Transition `cubrid-wf` (`DRAFT_PR`) and JIRA (`Confirmed` -> `Analysis` via `Start Analysis` if offered).
  5. Start `cubrid-pr-flow start --pr <N> --ticket CBRD-29494 --json` (no TC PR changes).
