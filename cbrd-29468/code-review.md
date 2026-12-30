# Code review: CUBRID/cubrid#9654 (CBRD-29468)

> **Superseded.** This report covers head `fb60bcf2c6`. The review of the newer head is in [code-review-f9764a9682.md](code-review-f9764a9682.md).
>
> **Correction (2026-12-30).** This report says that the release run used a build of `bc2643d4d9`. That build identifies itself as `6d1faa4`, the commit before the fix. It passed the testcase and contains the new undo function, so it was built from a working tree with the fix, but its exact source was not confirmed. The newer reports have release runs of their pinned heads.

Goal: check that rolling back a heap creation now destroys the auxiliary files (OOS, internal LOB, multipage overflow) that the same transaction created for that heap.

**Result: the engine change is correct in every case we ran. One blocking finding is in the shell testcase: scenario 5 claims to test a reused heap, but it still passes when no heap is reused.**

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | `changes-required` (testcase only) |
| Confirmed findings | P2: 1 (blocking), P3: 4 |
| Follow-up review required | No. No material risk is open. The testcase fix needs only a check of its own change. |
| Head | `fb60bcf2c6971ba8b278545ce95ac34c6569645b` |
| Base and merge base | `a352115ccd24962720842bb8bbd7b80952689364` |
| Comparison | `git diff a352115ccd24962720842bb8bbd7b80952689364 fb60bcf2c6971ba8b278545ce95ac34c6569645b` |
| Patch SHA-256 | `a89637bd6705b7b9841b3761ea121b222796c17e92c88f432efdf4643f324ba0` |
| Testcase PRs | [cubrid-testcases-private-ex#6392](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6392) at `ccf6dd3e250f6677dbadc1e3eae813bb1d883a65`; [cubrid-testcases#5592](https://github.com/CUBRID/cubrid-testcases/pull/5592) has no change |
| Review date | 2026-12-30 (KST) |

**Prior round.** Attempt 1 at `bc2643d4d9ca7fa937f87aacac5f858cc8863dee` was superseded before it produced a verdict, so there are no earlier blocking findings to verify. The new head is a pure rebase: `git range-diff` shows the commits as equal, and both have patch-id `c84a49e1c83d30bdd586f0d9fdc2b1783a859ac3`. The six commits that the rebase adds do not change the code this PR depends on.

## Confirmed findings

### TC-1 (P2, blocking): shell scenario 5 passes when no heap is reused

- **Location:** [`cbrd_29468.sh` lines 266-301](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/ccf6dd3e250f6677dbadc1e3eae813bb1d883a65/shell/_06_issues/_26_2h/cbrd_29468/cases/cbrd_29468.sh#L266-L301).
- **Problem:** the scenario is labelled "CS reused mark-deleted heap rollback (d1 -> r4)", but nothing checks that `r4` got the heap of `d1`. The setup check `[ "$seed_rc" -eq 0 ]` cannot catch a failed statement either: `csql` returned 0 when its `CREATE TABLE` failed.
- **Rules broken** (`shell/rules/test-perspectives.md`):
  - "Put evidence that the TC reached the *bug path* into a *verdict*."
  - "Check that each setup step succeeded before the main check."
- **Why it matters:** in server mode, reuse is conditional. `file_tracker_item_reuse_heap ()` skips a dropped heap while vacuum still treats it as dropped for the oldest visible MVCCID, and creates a new file instead. The reused heap has its own undo order (`RVFL_TRACKER_HEAP_REUSE`), so a regression there could go unseen while the testcase stays green.

Reproduction: we ran the testcase through native `cubrid-testkit` on the PR's debug build, with one line changed each time.

| Change to the setup of `d1` | Expected | Actual |
|---|---|---|
| Column type `NO_SUCH_TYPE`, so `d1` is never created | NOK | 20/20 OK |
| `REUSE_OID` in place of `DONT_REUSE_OID`, so its heap cannot be reused | NOK | 20/20 OK |

The label is true today: with the headers printed, `d1` and `r4` had the same `File_id` (6528) in 6 of 6 runs (3 debug, 3 release). This is a missing check, not a wrong scenario.

**Suggested fix:** run `SHOW HEAP HEADER OF d1` before the drop and `SHOW HEAP HEADER OF r4` before the rollback, and make an equal, non-empty `Volume_id` and `File_id` a verdict. That also catches a failed setup.

### REC-1 (P3): running out of memory during restart undo can leave one orphan file

- **Location:** [`heap_file.c:7217`](https://github.com/CUBRID/cubrid/blob/fb60bcf2c6971ba8b278545ce95ac34c6569645b/src/storage/heap_file.c#L7217) together with the unchanged [`log_recovery.c:398`](https://github.com/CUBRID/cubrid/blob/fb60bcf2c6971ba8b278545ce95ac34c6569645b/src/transaction/log_recovery.c#L398).
- **Trigger:** a crash with an uncommitted heap that has two auxiliary files, then a failed allocation in the second `file_destroy ()` during restart.
- **Cause:** `log_rv_undo_record ()` ignores the return value of the undo function and still writes the compensation. The header VFIDs are already NULL by then, so nothing points to the second file.
- **Reproduced and replayed:** a failure injected with gdb left one LOB file (owner `*UNKNOWN-CLASS*`). The restart succeeded and `checkdb` returned 0.
- **Impact:** wasted space only. It is not a regression, because the file always leaked before this PR.
- **Not affected:** a rollback at runtime retries. The same failure injected there left no file.
- **Suggested fix:** treat a failed logical undo during restart as fatal, as `log_rv_restartable ()` does for lack of memory at runtime. This fits a separate issue.

### TC-2 (P3): the `diagdb` verdicts pass when `diagdb` fails

- **Location:** [`check_diagdb_and_checkdb ()`, lines 139-155](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/ccf6dd3e250f6677dbadc1e3eae813bb1d883a65/shell/_06_issues/_26_2h/cbrd_29468/cases/cbrd_29468.sh#L139-L155).
- **Problem:** the exit status is ignored, and an empty output counts as zero orphans. With `diagdb` pointed at a database that does not exist, the testcase still reported 20/20 OK. Scenario 10 relies on this check alone to find a leak.
- **Suggested fix:** check the exit status, and require a line that is always in the output, such as a `HEAP` file.

### DOC-1 (P3): comments no longer match the code

- [`file_manager.c:4346`](https://github.com/CUBRID/cubrid/blob/fb60bcf2c6971ba8b278545ce95ac34c6569645b/src/storage/file_manager.c#L4346) says that on the undo of a create "the file was never published". With this PR, the undo also destroys files that were already published in the heap header. The behavior is still safe, because vacuum is notified first and only the aborting transaction can reach the table.
- [`oos_file.cpp:2398`](https://github.com/CUBRID/cubrid/blob/fb60bcf2c6971ba8b278545ce95ac34c6569645b/src/storage/oos_file.cpp#L2398) lists the places that erase a reclaim entry. `file_destroy ()` now erases one too.

### UT-1 (P3): two gaps in the unit tests

- `CrashDuringUncommittedReusedHeapWithOosAndLobCleansUpAuxFiles` does not assert that the heap was reused. Standalone mode has no vacuum condition, so reuse does happen there.
- No test covers the overflow-file branch. SQL cannot create an overflow file for a user table in this version, so the branch is defensive. The recovery reviewer called the production creator from gdb, and the undo then destroyed all three files.

## Safety facts

Evidence levels: 3 is a complete source argument, 4 an executed probe, 5 a reproduction in the running database.

| Fact that makes the change safe | Evidence | Level |
|---|---|---|
| The undo runs after vacuum is notified and before the heap is destroyed or marked deleted again. | Record order in `heap_create_internal ()` (`heap_file.c:6525-6532`); server and standalone rollbacks | 5 |
| The header page is valid when the undo runs. | The record is logged after the creating system operation attaches. Drop and truncate only postpone their destroys. | 5 |
| A VFID in the header names a live file of this heap. | File creation and header update are one system operation. `heap_reuse ()` clears the old VFIDs before the record is logged. | 3 |
| A second crash inside the undo is safe. | 5 server crashes and 16 standalone crash points, all back to the baseline | 5 |
| A retry at runtime is safe. | The system operation is aborted, which restores the header. Sectors are released only by a postpone. | 5 |
| Vacuum does not use the files while they are destroyed. | The notification waits for the workers, and vacuum reaches the files only through the heap's VFID. | 3, plus stress |
| The vacuum log scan after a crash still finds the rolled-back heap. | With vacuum disabled and then enabled, the server logged `found dropped file 0\|6592 at lsa ...` for the rolled-back heap. | 5 |
| `oos_reclaim_forget_file ()` in `file_destroy ()` is safe. | The mutex is not taken recursively. A missing entry reads as unknown. | 3 |

**Shared question** (asked independently of both reviewers, Opus and Sonnet): can the undo run when the header page, or a file it names, is destroyed, not yet valid, or owned by someone else? Both found no such path.

**Compatibility.** An older binary cannot recover a log that holds record 152. The PR states this. Earlier additions of a recovery index also left the disk compatibility level unchanged.

## Checks run

All on the head's debug build unless noted.

| Check | Result |
|---|---|
| Build and install, `debug_gcc_unit` | Passed |
| `ctest`, all configured tests | 118/118 passed, including both new crash tests |
| Shell testcase, PR patch, debug and release (built at `bc2643d4d9`, same patch) | 20/20 OK each |
| Shell testcase, before the fix (`6d1faa4905`, debug) | 9 NOK, 11 OK, so it catches the bug |
| Rollback after drop, truncate, partitions, rename with CTAS, TDE, savepoint with DML | No files left. The same steps left 17 orphan files on `6d1faa4905`. |
| Server killed inside the first or second destroy, with and without a checkpoint, then killed again | 5/5 recovered with no files left; `checkdb` clean |
| Stress: 6 sessions creating, changing and rolling back tables for 90 seconds with vacuum running | 1268 iterations, no error, every committed value read back correctly, no orphan files |
| Same stress with 3 server kills | Recovered each time; `checkdb` clean |

### Static analysis

`cubrid-static-check a352115ccd24962720842bb8bbd7b80952689364 fb60bcf2c6971ba8b278545ce95ac34c6569645b` exited 0, with every file analyzed.

| Check | New |
|---|---|
| cppcheck | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code (PMD CPD) | 0 |
| Function complexity (lizard) | 0 flagged |

The complexity entries need no action: `heap_create_internal` CCN 21, 231 to 237 lines; `heap_rv_undo_create_aux_files` new, CCN 10, 86 lines; `oos_bestspace_drop_file` CCN 2, 9 to 10 lines.

### Testcase rulebook check

`cubrid-tc-rules-check --repo <checkout> --pr 9654 --base origin/develop --fetch`, private repository:

```text
cubrid-tc-rules-check origin/tc/pr-9654 (ccf6dd3e25) vs origin/develop (merge-base b7dc14564f)
commit ccf6dd3e25 [warning] rule=shell/AGENTS.md#the-pr commit-subject: 'Add shell testcase for rolled-back table OOS and LOB file cleanup (cbrd_29468)' does not start with `Add|Stabilize|Revise|Extend|Refactor|Fix testcase for`; use that form for the next commit (do not rewrite pushed history)
shell/_06_issues/_26_2h/cbrd_29468/cases/cbrd_29468.sh:175 [warning] rule=shell/rules/writing-rules.md#environment shell-db-volume-size: pass `--db-volume-size=20M --log-volume-size=20M` to `cubrid_createdb` unless testing larger sizes
PASS: 0 error(s), 2 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

Public repository:

```text
cubrid-tc-rules-check origin/tc/pr-9654 (1964f2f4f3) vs origin/develop (merge-base ed935a3a5a)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

Both warnings are false positives. The rulebook asks for `Add shell testcase for ...`, which the commit uses, and line 175 does pass both 20M options.

Judged by hand: placement (`_06_issues/_26_2h`, a Correct Error issue), one testcase with SQL in heredocs, quoted delimiters, waits, abort paths and cleanup follow the rulebook. Labels match what each scenario does, except for the unproven reuse in scenario 5 (TC-1). There is no answer file and no known wrong result.

## Coverage

| Path or invariant | Reviewer | Result |
|---|---|---|
| `heap_file.c`: `heap_create_internal ()`, `heap_rv_undo_create_aux_files ()` | Recovery (Opus), Storage and systems (Sonnet) | Complete |
| `heap_file.h`, `recovery.c`, `recovery.h` | Recovery | Complete |
| `oos_file.cpp`: `oos_bestspace_drop_file ()` | Storage and systems | Complete |
| `test_oos_sql_crash_recovery.cpp` | Storage and systems | Complete |
| `cbrd_29468.sh` | Storage and systems, coordinator | Complete |
| HA, CDC and other log readers of index 152 | Recovery | Source only |

**Limits**

- No HA pair was run. From source, `log_applier.c`, CDC and flashback ignore recovery indexes they do not name.
- Two-phase commit was checked in source only.
- The new unit tests were not run without the fix. That they would fail there is a source argument; the shell testcase does fail without it.
- The release run used a build of the pre-rebase head, which has the same patch. The control build is the earlier merge base.
- The result of the PR's own CI run is not part of this review.

**Dropped candidates.** Recovery reviewer, 3: a sector leak caused by the probe's own forced flush, a leftover file that belongs to a system heap, and a log scan confused by the new record. Storage reviewer, 5: an older undo image hiding a VFID, a double destroy after drop and rollback, a skipped record inside a committed system operation, stale state after a savepoint, and record alignment. All eight were disproved.

## Budget

Bounded mode; no hard cap was enforced. Two reviewers ran once each, for about 17 and 15 minutes. One reported about 70 tool calls against a target of 60. Coordinator usage was not measured separately.
