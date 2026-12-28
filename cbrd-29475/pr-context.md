# CBRD-29475 PR Draft Context

- Ticket: `CBRD-29475` (`https://jira.cubrid.org/browse/CBRD-29475`, parent `CBRD-28952`, relates `CBRD-29001`, `CBRD-29049`)
- Operation: `create` (Draft PR)
- Target repository: `CUBRID/cubrid`
- Base branch: `develop`
- Source repository / branch: `vk` (`vimkim/cubrid`) / `CBRD-29475`
- `SOURCE_COMMIT`: `bd89fa382d7a57f978173caaa35836d073f59c62`
- Observed remote head before push: none (new branch)
- Proposed title: `[CBRD-29475] Add no-build Clang and clang-tidy-diff CI check`
- Docs branch / integration branch: `cbrd-29475-pr` -> `main`
- Repo-relative doc paths:
  - `cbrd-29475/pr-body.md`
  - `cbrd-29475/pr-context.md`
  - `cbrd-29475/README.md`
- Proposed operations:
  1. Validate `cbrd-29475/pr-body.md` with `check-pr-material.sh` and land `cbrd-29475/` to `my-cubrid-docs` `main`.
  2. Push `CBRD-29475` (`bd89fa382d7a57f978173caaa35836d073f59c62`) to `vk`.
  3. Create Draft PR on `CUBRID/cubrid` (`--draft --base develop --head vimkim:CBRD-29475 --assignee vimkim`).
  4. Verify live Draft PR body and metadata (`CBRD-29475` JIRA status is `Open`, so no lifecycle transition).
