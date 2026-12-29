# cubrid-testcases-private-ex#5543 delta review 4 (CBRD-28199)

Goal: review the one commit pushed after vimkim's approval of 2026-12-22, and decide whether the approval still holds at the new head.

**Result:** no blocking defect. The commit fixes both optional notes of the last review (T-3, T-4). The testcase still fails without the engine fix and passes with it. One optional note about the PR title remains.

## Snapshot

| | |
|---|---|
| TC PR | [CUBRID/cubrid-testcases-private-ex#5543](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5543), work by hornetmj |
| Base = merge base | `c1c3a42494342ef74e1e25dc37a018ee971072e5` |
| Head | `4c3b0a4cabfa614af0f8b1f5807db6db291db9b4` |
| Last reviewed head | `571d29ef8513f07388998888ff57c48c33f33a90` ([delta review 3](tc-pr-5543-delta-review-3.md)) |
| Whole-PR patch | `git diff c1c3a4249434 4c3b0a4cabfa`, 2 files, +334, sha256 `e6bbff63c38cf16f...` |
| Delta | `git diff 571d29ef8513 4c3b0a4cabfa`, 1 file, +4 -1 |
| Engine PR | [CUBRID/cubrid#9020](https://github.com/CUBRID/cubrid/pull/9020), head `ff96e3354d6fbd23612ad6bb18ce984b8016bc3a`, unchanged since the last review |

Date: 2026-12-29 (KST).

## Verdict

- Verdict: `no-confirmed-findings` (nothing blocking). P0/P1/P2: 0. P3: 1 (T-5).
- Follow-up review required: **no**.

## The change

| Note | Change at the head | State |
|---|---|---|
| T-3 (P3): case6 was OK when `tranlist` failed | [Lines 258-260](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/4c3b0a4cabfa614af0f8b1f5807db6db291db9b4/shell/_06_issues/_26_2h/cbrd_28199/cases/cbrd_28199.sh#L258-L260) take the exit code of `cubrid tranlist` and stop with NOK if it is not 0 | **Resolved** |
| T-4 (P3): command substitution inside `[ ]` | [Lines 230-231](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/4c3b0a4cabfa614af0f8b1f5807db6db291db9b4/shell/_06_issues/_26_2h/cbrd_28199/cases/cbrd_28199.sh#L230-L231) put the count into `n` first | **Resolved** |

The new check cannot fail a healthy run: `tranlist ()` in `src/executables/util_cs.c` (engine `ff96e3354d6f`) returns `EXIT_SUCCESS` after it prints the transaction table, and each failure goes to `error_exit`. `run_bounded` ends with `wait`, so it returns the exit code of the command. `n` is set again before case6 uses it.

## Runs

Contained `cubrid-testkit` runs, one slot each, on debug builds made for this review. The two mutated copies skip the case5 session, so the branch stays in doubt.

| Build | Testcase | case1-4 | case5 | case6 |
|---|---|---|---|---|
| with the fix, `ff96e3354d6f` | head | OK | OK, `Num_data_page_fetches` 14 | OK |
| without the fix, `08e7bc476669` | head | OK | **NOK**, `Num_data_page_fetches` 0 | OK |
| with the fix | case5 session skipped | OK | NOK | NOK: `1 prepared (2PC1) transactions after the restart, expected 0` |
| with the fix | the same, and `tranlist` is given a database that does not exist | OK | NOK | NOK: `cubrid tranlist ended with rc=1, expected 0` |

Case6 of the last row was OK at the previous head, so this run shows that T-3 is fixed. The first two rows match the author's results.

## Optional note (not blocking)

### T-5 (P3): PR title form

The shell rulebook changed on develop after this branch last merged it (`133e297b8`, CUBRIDQA-1806). A TC PR title now starts with the issue key and then `Add testcase for ...`. The title of this PR says `Add a shell testcase for ...`. The bot uses the PR title for the squash commit, so it can be changed before the engine PR merges. The squash message block in the PR body is filled in.

No other rule in that rulebook change applies to this testcase.

## Checks

| Check | Result |
|---|---|
| Original failure still caught | Yes, case5 is NOK without the fix |
| Verdicts dropped or loosened | None; case6 is stricter |
| Answer files, `_25_unstable` | None; not applicable |
| `bash -n`, `git diff --check` | Clean |
| `cubrid-tc-rules-check` against the base | PASS: 0 errors, 7 warnings. Six are about commit subjects with the `[CBRD-28199]` prefix; one says the checker is older than the rulebook |
| Merge with current develop (`bdddb46b8ad8`) | No conflict |

## Coverage and limits

| Path | Checked | Result |
|---|---|---|
| `cases/cbrd_28199.sh` | Whole file, delta, four runs | T-3 and T-4 resolved |
| `cases/XaProbe.java` | Unchanged since the last review; used in every run | No finding |

- CI has not run this testcase head. The green CI of #9020 used `571d29ef8`.
- Each configuration was run once. Release was not run at this head; at the previous head it passed 2 of 2 with the fix.
- More than one branch in doubt was not run.
- The `tc-sync-bot: merge-guard` status is FAILURE by design: "Do not merge by hand. The bot merges this PR after CUBRID/cubrid#9020 merges."
- One coordinator (Claude Opus 5.6) did the review without specialist agents, because the delta is four lines and runs answer its only question. The budget was bounded with no hard cap, and usage was not measured.
