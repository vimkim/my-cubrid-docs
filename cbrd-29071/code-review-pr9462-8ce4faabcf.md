# Code review: CUBRID PR #9462 at `8ce4faabcf` (CBRD-29071)

**Question:** after a partial rollback, does [PR #9462](https://github.com/CUBRID/cubrid/pull/9462) put a moved external LOB file (`BFILE`, `CFILE`) back at exactly the path that the restored row holds, without losing or leaking a file?

**Answer:** yes, within the inspected scope. On the pinned head, every rollback probe reads the right values, and the files on disk match the row locators one to one. The issue repro and half of the same scenarios fail on a build without the change. No blocking defect was found. Two P3 notes remain, and one older data-loss path next to this fix deserves its own issue.

| Field | Value |
| --- | --- |
| Verdict | `no-confirmed-findings` for blocking severities: P0 0, P1 0, P2 0, P3 2 |
| Follow-up review required | No |
| Head | `8ce4faabcf3e935ad1e3ac8f2eaa98561ad0a6cc` |
| Base and merge base | `d3d26599d0d4af7639a828539df5a46aab2f1f14` (`develop`) |
| Comparison | `git diff d3d26599d0d4af7639a828539df5a46aab2f1f14 8ce4faabcf3e935ad1e3ac8f2eaa98561ad0a6cc`, 6 files, +82/-30, SHA-256 `e2e18fb72ef39605c1fc75831a6f1f4ebb8d0083d39c915cb0143e8832029569` |
| Testcase PR | [CUBRID/cubrid-testcases#5366](https://github.com/CUBRID/cubrid-testcases/pull/5366) at `7ad6b07b32f04443bfe561652c678f06898a2a31`. The private-ex TC PR #6126 has no change |
| Review date | 2026-12-23 (Asia/Seoul), attempt 1 |
| Author | `vimkim`. The reviewing account is the same, so no formal GitHub review is submitted |

## What the change does

When a transaction updates a row that it inserted itself, the engine moves the LOB file to a new name instead of copying it. The transaction's locator tree remembers the earlier names. On a partial rollback, `tx_lob_locator_clear ()` walks those names from newest to oldest.

Before the change, it passed only the table-name part of the earlier path to `es_rename_file ()`, which built a different name. Now it passes the whole earlier path to the new `es_move_file ()`. If the move fails, the tree keeps the name that the file still has, and the rollback goes on.

## Findings

### N-1 (P3, comment and PR text): the file is deleted later only if the same transaction deletes the row

- **Location:** [`transaction_transient.cpp:483-484`](https://github.com/CUBRID/cubrid/blob/8ce4faabcf3e935ad1e3ac8f2eaa98561ad0a6cc/src/transaction/transaction_transient.cpp#L483-L484), "so that a later deletion finds the file". The PR body says the same.
- **Problem:** the remembered name lives in the transaction's tree, which is freed at commit. After a failed move and a commit, a later `DELETE` looks for the old path, and the file stays on disk.
- **Evidence:** the previous directory was made read-only before `ROLLBACK TO SAVEPOINT`.

| `DELETE` runs in | Pinned head | Without the change |
| --- | --- | --- |
| the same transaction | the file is deleted | the file is deleted |
| the next transaction | the file is left on disk | the file is left on disk |

- **Impact:** wording only. The behavior is no worse than before, and the failure needs a file system error.
- **Suggested fix:** say "so that this transaction's delete, commit or abort acts on the file".

### N-2 (P3, cleanup): `lob_locator_is_valid ()` has no caller left

- **Location:** [`lob_locator.cpp:39`](https://github.com/CUBRID/cubrid/blob/8ce4faabcf3e935ad1e3ac8f2eaa98561ad0a6cc/src/object/lob_locator.cpp#L39), declared in `lob_locator.hpp:69`.
- **Problem:** the change removed its last use, an assert. `lob_locator_meta ()` is now called only from it.
- **Suggested fix:** remove both functions, or leave them for a separate cleanup.

## Older defects next to this change

These fail the same way with and without the change, so they do not count against this PR.

### PRE-1: rolling back `ADD COLUMN` deletes a LOB that was moved into the new column

```sql
;autocommit off
CREATE TABLE t (id INT PRIMARY KEY, b BFILE);
INSERT INTO t VALUES (1, BIT_TO_BFILE (X'4141'));
COMMIT;
INSERT INTO t SELECT 2, b FROM t WHERE id = 1;
SAVEPOINT s1;
ALTER TABLE t ADD COLUMN c BFILE;
UPDATE t SET c = b, b = NULL WHERE id = 2;
ROLLBACK TO SAVEPOINT s1;
COMMIT;
SELECT id, BFILE_TO_BIT (b) FROM t WHERE id = 2;
```

- **Expected:** `X'4141'`. **Actual on both builds:** `External file "..." was not found.`, and the file is gone from the disk.
- **Cause:** `log_abort_partial ()` runs the undo first ([`log_manager.c:6387`](https://github.com/CUBRID/cubrid/blob/8ce4faabcf3e935ad1e3ac8f2eaa98561ad0a6cc/src/transaction/log_manager.c#L6387)). The undo of `ADD COLUMN` removes the new column's directory together with the moved file. `tx_lob_locator_clear ()` runs after it (`:6392`) and finds nothing to move back.
- **Relation to known issues:** CBRD-29061 removes the directory of the wrong column. Here the directory is the right one, but it holds a file that must go back. A fix of CBRD-29061 by attribute ID would not cover this case.
- **Suggestion:** file a separate issue.

### Known issues that the probes also met

- **CBRD-28725:** `UPDATE b = b`, `SAVEPOINT`, `UPDATE b = NULL`, rollback, commit deletes the file on both builds. PR #9105 handles it.
- **CBRD-27892:** in a table with an `INSERT` trigger, the file stays in the temporary `ces_NNN` directory and disappears at shutdown. A plain `INSERT` without any rollback shows it on both builds. After this change, a rolled-back `UPDATE` in such a table correctly returns the file to that directory, so it is exposed to the same defect.

## Verification

"Pinned head" is a debug build made for this review from the clean pinned worktree. "Without the change" is an existing debug build of `5d86d4e3a3`, a `develop` commit that lacks the change. It differs from the base by one commit (CBRD-26787), which changes `DEFAULT` expressions.

| Check | Pinned head | Without the change |
| --- | --- | --- |
| Issue repro, standalone | the value is read | `External file ... was not found` |
| 8 rollback scenarios (below), standalone and client-server | all values right, no file error | A, B, G and H print `was not found` |
| Files on disk after the scenarios | 11 files, the 11 row locators | 11 files, 7 of them under names that no row holds |
| New TC `cbrd_29071.sql`, native `cubrid-testkit` | 1 of 1 passed | failed, 7 reads print `Error:-1020` across all 6 cases |
| Forced failure of the move | the rollback goes on | the rollback goes on |
| Debug build, GCC | exit 0, no warning in the changed files | not applicable |
| `cubrid-static-check` | exit 0, see below | not applicable |

The eight scenarios are:

- A: two LOB columns swapped several times after a savepoint.
- B: update, inner savepoint, delete, rollback to the outer savepoint.
- C: rollback and update repeated, then commit and delete.
- D: rollback, then delete in the same transaction.
- E: rollback to a savepoint, then abort of the transaction.
- F: insert and update both after the savepoint.
- G: a trigger table with nested savepoints and a failing update.
- H: a two-row update that fails on the second row.

In client-server mode, two more files remained right after the run on both builds. They belong to the row deleted in scenario D, whose files vacuum removes. After `cubrid vacuumdb -S`, 11 files were left.

### Static analysis

`cubrid-static-check d3d26599d0d4af7639a828539df5a46aab2f1f14 8ce4faabcf3e935ad1e3ac8f2eaa98561ad0a6cc` exited 0 and analyzed all 5 changed C/C++ files.

| Check | New |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code (100+ tokens) | 0 |
| Function complexity flags | 0 (`tx_lob_locator_clear` 18 to 19, `es_move_file` new 5, `xes_posix_move_file` new 2) |

### Testcase PR against the rulebook

```text
cubrid-tc-rules-check origin/tc/pr-9462 (7ad6b07b32) vs origin/develop (merge-base 3381560207)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

| Rule that needs judgment | Result |
| --- | --- |
| Labels and `Coverage:` lines match the queries and the answer | Yes, for all 6 cases. Cases 2 and 5 say that the `UPDATE` prints an error, and the answer has `Error:-975` |
| The TC takes the bug path | Yes. Every case fails without the change |
| Placement | `sql/_13_issues/_26_2h` is right for a Correct Error issue written in December 2026 |
| File split | One file for one issue, with one shared setup |
| Premises in comments | The two premises, that `INSERT ... SELECT` copies the files and that a trigger moves the `UPDATE` to the client, are stated |
| Known wrong results | None in the answer file |
| Order, cleanup, stable output | Every multi-row `SELECT` has `ORDER BY`. No path is printed. Tables are dropped and autocommit is restored |

The TC does not cover the branch where the move fails, because SQL cannot cause a file system error. This review covered that branch by hand.

## Safety facts

| Fact | Evidence |
| --- | --- |
| The move cannot replace another live file: the destination is an earlier name of the same file, and names hold a microsecond time and a random suffix | Source argument by both reviewers. Probes found no lost file |
| Nested states are undone newest first, so each move starts from the current name | Source argument by both reviewers, scenarios A, B, G, and Case 3 of the TC |
| Only one tree entry moves a given file, so the order of the entries does not matter | Source argument by both reviewers, scenarios A and H |
| The destination directory still exists: `DROP` and `TRUNCATE` remove directories at commit | Source argument. The undo of `ADD COLUMN` is the exception (PRE-1) |
| Vacuum gets the restored name | Scenario D in client-server mode |
| No other transaction reads the file during the move, because the row is not committed yet | Source argument |
| A crash before commit also undoes the `INSERT`. At most one unreferenced file is left, as before | Source argument, not tested |

HA is not affected: the patch changes no log record, replication item, or locator text.

OwFS storage is rejected by `es_move_file ()`. No build file defines `CUBRID_OWFS`, and the server's LOB path supports only POSIX storage.

## Coverage

| Path | Reviewer | Result |
| --- | --- | --- |
| `src/transaction/transaction_transient.cpp` | Recovery, concurrency, and HA (Opus) | Complete. N-1 |
| `src/storage/es.c`, `es.h`, `es_posix.c`, `es_posix.h` | Systems and storage (Sonnet) | Complete. N-2 |
| `src/storage/docs/external-storage-lob.md` | Systems and storage (Sonnet) | Complete. Each changed statement matches the code |
| `cbrd_29071.sql`, `cbrd_29071.answer` | Coordinator | Complete |

Both reviewers answered the same question independently: can the exact move lose a file, act on the wrong entry, or leave the tree inconsistent? Both answered no, and both found PRE-1. The coordinator ran every runtime check. The reviewers read source only.

### Limits

- The CI of the pinned head was still running when this report was written. `test_sql_by_cci` is the only run of the TC through CCI, because it was not run locally.
- This review made no release build. The PR's CI builds one.
- Crash recovery, Windows, and a rename lost by an operating system crash were not tested.
- One reviewer noted an older case, also described in PR #9105, where two savepoint boundaries share one LSA. It was not reproduced, and this change does not touch it.

### Budget

Bounded mode with no hard cap: two reviewers with a target of about 40 tool calls each (27 and 33 used, about 218,000 and 185,000 tokens), and no retry. The coordinator's usage was not measured.
