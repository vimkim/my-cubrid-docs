# Code review round 2: CUBRID/cubrid#9650 (CBRD-27265)

Goal: check that the cleanup commit resolves the minor findings of [round 1](code-review.md) and Greptile's comment without adding a P0, P1 or P2 defect.

**Result: no blocking defect (P0 0, P1 0, P2 0) and no regression.** F1, F3, F7 and the Greptile comment are resolved. F6 is only partly resolved (P3). F2, F4 and F5 are older defects that the PR description now lists as outside its scope.

## Snapshot

| Item | Value |
|---|---|
| Base (`develop` in the PR), also the merge base | `a352115ccd24962720842bb8bbd7b80952689364` |
| Previously reviewed head | `d290f8ad1f13aa6055dec367c585130456bb5610` |
| Head | `9c97f342b2ecfd6247869ea123b32d70d3783280` |
| Incremental comparison | `git diff d290f8ad1f13aa6055dec367c585130456bb5610 9c97f342b2ecfd6247869ea123b32d70d3783280` (one commit, 2 files, +37 -15) |
| Full patch SHA-256 | `64ca359cac55ceb3d65bf530f3b6ccd47eb24863314f730d72062f6b4bbde722` |
| Snapshot | 2026-12-30 KST |

- **Verdict:** `no-confirmed-findings` (no P0, P1 or P2).
- **Follow-up review required:** no. **Decision required:** no.

## Status of earlier findings

"Debug server" means a Debug build in which `page_buffer.c` was compiled with `-DCUBRID_DEBUG`. Reproduction steps are in round 1.

| ID | Status | Evidence at the new head |
|---|---|---|
| F1: abort at a checkpoint after an unlogged page write | Resolved | Same database and steps: 0 aborts in 5 restarts (3 of 4 before). The logs show 3 entries into the changed branch, on the page that preceded the earlier aborts, and 15 finished checkpoints |
| F2: abort on `INSERT` at `page_validation_level=all` | Open, older defect | Still reproduces (assert at page_buffer.c:10170). Listed as out of scope in the PR description |
| F3: SIGSEGV when `pgbuf_initialize ()` fails partway | Resolved | With the same failure forced in gdb, the server now stops with the normal `LOG FATAL ERROR: log_def_trantable` message |
| F4: false overruns from `deletedb` on a 4K database | Open, older defect | Code unchanged, not rerun. Listed as out of scope in the PR description |
| F5: healthy encrypted pages reported as `BAD` | Open, older defect | Code unchanged, not rerun. Listed as out of scope in the PR description |
| F6: stack-poisoning helper has no effect | Partly resolved (P3) | See below |
| F7: check that passes without its fix | Resolved | The call and the claim in the test name were removed |
| Greptile: the test exits when `$CUBRID` is unset | Resolved | `ctest` and a direct run both pass with `$CUBRID` unset |

### F6 (P3): the stack helper still does not control what the test reads

- **Location:** [test_page_buffer.cpp:168-184](https://github.com/CUBRID/cubrid/blob/9c97f342b2ecfd6247869ea123b32d70d3783280/unit_tests/page_buffer/test_page_buffer.cpp#L168-L184), `dirty_stack_frame ()` and its two calls.
- **Evidence:** with only the `pgbuf_get_vpid ()` line removed, the test fails as it should, but the log shows `VPID = 22009|1246201801`. Effective poisoning would show `23130|1515870810`.
- **Likely cause:** code that runs between the helper and the call, such as the `REQUIRE` macro, reuses the same stack area. This was not traced.
- **Impact:** low. The test still detects the defect, because leftover bytes do not match the expected VPID.
- **Fix direction:** remove `dirty_stack_frame ()` and call `pgbuf_rv_dealloc_undo_compensate ()` directly.

## Review of the new code

- **Removed LSA rewrite in `pgbuf_unfix ()`:** correct. The diagnostic branch now only logs, so it no longer changes page state that a checkpoint relies on. One effect is that the warning can repeat for the same page until it is logged or flushed. That is acceptable for a diagnostic build.
- **New `bcb_locks` guard:** correct. It applies only in `SERVER_MODE` with monitoring on, which is the only case that dereferences `bcb_locks`.
- **`$CUBRID` fallback in the unit test:** correct. It is set only when missing or empty, points to the working directory, and is unset after `er_final ()`.
- **PR description:** now claims compilation and the specific fixed paths, and lists the remaining older defects. This resolves the wording concern from round 1.

## Verification

| Check | Result |
|---|---|
| `page_buffer.c` with `-DCUBRID_DEBUG -Wall`, both modes, with and without `NDEBUG` | 0 errors, 0 warnings (base: 13 errors in `SERVER_MODE`, 11 in `SA_MODE`) |
| Release `page_buffer.c` with `-O2 -DNDEBUG -Wall -Werror` | Pass in both modes |
| Normal Release object code, base and head | Identical in both modes |
| Normal Debug object code, base and head | Only `pgbuf_rv_dealloc_undo_compensate ()` differs |
| `test_page_buffer`, normal Debug build | 3 cases, 21 assertions pass |
| `test_page_buffer`, `CUBRID_DEBUG` build | 4 cases, 30 assertions pass |
| `cubrid-static-check a352115ccd24962720842bb8bbd7b80952689364 9c97f342b2ecfd6247869ea123b32d70d3783280` | Exit 0; 0 new cppcheck, clang-tidy, duplication or complexity findings |

**Testcase PRs.** cubrid-testcases#5588 and cubrid-testcases-private-ex#6388 still change no files, and their heads have not moved since `cubrid-tc-rules-check` passed in round 1.

## Coverage and limits

- Both changed files were read and exercised by the coordinator. No specialist reviewers were launched, because the commit changes only `CUBRID_DEBUG` code and the unit test. There was therefore no independent second reading in this round.
- The limits of round 1 still apply: no whole-engine `CUBRID_DEBUG` build, no full Release engine build, no live crash recovery of the compensation record, and no SQL, medium or shell suites.
- The two source-only concerns from round 1, both limited to `page_validation_level=all`, remain unverified and are not material to merging.
- **Budget:** bounded, no hard cap enforced; coordinator only, usage not measured.
