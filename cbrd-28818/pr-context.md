# PR Draft Context: CBRD-28818

- **Status**: published on 2026-12-23 as Draft PR [#9436](https://github.com/CUBRID/cubrid/pull/9436). The user confirmed the listed operations and the JIRA revision with "승인".
- **Operation**: `create` (Draft PR)
- **Target repository / base**: `CUBRID/cubrid` / `develop` (source parent `ef1c2b9b92`; `origin/develop` is 3 commits ahead and merges without conflict)
- **Source repository / branch**: `vimkim/cubrid` (`vk`) / `CBRD-28818`
- **SOURCE_COMMIT**: `bbbf6e8d8ef67396fcb621c7b5ff65a14b898b70`
- **Observed remote head**: branch absent on `vk` before publication; now `ba41e7c96a`, a merge of `develop` that released the CI hold on the testcase base
- **Proposed title**: `[CBRD-28818] Fix release build failures with GCC 8, 11 and 14`
- **Docs branch / integration branch**: `docs/CBRD-28818-pr` -> `main`
- **Paths**: `cbrd-28818/pr-body.md`, `cbrd-28818/pr-context.md`
- **TC repositories**: no changes

## Operations (confirmed and done)

1. Push `CBRD-28818` to `vk`.
2. Create the Draft PR, assigned to `vimkim`.
3. JIRA `Confirmed` -> `Analysis`.
4. Hand off to `cubrid-pr-flow start` (self-review, Greptile, CI).

5. JIRA title and description replaced with the reviewed revision.

Body SHA-256 at publication: `14f6f66b3df92de8f938209c4f570bb32eccd7b275a407b8e7ae9edbbe0a15b8`.

## Verification

- GCC 11.5 and 14.2 RelWithDebInfo, `UNIT_TESTS=ON`: clean full build with the bundled libraries, 1977 steps, 0 errors. The engine and the unit tests give no compiler warning. An earlier GCC 14.2 build used a oneTBB built with GCC 11.5 and hid the CBRD-25839 failure.
- GCC 8.5: 321 objects compiled, no link or full build.
- Debug ctest 100/101. `test_oos_vacuum_server` fails at line 361 (-1 against -1396), CBRD-29089 / #9389.
- Release (GCC 11.5) unit tests: no failure outside OOS. OOS, slotted page and page buffer: 96 of 100 passed, 2 skipped, 2 failed (`test_oos_vacuum_server`; `GrowthFailureDiscardsPartialOutput`, which also fails with the original test source).
- The tests ran before the `TBB_STRICT` commit, which changes only the warning policy of the TBB build.
- `cubrid-static-check`: 0 new findings.
- PoC #9266 (`f53b24da48`): conflicts in 10 files with the base alone and in 26 files with this branch.

## CI result at `ba41e7c96a`

[Run 51249035995](https://github.com/CUBRID/cubrid/actions/runs/51249035995), merged with `develop` `2de4ff14a9`. Both builds and `test_medium` passed. `test_sql`, `test_sql_by_cci` and `test_shell` failed on three testcases. Each expected a trace format or plan older than the engine, and each was corrected in the testcase repositories after the run started:

| Testcase | Difference | Correction on testcase `develop` |
| --- | --- | --- |
| `cbrd_28247.sql` (sql, sql_by_cci) | trace format of CBRD-28184 | [cubrid-testcases #5328](https://github.com/CUBRID/cubrid-testcases/pull/5328) |
| `cbrd_29127.sh` | trace text `batch skipped:` of CBRD-28184 | [private-ex #6080](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6080) |
| `cbrd_27594.sh` | CTE too small for a parallel scan after CBRD-28842 | [private-ex #6048](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6048) |

The difference of `cbrd_28247.sql` was read in the `sql_by_cci` evidence only. The corrections have not been run with this PR. TC Merge Gate allows the merge; both TC PRs have no change.

## CI result at `569fca7dec`

[Run 51261053064](https://github.com/CUBRID/cubrid/actions/runs/51261053064), merged with `develop` `154f8f4736`. The head adds one line to `unit_tests/AGENTS.md`. Both builds, `test_medium`, `test_sql` and `test_sql_by_cci` passed, and the three testcases of the previous run passed. `test_shell` failed: 3997 passed, 30 skipped, 2 failed.

| Testcase | Failure | Known issue |
| --- | --- | --- |
| `check_option.sh` case 62 | the file time comparison of the unload and the DDL; every other check of the case passed | CBRD-28871 |
| `cbrd_25817.sh` | no procedure result within 20 seconds after `cub_pl` was killed | CBRD-29187 |

Both testcases have passed and failed on the same commit in other runs of the last 14 days.

### Rerun of the two failed testcases

[Run 51275537985](https://github.com/CUBRID/cubrid/actions/runs/51275537985) on the same head: `cbrd_25817.sh` passed, `check_option.sh` case 62 failed again at the same file time comparison. That testcase passed in run 51249035995. From 2026-12-22 08:00 UTC, after its last revision, it failed in 27 of 115 runs of all pull requests (partial index).

`develop` then gained `637375a93c` (CBRD-28926), which deletes `unit_tests/log_recovery/test_no_logging_index_judgment.cpp`. This branch modifies that file, so the PR has a modify/delete conflict.

## CI result at `f7e87e51d0`

The head merges `develop` `637375a93c`. The one conflict was the deleted `test_no_logging_index_judgment.cpp`, which stays deleted. GCC 11.5 and 14.2 Release builds with unit tests passed (bison 3.0.5, JDK 8). `tc/pr-9436` was then merged with testcase `develop` in both repositories, by user approval: `dce127d5e5` (`cubrid-testcases`, up to `bebd9d621`) and `1b837cd7c7` (`cubrid-testcases-private-ex`, up to `0f80f8922`).

[Run 51294795185](https://github.com/CUBRID/cubrid/actions/runs/51294795185), merged with `develop` `5d86d4e3a3`. Both builds, `test_medium`, `test_sql` and `test_sql_by_cci` passed. `test_shell` failed: 3990 passed, 30 skipped, 2 failed. Both testcases passed in the two earlier full runs of this PR.

| Testcase | Failure | Known issue |
| --- | --- | --- |
| `cbrd_28270.sh` case 6 | one busy session moved to another connection worker (`11 10 10 10` to `10 11 10 10`) | CBRD-29295 |
| `bug_bts_12003.sh` case 8 | `broker2` could not bind port 55512 (`Address already in use`), so the broker did not start and the later `cubrid broker stop` failed | none found |

For `bug_bts_12003.sh`, the process that held the port is not known. Port 55512 is inside the default Linux range for outgoing connections (32768 to 60999), so a temporary connection may have used it. This is a hypothesis; the range in the CI container was not read. The PR does not change the code that binds the broker port. The four earlier failing runs in the index all belong to PR #7837 and failed in other cases (5, 15 to 18), so they are not the same failure.

## Body correction of 2026-12-24

The user asked for this body-only update of PR #9436 at head `ef224cfd4d`. The previous body said that all 17 checked runs with #8688 failed on `_06_partition_extend.sh`. That count was incomplete. The body now gives the count of 2026-12-23 23:04 KST: 28 failures and 2 passes with #8688, 0 failures and 17 passes without it. It calls #8688 a probable cause of the higher failure rate, with medium confidence. The source of the count is [ci-analysis-ef224cfd4d.md](ci-analysis-ef224cfd4d.md).

- Body SHA-256 before: `3259212868ff23434bb9e51577d2c4100f18c792ca4dfc41cc7ae458b1308505`
- Body SHA-256 after: `dfd8816bbd6ebd7cc68925e6920df869360f256de3550052ca851b5fb3042450`; the live body equals `pr-body.md`.
- Title, state, head, base, reviewers, labels and the no-auto-merge marker did not change.

## Body update of 2026-12-28

The user asked for this body-only update of PR #9436 at head `d246195406db25543f09693c7da303a03c90f819`. The head merges `develop` `418ad73eb6` (`353bcbfaa9`, one conflict in `src/thread/thread_manager.cpp`, both sides kept) and allocates the two locator arrays of `ux_internal_lob_read ()` with `calloc ()` (`d246195406`). The code came from `develop` #9308; its own file fails the same way with GCC 14.2.

- GCC 11.5 and 14.2 Release builds with unit tests passed (bison 3.0.5): full build at `353bcbfaa9`, then an incremental build at the head. `test_eval_prop` passed in both.
- [Run 52229560987](https://github.com/CUBRID/cubrid/actions/runs/52229560987), merged with `develop` `418ad73eb6`: both builds passed; shell 4045 passed and 30 skipped of 4075, SQL 18335, medium 975, SQL (CCI) 18335 passed. `_06_partition_extend.sh` passed after private-ex #6263 (CUBRIDQA-1821).
- The GCC 8.5 build and the unit test counts in the body come from the [review at `ef224cfd4d`](code-review-pr9436-ef224cfd4d.md). They were not repeated at the new head.
- The macro count changed from 116 to more than 120 (124 uses in `src` at the new head).
- Body SHA-256 before: `dfd8816bbd6ebd7cc68925e6920df869360f256de3550052ca851b5fb3042450`
- Body SHA-256 after: `f7ed971fa669c5ffe3bf43b26c1a88046f21eabd97fc8b47330c0d28268ce6bf`

### Correction after the self-review

The [review at `d246195406`](code-review-pr9436-d246195406.md) repeated the GCC 8.5 build and `ctest` at the new head, so the body now gives those results instead of the results at `ef224cfd4d`. `develop` #9330 conflicts with this head in `src/thread/thread_manager.cpp`; that merge is not made.

- Body SHA-256 after: `a52ff6a8ce1c4c58978684d508f2a83bd8fde504003cb6651f11a499ae2778e5`

### Update for head `bcb1396bef`

The head merges `develop` `111a57718a` (`c1d67d502a`, the `thread_manager.cpp` conflict keeps this PR's assert and cast and drops the heap area that #9330 removed) and defines `er_clear ()` in `test_json_builder.cpp` (`bcb1396bef`). The user approved adding the definition to this PR. Plain `develop` `77be509f66` fails to link that test in the same way.

- GCC 8.5, 11.5 and 14.2 Release builds and the `ctest` counts come from the [review at `bcb1396bef`](code-review-pr9436-bcb1396bef.md).
- [Run 52282533534](https://github.com/CUBRID/cubrid/actions/runs/52282533534), merged with `develop` `f4df07e71b`: both builds passed; shell 4060 passed and 30 skipped of 4090, SQL 18341, medium 975, SQL (CCI) 18341 passed.
- Body SHA-256 after: `57251b20dbe163711be9c3d06cea80d02d596a0179686d6212c9ab1676a5b9b3`
