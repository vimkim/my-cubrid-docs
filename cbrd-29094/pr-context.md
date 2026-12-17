# CBRD-29094 PR draft context

- Ticket: CBRD-29094 (Sub-task of CBRD-29093)
- Source: CUBRID/cubrid worktree branch `CBRD-29094`, prepared at commit `314b906265e876fc70bbb57760ff388154f8a08f` on base `b5d51de261`; published head after rebase `bace2190b64c812226f913d4478b1c5ca166f646` (see Publication record)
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

## Publication record (2026-12-17)

Confirmation: the user's message of 2026-12-17 ("CBRD-29094 브랜치를 push하고(force가 필요하면 --force-with-lease), pr-body.md로 Draft PR을 만들어 주세요(cubrid-pr-flow 흐름) ... PR 병합은 하지 마세요").

- Body fingerprint at upload: sha256 `35a6ee690767e9ab787bd1f5e0173303766688bdcdb53c101e3b07a7939875fd` (unchanged since review); material check passed.
- Pushed `vk/CBRD-29094` = `314b906265` (new branch).
- Created draft PR https://github.com/CUBRID/cubrid/pull/9305 (`vimkim:CBRD-29094` -> `develop`, assignee vimkim). Live body equals `pr-body.md`.
- JIRA transition skipped: CBRD-29094 is `Open`.
- cubrid-pr-flow start held CI: the TC branches were ahead of the engine base (`b5d51de261`, 8 commits behind develop).
- Rebased onto `origin/develop` `dd8965df30`: new `SOURCE_COMMIT` `bace2190b64c812226f913d4478b1c5ca166f646`. `git range-diff` shows the patch unchanged (`=`), so the reviewed body still describes it.
- Rechecked on the rebased head: debug build and install passed, `test_alloc_error` passed, `fi-runtime-check.sh` gave the same results (B2 and C1 fail with the OOM error, the server stays up, no core).
- Force-pushed with lease (`--force-with-lease=CBRD-29094:314b906265`): `vk/CBRD-29094` = `bace2190b6`; PR head verified.
- cubrid-pr-flow restarted on `bace2190b6`: `/run all` posted (CI request 272, watch registered), Greptile re-review requested at 06:13:36Z. The stale self-review of `314b906265` (Herdr w349) was closed with `cubrid-pr-flow cleanup-review`, and the self-review was relaunched on the new head (Herdr w34A).
- Not done, per the user: no reviewers requested, PR stays Draft, no merge.

## Revision 2 (2026-12-17): review follow-up, awaiting confirmation

Source: local branch `CBRD-29094` = `dbb0e0042f` (one new commit on top of the published head `bace2190b6`; not pushed yet). Requested by the user: fix review items M2 (with the Greptile P2 thread) in this PR, correct M6, and show the revised body.

- `dbb0e0042f`: `sfile_tracker_dump_file_list` returns the list error to the client (file size 0, error code in the reply slot `file_dump_file_list` already reads); `cleanfiledb` default and `-l` print the error and exit with failure; comment in `fileio_start_backup_thread` narrowed (M4).
- Checks on `dbb0e0042f`: debug build and install passed; release-flag `-fsyntax-only -Werror` passed for network_interface_sr.cpp (SERVER), util_cs.c (SA, CS), file_io_backup.c and file_manager.c (SA, SERVER); `fi-runtime-check.sh`: B1 (default list mode with FI 200005) now fails with the OOM error (rc 1), B2 and C1 fail as before, all other steps pass, server stays up, no core.
- Body: `cbrd-29094/pr-body-r2.md` (sha256 `008a0867c262d62828b00f8e5a50daa764267f4fbec23a2713c9919fb981b451`), operation **update** of PR #9305, title unchanged. Live PR body fingerprint at preparation: `2f4d57762a236276fd6c91a0e7e2e33f6bc4d082c4313a1d2b14aef9777a7b3a` (equals r1 `pr-body.md`: yes).
- Other follow-ups done: M6 corrected in CBRD-29093, CBRD-29094 and the audit report (D-3); M3 added to CBRD-29116; M1 filed as CBRD-29131.

Proposed operations after confirmation:
1. `git push vk CBRD-29094` (fast-forward `bace2190b6` -> `dbb0e0042f`; no force).
2. `gh pr edit 9305 --repo CUBRID/cubrid --body-file cbrd-29094/pr-body-r2.md` (body only).
3. Reply in the Greptile thread on `file_manager.c` (dump-path error) that `dbb0e0042f` fixes it; do not resolve the thread.
4. `cubrid-pr-flow start --pr 9305 --ticket CBRD-29094` on the new head (self-review, Greptile, `/run all`).

### Revision 2 publication record (2026-12-17)

Confirmation: the user's message of 2026-12-17 ("1~4번 모두 권장안대로 진행해 주세요. push가 force push라면 --force-with-lease를 써 주세요. 리뷰어를 재요청할 때는 최근 리뷰 상태가 APPROVED인 리뷰어는 빼 주세요. 리뷰 스레드는 수동으로 resolve하지 말아 주세요.").

- Rechecks: local HEAD `dbb0e0042f`; remote `bace2190b6` is its ancestor (fast-forward, no force needed); live body equal to r1; r2 sha256 `008a0867c262d62828b00f8e5a50daa764267f4fbec23a2713c9919fb981b451`; material check passed.
- Pushed `vk/CBRD-29094` `bace2190b6..dbb0e0042f` (fast-forward).
- `gh pr edit 9305 --body-file cbrd-29094/pr-body-r2.md`: live body equals r2; title, Draft status unchanged.
- Replied in the Greptile thread on `file_manager.c` (https://github.com/CUBRID/cubrid/pull/9305#discussion_r4958752188); the thread was not resolved.
- Reviewers: none requested and no APPROVED reviews (only the Greptile bot's COMMENTED), so there was nothing to re-request. Standing rule for later re-requests: leave out reviewers whose latest review is APPROVED; never resolve threads manually.
- cubrid-pr-flow start on `dbb0e0042f`: the `bace2190b6` run superseded; self-review attempt 2 (Herdr w34A), Greptile re-review requested, `/run all` posted (CI request 278, watch registered).
