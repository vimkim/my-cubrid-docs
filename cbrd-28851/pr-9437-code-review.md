# Code review: CUBRID/cubrid#9437 (CBRD-28851)

The engine change is correct and does what CBRD-28851 asks. `renamedb` and `installdb` finish on a debug build when the database has temporary-purpose permanent volumes, and no blocking engine defect was found. The linked testcase detects the bug, but it breaks three rules of the shell rulebook. The most important one: it deletes a core file and still writes OK.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#9437](https://github.com/CUBRID/cubrid/pull/9437), `[CBRD-28851] Skip RVDK_CHANGE_CREATION logging in offline volume rename` |
| Issue | [CBRD-28851](https://jira.cubrid.org/browse/CBRD-28851) |
| Head | `edd81fd1c4bbb3fae15219d3ac9654e0a0fe3906` |
| Base and merge base | `286f64cb2345276f2456c0e5ab00f37977cd360d` |
| Comparison | `git diff 286f64cb2345276f2456c0e5ab00f37977cd360d edd81fd1c4bbb3fae15219d3ac9654e0a0fe3906` |
| Changed engine path | [`src/transaction/log_page_buffer.c`](https://github.com/CUBRID/cubrid/blob/edd81fd1c4bbb3fae15219d3ac9654e0a0fe3906/src/transaction/log_page_buffer.c#L11819-L11826) (+6/-1) |
| Testcase PRs | [cubrid-testcases-private-ex#6098](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6098) at `cb25b30d0310bb6f5113cbb5451e9af87e501a91` (1 new file); [cubrid-testcases#5333](https://github.com/CUBRID/cubrid-testcases/pull/5333) has no change |
| Review date | 2026-12-23 (Asia/Seoul) |

## Verdict and follow-up

- **Verdict:** `changes-required`. The changes are in the testcase PR only.
- **Follow-up review required:** yes. Recheck the testcase after `TC-01` to `TC-03` are fixed. No engine change has to precede merge.
- **Counts:** P0 0, P1 0, P2 3 (all testcase), P3 3.

`TC-01` to `TC-03` are P2 because this review treats every confirmed rulebook breach as blocking. None of them shows an engine defect.

### Earlier round

The first review round started at `7872837c34e46fafcdf083d4853993dee4ae4448` and was replaced before it published a verdict, so there are no earlier findings to verify. The PR was then rebased. The patch is unchanged: both heads have patch-id `16a63808085bd1017242391484ee123016623d32`, and `git range-diff` reports them as equal. The rest of the incremental diff is `develop`. One of its commits, `38d3f4e8fd` (CBRD-29160), edits the same function, so all builds and tests were run again on the new head and the new merge base. The two changes work together; see [Safety facts](#safety-facts).

## Confirmed findings

Testcase lines refer to `shell/_06_issues/_26_2h/cbrd_28851/cases/cbrd_28851.sh` at `cb25b30d03`.

### TC-01 (P2): a core file is deleted and the scenario still passes

- **Where:** `capture_and_remove_cores ()` (line 69), called at lines 150-151, 214-215, 260-261, 303-304 and 395-396.
- **Rule:** `shell/rules/test-perspectives.md`: "When the issue is a crash that leaves a core file, check for core files and the server `.err` file right after the reproduction steps, and right after that check, delete those core files." Its example "calls `write_nok` with what it found".
- **Problem:** the function writes the core file names to the scenario log and deletes the files, but it never changes the verdict. The verdict depends on the exit code of the utility and the later checks. Because the files are gone, the `cubrid deletedb` wrapper of CTP cannot report them either. The scenarios check no `.err` file. The description block (line 25) promises "0 core files, 0 FATAL ERRORs", which no verdict checks.
- **Reproduction:** a copy of the testcase creates `db28851_a/core.99999` right after the `renamedb` of Scenario A, with exit code 0. Run on the debug build of the PR head.
  - Expected: Scenario A is NOK.
  - Actual: `cbrd_28851-1 : OK  Scenario A: renamedb with -p temp volume`. The trace shows `Found core file(s)` and then `rm -f .../core.99999`.
- **Limit:** the bug of this issue ends `renamedb` with exit code 254, so the testcase does detect that bug.
- **Fix:** let the function return a failure when it finds a core file and set `ok_x=0`. Check the `.err` file of the utility for `FATAL ERROR` in the same place.

### TC-02 (P2): a NOK can carry no reason

- **Where:** lines 271-273 (volume files of Scenario C) and line 314 (`databases.txt` in Scenario D).
- **Rule:** `shell/rules/writing-rules.md`: "Pass `write_nok` the log file or a message that shows why the check failed."
- **Problem:** these checks set `ok_c=0` or `ok_d=0` and write nothing to the log that `write_nok` then copies. Scenario A does it correctly at lines 165 and 173.
- **Reproduction:** the same copy moves `ext_c/db28851_c2_x001` away after the `renamedb -i` of Scenario C.
  - Expected: the NOK names the missing volume.
  - Actual: the NOK is followed only by the traced `cd` and `cubrid renamedb -i` commands.
- **Fix:** write one line to the scenario log for each failed check.

### TC-03 (P2): the run-and-check sequence is copied five times

- **Where:** Scenarios A (from line 147), B (211), C (257), D (300) and F (392).
- **Rule:** `shell/rules/writing-rules.md`: "Put a multi-step sequence that the TC needs more than once into a shell function, and call that function each time."
- **Problem:** each scenario repeats the same steps: change directory, run the utility into a log, save the exit code, collect core files twice, and turn a nonzero code into a log line and `ok_x=0`. The fix for `TC-01` would otherwise be needed in five places.
- **Evidence:** source reading. This is a structure rule, so there is no failing run.
- **Fix:** one function that takes the scenario name, directory, log and command, and returns the result of the exit code and core file checks.

### E-01 (P3): after a failed rename of volume 0, moving the log back no longer makes the database start

- **Where:** [`log_page_buffer.c:11824-11826`](https://github.com/CUBRID/cubrid/blob/edd81fd1c4bbb3fae15219d3ac9654e0a0fe3906/src/transaction/log_page_buffer.c#L11824-L11826) and the failure branch at lines 11876-11881.
- **Trigger:** `cubrid renamedb -i <control file>` where the control file puts volume 0 on another filesystem. `rename(2)` fails with "Invalid cross-device link". The active log is already renamed and the old `_vinf` is already deleted.
- **Cause:** the volume header already holds the new name. On the base, the transaction abort restored the old name from the undo record. The PR drops that record. Without `_vinf`, `boot_mount ()` treats the name mismatch as a fatal error ([`boot_sr.c:1290-1302`](https://github.com/CUBRID/cubrid/blob/edd81fd1c4bbb3fae15219d3ac9654e0a0fe3906/src/transaction/boot_sr.c#L1290-L1302)).

| After the operator moves the log and key files back | Base | PR |
| --- | --- | --- |
| `cubrid checkdb -S z1` | Exit code 0 | Exit code 1: `Unable to interpret ".../z1" as a database.` |
| The same after writing `z1_vinf` by hand | Exit code 0 | Exit code 0; all rows are there; `spacedb` shows the new path |

- **Reach:** the PR side was also reproduced on a release build.
- **Why P3:** no data is lost, the database needs manual repair on both builds, and one more file repairs it. The PR also removes the opposite failure; see the kill before commit in [Safety facts](#safety-facts).
- **Optional fix:** in the branch that remounts the old file (line 11878), set the header name back to `from_volname`, also without logging.

### E-02 (P3): the new comment overstates what is synced

The comment says that the rename "flushes/syncs each volume header directly below". A system call trace of `renamedb` shows that each header is written before the file is renamed, but no volume file is synced at that point. All volume files are synced once at shutdown, before the process exits. A temporary-purpose volume also bypasses the double write buffer, so that final sync is its only one. The behavior is the same as on the base and is safe for a rename that completes. Suggested wording: "writes each volume header before its file is renamed; the volumes are synced at shutdown".

### TC-04 (P3): the description of Scenario E claims a check that does not exist

Line 18 says that Scenario E "verifies PGBUF_TEMP_LSA preservation". No verdict reads the LSA of the header page. The preservation itself is real: after the rename, the first 8 bytes of the temporary-purpose volume are `fe ff ff ff ff ff fe ff`, the temporary LSA. Say what the scenario does check: the server starts, a sort query runs, and `addvoldb -C` links a new volume.

## Safety facts

The dropped record held only the volume's own name, `db_creation` and `chkpt_lsa`. The links between volumes were already written without logging. Base and PR were compared on debug builds.

| Situation | Base | PR | Evidence |
| --- | --- | --- | --- |
| `renamedb`, one temporary-purpose volume | Assert, exit code 254, unusable under both names | Succeeds; `checkdb`, `spacedb` and row count pass | Run |
| `installdb`, one temporary-purpose volume | Assert, exit code 254 | Succeeds, same checks pass | Run |
| Killed after `databases.txt` is written, before the commit | Restart undoes the headers to the **old** names; if `_vinf` is then lost, the next start fails | Names stay correct; both starts work | Run with `gdb` and SIGKILL |
| Killed before volume 1 is renamed | Not usable under the old name | Same | Run |
| Rename fails at volume 1, operator repairs the files and `_vinf` | Works | Works; `spacedb` shows the new paths until a rename succeeds | Run |
| Rename fails at volume 0, operator moves only the log back | Starts | Does not start: `E-01` | Run |
| `_vinf` is missing after the rename (the CBRD-29160 path) | Not reachable with these volumes: assert | Rebuilt correctly from the links of four mixed volumes | Run |
| Restore a backup taken before the rename | Refused: the backup belongs to another database name | Same | Run |
| Incremental backup after the rename | The backup LSAs are cleared, so a full backup is required | Same | Source |
| HA, CDC, flashback | None of them reads `RVDK_CHANGE_CREATION` | Same | Source |
| Logs written by older builds | Recovery functions exist | Unchanged ([`recovery.c:76-79`](https://github.com/CUBRID/cubrid/blob/edd81fd1c4bbb3fae15219d3ac9654e0a0fe3906/src/transaction/recovery.c#L76-L79)) | Source |

Concurrency does not apply: the rename runs only in standalone mode.

## Verification

| Check | Build | Result |
| --- | --- | --- |
| `cbrd_28851` | PR head, debug | 6 of 6 OK |
| `cbrd_28851` | PR head, release (Clang 19) | 6 of 6 OK |
| `cbrd_28851` | Merge base, debug | Scenarios A to E NOK with 4 assert messages, F OK, as the description block says |
| `itrack_10005`, `installdb_10001` | PR head, debug | OK |
| `cbrd_28851` with the two mutations of `TC-01` and `TC-02` | PR head, debug | A stays OK, C is NOK without a reason |

The testcases ran with the native `cubrid-testkit` in containment. Each run used a build whose commit matched the pinned commit.

### Static check

`cubrid-static-check 286f64cb23 edd81fd1c4` ended with exit code 0 and analyzed the one changed file completely.

| Check | New |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code | 0 |
| Complexity | `logpb_rename_all_volumes_files`: CCN 48, unchanged; length 389 to 394 lines; no flag |

### Testcase rule check

```text
cubrid-tc-rules-check origin/tc/pr-9437 (cb25b30d03) vs origin/develop (merge-base a527022140)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

Judged by reading: the placement (`_06_issues/_26_2h` for a Correct Error issue), the single file for one issue, the quoted heredocs, the volume sizes, the abort paths, the cleanup order and the positive control follow the rulebook. The descriptions of Scenarios A to D and F match their checks. The testcase takes the bug path. It records no known wrong result.

## Coverage

| Area | Reviewer | Result |
| --- | --- | --- |
| Recovery, abort, crash points, restore, HA, CDC | Specialist 1 (Opus) and coordinator probes | Complete; `E-01` |
| C/C++ paths, page flush, sync, double write buffer | Specialist 2 (Sonnet) and coordinator probes | Complete; `E-02` |
| Shared question: is dropping the record safe on error, abort and crash? | Both specialists, independently | Both found one narrow case that is worse than the base and several that are better; the coordinator reproduced it as `E-01` |
| Interaction with CBRD-29160 | Both specialists and a coordinator probe | Safe |
| Testcase against the shell rulebook | Specialist 2 and coordinator | Complete; `TC-01` to `TC-04` |
| Concurrency | Coordinator | Not applicable: standalone mode only |

Limits:

- A real power loss was not tested. The sync order comes from a system call trace.
- `renamedb -E` was not run.
- The base side of `E-01` was run on a debug build only.
- The CI run of the PR was still pending and is not part of this verdict.
- The local CTP checkout was 22 commits behind its `develop`.

Dropped candidates: a lost header of the previous volume, a second path to the same assert, a new assert for a dirty page with an unchanged LSA, and a missed page in an incremental backup. Source reading or a run disproved each one. A possible NOK of Scenario C under a symlinked testcase path was not tested.

## Outside this PR

- A rename that fails halfway has no rollback on either build, and a control file for `-i` gets no cross-device check before the log is renamed.
- On the Clang 19 release build, the seed query of a probe, `insert into t select rownum, repeat('v',100) from db_attribute limit 200`, crashed `csql -S`. The query runs before any rename. [pr-context.md](pr-context.md) records a similar crash in `eb_add_str_leaf` (`src/query/expr_batch.c`). No local issue draft or report other than that file mentions it, so it probably needs its own issue.

## Budget

Bounded mode without a hard limit. Two specialists, no retries, one follow-up request each. The coordinator ran all builds, probes and testcases. Token use per agent was not measured.
