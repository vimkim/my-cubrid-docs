# Code review: CUBRID/cubrid PR #8903 (CBRD-28578)

[PR #8903](https://github.com/CUBRID/cubrid/pull/8903), "[CBRD-28578] Drop stale OOS bestspace hints of a destroyed file". This is a self-review run by `cubrid-pr-flow` (attempt 1) with the `cubrid-code-review` skill, on the pinned head.

**Result:** no confirmed defects (`no-confirmed-findings`). Follow-up review is **not** required.
- Both fix sites are correct.
  - (a) The hint drop in `file_destroy` runs before the sectors, and with them the VFID, are released.
  - (b) The drop in `oos_create_file_internal` is a harmless backstop.
- Two reviewers worked independently on different models and both concluded that no actor can add a hint for a destroyed OOS file once (a) has run.
- The new regression tests pass at the head. They fail when the two fix calls are removed.
- There are three non-blocking suggestions (test robustness, a comment, and reclaim-state hygiene) and two pre-existing risks that this PR does not introduce.

## Snapshot

| Item | Value |
| --- | --- |
| Repository | `CUBRID/cubrid` |
| Base (`develop`) | `9506a1b8e2fdfbf7a4f508e9c448e4d6702c14b9` |
| Head | `3c98c488ff9d0776ff124a546c5ad39606ee3f46` |
| Merge base | `9506a1b8e2fdfbf7a4f508e9c448e4d6702c14b9` |
| Comparison | `git diff 9506a1b8e2fdfbf7a4f508e9c448e4d6702c14b9 3c98c488ff9d0776ff124a546c5ad39606ee3f46` |
| Patch SHA-256 | `de1b8b676fff9d89d64cbd29f285e27cd553f6aa3b7be58ae37ff737833ebc74` |
| Changed paths | `src/storage/file_manager.c` (+10), `src/storage/oos_file.cpp` (+30), `src/storage/oos_file.hpp` (+2), `unit_tests/oos/test_oos_remove_file_server.cpp` (+132). No renames, deletions, submodules or binary files. |
| Snapshot date | 2026-12-04 (KST). Base and head were rechecked right before publication and had not moved. |

## What the change does

Before the fix, the OOS bestspace cache (`oos_Bestspace`, in memory, keyed by VFID and by VPID) lost a dropped file's hints only at DROP statement time, in `oos_remove_file`. A vacuum worker that deleted one of the file's chains between the DROP statement and its commit could re-add a hint through `oos_delete_chain` → `oos_stats_update`, and that hint outlived the file.
- A new OOS file that reused the VFID followed the hint.
- `oos_stats_find_page_in_bestspace` fixed the destroyed page with `OLD_PAGE_MAYBE_DEALLOCATED` (`oos_file.cpp:686`). This happens before the ownership check at `oos_file.cpp:728`.
- Bulk destroy only discards buffers, so the disk image is still typed `PAGE_OOS`, and the fix loaded it into a resident BCB.
- The next `file_alloc` of that page with `NEW_PAGE` then tripped the debug assertion in `pgbuf_fix` (`page_buffer.c:2633`).

The fix has two parts:
- **(a)** `file_destroy` calls `oos_bestspace_drop_file` for a permanent `FILE_OOS`. It runs after `pgbuf_discard_pages_of_sectors` and right before `disk_unreserve_ordered_sectors` (`file_manager.c:4284-4289`).
- **(b)** `oos_create_file_internal` calls `oos_stats_del_bestspace_by_vfid` for the new VFID after `log_sysop_commit` (`oos_file.cpp:1235`).

Both reuse the existing `oos_stats_del_bestspace_by_vfid` (`oos_file.cpp:475-498`). It takes only the leaf `bestspace_mutex`, logs nothing, fixes no page and is idempotent.

## Safety facts and effects outside the diff

| # | Safety fact | Owner | Evidence | Level |
| --- | --- | --- | --- | --- |
| S1 | The DROP logs the vacuum dropped-file notification before the OOS file-destroy postpone, and postpones replay in log order. | B, C, coordinator | `heap_file.c:6169` (`vacuum_log_add_dropped_file`) → `:6179` (`heap_oos_remove_file` → `file_postpone_destroy(V)` at `oos_file.cpp:1290`) → `:6185`. `xheap_destroy_newly_created` uses the same order. `log_do_postpone` scans forward (`log_manager.c:8629`). The coordinator read these lines. | 3 |
| S2 | The notification waits for every non-inactive vacuum worker. A worker stays non-inactive until it has finished `vacuum_heap`, including the `RVOOS_RECLAIM_POSTPONE` sysop commits and the inline notified-chain reclaim. So every vacuum hint for V happens before (a). | B, C | `vacuum.c:6798-6815` (the add, then `vacuum_notify_all_workers_dropped_file`). `vacuum.c:6730-6756` and `4512-4528` (the spin). The version is published only in `vacuum_process_log_record` (`4404-4417`), after `vacuum_cleanup_collected_by_vfid`. INACTIVE is set at `3962`, after `vacuum_heap`. The coordinator read `vacuum.c:6795-6815`. | 3 |
| S3 | Vacuum skips the dropped heap's later records by an MVCCID comparison, while a heap or OOS file that later reuses the VFID is still vacuumed. | B, C | `vacuum_find_dropped_file` uses `MVCC_ID_PRECEDES(record_mvccid, dropped.mvccid)`, with the dropped MVCCID taken from `mvcc_next_id` at notify time (`vacuum.c:6800`, about `7089`). `RVOOS_NOTIFY_VACUUM` is keyed by the heap VFID (`oos_file.cpp:4431-4433`). | 3 |
| S4 | User transactions cannot add hints for V after the DROP statement. | B, C | The DROP holds the class lock through commit and its postpones. Every insert-side add site (`oos_file.cpp:755, 962, 2313, 2666, 3327`) needs a class lock. | 3 |
| S5 | A restart rerun of a vacuum `RVOOS_RECLAIM_POSTPONE` after `file_destroy(V)` cannot add a V hint, because the page fix reports the sector as gone. | B, C | `log_recovery_finish_all_postpone` runs transaction postpones before system-tdes postpones (`log_recovery.c:4728-4737`). `oos_fix_expected_chunk` → `pgbuf_fix_if_not_deallocated` checks `disk_is_page_sector_reserved` (`page_buffer.c:16550`), giving `PAGE_GONE`. `oos_stats_update` is reached only after a real `spage_delete`. | 3 |
| S6 | (a) runs while VFID V cannot belong to another file, so it cannot delete a live file's hints. | A, B, C | The drop is before `disk_unreserve_ordered_sectors` (`file_manager.c:4292`). `is_oos` is captured from `fhead` at `:4122`, before the header is unfixed. | 3 |
| S7 | (b) cannot remove a legitimate hint, and it adds no new precondition. | A, B, C | V' is unpublished until `heap_oos_find_vfid_internal` stores it in the heap header under a WRITE latch (`heap_file.c:15064-15116`). `oos_reclaim_note_file_created`, on the next line, already asserts and dereferences `oos_Bestspace`. | 3 |
| S8 | `oos_Bestspace` exists on every path that can reach (a) or (b). | A, B, C | `heap_manager_initialize` (`boot_sr.c:2332`, and the equivalent create and emergency paths) runs before `log_initialize` (`:2482`), so the cache exists during restart recovery. (a) also has a NULL guard (`oos_file.cpp:1303`). | 3 |
| S9 | No lock-order hazard. | A, B, C | All 22 `bestspace_mutex` critical sections in `oos_file.cpp` do only in-memory hash and map work. The only blocking call, `pthread_cond_wait`, releases the mutex. At (a) no page latch is held: `page_fhead` and the ftab pages are already unfixed. | 3 |
| S10 | The new tests exercise the bug path and pass with the fix. | Coordinator | They fail at the head with the fix calls removed and pass at the pinned head (see Verification). | 4 |

**Cost.** `oos_stats_del_bestspace_by_vfid` is O(hints of the file), and the cache is capped at 1000 entries (`OOS_BESTSPACE_CACHE_CAPACITY`). Each OOS file create or destroy adds one short mutex acquisition. That is negligible next to `file_destroy` itself. This comes from reading the code; nothing was measured.

**HA.** Not applicable. No log record, replication item, page format or protocol changes. Only process-local hash state is touched.

## Verification

| Check | Command or source | Result |
| --- | --- | --- |
| Debug build (`debug_gcc`, GCC, `UNIT_TEST_OOS=ON`) at the head | `direnv exec . just configure-build-and-install` | **Inconclusive for the full tree, not caused by this PR.** `test_oos_real_vacuum_server.cpp` and `test_oos_vacuum_server.cpp` fail to compile: `heap_alloc_new_pages` takes a new argument. Both files are identical at base and head (`git diff --quiet 9506a1b8e2 3c98c488ff -- <both>` exit 0), and PR #8895 fixes them, as the PR body states. Every other target built with `cmake --build build_preset_debug_gcc -- -k 0`, and `just install` finished with exit 0. |
| New and existing tests at the head | `ctest --no-tests=error -R '^test_oos_remove_file_server$'` (scratch `$CUBRID` and `$CUBRID_DATABASES` from `cub-workenv init`) | **Pass, 10/10.** `OosHintAddedAfterRemoveIsDroppedAtDestroy`, `OosHintOfReusedVfidIsDroppedAtCreate` and `OosInsertAfterVfidReuseIgnoresHintOfDroppedFile` reported `OK`, not `SKIPPED`, so the VFID was reused in this run. |
| Do the tests catch the bug? | Head with only the two fix calls removed (`oos_bestspace_drop_file (thread_p, *vfid);` in `file_destroy` and the `oos_stats_del_bestspace_by_vfid` call in `oos_create_file_internal`); `libcubrid.so` loaded from the probe build dir via `LD_LIBRARY_PATH`, confirmed with `ldd` | **Fails as expected.** `test_oos_remove_file_server.cpp:357: Failure — bridge_oos_stats_has_bestspace_for_vfid (&oos_vfid) Actual: true, Expected: false`, then the binary stops with `SIGTRAP`. A first probe attempt loaded the installed head `libcubrid.so` because of `LD_LIBRARY_PATH`. It passed and was discarded as invalid. The source was restored and the build directory rebuilt at the head. |
| OOS unit suite at the head | `ctest --no-tests=error -R oos -E '^test_oos_(real_)?vacuum_server$'` | **73/79 passed.** The 6 `Not Run` entries (`test_oos_real_vacuum_{rows,snapshots,latch_timeout,latch_timeout_retry,latch_timeout_shutdown,reclaim_fault}`) all run the `test_oos_real_vacuum_server` binary, which does not compile on develop (see above). |
| Static analysis | `cubrid-static-check 9506a1b8e2… 3c98c488ff…` | 0 new cppcheck, clang-tidy and CPD findings. `file_destroy` CCN went from 34 to 36, below the threshold. |
| Release build (`-Werror`) | not run | Not run. Systems review found no new warning trigger: `is_oos` is always used, the new bridge is inside `#if defined(CUBRID_UNIT_TEST_ENABLED)`, and no redundant declarations were added. CI covers `build (release)`. |
| Concurrent DROP versus vacuum interleaving | not run | Not run. S2 rests on a complete path argument from two independent reviewers (level 3). See the decisive check under Unverified risks. |

## Confirmed findings

None.

## Non-blocking suggestions (minor)

These are not demonstrated defects. They do not block the PR.

1. **M1: the reuse tests can pass without exercising the fix.** `OosHintOfReusedVfidIsDroppedAtCreate` and `OosInsertAfterVfidReuseIgnoresHintOfDroppedFile` call `GTEST_SKIP` when the new file does not land on the old VFID (`test_oos_remove_file_server.cpp` 379-383 and 407-411), and ctest still reports a pass. Their skip branches also leave the synthetic hint behind. Consider looping create and remove until the VFID repeats, or failing visibly. In the skip branch, drop the injected hint with `bridge_oos_stats_del_bestspace_by_vfid`. Both reused the VFID in this run. Reported by A and C.
2. **M2: the comment overgeneralizes.** The new comment at `file_manager.c:4286-4287` says "vacuum was notified of the drop before this destroy". That holds for DROP and `cleanfiledb`. It does not hold for the create-undo path through `file_rv_destroy`, where the drop is harmless only because the file was never published. Consider stating that case. Reported by A, B and C.
3. **M3: the destroy does not forget the reclaim state.** Vacuum can re-create `oos_Reclaim_states[V]` after `oos_remove_file`, through `oos_reclaim_add_if_emptied` (`oos_file.cpp:3731`), just as it re-creates hints. The entry, up to about 4096 VPIDs, stays until V is reused, when `oos_reclaim_note_file_created` replaces it. It costs memory only, because no reader uses a destroyed file's set. Consider calling `oos_reclaim_forget_file` in `oos_bestspace_drop_file`. Reported by A, B and C.

## Unverified risks and pre-existing issues

Neither of these is introduced by this PR, and neither blocks it.

- **P-1 (pre-existing): a failed dropped-file add skips the worker wait.** When `vacuum_add_dropped_file` fails, for example because a dropped-files page cannot be allocated, `vacuum_rv_notify_dropped_file` returns before `vacuum_notify_all_workers_dropped_file` (`vacuum.c:6806-6815`). The destroy then proceeds while a worker may still be in `vacuum_heap` on the heap, so S2 does not hold on that path. The existing code already acknowledges this for the heap bestspace (`heap_bestspace_quiesce`). Here (b) narrows the OOS-hint part of the window. The larger hazard, a worker touching destroyed pages, is outside this PR. Evidence level 2-3. Owners B and C.
- **P-2 (pre-existing, contrived): a restart rerun can follow a re-reserved sector.** A vacuum-sysop reclaim rerun at restart could follow a freed V sector if another recovery-time postpone re-reserved it first. The rerun would delete a stamped chunk in a foreign page and add a V hint, which (b) removes at reuse. Fix direction: check ownership in the reclaim rerun. Evidence level 3. Owner B.
- **Consumer hardening (out of scope).** `oos_stats_find_page_in_bestspace` fixes the hinted page before it checks file ownership (`oos_file.cpp:686` vs `:728`). Any future source of stale hints would bring back the same NEW_PAGE assertion. The PR removes the known sources. It does not harden the consumer. Owner A.
- **Decisive check for S2, optional and not required before merge.** Use a debug server with a fault-injection pause between `spage_delete` and `oos_stats_update` in `oos_delete_chain`, plus a temporary assertion in `oos_stats_add_bestspace` that the VPID's sector is reserved and belongs to the VFID. Loop create/insert/delete/commit/DROP on OOS tables. Expected: the DROP commit blocks in `vacuum_notify_all_workers_dropped_file` during the pause, and no assertion fires.

Dropped candidates:
- **Seat A:** 9 rejected hypotheses (H1-H9): a C-versus-C++ include problem, an undefined symbol, a NULL `oos_Bestspace`, deadlock, deleting a live file's hints, O(all hints) cost, non-idempotence, a bridge mismatch, and registration changes. Each was disproved from source and `compile_commands.json`.
- **Seat B:** 10 rejected, disproved from source.
- **Seat C:** 8 rejected, disproved from source.
- **Coordinator:** one probe attempt invalid (wrong library loaded), replaced by a valid probe.

## Linked testcase PRs

| TC PR | Base | Head | Changed files |
| --- | --- | --- | --- |
| [CUBRID/cubrid-testcases#4662](https://github.com/CUBRID/cubrid-testcases/pull/4662) (`tc/pr-8903`) | `develop` | `c74110b114` | 0 |
| [CUBRID/cubrid-testcases-private-ex#5374](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5374) (`tc/pr-8903`) | `develop` | `185d9e5407` | 0 (`git diff --stat` of merge-base..`origin/tc/pr-8903` is empty) |

I read the rulebooks first: `AGENTS.md`, `sql/AGENTS.md`, `sql/rules/test-perspectives.md` and `sql/rules/writing-rules.md` in `cubrid-testcases`, and `AGENTS.md`, `shell/AGENTS.md` and `shell/rules/*.md` in `cubrid-testcases-private-ex`. Checker output:

```
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/tc-pr-8903 --pr 8903 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8903 (c74110b114) vs origin/develop (merge-base 225a6aea6b)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

Judgment:
- **No CTP testcase changes are required.** Neither TC PR changes a file, so there are no labels, Coverage lines, placement, file split, premises or known wrong results to judge.
- **The bug path is covered by the engine unit tests, not by CTP.** The bug needs a vacuum worker to delete an OOS chain between a DROP statement and its commit. A CTP SQL file cannot order that deterministically. The rulebook warns against relying on timing ("Write queries whose result does not depend on … timing"). The existing `sql/_36_guava/cbrd_26659` OOS cases, which hit the bug only now and then in develop CI, still run in CI.
- **Rulebook conflict.** The rulebooks say to close an unchanged Draft TC PR. The user's personal policy, which takes precedence, keeps both TC PRs open until the final `/cubrid-pr-merge` handoff. No breach was found.

## Coverage

| Path or invariant | Primary owner | Second owner | Result |
| --- | --- | --- | --- |
| `file_manager.c` `file_destroy` hunk and its callers (DROP postpone, create undo, `cleanfiledb`, restart rerun, temp files, tracker reclaim) | A (Systems and Storage) | B, C | Cleared. S6, S8, S9. |
| `oos_file.cpp`: `oos_bestspace_drop_file`, create hunk, bridge; `oos_file.hpp` | A | B, C | Cleared. S7, S8. |
| **Shared Q1:** can any actor add a V hint after (a)? | B (opus) | C (sonnet), independent | Both: no. S1-S5. Level 3. |
| **Shared Q2:** is the (b) drop safe, including create rollback? | B (opus) | C (sonnet), independent | Both: safe and a backstop. S7. |
| Recovery: restart postpone rerun, abort of DROP, idempotence, no logging | B, C | — | Cleared. S5, S8. |
| `unit_tests/oos/test_oos_remove_file_server.cpp` | A | Coordinator replay | Passes at the head and fails without the fix (S10). M1. |
| HA | — | — | Not applicable (see above). |
| Linked TC PRs | Coordinator | — | 0 changed files. Checker PASS. |

The formal model in `cubrid-verify-vacuum-slot-undo` was read by seat C and judged not applicable: it models slot reuse against undo, not VFID or hint lifetime.

## Budget accounting

- **Mode:** bounded. The user gave no absolute budget, and no hard cap was enforced.
- **Agents:**
  - A: Systems and Storage, sonnet.
  - B: Concurrency and Recovery, opus.
  - C: Concurrency and Recovery, sonnet.
- **Targets:** about 40 minutes and a fixed scope per seat.
- **Measured** (harness-reported subagent tokens and wall time):
  - A: 250,235 tokens, 650 s.
  - B: 185,968 tokens, 536 s.
  - C: 368,884 tokens, 769 s.
- No retries or continuations. All three seats met their time target.
- **Coordinator usage:** unknown. It covered the build, test replay, the TC checker and publication.

## Follow-up

Not required. There are no confirmed defects, and no material risk introduced by the PR is left unresolved. M1-M3 are optional cleanups. P-1 and P-2 are pre-existing and belong in separate issues if they are pursued.
