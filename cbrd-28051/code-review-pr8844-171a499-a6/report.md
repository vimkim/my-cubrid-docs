# Code review: CUBRID/cubrid PR #8844 (CBRD-28051) at head 171a4991d1 (attempt 6, same-head re-dispatch)

- **Goal:** `cubrid-pr-flow` review attempt 6 of Draft PR [#8844](https://github.com/CUBRID/cubrid/pull/8844), pinned at head `171a4991d1`, with the round-6 ping-pong check.
- **Why this round exists:** `cubrid-pr-flow` re-dispatched the review after the Greptile request timed out (`greptile_state: timeout`). The head, base, and patch are the same ones the [attempt-5 report](../code-review-pr8844-171a499/report.md) reviewed. No commit, Greptile result, or human review comment has arrived since attempt 5.
- **Most consequential result:** attempt 5's F-E1 (P2) is still present. It was reproduced again at this head: `ALTER … ADD <column> INHERIT x OF <wider superclass>` is accepted, and the row's next UPDATE fails with -1397. **Verdict: `changes-required`.**

| Field | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | #8844, Draft, author `vimkim`, base `develop` |
| Base and merge base | `fc874e82ad819596628c9503d260dfd7b7b0756a` |
| Head | `171a4991d1b545c5a80eea324c19f763251ed2cc`, unchanged since attempt 5 |
| PR comparison | `git diff fc874e82ad819596628c9503d260dfd7b7b0756a 171a4991d1b545c5a80eea324c19f763251ed2cc`: sha256 `77c0ed426f88dee9df3701387096d23bcbceaf490aaaa88a0991fd055ba550c3`, identical to attempt 5 |
| Incremental comparison | Empty: the same head as attempt 5 |
| Snapshot | 2026-12-03 KST; head and base rechecked before publication |
| Review mode | `cubrid-code-review`, coordinator only, as a re-confirmation |

## Verdict and follow-up

- **Verdict:** `changes-required`.
- **Findings by severity:** P0 0, P1 0, P2 1, P3 0. **Blocking count:** 1.
- **Follow-up review required:** **yes.** A delta review is needed once a commit fixes F-E1. Another review at this unchanged head would add nothing.

## Confirmed findings

### F-E1 [P2]: `ADD … INHERIT` widens a class without the FORCE_INLINE row check

The full analysis, the source trace, and the proposed fix are in the [attempt-5 report](../code-review-pr8844-171a499/report.md#f-e1-p2-add--inherit-widens-a-class-without-the-force_inline-row-check).

**Fix needed:** run the widening check for `PT_ADD_ATTR_MTHD` when `super.resolution_list != NULL`, and roll back to `UNIQUE_SAVEPOINT_ADD_ATTR_MTHD`. Then add a TC case.

**Attempt-6 coordinator replay** ([replay/fe1_recheck.sql](replay/fe1_recheck.sql), [fe1_recheck.out](replay/fe1_recheck.out)). It ran on the installed `debug_gcc` build of `171a4991d1` against database `revdb6`:

| Statement | Result |
|---|---|
| `alter table a6_c add attribute z int inherit x of a6_b` | Accepted: `x` becomes `BIT(1600)` from `a6_b`, and `z` is added. |
| `update a6_c set v = v + 1` | Fails: "size (16360 bytes) exceeds the maximum record size (16236 bytes)". `v` stays 0. |
| Control: `alter table a6_ic inherit x of a6_ib` (the INHERIT alone) | Rejected with -1397 (16356 bytes), and `x` keeps `BIT(8)`. |

## Ping-pong check (round 6)

Round 6 contains no new disagreement. The only open item is F-E1, an implementation gap measured against the scope the author chose in round 4 (D-1, option A) and against the commit's own comment. It needs no spec or design decision. Rounds 5 and 6 report the same finding at the same head because no fix commit has been pushed. The rounds have not oscillated.

## Other state

- **CI at this head:** `/run all` was posted at 2026-12-02T17:14Z.
  - `github-actions: Check TC PRs` reports FAILURE. That check is the TC Merge Gate, which is expected to fail while cubrid-testcases#4582 and cubrid-testcases-private-ex#5283 are open. It is not a code finding.
  - The gha-ci build and test jobs had not reported yet.
- **Carried non-blocking items:**
  1. The wording of the -1428 error on a DROP that the subclass check rejects.
  2. R-1 (low, unverified): a possible deadlock on lock upgrade between concurrent DDLs on one class hierarchy.

## Coverage and budget

- **Coverage:** attempt 5's [coverage.md](../code-review-pr8844-171a499/coverage.md) applies unchanged, because the code is identical. This round added only the F-E1 replay above.
- **Budget:** bounded mode with no hard cap. No reviewer agents ran. The work was one replay script and the PR, comment, and CI state checks. No usage telemetry was available.
- **Local run directory:** `~/.local/state/cubrid-code-review/runs/pr-8844-171a4991d1-a6/`.
