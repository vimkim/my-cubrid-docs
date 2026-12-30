# Code review round 3: CUBRID/cubrid#9650 (CBRD-27265)

Goal: check that the last cleanup commit resolves F6 from [round 2](code-review-r2.md) without weakening the unit test or adding a P0, P1 or P2 defect.

**Result: no blocking defect (P0 0, P1 0, P2 0) and no regression.** F6 is resolved. Nothing introduced by this PR remains open. The three P3 items still open (F2, F4, F5) are older `CUBRID_DEBUG` defects that the PR description lists as outside its scope.

## Snapshot

| Item | Value |
|---|---|
| Base (`develop` in the PR), also the merge base | `a352115ccd24962720842bb8bbd7b80952689364` |
| Previously reviewed head | `9c97f342b2ecfd6247869ea123b32d70d3783280` |
| Head | `58c8fd8209f5b8bfbc0ca1fb278427e30047a08f` |
| Incremental comparison | `git diff 9c97f342b2ecfd6247869ea123b32d70d3783280 58c8fd8209f5b8bfbc0ca1fb278427e30047a08f` (one commit, 1 file, +2 -22) |
| Full patch SHA-256 | `1b40160f7565e7fb0f2c5504612495764af6a6325fc6e0fdbbda89ef98966b7c` |
| Snapshot | 2026-12-30 KST |

- **Verdict:** `no-confirmed-findings` (no P0, P1 or P2).
- **Follow-up review required:** no. **Decision required:** no.

## What changed

Only `unit_tests/page_buffer/test_page_buffer.cpp` changed. The commit removes `dirty_stack_frame ()` and the `invoke_compensate ()` wrapper, and the two test cases now call `pgbuf_rv_dealloc_undo_compensate ()` directly. Every assertion is unchanged. No file under `src/` changed.

## Status of earlier findings

| ID | Status |
|---|---|
| F1, F3, F7, Greptile's `$CUBRID` comment | Resolved in round 2. The engine code is unchanged since then, and the `$CUBRID` case was rerun here |
| F6: stack-poisoning helper has no effect | Resolved: the helper was removed |
| F2, F4, F5: older `CUBRID_DEBUG` defects | Open and out of scope. Code unchanged, not rerun |

## Verification

| Check | Result |
|---|---|
| Test still detects the VPID defect: `pgbuf_get_vpid ()` line removed from the engine | Fails in 6 of 6 runs, as it should |
| `test_page_buffer`, normal Debug build | 3 cases, 21 assertions pass |
| Same test with `$CUBRID` unset, through `ctest` and directly | Pass |
| `test_page_buffer`, with `-DCUBRID_DEBUG` on `page_buffer.c` and the test | 4 cases, 30 assertions pass |
| `cubrid-static-check a352115ccd24962720842bb8bbd7b80952689364 58c8fd8209f5b8bfbc0ca1fb278427e30047a08f` | Exit 0; 0 new cppcheck, clang-tidy, duplication or complexity findings. It covers `src/` only, not the unit test |

The round 2 results for `page_buffer.c` (compile matrix, Release `-Werror`, object comparison, server probes) still apply because that file is identical. They were not rerun.

**Testcase PRs.** cubrid-testcases#5588 and cubrid-testcases-private-ex#6388 still change no files, and their heads have not moved since `cubrid-tc-rules-check` passed in round 1.

## Note on the PR description

The Test Plan still says the test failed before the fix "in a poisoned stack state" (스택 오염 상태에서). That helper no longer exists, so the phrase can be dropped. This is not counted as a finding.

## Coverage and limits

- The coordinator read and ran the one changed file. No specialist reviewers were launched, so there was no independent second reading.
- The limits of round 1 still apply: no whole-engine `CUBRID_DEBUG` build, no full Release engine build, no live crash recovery of the compensation record, and no SQL, medium or shell suites.
- **Budget:** bounded, no hard cap enforced; coordinator only, usage not measured.
