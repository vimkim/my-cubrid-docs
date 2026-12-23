# Code review: CUBRID PR #9455 (CBRD-28151)

**Goal:** review [CUBRID/cubrid#9455](https://github.com/CUBRID/cubrid/pull/9455), "Retry a failed apply info commit in applylogdb", at head `f6b5bbd9cf`.

**Result:** no blocking defect. The main fix works: after one failed commit, the apply position and `fail_counter` are stored again, with and without the apply info thread. One low-impact defect (P3) is confirmed: the parallel apply statistics that were rolled back with that commit are not written again for an idle worker. Follow-up review required: **no**.

## 1. Snapshot and verdict

| Field | Value |
| --- | --- |
| Comparison | `git diff 5d86d4e3a3b9eae79ed458eca6377064eff3c9bb f6b5bbd9cf206b2fa5647f5b1da960614d81a4ff` |
| Base and merge base | `5d86d4e3a3b9eae79ed458eca6377064eff3c9bb` |
| Head | `f6b5bbd9cf206b2fa5647f5b1da960614d81a4ff` |
| Patch SHA-256 | `aa21ba3914ae124f3a72779c77706fb0514c342556e5d8ae2854e06671f14afe` |
| Date | 2026-12-23 (Asia/Seoul) |
| Changed files | `src/transaction/log_applier.c`, `unit_tests/log_applier/CMakeLists.txt`, `unit_tests/log_applier/test_log_applier_apply_info.cpp` |
| Verdict | `no-confirmed-findings` at blocking level: P0 0, P1 0, P2 0, P3 1. `blocking_count` 0 |

## 2. Confirmed findings

### F1 (P3): after a failed commit, the statistics row of an idle worker is not written again

- **Where:** [`log_applier.c:1953`](https://github.com/CUBRID/cubrid/blob/f6b5bbd9cf206b2fa5647f5b1da960614d81a4ff/src/transaction/log_applier.c#L1950-L1995) moves `last_stat_store_ns` before the commit at line 1962. [`log_applier_stat_store.cpp:436`](https://github.com/CUBRID/cubrid/blob/f6b5bbd9cf206b2fa5647f5b1da960614d81a4ff/src/transaction/applier/log_applier_stat_store.cpp#L434-L440) marks each worker row as stored, also before the commit. [Lines 369-373](https://github.com/CUBRID/cubrid/blob/f6b5bbd9cf206b2fa5647f5b1da960614d81a4ff/src/transaction/applier/log_applier_stat_store.cpp#L369-L373) skip a row that is marked as stored and has not changed.
- **When:** the server is up, and the commit in `la_apply_info_store ()` fails in a store that also wrote statistics (at most one per second).
- **What happens:**
  1. The commit fails and the new path aborts the transaction, so the worker rows are rolled back.
  2. The `stored` marks stay set. The next stores skip the row until that worker starts or ends another task. The final store skips it too.
  3. The retry comes one interval later (500 ms by default), inside the 1-second statistics interval, so it stores the position without statistics. If nothing is published after it, the applier row stays old as well, until the final store.
- **Broken rule:** `la_stat_store ()` clears the marks when its own statements fail ("write them all next time"). A commit failure rolls back the same rows but does not clear them.
- **Impact:** monitoring only. The statistics tables (`applyinfo --parallel`) can show an idle worker as `applying`, or with an old task count. Replicated data, the apply position and restart are not affected.
- **Attribution:** exposed by this change. At base, with the thread, the same failure ended the thread and applying stopped. Without the thread, base already lost the worker row.
- **Why P3:** it needs a rare commit failure, touches only statistics, and clears when the worker gets another task or `applylogdb` restarts. One reviewer proposed P2 and the other P3.
- **Suggested fix:** when the commit fails, clear `stored` for every worker, through a small function in `log_applier_stat_store.cpp`, and reset `last_stat_store_ns`. In a scratch copy with this change, the coordinator's probe passed.

**Reproduction.** The probes compile the real `log_applier.c` and `log_applier_stat_store.cpp` and replace only the client calls that need a server. One `db_commit_transaction ()` returns -72 (`ER_LK_UNILATERALLY_ABORTED`). The worker's correct final task count is 5 in the first probe and 2 in the second.

| Case at head | Position in the row | `fail_counter` | Worker row |
| --- | --- | --- | --- |
| Coordinator probe, no failure | correct | not printed | 5 tasks (correct) |
| Coordinator probe, commit fails once, then 3 good stores | correct | not printed | **0 tasks** |
| Coordinator probe with the suggested fix | correct | not printed | 5 tasks (correct) |
| HA reviewer probe, thread, UPDATE fails once | correct | 1 | 2 tasks (correct) |
| HA reviewer probe, thread, commit fails once | correct | 1 | **1 task**, also after the final store |
| HA reviewer probe, no thread, commit fails once | correct | 1 | **1 task**, also after the final store |
| HA reviewer probe, worker ends its last task before the failed store | correct | 1 | **state `applying`**, 1 task |

The coordinator wrote the first probe and replayed the second at head and at base. At base with the thread, the position stayed at the old value and `fail_counter` stayed 0, which is the bug this PR fixes.

## 3. Non-blocking notes

- **N1, not a regression: no retry during the `ha_replica_time_bound` pause without the thread.** If the UPDATE fails in the store before the pause, `la_log_commit ()` returns `NO_ERROR` and the [pause loop](https://github.com/CUBRID/cubrid/blob/f6b5bbd9cf206b2fa5647f5b1da960614d81a4ff/src/transaction/log_applier.c#L15082-L15089) only sleeps. The replayed probe showed 0 commits 4 seconds into the pause, with the request still set. Base behaves the same by source. The new comment on `la_coordinator_commit_apply_info ()` says that the main loop stores the row at the next interval, which is not true here. Calling `la_coordinator_store_requested_apply_info ()` in that loop would close the gap.
- **N2, test gap.** Two mutations pass all 8 new test cases (75 assertions): `la_log_commit_in_background ()` that requests nothing, and both production calls of `la_coordinator_store_requested_apply_info ()` removed. The first needs one assertion on `la_Apply_info_store_requested` after that call alone. The second needs a test at main-loop or HA level. The test also replaces `la_stat_store ()`, so it cannot see F1.

## 4. Safety facts

Evidence levels: 2 = source locations, 3 = complete source argument, 4 = executed probe or test on the real code.

| Fact | Level | Evidence |
| --- | --- | --- |
| After one failed commit or UPDATE, the position and `fail_counter` are stored again, also when nothing new is published | 4 | New unit test and both probes, with and without the thread |
| A server-down commit error ends the thread and reaches the main loop as `ER_NET_CANT_CONNECT_SERVER` | 4 for the applier code, 3 for the client library's error codes | New unit test with an injected `ER_NET_SERVER_CRASHED`; `set_server_error ()` |
| The thread cannot retry forever on a dead connection | 3 | The client marks the connection as not connected, so the next UPDATE returns `ER_OBJ_NO_CONNECT`, which ends the thread |
| A failed commit does not let `la_remove_archive_logs ()` remove archives a restart needs | 3 | It uses `stored_required_lsa`, set only after a successful commit |
| Markers are deleted only at or below a committed position | 3 | The delete runs after the commit, in its own transaction |
| A store from the main loop without `la_log_commit_prepare ()` is restart-safe | 3 | An older `required_lsa` is only lower, so it keeps more archives |
| No publish is lost, and the lock order is unchanged | 3 | `stored_count` moves only when the row was stored; `la_sql_compile_mutex` is taken before `la_Apply_info_mutex` |
| `fail_counter` is not counted twice after a restart | 3 | `la_init ()` clears the in-memory count and the row value is read back |
| A mutual HA pair does not commit more often than the interval | 3 | An empty commit requests no store, and both modes store at most once per interval |

**Accepted trade-off:** without the thread, a retire inside a long coordinator wait (a drain, or waiting for queue room) no longer stores. Progress is stored when the main loop comes back to its top. The ticket asks for no database work in a retire. The cost is older progress on display and a longer re-read after a crash; markers still prevent a second apply. This is a source-level conclusion and was not measured.

## 5. Coverage

| Path or invariant | Reviewer | Result |
| --- | --- | --- |
| Store, thread, request flag, locks, shutdown, second run in one process | Systems and concurrency (sonnet) | Complete. F1, N2 |
| Restart safety, archives, markers, all callers, `util_cs.c`, acceptance criteria, commit rate | HA, recovery and storage (opus) | Complete. F1, N1 |
| Shared question: does memory claim that rolled-back data is stored? | Both, independently | Both answered yes, for the statistics only (F1) |
| New unit test and CMake target | Systems and concurrency, coordinator | Builds and passes. N2 |
| SQL, storage engine, WAL and vacuum | Not applicable | The change is only in the `applylogdb` client process |

### Checks run

| Check | Result |
| --- | --- |
| `debug_gcc` configure, build and install at head | Passed |
| `ctest --no-tests=error -j4 -R '^test_log_applier'` with `UNIT_TEST_LOG_APPLIER=ON` | 4 of 4 passed |
| New unit test, 24 runs, 6 at a time | 24 passed |
| Fault probes at head and base, two mutations, probe with the suggested fix | Results in sections 2 and 3 |

Catch2 v2.11.3 does not compile with this host's glibc, because `MINSIGSTKSZ` is not constant there. The downloaded header was changed in the build tree only. The PR does not cause this.

### Static analysis

`cubrid-static-check 5d86d4e3a3b9eae79ed458eca6377064eff3c9bb f6b5bbd9cf206b2fa5647f5b1da960614d81a4ff`, exit 0:

| Check | New findings |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code (PMD CPD) | 0 |
| Function complexity (lizard) | 0 flags. Largest growth: +1 CCN per function; one new function with CCN 5 |

The tool analyzes only files under `src/`, so it did not cover the new unit test.

### Testcase PRs

[cubrid-testcases#5359](https://github.com/CUBRID/cubrid-testcases/pull/5359) and [cubrid-testcases-private-ex#6119](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6119) both have 0 changed files, so there was no testcase to judge against the rulebooks. The PR says why: the failure needs fault injection.

```text
cubrid-tc-rules-check --repo <cubrid-testcases> --pr 9455 --base origin/develop --fetch
origin/tc/pr-9455 (7de2b6c097) vs origin/develop (merge-base bebd9d6213)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped

cubrid-tc-rules-check --repo <cubrid-testcases-private-ex> --pr 9455 --base origin/develop --fetch
origin/tc/pr-9455 (9f99f6911a) vs origin/develop (merge-base 4fc0e32a8e)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

### Limits

- This review did not start a real HA pair. The PR description reports a two-node run with gdb fault injection; that run was not repeated here.
- The main-loop call was checked by source, not by a running `applylogdb` (see N2).
- A real server crash during the commit was not tested. The unit test injects the error code.
- The build without `MULTI_CONN_TO_A_SERVER` compiled as part of the full build, but its applier was not run.
- CI for this head was still pending at review time and is not part of this verdict.

## 6. Dropped candidates

| Candidate | Reviewer | Reason |
| --- | --- | --- |
| The thread retries forever on a dead connection | Both | Disproven by source: the next UPDATE returns a server-down error |
| `fail_counter` is counted twice after a restart | HA | Disproven by source |
| An idle master never reaches the store without the thread | HA | Disproven by source: every log wait returns to the top of the loop |
| The store at the top of the loop adds a deadlock on `la_sql_compile_mutex` | Systems | Disproven by source: base stored from the same thread |
| Progress is not stored during long coordinator waits without the thread | Both | Real, but the ticket asks for it (section 4) |

**Existing behavior, not part of this change:** `la_change_state ()` continues after a failed UPDATE and stops only on a failed commit. With the thread, a server failure during the `ha_replica_time_bound` pause is not noticed, because that loop does not check the thread's error.

## 7. Budget

Bounded mode with no hard cap enforced. Two reviewers ran once each, with no retries, against a target of about 20 minutes each. The harness reported about 8 minutes and 258k tokens for systems, and about 11 minutes and 290k tokens for HA. Coordinator usage was not measured.
