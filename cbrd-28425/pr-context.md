# PR Draft Context: CBRD-28425

- **Ticket**: [CBRD-28425](https://jira.cubrid.org/browse/CBRD-28425)
- **Operation**: `create`
- **Target repository**: `CUBRID/cubrid`
- **Base branch**: `develop`
- **Source repository / branch**: `vimkim/cubrid` (`CBRD-28425`)
- **SOURCE_COMMIT**: `33bd87bace54230f40458a06023f4d6a6715674b`
- **Observed remote head commit**: `33bd87bace54230f40458a06023f4d6a6715674b` (`vk/CBRD-28425`)
- **Created PR**: [#9648](https://github.com/CUBRID/cubrid/pull/9648) (Draft, `isDraft: true`)
- **Published body SHA-256**: `e828e2c9f65c14b76f537acccbc0f14235f0b2eba717f10d865ee60cdc8fd04b`
- **Proposed title**: `[CBRD-28425] Remove dead wait_for_graph code and catalog_destroy`
- **Docs task branch / integration branch**: `docs/cbrd-28425` -> `main`
- **Repo-relative doc paths**:
  - `cbrd-28425/pr-body.md`
  - `cbrd-28425/pr-context.md`
  - `cbrd-28425/README.md`

## Proposed Operations (Standing Autonomous Authorization)

1. Validate `cbrd-28425/pr-body.md` with `check-pr-material.sh` and land docs commit onto `main` via `git-tier1-land`.
2. Push `CBRD-28425` (`33bd87bace54230f40458a06023f4d6a6715674b`) to `vk`.
3. Create Draft PR on `CUBRID/cubrid` (`--draft --base develop --head vimkim:CBRD-28425 --assignee vimkim`).
4. Transition `CBRD-28425` in JIRA (`Confirmed` -> `Analysis` via `Start Analysis`, forward-only, `Planned Version(s)` untouched) and record `DRAFT_PR` in `cubrid-wf`.
5. Hand off to `cubrid-pr-flow start --pr <N> --ticket CBRD-28425 --json`.

## `cubrid-static-check` Summary (`7f1767eed2`..`33bd87bace`)

- 5 changed C/C++ files under `src/` (3 `.c`/`.cpp`, 2 headers).

| Check | New | Time | Disposition |
| --- | --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 24 s | Pass (0 findings) |
| clang-tidy (bugprone-*) | 0 | 6 s | Pass (0 findings) |
| Duplicated code (PMD CPD, 100+ tokens) | 0 | 9 s | Pass (0 findings) |
| Function complexity (lizard) | 0 | 1 s | Pass (`logtb_expand_trantable` CCN 28->26, `logtb_undefine_trantable` CCN 11->10) |
