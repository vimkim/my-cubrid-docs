# PR Creation Context: CBRD-27791

- Updated: 2026-12-01 (Asia/Seoul)
- Operation: `create` (Draft PR)
- Status: Draft PR `#8848` rebased onto `origin/develop` (`a28b0c55f3`), TC branches synced, and `/run all` triggered (`46506186435#1`, `cubrid-ci-watch` `#169`)

## Target & Branch Metadata

- JIRA Issue: `CBRD-27791` (`Open`, `Minor`, Sub-task under `CBRD-28508`)
- PR Number / URL: `#8848` (`https://github.com/CUBRID/cubrid/pull/8848`, `isDraft: true`, `mergeable: MERGEABLE`)
- Proposed PR Title: `[CBRD-27791] Add zero-copy OOS read-ahead for serial heap scans`
- Target Repository: `CUBRID/cubrid` (`origin`)
- Base Branch: `develop` (`a28b0c55f3`)
- Source Fork / Branch: `vimkim:CBRD-27791` (force-with-lease pushed to `vk/CBRD-27791`)
- Source Commit (`SOURCE_COMMIT`): `372a66a9785cb09cc9432b7fa0300926f670f37f` (prior `2f355d66ec6a00f7b84163051b5c53d4b815b4b1`)
- Default Assignee: `vimkim`
- PR Body Artifact (repo-relative): `CBRD-27791/pr-body.md`
- Supporting Eval Report: `CBRD-27791/CBRD-27791-oos-read-ahead-eval_3d9a7b4.md`
- Latest CI Report: `CBRD-27791/ci-analysis.md` (run `46430814766#1` on prior head `2f355d66ec`)

## Pre-PR Verification Summary (`a28b0c55f3..372a66a978`)

| Check | Outcome | Notes |
| --- | --- | --- |
| Rebase conflict resolution (`system_parameter.{h,c}`) | Pass | Placed `PRM_ID_OOS_READ_AHEAD_PAGES` after `PRM_ID_OOS_TRIGGER_THRESHOLD` (`CBRD-28062`) and updated `PRM_LAST_ID` |
| `release_gcc` (`RelWithDebInfo`, `-Werror`) build & install | Pass | Clean compile and install on `372a66a978` |
| `cubrid-static-check` (`origin/develop..372a66a978`) | Pass (`0/0/0/0`) | `cppcheck`: 0, `clang-tidy`: 0, `PMD CPD`: 0, `lizard` complexity flags: 0 (20 changed functions checked, max new CCN `14`, compile DB: `debug_gcc`) |
| `debug_gcc` build & `test_oos_sql_read_ahead` | Pass (`6/6`, 2.655s) | Ran `OosSqlReadAhead.*` after `372a66a978` (CTest step `2.68s`) |
| `cub-workenv doctor` | Pass (`State: ready`) | Restored preset to `release_gcc` after CTest verification |
| NVMe controlled benchmark (`508945b2a0`) | Recorded prior to helper extraction & rebase | `overflow Q4` `file-evict`: `7.220s -> 2.497s`, matrix `7.009s -> 3.450s`, `oos time 7,621ms -> 1,069ms` |

## Synced TC Branches & Active CI Run (`46506186435#1`)

- `cubrid-pr-tc-base-check --pr 8848`: `PASS` (`Public: PASS, Private: PASS`, both `changedFiles: 0`)
  - `CUBRID/cubrid-testcases#4587` (`tc/pr-8848`): `3a3bf16f6aafe6308a891a59d494965eb51a2b23` (merged `origin/develop` `96fe5e0d287b`)
  - `CUBRID/cubrid-testcases-private-ex#5287` (`tc/pr-8848`): `7881e179204af508b71d175028e3d77a342d328a` (merged `origin/develop` `5291f410ad31`)
- Active `/run all` Trigger:
  - Receipt: `https://github.com/CUBRID/cubrid/pull/8848#issuecomment-7290926006` (`2026-11-30T20:26:41Z`)
  - Actions Run: `https://github.com/CUBRID/cubrid/actions/runs/46506186435` (`run_id: 46506186435`, `attempt: 1`, `PENDING`)
  - `cubrid-ci-watch`: Request `#169` (`last_event_id: 28631`, suites: `medium, shell, sql, sql_by_cci`)
  - `work-tracker`: `#1145` (`waiting`)

## Caveats & Scope Boundaries

- Serial sector-order `S_HEAP_SCAN` (`hsidp->sector_order == true`) only; `S_PARALLEL_HEAP_SCAN` and `S_INDX_SCAN` are deferred to follow-up work.
- Full 75-test `debug_gcc` `ctest` was run on the earlier lineage (`a18e07b994`, 74/75 passed + `#43` passed `3/3` on individual rerun under high host load `~79.65`); post-refactor verification on `2f355d66ec` covers `RelWithDebInfo` `-Werror` build, static checks, and `test_oos_sql_read_ahead`.
- JIRA `CBRD-27791` currently exposes only `To Triage -> Open` and `Bug Invalid -> Resolved`; status cannot move to `In Progress` via JIRA workflow yet.

## Published Commands Record

```bash
git push -u vk CBRD-27791
gh pr create --repo CUBRID/cubrid --base develop --head vimkim:CBRD-27791 --draft \
  --title "[CBRD-27791] Add zero-copy OOS read-ahead for serial heap scans" \
  --assignee vimkim \
  --body-file CBRD-27791/pr-body.md
# -> https://github.com/CUBRID/cubrid/pull/8848
```
