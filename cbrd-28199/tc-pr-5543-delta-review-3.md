# cubrid-testcases-private-ex#5543 delta review 3 (CBRD-28199)

Goal: re-review the testcase after vimkim's CHANGES_REQUESTED of 2026-12-17 (T-1), and decide whether it can be approved.

**Result:** T-1 is fixed. On current develop, case5 fails without the engine fix and passes with it, in every run. CI passes with this testcase head. No blocking defect remains. Two optional notes (P3) follow.

## Snapshot

| | |
|---|---|
| TC PR | [CUBRID/cubrid-testcases-private-ex#5543](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5543), work by hornetmj |
| Base = merge base | `c1c3a42494342ef74e1e25dc37a018ee971072e5` |
| Head | `571d29ef8513f07388998888ff57c48c33f33a90` |
| Earlier reviewed head | `f412c969da8462e3ab66aea1142ce4baa18d082f` ([delta review 2](pr-9020-delta-review-2.md)) |
| Whole-PR patch | `git diff c1c3a4249434 571d29ef8513`, 2 files, +331, sha256 `27bb785d9617c832...` |
| Engine PR | [CUBRID/cubrid#9020](https://github.com/CUBRID/cubrid/pull/9020), head `ff96e3354d6fbd23612ad6bb18ce984b8016bc3a`, develop parent `08e7bc476669967d0b52b5831caf1f7d0c435cce` |

Date: 2026-12-22 (KST).

## Verdict

- Verdict: `no-confirmed-findings` (nothing blocking). P0/P1/P2: 0. P3: 2 (T-3, T-4).
- Follow-up review required: **no**.

## What changed since the last review

| Commit | Change | Assessment |
|---|---|---|
| `4b5f09686` | case5 runs `ROLLBACK` after `ATTACH` in place of the SELECT; header updated | Fixes T-1 |
| `f1294d166` | Removes the unused `decide` and `find` modes of `XaProbe.java` | Fixes T-2; the `prepare` path keeps the same steps |
| `571d29ef8` | Merges develop `c1c3a4249434` | No other file differs from the base |

The engine change is the one already approved: `git range-diff` reports all three of its commits as identical after the merge with develop.

## Earlier findings

| ID | State | Evidence |
|---|---|---|
| T-1 (P2): case5 fails on develop with and without the fix | **Resolved** | Runs below; CI |
| T-2 (P3): unused `XaProbe` modes | **Resolved** | `f1294d166` |
| T-F1, T-F2, T-F3, D-2 | Resolved in earlier rounds, still in place | Source at the head |

There are no inline review threads on the PR.

## Does the testcase detect removal of the fix?

Yes. I built develop with the fix and develop without it, and ran the unchanged testcase in contained `cubrid-testkit` runs with one slot each.

| Build | Commit | Runs | case1-4, case6 | case5 | `Num_data_page_fetches` in case5 |
|---|---|---|---|---|---|
| with the fix, debug | `ff96e3354d6f` | 2 | OK | **OK** | 14, 14 |
| without the fix, debug | `08e7bc476669` | 3 | OK | **NOK** | 0 in all runs |
| with the fix, release | `ff96e3354d6f` | 2 | OK | **OK** | 13, 13 |

This matches the author's result (NOK 1 / OK 5 without the fix, OK 6 with it).

Why case5 is a sound check: `;.hist on` marks the statistics row of the client's current transaction index as watched. `ATTACH` moves the client to the index of the in-doubt transaction. Without the fix that index has another row, which is not watched, so the dump reads 0. With the fix every positive index uses row 1. `ROLLBACK` is accepted in a prepared transaction, and its undo must read the page of row 1001, so the count is above 0. A failed `ATTACH` prints `ERROR`, which case5 reports as NOK.

## CI

| Run | Tested | Result for `cbrd_28199` |
|---|---|---|
| [50682385088](https://github.com/CUBRID/cubrid/actions/runs/50682385088) | engine `6842e9770256` (`ff96e3354d6f` merged with `08e7bc476669`), TC head `571d29ef8513`, optdebug | **PASS**, 26.8 s |
| [50689075940](https://github.com/CUBRID/cubrid/actions/runs/50689075940) | rerun of the run above, same revisions | `test_shell` SUCCESS |

The only `test_shell` failure in the first run was `reuse_oid_01` (`shell/_37_elderberry/cbrd_23931`), a different testcase. The rerun is green.

The `tc-sync-bot: merge-guard` status on the TC PR is FAILURE. I did not investigate it. It is a merge gate and not a test of this change.

## Optional notes (not blocking)

### T-3 (P3): case6 reports "no branch is in doubt" when `tranlist` fails

- **Where:** [cbrd_28199.sh:257-259](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/571d29ef8513f07388998888ff57c48c33f33a90/shell/_06_issues/_26_2h/cbrd_28199/cases/cbrd_28199.sh#L257-L259). The exit code of `cubrid tranlist` is not checked, and `grep -c "(2PC1)"` on an error message gives 0.
- **Shown by two mutated copies** on the fixed debug build. In both, the case5 session is skipped, so the branch stays in doubt:

| Mutation | case6 |
|---|---|
| case5 session skipped | NOK: `1 prepared (2PC1) transactions after the restart, expected 0` (correct) |
| the same, and `tranlist` is given a database that does not exist | **OK** (wrong) |

- **Effect:** small. The row check does not help, because another client reads the old value `v = 1` while the branch is in doubt. It needs `tranlist` to fail, and case5 already checks that `ROLLBACK` gave no error.
- **Suggestion:** also require rc 0 from `run_bounded 60 tranlist.log cubrid tranlist $db`, and report NOK otherwise.

### T-4 (P3): command substitution inside `[ ]`

[Line 230](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/571d29ef8513f07388998888ff57c48c33f33a90/shell/_06_issues/_26_2h/cbrd_28199/cases/cbrd_28199.sh#L230) has `[ $(echo "$gtrid" | wc -l) -eq 1 ]`. The shell rulebook asks for a variable first. `wc -l` always prints one number here, so the result is not affected.

## Testcase change checks

| Check | Result |
|---|---|
| Original failure still caught | Yes: case5 is NOK without the fix. Case2 to case4 pass without it since #8886, as the header says |
| Answer files | None |
| `_25_unstable` | Not applicable, new testcase |
| Header against behaviour | Accurate. CBRD-28198 is still open, so the reason for `vacuum_disable=yes` holds |
| `cubrid-tc-rules-check` against the base | Exit 0: 0 errors, 5 commit-subject warnings (the `[CBRD-28199]` prefix). The squash merge uses the PR title |

## Coverage and limits

| Path | Checked | Result |
|---|---|---|
| `cases/cbrd_28199.sh` | Whole file, delta, runs on the builds above, two mutations, CI | T-3, T-4 |
| `cases/XaProbe.java` | Whole file, delta, used in every run | No finding |

- Release was run only with the fix. GCC 11.5 on my host stops the release build at `object_domain.c` with `-Werror=return-local-addr`. The PR does not change that file, and the CI release build passes. I turned that one error into a warning for the local release build.
- More than one branch in doubt was not run.
- My first four attempts stopped at the `XaProbe` compile step because my builds lacked the JDBC driver. They say nothing about the testcase. I added the driver and ran again.
- In the batch of six parallel runs the verdicts came after about 75 s, but the test runner itself exited only after about 5 minutes. I did not find the cause. A run on its own exited promptly with no process left.
- One coordinator (Claude Opus 5.6) did the review without specialist agents: the delta is one case and a code removal, and its open question is answered by runs. The budget was bounded with no hard cap, and usage was not measured.
