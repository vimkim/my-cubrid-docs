# N-2 fix verification: CUBRID/cubrid#9447 (CBRD-28863) at `1e57d7c5f9`

This round checks the one commit that [PR #9447](https://github.com/CUBRID/cubrid/pull/9447) gained after the [previous verification at `8771bb6595`](code-review-minor-verification.md). The commit answers note N-2 and [the second Greptile comment](https://github.com/CUBRID/cubrid/pull/9447#discussion_r5030149797): a stopped stand-alone vacuum reported a generic out-of-memory error.

**Result.** N-2 is resolved and the commit adds no defect. No open item from the three review rounds remains on this PR.

## Verdict and follow-up

| Field | Value |
| --- | --- |
| Verdict | `no-confirmed-findings` |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Blocking count | 0 |
| Non-blocking notes | None new |
| Follow-up review required | No |
| Formal GitHub review | Not submitted. The PR author is the authenticated account, and GitHub forbids a review verdict on one's own PR. |
| CI | Not part of this verdict. The builds and regression suites for this commit were still running at the check. |

## Pinned scope

| Item | Value |
| --- | --- |
| Head | `1e57d7c5f9356ba6ac728f4905bdf809d16027cb` |
| Base and merge base | `637375a93ca788a2aeae93dfd77fd6b49ae00e86` |
| Previous reviewed head | `8771bb6595330ef087cb47d68bd708b6fa3f6581`, the parent of the new head |
| Delta | `git diff 8771bb6595330ef087cb47d68bd708b6fa3f6581 1e57d7c5f9356ba6ac728f4905bdf809d16027cb`: `src/query/vacuum.c`, +10/-9, SHA-256 `3efad9f66689d1273abbc03c884d07548ddd1e07b242b790078873489e22a2e5` |
| Full patch | base to head: 10 files, +1210/-22, SHA-256 `b9065333ecbe56efae3dea358265771d35b1f1a3761968d794ba97a9258130da` |
| Snapshot | 2026-12-23 (Asia/Seoul) |

## What changed

`vacuum_report_block_handoff_stopped` now takes the severity. [`xvacuum`](https://github.com/CUBRID/cubrid/blob/1e57d7c5f9356ba6ac728f4905bdf809d16027cb/src/query/vacuum.c#L1189) calls it with error severity and returns `ER_VACUUM_BLOCK_HANDOFF_STOPPED`. The two other callers, the vacuum master and `vacuum_finalize`, pass notification severity as before.

## Runs of the changed path

No normal way to reach this path is known. A debugger therefore set the stopped state at block 127 when `xvacuum` started, on a new database, in debug builds of both commits. Opening a database in stand-alone mode also runs `xvacuum`, so both callers were tested.

| Case | `8771bb6595` | `1e57d7c5f9` |
| --- | --- | --- |
| Stop in every `xvacuum` call, `vacuumdb -S` | Exits 1 while it opens the database, with the unrelated message "No authorization privileges in effect for the database." | Opens the database, prints "The vacuum operation failed", exits 1. The error log and `cubrid_utility.log` have message 1456 with block 127 and the advice to restart with the key file. |
| Stop while the database opens, then `csql -S` creates a table and inserts a row | `csql` does not start, with the same unrelated message | Works, and the row is there in the next session |
| Next runs without the debugger | `checkdb` passes | `checkdb` passes |

So the old error code did more than hide the block number: the out-of-memory code left by `xvacuum` made the rest of the start fail. The new code does not have this effect. The stopped state itself stays safe, because the log header is kept for the next boot in both versions.

## Regression check

| Question | Evidence |
| --- | --- |
| Is the return value still an error? | Yes. `cvacuum` passes it on and `vacuumdb` tests it against `NO_ERROR`. Nothing in `src` compares it with `ER_OUT_OF_VIRTUAL_MEMORY`. |
| Did the server notices change? | No. Both server callers pass `ER_NOTIFICATION_SEVERITY`, and the three server tests that count those notices pass. |
| Do the message arguments match? | Yes. The function still passes one `long long` for `%1$lld`. |
| Do the safety facts of the [full review](code-review.md) still hold? | Yes. The commit does not touch the producer, the consumer, recovery or the log append path. |

## Checks at `1e57d7c5f9`

| Check | Result |
| --- | --- |
| Debug build with unit tests, GCC | Passes |
| `cubrid-static-check` base to head | Exit 0. cppcheck 0, clang-tidy 0, duplicated code 0, complexity 0 new items. |
| Format of `vacuum.c` with the project's `indent` options | No difference |
| Four new tests and their two fixtures | 6 of 6 pass |
| Full debug `ctest` | 112 of 113 pass. Only `test_oos_vacuum_server` fails, at `test_oos_vacuum_server.cpp:361`, as [CBRD-29089](https://jira.cubrid.org/browse/CBRD-29089) describes for `develop`. |

The three `test_oos_concurrent_insert` tests that ran out of time in the previous round pass here, on a less busy host.

`cubrid-tc-rules-check --pr 9447 --base origin/develop --fetch` on the linked testcase PRs, which still change 0 files:

```text
cubrid-testcases (#5349):            PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
cubrid-testcases-private-ex (#6111): PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

## Limits

- The stopped state of the stand-alone runs was set by a debugger, not by a real shortage of memory.
- The limits of the full review still apply: out of memory was only injected, and the log append path was measured only through an insert workload.
- CR-1 stays a documented limit: a restart without the TDE key after a stop loses the refused blocks.
- PRE-1, the older defect in `vacuum_consume_buffer_log_blocks`, is unchanged and needs its own ticket.

## Coverage and budget

The coordinator read the whole delta and ran every check. No reviewer agents were started, because the commit changes one error report. Bounded mode without a hard cap; token use is unknown.
