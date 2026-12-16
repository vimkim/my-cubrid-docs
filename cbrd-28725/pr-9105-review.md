# Code review: CUBRID/cubrid#9105 and its testcases (CBRD-28725)

Review goal: check the engine fix [CUBRID/cubrid#9105](https://github.com/CUBRID/cubrid/pull/9105) and its testcases [cubrid-testcases#4916](https://github.com/CUBRID/cubrid-testcases/pull/4916) (SQL) and [cubrid-testcases-private-ex#5660](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5660) (shell) for [CBRD-28725](https://jira.cubrid.org/browse/CBRD-28725). This is the first review of these PRs. Review date: 2026-12-16 (Asia/Seoul).

**Result: the engine fix works and has no blocking defect. Both testcases need a change, because `develop` renamed the type they test.**

- **Engine:** the fix works on its own base and on current `develop`. One small change is needed before merge: the last commit fails the required `cppcheck` check (`C1`, `P3`).
- **Both testcases:** [CBRD-26929](https://jira.cubrid.org/browse/CBRD-26929) ([#8884](https://github.com/CUBRID/cubrid/pull/8884)) was merged on 2026-12-16 at 15:17 KST. `BLOB` values are now stored inside the database, and the type that uses an external file is called `BFILE`. The testcases still create `BLOB` columns.
  - The shell testcase fails on current `develop`, with or without the fix (`T1`, `P2`).
  - The SQL testcase passes on current `develop` even without the fix, so it no longer detects the bug (`T2`, `P2`).
- **Outside these PRs:** a rollback can still lose a LOB file that the undone statement moved or renamed (`S1`). The base has the same defect.

## Verdict and follow-up

| Item | Engine #9105 | SQL TC #4916 | Shell TC #5660 |
|---|---|---|---|
| Verdict | `no-confirmed-findings` (no `P0`-`P2`) | `changes-required` | `changes-required` |
| Blocking (`P0`-`P2`) | 0 | 1 (`T2`) | 1 (`T1`) |
| Non-blocking (`P3`) | 2 (`C1`, `C2`) | 1 (`T3`) | 0 |
| Follow-up review required | no | yes, after the `BFILE` change | yes, after the `BFILE` change |
| Formal GitHub review | `APPROVE` | `REQUEST_CHANGES` | `REQUEST_CHANGES` |

The approval of #9105 covers the code only. `C1` still has to be fixed before GitHub allows the merge.

## Pinned identity

| PR | Merge base | Reviewed head |
|---|---|---|
| CUBRID/cubrid#9105 | `b0188452367a8a32d2b1973debd14d81dc4ff249` (also the PR base) | `ef1e9f30256bcf9999ea48ef6b6ca3e3dfe647a8` |
| CUBRID/cubrid-testcases#4916 | `9e60f236efd480ce8d03faa4bf53647ae7c455cb` | `e5f399ade9a1032d6fac94cf81d6154a17c1bef6` |
| CUBRID/cubrid-testcases-private-ex#5660 | `988cf812126763f645d9710555dc14028e6d80f6` | `eab4f4c3960c9e47d87a0b132eed13e84a478ff7` |

- Engine patch: `git diff b0188452367a ef1e9f30256b`, 6 files, `+132 / -10`, SHA-256 `1557347769d34db43ebf42c6c8f03d009fa8c89f651e41eea61386461f0b5d8e`.
- Current `develop` in this report means `075eb7beb7b5dcd783d8fe1c84b5d7bac547896b`. It contains #8884 (`c1d6e687bf66db5d0185b9a7010f6c07a8ade843`).
- "develop + fix" is a local test merge of that commit and the PR head. Git merged them without a conflict.

## What the fix does

Each transaction keeps a list of the LOB files it created or deleted, with a stack of states for each file. The commit uses that list to delete files. Before the fix, a rollback to a savepoint restored a deleted row but left its file marked as deleted, so the commit removed the file of a live row.

The PR changes four things:

1. A partial rollback forgets a deletion that was made after the savepoint.
2. When a transaction binds a deleted LOB to a row again, the deletion stays in the stack below the new state. A later rollback can then return to it.
3. A full rollback always keeps a file that existed before the transaction.
4. Before a server statement starts, the server writes an empty log record (`LOG_DUMMY_GENERIC`) if the statement would otherwise start at the same log position as an earlier LOB state. Without it, a failing statement also undid the LOB state of the statement before it.

## Confirmed findings

### T1 (`P2`, shell TC #5660): the testcase fails on current `develop`

**Location:** [`LobRebind28725.java:40-41`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/eab4f4c3960c9e47d87a0b132eed13e84a478ff7/shell/_06_issues/_26_2h/cbrd_28725/cases/LobRebind28725.java#L40-L41) creates a `blob` column and fills it with `char_to_blob`.

**What happens.** `BLOB` values no longer have a file in the LOB directory. Cases 3, 4, 5, 6, 7 and 9 expect one file there and find none. The row values are correct.

```text
cbrd_28725-3 : NOK
case 3 rows: 1=hello
rc=0 files=0 (expected rows: 1=hello, files 1)
```

This output is from the PR's own CI run ([run 49735246229](https://github.com/CUBRID/cubrid/actions/runs/49735246229), shell shard 07), which tested the PR merged with `develop` at `c1d6e687bf`. I got the same six failures locally on current `develop`, with and without the fix.

**Impact.** `gha-ci: test_shell` is a required check. If this testcase is merged as it is, it fails for every engine PR that is tested with it.

**Fix.** Use `b bfile` and `char_to_bfile` in those two lines. `getBlob` and `setBlob` can stay: they work on a `BFILE` column with the JDBC driver 11.4.0.0105 that the CI build ships. With only those two lines changed, the testcase does its job again:

| Engine | Submitted (`BLOB`) | With `BFILE` |
|---|---|---|
| PR base `b018845236` | fails cases 1 and 8, as intended | not applicable |
| PR head `ef1e9f3025` | passes 9/9 | not applicable |
| Current `develop` | fails cases 3-7 and 9 | fails cases 1 and 8, as intended |
| Current `develop` + fix | **fails cases 3-7 and 9** | passes 9/9 |

### T2 (`P2`, SQL TC #4916): the testcase no longer detects the bug

**Location:** [`cbrd_28725.sql:32-33`](https://github.com/CUBRID/cubrid-testcases/blob/e5f399ade9a1032d6fac94cf81d6154a17c1bef6/sql/_13_issues/_26_2h/cases/cbrd_28725.sql#L32-L33) and every later use of `blob`, `bit_to_blob` and `blob_to_bit`.

**What happens.** The testcase passes in CI, but only because `BLOB` no longer uses the code that the PR fixes. It also passes on current `develop` without the fix.

| Engine | Submitted (`BLOB`) | With `BFILE` |
|---|---|---|
| PR base `b018845236` | fails, 10 reads return `Error:-1020` | not applicable |
| PR head `ef1e9f3025` | passes | not applicable |
| Current `develop` | **passes without the fix** | fails, 10 reads report a missing external file |
| Current `develop` + fix | passes | passes |

**Impact.** If someone breaks this fix later, no SQL testcase reports it.

**Fix.** Replace `b blob` with `b bfile`, `bit_to_blob` with `bit_to_bfile`, and `blob_to_bit` with `bfile_to_bit`. In the answer file, the column header becomes `bfile_to_bit(b)`. I tested exactly this change.

### C1 (`P3`, engine #9105): the new function fails the required `cppcheck` check

**Location:** [`transaction_transient.cpp:515-518`](https://github.com/CUBRID/cubrid/blob/ef1e9f30256bcf9999ea48ef6b6ca3e3dfe647a8/src/transaction/transaction_transient.cpp#L515-L518) in `tx_lob_locator_separate_sysop`.

```text
src/transaction/transaction_transient.cpp:518:3: error: Uninitialized variables: tdes.tran_index, tdes.isloose_end, ...
```

**What happens.** The code is correct: `tdes` is assigned before it is used. `cppcheck` 2.13.0 misreads the `LOG_FIND_TDES` macro and reports an error. The six earlier commits of the PR passed this check; `ef1e9f3025` is the first that fails.

**Impact.** There is no runtime effect. `cppcheck` is a required check on `develop`, so the PR cannot be merged normally until it passes.

**Fix.** Set the variable where it is declared:

```cpp
  LOG_TDES *tdes = LOG_FIND_TDES (LOG_FIND_THREAD_TRAN_INDEX (thread_p));
  const LOG_LSA *last_lsa;
```

I ran `cppcheck` 2.13.0 with the options from `check.yml` on this file:

| Version of the file | Errors |
|---|---|
| PR base | 0 |
| PR head | 1 |
| With the change above | 0 |
| `LOG_TDES *tdes = NULL;`, assignment unchanged | 0 |
| A separate `tran_index` variable, as other functions in the file do | 1 (a different error) |

### C2 (`P3`, engine #9105): memory grows when one LOB is deleted and inserted repeatedly

**Location:** [`xtx_change_state_of_locator`](https://github.com/CUBRID/cubrid/blob/ef1e9f30256bcf9999ea48ef6b6ca3e3dfe647a8/src/transaction/transaction_transient.cpp#L258).

**What happens.** A client can read a LOB and then repeat "delete the row, insert the same LOB again" in one transaction. Each repetition now adds states to the stack, and they stay until the transaction ends. The base dropped them.

| 5,000 repetitions in one transaction | Server memory (RSS) | Time per 1,000 repetitions |
|---|---|---|
| Base | 349,004 to 350,284 kB | 1.1 to 1.3 s |
| PR head | 352,140 to 387,340 kB (about 7 kB each) | 1.6 s at first, 3.0 s at the end |

This use is unusual, and the memory is freed at the end of the transaction. No change is needed for this PR.

### T3 (`P3`, SQL TC #4916): small gaps in the testcase

- Case 4 expects `Error:-975`. That code comes from the `ha_mode=yes` setting of the CTP SQL configuration; plain `csql` reports a unique violation. A short comment would help a reader who runs the file by hand.
- Case 8 checks that the deleted row is gone, but it cannot see whether its file was left behind. The shell testcase counts files.

## Defect outside these PRs

### S1: a rollback does not restore the name of a moved or renamed LOB file

This defect also exists in the PR base and on current `develop`, so it does not count against #9105. A user sees the same symptom: after a rollback and a commit, the LOB of a live row cannot be read.

```sql
-- autocommit off; use BFILE, BIT_TO_BFILE and BFILE_TO_BIT on current develop
CREATE TABLE t (id INT PRIMARY KEY, b BLOB);
INSERT INTO t VALUES (1, BIT_TO_BLOB (X'4141'));
COMMIT;
INSERT INTO t SELECT 2, b FROM t WHERE id = 1;
SAVEPOINT s1;
UPDATE t SET b = b WHERE id = 2;
ROLLBACK TO SAVEPOINT s1;
COMMIT;
SELECT id, BLOB_TO_BIT (b) FROM t WHERE id = 2;   -- External file "..." was not found
```

- **Other forms that fail:** a failing `UPDATE t SET id = 1, b = b WHERE id = 2` without a savepoint, and tables with INSERT and UPDATE triggers.
- **Reproduced on:** the PR base, the PR head, and current `develop` with `BFILE`, with and without the fix. The trigger form was run only on the PR base and head.
- **Cause:** `UPDATE ... SET b = b` moves the file to a new directory with a new name. The rollback calls [`es_rename_file`](https://github.com/CUBRID/cubrid/blob/ef1e9f30256bcf9999ea48ef6b6ca3e3dfe647a8/src/transaction/transaction_transient.cpp#L586-L594) with only the table-name part of the old path and ignores the result. The old path does not come back.
- **Existing issue:** a JIRA search found none. [CBRD-27892](https://jira.cubrid.org/browse/CBRD-27892) is about LOB files that are lost at a server restart, which is a different cause.
- **Recommendation:** handle it in a separate issue.

## Points the review was asked to check

| Question | Result | Evidence |
|---|---|---|
| Nested savepoints, statement rollback, full rollback, commit | Correct | Source review by two reviewers, randomized test, both testcases |
| When files are deleted | Unchanged by the PR. A commit deletes files before it writes the commit record | Source review; `log_manager.c` is not changed |
| Crash between file deletion and the end of the transaction | Unchanged. The committed LOB is lost, on base and head. [CBRD-27964](https://jira.cubrid.org/browse/CBRD-27964) already covers this | Server killed at that point with a debugger, then restarted, on both builds |
| HA replication, CDC, flashback, recovery, vacuum | They ignore the new empty log record. The log applier has no LOB list | Source review only; no HA setup was run |

## Verification

All builds are `debug_gcc`.

| Check | PR head | PR base |
|---|---|---|
| Randomized JDBC test (inserts, updates, deletes, LOB reuse, savepoints, failing statements), outside the `S1` pattern | 2,800 transactions: 0 lost, 0 leaked | 800 transactions: 107 lost, 65 leaked |
| Same test, with triggers and the `S1` pattern allowed | 1,000 transactions: 11 lost, 12 leaked | 400 transactions: 93 lost, 72 leaked |
| SQL TC with `csql -S` (standalone mode) | 0 missing files | 10 missing files |
| LOB created as the first action of a transaction, then a failing statement, then the LOB is inserted | Value kept | Value lost |
| Trigger case from the earlier review thread on #9105 | Both LOBs kept | Both LOBs lost |
| `cubrid-static-check` (cppcheck 2.22.0, clang-tidy, duplicates) | No new finding; two functions became more complex | - |
| Testcase rule check | 0 errors in both testcases | - |

On the PR head, the files leaked in seeds 11 and 12 of the second test all have the repeated table name that `S1` produces. I did not trace the individual losses of seeds 1 and 2.

**Other CI failures of the PR** ([run 49735246229](https://github.com/CUBRID/cubrid/actions/runs/49735246229)) are not caused by it:

- `test_sql_by_cci`: 57 failures. CI runs of #9222 and #9040 have exactly the same list. This suite is not a required check.
- `cbrd_27923.sh` in `test_shell`: it also fails in those two runs.

**Not checked:** an HA setup, OWFS storage, a release build, the existing LOB testcases run locally, and the randomized test on current `develop`. A few statements per randomized run on the head failed with errors that I did not trace (0 to 5 per run). They caused no lost or leaked file.

## Open observation

The new empty log record is written only when the log position equals that of the *current* savepoint or system operation. A LOB state made by an operation that ended without any log record could still share a position with the next statement. Neither reviewer found a sequence where this gives a wrong result. Comparing with the highest position in the list would close the gap.

## Coverage

| Scope | Reviewer | Result |
|---|---|---|
| `transaction_transient.cpp`, `.hpp`: state changes and cleanup | State reviewer, coordinator | No introduced defect; `C2`, `S1` |
| `tx_lob_locator_separate_sysop`, `transaction_sr.c` | Both reviewers, coordinator | Correct; `C1`, open observation |
| `elo.c`, `lob_locator.hpp`, `external-storage-lob.md` | State reviewer, coordinator | No defect |
| Commit and abort order, crash, log readers, HA | Log reviewer, coordinator | No introduced defect |
| SQL TC #4916, shell TC #5660 | Log reviewer, coordinator | `T1`, `T2`, `T3` |
| Merge with current `develop` | Coordinator | No conflict. Near the PR's code, `develop` only renamed types and changed log formats |

Two reviewers were used, because the engine change is small and centers on one data structure: a state and concurrency reviewer (Opus) and a log, recovery and HA reviewer (Sonnet). Both read the source only. The coordinator ran every build and test. The log reviewer covered loaddb, triggers and PL only partly; the trigger paths were tested at runtime.

Dropped candidates:

- **A re-evaluated DELETE leaves a deletion mark:** rejected, because a DELETE on a table with LOB columns locks its rows when it selects them.
- **The new record could reach a read-only server:** rejected, because only requests that modify data write it.

Budget: no hard cap was enforced. Measured use was 118,649 tokens for the state reviewer and 85,339 for the log reviewer. Coordinator use was not measured.
