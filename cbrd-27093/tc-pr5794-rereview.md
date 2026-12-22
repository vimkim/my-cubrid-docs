# TC PR #5794 re-review: case12 fails on current develop

Goal: re-review [CUBRID/cubrid-testcases-private-ex#5794](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5794) (author sjkimxxx) after the changes requested in the [first review](tc-pr5794-review.md). The PR now has 16 cases.

**Result: one change is needed before merge (T5, P2).** On current CUBRID develop, case12 reports NOK in every run: 6 of 6, debug and release. The engine is correct. [CBRD-29158](http://jira.cubrid.org/browse/CBRD-29158) was merged on 2026-12-22 at 08:08 KST, after the build that the PR was tested with (11.5.0.3478). Since then the server removes the log archives right after the checkpoint in case12, so `backupdb -S -r` finds none to remove. Raising `log_max_archives` in the running server first fixes it: 16/16 OK in 5 of 5 runs.

The four findings of the first review (T1 to T4) are resolved, and the new cases 15 and 16 detect the bug they are about.

## Snapshot

| Item | Value |
| --- | --- |
| Head | `af153145ca3691b0faa608c29d7df2a2eaa573be` |
| PR base / merge base | `5978ee0f5a3db03347472efc4a743201eb40e640` / `e19c1ae4db2374edd2791ffff3c794dfe41693f4` |
| Previously reviewed head | `97b002e45f20b6a9d07fb429e72e29cde6fd1ed6` (one commit since then) |
| Comparison | `git diff e19c1ae4db2374edd2791ffff3c794dfe41693f4 af153145ca3691b0faa608c29d7df2a2eaa573be`, SHA-256 `96af8d54ed028bd50aaadbd05560a95665113d9281e3828982c95fb46dfb0713` |
| Changed path | `shell/_06_issues/_26_2h/cbrd_27093/cases/cbrd_27093.sh` (+1379/−317), no other file |
| Engine used | CUBRID/cubrid develop `b702ce40750680577559efad6e868093082dc72c` (11.5.0.3647), the tip of develop at the time of the review |
| Date | 2026-12-22 KST |

## Verdict and follow-up

- **Verdict:** `changes-required`. One P2 and two P3 findings.
- **Follow-up review required:** yes, for the T5 fix only, before merge. T6 and T7 are optional.

## Confirmed findings

### T5 (P2): case12 is NOK on current develop

**Where:** `case12_sa_backup_remove_archive`, lines 1120-1133, and the flow at lines 1366-1368. The PR's last commit did not cause this. The engine changed underneath the testcase.

**What happens**

1. The server of `db27093` runs with `log_max_archives=0`. The flow raises the value in `cubrid.conf` just before case12, but the running server keeps 0.
2. case12 waits until there are at least two archives and runs `;checkpoint` on that server.
3. The checkpoint releases the archives and now also wakes the archive removal daemon ([log_page_buffer.c:7967](https://github.com/CUBRID/cubrid/blob/b702ce40750680577559efad6e868093082dc72c/src/transaction/log_page_buffer.c#L7967)). Before [`3ef468504d`](https://github.com/CUBRID/cubrid/commit/3ef468504d) (CBRD-29158, #9367) only a new archive woke it.
4. With the limit 0, the daemon removes every released archive.
5. `backupdb -S -r` has nothing left to remove, and case12 reports NOK.

**Evidence.** Contained `cubrid-testkit` shell runs.

| Testcase | Engine | Runs | Result |
| --- | --- | --- | --- |
| PR head, unmodified | develop debug | 3 | case12 NOK in 3, the other 15 OK |
| PR head, unmodified | develop release | 3 | case12 NOK in 3, the other 15 OK |
| PR head, unmodified | develop debug with only `3ef468504d` reverted | 2 | 16/16 OK in both |
| PR head, `log_max_archives` raised in the running server | develop, 2 debug and 3 release | 5 | 16/16 OK in all |

```text
cbrd_27093-12 : NOK case12: backupdb -S -r failed or removed no archive (backupdb rc=0, archives 0 -> 0, first archive removed at line 0, ...)
```

The `set -x` log of a failed run shows 4 archives before the checkpoint and 0 after the server stops. With the commit reverted, 3 archives are still there after the stop, and `-r` removes all 3.

**Impact.** After the merge, the testcase would fail in CI and in VM daily on a correct engine. The message points at `backupdb -r`, which works.

**Suggested fix.** This exact version ran once on debug and once on release, 16/16 OK. The other three runs used the same statement without the check. Add it at the start of case12, with `max` among its local variables:

```bash
# a checkpoint wakes the archive removal of the running server, which still has
# log_max_archives=0 and would leave nothing for backupdb -r to remove
csql -u dba "$db" -c "SET SYSTEM PARAMETERS 'log_max_archives=2147483647'" > case12.log 2>&1
max=$(param_value "$db" log_max_archives)
if [ "${max:-0}" != 2147483647 ]; then
    set_result $n "log_max_archives of the running server is ${max:-unset}, expected 2147483647"
    return
fi
```

Restarting the server after the `cubrid.conf` change would also work, but was not tested. After the fix, run the testcase on a build that contains `3ef468504d` and update the result table of the PR body.

### T6 (P3): case15 does not check the DWB volume of the copy

- **Where:** line 1279, `dc=$(ev_count $ev DWB_CREATE)`. The description says that copydb "creates no DWB volume".
- `$ev` holds the events of the source database only. A DWB volume of the copy (`db27093_copy_dwb`) appears only in `case15.dst.ev`, which is not counted. A made-up trace line that creates this file, passed through the functions of the script, gives 0 in the events that case15 counts and 1 in `case15.dst.ev`.
- copydb creates no such volume today, so the verdict is not wrong. The check is narrower than its description.
- **Suggested fix:** count `DWB_CREATE` in `case15.dst.ev` as well.

### T7 (P3): two comments in case11 describe the old wakeup

- **Where:** lines 1048-1050 ("removes it when the next archive is created") and line 1083 ("wakes up only when an archive is created").
- Since CBRD-29158 the daemon also wakes when a checkpoint releases archives, and by default every 60 seconds.
- The case11 verdict stays correct. The checkpoint writes the log header before it wakes the daemon, and case11 was OK in every run without a switched-off sync.
- **Suggested fix:** adjust the two comments.

## Findings of the first review

| Finding | Status | Evidence |
| --- | --- | --- |
| T1 (P2): case8 started the server before the killed one was gone | **Resolved** | See the table below. case8 was OK in all 13 full runs with no sync switched off |
| T2 (P3): case6 did not notice a missing `log_final` sync | **Resolved** | With that sync switched off, case6 now reports NOK |
| T3 (P3): the case8 description claimed too much | **Resolved** | The description now says that the two syncs at the end of recovery are not told apart |
| T4 (P3): a failed start hid its cause | **Resolved** | Each start failure message now ends with the last line of the start output (source) |

T1 in isolation: a loop of `kill -9`, the wait, and `cubrid server start`, on a busy host (load average about 90 on 80 cores).

| Wait before the start | Release | Debug |
| --- | --- | --- |
| Old: `server_pid` is empty | 6 of 10 starts refused | 0 of 10 |
| New: also not listed by `cub_master` | **0 of 15** | **0 of 15** |

The debug loop with the old wait did not hit the race this time, so only the release loop compares the two waits. The new wait asks `cub_master` for the same list that `cubrid server start` checks.

The two changes that other reviewers proposed are in as well. case1 and case11 now name the checkpoint thread (bagus-kim), and case15 and case16 cover copydb and renamedb (zionyun).

## What each case detects

One develop debug build got a switch for each sync site. Each row is one full run with those switches, using the copy of the testcase with the T5 fix.

| Sync switched off | Cases that report NOK |
| --- | --- |
| none | none |
| 0: the CBRD-27093 fix itself | 1, 3 to 16 (all but the control case2) |
| 1: checkpoint, `fileio_synchronize_all` | 1, 11 |
| 2: the same sync, done after the log header write instead | 1, 11 |
| 3: checkpoint, fsync of each volume | 1, 8, 11 |
| 4: `fileio_compensate_flush` | 3 |
| 5: `log_final` | **6**, 9, 10, 13 |
| 6: `fileio_dismount_volume`, the dismount at shutdown | 6, 7 |
| 7: `dwb_create` | 7 |
| 8: `logpb_remove_archive_logs` | 12 |
| 9: online backup, before each copy | 14 |
| 10: `fileio_reset_volume` | 13 |
| 11: `log_recreate` | 13 |
| 12: volume format (`disk_format`) | 5 |
| 13: all volumes but the first in `fileio_synchronize_all` | 1, **3**, **6**, 8, 9, **10**, 11, 12, 13 |
| 14: the sync after the recovery checkpoint | none (described in case8) |
| 1 and 14 | 1, 8, 11 |
| 15: copydb, before each copy | **15** |
| 16: renamedb, the explicit sync before the rename | none (see below) |
| 17: `fileio_dismount`, which renamedb calls before each rename | none |
| 16 and 17 | **16** |

Bold marks what the new commit added.

renamedb syncs each volume twice before the rename, once explicitly and once in the dismount. case16 reports NOK only when both are missing, and its comment says so. The volume is synced in the other two rows, so OK is right there.

## Safety facts

| Fact | Evidence |
| --- | --- |
| copydb syncs each source volume after its last write and before its copy is created. | Source: `logpb_copy_volume` flushes, syncs, then copies. Run: switch 15 |
| renamedb syncs each volume before its rename. | Source: `logpb_rename_all_volumes_files`. Runs: switches 0, 16 and 17 |
| `cub_master` no longer listing the database is the right condition for the start. | Source: `cubrid server start` asks `cub_master` for the same list. Run: the loop above |
| The new engine code does not break the order that case11 checks. | Source: header write, then the wakeup. Every run with no sync switched off |
| The source database is not changed by case15 and case16, and nothing stays registered. | Source only |
| The run time is far below the 1200-second limit. | 122 to 408 s here, on a host with a load average up to about 280 |

## Rulebook

`cubrid-tc-rules-check`: PASS, 0 errors, 3 warnings. The volume size warning at line 1354 is a false alarm, because the sizes are on the next line. The subject of the first commit is declared in the PR body. The third warning says that the checker is older than the current rulebook, so the changed cases were also read against the current rules by hand.

## Coverage

| Scope | Reviewer | Result |
| --- | --- | --- |
| The new commit: case15, case16, the case8 wait, per-volume checks, checkpoint thread, start messages | independent reviewer (opus), source and small script probes | complete; found T5, T6 and T7 |
| Engine changes since the first review, builds, 34 testcase runs, 4 restart loops | coordinator | T5 found independently from the source, then confirmed by the runs |
| Shared question: false OK or false NOK? | both | false NOK: T5. False OK for a missing sync: none found, apart from the documented limits of case8 and case16 |
| Concurrency, HA | not applicable | the diff is one testcase script |

**Limits**

- Not run in the CI image or in VM daily. The runs were in a container as uid 0, on disk instead of tmpfs. The PR has no engine PR behind it, so `gha-ci` has not run it.
- The build before the CBRD-27093 fix was not rebuilt. The fix was switched off in current develop instead.
- The release build needed `-Wno-error=return-local-addr` for `object_domain.c` with GCC 11.5. No source was changed.
- The candidate fix was tested in a copy that holds only this testcase and the shell `config` directory.

Budget: bounded default, no hard cap. One reviewer, about 13 minutes and 348k tokens as reported. Coordinator usage was not measured.

## Finishing the review

Check that case12 raises `log_max_archives` in the running server, or restarts it, before its checkpoint. Then run the testcase on a build that contains `3ef468504d`, debug and release. Nothing else is open.
