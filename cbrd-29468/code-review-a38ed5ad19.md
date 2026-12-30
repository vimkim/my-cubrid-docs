# Code review: CUBRID/cubrid#9654 at `a38ed5ad19` (CBRD-29468)

> **Superseded.** The review of the newer head is in [code-review-f9764a9682.md](code-review-f9764a9682.md).

Goal: check that the new head fixes the blocking finding of the [previous review](code-review.md), and that it adds no regression.

**Result: no blocking finding is left. Shell scenario 5 now fails when the reuse check is skipped, and the new unit tests fail without the fix. Three minor items (P3) remain.**

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` (nothing blocking) |
| Confirmed findings | P0-P2: 0, P3: 3 |
| Follow-up review required | No |
| Head | `a38ed5ad196892ec613d24661f4ae9596e534006` |
| Base and merge base | `a352115ccd24962720842bb8bbd7b80952689364` |
| Previously reviewed head | `fb60bcf2c6971ba8b278545ce95ac34c6569645b` |
| Comparison | `git diff a352115ccd24962720842bb8bbd7b80952689364 a38ed5ad196892ec613d24661f4ae9596e534006` |
| Patch SHA-256 | `906e818ee01a6e5af130f3b9bf96fe8e8642e607ac42856a5a26129c7fe4a6df` |
| Testcase PRs | [cubrid-testcases-private-ex#6392](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6392) at `3a124ca12a3dab9e07abc22298e0899b8b47c87e`; [cubrid-testcases#5592](https://github.com/CUBRID/cubrid-testcases/pull/5592) has no change |
| Review date | 2026-12-30 (KST) |

`develop` has moved two commits past the merge base, to `8b2422b25c`. They change `compressor.hpp`, `error_manager` and `network_sr.c`, none of which this PR touches.

## What changed since the previous review

- **Engine:** comments only, in `file_manager.c` and `oos_file.cpp`. `heap_file.c`, `heap_file.h`, `recovery.c` and `recovery.h` are the same files as before, and the other two are identical once comments are removed. The engine conclusions of the previous review therefore still apply.
- **Unit tests:** both crash tests now also create an overflow file, check whether the heap was reused, and compare the number of heap files.
- **Shell testcase:** scenario 5 compares the heap of `d1` with the heap of `r4`, checks each setup step, and the `diagdb` checks look at the exit status.

## Status of the previous findings

| ID | Before | Now | Evidence |
|---|---|---|---|
| TC-1: scenario 5 passes when no heap is reused | P2, blocking | **Fixed**, with a P3 remainder (TC-1-R) | Mutations below |
| TC-2: `diagdb` checks pass when `diagdb` fails | P3 | **Fixed** | Both `diagdb` verdicts are NOK when `diagdb` fails |
| UT-1: reuse and overflow file not tested | P3 | **Fixed** | Both tests fail without the fix |
| DOC-1: comments do not match the code | P3 | One of two fixed | See below |
| REC-1: out of memory during restart undo | P3 | Unchanged, same code | See the previous report |

We repeated the earlier mutations on the new testcase through native `cubrid-testkit`, and added one that prevents reuse directly:

| Change to the testcase | Expected | Before | Now |
|---|---|---|---|
| `d1` has a wrong column type and is never created | NOK | 20/20 OK | NOK, stops at the setup check |
| `r4` is `REUSE_OID`, so it cannot take the heap of `d1` | NOK | not run | NOK (`0:6528` against `0:6592`) |
| `diagdb` reads a database that does not exist | NOK | 20/20 OK | NOK, both checks |
| `d1` is `REUSE_OID`, so its file is freed at the drop | NOK | 20/20 OK | 21/21 OK (TC-1-R) |

## Can the new reuse check fail on correct code?

This was the main question, because a server reuses a dropped heap only after vacuum moves the oldest visible MVCCID past the drop. The testcase does not wait for that.

It is possible in theory, but very unlikely. The vacuum master refreshes the value every 10 ms by default, while `cubrid spacedb` and a new `csql` start between the drop and the new table. We measured the same sequence on a debug server:

| Environment | With `spacedb` in between | With no `spacedb` | `spacedb` time |
|---|---|---|---|
| Normal load | 110 of 110 reused | 110 of 110 reused | 46 ms minimum, 67 ms average |
| 2 CPUs shared with 8 busy loops | 36 of 36 reused | 36 of 36 reused | 116 ms minimum, 281 ms average |

A control that drops and creates inside one transaction got a new file, so the measurement can detect a missed reuse.

## Confirmed findings (all P3, not blocking)

### TC-1-R: equal file ids do not show reuse if the file of `d1` was freed

- **Location:** [`cbrd_29468.sh` lines 281-314](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/3a124ca12a3dab9e07abc22298e0899b8b47c87e/shell/_06_issues/_26_2h/cbrd_29468/cases/cbrd_29468.sh#L281-L314).
- **Problem:** if the drop frees the file of `d1` instead of marking its heap deleted, the new file can get the same id. The `REUSE_OID` mutation shows this: 21/21 OK with no reused heap.
- **Impact:** none for the testcase as written. `d1` uses `DONT_REUSE_OID`, so its file stays allocated and a skipped reuse gives a different id. Only a future engine change that frees such files could hide here, and the unit test would catch that because it counts heap files.
- **Note:** the previous review proposed exactly this id comparison and said that it would be enough. The author implemented it as asked.
- **Optional fix:** also check that the `HEAP` file count of `spacedb` does not change when `r4` is created.

### DOC-1: one comment leaves out `cleanfiledb`

- **Location:** [`oos_file.cpp:2398-2400`](https://github.com/CUBRID/cubrid/blob/a38ed5ad196892ec613d24661f4ae9596e534006/src/storage/oos_file.cpp#L2398-L2400).
- **Problem:** it says that `file_destroy ()` erases an entry under the class X lock, or during rollback or recovery. `cleanfiledb` also calls `file_destroy ()`, at `file_manager.c:12186`, and does neither.
- **Impact:** comment only. `cleanfiledb` removes files that have no owner class, so no session should be adding pages to them (source argument).
- **Optional fix:** name `cleanfiledb` as a third case. The comment in `file_manager.c` is now correct.

### REC-1: running out of memory during restart undo can leave one orphan file

Unchanged from the [previous report](code-review.md), where it was reproduced on the same code. It wastes space only, is not a regression, and fits a separate issue.

## Checks run

| Check | Result |
|---|---|
| Debug build with unit tests; release build | Both passed at `a38ed5a`. The two release warnings are the grammar conflicts of `csql_grammar.yy`. |
| `ctest`, all 118 tests, in 8 isolated shards | 116 passed in the shards. The other 2 passed when their group ran in the normal order (see below). |
| New unit tests against the engine without the fix | Both fail: 2 OOS/LOB files and 1 heap file too many in each |
| Shell testcase, debug, 3 runs | 21/21 OK each |
| Shell testcase, release, 3 runs | 21/21 OK each |
| Shell testcase without the fix (`6d1faa4905`, debug) | 9 NOK, 12 OK, so it still catches the bug |

**The two vacuum tests.** `test_oos_real_vacuum_latch_timeout_backoff` and `test_oos_real_vacuum_narrow_retry_reclaim_fault` failed in their shard and when run alone. They fail the same way on the engine without this PR, and pass after the tests that normally run before them. They depend on test order, and this PR neither causes nor changes that.

### Static analysis

`cubrid-static-check a352115ccd24962720842bb8bbd7b80952689364 a38ed5ad196892ec613d24661f4ae9596e534006` exited 0, with every file analyzed.

| Check | New |
|---|---|
| cppcheck | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code (PMD CPD) | 0 |
| Function complexity (lizard) | 0 flagged |

Complexity needs no action: `heap_create_internal` CCN 21, 231 to 237 lines; `heap_rv_undo_create_aux_files` new, CCN 10, 86 lines; `oos_bestspace_drop_file` CCN 2, 9 to 10 lines. `file_destroy` (+2 lines) and `oos_reclaim_lap` (+1 line) grew by comments only.

### Testcase rulebook check

`cubrid-tc-rules-check --repo <checkout> --pr 9654 --base origin/develop --fetch`, private repository:

```text
cubrid-tc-rules-check origin/tc/pr-9654 (3a124ca12a) vs origin/develop (merge-base b7dc14564f)
commit ccf6dd3e25 [warning] rule=shell/AGENTS.md#the-pr commit-subject: 'Add shell testcase for rolled-back table OOS and LOB file cleanup (cbrd_29468)' does not start with `Add|Stabilize|Revise|Extend|Refactor|Fix testcase for`; use that form for the next commit (do not rewrite pushed history)
shell/_06_issues/_26_2h/cbrd_29468/cases/cbrd_29468.sh:190 [warning] rule=shell/rules/writing-rules.md#environment shell-db-volume-size: pass `--db-volume-size=20M --log-volume-size=20M` to `cubrid_createdb` unless testing larger sizes
PASS: 0 error(s), 2 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

