# TC PR #5794 review: cbrd_27093 extended to 14 cases (volume sync with the DWB off)

Goal: first review of [CUBRID/cubrid-testcases-private-ex#5794](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5794) (author sjkimxxx), which extends the shell testcase of CBRD-27093 from 2 to 14 cases.

**Result: one change is needed before merge (T1, P2).** case8 starts the server too early after it kills it. The start is then refused with `++ cubrid server '…' is running.`, and case8 reports NOK on a correct engine after a 300-second wait. The unmodified testcase failed this way in 2 of 8 runs on current develop. With one more wait condition it failed in 0 of 12.

The rest of the testcase is sound:

- All 14 cases expect a sync order that the engine source guarantees.
- On develop with the CBRD-27093 fix switched off, every case except the control case2 reports NOK, as the PR says.
- With single sync sites switched off, the cases report the loss of the sync that they are about. The one exception is case6 (T2, P3).

## Snapshot

| Item | Value |
| --- | --- |
| PR | #5794, `develop` ← `cbrd27093_tc_extend`, one commit |
| Head | `97b002e45f20b6a9d07fb429e72e29cde6fd1ed6` |
| PR base / merge base | `5978ee0f5a3db03347472efc4a743201eb40e640` / `e19c1ae4db2374edd2791ffff3c794dfe41693f4` |
| Comparison | `git diff e19c1ae4db2374edd2791ffff3c794dfe41693f4 97b002e45f20b6a9d07fb429e72e29cde6fd1ed6`, SHA-256 `bcddf015dd997bafdb482942cd035c9701689c349f134c3a28ad9df15dc1bc5c` |
| Changed path | `shell/_06_issues/_26_2h/cbrd_27093/cases/cbrd_27093.sh` (+1200/−310), no other file |
| Engine used | CUBRID/cubrid develop `450e05e2e45b8b004b71ba82f83d934a4db95eb5` (11.5.0.3507), 137 commits after the build in the PR body |
| Engine fix | [`60f3b5a96a`](https://github.com/CUBRID/cubrid/commit/60f3b5a96a255843209b6b439b4d83f04dca1386) (#7521) |
| Date | 2026-12-16 KST |

## Verdict and follow-up

- **Verdict:** `changes-required`. One P2 and three P3 findings.
- **Follow-up review required:** yes, for the T1 fix only. It must happen before merge. T2 to T4 are optional.

## Confirmed findings

### T1 (P2): case8 starts the server before the killed one is gone

**Where:** `cbrd_27093.sh` lines 838-847, new in this PR.

```bash
xkill_pid "$pid"
# server_pid does not see a killed server that its parent has not reaped yet
if ! wait_until 60 eval '[ -z "$(server_pid "$db")" ]'; then
```

**Why it fails.**

1. `server_pid` is `pgrep -x -f "cub_server <db>"`, which matches the command line. A process that is exiting loses its command line when it releases its memory. That is before its last thread has exited and its sockets are closed.
2. The wait therefore ends while the server is still connected to `cub_master`.
3. `cubrid server start` first asks `cub_master` whether the server runs ([util_service.c:1718 and 1780](https://github.com/CUBRID/cubrid/blob/450e05e2e45b8b004b71ba82f83d934a4db95eb5/src/executables/util_service.c#L1718)). It prints `is running` and exits with status 1.
4. Nothing starts the server again. case8 polls for 300 seconds and records `server did not answer within 300 s after the kill`.

**Evidence in the testcase.** Contained `cubrid-testkit` shell runs, debug and release. The host was busy (load average 80 to 290 on 80 cores).

| Testcase | Engine build | Runs | case8 NOK from this race |
| --- | --- | --- | --- |
| PR head, unmodified | develop debug | 4 | 0 |
| PR head, unmodified | develop release | 4 | **2** |
| PR head, plus a copy of the event files at the end | develop debug with switchable sync sites | 18 | **9** |
| The same, plus the wait below | all three builds | 12 | 0 |

In the failed runs the `set -x` log shows that the first `pgrep` after `kill -9` already returned nothing, that the traced start ended with status 1, and that a plain `cubrid server start` after the 300 seconds worked at once. The engine recovers correctly.

**Evidence in isolation.** A loop of `kill -9`, the same `pgrep` wait, and `cubrid server start`, on unmodified develop:

| Wait before the start | Build | Refused starts |
| --- | --- | --- |
| `server_pid` is empty (as in case8) | debug | 7 of 12 |
| `server_pid` is empty (as in case8) | release | 4 of 8 (the loop was cut at its time limit) |
| also: `cubrid server status` does not list the database | debug | 0 of 20 |

```text
iter 1: after the wait: state=Z threads=2; start rc=1 in 49 ms :: ++ cubrid server 'krace28571' is running.
iter 2: after the wait: state=Z threads=2; start rc=0 in 2115 ms
```

`state=Z threads=2` means that the main thread is dead and one more thread is still exiting.

**Impact.** A random NOK in CI and in VM daily on a correct engine. It points at crash recovery, which is the wrong place to look, and adds 5 minutes to the run.

**Suggested fix.** Keep the current wait and add this one before `errlog_mark`. The race did not occur in 12 runs with it:

```bash
# the last thread of the killed server can still hold its socket to cub_master
if ! wait_until 60 eval '! cubrid server status 2>/dev/null | grep -qw "$db"'; then
    set_result $n "cub_master still lists $db after SIGKILL"
    return
fi
```

### T2 (P3): case6 does not notice when the `log_final` sync is missing

**Where:** line 738, `w=$(ev_last_before $ev DATA_WRITE "$h")`. The comment at lines 719-721 names `log_final` as the sync under test.

- case6 looks at page writes and syncs of the first volume only. By then most page writes go to the added volumes. Every 200 writes the server also syncs all volumes (`fileio_compensate_flush`, the subject of case3). One of those syncs falls after the last write to the first volume and satisfies `before >= 1`.
- With the `log_final` sync ([log_manager.c:2027](https://github.com/CUBRID/cubrid/blob/450e05e2e45b8b004b71ba82f83d934a4db95eb5/src/transaction/log_manager.c#L2027)) switched off, case6 reports **OK**. With the sync of `fileio_compensate_flush` switched off as well, it reports NOK.
- The original bug is still caught, and cases 9, 10 and 13 do catch the loss of the `log_final` sync. So this is a weaker check than described, not a hole in the testcase.
- Suggested fix: judge all permanent volumes, with `perm_write_before` and `vols_missing`, as case9 does.

### T3 (P3): case8 accepts either of two syncs at the end of recovery

- After recovery the server checkpoints ([log_recovery.c:1021](https://github.com/CUBRID/cubrid/blob/450e05e2e45b8b004b71ba82f83d934a4db95eb5/src/transaction/log_recovery.c#L1021)) and then syncs all volumes again (line 1027). A checkpoint that was put off runs later from the boot (`log_run_deferred_restart_checkpoint`).
- With the checkpoint's own `fileio_synchronize_all` switched off, or moved after the log header write, case8 still reports OK. With the sync at line 1027 switched off too, it reports NOK. With only line 1027 off, all 14 cases report OK.
- The volumes are synced in each of these OK cases, so the verdict is not wrong. But the description "the checkpoint that ends the recovery syncs each permanent volume as in case1" claims more than case8 can show. Cases 1 and 11 cover the order inside a checkpoint.
- Suggested fix: adjust the wording.

### T4 (P3): a failed traced start hides its cause

- case7 (line 792) and case8 (line 848) wait 120 and 300 seconds for `server_up`, even when the start command has already failed. The NOK message does not include the output of the start.
- The other cases do this with `util_msg`. Adding `$(util_msg 1 case8.trace.out)` to the message would have shown `is running` in the result file. This is what made T1 hard to diagnose.

## What each case detects

One develop debug build got a switch for each sync site. Each row is one full run of the testcase with one switch. The run with no switch, the run without the fix, and switches 1, 2, 4, 5 and 6 are from the copy with the T1 fix, so that the race does not hide the case8 result. Switch 11 had the T1 race in case8, which is left out of the row.

| Sync switched off | Cases that report NOK |
| --- | --- |
| none | none |
| the CBRD-27093 fix itself | 1, 3 to 14 (all but 2) |
| 1: checkpoint, `fileio_synchronize_all` | 1, 11 |
| 2: the same sync, done after the log header write instead | 1, 11 |
| 3: checkpoint, fsync of each volume | 1, 8, 11 |
| 4: `fileio_compensate_flush` | 3 |
| 5: `log_final` | 9, 10, 13 (not 6, see T2) |
| 6: dismount at shutdown | 6, 7 |
| 7: `dwb_create` | 7 |
| 8: `logpb_remove_archive_logs` | 12 |
| 9: online backup, before each copy | 14 |
| 10: `fileio_reset_volume` | 13 |
| 11: `log_recreate` | 13 |
| 12: volume format (`disk_format`) | 5 |
| 13: all volumes but the first in `fileio_synchronize_all` | 1, 8, 9, 11, 12, 13 |
| 14: the sync after the recovery checkpoint | none (see T3) |

This matches the PR body, which reports OK for case2 only on the build before the fix.

## Safety facts

| Fact | Evidence |
| --- | --- |
| Every asserted order is guaranteed by the engine source at `450e05e2e4`. | Source trace of all 14 cases (both the sync and the log header write) |
| In case2 the checkpoint thread never syncs the data volume itself: with the flush daemon running it only wakes it (double_write_buffer.cpp, `dwb_add_page`). | Source; case2 OK in every run |
| The "Checkpoint finished" message comes after all syncs of that checkpoint. | Source |
| `trace_events` reads strace 6.3 output correctly: split calls, `lseek` + `write`, offsets that end in 0, failed calls, quotes and `>` in data, exiting threads. | Executed on real and hand-written strace lines |
| The script writes exactly 14 verdicts, or one NOK and `exit 1` when the setup fails. | Source; every run wrote 14 |
| The two old verdicts are kept and are stricter. | Comparison with the base version |
| The run time is far below the 1200-second limit. | 186-242 s debug, 203 s release on a busy host, without the T1 wait |

## Rulebook

- `cubrid-tc-rules-check`: PASS, 0 errors, 2 warnings. The `--db-volume-size` warning at line 1193 is a false alarm, because the sizes are on line 1194. The other is the commit subject `Extend testcase for`, which the PR body declares.
- The other departures are declared in the PR body, and the reasons hold: `kill` (SIGTERM) to detach strace, `cubrid service stop` after the settings, and `$CUBRID/bin/cubrid` for traced starts.

## Open points, not blocking

- **case11 and an added volume.** If the server added a volume between the checkpoint and the first archive removal, the fsync at boot_sr.c:6425 would make `ckpt_order` pick the wrong thread and report NOK. This did not happen: the first volume list printed after case11 still had two volumes. It would need a bigger workload.
- **CI pod.** The PR has no engine PR behind it, so `gha-ci` has not run it. It was not run as root in the CI image (bash 4.4, tmpfs, ptrace permission) in this review. The old version already attached strace there. Starting a command under strace is new.

## Coverage

| Scope | Reviewer | Result |
| --- | --- | --- |
| Expected sync order per case, behavior without the fix | engine (opus), source only | complete; raised T2 and T3, both confirmed by the coordinator's runs |
| Bash, parser, failure paths, environments, rulebook | script (sonnet), source and small experiments | complete; raised T4 in part |
| Shared question: false OK or false NOK? | both, independently | false OK: T2, T3. False NOK: neither found T1; it came from the coordinator's runs |
| Builds, 38 testcase runs, isolation loops | coordinator | T1 |
| Concurrency, HA | not applicable | the diff is one testcase script |

Dropped: a compensation sync that satisfies cases 9, 10, 12 or 13 by accident. `fileio_compensate_flush` does nothing outside the server process.

Not run: the build before the fix (`ff87eb7`), the CI image, VM daily. The fix was switched off in current develop instead.

Budget: bounded default, no hard cap. Two reviewers, about 13 and 27 minutes, 328k and 97k tokens as reported. Coordinator usage was not measured.

## Finishing the review

After the T1 fix, check that case8 waits for a state in which `cub_master` no longer knows the server, and run the testcase several times on a busy host, debug and release. A pass on an idle host does not show that the race is gone.
