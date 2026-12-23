# Code review, round 3: CUBRID/cubrid#9437 (CBRD-28851)

No blocking defect remains. All three testcase defects of [round 2](pr-9437-code-review.md) are fixed, and so are its three P3 items. Two P3 findings are new. Both concern an offline rename that fails and that the operator then undoes by hand.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#9437](https://github.com/CUBRID/cubrid/pull/9437) |
| Issue | [CBRD-28851](https://jira.cubrid.org/browse/CBRD-28851) |
| Head | `111f5321f8e1a44339b33e8c593ccb19d4fff4df` |
| Base and merge base | `286f64cb2345276f2456c0e5ab00f37977cd360d` |
| Previous reviewed head | `edd81fd1c4bbb3fae15219d3ac9654e0a0fe3906` |
| Comparison | `git diff 286f64cb2345276f2456c0e5ab00f37977cd360d 111f5321f8e1a44339b33e8c593ccb19d4fff4df` |
| Changed engine path | [`src/transaction/log_page_buffer.c`](https://github.com/CUBRID/cubrid/blob/111f5321f8e1a44339b33e8c593ccb19d4fff4df/src/transaction/log_page_buffer.c#L11819-L11888) (+14/-2) |
| Testcase PRs | [cubrid-testcases-private-ex#6098](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6098) at `529174f5070117dd74fc72743126bceb927d7fac` (1 new file); [cubrid-testcases#5333](https://github.com/CUBRID/cubrid-testcases/pull/5333) has no change |
| Review date | 2026-12-23 (Asia/Seoul) |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`, which here means no P0, P1 or P2.
- **Counts:** P0 0, P1 0, P2 0, P3 2. Blocking 0.
- **Follow-up review required:** no.

## What changed since round 2

`git range-diff` shows the first commit unchanged. The second commit does two things in `logpb_rename_all_volumes_files ()`: when the file rename of a volume fails, it now writes the old name back to the volume header, and it rewords the code comment. The testcase was reworked in one commit.

| Round 2 finding | State | Evidence |
| --- | --- | --- |
| `TC-01` (P2): a core file is deleted and the scenario passes | Fixed | A planted core file makes Scenario A NOK. A planted `FATAL ERROR` line makes Scenario B NOK |
| `TC-02` (P2): a NOK can carry no reason | Fixed | A volume file moved away and a removed `databases.txt` line each give a NOK that names the cause |
| `TC-03` (P2): the run-and-check sequence is copied five times | Fixed | `run_utility_checked ()` is defined once and used by Scenarios A, B, C, D and F |
| `E-01` (P3): after a failed rename of volume 0, moving the log back does not make the database start | Fixed | The same steps now give a database that starts, on debug and release builds |
| `E-02` (P3): the comment overstates what is synced | Fixed | The new comment says that the volumes are synced at shutdown, which matches the system call trace of round 2 |
| `TC-04` (P3): the description of Scenario E claims a check that does not exist | Fixed | The description lists only what the scenario does |

## Findings

Both findings have the same consequence. The database does not start under its old name until the operator also writes the `_vinf` file by hand. After that, `checkdb` passes and all rows are there, so no data is lost. The database needs manual repair on the base too, but fewer steps there. That is why they are P3.

### E-03 (P3): a bad control file entry for volume 1 leaves the new name in the header of volume 0

- **Where:** [`log_page_buffer.c:11811-11817`](https://github.com/CUBRID/cubrid/blob/111f5321f8e1a44339b33e8c593ccb19d4fff4df/src/transaction/log_page_buffer.c#L11811-L11817). This error exit runs after volume 0 has been renamed. The new restore covers only a failed file rename.
- **Trigger:** `cubrid renamedb -i <control file>` where the entry of volume 1 is missing or wrong. The entries are not checked before the first volume is renamed.
- **Reproduction:** a database with two volumes and a control file that lists only volume 0. `renamedb` ends with `File "ctl" does not have enough entries: 2 entries expected.` The operator then moves volume 0, the log and the key file back to their old names.

| Step after moving the files back | Base | PR |
| --- | --- | --- |
| Own name in the header of volume 0 | `.../j1` (old, restored by undo) | `.../j2` (new) |
| `cubrid checkdb -S j1` | Exit code 0 | Exit code 1: `Unable to interpret ".../j1" as a database.` |
| The same after writing `j1_vinf` by hand | Exit code 0, 200 of 200 rows | Exit code 0, 200 of 200 rows |

- **Reach:** the PR side was also reproduced on a release build.
- **Limit:** only an error at volume 1 differs from the base. If the rename of volume 1 itself fails, the base does not start either, because the link in volume 0 already names the new file.
- **Optional fix:** check every entry of the control file before the first change to the database. This also prevents the half-finished rename.

### E-04 (P3): the restore writes the path from the control file, not the original name

- **Where:** [`log_page_buffer.c:11879-11885`](https://github.com/CUBRID/cubrid/blob/111f5321f8e1a44339b33e8c593ccb19d4fff4df/src/transaction/log_page_buffer.c#L11879-L11885), with `from_volname` read at line 10897.
- **Trigger:** all of these together: the control file names volume 0 through another path to the same file, such as a symlinked directory; the target path of volume 0 differs from the full name of the new database, for example because it is also given through a symlink; and the file rename fails. When the target equals the new name, `renamedb` compares the source path and rejects the file before it changes any header.
- **Reproduction:** source `ln/q1` (`ln` links to the database directory) and target `shm/q2` (`shm` links to another filesystem). The rename fails with "Invalid cross-device link", and the operator moves the log and key files back.
  - Base: the header holds `.../q1` and `checkdb` passes.
  - PR: the header holds `.../ln/q1`, and `checkdb` fails with `Unable to interpret ".../q1" as a database.`
- **Optional fix:** copy the current volume label before the dismount and restore that.

## Points added after publication

These two points were added after the first publication of this report. They are not counted as findings and the verdict does not change. The user decided to leave both out of this PR.

- The point about old core files comes from reading the source. It was not run.
- The point about error exits was first described from the source, and that text had two errors. It said that the problem needs an I/O error, and that only volume 0 differs from the base. Both statements were wrong. The text below is corrected, and one of the exits was run on the base and on the PR.

### An old core file in `cases/` makes a scenario NOK

- **Where:** `check_cores_and_fatal ()`, lines 79-93 of `cbrd_28851.sh` at `529174f507`.
- **Trigger:** a `core*` file from an earlier crashed run is still in `cases/` when the testcase starts.
- **Expected effect:** the first check, in Scenario A, reports the old file, sets A to NOK and deletes the file. Scenario E is then NOK too, because it depends on A. The start of the testcase deletes the `db28851_*` directories but no core file in `cases/`, so only that directory is affected.
- **Rule:** the example in `shell/rules/test-perspectives.md` looks for "new `core.*` files" and removes "those `core.*` files and no others".
- **Why it is not counted as a breach:** the bold rule sentence asks to check for core files and delete them, which the testcase does. The `cubrid deletedb` wrapper of CTP also searches the testcase directory and writes a NOK for any core file there, so an old file fails the run in either case. A stricter reading of the example is possible.
- **Optional fix:** record the core files that exist before the command, and report and delete only the new ones.

### An error before the file rename leaves the new name in the header

- **Where:** [`log_page_buffer.c:11844-11866`](https://github.com/CUBRID/cubrid/blob/111f5321f8e1a44339b33e8c593ccb19d4fff4df/src/transaction/log_page_buffer.c#L11844-L11866). The error exits after `disk_set_link ()`, `pgbuf_flush_all ()` and `dwb_synchronize ()` go straight to `error`. The new restore covers only a failed `fileio_rename ()`.
- **Trigger without an I/O error:** `disk_set_link ()` runs from volume 1 on. It fails when the new names of the previous volume and the current volume do not fit together in the volume header. This needs a small database page and very long paths. With 4K pages the two names must be shorter than 3922 bytes together. With the default 16K page, two names of at most `PATH_MAX` (4096) bytes always fit.
- **Trigger with an I/O error:** a flush or sync of a volume fails just before its file is renamed.
- **Effect:** the header keeps the new name while the file has, or is moved back to, the old one. On the base, the transaction abort writes the old name back from the undo record. The consequence is the one of `E-03`: the database does not start under its old name until `_vinf` is written by hand. No data is lost.

| Failing step | Base after the files are moved back | PR head after the files are moved back | Evidence |
| --- | --- | --- | --- |
| Link write at volume 1 (names too long) | Starts | Starts only with `_vinf` | Run, debug, 4K pages |
| Flush or sync at volume 0 | Expected to start | Expected to start only with `_vinf` | Source |
| Flush or sync at volume 1 or later | Not expected to start without `_vinf` | Not expected to start without `_vinf` | Source |

In the last row the link in the previous volume already names the new file, and that link is not logged. So the builds differ at volume 0 and also at the link write of volume 1.

- **Reproduction:** a two-volume database made with `--db-page-size=4096`, renamed with a control file into a directory whose path has 2295 characters. `renamedb` ends with `Absolute pathname for the database is too long`, combined length 4601, on both builds. After volume 0, the log and the key file are moved back, `checkdb`, `spacedb` and `csql` succeed on the base. On the PR head they fail with `Unable to interpret ".../n1" as a database`, and succeed with all 200 rows once `_vinf` is written.
- **Optional fix:** check all new names before the first volume is changed, and restore the header name on the flush and sync exits as well. A restore after an I/O error can fail too. A restore of only the current volume does not cover the link failure at volume 1, because volume 0 is already renamed.

## Suggestions that are not defects

- **No testcase reaches the new restore.** The issue does not ask for this path, so the rulebook does not require it. A control file whose target for volume 0 is on another filesystem reaches it without a debugger.
- **The link to the failed volume is not restored.** After a failed rename of volume 1, the header of volume 0 still names the new file of volume 1. The base does the same, because this link was never logged. `disk_set_link ()` with the old name in the same branch would correct it.

## Safety of the new restore

| Question | Result | Evidence |
| --- | --- | --- |
| Failure at volume 0 | Own name restored and the database starts; 200 of 200 rows on debug | Run, debug and release |
| Failure at a data volume 1 | Own name of volume 1 restored; neither build starts without `_vinf`, both start with it | Run, base and PR |
| Failure at a temporary-purpose volume 1 | No assert; the header keeps the temporary LSA (`fe ff ff ff ff ff fe ff`); a retried rename succeeds | Run, debug |
| Error shown to the user | Still the rename error, because the restore runs on its own error level | Run and source |
| Stale page after the remount | The volume is flushed and invalidated before the dismount, so the header is read again | Source, both reviewers |
| Remount fails | The restore is skipped and the header keeps the new name | Source |
| Crash between the first header write and the restore | Same as on the base: the name check fails before recovery starts | Source |
| HA | Nothing is logged and rename runs only in standalone mode | Source |

The results of round 2 for the success path still hold. The issue scenario, `installdb`, a kill just before the commit, and a rebuilt `_vinf` were run again on this head and passed.

## Verification

| Check | Build | Result |
| --- | --- | --- |
| `cbrd_28851` | PR head, debug | 6 of 6 OK |
| `cbrd_28851` | PR head, release (Clang 19) | 6 of 6 OK |
| `cbrd_28851` | Merge base, debug | A to E NOK with 4 assert messages, F OK, as the description block says |
| `cbrd_28851` with one planted fault each in A, B, C and D | PR head, debug | A to D NOK with the right reason; E NOK because it depends on A; F OK |
| `itrack_10005`, `installdb_10001` | PR head, debug | OK |

The testcases ran with the native `cubrid-testkit` in containment, on builds whose commit matched the pinned commit.

### Static check

`cubrid-static-check 286f64cb23 111f5321f8` ended with exit code 0 and analyzed the one changed file completely.

| Check | New |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code | 0 |
| Complexity | `logpb_rename_all_volumes_files`: CCN 48 to 49, length 389 to 401 lines; below the flag limits |

The complexity growth is the one new branch of the restore. It needs no action.

### Testcase rule check

```text
cubrid-tc-rules-check origin/tc/pr-9437 (529174f507) vs origin/develop (merge-base a527022140)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

Judged by reading: the description of each scenario matches its checks, the testcase takes the bug path, and the placement, single file, setup checks, abort paths, cleanup and positive control follow the rulebook. It records no known wrong result.

One reviewer raised two rule questions, and a third point about old core files that is described in [Points added after publication](#points-added-after-publication). The coordinator judged that none is a breach. The two questions:

- **`count_fatal_errors ()` reads every log under `$CUBRID/log`.** The rule asks for a grep "in the log of this database and this TC". The testcase compares the count before and after its own command, so older lines do not count, and CTP gives each testcase the installation for itself. The `cubrid deletedb` wrapper of CTP reads the same directory.
- **Two `rm` lines appear both in `cleanup ()` and before Scenario A.** The rule is about a multi-step sequence. This is one step, deleting leftovers.

## Coverage

| Area | Reviewer | Result |
| --- | --- | --- |
| Recovery, abort, crash points, HA | Specialist 1 (Opus) and coordinator probes | Complete; `E-03` |
| Page buffer, double write buffer, error stack, testcase | Specialist 2 (Sonnet) and coordinator probes | Complete; `E-04` |
| Shared question: is the restore safe on every path that reaches it? | Both, independently | Both: yes. The coordinator ran the main paths |
| Concurrency | Coordinator | Not applicable: standalone mode only |

Specialist 2 withdrew `E-04` after a second reading of the source. The coordinator kept it because the run above reproduces the one remaining case.

Limits:

- A real power loss and `renamedb -E` were not tested.
- The base was run on a debug build only, and so was `E-04`.
- Row counts were checked on debug builds only. On the release build the seed query of the probes crashes `csql -S` before any rename; round 2 describes this crash.
- The failed remount, the crash inside the new branch, the point about old core files, and the flush and sync error exits in [Points added after publication](#points-added-after-publication) were read, not run.
- The CI run of this head was pending and is not part of this verdict.
- The local CTP checkout was 22 commits behind its `develop`.

## Budget

Bounded mode without a hard limit. The two specialists of round 2 continued with a delta scope and one report each. The coordinator ran all builds, probes and testcases. Token use per agent was not measured.
