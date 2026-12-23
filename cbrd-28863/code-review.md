# Code review: CUBRID/cubrid#9447 (CBRD-28863) at `837e2d64e4`

This review checks whether [PR #9447](https://github.com/CUBRID/cubrid/pull/9447) keeps every log block when the block data buffer of vacuum is full, without a new loss, race or recovery defect. [CBRD-28863](https://jira.cubrid.org/browse/CBRD-28863) describes the defect.

**Result.** No blocking defect was found. The fix works: with a late vacuum master, a release build without the fix left 162,398 deleted rows and failed `checkdb`; a release build with the fix left 0 rows and passed. Two low-impact findings (P3) and one wrong comment remain.

## Verdict and follow-up

| Field | Value |
| --- | --- |
| Verdict | `no-confirmed-findings` (no blocking defect) |
| Confirmed findings | P0 0, P1 0, P2 0, P3 2 |
| Blocking count | 0 |
| Follow-up review required | No. No material unverified risk of this change remains. |
| Formal GitHub review | Not submitted. The PR author is the authenticated account, and GitHub forbids a review verdict on one's own PR. |
| CI | Not part of this verdict. `/run all` was posted on the PR before this review and was not evaluated here. |

## Pinned scope

| Item | Value |
| --- | --- |
| Base and merge base | `637375a93ca788a2aeae93dfd77fd6b49ae00e86` |
| Head | `837e2d64e4a652b7532d59da4b04c5698dbd5668` |
| Comparison | `git diff 637375a93ca788a2aeae93dfd77fd6b49ae00e86 837e2d64e4a652b7532d59da4b04c5698dbd5668`: 10 files, +1203/-22 |
| Patch SHA-256 | `79e4b0ee3e8e479fcac2c6299a30f4def4dad1b1ab357970a37f5cecac9bfbcf` |
| Snapshot | 2026-12-23 (Asia/Seoul) |

## Confirmed findings

### CR-1 (P3): one restart without the TDE key makes the loss of refused blocks permanent

- **Location:** [`vacuum.c:6738`](https://github.com/CUBRID/cubrid/blob/837e2d64e4a652b7532d59da4b04c5698dbd5668/src/query/vacuum.c#L6738) (unchanged code), reached through the new stopped state set at [`vacuum.c:3595`](https://github.com/CUBRID/cubrid/blob/837e2d64e4a652b7532d59da4b04c5698dbd5668/src/query/vacuum.c#L3595).
- **Conditions, all required:** the overflow list cannot allocate memory, so the handoff stops; the server shuts down normally; the next boot cannot load the TDE key file. The database needs no encrypted table.
- **Cause:** `vacuum_recover_lost_block_data` returns early when the key is not loaded. The log header still stands for several blocks, but the stopped state was reset at boot. The next block change hands over only the last of those blocks, and `vacuum_consume_buffer_log_blocks` marks the earlier ones as vacuumed.
- **Reproduction:** a copy of the PR's server test hides the `_keys` file for one boot and then puts it back.

  | Case | Rows removed at the stop | After the next boot | After a boot with the key again |
  | --- | --- | --- | --- |
  | Key missing for one boot | 23 of 48 | 23 of 48 | 23 of 48 (25 rows stay) |
  | Control, key present | 23 of 48 | 48 of 48 | - |

- **Attribution:** the early return exists at the base and already loses blocks after a session with vacuum disabled. The base also loses blocks in the same overflow with or without the key, so this is not a regression. The PR description states this limit.
- **Why it is still listed:** message 1456 says "Restart it; vacuum then processes those blocks", which is false in this case, and the operator has no warning.
- **Suggested direction:** say in the message or in the comment of `vacuum_Handoff_stopped_blockid` that the TDE key must be present at that restart. Keeping the handoff stopped at a boot without the key, when the header stands for more than one block, would close the gap.

### CR-2 (P3, test only): the restart tests fail when `CUBRID_MSG_LANG` is Korean

- **Location:** [`test_vacuum_block_handoff_server.cpp:381`](https://github.com/CUBRID/cubrid/blob/837e2d64e4a652b7532d59da4b04c5698dbd5668/unit_tests/oos/test_vacuum_block_handoff_server.cpp#L381). Greptile reported the same line on the PR.
- **Cause:** `run_out_of_memory` looks for the English text of message 1456 in the server log.
- **Reproduction:** `CUBRID_MSG_LANG=ko_KR.utf8`, filter `VacuumBlockHandoff.RestartAfterShutdownFindsRefusedBlocks`. Expected: pass. Actual: exit 1 with `child check failed: text of the notification`. The same test passes with the default language.
- **Not reproduced:** Greptile also names a stricter `er_log_level`. The test passed with `CUBRID_ER_LOG_LEVEL=error`, but it was not established that this variable took effect. Correction: that is not the parameter's name. With `CUBRID_ERROR_LOG_LEVEL=error` the test fails, as Greptile said; see [the verification of the fix](code-review-minor-verification.md#runs-for-cr-2).
- **Suggested direction:** set `CUBRID_MSG_LANG=en_US.utf8` for these tests, as `test_oos_concurrent_insert.py` does, or drop the text check, because the error code is already counted.

### Non-blocking note

- **N-1: wrong comment.** [`vacuum.c:1757`](https://github.com/CUBRID/cubrid/blob/837e2d64e4a652b7532d59da4b04c5698dbd5668/src/query/vacuum.c#L1757) calls the notice in `vacuum_finalize` "the only one of a stand-alone process". A stopped `xvacuum` leaves at line 1188, before it calls `vacuum_finalize`, so a stand-alone process never prints this notice. The effect is nil in practice, because heap DML in stand-alone mode logs no MVCC operations and so fills no buffer. Both reviewers found this from source.

## Older defect on the same path, not caused by this PR

- **PRE-1 (source only, suggested P2, separate ticket): a consumed block is lost when vacuum data cannot get a new page.** `vacuum_consume_buffer_log_blocks` takes a block out of the buffer ([`vacuum.c:6052`](https://github.com/CUBRID/cubrid/blob/837e2d64e4a652b7532d59da4b04c5698dbd5668/src/query/vacuum.c#L6052)). If `file_alloc` then fails (line 6090), for example on a full disk, the function returns and the block is gone. `vacuum_data::update` ignores the error, and the next successful call marks the gap as vacuumed. The base has the same code. Both reviewers found it independently; nobody has run it.
  - **Update, 2026-12-23:** filed as [CBRD-29320](https://jira.cubrid.org/browse/CBRD-29320) and now reproduced on release builds with a really full disk, also with the fix of this PR. One detail above was wrong: the lost block is not marked as vacuumed. The new page is empty, so the block is skipped without an entry.

## Safety facts

Evidence levels: 3 is a complete source argument, 4 is a run of the real code, 5 is a reproduction in a running database.

| Fact that makes the change safe | Evidence | Level |
| --- | --- | --- |
| Blocks leave the queue once and in order, also while the list drains. | Stress program on the real header, 1 to 4 serialized producers, random `bad_alloc`: 0 bad rounds of 3,000. ThreadSanitizer and Address/UB sanitizer: clean. Removing the ring re-check gives 27 bad rounds, removing the overflow gate 2,628, so the program can detect the races. | 4 |
| After a refusal no later block enters. | Same program, the queue unit test, and the restart tests. | 4 |
| `last_blockid` cannot pass a refused block. | The header mark stays set until the restart. Every writer of `last_blockid` and `vacuum_last_blockid` was traced: each is blocked by the mark or by a non-null `mvcc_op_log_lsa`. | 3, and 4 for the restarts below |
| Archives of refused blocks are kept. | Probe with `log_max_archives` 0 and a forced checkpoint. Stopped: first page kept stays at 288, no archive deleted, 48 of 48 rows removed after the restart. Control without a stop: first page moves to 5208, archives 0 to 3 deleted. | 4 |
| The next boot finds the refused blocks. | Normal shutdown, crash, and a second crash right after the recovery boot: 48 of 48 rows removed each time. One refused block only: all 24 deleted rows removed. | 4 |
| A shutdown with blocks in the overflow list loses none. | 48 of 48 rows removed after the restart. | 4 |
| Only one consumer runs, and producers are serialized. | All callers traced. `prior_lsa_mutex` covers the only producer; the consumer is the master, the boot thread before the master exists, or the finalizer. | 3 |
| No deadlock. | The only order is `prior_lsa_mutex`, then the list mutex. Nothing logs or reports an error while holding the list mutex. | 3 |
| Nothing logs after the buffer is freed. | The dblink 2PC daemon, which commits transactions, stops in `server_support.c:740`, before the vacuum master. | 3 |

### Reproduction of the fix in a running server

Server mode, vacuum blocks of 16 KB, master interval 8 s, 320,000 rows deleted in 8 batches. This needs a server: in stand-alone mode nothing reaches the buffer.

| Release build | Blocks dropped (log lines) | Overflow notices (-1455) | Rows left | `checkdb` |
| --- | --- | --- | --- | --- |
| Without the fix (`bbaa5f5`) | 18,582 | - | 162,398 | fails |
| With the fix (`03705d2491`) | 0 | 8 | 0 | passes |

The build with the fix is the commit before the rebase; `git patch-id` gives the same ID for it and for the pinned head. The build without the fix is a nearby development commit with the old code, not the exact base.

## HA and compatibility

No effect. `log_applier.c` does not use the changed header fields and `log_writer.c` only prints them. Log records, log header and page layouts are unchanged. A stop lasts through a failover, because promotion does not restart the server.

## Linked testcase PRs

[cubrid-testcases#5349](https://github.com/CUBRID/cubrid-testcases/pull/5349) and [cubrid-testcases-private-ex#6111](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6111) change 0 files, so there is no testcase to judge. Output of `cubrid-tc-rules-check --pr 9447 --base origin/develop --fetch`:

```text
cubrid-testcases:            PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
cubrid-testcases-private-ex: PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

## Coverage and verification

The table per path and invariant is in [code-review-coverage.md](code-review-coverage.md).

| Check | Result |
| --- | --- |
| `cubrid-static-check` base to head | Exit 0. cppcheck 0, clang-tidy 0, duplicated code 0, complexity 0 new items. |
| Debug build of the pinned head (GCC, unit tests on) | Passes |
| New ctests (4 tests, 2 fixtures) | 6 of 6 pass |
| Full debug `ctest` | 112 of 113 pass |
| `test_oos_vacuum_server` | Fails at `test_oos_vacuum_server.cpp:361`, -1 instead of -1396. [CBRD-29089](https://jira.cubrid.org/browse/CBRD-29089) describes this failure on `develop`; the PR does not touch that code. It was not rerun on the base here. |

Limits:

- Out of memory was injected with the PR's test hook. A real shortage was not produced.
- The pinned head was built in debug mode only. The release result comes from the commit with the same patch.
- The cost on the log append path and the boot time after a long stop were not measured. From source, the normal path gains two atomic loads per log block.
- Backup and restore during a stop were read, not run.

## Dropped candidates

| Candidate | Reason |
| --- | --- |
| `produce_to_ring` accepts an element after a stop (systems reviewer) | Unreachable: its only caller is boot recovery on a new queue. |
| A late append clears the header mark after the buffer is freed (both) | Disproven by the shutdown order above. |
| Resetting the header after the push opens a race (both) | The one unlocked reader is checked again under `prior_lsa_mutex`. |
| The relaxed assert hides normal violations (systems reviewer) | It is relaxed only while the handoff is stopped. |

## Budget

Bounded mode without a hard cap; overshoot was possible. Two reviewers ran once each (systems, concurrency and storage on Sonnet; recovery and HA on Opus) plus the coordinator. Token use per agent is unknown.
