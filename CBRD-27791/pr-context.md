# PR Creation Context: CBRD-27791

- Updated: 2026-11-30 (Asia/Seoul)
- Operation: `create` (Draft PR)
- Status: Draft prepared locally; awaiting explicit human confirmation before source push and `gh pr create`

## Target & Branch Metadata

- JIRA Issue: `CBRD-27791` (`Open`, `Minor`, Sub-task under `CBRD-28508`)
- Proposed PR Title: `[CBRD-27791] Add zero-copy OOS read-ahead for serial heap scans`
- Target Repository: `CUBRID/cubrid` (`origin`)
- Base Branch: `develop` (`3d9a7b4ea8`)
- Source Fork / Branch: `vimkim:CBRD-27791` (local only; not pushed)
- Source Commit (`SOURCE_COMMIT`): `2f355d66ec6a00f7b84163051b5c53d4b815b4b1`
- Default Assignee: `vimkim`
- PR Body Artifact (repo-relative): `CBRD-27791/pr-body.md`
- Supporting Eval Report: `CBRD-27791/CBRD-27791-oos-read-ahead-eval_3d9a7b4.md`

## Pre-PR Verification Summary (`3d9a7b4ea8..2f355d66ec`)

| Check | Outcome | Notes |
| --- | --- | --- |
| License / `codestyle` (`lefthook`) | Pass | Checked on commit `2f355d66ec`; prior Apache 2.0 header check passed across all changed files |
| `release_gcc` (`RelWithDebInfo`, `-Werror`) build & install | Pass | Clean compile and install on `2f355d66ec` |
| `cubrid-static-check` (`3d9a7b4ea8..2f355d66ec`) | Pass (`0/0/0/0`) | `cppcheck`: 0, `clang-tidy`: 0, `PMD CPD`: 0, `lizard` complexity flags: 0 (20 changed functions checked, max new CCN `14`) |
| `debug_gcc` build & `test_oos_sql_read_ahead` | Pass (`6/6`, 2.791s) | Ran `OosSqlReadAhead.*` after `2f355d66ec`; real test time `13.25s` including `oos_setup_db` / `oos_cleanup_db` |
| NVMe controlled benchmark (`508945b2a0`) | Recorded prior to helper extraction | `overflow Q4` `file-evict`: `7.220s -> 2.497s`, matrix `7.009s -> 3.450s`, `oos time 7,621ms -> 1,069ms` |

## Caveats & Scope Boundaries

- Serial sector-order `S_HEAP_SCAN` (`hsidp->sector_order == true`) only; `S_PARALLEL_HEAP_SCAN` and `S_INDX_SCAN` are deferred to follow-up work.
- Full 75-test `debug_gcc` `ctest` was run on the earlier lineage (`a18e07b994`, 74/75 passed + `#43` passed `3/3` on individual rerun under high host load `~79.65`); post-refactor verification on `2f355d66ec` covers `RelWithDebInfo` `-Werror` build, static checks, and `test_oos_sql_read_ahead`.
- JIRA `CBRD-27791` currently exposes only `To Triage -> Open` and `Bug Invalid -> Resolved`; status cannot move to `In Progress` via JIRA workflow yet.

## Pending Remote Commands (Do NOT run without explicit user confirmation)

```bash
git push -u vk CBRD-27791
gh pr create --repo CUBRID/cubrid --base develop --head vimkim:CBRD-27791 --draft \
  --title "[CBRD-27791] Add zero-copy OOS read-ahead for serial heap scans" \
  --assignee vimkim \
  --body-file CBRD-27791/pr-body.md  # run from my-cubrid-docs root
```
