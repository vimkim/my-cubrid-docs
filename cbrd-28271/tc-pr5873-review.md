# TC PR #5873 review: cbrd_28271 extended to the serial cache refill and write-back

Goal: first review of [CUBRID/cubrid-testcases-private-ex#5873](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5873) (author kimhak-tech), which extends the shell testcase of CBRD-28271 from 10 to 25 verdicts.

**Result: no blocking defect.** There are two P3 notes.

- The unmodified testcase reported 25/25 OK in all 6 runs on current develop (3 release, 3 debug). That build already has CBRD-28802 (#9165), which the PR body lists as not tested yet.
- Without CBRD-28801, exactly the 8 verdicts that the PR names report NOK. Without CBRD-28271 as well, the testcase reproduces the original `LOG FATAL ERROR: log_rv_redo_record_sync`.
- The restart race of [#5794](../cbrd-27093/tc-pr5794-review.md) is not present here: 0 refused starts in 40.
- T1 (P3): verdict 23 says that the write-back survives the crash, but it stays OK when the write-back is not logged at all.

## Snapshot

| Item | Value |
| --- | --- |
| PR | #5873, `develop` ← `tc/cbrd-28271`, one commit |
| Head | `33ac09e0e2816f65f89e2b5b6a5d0e98f8e7dd31` |
| PR base = merge base | `c815324d964adf5f8923c08d8acd9ce87496ed47` |
| Comparison | `git diff c815324d964adf5f8923c08d8acd9ce87496ed47 33ac09e0e2816f65f89e2b5b6a5d0e98f8e7dd31`, SHA-256 `7b9afb2f027a4214e564d845ea8401153af3fa13c34af6eb47d7496a29aa145d` |
| Changed path | `shell/_06_issues/_26_2h/cbrd_28271/cases/cbrd_28271.sh` (+197/−64), no other file |
| Engine used | CUBRID/cubrid develop `075eb7beb7b5dcd783d8fe1c84b5d7bac547896b` (11.5.0.3508) |
| Engine fixes | [`4a16c60cee`](https://github.com/CUBRID/cubrid/commit/4a16c60cee2dbcf70ca6a32d0e8e49506b1de1b1) (#8736, CBRD-28271), [`b6b1a0b827`](https://github.com/CUBRID/cubrid/commit/b6b1a0b827a71e55195e4dba7949c6f9cdc65730) (#9140, CBRD-28801) |
| Date | 2026-12-16 KST |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings` for blocking defects (P0 to P2: 0). Two P3 notes.
- **Follow-up review required:** no. Both notes are optional for this PR.

## Notes (P3)

### T1 (P3): verdict 23 does not show that the write-back itself survives the crash

**Where:** `cbrd_28271.sh` lines 314-324, and the description at lines 41-44.

**Why.** `ALTER SERIAL se COMMENT …` writes the row twice:

1. It decaches the serial first, and the write-back stores -10^37 in the row ([execute_statement.c:2769](https://github.com/CUBRID/cubrid/blob/075eb7beb7b5dcd783d8fe1c84b5d7bac547896b/src/query/execute_statement.c#L2769)).
2. It then reads the row again and writes the whole row for the new comment. This second write logs a full `RVHF_UPDATE` redo record, which already holds -10^37 ([heap_file.c:33689](https://github.com/CUBRID/cubrid/blob/075eb7beb7b5dcd783d8fe1c84b5d7bac547896b/src/storage/heap_file.c#L33689)).

Recovery replays the second record after the first. The value that verdict 23 reads therefore comes from the ALTER, whether or not the write-back was logged.

**Evidence.** On a develop build where the write-back changes the page but writes no log record:

| Testcase | Result |
| --- | --- |
| PR head | 25/25 OK |
| With the change below | 23 NOK: `expected '-10000000000000000000000000000000000000 1 write-back', got '0 1 write-back'` |

**What still works.** Verdicts 20 and 22 do prove that the write-back reaches the full page: when it is skipped, 20, 22 and 23 report NOK. The refill has no such gap: without its log record, 16 reports NOK.

**Suggested change.** Trigger the write-back with an ALTER that fails after the decache, so that it writes no row. An increment of 0 does this:

```bash
csql -u dba -c "ALTER SERIAL se INCREMENT BY 0;" $db > writeback_se.log 2>&1
```

Run it in place of the `ALTER SERIAL se` line of `writeback.sql`, and expect the old comment `write-back` in verdicts 22 and 23. With this change the testcase gave 25/25 OK on develop, and 22 and 23 still reported NOK without CBRD-28801. Rewording the description to "the write-back reaches the full page" is the other option.

### T2 (P3): the description names the old log record

Lines 8-9 say that the serial write logs the new row as a redo-only `RVHF_UPDATE`. Since CBRD-28802 (#9165, [`4845dc00ca`](https://github.com/CUBRID/cubrid/commit/4845dc00ca)), a write that does not replicate logs only the changed bytes, as `RVHF_SERIAL_UPDATE_PARTIAL` ([serial.c:1886](https://github.com/CUBRID/cubrid/blob/075eb7beb7b5dcd783d8fe1c84b5d7bac547896b/src/query/serial.c#L1886)). This testcase has no HA, so its serial writes take that path on current develop. A short addition is enough.

## Does each verdict detect what it names?

One develop release build got a switch for each behavior. Each row is one full run of the unmodified testcase.

| Switched off | Verdicts that report NOK | Meaning |
| --- | --- | --- |
| nothing | none | control |
| CBRD-28801 | 3, 4, 8, 9, 15, 16, 22, 23 | the same 8 as in the PR body |
| CBRD-28801 and CBRD-28271 | 3 to 8, then the testcase aborts | the original bug: `LOG FATAL ERROR: log_rv_redo_record_sync`, and the server does not restart |
| CBRD-28271 only | none | see below |
| the cache write-back | 20, 22, 23 | correct |
| the log record of the refill | 16 | correct |
| the log record of the write-back | none | **T1** |
| the log record of a NEXT VALUE without a cache | 4, 7, 9, 11, 16 | correct; 16 fails too because the first NEXT VALUE of sd takes the same path |

With CBRD-28801 in place, no serial write in this testcase makes the row longer, so the space check of CBRD-28271 is never needed. The testcase cannot detect the loss of that check alone. The PR body says so under "Not covered", and the reason given is right: one testcase cannot create a row of an older build.

## Restart race

#5794 waited until `pgrep -f` no longer showed the killed server, and then started the server while `cub_master` still listed it. This testcase waits with `kill -0 $pid`, which succeeds until the whole process is gone and its sockets are closed. A loop of kill, wait and `cubrid server start` on the develop release build, with both waits on the same busy host:

| Wait before the start | Refused starts |
| --- | --- |
| `kill -0` fails (this testcase, polled every 0.1 s instead of every 1 s) | 0 of 40 |
| `pgrep -f` is empty (#5794) | 22 of 28, stopped by hand |

The second row shows that the loop can produce the race.

## Other facts checked

| Fact | Evidence |
| --- | --- |
| The page has 8 free bytes and all seven serials are in their home slots before each tested write. | A copy of the testcase that prints the page header and slots before each write |
| The count of 8 records alone does not show a home slot, because a relocated row keeps a record there. | Source. It does not matter here: the copy above showed `HOME` for all seven |
| The refill goes through `serial_get_next_cached_value`, and the write-back through `serial_flush_cur_val_of_serial`, as the PR body says. | Source; the switches above |
| The 10 old verdicts are kept, with the numbers that the PR gives. | Comparison with the base version |
| Every abort path writes a NOK, cleans up, calls `finish` and exits. | Source; the run without both fixes took the path of a failed restart |
| The run time is far below 1200 seconds. | 86-95 s in the 6 runs, on a busy host |

## Rulebook

- `cubrid-tc-rules-check`: PASS, 0 errors, 0 warnings.
- `shell/AGENTS.md` asks for one run through CTP. The PR body reports direct runs of the script. The runs in this review used `cubrid-testkit` with the CTP helper functions, not `ctp.sh`.

## Coverage

| Scope | Reviewer | Result |
| --- | --- | --- |
| Script, engine paths, failure paths, rulebook | one independent reviewer (opus), source only | complete; raised T1 and T2 |
| Builds, testcase runs, switches, race loop, page probe | coordinator | confirmed T1 by a run; T2 confirmed in the source |
| HA, concurrency | not applicable | one testcase script, one session, no replication |

One reviewer was enough: the diff is one script of 329 lines.

Not run: the CI image `cubridci:test_rl8.10`, VM daily, and the builds 3422 and 3478 of the PR body (the fixes were switched off in current develop instead). This PR has no engine PR behind it, so `gha-ci` has not run it. In a container whose first process does not reap children, a killed server would stay visible to `kill -0` for the full 60 seconds and report NOK. The contained runs here did not show this.

Budget: bounded default, no hard cap. One reviewer, about 5 minutes and 226k tokens as reported. Coordinator usage was not measured.
