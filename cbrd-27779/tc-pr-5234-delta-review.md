# CUBRID/cubrid-testcases-private-ex#5234 delta review (CBRD-27779)

Goal: re-review the TC changes made after vimkim's APPROVE at `2a6aaa72`, on the author's re-request. Result: commit `0cefe4c3` resolves the prior review's TC notes T1 (placement), T2 (`hostname -I`), T4 (CDC client error log left behind), and the shebang part of T6. It does so consistently. No defect was confirmed.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5234 |
| Engine PR | CUBRID/cubrid#8806 head `203add6c17c37275cd43685ef6a9e9fb13a70cb3` |
| Base | `b5658520dcbb0bceba61d2b034432a41b043c96f` (develop) |
| Head | `36478ffb132e53f32eda64477b70e4934a091efe` |
| Merge base | `b5658520dcbb0bceba61d2b034432a41b043c96f` |
| Previously reviewed head | `2a6aaa72579bfa0b1bf5ea9996787f24a1d7bb3f` (APPROVED); [prior report](tc-pr-5234-review.md) |
| Delta | `0cefe4c3bd3470e35de5fa1fa0a017c983734db5` plus a develop merge |
| Date | 2026-12-14 |

## Verdict

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no.

## What changed since the approved head

1. The TC moved from `shell/_37_elderberry/cbrd_23842_cdc/bug/cbrd_27779/` to `shell/_40_guava/cbrd_27779/`. Git records the moves as `R098` (`.sh`) and `R100` (`test.c`).
2. `hostip=localhost` replaces `hostname -I`.
3. `cleanup()` also removes `${db_name}_cubridlog_*.err` and `csql.err`.
4. The blank line after the shebang was removed.

## Safety facts

| # | Fact | Evidence |
|---|---|---|
| G1 | The move is complete and consistent. At the new head, only the two `_40_guava` files exist, and nothing is left in `_37_elderberry`. The TC has no answer file because it uses `write_ok`/`write_nok`, and no config list references it. | Level 2. The coordinator replayed `git log --name-status` and `git ls-tree`. |
| G2 | `localhost` is correct. The repository rules ask for it, and existing CDC TCs connect the same way. | Level 2–3 |
| G3 | The new cleanup removes only files this TC creates. The CDC client writes `<db>_cubridlog_<timestamp>.err` to `.` (`src/api/cubrid_log.c:127`, `src/api/cubrid_log.c:301`), and `db27779` is private to this TC. | Level 2–3 |
| G4 | The changed lines follow the shell writing rules: `#!/bin/bash` is on line 1 and the description starts on line 2. `bash -n` returns 0. | Level 2 |
| G5 | The develop change to `cubrid_log.c` only lengthens the reply wait. It cannot break `test.c`. | Level 2 |

## Confirmed findings

None.

## Non-blocking notes

- The TC still does not fail on an engine without the fix. This limit was already disclosed in the TC description and the PR, and this delta did not change it. The discriminating scenario is deferred to the CBRD-28457 TC.
- Unchanged items:
  - The compile-failure abort path ends with a bare `exit` (prior T6).
  - The variable is still named `hostip`, though it now holds `localhost`.
- The author's local rerun used engine `74e3d662`, not `203add6c`. Check CI at the current heads separately.

## Coverage and budget

The same reviewer covered both this TC and engine PR #8806. See [delta-review-reviewer-203add6c.md](delta-review-reviewer-203add6c.md) and the [engine delta report](pr-8806-delta-review.md). The coordinator replayed the move, the host, and the cleanup lines.
