# Code review: CUBRID/cubrid PR #8903 (CBRD-28578), round 2

[PR #8903](https://github.com/CUBRID/cubrid/pull/8903), "[CBRD-28578] Drop stale OOS bestspace hints of a destroyed file". This is a self-review run by `cubrid-pr-flow` (attempt 2) with the `cubrid-code-review` skill, on the pinned head `6fcbb48160`. Round 1 reviewed head `3c98c488ff`: [code-review-pr8903.md](code-review-pr8903.md).

**Result:** no confirmed defects (`no-confirmed-findings`). Follow-up review is **not** required.
- The new commit [`6fcbb48160`](https://github.com/CUBRID/cubrid/commit/6fcbb48160e3da464a56d65d914e1183be3877d5) only rewords one comment and adds test cleanup.
  - It changes no executable engine code.
  - It answers round 1's minors M2 (the `file_destroy` comment) and the cleanup part of M1.
- Round 1 found no blocking defects, so there was no blocking fix to verify. The delta adds no regression.
- `test_oos_remove_file_server` passes 10/10 at the new head, with nothing skipped.
- The static check reports nothing new.
- Three non-blocking minors remain. Two are leftovers of M1 and M2, and M3 is unchanged.

## Snapshot

| Item | Value |
| --- | --- |
| Repository | `CUBRID/cubrid` |
| Base (`develop`) | `9506a1b8e2fdfbf7a4f508e9c448e4d6702c14b9` (unchanged since round 1) |
| Head | `6fcbb48160e3da464a56d65d914e1183be3877d5` |
| Merge base | `9506a1b8e2fdfbf7a4f508e9c448e4d6702c14b9` |
| Previous reviewed head | `3c98c488ff9d0776ff124a546c5ad39606ee3f46` |
| Comparison (full) | `git diff 9506a1b8e2fdfbf7a4f508e9c448e4d6702c14b9 6fcbb48160e3da464a56d65d914e1183be3877d5`, SHA-256 `faec8a40d9325baaa827ef48089d99a913c82391c985e2c6dc5c0fea32122028` |
| Comparison (incremental) | `git diff 3c98c488ff9d0776ff124a546c5ad39606ee3f46 6fcbb48160e3da464a56d65d914e1183be3877d5`, SHA-256 `bf421b01213ef3c487e391a9bcbca95f20a114b2f88bdf19107ca1b3f0aba79a` |
| Changed paths (full PR) | `src/storage/file_manager.c` (+11), `src/storage/oos_file.cpp` (+30), `src/storage/oos_file.hpp` (+2), `unit_tests/oos/test_oos_remove_file_server.cpp` (+135). No renames, deletions, submodules or binary files. |
| Changed paths (delta) | `src/storage/file_manager.c` (comment, +2 −1), `unit_tests/oos/test_oos_remove_file_server.cpp` (+3) |
| Snapshot date | 2026-12-05 (KST). Base and head were rechecked right before publication and had not moved. |

## What the delta changes

1. **`file_destroy` comment** ([`file_manager.c:4286-4288`](https://github.com/CUBRID/cubrid/blob/6fcbb48160e3da464a56d65d914e1183be3877d5/src/storage/file_manager.c#L4286-L4288)). It now separates the cases:
   - On DROP and `cleanfiledb`, vacuum was notified first.
   - On the undo of a create, the file was never published.
2. **Test cleanup** ([`test_oos_remove_file_server.cpp:383-384`](https://github.com/CUBRID/cubrid/blob/6fcbb48160e3da464a56d65d914e1183be3877d5/unit_tests/oos/test_oos_remove_file_server.cpp#L383-L384)):
   - When `OosHintOfReusedVfidIsDroppedAtCreate` skips because the VFID was not reused, it removes the hint it injected for `old_vfid`.
   - The commit adds the declaration of the existing bridge `bridge_oos_stats_del_bestspace_by_vfid`.

## Checks of the delta

- **The comment holds for every caller that reaches a permanent `FILE_OOS`.** Evidence level 3: a complete source argument at the pinned head.
  - **DROP and `xheap_destroy_newly_created`:** `vacuum_log_add_dropped_file` is logged before `heap_oos_remove_file` (`heap_file.c:6169`→`6179`, `6220`→`6227`). Postpones replay forward. The notify waits for running workers (`vacuum.c:6773-6811`).
  - **`cleanfiledb` (`file_delete_invalid_file`):** it calls `vacuum_notify_dropped_file` on the OOS VFID itself (`file_manager.c:11895`) before `file_destroy` (`:11906`), in one sysop.
  - **Create undo (`file_rv_destroy`):** it runs only if the outer sysop aborts. The heap header write latch is held and `oos_vfid` is not yet stored (`heap_file.c:15065-15116`). After `LOG_SYSOP_END_COMMIT`, a later abort does not undo the create.
  - **Restart rerun:** same order as DROP. No workers run yet, and `oos_bestspace_drop_file` returns early when the cache is absent.
  - `file_tracker_reclaim_marked_deleted`, `file_tracker_item_delete_target_file` and temp-file callers never reach a permanent `FILE_OOS`.
  - One wording imprecision: on DROP, the notification names the heap VFID, not the OOS VFID. Vacuum reaches OOS only through heap records filtered by the heap VFID (`oos_file.cpp:4431`, `vacuum.c:4403-4431`), so the safety statement holds. No change requested.
- **The test cleanup is correct.**
  - `oos_stats_del_bestspace_by_vfid` (`oos_file.cpp:475-498`) removes every hint keyed by `old_vfid`. That file was destroyed and committed, and the branch runs only when `new_vfid` differs, so only the injected hint goes.
  - The bridge declaration matches its definition (`oos_file.cpp:5006`, under `CUBRID_UNIT_TEST_ENABLED`, unchanged since base). `test_oos_growth_sweep.cpp:47` declares it the same way.
  - `OosInsertAfterVfidReuseIgnoresHintOfDroppedFile` needs no such cleanup. Its hint is injected before the commit, and `file_destroy` drops it at the commit.
- **Formatting:** `indent` and `astyle` probes on scratch copies show no diff.

## Verification

| Check | Result |
| --- | --- |
| Build (`debug_gcc`, targets `cubrid` and `test_oos_remove_file_server`) at `6fcbb48160` | Exit 0 |
| `ctest -R 'test_oos_remove_file_server\|oos_setup_db\|oos_cleanup_db' -V` with `libcubrid.so` from the build directory (checked with `ldd`) | 3/3 ctest tests passed. 10/10 gtest cases OK, including the three CBRD-28578 tests. None skipped, so the VFID was reused and the new skip-branch cleanup was not exercised. |
| `cubrid-static-check 9506a1b8e2 6fcbb48160` | 0 new cppcheck, clang-tidy, clone or complexity findings. `file_destroy` CCN 34→36 is below the flag threshold. |
| Round 1 evidence that still applies (no production code changed since) | The new tests fail without the two fix calls (assert at `:357`, then SIGTRAP) and pass with them. OOS suite 73/79 (the 6 Not Run use `test_oos_real_vacuum_server`, which does not compile on develop; PR #8895 fixes it). |

## Confirmed findings

None.

## Non-blocking suggestions (minor)

These are leftovers of round 1's minors. They are not new style requests.

1. **M2 (leftover): the twin comment still overgeneralizes.** The doc comment of `oos_bestspace_drop_file` ([`oos_file.cpp:1296-1298`](https://github.com/CUBRID/cubrid/blob/6fcbb48160e3da464a56d65d914e1183be3877d5/src/storage/oos_file.cpp#L1296-L1298)) still says "file_destroy calls it after vacuum is notified of the drop". That is not true on the create-undo path. Align it with the new `file_manager.c` wording, or point to it. Coordinator-verified.
2. **M1 (leftover): the reuse tests can still pass by skipping.**
   - `OosHintOfReusedVfidIsDroppedAtCreate` and `OosInsertAfterVfidReuseIgnoresHintOfDroppedFile` call `GTEST_SKIP` when the VFID is not reused, and ctest counts that as passed.
   - The VFID was reused in both rounds' runs.
   - Optional: fail, or retry, if CI must prove the create-time drop every run.
3. **M3 (unchanged): reclaim state is not forgotten at destroy.**
   - `oos_Reclaim_states[V]` can outlive the file on create undo and `cleanfiledb`.
   - The next create of V overwrites it (`oos_file.cpp:1236`, `1483-1496`), so the cost is bounded memory only.

## Unverified risks and pre-existing issues

Unchanged from round 1 ([details](code-review-pr8903.md#unverified-risks-and-pre-existing-issues)). None is introduced by this PR.
- **P-1:** a failed `vacuum_add_dropped_file` skips the worker wait.
- **P-2:** a restart rerun can follow a re-reserved sector (contrived).
- **Consumer hardening:** the hint page is fixed before the ownership check.

Dropped candidates (6, all from the delta reviewer, disproved from source):
- The comment misdescribes DROP.
- Create undo can run after the file is published.
- The skip cleanup can remove a live file's hints.
- The third test leaks a hint.
- A bridge signature or `#if` mismatch.
- A formatting regression.

## Linked testcase PRs

| TC PR | Base | Head | Changed files |
| --- | --- | --- | --- |
| [CUBRID/cubrid-testcases#4662](https://github.com/CUBRID/cubrid-testcases/pull/4662) (`tc/pr-8903`) | `develop` | `c74110b114` (unchanged since round 1) | 0 |
| [CUBRID/cubrid-testcases-private-ex#5374](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5374) (`tc/pr-8903`) | `develop` | `185d9e5407` (unchanged since round 1) | 0 (`git diff --stat` of merge-base..`origin/tc/pr-8903` is empty) |

I read the rulebooks first: `sql/AGENTS.md`, `sql/rules/test-perspectives.md` and `sql/rules/writing-rules.md` in `cubrid-testcases`, and `shell/AGENTS.md` and `shell/rules/*.md` in `cubrid-testcases-private-ex`. Checker output:

```
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/develop --pr 8903 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8903 (c74110b114) vs origin/develop (merge-base 225a6aea6b)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit 0
```

Judgment:
- **No CTP testcase changes are required.** Neither TC PR changes a file, so there are no labels, Coverage lines, placement, file split, premises or known wrong results to judge.
- **The bug path is covered by engine unit tests.** The race between DROP and vacuum cannot be ordered in a CTP SQL file. The sql rules forbid results that depend on timing, and the shell rules apply only to changed TCs.
- **Rulebook conflict.** The rulebooks say to close an unchanged Draft TC PR. The user's personal policy, which takes precedence, keeps both open until `/cubrid-pr-merge`. No breach was found.

## Coverage

| Path or invariant | Owner | Result |
| --- | --- | --- |
| Delta: `file_manager.c` comment, against every `file_destroy` caller | Delta reviewer (sonnet), coordinator spot-check of `cleanfiledb` | Cleared. Level 3. |
| Delta: `test_oos_remove_file_server.cpp` skip cleanup and bridge | Delta reviewer, coordinator replay | Cleared. Test passes 10/10. |
| `oos_file.cpp` doc comment (M2 twin) | Delta reviewer, coordinator read | Minor 1. |
| Unchanged hunks (`oos_file.cpp` fix sites, `oos_file.hpp`, the `file_destroy` code) | Round 1 seats A, B, C | Round-1 result stands. The bytes are identical between `3c98c488ff` and `6fcbb48160`. |
| HA, storage performance | — | Not applicable. The delta changes no executable engine code. |
| Linked TC PRs | Coordinator | 0 changed files. Checker PASS. |

## Budget accounting

- **Mode:** bounded. The user gave no absolute budget, and no hard cap was enforced.
- **Agent:** one combined delta reviewer (systems, concurrency and recovery), sonnet, with a target of about 120k tokens and 10 minutes.
  - Measured: 188,721 harness-reported tokens and 382 s.
  - The reviewer estimated about 95k for its own reasoning.
  - Over the token target. Within the time target. No retries.
- **Reduced diversity:** the delta is comment and test only, so no second independent seat was assigned. Round 1's two-model shared challenge covers the unchanged safety argument.
- **Coordinator usage:** unknown. It covered the build, ctest, static check, TC checker and publication.

## Follow-up

Not required. There are no confirmed defects, and no material risk introduced by the PR is left unresolved. Minors 1-3 are optional. P-1 and P-2 are pre-existing.
