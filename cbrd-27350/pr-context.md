# CBRD-27350 PR draft context

Resume metadata for `pr-body.md`. Not uploaded.

## Source and target

- Ticket: CBRD-27350 (Sub-task of CBRD-28508, Planned Version guava)
- Operation: create (new Draft PR)
- Target repository: `CUBRID/cubrid`, base `develop`
- Source repository/branch: `vimkim/cubrid` (remote `vk`), branch `CBRD-27350`
- SOURCE_COMMIT: `179ecf35a19b2ee9cdfc90eee8f3d83e6928879b` (parent: `origin/develop` `a76b0c0f689b3148eb70d63901817872bfbdd3ce`)
- Observed remote head before publication: branch `CBRD-27350` does not exist on `vk` (2026-12-04)
- Proposed title: `[CBRD-27350] Add a dedicated OOS category to cubrid spacedb`
- Docs task branch: `cbrd-27350-pr-body`; integration branch `main`
- Files: `cbrd-27350/pr-body.md` (body), `cbrd-27350/pr-context.md` (this file), `cbrd-27350/README.md` (index)

## Authorization

Standing instruction from the Herdr Commander kickoff of 2026-12-04 (user message of this session):

> User authorized (2026-12-04): implement, verify locally, push branch to vk, open Draft PR to CUBRID/cubrid:develop, and run cubrid-pr-flow start --pr <N> --ticket <TICKET> --json (parallel /run all + self-review + Greptile, auto Ready on pass). Assign hornetmj on changed tc/pr-<N> PRs only if not already requested/approved; never re-request APPROVED reviewers. Never merge PRs, never mutate JIRA, never resolve review threads.

Operations covered:

1. Push `CBRD-27350` to `vk` (no force).
2. `gh pr create --repo CUBRID/cubrid --draft --base develop --head vimkim:CBRD-27350 --assignee vimkim --title <proposed title> --body-file cbrd-27350/pr-body.md`
3. Push the TC commits to `tc/pr-<N>` of `CUBRID/cubrid-testcases-private-ex` once TC Branch Sync creates it; request `hornetmj` on that TC PR only if not already requested or approved. `CUBRID/cubrid-testcases` is unchanged; its `tc/pr-<N>` PR stays open until the final merge handoff.
4. `cubrid-pr-flow start --pr <N> --ticket CBRD-27350 --json`.

Docs integration: Tier 1 (`git-tier1-land`), authorized by the user's Git workflow.

## Verification evidence (2026-12-04, debug_gcc, SOURCE_COMMIT above)

- Same DB image, `spacedb -S -p --size-unit=PAGE` (scratch SA database with OOS tables t and t2):
  - baseline (develop `a76b0c0f68`): `HEAP 41 149 41 2434 2624`, total `- 87 231 87 5250 5568`
  - change: `HEAP 39 83 39 2374 2496`, `OOS 2 66 2 60 128`, total `- 87 231 87 5250 5568`
  - old HEAP == new HEAP + OOS in every column; OOS used_pages 66 == `Oos_num_user_pages` 53 (t) + 13 (t2)
  - new database: `OOS 0 0 0 0 0`
- `ctest -R ^test_oos_spacedb$` (with fixtures): 3/3 gtest cases passed.
- Native testkit (contained) shell runs, testcase worktree `CBRD-27350` at `97d78afd1` on top of `origin/develop` `c63986208`:
  - `shell/_40_guava/cbrd_27350`: 15/15 verdicts OK, ~25 s
  - `shell/_29_features_920/issue_11161_volume`: 7/7 verdicts OK
- `cubrid-static-check origin/develop..179ecf35a1`: 0 new cppcheck, clang-tidy, duplication findings; complexity unchanged (`spacedb` length +3).
- `.github/workflows/codestyle.sh` (GNU indent 2.2.11, astyle 3.1): no changes on the edited files.

## Notes

- The preset build stops on `unit_tests/oos/test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` (old `heap_alloc_new_pages ()` signature, pre-existing on develop since CBRD-27761). Fixed separately by open PR #8895 (CBRD-28605); not part of this PR. Local builds used `ninja -k 0` and installed the other targets.
- Other shell TCs that call `spacedb -p` were read: they select rows by label (`INDEX`, `TEMP`, `HEAP`) or by volume name and stay valid; `cbrd_20644` requires every non-TEMP row to be non-zero and its 8000-byte rows create OOS data, so its OOS row is non-zero.
- Release-build TC run not done locally; CI shell runs on optdebug.
- Out of scope: CUBRID manual `spacedb -p` example (manual repository), cross-version client/server compatibility beyond "same build".
