# Code review round 2: CUBRID/cubrid#8955 (CBRD-27982) at `ce9d7e6c3b`

Review goal: re-review PR #8955 at its new head. First, verify the round-2 commit against the [round-1 review](pr-8955-code-review.md) of `410e32dfd9`. Then check that it adds no defect.

**Result: no confirmed defect.** The round-2 commit changes only a code comment and the regression test. The production change is the same as in round 1. Round 1 found no defect and five non-blocking notes:

- N1, N4, and N5 are fixed.
- N2 is fixed except on one failure path (R1 below).
- N3 is still open, as the PR body already discloses.

N4 was also the reason for Greptile's P2 comment on round 1. A coordinator probe confirms the fix: it put 20 reuse candidates ahead of the dropped file in tracker order. With the fix reverted, the new loop still reaches the dropped file and the test fails. The old 16-heap loop could not have reached it.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no**. The delta is fully covered and no material risk is left unverified. The remaining notes are optional. |
| Findings | P0 0, P1 0, P2 0, P3 0 (3 non-blocking notes and 1 pre-existing issue carried over) |
| Repository / PR | [CUBRID/cubrid#8955](https://github.com/CUBRID/cubrid/pull/8955), draft, base `develop` |
| Base (`develop`) | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` |
| Head | `ce9d7e6c3b8fa81c0133ada9e6d147650510d055` |
| Merge base | `64f49d205457b91858c125c99513f1e372ef15ef` (same as round 1) |
| Previous reviewed head | `410e32dfd910269b720a9b11b95305ebd1307a35` ([round-1 report](pr-8955-code-review.md)) |
| Incremental comparison | `git diff 410e32dfd910269b720a9b11b95305ebd1307a35 ce9d7e6c3b8fa81c0133ada9e6d147650510d055` (2 files, +97 −31; SHA-256 `3d7c368545c63c6cc5105fe3ae576c1e5af5034486abac6dd8b0a502176626dc`) |
| Full comparison | `git diff 64f49d205457b91858c125c99513f1e372ef15ef ce9d7e6c3b8fa81c0133ada9e6d147650510d055` (3 files, +179 −7; SHA-256 `60b04a720c6e4452ded7976e43a052dd3e4420820c2462fe1921e9797a1c09a7`) |
| Snapshot | 2026-12-05. The head and base were rechecked and unchanged before publication. |
| Linked TC PRs | [cubrid-testcases#4733](https://github.com/CUBRID/cubrid-testcases/pull/4733) and cubrid-testcases-private-ex#5462. Both still have 0 changed files and the same heads as in round 1. |

## The delta

Commit `ce9d7e6c3b`, "Make the reused-heap regression test examine the dropped file whatever the candidates", changes two files.

- **[`file_manager.c:10740-10742`](https://github.com/CUBRID/cubrid/blob/ce9d7e6c3b8fa81c0133ada9e6d147650510d055/src/storage/file_manager.c#L10737-L10744):** comment only. It notes that a snapshot older than the drop also defers reuse, and that a new heap meanwhile gets another file.
- **[`test_oos_real_vacuum_server.cpp`](https://github.com/CUBRID/cubrid/blob/ce9d7e6c3b8fa81c0133ada9e6d147650510d055/unit_tests/oos/test_oos_real_vacuum_server.cpp#L318-L347):**
  - A new helper, `marked_deleted_heap_files ()`, parses `xfile_tracker_dump_file_list ()` for `Marked as deleted` heap files.
  - [The test](https://github.com/CUBRID/cubrid/blob/ce9d7e6c3b8fa81c0133ada9e6d147650510d055/unit_tests/oos/test_oos_real_vacuum_server.cpp#L884-L999) now:
    - takes those files as the reuse candidates;
    - creates heaps until one reuses the dropped file, or is a new file, which means every candidate was rejected (bound: `candidates.size () + 1`);
    - releases T and destroys the new heaps in a `scope_exit` guard;
    - waits with the same `vacuum_is_file_dropped (vfid, get_global_oldest_visible ())` check that heap reuse makes.

## Round-1 notes: status at `ce9d7e6c3b`

| Round-1 note | Status | Evidence |
|---|---|---|
| N1: deferred reuse also covers old snapshots | **Fixed** (code comment). The comment is accurate: `compute_oldest_visible_mvccid` takes the minimum over registered snapshots (`mvcc_table.cpp:380-395`). | Source, reviewer + coordinator |
| N2: no scope guard in the test | **Fixed, except on one failure path** (R1) | Source |
| N3: test file needs open PR #8895 to compile | **Open**, by design. #8895 is still OPEN. The replay build again needed its test-only commit `59128a630c`. | Build |
| N4: the 16-iteration loop could pass without examining the dropped file | **Fixed.** With 20 candidates ahead of the dropped file and the fix reverted, the new loop reached the dropped file on its 21st heap and the test failed (probe below). | Execution, level 4 |
| N5 (nit): non-atomic `mvcc_next_id` read | **Fixed.** The wait now uses the same `vacuum_is_file_dropped` check that heap reuse makes. | Source |
| E1 (pre-existing): `file_create ()` VFID reuse checks only the creator's MVCCID | Unchanged, outside the PR's scope. A separate JIRA issue is still recommended. | Round 1 |

## Confirmed findings

None.

## Non-blocking notes (minor)

1. **R1: one failure path still bypasses the guard** (test hygiene; existed before this delta; source level 3, not executed).
   - **Where:** [test:972-975](https://github.com/CUBRID/cubrid/blob/ce9d7e6c3b8fa81c0133ada9e6d147650510d055/unit_tests/oos/test_oos_real_vacuum_server.cpp#L969-L975).
   - **How it happens:** `update_row_to_new_oos ()` holds `ASSERT_EQ`s before its `commit_current_tran ()` (test:453-468). A failing gtest `ASSERT` returns only from that helper. The test body then releases T with `logtb_release_tran_index ()` without aborting it, and sets `t_released = true`, so the guard skips `log_abort`.
   - **Effect:** `logtb_release_tran_index ()` resets `mvccinfo` but does not complete the MVCCID, so T's MVCCID may stay active. Later vacuum-waiting cases in the same binary could then time out. This happens only after an earlier failure.
   - **Fix:** `ASSERT_NO_FATAL_FAILURE (update_row_to_new_oos (...));`, and the same for `insert_row_with_oos` at line 967.
2. **R2: a misleading second failure in the regression case** (diagnostic only; existed before this delta). When `reused_while_t_active` is true, the dropped file is already live as `hfid`. Line 998 then also reports "the dropped heap file was not reused after T ended". Skipping the second phase in that case would keep the failure message clear.
3. **N3 (carried over):** the test needs #8895 to build, and OOS unit tests are not run in GitHub CI. Landing #8895 first is still suggested.

## Safety facts for the delta

| Claim | Fact that supports it | Evidence | Level |
|---|---|---|---|
| The tracker dump selects exactly the items heap reuse can take | Both use the same tracker-item condition: `item->type == FILE_HEAP && item->metadata.heap.is_marked_deleted`. The dump prints it at `file_manager.c:11670-11673`, and reuse filters on it at `10725-10732`. `invalid_only=false` dumps every item. `"%4d\|%4d"` parses with `sscanf ("%d\|%d")`, and the marker sits in the first `fgets (1024)` chunk. | Source; the probe dump found 21 candidates, as expected | 3-4 |
| A new heap with a VFID outside the candidates means every candidate was rejected | `file_tracker_map` visits items in tracker order. The callback sets `*stop` on the first reuse. A reuse error makes `xheap_create` fail, which fails `ASSERT_TRUE (create_heap ())`, so an error never silently falls back to `file_create_heap`. A candidate's header page stays allocated, so `file_create_heap` cannot return a candidate VFID. | Source; the probe with the fix in place: loop 1 made 1 new file | 3-4 |
| The bound `candidates.size () + 1` is enough in both loops | Each iteration that does not end the loop consumes one distinct candidate other than the dropped one. A candidate that stays blocked is skipped, not consumed. | Source; the probe used 21 of 22 iterations | 3-4 |
| Loop 2 cannot fail falsely once the wait succeeds | `m_oldest_visible` never decreases (`mvcc_table.cpp:671` asserts it), and dropped-file entries are never added for this VFID again | Source | 3 |
| No vacuous pass when reuse is disabled | With `PRM_ID_DONT_REUSE_HEAP_FILE=yes`, loop 1 ends at once, but loop 2 then fails at line 998 | Source | 2 |
| The scope guard is sound | The captured state (`t_released`, `new_hfids`) is declared before the guard. The guard runs before `TearDown`. After the swap, `TearDown` destroys `hfid` (the last new heap) and the guard destroys the fixture's own heap, so nothing is destroyed twice. The same `tmpfile`/`fgets`/`scope_exit` pattern already exists at `test_oos_server.cpp:353-364`. | Source | 3 |

## Verification

The coordinator replayed every run in a throwaway worktree: head `ce9d7e6c3b`, plus the test-only commit `59128a630c` from #8895, built as debug_gcc with a scratch install and a scratch `CUBRID_DATABASES`.

| Check | Source change | Result | Artifact |
|---|---|---|---|
| `ctest -R '^test_oos_real_vacuum_reused_heap$' --repeat until-fail:3` | none | **Passed 3/3** (2.3-2.5 s) | [ctest-head.txt](pr-8955-review-a2-evidence/ctest-head.txt) |
| Same test with `src/storage/file_manager.c` reverted to the merge base | fix hunk reverted | **Failed** at test line 977: `vacuum skipped the chain that T's UPDATE dropped in heap file 0\|5440, which reuses the dropped file`. The SIGTRAP is gtest `break_on_failure`, as in round 1. | [ctest-base-hunk-reverted.txt](pr-8955-review-a2-evidence/ctest-base-hunk-reverted.txt) |
| Probe v2, fix reverted: 20 heaps registered before the dropped heap and marked deleted just before its drop | [probe diff](pr-8955-review-a2-evidence/probe-v2-candidates-ahead.diff) + fix hunk reverted | `candidates=21`. Loop 1 reused 20 other candidates, then reused the dropped file on new heap 21 (`reused_while_t_active=1`), and the test failed with the same message. The round-1 16-heap loop would have stopped at 16 and missed it. | [ctest-probe-v2-reverted.txt](pr-8955-review-a2-evidence/ctest-probe-v2-reverted.txt) |
| Probe v2 with the fix | probe diff only | Passed 2/2. The verbose run shows `loop1 new_heaps=1 ... dropped_file_rejected=1`: all 21 candidates were blocked while T was active. It also shows `loop2 total_new_heaps=22 reused_after_t=1`: after T ended, loop 2 consumed the 20 extras and then reused the dropped file. | [ctest-probe-v2-head-verbose.txt](pr-8955-review-a2-evidence/ctest-probe-v2-head-verbose.txt) |
| `cubrid-tc-rules-check --repo <cubrid-testcases> --pr 8955 --base origin/develop --fetch` | `origin/tc/pr-8955` `077622574b` vs `origin/develop` | exit 0, `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped` | [tc-rules-check.txt](pr-8955-review-a2-evidence/tc-rules-check.txt) |
| Same checker on a cubrid-testcases-private-ex checkout | `origin/tc/pr-8955` `b7424c85ff` vs `origin/develop` | exit 0, `PASS` with 1 checker warning: the shell repository has no `sql/rules/writing-rules.md`. This is about which rulebook the checker reads, not a TC breach. | [tc-rules-check-private-ex.txt](pr-8955-review-a2-evidence/tc-rules-check-private-ex.txt) |
| GitHub checks on the head (snapshot) | head `ce9d7e6c3b` | `code-style`, `cppcheck`, `license`, `pr-style`, `memory-monitor-check`, and Greptile passed. `Check TC PRs` failed because the draft TC PRs are open, which is expected until the final merge handoff. No gha-ci build or test run was listed for this head. | `gh pr checks` |

Not run: the SQL, medium, and shell suites, since no gha-ci run exists for this head. They are not needed for a comment-and-unit-test delta, because the production code is byte-identical to round 1 except for the comment.

## Linked TC PR review

| Repository | TC PR | Head | Changed files | Rulebook result |
|---|---|---|---|---|
| CUBRID/cubrid-testcases | #4733 (draft, base `develop`) | `077622574b` (init commit only, unchanged since round 1) | 0 | Reread `sql/AGENTS.md`, `sql/rules/test-perspectives.md`, and `sql/rules/writing-rules.md` at `origin/develop`. The checker passes with 0 files, so there is no label, Coverage line, placement, or known wrong result to judge. |
| CUBRID/cubrid-testcases-private-ex | #5462 (draft, base `develop`) | `b7424c85ff` (init commit only, unchanged since round 1) | 0 | Reread `shell/AGENTS.md`, `shell/rules/test-perspectives.md`, and `shell/rules/writing-rules.md`. No shell TC changed. |

The engine-level GoogleTest is still the right vehicle. The bug needs a transaction that stays active across another transaction's DROP, and the test must inspect OOS chain reclamation, which an SQL or shell TC cannot do. The rulebooks say to close an unchanged draft TC PR (`sql/AGENTS.md` line 51, `shell/AGENTS.md` line 60). The owner's personal policy keeps both TC PRs open until `/cubrid-pr-merge`, and it takes precedence. Rulebook breaches: none.

## Coverage

| Path / invariant | Owner | Evidence | Result |
|---|---|---|---|
| `file_manager.c` comment (10740-10742) | Test-delta reviewer (opus) + coordinator | Source, level 3 | Accurate |
| `marked_deleted_heap_files ()`: format, parse, linkage | Test-delta reviewer | Source, level 3; probe, level 4 | Sound |
| Loop termination and bound | Test-delta reviewer + coordinator probe | Source, level 3; probe in both directions, level 4 | Sound |
| Scope guard, swap with `TearDown`, T release | Test-delta reviewer | Source, level 3 | Sound, except R1 |
| Wait predicate equals the reuse check | Test-delta reviewer | Source, level 3 | Equal |
| Production fix (oldest-visible bound) | Round 1 (two independent reviewers) | Unchanged code; replay level 4 this round | No defect |
| HA, recovery, concurrency of the production change | Round 1 | Code unchanged | No new risk |
| TC PRs | Coordinator | Checker, level 4; rulebooks read | No changes, no breach |

Reviewer dropouts: none. The reviewer rejected 7 hypotheses: a vacuous pass, a misparsed dump, a VFID collision with `file_create`, the bound running out, the predicate and reuse check disagreeing, a double destroy in the guard, and a link failure. Two candidates were kept as non-blocking notes (R1, R2). One reviewer nit about loose comment wording ("a new heap gets a new file meanwhile") is not raised, to avoid going back and forth on wording.

## Budget

- **Mode:** bounded, with no user-supplied absolute budget and no hard cap enforced.
- **Agents:** 1 reviewer (opus, about 100k subagent tokens and 18 tool uses as reported by the harness). A single reviewer was enough for a test-only delta.
- **Coordinator:** one debug build, three incremental rebuilds, and six ctest runs.
- **Targets:** all met.

## Publication notes

- The author is the authenticated account (`vimkim`), so no formal GitHub approval was submitted.
- The round-1 report stays unchanged as the record of `410e32dfd9`.
