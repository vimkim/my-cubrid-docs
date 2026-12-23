# Code review: CUBRID/cubrid#9456 (CBRD-28428)

No confirmed defect. An interrupted `VACUUM` in `csql -S --skip-vacuum` now ends in an error whenever it stops with log blocks left, which is what the issue asks for. On the old code the same injections gave a false success or an assertion abort. Two non-blocking suggestions concern the PR description and the unit test.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#9456](https://github.com/CUBRID/cubrid/pull/9456) |
| Issue | [CBRD-28428](https://jira.cubrid.org/browse/CBRD-28428) |
| Head | `7e5b34542b186a398190e110d7542058acf97dae` |
| Base and merge base | `5d86d4e3a3b9eae79ed458eca6377064eff3c9bb` |
| Comparison | `git diff 5d86d4e3a3b9eae79ed458eca6377064eff3c9bb 7e5b34542b186a398190e110d7542058acf97dae` (3 files, +189/-3) |
| Earlier head | `5b69a2ee07a8a38eb45ed9fef1c3def03de69ad7`. That review was superseded before it produced a result. The PR was only rebased: `git range-diff` reports the commit as unchanged, and the one incremental change is #9400 in `broker_monitor.c`, already on `develop` |
| Testcase PRs | [cubrid-testcases#5360](https://github.com/CUBRID/cubrid-testcases/pull/5360) and [cubrid-testcases-private-ex#6120](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6120), both without changes |
| Coverage table | [code-review-coverage.md](code-review-coverage.md) |
| Review date | 2026-12-23 (Asia/Seoul) |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`.
- **Counts:** P0 0, P1 0, P2 0, P3 0. Blocking 0. Two non-blocking suggestions.
- **Follow-up review required:** no. No material risk is left open in the reviewed scope.

## Old code and PR compared

I created a database whose unprocessed deletes span 11 log blocks and gave each case its own copy. `gdb` raised the interrupt flag at the named point with `xlogtb_set_interrupt (0, 1)`, the call behind Ctrl-C. Both sides are debug builds. The old library is the PR build with only `vacuum.c` taken from the base. "First page" is the first log page that vacuum still needs, from `vacuumdb -S -C --dump`: 682 before `VACUUM`, 1023 when nothing is left. Assertion lines refer to the base `vacuum.c`. The last-block row was run with `--no-auto-commit`.

| Interrupt raised at | Old code | PR |
| --- | --- | --- |
| Before the first block check | `Execute OK ... Committed.`, 682 left (the reported bug) | `Has been interrupted.`, 682 |
| After three finished blocks | `Execute OK ... Committed.`, 775 left | `Has been interrupted.`, 775 |
| Load of the vacuum data pages | Abort, assertion at `vacuum.c:3467` | `Has been interrupted.`, 682 |
| Log prefetch, or the first log record | `Has been interrupted.`, 682 | Same |
| Heap stage of the first block | Abort, assertion at `vacuum.c:9186` | `Has been interrupted.`, 713 |
| Heap stage of the third block | Abort, same assertion | `Has been interrupted.`, 775 |
| Heap stage of the last block | Abort, same assertion | `Execute OK`, 1023 |
| Partial block, dropped-files cleanup, or finalize | `Execute OK ... Committed.`, 1023 | Same |
| No interrupt | `Execute OK ... Committed.`, 1023 | Same |

After every case, `vacuumdb -S` reached 1023 and `checkdb -S` exited 0. The same held when the PR's csql was killed with SIGKILL right after the interrupted statement, before shutdown.

## Suggestions (non-blocking)

### S-1: The description promises an error for every interrupt

The description says `언제 중단하더라도 ERROR: Has been interrupted.로 끝납니다`. An interrupt that arrives after the last check does not end in an error. `VACUUM` finishes all its work and reports `Execute OK`, as the last-block, partial-block and cleanup rows above show. The code is right, because the issue asks for an error only when work is left. Suggested wording: `VACUUM` reports the error when it stops with work left, and a later Ctrl-C lets it finish successfully.

### S-2: The unit test does not cover two of the changed lines

The test raises the interrupt before the statement, so the first block check always takes it. I built three mutants of the PR and ran the test binary against each one.

| Mutant | Test result |
| --- | --- |
| The error report at the block check removed ([1082-1085](https://github.com/CUBRID/cubrid/blob/7e5b34542b186a398190e110d7542058acf97dae/src/query/vacuum.c#L1080-L1086)) | Fails, as it should |
| The restore of the interrupt check removed ([1180](https://github.com/CUBRID/cubrid/blob/7e5b34542b186a398190e110d7542058acf97dae/src/query/vacuum.c#L1180)) | Passes |
| The old condition put back at the log record check ([3905](https://github.com/CUBRID/cubrid/blob/7e5b34542b186a398190e110d7542058acf97dae/src/query/vacuum.c#L3905)) | Passes |

The restore matters most: without it, page fixes in the rest of the csql session would ignore Ctrl-C. Asserting `logtb_get_check_interrupt (thread_p)` after each `execute_vacuum ()` should cover it. I did not build that change.

## What the change relies on

| Fact that makes the change safe | Evidence |
| --- | --- |
| The saved interrupt setting is restored on every exit | Source: it is cleared at [1044](https://github.com/CUBRID/cubrid/blob/7e5b34542b186a398190e110d7542058acf97dae/src/query/vacuum.c#L1044), after the only early return. Every `goto end` passes the restore at 1180 |
| No check inside vacuum work still takes the interrupt | Source: the checks in the page buffer, file I/O, disk manager and OOS code test the setting first. The unguarded ones in `btree.c`, `btree_load.c` and `bestspace.cpp` belong to index compaction, online index build and inserts. Run: the heap and first-page rows above |
| An interrupted run keeps the unfinished blocks and saves the finished ones | Source: the block check runs before a job starts, and the record check runs with no page fixed and no system operation open. Run: 682, 713 and 775 above, then a complete `vacuumdb -S` |
| The rollback that now follows a failed statement undoes no vacuum work | Source: vacuum changes are redo-only or inside committed system operations. Run: 775 is kept after three finished blocks |
| Vacuum at boot stays uninterruptible | Source: the interrupt setter refuses the system transaction, and boot ignores the return value |

**Effects outside the diff.** `ER_INTERRUPTED` goes through `cvacuum` and `do_vacuum` to csql unchanged. With autocommit off, the transaction stays open after the error, as for other statements. `vacuumdb -S` has no Ctrl-C handler, so it cannot reach the new error.

**HA does not apply.** Both changed functions change only in stand-alone builds, and vacuum adds no replication items.

**Response time.** Ctrl-C now waits for the current log record or the current block's heap stage. By default a block is 31 log pages. I did not measure the delay.

## A late interrupt with autocommit off

With `--no-auto-commit`, an interrupt that `VACUUM` no longer checks stays pending. `VACUUM` succeeds and the next statement in the same input fails once with `Has been interrupted.` The old code does the same when the interrupt arrives during dropped-files cleanup. The PR extends this to the last block's heap stage, where the old debug build aborts. With autocommit on, the commit clears the flag and the next statement runs. I do not count this as a defect: no data is affected, and the user did ask to cancel.

## Existing issue, not from this PR

From source only, not run: [`jsp_cl.cpp:1149`](https://github.com/CUBRID/cubrid/blob/7e5b34542b186a398190e110d7542058acf97dae/src/sp/jsp_cl.cpp#L1149) skips a stored procedure call while the client's interrupt flag is set. After a late Ctrl-C, a `CALL` later in the same csql input might be skipped without an error. Any statement can lead to this, not only `VACUUM`, so it needs its own check.

## Checks

| Check | Result |
| --- | --- |
| `ctest -R "^test_vacuum_sa_interrupt$"` on the PR | Pass, then 3 of 3 with `--repeat until-fail:3` |
| The same test on the old library | Aborts at `vacuum.c:3467`, before it reaches the false success |
| `vacuum.c` for the server and stand-alone libraries with `-O2 -DNDEBUG -Werror` (GCC 11) | No error |
| CI run [51293996900](https://github.com/CUBRID/cubrid/actions/runs/51293996900) | Debug and release builds pass. Its test jobs were still pending at review time |

`cubrid-static-check 5d86d4e3a3 7e5b34542b` (exit 0, all files analyzed):

| Check | New findings |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code (100+ tokens) | 0 |
| Function complexity | 0. `xvacuum` grows from 150 to 156 lines, with complexity unchanged at 17 |

`cubrid-tc-rules-check --pr 9456 --base origin/develop --fetch`:

```text
cubrid-testcases
cubrid-tc-rules-check origin/tc/pr-9456 (8204dacf72) vs origin/develop (merge-base bebd9d6213)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped

cubrid-testcases-private-ex
cubrid-tc-rules-check origin/tc/pr-9456 (ab3500aeca) vs origin/develop (merge-base 4fc0e32a8e)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

Both testcase branches are empty, so there is no label, placement or answer file to judge. Leaving out a SQL or shell case is reasonable, because the interrupt has to land at an exact point and the unit test does that without timing.

## Limits

- The interrupt was injected with `gdb`. I did not press Ctrl-C in an interactive csql session.
- The injections used debug builds. The PR's release-build results were not repeated.
- The probe table has a primary key and short rows. Interrupts during LOB deletes and OOS reclaim were checked from source only.
- The full unit test suite was not run. The PR reports that `test_oos_vacuum_server` also fails without this change; I did not check that.

## Review effort

Two reviewers worked independently: one on the engine change (Opus), one on callers, tests and the description (Sonnet). Both answered the question about late interrupts separately and reached the same conclusion. The engine reviewer proposed the late interrupt as a P3. It was not kept as a finding, for the reasons above; its suspicion that a commit trigger makes the commit fail did not reproduce with a `print` trigger. Triggers that read tables were not tried. The budget was a target of about 30 minutes per reviewer with no enforced cap. They took about 6 and 11 minutes, and no reviewer was restarted.
