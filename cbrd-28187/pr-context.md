# PR Draft Context: CBRD-28187

- Ticket: `CBRD-28187`
- Operation: `create`
- Target repository: `CUBRID/cubrid`
- Base branch: `develop` (merge base `e228a2a9d0`)
- Source repository / branch: `vimkim/cubrid` / `CBRD-28187`
- `SOURCE_COMMIT`: `e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1`
- Observed remote head before push: branch `CBRD-28187` absent on `vk` (`github.com/vimkim/cubrid`)
- Proposed title: `[CBRD-28187] Cache permanent-volume sector bitmaps for OOS reads`
- Proposed draft state: `draft`
- Proposed assignee: `vimkim`
- Docs task branch: `cbrd-28187`
- Docs integration branch: `main`
- Repo-relative docs paths:
  - `cbrd-28187/pr-body.md`
  - `cbrd-28187/pr-context.md`
  - `cbrd-28187/report.md`
  - `cbrd-28187/README.md`
- Public explanation URL: `https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28187/report.md`

## Authorization

Standing authorization in kickoff prompt (2026-12-08):
- Investigate/profile, implement, verify correctness and before/after performance locally, push branch to `vk`, open Draft PR to `CUBRID/cubrid:develop`, and run `cubrid-pr-flow start --pr <N> --ticket CBRD-28187 --json`.
- Guardrails: never merge PRs, never mutate JIRA, never resolve review threads.

## Static Analysis (`cubrid-static-check` `e228a2a9d0`..`e4c3c1ccb7`)

- Compile DB: `build_preset_debug_gcc/compile_commands.json`

| Check | New | Disposition |
| --- | --- | --- |
| `cppcheck` (high-signal rules) | 0 | Clean |
| `clang-tidy` (`bugprone-*`) | 1 | `src/storage/disk_manager.c:3085` (`VOLID` loop counter `< disk_Cache->nvols_perm`, `nvols_perm <= LOG_MAX_DBVOLID = 32767 < SHRT_MAX`); benign, non-blocking |
| Duplicated code (PMD CPD) | 0 | Clean |
| Function complexity (lizard) | 2 | `disk_check_volume` (`CCN 19 -> 37`, `+90` lines) and `disk_cache_final` (`CCN 2 -> 7`, `+29` lines) inline snapshot check/teardown; non-blocking |

## Publication Log

- Docs checks & initial landing (`main`): `c7bbbbfe` (passed `check-pr-material.sh`)
- Source push to `vk`: `e4c3c1ccb708ed7684ab0ef68b93d5116a1155a1` (`vk/CBRD-28187`)
- Draft PR create: [CUBRID/cubrid#9030](https://github.com/CUBRID/cubrid/pull/9030) (`isDraft: true`, body matches `cbrd-28187/pr-body.md`)
- `cubrid-pr-flow start --pr 9030 --ticket CBRD-28187 --json`: started (`review.tab_id: w2YX:t2`, `greptile_state: requested`, `ci.request_id: 212`, receipt `https://github.com/CUBRID/cubrid/pull/9030#issuecomment-7507644098`)
