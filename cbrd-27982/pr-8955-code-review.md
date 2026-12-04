# Code review: CUBRID/cubrid#8955 (CBRD-27982) at `410e32dfd9`

Review goal: check that PR #8955 stops a new heap from reusing a dropped `FILE_HEAP` file while a transaction older than the drop can still write it. Also check that the change adds no defect in concurrency, recovery, storage, or the build.

**Result: no confirmed defect in the changed code.** The new reuse check relies on one safety fact: the global oldest-visible MVCCID never exceeds the MVCCID of any transaction that can still log a record. Two reviewers on different models established this fact independently from source. A coordinator replay ran the PR's regression test against the real engine. It passes at the PR head and fails when only the `file_manager.c` hunk is reverted.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no**. Coverage of the changed paths is complete, and no material risk remains unverified. The non-blocking notes and pre-existing issues below are optional follow-ups. |
| Findings | P0 0, P1 0, P2 0, P3 0 (5 non-blocking notes) |
| Repository / PR | [CUBRID/cubrid#8955](https://github.com/CUBRID/cubrid/pull/8955), draft, base `develop` |
| Base (`develop`) | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` |
| Head | `410e32dfd910269b720a9b11b95305ebd1307a35` |
| Merge base | `64f49d205457b91858c125c99513f1e372ef15ef` |
| Comparison | `git diff 64f49d205457b91858c125c99513f1e372ef15ef 410e32dfd910269b720a9b11b95305ebd1307a35` (patch SHA-256 `b45bea20829ee63938d72c03e25036cae50f82be48e9bb6da65caedef30bba0a`) |
| Snapshot | 2026-12-04; the head and base were rechecked as unchanged before publication |
| Linked TC PRs | [cubrid-testcases#4733](https://github.com/CUBRID/cubrid-testcases/pull/4733) and cubrid-testcases-private-ex#5462: 0 changed files |

## The change

[`file_tracker_item_reuse_heap ()`](https://github.com/CUBRID/cubrid/blob/410e32dfd910269b720a9b11b95305ebd1307a35/src/storage/file_manager.c#L10738-L10756) (SERVER_MODE) decides whether a marked-deleted `FILE_HEAP` file may back a new heap. It asks `vacuum_is_file_dropped (vfid, mvccid)`, which returns true when the dropped-file list holds `(vfid, D)` with `mvccid < D`. Vacuum skips every record of that VFID whose MVCCID precedes `D`.

- **Base:** `mvccid` is the creating transaction's own MVCCID (`logtb_get_current_mvccid`, which also assigns one when the transaction has none).
- **Head:** `mvccid` is `log_Gl.mvcc_table.get_global_oldest_visible ()`. The file is reused only when no active transaction or snapshot predates `D`.

The PR also adds the GoogleTest `OosRealVacuum.PreDropTransactionUpdateInNewHeapIsReclaimed` and registers it as ctest `test_oos_real_vacuum_reused_heap`.

## Confirmed findings

None.

## Non-blocking notes (minor)

These have no demonstrated wrong behavior and do not block the merge.

1. **N1: deferred reuse is wider than "active writers" (design note, code-derived, not measured).** A long read-only or snapshot-holding transaction also pins `oldest_visible` below `D`, as does the freeze at `locator_sr.c:14926`. Reuse then waits for it, and each `CREATE` of a `DONT_REUSE_OID` table falls back to `file_create_heap`.
   - While reuse is blocked, every marked-deleted item is scanned under the tracker head-page write latch ([`file_manager.c:10741-10756`](https://github.com/CUBRID/cubrid/blob/410e32dfd910269b720a9b11b95305ebd1307a35/src/storage/file_manager.c#L10741-L10756), `file_tracker_map` 10599-10656). Each scan walks the dropped-file pages, which are never cleaned in SERVER_MODE (only the SA `xvacuum` calls `vacuum_cleanup_dropped_files`, `vacuum.c:1112`).
   - Growth is bounded by the CREATE count during the blocked window. The files are not leaked: each becomes reusable once `oldest_visible >= D`.
   - The PR text says "transactions that got their MVCCID before the drop". The actual condition also covers older snapshots. Consider stating that in the PR or a code comment.
2. **N2: the new test has no scope guard.** A fatal `ASSERT_*` after T is created ([test lines 849-936](https://github.com/CUBRID/cubrid/blob/410e32dfd910269b720a9b11b95305ebd1307a35/unit_tests/oos/test_oos_real_vacuum_server.cpp#L849-L936)) leaves T's transaction index active and skips destroying `new_hfids`. Sibling tests wrap the extra transaction in `scope_exit` (`test_oos_update_reuse_server.cpp:460-471`, `681-696`). This affects test hygiene only.
3. **N3: the regression test is not enforceable yet.** `test_oos_real_vacuum_server.cpp` does not compile at the merge base or at the head without open PR #8895. Its `heap_alloc_new_pages` calls pass 5 arguments, while `heap_file.h:886` declares 6 since #8251. This breakage predates the PR, which already discloses it. The OOS unit tests are not part of GitHub CI (`docs/build.md:34`), so CI cannot gate this test either. Landing #8895 first is suggested.
4. **N4: test sensitivity window.** The 16-iteration bound could pass vacuously only if 16 or more leftover reusable heaps sorted ahead of the dropped VFID, which requires a dirty `unittestdb`. No change is needed for a fresh fixture database.
5. **N5 (nit): non-atomic read in the test.** The test reads `log_Gl.hdr.mvcc_next_id` directly, while `vacuum.c` uses `ATOMIC_LOAD_64`. The file already reads `log_Gl.hdr` this way elsewhere.

## Pre-existing issues (not attributed to this PR)

- **E1: `file_create ()` VFID reuse uses only the creator's MVCCID** ([`file_manager.c:3432-3446`](https://github.com/CUBRID/cubrid/blob/410e32dfd910269b720a9b11b95305ebd1307a35/src/storage/file_manager.c#L3424-L3466)). This applies to destroyed files (`REUSE_OID` heaps, B-trees, OOS). A transaction older than the drop that writes a new file with a recycled VFID would have its records skipped by vacuum, the same shape as CBRD-27982. The PR body scopes this out on purpose: swapping in `oldest_visible` there can leave no candidate and hit `assert_release (false)` / `ER_FAILED` at 3459-3464. Evidence level 2, not executed. **A separate JIRA issue is recommended.** A cheap probe: a copy of this PR's test that drops a `reuse_oid` heap and loops `xheap_create` until the VFID matches while T is active.
- **E2: dropped-entry add failure.** If `vacuum_add_dropped_file` fails at the drop postpone (`vacuum.c:6807-6818`), `RVHF_MARK_DELETED` still makes the heap reusable with no entry. This is reachable only on a dropped-files page fix or allocation failure, and the head and base behave alike. Evidence level 2.

## Safety facts and effects outside the diff

| Effect | Fact that makes it safe | Evidence | Level |
|---|---|---|---|
| The new check must never allow reuse that a transaction older than `D` can write into | `get_global_oldest_visible ()` ≤ every MVCCID that can still be logged. An MVCCID is "active" from `get_new_mvccid` (`mvcc_table.cpp:582-591`, increment under lock, no separate publish step) until `complete_mvcc`. The lowest active value only advances after completion (`mvcc_table.cpp:141-158`, `536-556`). Snapshots only lower the minimum (`371-430`). The cached value only grows and lags low (`664-676`). | Source, both reviewers independently; coordinator check | 3 |
| Commit-postpone window (`RVOOS_NOTIFY_VACUUM` logged after `complete_mvcc`) | A committing transaction keeps its lowest-visible ≤ its own MVCCID until after LOG_COMMIT (`mvcc_table.cpp:514-528`, `log_manager.c:6082-6087`), and postpones run before that (`log_manager.c:5516`, `5533`) | Source | 3 |
| Startup / first boot | `m_oldest_visible` starts at `MVCCID_NULL` (`mvcc_table.cpp:173`), and `MVCC_ID_PRECEDES (0, D)` is true (`mvcc.h:144`), so reuse is blocked until vacuum's first update (the conservative direction) | Source | 2 |
| Dropped entry visible whenever the tracker mark is visible | `xheap_destroy_newly_created` logs the `RVVAC_NOTIFY_DROPPED_FILE` postpone before `RVHF_MARK_DELETED` (`heap_file.c:6220` vs `6233`). Postpones run in log order, and the reuse reads the tracker under a write latch and then the dropped-files page. The base has the same ordering. | Source | 2-3 |
| Removing the old side effect (assigning the creator an MVCCID and taking its self-lock under the tracker latch) | Nothing after the reuse reads the creator's MVCCID (`heap_reuse` resets `max_mvccid`, and the redo records are physical). Any MVCCID assigned later is ≥ `D` because MVCCIDs are monotonic and redo raises `mvcc_next_id` past `D` (`vacuum.c:6596-6601`). The new check blocks a superset of what the base blocked. | Source | 3 |
| Recovery | The decision runs inside the `heap_create_internal` system operation and is never logged or replayed. The undo of `RVFL_TRACKER_HEAP_REUSE` (`recovery.c:238-243`) is unchanged. | Source | 2 |
| Cost | `get_global_oldest_visible ()` is a single atomic load (`mvcc_table.cpp:658-660`), and the patch takes no new lock or latch | Source | 2 |
| `disable_vacuum=yes` | `vacuum_is_file_dropped` returns false early (`vacuum.c:7016-7020`); behavior is unchanged | Source | 2 |
| Build variants and style | The variable and its use are both inside `#if defined (SERVER_MODE)`. `log_impl.h` is already included. The call needs no `INDENT-OFF`, and seven unwrapped precedents exist. GNU `indent` and `astyle` with the `codestyle.sh` flags produce 0 diff lines. GitHub `code-style`, `cppcheck`, and the gha-ci debug and release builds pass. | Formatter runs; CI | 4 |
| The fix stops the reported leak | The regression test passes at head and fails with only the hunk reverted (see Verification) | Coordinator replay | 4 |

Unproven safety facts: none material. The oldest-visible bound has no dedicated concurrency stress probe. A passing stress run would not prove the absence of a race anyway, and two independent source arguments reach the same conclusion.

## Verification

| Check | Revision / config | Result | Artifact |
|---|---|---|---|
| `ctest -R '^test_oos_real_vacuum_reused_heap$' --repeat until-fail:3` | head `410e32dfd9` + #8895 test-only fix (`59128a630c`, 4 lines in two unit-test files), debug_gcc, scratch install and scratch `CUBRID_DATABASES` | **Passed 3/3** (2.1-3.2 s each) | [ctest-head.txt](pr-8955-review-evidence/ctest-head.txt) |
| Same test with `src/storage/file_manager.c` reverted to the merge base (test kept) | `9c9575a6ee` (local replay commit) | **Failed** at test line 916: `vacuum skipped the chain that T's UPDATE dropped in heap file 0\|5440, which reuses the dropped file` | [ctest-base-hunk-reverted.txt](pr-8955-review-evidence/ctest-base-hunk-reverted.txt) |
| gdb on the failing base run | same | The SIGTRAP comes from gtest `break_on_failure` (set at `test_oos_real_vacuum_server.cpp:2389`) at the line 916 expectation, not from an engine assert | [gdb-base-sigtrap-excerpt.txt](pr-8955-review-evidence/gdb-base-sigtrap-excerpt.txt) |
| `cubrid-tc-rules-check --repo <cubrid-testcases> --pr 8955 --base origin/develop --fetch` | `origin/tc/pr-8955` `077622574b` vs `origin/develop` | exit 0, `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped` | [tc-rules-check.txt](pr-8955-review-evidence/tc-rules-check.txt) |
| GitHub checks on the head (snapshot) | head `410e32dfd9` | `code-style`, `cppcheck`, `license`, `pr-style`, and gha-ci build debug and release passed. `test_medium`, `test_shell`, `test_sql`, and `test_sql_by_cci` were pending. `Check TC PRs` failed because the draft TC PRs are open, which is expected until the final merge handoff. | `gh pr checks` |

Not run: SQL, medium, and shell suites (CI was pending at the snapshot), and the E1 probe (pre-existing, outside the PR's scope).

## Linked TC PR review

| Repository | TC PR | Head | Changed files | Rulebook result |
|---|---|---|---|---|
| CUBRID/cubrid-testcases | #4733 (draft, base `develop`) | `077622574b` (init commit only) | 0 | Read `sql/AGENTS.md`, `sql/rules/test-perspectives.md`, and `sql/rules/writing-rules.md` at `origin/develop`. The checker passes with 0 files. Nothing to judge for labels, Coverage, placement, or known wrong results. |
| CUBRID/cubrid-testcases-private-ex | #5462 (draft, base `develop`) | `b7424c85ff` (init commit only) | 0 | Read `shell/AGENTS.md`, `shell/rules/test-perspectives.md`, and `shell/rules/writing-rules.md`. No shell TC is changed. |

The bug needs a transaction that stays active across a DROP in another transaction, plus inspection of OOS chain reclamation. The SQL rulebook routes concurrency to isolation and engine internals to other suites (`sql/rules/test-perspectives.md`, "Put a check that sql cannot run into a category that can"). The engine-level GoogleTest is therefore a reasonable vehicle. The rulebooks say to close an unchanged draft TC PR. The owner's personal policy instead keeps both TC PRs open until `/cubrid-pr-merge`, and that policy takes precedence. Rulebook breaches: none.

## Coverage

| Path / invariant | Primary reviewer | Evidence | Result |
|---|---|---|---|
| `src/storage/file_manager.c` hunk: oldest-visible bound and dropped-file semantics | Concurrency + recovery (opus) | Source, level 3 | No defect |
| Same hunk: C/C++ variants, includes, style, cost, latching | Systems + storage (sonnet) | Source, level 2; formatter runs, level 4 | No defect |
| **Shared question**: is `oldest_visible` ≤ every loggable MVCCID, including in-flight assignment, stale cache, and sub-MVCCIDs? | Both (opus, sonnet), independently | Both answered yes, with matching source paths (`mvcc_table.cpp` 141-158, 371-430, 582-591, 664-676) | Cleared at level 3 |
| Drop/reuse ordering, abort, crash restart | Concurrency + recovery | Source, level 2-3 | No new risk |
| `unit_tests/oos/test_oos_real_vacuum_server.cpp` new test | Systems + storage | Source, level 2-3; coordinator replay, level 4 | Exercises the bug path; N2-N5 |
| `unit_tests/oos/CMakeLists.txt` registration | Systems + storage | Source, level 2 | Consistent with siblings |
| HA | Not applicable | The change adds no log record type or field and changes no replication item. The reuse decision is local to the node that runs `CREATE TABLE`, and the slave replays DDL as SQL through applylogdb and decides locally. | n/a |
| TC PRs | Coordinator | Checker, level 4; rulebook read | No changes, no breach |

Reviewer dropouts: none. Dropped candidates: concurrency reviewer 8 hypotheses rejected (in-flight MVCCID, stale cache, commit-postpone window, sub-MVCCID, later creator MVCCID, mark-before-entry, restart at 0, 2PC). Systems reviewer 9 rejected (lock cost, bound violation, latch order, initial NULL, SA/CS break, indent, phase-1 flakiness from cleanup, index switching, removed MVCCID allocation). All were disproven by source paths, not left unverified.

## Budget

- Mode: bounded. No user-supplied absolute budget; no hard cap enforced, and overshoot was possible.
- Agents: 2 reviewers (opus about 147k subagent tokens and 43 tool uses; sonnet about 251k subagent tokens and 76 tool uses, as reported by the harness), with no retries. The coordinator ran one debug build, a scratch install, two ctest runs, and one gdb run.
- Per-agent attribution beyond the harness-reported totals is unknown. Both targets (a finite question list) were met.

## Publication notes

- The author is the authenticated account (`vimkim`), so no formal GitHub approval was submitted. The review result appears only as a PR comment.
