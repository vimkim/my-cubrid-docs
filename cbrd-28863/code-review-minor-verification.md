# Minor-fix verification: CUBRID/cubrid#9447 (CBRD-28863) at `8771bb6595`

This round checks the one commit that [PR #9447](https://github.com/CUBRID/cubrid/pull/9447) gained after the [full review at `837e2d64e4`](code-review.md). It answers two questions: are the three minor items and the Greptile comment resolved, and does the commit add a defect?

**Result.** All of them are resolved and the commit adds no defect. One new non-blocking note, N-2, comes from a second Greptile comment on older code of this PR. It changes two message texts, one line of dump output, two comments and the setup of a test. It does not change how vacuum behaves.

## Verdict and follow-up

| Field | Value |
| --- | --- |
| Verdict | `no-confirmed-findings` |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Blocking count | 0 |
| Follow-up review required | No |
| Formal GitHub review | Not submitted. The PR author is the authenticated account, and GitHub forbids a review verdict on one's own PR. |
| CI | Builds and regression suites were still pending on GitHub at the check. They are not part of this verdict. |

## Pinned scope

| Item | Value |
| --- | --- |
| Head | `8771bb6595330ef087cb47d68bd708b6fa3f6581` |
| Base and merge base | `637375a93ca788a2aeae93dfd77fd6b49ae00e86` |
| Previous reviewed head | `837e2d64e4a652b7532d59da4b04c5698dbd5668`, the parent of the new head |
| Delta | `git diff 837e2d64e4a652b7532d59da4b04c5698dbd5668 8771bb6595330ef087cb47d68bd708b6fa3f6581`: 4 files, +11/-5, SHA-256 `44b3352d693db712560d7efde837af3a9e8e360e0b15df6ca2fcb032c903d179` |
| Full patch | base to head: 10 files, +1209/-22, SHA-256 `d35456e3cce22e6aad47ff13f25dbc03fddebf90e9afa6ba86e5bcd323dea03a` |
| Snapshot | 2026-12-23 (Asia/Seoul) |

## Status of the earlier items

| Item | Change in `8771bb6595` | Status |
| --- | --- | --- |
| CR-1 (P3): one restart without the TDE key loses the refused blocks | Message 1456 in both languages, the `vacuumdb --dump` line and the comment of [`vacuum_Handoff_stopped_blockid`](https://github.com/CUBRID/cubrid/blob/8771bb6595330ef087cb47d68bd708b6fa3f6581/src/query/vacuum.c#L538) now say that the restart needs the key file (`_keys`). | Resolved as documentation. The loss itself is still possible. The PR description records it as an accepted limit of the existing recovery code. |
| CR-2 (P3) and the first Greptile comment: the server tests depend on the environment | `boot_server` sets `CUBRID_MSG_LANG=en_US.utf8` before `er_init`. The two tests that read the log use the existing `notification_log_scope`, which raises the log level to notification. | Resolved, see the runs below. |
| N-1: wrong comment in `vacuum_finalize` | The comment now says that this is one more notice before the server shuts down. | Resolved. |

### Runs for CR-2

| Environment | Test before the fix | Test after the fix |
| --- | --- | --- |
| Default | passes | 6 of 6 pass |
| `CUBRID_MSG_LANG=ko_KR.utf8` | restart test fails: `text of the notification` | 6 of 6 pass |
| `CUBRID_ERROR_LOG_LEVEL=error` | late-master test fails: `one notification per overflow`; restart test fails: `the notification of the stop must repeat` | 6 of 6 pass |

The six entries are the four new tests and the two fixtures that create and delete their database.

**Correction to the earlier report.** It said that the log-level half of the Greptile comment was not reproduced. That run set `CUBRID_ER_LOG_LEVEL`, which is not the name of the parameter (`error_log_level`), so it tested nothing. With the right name the old test fails, and Greptile was right on both points.

## New non-blocking note

**N-2: a stopped stand-alone `vacuumdb` would report a generic error.** Greptile raised this in [a second comment](https://github.com/CUBRID/cubrid/pull/9447#discussion_r5030149797). At [`vacuum.c:1188`](https://github.com/CUBRID/cubrid/blob/8771bb6595330ef087cb47d68bd708b6fa3f6581/src/query/vacuum.c#L1188) `xvacuum` sets `ER_OUT_OF_VIRTUAL_MEMORY` with the size of one entry. The user would see neither the block number nor the advice to restart with the key file, which message 1456 gives.

- **Assessment:** the comment is right about the text, but no way to reach this code was found. Heap DML in stand-alone mode logs no MVCC operations, so only a block left by an earlier server run is handed over there. The buffer has 1,024 entries, and `xvacuum` empties it as it works. This is a source argument; the path was not run.
- **Suggested direction:** set and return `ER_VACUUM_BLOCK_HANDOFF_STOPPED` with the block number, at error severity.
- **Origin:** the code was already in the PR at `837e2d64e4`. The first review noted that this path skips the notice (N-1) but not what the user sees instead.

## Regression check of the commit

| Question | Evidence |
| --- | --- |
| Do the message arguments still match the code? | Yes. Both catalogs keep the single `%1$lld`, and the caller passes one `long long`. The texts are 203 and 202 bytes. |
| Is the advice right? | Yes. `FILEIO_SUFFIX_KEYS` is `_keys`, and the control run of the full review recovered 48 of 48 rows when the key was present. |
| Does anything else depend on the old text? | No other file under `src`, `msg` or `unit_tests` contains it. The tests match the part before the change. |
| Does the test change hide a failure? | No. It only fixes the language and raises the log level. Every check on counts, text and removed rows is unchanged. |
| Do the safety facts of the full review still hold? | Yes. No statement of the producer, the consumer, recovery or the log append path changed. |

## Checks at `8771bb6595`

| Check | Result |
| --- | --- |
| Debug build with unit tests, GCC | Passes |
| `cubrid-static-check` base to head | Exit 0. cppcheck 0, clang-tidy 0, duplicated code 0, complexity 0 new items. |
| Format of `vacuum.c` with the project's `indent` options | No difference |
| Four new tests, three environments | 6 of 6 entries pass in each |
| Full debug `ctest`, 113 entries, run in two parts | 109 pass, 4 do not; see [the unit tests that did not pass](#unit-tests-that-did-not-pass) |
| Merge with `develop` | No conflict with `5d86d4e3a3` |

`cubrid-tc-rules-check --pr 9447 --base origin/develop --fetch` on the linked testcase PRs, which still change 0 files:

```text
cubrid-testcases (#5349):            PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
cubrid-testcases-private-ex (#6111): PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

### Unit tests that did not pass

Other builds and test suites ran on the host during the whole round, with a load average between 38 and 84. The first `ctest` run reached a time limit of the reviewer after 59 entries, so a second run covered the entries that had not passed.

| Test | Result | Cause |
| --- | --- | --- |
| `test_oos_vacuum_server` | -1 instead of -1396 at `test_oos_vacuum_server.cpp:361` | Known failure on `develop`, [CBRD-29089](https://jira.cubrid.org/browse/CBRD-29089) |
| `test_oos_concurrent_insert_2` | Timeout at 60 s, in both runs | Slow host, not this PR; see below |
| `test_oos_concurrent_insert_1`, `_3` | "already running; refusing to stop it" | The timeout left the database server running |

A third run of only the three concurrent tests also reached the 60 s limit, this time in `_1`. Because the PR changes the path that appends log records, the same workload was then run without the time limit on two debug builds at the same time: this head, and `develop` `5d86d4e3a3` without the PR. The second build also had one uncommitted local change in `heap_file.c`, unrelated to vacuum.

| 8 sessions, 1,500 rows each | With the PR | Without the PR |
| --- | --- | --- |
| Run 1 | 107.8 s, all checks pass | 107.8 s, all checks pass |
| Run 2 | 98.0 s, all checks pass | 97.4 s, all checks pass |

The times are equal, and the build without the PR is over 60 s as well. The two servers shared one disk, so these times are longer than those of a single run and do not measure small CPU costs.

## Limits

- The restart, crash, archive and late-master probes of the full review were not repeated, because the commit does not touch that code.
- The limits of the full review still apply: out of memory was only injected, and the cost on the log append path was measured only through the insert workload above.
- PRE-1, the older defect in `vacuum_consume_buffer_log_blocks`, is unchanged and needs its own ticket.

## Coverage and budget

The coordinator read all four changed files and ran every check. No reviewer agents were started, because the commit changes no engine logic. Bounded mode without a hard cap; token use is unknown.
