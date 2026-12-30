# Code review: CUBRID/cubrid#9654 at `f9764a9682` (CBRD-29468)

Goal: check that the cleanup after the [previous review](code-review-a38ed5ad19.md) handles its minor findings and adds no regression.

**Result: no blocking finding. Two of the three minor findings are fixed. The third, REC-1, needs a separate issue and does not block this PR.**

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` (nothing blocking) |
| Confirmed findings | P0-P2: 0, P3: 1 (carried over) |
| Follow-up review required | No |
| Head | `f9764a9682d7add3e7dced97ad5e40c7c01292f3` |
| Base and merge base | `a352115ccd24962720842bb8bbd7b80952689364` |
| Previously reviewed head | `a38ed5ad196892ec613d24661f4ae9596e534006` |
| Comparison | `git diff a38ed5ad196892ec613d24661f4ae9596e534006 f9764a9682d7add3e7dced97ad5e40c7c01292f3` |
| Patch SHA-256 (full PR) | `341489648cec5ff42e2ba3df6bb78996e31bff3b60a4315be528f0cd20ac1bee` |
| Testcase PRs | [cubrid-testcases-private-ex#6392](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6392) at `ee772d5ba81795bf936792b73e23ff3c038eaf1b`; [cubrid-testcases#5592](https://github.com/CUBRID/cubrid-testcases/pull/5592) has no change |
| Review date | 2026-12-30 (KST) |

`develop` has moved on to `c84fe2923c`. Its new commits do not touch any file of this PR.

## What changed since the previous review

- **Engine:** one comment in `oos_file.cpp`. The file is identical once comments are removed, so the engine conclusions of the earlier reviews still apply.
- **Shell testcase:** scenario 5 also reads the number of `HEAP` files from `spacedb`, before `d1` is created, after it is dropped, and while `r4` exists.

## Status of the previous findings

| ID | Now | Evidence |
|---|---|---|
| TC-1-R: equal file ids do not show reuse if the file of `d1` was freed | **Fixed** | The mutation that passed before now gives NOK (below) |
| DOC-1: comment leaves out `cleanfiledb` | **Fixed** | The comment at [`oos_file.cpp:2396-2400`](https://github.com/CUBRID/cubrid/blob/f9764a9682d7add3e7dced97ad5e40c7c01292f3/src/storage/oos_file.cpp#L2396-L2400) now names it and matches the call in `file_manager.c` |
| REC-1: out of memory during restart undo can leave one orphan file | Unchanged (P3) | Reproduced in the [first report](code-review.md) on the same code |

We repeated all mutations on the new testcase through native `cubrid-testkit`:

| Change to the testcase | Expected | Actual |
|---|---|---|
| `d1` is `REUSE_OID`, so its file is freed at the drop | NOK | NOK: 47 `HEAP` files expected after the drop, 46 found |
| `d1` has a wrong column type and is never created | NOK | NOK, stops at the setup check |
| `r4` is `REUSE_OID`, so it cannot take the heap of `d1` | NOK | NOK: different file ids, and the count goes 46, 47, 48 |
| `diagdb` reads a database that does not exist | NOK | NOK, both checks |

**Can the exact count fail on correct code?** We found no sign of it. The count changed only as the scenario intends in all 6 normal runs. Nothing else in the testcase creates or drops a heap during scenario 5.

## Remaining minor finding

### REC-1 (P3, not blocking): running out of memory during restart undo can leave one orphan file

`log_rv_undo_record ()` in `log_recovery.c` ignores the return value of an undo function. If memory runs out while the second auxiliary file is destroyed during restart, that file stays behind. It wastes space only, and it is not a regression because the file always leaked before this PR. The code is shared by every logical undo, so it belongs in a separate issue. No change is needed in this PR.

## Checks run

| Check | Result |
|---|---|
| Debug build with unit tests; release build | Both passed at `f9764a9` |
| `ctest`, 8 isolated groups | 118/118 passed, including both crash tests of this PR |
| Shell testcase, debug, 3 runs | 21/21 OK each |
| Shell testcase, release, 3 runs | 21/21 OK each |
| Shell testcase without the fix (`6d1faa4905`, debug) | 9 NOK, 12 OK, so it still catches the bug |

### Static analysis

`cubrid-static-check a352115ccd24962720842bb8bbd7b80952689364 f9764a9682d7add3e7dced97ad5e40c7c01292f3` exited 0, with every file analyzed: cppcheck 0 new, clang-tidy 0 new, duplicated code 0 new, complexity 0 flagged. The complexity table is the same as in the previous report.

### Testcase rulebook check

`cubrid-tc-rules-check --repo <checkout> --pr 9654 --base origin/develop --fetch`, private repository:

```text
cubrid-tc-rules-check origin/tc/pr-9654 (ee772d5ba8) vs origin/develop (merge-base b7dc14564f)
commit ccf6dd3e25 [warning] rule=shell/AGENTS.md#the-pr commit-subject: 'Add shell testcase for rolled-back table OOS and LOB file cleanup (cbrd_29468)' does not start with `Add|Stabilize|Revise|Extend|Refactor|Fix testcase for`; use that form for the next commit (do not rewrite pushed history)
shell/_06_issues/_26_2h/cbrd_29468/cases/cbrd_29468.sh:197 [warning] rule=shell/rules/writing-rules.md#environment shell-db-volume-size: pass `--db-volume-size=20M --log-volume-size=20M` to `cubrid_createdb` unless testing larger sizes
PASS: 0 error(s), 2 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

Public repository: `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped`.

The two warnings are the same false positives as before. Judged by hand, the testcase change breaks no rule: the new evidence is in a verdict, and a failed setup step stops the testcase with NOK.

## Coverage

| Path | Result |
|---|---|
| Delta of `oos_file.cpp` and `cbrd_29468.sh` | Complete, by the coordinator |
| All other files of the PR | Carried over from the earlier reviews; unchanged |

**Limits**

- No separate reviewer agent ran, because the engine delta is one comment. The new testcase check was tested by mutation instead.
- Crash-during-undo and stress probes were not repeated, because the engine code is the same.
- HA and two-phase commit are checked in source only.
- CI for this head was still running and is not part of this review.

## Budget

Bounded mode; no hard cap was enforced. No reviewer agents were used. Coordinator usage was not measured separately.
