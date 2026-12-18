# Code review of PR #9315 at head 28e0ce64f9 (CBRD-29065), attempt 3

Review goal: the attempt-3 `cubrid-code-review` self-review of [CUBRID/cubrid#9315](https://github.com/CUBRID/cubrid/pull/9315) for `cubrid-pr-flow`. The PR makes a committed OOS reclaim leave and report a chain when it cannot read one of the chain's pages (`ER_IO_READ`), instead of stopping the server. This round re-reviews the PR after the author merged `develop` into it. It also re-checks the linked testcase PRs.

**Main result:** no confirmed P0, P1, P2 or P3 defect. The merge commit `28e0ce64f9` brings in 49 `develop` commits and changes none of the PR's own lines: the PR's patch is the same as at `b3c4b17bbf`, and only the line numbers moved. Two independent reviewers found that the merged `develop` changes leave all eight safety facts of the first review true. The relevant `develop` changes are CBRD-26890 (internal LOB chains whose chunk indexes skip numbers) and CBRD-27508 (writeset labels for parallel HA apply). The four new unit tests pass at the pinned head.

The verdict stays **`needs-decision`**, as in attempt 1. The PR replaces the fail-stop rule of OOS-ADR-0008 decision 3, which the team lead accepted. Its amendment, OOS-ADR-0013, is still `proposed` (proposal branch `CBRD-29065`, `40a25b5`, `status: proposed`). This is a design decision for the team lead, not an implementation bug.

Previous reports:
- Attempt 1, head `4eeae1f7a8`: [pr-9315-review.md](pr-9315-review.md). It defines safety facts S1 to S8, minor findings M1 to M5, and the decision options.
- Attempt 2, head `b3c4b17bbf`: its reviewer finished, but the run stopped before publication. Its findings are summarised in [the attempt-2 section](#attempt-2-head-b3c4b17bbf-not-published-before) below.

## Verdict and follow-up

| Field | Value |
| --- | --- |
| Verdict | **`needs-decision`** (결정 필요) |
| Decision required | Yes. The team lead (`hornetmj`) accepts or rejects OOS-ADR-0013 option A, which this PR implements, against options B and C (listed in [Design decision required](#design-decision-required)). |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Blocking count | 0 |
| Minor findings (non-blocking) | 3: M4, M5 and M6 below. M1, M2 and M3 were fixed in `b3c4b17bbf`. |
| Follow-up review required | **No**, for the code at this head. If the decision picks option B or C, the code changes and the new head needs a fresh review. |
| Formal GitHub review | Not submitted. The PR author (`vimkim`) is the authenticated reviewer account, and GitHub forbids self-`APPROVE` and self-`REQUEST_CHANGES`. |

## Pinned scope

| Item | Value |
| --- | --- |
| PR | CUBRID/cubrid#9315, draft, `vimkim:CBRD-29065` into `develop` |
| Base (develop) | `a26e7785700ed8dbae88500a05887229c8d05bef` |
| Head | `28e0ce64f9f69fab95c4585c51dbdcec2d1d6f76` |
| Merge base | `a26e7785700ed8dbae88500a05887229c8d05bef` |
| Comparison | `git diff a26e7785700ed8dbae88500a05887229c8d05bef 28e0ce64f9f69fab95c4585c51dbdcec2d1d6f76` |
| Patch | 7 files, +517/−44, sha256 `fc8d2820107abdf0ee2c7ccbe3a11602d25ae149ba4221913b4b60f6d1ce80ad` |
| Incremental range | `b3c4b17bbf5a70a95e15d89f95cab591f986b8d5..28e0ce64f9f69fab95c4585c51dbdcec2d1d6f76`: one merge of `origin/develop`, `5c72a93aee..a26e778570`, 49 commits |
| Snapshot | 2026-12-18 KST. The base and head were rechecked against GitHub before publication. |
| Spec | `cubrid-oos-context` `f1234cb` (ADR-0008, accepted); proposal branch `CBRD-29065` `40a25b5` (ADR-0013, `proposed`) |
| TC PRs | CUBRID/cubrid-testcases#5180 (`tc/pr-9315` `89e6a3dcc4`, 0 files changed); CUBRID/cubrid-testcases-private-ex#5927 (`tc/pr-9315` `31d22ac59c`, 0 files changed) |

Changed paths, the same as in attempts 1 and 2:
- `src/storage/oos_file.cpp`
- `src/storage/page_buffer.c`
- `src/storage/page_buffer.h`
- `unit_tests/oos/sql/test_oos_sql_crash_recovery.cpp`
- `unit_tests/oos/test_oos_reclaim.cpp`
- `unit_tests/oos/test_oos_utils.hpp`
- `unit_tests/oos/test_oos_vacuum_server.cpp`

The patch has no renames, deletions, binaries or submodule changes.

## What the incremental range changed

1. **The PR's own patch did not change.** The patch at `b3c4b17bbf` against its merge base `5c72a93aee` and the patch at `28e0ce64f9` against `a26e778570` are the same once the `index` lines and hunk line numbers are masked. `git show --remerge-diff 28e0ce64f9` prints only the commit header, so resolving the merge needed no edits.
2. **`develop` changed `oos_file.cpp` under the PR** in CBRD-26890 (`a26e778570`). Internal LOB values are now LZ4-compressed and stored as OOS chains whose chunk indexes may skip numbers:
   - `oos_chain_insert_skip_to` is new.
   - `oos_collect_chain_prefix` and `oos_read_pull` now accept any growing index, not only the next one.

   CBRD-29134 also removed a license line. None of these hunks touches the PR's `ER_IO_READ` classification, the redo-window wrapper, or the skip and fail-stop helpers.
3. **The only other merged `develop` changes in the PR's dependencies** are these:
   - CBRD-27508 adds the `LOG_DUMMY_WSET_LABEL` record, the replication hooks around system operations in `log_manager.c` and `replication.c`, and the new writeset and applier code.
   - CBRD-28107 changes the redo of the heap redistribute.
   - CBRD-28687 adds `cubrid killtran` handling of prepared 2PC branches.

   `page_buffer.c`, `page_buffer.h`, `file_io.c`, `error_manager.c`, `error_context.cpp`, `vacuum.c` and the heap-header lookup in `heap_file.c` have no `develop` hunk. `vacuum_oos.cpp` changed only its license line.

## Design decision required

The decision is unchanged from attempt 1; see [the attempt-1 report](pr-9315-review.md#design-decision-required) for the evidence. In short:

- ADR-0008 decision 3 (accepted 2026-11-05) stops the server when the reclaim of a committed intent fails, so that a rerun reclaims the chain.
- This PR implements OOS-ADR-0013 option A: on `ER_IO_READ`, it leaves the chain and reports it, both at runtime and in the recovery rerun.
- `ER_IO_READ` is not always permanent. On network or virtualised storage, and after ENOMEM, EAGAIN or a short read (`file_io.c` `fileio_read`), a rerun can succeed. Option A then leaks the chain permanently. It never causes corruption (safety fact S3).
- Before the PR, the base code was worse in recovery. The restart rerun swallowed `ER_IO_READ` as a deallocated page and deleted a prefix of the chain without any report, and the vacuum consumer crash-looped.

Options, from ADR-0013:

- **A (this PR):** leave and report the chain on `ER_IO_READ` everywhere. Approve ADR-0013 and publish it in the specification.
- **A, narrowed:** already done in `b3c4b17bbf`. The comments now say that a rerun "usually" meets the same error and point to ADR-0013 consequence 3 (old M2).
- **B:** stop the server on the first runtime `ER_IO_READ`, so one restart serves as a retry, and leave the chain in the recovery rerun. In vacuum, leave the chain after N failures counted in memory. This needs a code change and a new review.
- **C:** keep ADR-0008 fail-stop everywhere, but make the recovery rerun stop instead of leaking silently, and offer option A behind a hidden system parameter. This needs a code change and a new review.

Who decides: the team lead (`hornetmj`), who approved ADR-0008.

## Confirmed findings

None. Neither reviewer reported a candidate defect, and the coordinator's checks found none.

## Minor findings (non-blocking)

- **M4 (carried over; existing behaviour that the PR narrows).** The redo-window wrapper [`oos_fix_page_if_not_deallocated_in_redo`](https://github.com/CUBRID/cubrid/blob/28e0ce64f9f69fab95c4585c51dbdcec2d1d6f76/src/storage/oos_file.cpp#L3032) turns only `ER_IO_READ` back into an error. Any other failed fix during analysis or redo still reads as a deallocated page: a TDE decryption failure, `ER_PB_ALL_BUFFERS_DIRTY`, or `ER_OUT_OF_VIRTUAL_MEMORY`. For those errors the prefix delete without a report still happens. ADR-0013 decision 2 chooses this scope. Follow-up idea: treat only "sector not reserved" and `ER_PB_BAD_PAGEID` as deallocated.
- **M5 (carried over).** Two test gaps and a weak bound in the test hook:
  - The test hook bounds its array only with `assert (count < PGBUF_TEST_MAX_FAILING_READS)` ([`page_buffer.c:19031`](https://github.com/CUBRID/cubrid/blob/28e0ce64f9f69fab95c4585c51dbdcec2d1d6f76/src/storage/page_buffer.c#L19031)). In a release build with unit tests, arming a ninth page would write past the array. Current tests arm at most two pages.
  - No test covers `ER_IO_READ` in the delete pass.
  - No test covers a stale error left set before a redo-phase fix, which is the reason the wrapper uses `er_stack_push`.
- **M6 (new in attempt 2, P3 or lower).** The test `HeapIntentWhoseHeapHeaderCannotBeReadLeavesAndReportsItsChains` checks only the message prefix "skipped the chains of an intent whose heap header cannot be read", with one chain. It does not check the heap id or the "N chains" count. Optional hardening: also assert `, 1 chains,` or the heap triple.

## Attempt 2 (head `b3c4b17bbf`, not published before)

The attempt-2 reviewer (opus, source only, level 2 to 3) reviewed the delta `4eeae1f7a8..b3c4b17bbf` and found no candidate defect:

- **M1 resolved.** [`oos_rv_reclaim_on_postpone`](https://github.com/CUBRID/cubrid/blob/28e0ce64f9f69fab95c4585c51dbdcec2d1d6f76/src/storage/oos_file.cpp#L5124) now handles an `ER_IO_READ` from the heap-header lookup in its own branch. The branch reports the heap and the number of chains, calls `er_clear`, and appends `LOG_DUMMY_GENERIC` so that the run-postpone system operation is not empty.
  - The comment on [`oos_reclaim_skip_if_permanent`](https://github.com/CUBRID/cubrid/blob/28e0ce64f9f69fab95c4585c51dbdcec2d1d6f76/src/storage/oos_file.cpp#L4965) now says correctly that vacuum defers such a block (CBRD-27933) and does not stop.
  - The format string matches its 10 arguments.
  - The test asserts the new message, which the old code did not print.
- **M2 resolved.** The comment says "usually" and points to OOS-ADR-0013.
- **M3 resolved.** No added line is longer than 120 columns.
- `cubrid-static-check 4eeae1f7a8..b3c4b17bbf` found 0 new issues.

## Safety facts after the merge

Both reviewers re-checked the attempt-1 safety facts against the pinned head, independently: Recovery+OOS on opus, Systems+HA on sonnet.

| # | Safety fact (attempt 1) | After the merge | Evidence at `28e0ce64f9` | Level |
| --- | --- | --- | --- | --- |
| S1 | Only the committed reclaim reaches `oos_fix_page_if_oos` during analysis or redo. | Holds | The sorted call-site lists of all reclaim, intent and page-fix functions are identical at `5c72a93aee` and `a26e778570` (`diff` exit 0). `finish_all_postpone` is at `log_recovery.c:4707`, and the phase switch is at `:955` and `:969`. In `log_recovery.c`, `develop` only added `case LOG_DUMMY_WSET_LABEL`. Killtran's 2PC end runs at runtime. | 3 |
| S2 | The wrapper's predicate is exactly the window in which `pgbuf_fix_if_not_deallocated` swallows errors. | Holds | `log_manager.c:606-616` and `page_buffer.c:16844`; neither line changed in the merge. | 3 |
| S3 | A skipped chain is a leak, never corruption. | Holds | CBRD-26890 changes only the index test in the walk (`oos_file.cpp:4328`): the head must be 0 and each later index higher. Link stamps still choose the slot to follow. The delete pass goes from the tail to the head over the collected list (`:4437`) and never uses `chunk_index`. The `max_chunks` bound comes from the uncompressed length, so a real LOB chain stays under it. | 3 |
| S4 | After a skip, the run-postpone system operation stays non-empty and converges if a crash forces a rerun. | Holds | The skip paths append `LOG_DUMMY_GENERIC` (`oos_file.cpp:5136`, `:5141` and the others). The emptiness assert in `log_sysop_commit_internal` (`log_manager.c:4214-4219`) did not change. The new `LOG_DUMMY_WSET_LABEL` is a no-op in analysis, redo, undo, rollback and postpone, and `log_startof_nxrec` knows its size. | 3 |
| S5 | Vacuum checks `ER_IO_READ` before the transient deferral, and `ER_IO_READ` is not on the transient list. | Holds | `vacuum_oos.cpp` and `vacuum.c` have no logic change. The check order is at `oos_file.cpp:5393-5410`, and `oos_reclaim_error_is_transient` is at `:4994`. | 3 |
| S6 | The wrapper's error-stack handling is balanced, and `er_errid()` sees only this fix's error. | Holds | The wrapper (`oos_file.cpp:3032-3050`), `error_manager.c` and `error_context.cpp` did not change. `ER_IO_READ` is still −13, and catalog set 5, message 13 is intact. | 3 |
| S7 | Production and CI builds do not contain the hook. | Holds | The hook code is byte-identical to `b3c4b17bbf`. The new `UNIT_TEST_LOG_WRITESET`, `UNIT_TEST_LOG_APPLIER` and `UNIT_TEST_HISTOGRAM` options default to OFF and are defined only inside `unit_tests/CMakeLists.txt`, which CMake adds only when a unit-test option is already ON. | 3 (gate), 4 (code identity inherited) |
| S8 | HA is not affected. | Holds | The CBRD-27508 applier dispatch (`log_applier.c:11699-11870`) reads `LOG_SYSOP_END`, `LOG_COMMIT`, `LOG_DUMMY_WSET_LABEL` and a few other types. It never reads `LOG_COMMIT_WITH_POSTPONE`, `LOG_DUMMY_GENERIC` or any `RVOOS_*` reclaim record. `writeset/` and `applier/` contain no OOS or reclaim reference. A skip and a successful reclaim both end in the same `LOG_SYSOP_END_LOGICAL_RUN_POSTPONE`, so the label rule in `repl_finish_sysop` treats them the same. | 3 |

Cleared hypotheses specific to the merge:

- **A new internal-LOB delete path bypasses the classification.** Cleared. All six `internal_lob_delete` callers pass `at_commit=true` (coordinator replay: `evidence/coordinator-replay-merge.txt`). That logs a reclaim intent, so the reclaim runs in `oos_rv_reclaim_on_postpone` or in the vacuum consumer, and both paths classify each `oos_delete` error.
- **A skipped chunk index lets a rerun follow a link into a reused slot, or delete part of a chain.** Cleared. Link stamps, not indexes, decide which slot to follow, and the delete order does not depend on indexes.
- **The new LOB reads (`oos_read_pull`, `internal_lob_read_*`) reach the redo-window wrapper.** Cleared. Recovery code does not call them.
- **The CBRD-28107 redistribute redo or the CBRD-27508 label breaks the system-operation postpone.** Cleared. The redistribute redo does not touch OOS. The label is appended with `LOG_SYSOP_END` under `prior_lsa_mutex`, and every log scanner treats it as a no-op.
- **The PR's four new tests stop taking the bug path after the merge.** Cleared by execution. The tests build chains through the unchanged `oos_insert` path, whose indexes are contiguous. The hook and `page_buffer.c` did not change, and all four tests pass (see below).

Unrelated note from the recovery reviewer, not attributed to this PR: since CBRD-27508, `log_append_repl_sysop_end` calls `logpb_fatal_error` when it runs out of memory. Any system operation that runs a postpone can reach that call. It is a new fail-stop that has nothing to do with `ER_IO_READ`. The reviewer argued it from source only (level 2).

## Coverage and verification

| Path or invariant | Reviewer (model) | Result |
| --- | --- | --- |
| Merge interaction with `oos_file.cpp` reclaim, the redo wrapper, the LOB chains of CBRD-26890 and the postpone system operation (S1 to S6) | Recovery+OOS (opus) | complete, level 3; no candidate |
| Merge interaction with the `page_buffer.c` hook, the error stack, the CMake gate, the test fixtures and the CBRD-27508 HA applier and writeset (S6 to S8) | Systems+HA (sonnet) | complete, level 3 (S7 code identity level 4); no candidate |
| Shared challenge: "Does the develop merge invalidate any of S1–S8, or add a path where ER_IO_READ reaches OOS reclaim or the redo-window wrapper without the PR's classification?" | both, independently (opus, sonnet) | Both answered no, with separate evidence: call-site diff and LOB callers (opus); applier readers and CMake gate (sonnet) |
| PR's own lines | attempts 1 and 2, plus coordinator patch identity | unchanged since `b3c4b17bbf` |
| Spec conformance (ADR-0008 against ADR-0013) | coordinator | needs a decision; ADR-0013 still `proposed` |
| Testcase PRs | coordinator | no TC change; checker PASS on both repositories |

Checks run by the coordinator on the pinned head, with build preset `debug_gcc_unit`:

| Check | Result |
| --- | --- |
| `direnv exec . just configure-build && direnv exec . just install` | Passed (exit 0). There are 15 compiler warnings in the build, none in a changed file. |
| `ctest -R '^(test_oos_reclaim\|test_oos_sql_crash_recovery)$' -V` | Passed: 10/10 and 4/4 gtests. This includes `OosReclaimTest.ChainWithAnUnreadablePageIsLeftAndReportedWhileTheOtherChainsAreReclaimed` and `OosCrashRecoveryTest.RestartRecoveryLeavesAndReportsAChainWithAnUnreadablePage`. |
| `ctest -R '^test_oos_vacuum_server$'` | SIGTRAP in the existing test `OosVacuumCodePathServer.HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute`. Attempt 1 saw the same. |
| The same, with `GTEST_FILTER=-…RejectsShortFieldBeforeAnotherAttribute:…RejectsStubFieldPastRecordEnd` | Passed: 19/19 gtests. This includes `NotifyConsumerLeavesAndReportsAChainWithAnUnreadablePage` and `HeapIntentWhoseHeapHeaderCannotBeReadLeavesAndReportsItsChains`. |
| `cubrid-static-check a26e778570 28e0ce64f9` | 0 new cppcheck, clang-tidy, clone or complexity flags. `pgbuf_claim_bcb_for_fix` CCN 40 → 44 and `oos_rv_reclaim_on_postpone` CCN 19 → 20 stay below the flag threshold. |
| `git show --remerge-diff 28e0ce64f9` | Empty: the merge resolution has no edits. |
| `cubrid-tc-rules-check` on both TC repositories | PASS, 0 TC files (output below). |

The two SIGTRAP tests are not attributed to this PR:
- Both are existing negative tests of `heap_recdes_get_oos_refs`. They feed a malformed record that trips a debug assert.
- The PR's hunks in `test_oos_vacuum_server.cpp` touch only the `OosVacuumHeapSeamServer` fixture: one hook-clearing line in its `TearDown` and the two new tests. The failing tests belong to `OosVacuumCodePathServer`. `heap_file.c` and `heap_oos.cpp` have no PR diff.
- Attempt 1 and the PR body record the same failures at the merge base `5c72a93aee`.

Not run:
- A base-attribution build, for the same reason as in attempt 1: the hook does not exist at the merge base.
- A full 100-test `ctest`. Attempt 1 ran it at `4eeae1f7a8`, and the PR's lines have not changed since.
- A real transient-EIO reproduction (`dm-flakey`).
- CI. The PR is a draft. `cubrid-pr-flow` posted `/run all` on 2026-12-18 at 13:11 UTC, and that run is outside this review.

## Testcase review

Rulebooks read from `origin/develop` of the develop checkouts:
- `sql/AGENTS.md`, `sql/rules/test-perspectives.md` and `sql/rules/writing-rules.md` (cubrid-testcases)
- `shell/AGENTS.md`, `shell/rules/test-perspectives.md` and `shell/rules/writing-rules.md` (cubrid-testcases-private-ex)

```text
$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 9315 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9315 (89e6a3dcc4) vs origin/develop (merge-base bb4257a6bf)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases-private-ex/develop --pr 9315 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9315 (31d22ac59c) vs origin/develop (merge-base 7f746e1d6d)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

Neither TC PR changes a file, so there are no labels, Coverage lines, answer files, placements or file splits to judge.

The absence of a TC is justified:
- The fix is reachable only when a page read fails.
- `sql/rules/test-perspectives.md` sends crash and recovery checks to shell TCs.
- A shell TC could not make a page unreadable without root-level device fault injection (`dm-flakey`). The only in-engine way to fail a read is the page-buffer hook, which is compiled only with `CUBRID_UNIT_TEST_ENABLED`, and CI's `optdebug` build leaves it out.
- The four unit tests cover the runtime, vacuum, heap-header and restart-recovery paths.

No rulebook breach was found.

The sql rulebook says to close a Draft TC PR that holds no change. The user's personal CUBRID policy overrides that rule here: both TC PRs stay open until the final merge handoff (`/cubrid-pr-merge`), which closes them together with the engine merge.

## Budget accounting

| Item | Value |
| --- | --- |
| Mode | Bounded default. No hard cap was enforced; prompt targets only. |
| Reviewers | 2 Claude Code in-process subagents, run in parallel, with no retries. Each had a target of about 40 tool calls and a scope limited to the merge interaction. |
| Recovery+OOS (opus) | 120,006 subagent tokens, 38 tool uses, 196 s. Target met. |
| Systems+HA (sonnet) | 203,282 subagent tokens, 59 tool uses, 330 s. The target was exceeded by about 19 tool uses, mostly on the HA applier. |
| Coordinator | One incremental `debug_gcc_unit` build and install, three focused ctest runs, the static check, the TC checks, the replay and publication. Coordinator usage was not measured. |
| Overshoot | One reviewer exceeded its tool-call target. Account-wide usage cannot be split by agent. |

## Artifacts

The local run directory, which is not published, is `~/.local/state/cubrid-code-review/pr-9315-28e0ce64f9-a3/`. It holds:
- `manifest.md` and `coverage.md`
- the reviewer reports `reviewer-recovery-oos/report.md` and `reviewer-systems-ha/report.md`
- `evidence/`: the patches, build log, ctest logs, static check, TC checks and merge replay

The attempt-2 reviewer report is in `~/.local/state/cubrid-code-review/pr-9315-b3c4b17bbf-a2/`.
