# CBRD-28074 PR draft context

| Field | Value |
| --- | --- |
| Ticket | CBRD-28074 |
| SOURCE_COMMIT | `6fee3dfbf6` (full SHA below) |
| Source | `vimkim/cubrid` branch `CBRD-28074` (remote `vk`) |
| Remote head before publication | branch absent on `vk` (observed 2026-12-04) |
| Target | `CUBRID/cubrid`, base `develop` |
| Operation | create (Draft) |
| Proposed title | `[CBRD-28074] Keep parallel scan OOS time within scan time in SQL trace` |
| Docs task branch | `cbrd-28074-pr` -> `main` (Tier 1, landed with `git-tier1-land`) |
| Body / context / detail | `cbrd-28074/pr-body.md`, `cbrd-28074/pr-context.md`, `cbrd-28074/analysis.md` |
| Detail public URL | https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28074/analysis.md |

Full source commit: `6fee3dfbf6f5f1e11642e4d9309a34fbde35b765`

## Authorization

Standing instruction from the Herdr Commander kickoff pasted by the user (2026-12-04): "User authorized (2026-12-04): implement, verify locally, push branch to vk, open Draft PR to CUBRID/cubrid:develop, and run cubrid-pr-flow start --pr <N> --ticket <TICKET> --json (parallel /run all + self-review + Greptile, auto Ready on pass). ... Never merge PRs, never mutate JIRA, never resolve review threads."

## Operations

1. Push `CBRD-28074` to `vk` (`github.com/vimkim/cubrid`), no force.
2. `gh pr create --repo CUBRID/cubrid --draft --base develop --head vimkim:CBRD-28074 --assignee vimkim --title <proposed title> --body-file cbrd-28074/pr-body.md`.
3. `cubrid-pr-flow start --pr <N> --ticket CBRD-28074 --json`.

No reviewer request, no `gh pr ready`, no JIRA change.

## Results

(recorded after publication)
