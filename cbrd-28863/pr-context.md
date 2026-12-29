# PR Draft Context: CBRD-28863

- **Status**: approved by the user on 2026-12-23 ("vk 포크 push와 Draft PR 생성을 승인합니다"), on condition that the material checks and the docs integration pass. Published on 2026-12-23 as Draft PR [#9447](https://github.com/CUBRID/cubrid/pull/9447).
- **Operation**: `create` (Draft PR)
- **Target repository / base**: `CUBRID/cubrid` / `develop`
- **Source repository / branch**: `vimkim/cubrid` (`vk`) / `CBRD-28863`
- **SOURCE_COMMIT**: `03705d2491c2fe39bcf95e0733eefdba4fb40c22`, parent `683b9d6af7`. `origin/develop` is one commit ahead (`637375a93c`) and merges without conflict, so the branch was not rebased.
- **Observed remote head**: branch absent on `vk` before publication; now `SOURCE_COMMIT`
- **Proposed title**: `[CBRD-28863] Keep log blocks when the vacuum buffer is full`
- **Docs branch / integration branch**: `docs/cbrd-28863-pr` -> `main`
- **Paths**: `cbrd-28863/pr-body.md`, `cbrd-28863/pr-context.md`
- **TC repositories**: no changes

## Operations (done)

1. Push `CBRD-28863` to `vk`.
2. Create the Draft PR, assigned to `vimkim`.
3. JIRA `Confirmed` -> `Analysis` (standing authorization, forward only).

Body SHA-256 at publication: `c97cefcde73dd1372c9924ea275bc60c024e69b047d1696a7086e4d64d6a24d3`. The body on GitHub is the same.

Out of scope for this step, by the user's instruction: ready for review, merge. The CI and review handoff is not started, because it promotes the PR to ready.

## Verification

At `03705d2491` unless noted. GCC 11.5. The mutation and sanitizer runs came before the last edit, which moved the notice in `vacuum_finalize ()` and changed the type of the notice interval.

| Check | Result |
| --- | --- |
| Release, 500,000 rows deleted, master interval 12 s | `Num_recs` 0 (178,265 before the fix), `checkdb` passes |
| Release, 200,000 rows deleted, master interval 15 s | `checkdb` passes (failed before the fix) |
| Debug, 400,000 rows inserted, master interval 90 s; before the rebase | no assertion, `checkdb` passes |
| Shell `cbrd_27966`, `cbrd_28286`, release | pass |
| New ctests, 8 repeats; before a last edit of the notice code | pass |
| Queue test with TSan and with ASan+UBSan, 3 runs each | pass |
| Mutation: drop a block when the ring is full | 3 server tests fail; 8 of 48 rows removed |
| Mutation: the queue does not stop after a failed allocation | 2 restart tests and the queue test fail |
| Mutation: the header is reset for a refused block | the shutdown test failed in 2 of 2 runs, the crash test in 1 of 2 |
| `cubrid-static-check` | 0 new findings |
| Full debug ctest | 110 of 113 pass |

The three failures of the full run:

- `test_oos_vacuum_server`: `test_oos_vacuum_server.cpp:361`, -1 instead of -1396. Same failure on `develop` `683b9d6af7`. CBRD-29089 / #9389.
- `test_oos_concurrent_insert_2`: timeout at 60 s with 93% to 98% of the statements done. The median statement took 14 to 17 ms instead of 2 ms and none took over 1 s. The load of the host is a guess. 12 of 12 separate runs of the three tests passed.
- `test_oos_concurrent_insert_3`: "oosconcurdb is already running; refusing to stop it", the server that the timeout left.

Not run: a real out-of-memory condition, and a restart without the TDE key.

Merge check on 2026-12-23: no conflict in `vacuum.c` with #9127 (`a933a06741`) or #9350 (`bb18a1b69d`). #9127 already conflicts with `develop` in `server_support.c`.

## Rebase and handoff to the review and CI flow (2026-12-23)

The user approved `cubrid-pr-flow start` with the change to ready and the default reviewer request, and forbade the final merge and any merge or close of the TC PRs.

- `cubrid-pr-tc-base-check` failed at `03705d2491`: `tc/pr-9447` of private-ex starts from the TC change of CBRD-28926, which `develop` got after the base of this branch. The branch was rebased onto `637375a93c`.
- New SOURCE_COMMIT: `837e2d64e4a652b7532d59da4b04c5698dbd5668`. `git range-diff` shows only context changes.
- Full debug ctest at the new commit: 112 of 113 pass. Only `test_oos_vacuum_server` fails, as on `develop`. `test_oos_concurrent_insert_1` and `_3` took 46 s with a host load near 100.
- The body has the marker `<!-- no-auto-merge -->`, because the flow configuration of the host merges automatically. The marker blocks the automatic merge and the automatic force-merge request for this PR only.

## Minor findings of the self-review and Greptile (2026-12-23)

New SOURCE_COMMIT: `8771bb6595330ef087cb47d68bd708b6fa3f6581`, one commit on top of `837e2d64e4`.

| Finding | Action |
| --- | --- |
| CR-1: a restart without the TDE key loses the refused blocks | Message 1456, the vacuum dump and the comment of `vacuum_Handoff_stopped_blockid` say that the key file must be in place. No change of behavior: the user accepted this limit with the design. |
| CR-2 and Greptile: the tests depend on the message language and on `error_log_level` | The tests set both. Before the fix, `CUBRID_MSG_LANG=ko_KR.utf8` failed 2 of 3 server tests and `CUBRID_ERROR_LOG_LEVEL=error` failed 3 of 3. After it, all pass in both and in the default environment. |
| N-1: wrong comment in `vacuum_finalize` | Corrected |

Full debug ctest: 112 of 113 pass; only `test_oos_vacuum_server` fails. `cubrid-static-check`: 0 new findings. The review also reports an older defect, PRE-1, that this PR does not fix.

## Second Greptile comment, N-2 (2026-12-23)

New SOURCE_COMMIT: `1e57d7c5f9356ba6ac728f4905bdf809d16027cb`, on top of `8771bb6595`.

A stand-alone vacuum that finds the handoff stopped now fails with `ER_VACUUM_BLOCK_HANDOFF_STOPPED` and the block number instead of `ER_OUT_OF_VIRTUAL_MEMORY`. No normal way to this path is known. A debugger set the stopped state in `cubrid vacuumdb -S`: it printed message 1456, and the next run and `checkdb` passed.

Full debug ctest: 112 of 113 pass; only `test_oos_vacuum_server` fails. `cubrid-static-check`: 0 new findings.

## Rebase on develop (2026-12-24)

New SOURCE_COMMIT: `99f1434abe1be4f6d5e7ae98bc2b7c4533f997fd`, on `6249fbd06d`. It replaces `1e57d7c5f9`. The user approved the rebase, the push with `--force-with-lease`, and one new CI run.

- `develop` took error code -1455 (#8688). The codes of this PR moved to -1456 and -1457, and `ER_LAST_ERROR` to -1458. The changed lines of all other files are the same as before the rebase.
- Both `tc/pr-9447` branches got a merge of the `develop` snapshot that matches the new engine base. Their content equals that snapshot.
- `cubrid-static-check`: 0 new findings.
- Full debug ctest: 114 of 116 pass. `test_oos_vacuum_server` is CBRD-29089. `test_oos_concurrent_insert_2` ran out of time: all 8 sessions were evenly slow (median INSERT 46 ms, 1 ms in a normal run), the longest statement (6.9 s) matches a volume extension, and the disk was about 80% busy in that 10-minute period. Alone, the three concurrent tests passed 9 of 9.
- The body now names CBRD-29320 as a defect that this PR does not fix.

## Merge of `develop` on 2026-12-28

Head `5d571e3f13` merges `develop` at `eb2e743e12`. `develop` took error code -1456 (CBRD-28848, #9330). The codes of this PR moved to -1457 and -1458, and `ER_LAST_ERROR` to -1459. The codes in the sections above are those of the earlier heads. The first change of the PR body was these two numbers. The second change, on the same day, gives the Test Plan the results of this head.

Results at `5d571e3f13`:

- Full debug ctest: 116 of 117 pass, in two runs that together cover all 117 tests. The 31 tests about vacuum passed 31 of 31. The run without the vacuum tests, with 4 parallel jobs, passed 89 of 90. Four setup and cleanup tests are in both runs. The host load was near 350.
- The failure is `test_oos_update_reuse_rollback`, `TransactionRollbackKeepsTheChains` (`test_oos_update_reuse_server.cpp:755`). The two copies of the row differ only in the insert MVCCID of the header, so vacuum probably removed it between the two reads. The record of PR #8956 has the same failure (`cbrd-28614/code-review-pr8956-d9ceb9b/evidence/ctest-update-reuse-verbose-failure.txt`), and that build does not have this change. This PR does not change the test.
- Alone, with a new database for each run, that test passed 4 of 4. An earlier try with `ctest --repeat until-fail` failed with -670 (unique violation), because the repeats keep the database and the rows of the run before. That result is about the method, and the PR body leaves it out.
- `test_oos_vacuum_server` passes since the merge brought CBRD-29089 (#9389). `test_oos_concurrent_insert_2` passed in 34 s.
- CI run 52245479291 merged `develop` `90176ec` into this head: shell, SQL, medium and SQL by CCI pass. The shell suite includes `cbrd_27966` and `cbrd_28286`.
- Not run again at this head: the release reproduction, the mutations and the restart without the TDE key.

## Second merge of `develop` (2026-12-29)

Head `6475cdea52` merges `develop` at `35c5893f14`. The final merge of `5d571e3f13` stopped at a conflict: CBRD-26072 (#7566) took error codes -1457 to -1471. The codes of this PR moved to -1472 and -1473, and `ER_LAST_ERROR` to -1474. Nothing else of the PR diff changed. The early return stays out, by the decision of the user.

- Full debug ctest: 118 of 118 pass in one run with 4 parallel jobs.
- Both `tc/pr-9447` branches got a merge of the matching `develop` (`0b41f45f0`, `b699a59aa`). Their content equals that snapshot, and `cubrid-pr-tc-base-check` passes.
- CI: run 52455353364 (engine head `6475cdea52`, `develop` `35c5893f14`). SQL, medium, SQL by CCI, and both builds pass. Shell: 4117 pass, 30 skipped, 1 error.
  - The error is `shell/_40_guava/cbrd_28971`: `unable to find log page 31 in log archives`, raised in `vacuum_collect_dropped_files_in_log` (`vacuum.c:6546`) at the restart. CBRD-29318 tracks it, and draft PR #9615 fixes it. This PR does not change that function. Its change in `vacuum_recover_lost_block_data` comes later in the function and did not run.
  - The same signature is in the retained logs of the failed runs of 9 other PRs on 2026-12-29 (for example #9527, #9524, #9546, #9568).
  - CBRD-26072 (#7566, merged 2026-12-29T02:44Z) entered this branch with the second merge. A comment on CBRD-29318 says that its longer `createdb` log makes the failure frequent. Indexed runs since 2026-12-26: 3 of 192 fail before that merge (without the runs of #7566), and 10 of 30 after it. The base of each run was not checked.
- CI: run 52469860121 (same head, `develop` `a48d55a0a3`). SQL, medium, SQL by CCI, and both builds pass. Shell: 4120 pass, 30 skipped, 1 failure. `cbrd_28971` passes this time.
  - The failure is check 2 of `shell/_06_issues/_26_2h/cbrd_28634`: `runtime_memory.c bytes grew by 1179840 (limit 1000000)`. That is 18 blocks of 64 KiB plus 192 bytes. All 10 executions print the expected row, and there is no core.
  - The retained logs of 5 other PRs and of a `develop` run without a PR (52325377805, `be1d60119c`) show the same check with 16 to 19 blocks. It started on 2026-12-28 with the testcase and engine change of CBRD-28848. Indexed runs since then: 11 of 135 fail. No JIRA issue tracks it.
- CI: run 52489829285 (`/run rerun 52469860121`, same head and same `develop`). It ran only `cbrd_28634`, which passes. All required checks pass.
