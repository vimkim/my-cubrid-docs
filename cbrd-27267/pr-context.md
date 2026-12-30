# PR Draft Context: CBRD-27267

- **Date (Asia/Seoul)**: 2026-12-30
- **Ticket**: `CBRD-27267` (https://jira.cubrid.org/browse/CBRD-27267)
- **Operation**: `create` (`--draft --assignee vimkim`, keep in Draft, do not merge)
- **SOURCE_COMMIT**: `3b87916a68040fb9fe6cdc06f461c962753b463b`
- **Source repository / branch**: `vimkim/cubrid` (`vk`), branch `CBRD-27267`
- **Observed remote head before push**: absent (`vk` has no `refs/heads/CBRD-27267`)
- **Target repository / base**: `CUBRID/cubrid`, base `develop` (branch head at `6689974ea1` base of `3b87916a68`; current `origin/develop` `c84fe2923c` has no overlapping files)
- **Existing PR**: none
- **Proposed title**: `[CBRD-27267] Route and promote big private victim LRU lists`
- **Docs task branch**: `docs/cbrd-27267`
- **Docs integration branch**: `main`
- **Docs repo-relative paths**:
  - `cbrd-27267/pr-body.md`
  - `cbrd-27267/pr-context.md`
  - `cbrd-27267/README.md`
- **PR body SHA-256 (`pr-body.md`)**: `f293bfaccb59f0e7c350e2679069a364ddd50fdf7114e72b87b0a882d49d7365`

## Static Check Summary (`6689974ea1` -> `3b87916a68`)

| Check | Result | Dispositions |
| --- | --- | --- |
| `cppcheck` | 0 findings | Clean |
| `clang-tidy` | 0 findings | Clean |
| PMD CPD clones | 0 clones | Clean |
| Lizard complexity | 0 flagged functions | Clean |
| `codestyle.sh` / license / `git diff --check` | Pass | Verified on commit `3b87916a68` |

## Proposed Operations

1. Validate `cbrd-27267/pr-body.md` with `check-pr-material.sh` and `check-shared-links.py`, commit docs files, and land to `main` via `git-tier1-land`.
2. Push `CBRD-27267` (`3b87916a68040fb9fe6cdc06f461c962753b463b`) to `vk`.
3. Create Draft PR on `CUBRID/cubrid` targeting `develop` from `vimkim:CBRD-27267` with `--draft --assignee vimkim`.
4. Run forward-only JIRA transition `Confirmed` -> `Analysis` (`Start Analysis`) if offered.
5. Hand off to `cubrid-pr-flow start --pr <N> --ticket CBRD-27267 --json` while keeping the PR in Draft and never merging.

## Execution Record

- Pending execution.
