# PR Draft Context: CBRD-27267

- **Date (Asia/Seoul)**: 2026-12-30
- **Ticket**: `CBRD-27267` (https://jira.cubrid.org/browse/CBRD-27267)
- **Operation**: `create` (`--draft --assignee vimkim`, keep in Draft, do not merge)
- **PR URL**: https://github.com/CUBRID/cubrid/pull/9657 (`#9657`)
- **Initial SOURCE_COMMIT (NVMe A/B & initial Draft PR creation)**: `3b87916a68040fb9fe6cdc06f461c962753b463b` (based on `origin/develop` `6689974ea1431332cacbcdb3e98fe8870bed9f0f`)
- **Rebased SOURCE_COMMIT (active PR head)**: `9e3241483f3750c6d4476e16ced6c95e71e7aaa6` (rebased cleanly onto `origin/develop` `a97aa4000413b996eb94d2fa67ab6ee54ec2c8fc`; zero file overlap with those 8 `develop` commits; `release_gcc` `just build` + `debug_gcc_unit` `build-and-install` + `ctest` 7/7 re-verified)
- **Source repository / branch**: `vimkim/cubrid` (`vk`), branch `CBRD-27267`
- **Target repository / base**: `CUBRID/cubrid`, base `develop`
- **Proposed & published title**: `[CBRD-27267] Route and promote big private victim LRU lists`
- **Docs task branch**: `docs/cbrd-27267`
- **Docs integration branch**: `main`
- **Docs repo-relative paths**:
  - `cbrd-27267/pr-body.md`
  - `cbrd-27267/pr-context.md`
  - `cbrd-27267/README.md`
- **PR body SHA-256 (`pr-body.md`, local & GitHub decoded body match)**: `f293bfaccb59f0e7c350e2679069a364ddd50fdf7114e72b87b0a882d49d7365`

## Static Check Summary (`6689974ea1` -> `3b87916a68`)

| Check | Result | Dispositions |
| --- | --- | --- |
| `cppcheck` | 0 findings | Clean |
| `clang-tidy` | 0 findings | Clean |
| PMD CPD clones | 0 clones | Clean |
| Lizard complexity | 0 flagged functions | Clean |
| `codestyle.sh` / license / `git diff --check` | Pass | Preserved across conflict-free rebase to `9e3241483f` |

## Execution Record

1. `check-pr-material.sh` and `check-shared-links.py` passed on `cbrd-27267/pr-body.md`; landed initial docs commit `b45a481a` to `main` via `git-tier1-land`.
2. Pushed `3b87916a68040fb9fe6cdc06f461c962753b463b` to `vk/CBRD-27267` and created Draft PR `#9657` (`--draft --assignee vimkim`, exact `pr-body.md` SHA-256 verified).
3. Transitioned JIRA `CBRD-27267` from `Confirmed` -> `Analysis` (`Start Analysis`, transition id `21`).
4. Initial `cubrid-pr-flow start` reported `tc_base_mismatch` (`tc/pr-9657` ahead of `6689974ea1` base by 8 `develop` commits), so `CBRD-27267` was rebased onto `origin/develop` (`a97aa40004`), re-verified (`release_gcc` build + `debug_gcc_unit` ctest `7/7`), and pushed with `git push --force-with-lease vk CBRD-27267` (`9e3241483f3750c6d4476e16ced6c95e71e7aaa6`).
5. Re-ran `cubrid-pr-flow start --pr 9657 --ticket CBRD-27267 --json`: `"ok": true, "status": "started"`, self-review `attempt: 2` (`mode: hcc`, `workspace: t132`), Greptile requested, CI `/run all` started (`https://github.com/CUBRID/cubrid/pull/9657#issuecomment-8218786795`), `cubrid-ci-watch` request `414`, `cubrid-wf` state `PR_GATE`. PR `#9657` remains Draft (`isDraft: true`, `state: OPEN`).
