# CBRD-28851 PR draft context

- Ticket: CBRD-28851 (`Confirmed`, Minor)
- Source: `CUBRID/cubrid` branch `CBRD-28851`, `SOURCE_COMMIT` `7872837c34e46fafcdf083d4853993dee4ae4448`, on `origin/develop` `ef1c2b9b929a1b4e5d061a81673d555c2d30ff8a`
- Source push routing: `vk` (`github.com/vimkim/cubrid`), branch `CBRD-28851`
- Target: `CUBRID/cubrid`, base `develop`. Operation: `create`
- Proposed title: `[CBRD-28851] Skip RVDK_CHANGE_CREATION logging in offline volume rename`
- Body: `cbrd-28851/pr-body.md` (no separate explanation document)
- Testcase: `cubrid-testcases-private-ex` local branch `CBRD-28851` at `d7a34db722`, `shell/_06_issues/_26_2h/cbrd_28851/cases/cbrd_28851.sh`. No change for `cubrid-testcases`.

## Proposed publication operations

1. `git push -u vk CBRD-28851` from the source worktree.
2. Create a draft PR in `CUBRID/cubrid` (`vimkim:CBRD-28851` -> `develop`) with the title above and `pr-body.md`; assign `vimkim`.
3. JIRA `CBRD-28851`: `Confirmed` -> `Analysis` (`Start Analysis`).
4. After `TC Branch Sync` (`Create TC Branch (cubrid-testcases-private-ex)`) completes, cherry-pick `d7a34db722` to `tc/pr-<N>` in `cubrid-testcases-private-ex` without force-push, update TC PR title/body, and assign `hornetmj`.
5. `cubrid-pr-flow start --pr <N> --ticket CBRD-28851 --json`.

Docs integration: Tier 1, authorized; landed with `git-tier1-land`.

## Verification evidence

- Before fix (`ef1c2b9b92`, `debug_gcc`, `cubrid-testkit-run` attempt `261223-9shrwyic`):
  - `cbrd_28851.sh`: Scenarios A–D NOK (`log_manager.c:4765` `Assertion 'false' failed`, `rc=254`), Scenario E NOK (`db28851_a2` unavailable), Scenario F (`-p data` positive control) OK.
- After fix (`7872837c34`, `debug_gcc`):
  - `cbrd_28851.sh`: 6/6 OK (attempt `261223-jme175s1`).
  - `shell/_01_utility/_07_addvoldb/itrack_10005/cases/itrack_10005.sh`: OK (attempt `261223-uiz1vhmm`).
  - `shell/_05_addition/installdb_10001/cases/installdb_10001.sh`: OK (attempt `261223-_bkuegit`).
- After fix (`7872837c34`, release):
  - `release_gcc` (GCC 11.5): `src/transaction/log_page_buffer.c` compiled cleanly; full build stopped on pre-existing `origin/develop` `src/object/object_domain.c:3624` (`-Werror=return-local-addr`).
  - `release_clang19` (`RelWithDebInfo`, `-DNDEBUG -Werror`): build/install succeeded, `cbrd_28851.sh` 6/6 OK (attempt `261223-kezm8h6i`). (Note: `db_class` cross-join in the initial TC version hit a pre-existing Clang 19 O2 crash in `src/query/expr_batch.c:1542` `eb_add_str_leaf`, so the TC was updated to explicit `INSERT ... VALUES` 10 rows and re-verified on both `debug_gcc` and `release_clang19`.)
- `cubrid-tc-rules-check` on `CBRD-28851` (`d7a34db722` vs `origin/develop`): `PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped`.

## Static check (`cubrid-static-check origin/develop 7872837c34`)

| Check | New |
| --- | --- |
| cppcheck | 0 |
| clang-tidy bugprone | 0 |
| duplicated code | 0 |
| complexity flags | 0 |

`logpb_rename_all_volumes_files` (`src/transaction/log_page_buffer.c:11459`): CCN 51, length 395 -> 400 (+5 comment/line change).
