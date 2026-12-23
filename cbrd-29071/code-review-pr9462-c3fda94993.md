# Code review: CUBRID PR #9462 at `c3fda94993` (CBRD-29071), minor-fix verification

**Question:** does the new commit of [PR #9462](https://github.com/CUBRID/cubrid/pull/9462) fix the two P3 notes from the [review of `8ce4faabcf`](code-review-pr9462-8ce4faabcf.md) without adding a defect?

**Answer:** yes. Both notes are fixed, and no new defect was found. The commit changes no executed code: it rewords one comment and deletes two functions that nothing called.

| Field | Value |
| --- | --- |
| Verdict | `no-confirmed-findings`: P0 0, P1 0, P2 0, P3 0 |
| Follow-up review required | No |
| Head | `c3fda94993c7006abaa45cc18dff14d7557b1ecf` |
| Base and merge base | `d3d26599d0d4af7639a828539df5a46aab2f1f14` (`develop`) |
| Incremental comparison | `git diff 8ce4faabcf3e935ad1e3ac8f2eaa98561ad0a6cc c3fda94993c7006abaa45cc18dff14d7557b1ecf`, 3 files, +2/-26, SHA-256 `b25e920594c1b69e36be8c3989072cbc83673303419c514f7a813bf497a05fce` |
| Whole PR | 8 files, +83/-55, SHA-256 `9f5c907208e5216baaec4b76847eeb5be8821b4b65891bff48e018895fb01567` |
| Testcase PR | [CUBRID/cubrid-testcases#5366](https://github.com/CUBRID/cubrid-testcases/pull/5366) at `7ad6b07b32f04443bfe561652c678f06898a2a31`, unchanged. The private-ex TC PR #6126 has no change |
| Review date | 2026-12-23 (Asia/Seoul) |
| Author | `vimkim`. The reviewing account is the same, so no formal GitHub review is submitted |

## Status of the earlier notes

| ID | Status | Evidence |
| --- | --- | --- |
| N-1: the comment and the PR body said that any later deletion removes the file after a failed move | Fixed | The comment and the PR body now limit this to the same transaction. The new text matches the probe below |
| N-2: `lob_locator_is_valid ()` had no caller | Fixed | `lob_locator_is_valid ()` and `lob_locator_meta ()` are deleted. `git grep` finds no use of either name in the repository |
| PRE-1: rolling back `ADD COLUMN` deletes a LOB moved into the new column | Open, not part of this PR | The defect is older than this PR. The earlier report has the repro and suggests a separate issue |

## The open Greptile thread

[Greptile](https://github.com/CUBRID/cubrid/pull/9462) reported that a rollback no longer restores OwFS files. The author answered that no build can reach this path. The answer is right:

- No build file defines `CUBRID_OWFS`. The `--enable-owfs` option went away with `configure.ac` in `a8026bc28f` (CBRD-20155, 2016).
- Without `CUBRID_OWFS`, the OwFS functions are stubs, and `boot_sr.c:4578-4583` rejects an `owfs:` path.

This is not a defect in a supported build. The PR body now states the POSIX-only limit.

## Verification

All results are from a debug build of the pinned head (`11.5.0.3700-c3fda94`).

| Check | Result |
| --- | --- |
| Debug build | exit 0, no warning in the changed files |
| New TC `cbrd_29071.sql`, native `cubrid-testkit` | 1 of 1 passed |
| The 8 rollback scenarios of the earlier report, standalone | all values right. 11 files on disk, the 11 row locators |
| Trial merge with PR #9105 at `9fe3cad85d` (`git merge-tree`) | no conflict, and no use of a deleted function. The merged code was not built |

The move was forced to fail by making the previous directory read-only before `ROLLBACK TO SAVEPOINT`:

| What follows the failed move | File on disk afterwards | Matches the new comment and PR body |
| --- | --- | --- |
| `DELETE` and `COMMIT` in the same transaction | deleted | Yes |
| `ROLLBACK` of the whole transaction | deleted | Yes |
| `COMMIT`, then `DELETE` in the next transaction | left | Yes |

### Static analysis

`cubrid-static-check d3d26599d0d4af7639a828539df5a46aab2f1f14 c3fda94993c7006abaa45cc18dff14d7557b1ecf` exited 0 and analyzed all 7 changed C/C++ files. It reports 0 new cppcheck, clang-tidy, and duplicate-code findings, and no complexity flag.

### Testcase rulebook

```text
cubrid-tc-rules-check origin/tc/pr-9462 (7ad6b07b32) vs origin/develop
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
```

The testcase commit is the one judged against the rulebook in the earlier report, so that judgment still holds.

## Coverage and limits

- The coordinator reviewed all three changed files. No specialist reviewer was used, because the commit changes no executed code. The other files are unchanged since the earlier review, which had two reviewers.
- Client-server mode was not run again. The earlier review covered it on the same executed code.
- The CI of this head was still running when this report was written, including `sql_by_cci` and the release build. Neither was run for this review.
- Crash recovery and Windows were not tested.
- Budget: bounded mode with no hard cap. The coordinator's usage was not measured.
