# CBRD-29094 PR draft context

- Ticket: CBRD-29094 (Sub-task of CBRD-29093)
- Source: CUBRID/cubrid worktree branch `CBRD-29094`, commit `314b906265e876fc70bbb57760ff388154f8a08f` (one commit on base `b5d51de261`)
- Base drift at preparation (2026-12-17): `origin/develop` = `dfbfd1262f`, 6 commits ahead of the base. `a213e78c12` adds FI codes 600005/600006 in the same files; no code collision, `git merge-tree` is clean.
- Source push routing: `vk` (github.com/vimkim/cubrid), branch `CBRD-29094`. Remote branch does not exist yet.
- Target: `CUBRID/cubrid`, base `develop`. Operation: create. No existing PR for head `CBRD-29094`.
- Proposed title: `[CBRD-29094] Catch allocation failures in file tracker and backup paths`
- Body: `cbrd-29094/pr-body.md` (no separate explanation document)

## Proposed publication operations

1. `git push vk CBRD-29094` from the source worktree.
2. Create a draft PR in `CUBRID/cubrid` (`vimkim:CBRD-29094` -> `develop`) with the title above and `pr-body.md` as the body; assign `vimkim`.
3. JIRA CBRD-29094 is `Open`: the forward-only transition `Confirmed` -> `Analysis` is skipped.
4. Hand off to cubrid-pr-flow (no reviewers, stays Draft).

Docs integration: Tier 1, authorized; landed with git-tier1-land.

## Verification evidence (local)

- debug_gcc build and install passed; release-flag `-fsyntax-only -Werror` for file_manager.c and file_io_backup.c in SERVER and SA mode passed.
- `ctest` test_alloc_error: 12 cases, 41 assertions passed.
- Runtime fault injection on a scratch DB (FI set with `set system parameters`): 200005 + `cleanfiledb -C -c` -> OOM error, server up, DDL right after succeeds; 100103 + `backupdb -C -t 3` -> OOM error, server up; FI off backup/restore OK; no core.

## Static check (cubrid-static-check b5d51de261..314b906265)

| Check | New |
| --- | --- |
| cppcheck | 0 |
| clang-tidy bugprone | 0 |
| duplicated code | 0 |
| complexity flags | 1 |

Disposition: `fileio_start_backup_thread` CCN 4 -> 12, length 37 -> 85. The growth is the up-front allocation loop and its cleanup and fault-injection branches. Accepted; not a defect.
