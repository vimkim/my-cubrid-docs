# Rebase verification: CUBRID/cubrid#9447 (CBRD-28863) at `99f1434abe`

This round checks [PR #9447](https://github.com/CUBRID/cubrid/pull/9447) after its rebase onto a newer `develop`. The [previous verification at `1e57d7c5f9`](code-review-n2-verification.md) had no open finding. `develop` had meanwhile taken error code -1455, which this PR used, and had changed `xvacuum`, the function of the last fix.

**Result.** The rebase changed only the error numbers, and it changed them correctly everywhere. The new `develop` commits do not break the fix. No defect was found.

## Verdict and follow-up

| Field | Value |
| --- | --- |
| Verdict | `no-confirmed-findings` |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Blocking count | 0 |
| Non-blocking notes | None new |
| Follow-up review required | No |
| Formal GitHub review | Not submitted. The PR author is the authenticated account, and GitHub forbids a review verdict on one's own PR. |
| CI | Not part of this verdict. The run for this commit had not finished at the check. |

## Pinned scope

| Item | Value |
| --- | --- |
| Head | `99f1434abe1be4f6d5e7ae98bc2b7c4533f997fd` |
| Merge base | `6249fbd06d8e6f12bd8486a516f129c7050eed75` |
| Base (`develop` at the check) | `6999c2b130b9918861aed0f12b6975954539a361`, 2 commits after the merge base |
| Previous reviewed series | `637375a93ca788a2aeae93dfd77fd6b49ae00e86`..`1e57d7c5f9356ba6ac728f4905bdf809d16027cb`, 3 commits |
| Comparison | `git range-diff` of the previous series with the rebased one, also 3 commits |
| Full patch | merge base to head: 10 files, +1210/-23, SHA-256 `709b8e4fd55809c28879096a7ab7ea72b44c4d68e76bb46369c396d6ad042de6` |
| Snapshot | 2026-12-24 (Asia/Seoul) |

A plain diff of the two heads also contains 8 unrelated `develop` commits (97 files), so the `range-diff` is the real change of the PR.

## What the rebase changed

| Name | Before | Now |
| --- | --- | --- |
| `ER_VACUUM_BLOCK_BUFFER_OVERFLOW` | -1455 | -1456 |
| `ER_VACUUM_BLOCK_HANDOFF_STOPPED` | -1456 | -1457 |
| `ER_LAST_ERROR` | -1457 | -1458 |

[#8688](https://github.com/CUBRID/cubrid/pull/8688) now owns -1455. The header and both `cubrid.msg` files agree on all numbers. The code and the tests use the names, so no old number is left, and the PR body has the new ones. The changed lines in all other files are the same as before, apart from the commits they sit on.

## Effects of the new `develop` commits

| Commit | Why it could matter | Result |
| --- | --- | --- |
| [#9456](https://github.com/CUBRID/cubrid/pull/9456) (CBRD-28428), interrupted stand-alone vacuum | It turns interrupt checks off at the start of `xvacuum` and back on at `end`. The stopped-handoff branch of this PR leaves the same function. | Safe. The branch [goes to `end`](https://github.com/CUBRID/cubrid/blob/99f1434abe1be4f6d5e7ae98bc2b7c4533f997fd/src/query/vacuum.c#L1196-L1202), so the setting is restored. A debugger run showed it on before and after the failed call. |
| [#9341](https://github.com/CUBRID/cubrid/pull/9341) (CBRD-28527), start of redo at a checkpoint | The fix relies on the log header that a restart reads. | Safe, from the source. It can only move the redo start back, and it does not touch the vacuum fields of the header. |
| [#9107](https://github.com/CUBRID/cubrid/pull/9107) (CBRD-28695), manual logical postpone | It changes commit and recovery code. | Safe, from the source. It does not touch block handoff or the header fields. |

The 2 newer `develop` commits change none of the files of this PR, and Git merges the head with them without a conflict.

## Stand-alone vacuum with a stopped handoff

No normal way to this path is known, so a debugger set the stopped state at block 127, on new databases with the debug build of this head.

| Case | Result |
| --- | --- |
| Stop in every `xvacuum` call, `vacuumdb -S`, English and Korean messages | Fails with exit 1. The error log has code -1457 and the right text with block 127 in each language. |
| Stop while the database opens, then `csql -S` creates a table and inserts a row | `xvacuum` returns -1457, the interrupt check setting is unchanged, and the row is there in the next session. |
| Next `vacuumdb` and `checkdb` without the debugger | Both pass |

## Checks at `99f1434abe`

| Check | Result |
| --- | --- |
| Debug build with unit tests, GCC | Passes |
| `cubrid-static-check` merge base to head | Exit 0. cppcheck 0, clang-tidy 0, duplicated code 0, complexity 0 new items. |
| Four new tests and their two fixtures | 6 of 6 pass |
| `test_vacuum_sa_interrupt`, the test of #9456 | Passes |
| Full debug `ctest` | 112 of 116 pass. The 4 failures are explained below. |

The failures in the full `ctest`:

- `test_oos_vacuum_server` fails at `test_oos_vacuum_server.cpp:361`, as [CBRD-29089](https://jira.cubrid.org/browse/CBRD-29089) describes for `develop`. It failed in every earlier round too.
- `test_oos_concurrent_insert_1` ran over its 60-second limit and was stopped. It was slow, not stuck: all 8 sessions had run about 590 of 1,500 statements and were still working at the end. The median statement took 4 to 5 ms instead of 0.4 ms, and one pause of 13.7 s hit all sessions at once. A busy host is the likely cause, but this run did not record disk load.
- `test_oos_concurrent_insert_2` and `_3` did not start, because the server of the first test was still running ("oosconcurdb is already running; refusing to stop it").

Run without the rest of the suite, these three tests passed 3 times each, in 7 to 12 seconds. The [earlier comparison](code-review-minor-verification.md) showed the same slowdown in a build without this PR.

`cubrid-tc-rules-check --pr 9447 --base origin/develop --fetch` on the linked testcase PRs, which change 0 files:

```text
cubrid-testcases (#5349):            PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
cubrid-testcases-private-ex (#6111): PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

There is no testcase to judge by hand. The regression tests of this PR are the `ctest` cases in the engine repository.

## Limits

- The large delete on a release build was not repeated. It ran at `837e2d64e4`, and the code of that path is the same.
- Out of memory was only injected or set by a debugger, as in the earlier rounds.
- CR-1 stays a documented limit: a restart without the TDE key after a stop loses the refused blocks.
- [CBRD-29320](https://jira.cubrid.org/browse/CBRD-29320), the loss of a block on a full disk, is an older defect that this PR does not fix. The PR body says so.

## Coverage and budget

The coordinator read the whole `range-diff`, the merged `xvacuum`, and the new `develop` changes in vacuum, checkpoint and recovery code. No reviewer agents were started, because the rebase changed only numbers. Bounded mode without a hard cap; token use is unknown.
