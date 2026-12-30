# CBRD-29495 TC-only PR Context

- Ticket: https://jira.cubrid.org/browse/CBRD-29495
- Operation: `create` (standalone non-`tc/pr-*` TC-only PR)
- Target repository: `CUBRID/cubrid-testcases-private-ex`
- Base branch: `develop`
- Source repository / branch: `vimkim/cubrid-testcases-private-ex` / `CBRD-29495`
- Source commit (`SOURCE_COMMIT`): `39616049ae6f3bc6fe9dfccdbbe29441921881f4`
- Proposed title: `[CBRD-29495] Stabilize cbrd_24409: mask positive _db_partition heap page count`
- Assignee: `vimkim`
- Default reviewer (after `merge-guard` = `OK to merge.` and `gh pr ready`): `hornetmj`
- Docs task branch / integration branch: `cbrd-29495-tc-pr` -> `main`
- Repo-relative docs paths:
  - `cbrd-29495/pr-body.md`
  - `cbrd-29495/pr-context.md`
  - `cbrd-29495/README.md`
- Planned operations:
  1. Push `CBRD-29495` to `vk` (`vimkim/cubrid-testcases-private-ex`).
  2. Open `--draft --base develop --head vimkim:CBRD-29495 --assignee vimkim` PR in `CUBRID/cubrid-testcases-private-ex`.
  3. Wait for `tc-sync-bot: merge-guard` = `OK to merge.`, run `gh pr ready`, and request `hornetmj` (checking live `reviews`/`reviewRequests` first).
  4. Forward-only JIRA transition `Confirmed` -> `Analysis` (`Start Analysis`) if offered.

## Execution Results

- PR URL: https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6393
- PR State: Open (`isDraft: false`)
- Head SHA: `39616049ae6f3bc6fe9dfccdbbe29441921881f4` (`vimkim:CBRD-29495` -> `develop`)
- `tc-sync-bot: merge-guard`: `SUCCESS` (`OK to merge.`)
- Reviewer requested: `hornetmj` (`reviews: []`)
- JIRA transition: `Confirmed` -> `Analysis` (`Start Analysis`)
- Local verification (`6d1faa4905`):
  - `debug_gcc`: `OK 5/5` (`cbrd_24409-1` .. `cbrd_24409-5`)
  - `release_gcc`: `OK 5/5` (`cbrd_24409-1` .. `cbrd_24409-5`)
- PR Merged: `2026-12-30T17:23:29Z`, merge commit `20b1574fed193c1c1b39a5b0ab7d401800936bb4` (`hornetmj` `APPROVED`, `tc-sync-bot: merge-guard` `SUCCESS`)
- JIRA final state: `Resolved` (`Fixed`, `Fix Version/s: guava`)
- Workflow state: `cubrid-wf` `DONE`