Public repository:

```text
cubrid-tc-rules-check origin/tc/pr-9654 (1964f2f4f3) vs origin/develop (merge-base ed935a3a5a)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

The two warnings are the same false positives as before: the rulebook asks for `Add shell testcase for ...`, and line 190 passes both 20M options.

Judged by hand: no rulebook breach. The label of scenario 5 now matches what it checks, evidence of the bug path is in a verdict, and each setup step that matters is checked. Placement, file split and cleanup did not change. There is no answer file and no known wrong result.

## Coverage

| Path | Reviewer | Result |
|---|---|---|
| Delta of `file_manager.c`, `oos_file.cpp` | Independent reviewer (Opus), coordinator | Complete |
| `test_oos_sql_crash_recovery.cpp` | Independent reviewer, coordinator | Complete |
| `cbrd_29468.sh` | Independent reviewer, coordinator | Complete |
| `heap_file.c`, `heap_file.h`, `recovery.c`, `recovery.h` | Previous review | Carried over, files unchanged |

**Limits**

- The crash-during-undo, stress and vacuum scan probes of the previous review were not repeated, because the engine code is the same.
- HA and two-phase commit are still checked in source only.
- The control without the fix for the shell testcase is a build of the earlier merge base, `6d1faa4905`.
- CI was still running for `test_shell`, `test_sql` and `test_sql_by_cci` when this was written, and is not part of this review.

**Dropped candidates.** Independent reviewer, 4, all disproved: the id parser matching a line of `SHOW HEAP OOS`, an older dropped heap being picked instead of `d1`, an earlier session holding back the oldest visible MVCCID, and lost coverage from the switch to `REUSE_OID` in the first unit test. Coordinator, 1: the two vacuum test failures.

## Budget

Bounded mode; no hard cap was enforced. One reviewer ran once, for about 6 minutes and 37 tool calls. Coordinator usage was not measured separately.
