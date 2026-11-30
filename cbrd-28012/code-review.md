# Code review: CUBRID PR #8841 (CBRD-28012)

**Change:** resolve the OOS file of a non-MVCC reclaim intent at commit instead of under heap page latches.

**Goal.** Run the self-review gate of `cubrid-pr-flow` (attempt 1) on PR [CUBRID/cubrid#8841](https://github.com/CUBRID/cubrid/pull/8841) at its pinned head. The review looks for defects the change introduces or exposes. It covers concurrency, recovery, storage, and HA.

**Main result.**
- No defect is confirmed in the inspected scope.
- The fix does what it claims at the DML side. `heap_oos_delete_unreferenced` no longer fixes the heap header while the caller holds heap data pages.
- A two-thread probe against the real implementation reproduces the CBRD-28012 latch state. At head the eager entry point returns in 0 ms. The base-equivalent header lookup in the same state hits the page-latch timeout assert.
- Two reviewers on different models answered the key boundary question independently and reached the same answer. With logging enabled, the commit-time lookup never runs while the thread still holds a heap page.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no**. The remaining items are non-blocking suggestions (see [Non-blocking suggestions](#non-blocking-suggestions)). |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Non-blocking suggestions | 5 |

## Pinned snapshot

| Field | Value |
|---|---|
| Repository | CUBRID/cubrid, PR #8841, head branch `CBRD-28012` → base `develop` |
| base_sha | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| merge_base_sha | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` (same as base) |
| head_sha | `959cd7b7aba5d9e292cc3edf640574f6cfe4222a` |
| Comparison | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 959cd7b7aba5d9e292cc3edf640574f6cfe4222a` |
| Patch SHA-256 | `b767b617403311ff069ad778b5857a9eef0093d38ad26dd932665f11429e198c` |
| Changed files | 5 files, +174/−62 |
| Snapshot date | 2026-11-30 |

The five changed files:
- `src/storage/heap_oos.cpp`
- `src/storage/oos_file.cpp`
- `src/storage/oos_file.hpp`
- `unit_tests/oos/test_oos_eager_diagnostics.cpp`
- `unit_tests/oos/test_oos_reference_errors.cpp`

The diff has no renames, deletions, binaries, or submodule changes.

## What changed

- [`heap_oos_delete_unreferenced`](https://github.com/CUBRID/cubrid/blob/959cd7b7aba5d9e292cc3edf640574f6cfe4222a/src/storage/heap_oos.cpp#L1071-L1083) no longer calls `heap_oos_find_vfid`. That function used an unconditional heap-header latch, taken while the callers in `heap_file.c` held the home page and, for a relocated record, the forward page. The function now calls the new `oos_log_heap_reclaim_intent`. That call logs `RVOOS_RECLAIM_POSTPONE` with a NULL `oos_vfid` and the heap `HFID`. The payload layout is unchanged, because `heap_hfid` was already a field.
- [`oos_rv_reclaim_on_postpone`](https://github.com/CUBRID/cubrid/blob/959cd7b7aba5d9e292cc3edf640574f6cfe4222a/src/storage/oos_file.cpp#L4188-L4240) resolves a NULL `oos_vfid` through `oos_resolve_intent_vfid`. The lookup runs after interrupts are disabled and with the forced latch wait.
  - A failed header read is a fail-stop. Restart recovery reruns the postpone.
  - A heap without an OOS file returns `ER_HEAP_OOS_CORRUPTED_RECORD`. That error is reported and skipped, the chain is left, and a `LOG_DUMMY_GENERIC` record keeps the run-postpone sysop non-empty.
- The dump function now also prints the heap id.

## Safety facts and effects outside the diff

| ID | Safety fact | Owner(s) | Evidence | Level | Result |
|---|---|---|---|---|---|
| SF-1 | With logging on, a NULL-VFID `RVOOS_RECLAIM_POSTPONE` runs only at transaction commit (`log_tran_do_postpone` from `log_commit_local`), at restart rerun, or attached up to the transaction. It never runs at a sysop commit that still holds heap pages. | concurrency-systems (opus), recovery-ha (sonnet), independently | See the list below. | 3 | Holds; two independent seats agree |
| SF-2 | The eager entry point fixes no page. | storage-verify; coordinator replay | gdb window over `test_oos_eager_diagnostics.cpp:934-935` counts `nfix=0` with interrupt set on an active transaction (trid 107). The positive control around the commit counts `nfix=26`, including the header fix at `heap_file.c:14538`. A two-thread probe shows the head returns in 0 ms while the base-equivalent lookup asserts at the latch timeout. **Coordinator replay:** head `exit=0`, `[ PASSED ]`, "returned 0 … after 0 ms"; base-equivalent `exit=134`, `page_buffer.c:8074 Assertion '0'` | 4 | Holds (debug build) |
| SF-3 | The heap header named in the intent still names the OOS file that holds the chains when the postpone runs or reruns. | recovery-ha, concurrency-systems | See the list below. | 3 | Holds |
| SF-4 | At commit the header wait can be neither interrupted nor timed out. | concurrency-systems | `oos_file.cpp:4210-4211`. `pgbuf_timed_sleep` retries when the transaction is not active (`page_buffer.c:~8040`). The commit state is `TRAN_UNACTIVE_COMMITTED_WITH_POSTPONE`. | 2 | Holds |
| SF-5 | Every exit of the new branch restores the wait time and the interrupt flag. The branch keeps the run-postpone sysop non-empty and classifies errors exactly as the existing branches do. | concurrency-systems, recovery-ha | `oos_file.cpp:4217-4237`, using the same restore pair as 4256/4269 and the same skip/fail-stop pair. | 2 | Holds |
| SF-6 | No reader of `oos_vfid` mishandles NULL. | recovery-ha | See the list below. | 2 | Holds |
| SF-7 | Log and HA compatibility | recovery-ha | See the list below. | 2 | HA not applicable; no released compatibility question |

Supporting evidence for SF-1:
- The statement topops in `query_executor.c` and `xlocator_force` end only with ABORT or ATTACH_TO_OUTER. `transaction_sr.c:~360` asserts this.
- `LOG_RESULT_TOPOP_COMMIT` has no caller.
- `serial.c` writes through `spage_update`, not `heap_update_logical`.
- loaddb only inserts and always attaches.
- The click counter (`query_executor.c:24723-24781`) ends its scan caches before `log_sysop_commit`, and it is an MVCC operation in `SERVER_MODE`.
- `log_postpone_cache::do_postpone` runs only the last sysop's own postpones.

Supporting evidence for SF-3:
- `heap_hdr->oos_vfid` is set once, from NULL, inside a committed sysop (`heap_file.c:14562-14589`).
- It is reset only by `heap_reuse` (`heap_file.c:5554`), and only for a heap that is already permanently deleted.
- Every destroy path is a later postpone in LSA order:
  - `xheap_destroy` uses `file_postpone_destroy` for the heap, overflow, and OOS files.
  - `xheap_destroy_newly_created` uses `RVHF_MARK_DELETED`.
  - TRUNCATE destroys the old heap through `heap_destroy_newly_created(…, true)` (`schema_manager.c:15954-15977`).
- Other transactions need SCH_M, and this transaction keeps its locks until its postpones finish (`log_manager.c:5477` runs before 5511).
- Restart runs `log_recovery_finish_all_postpone` after redo (`log_recovery.c:4317`).

Supporting evidence for SF-6:
- The only readers are `oos_rv_reclaim_on_postpone` (handles NULL), the dump function, and the `RVOOS_NOTIFY_VACUUM` consumer `oos_reclaim_notified_chains`, which already handled NULL.
- `log_postpone_cache`, `log_recovery.c`, and `log_2pc.c` never inspect the payload.
- No CDC, flashback, `log_reader`, or `log_writer` reference exists.
- `oos_log_reclaim_intent` asserts a non-NULL VFID (`oos_file.cpp:3982`). So the heap-only intent is the first producer of a NULL VFID.

Supporting evidence for SF-7:
- `applylogdb` sends `LOG_POSTPONE` to `default: break` (`log_applier.c:7640`).
- `la_get_log_data` never matches `RVOOS_RECLAIM_POSTPONE`.
- `log_writer.c` ships raw pages.
- OOS appears in neither `v11.4.7` nor `release/11.4`; it was introduced in #7990 on 2026-11-20.

### Effect on performance (code-derived, not measured)

- The base fixed the heap header once per intent, at DML time, with heap pages held. The head fixes it once per intent at commit, with no page held.
- No fix count is amplified, and log volume is unchanged.
- The header READ fixes now come as a burst inside the commit's postpone loop.
- The eager path is rare in `SERVER_MODE`. It runs only for non-MVCC operations: MVCC-disabled classes, whose records carry no OOS, and in-place UPDATE from ALTER under SCH_M.

## Confirmed findings

None.

## Non-blocking suggestions

None of these blocks the merge. Each one has a concrete fix direction.

1. **N-1: `no_logging` mode (hidden parameter).** Reported independently as CS-1 (opus) and SV-1 (sonnet). Evidence level 3, source; not reproduced.
   - **What happens:** under `log_No_logging`, `log_append_postpone` runs the postpone function inline (`log_manager.c:2962-2979`). The heap-only intent then resolves the header inside `heap_oos_delete_unreferenced`, while the caller still holds the home and forward pages.
   - **Status:** the latch cycle itself already existed in the base in this mode. The new comments ("the commit holds no heap page") overstate the invariant.
   - **What is new:** a latch timeout in that inline run now ends in `oos_reclaim_fail_stop` instead of a statement error.
   - **Reachability:** `no_logging` is `PRM_HIDDEN`. In SA mode there is no concurrent header holder.
   - **Suggestion:** qualify the comments with "with logging on". Optionally, in the inline case, use `heap_oos_find_vfid_nowait` and report a skip instead of a fail-stop.
2. **N-2: diagnostics name no file or heap.** Observed in the `test_oos_log` output, evidence level 4.
   - **What happens:** for a heap-only intent, the skip and fail-stop messages print `in file -1|-1`, because `header.oos_vfid` is NULL.
   - **Example:** `OOS reclaim of committed intent skipped a malformed chain or intent (error -1398) in file -1|-1 …`
   - **Gap:** the heap id appears only in the separate `oos_error` of the no-OOS-file case. The header-read failure and `HFID_IS_NULL` branches never name the heap, which makes a stopped server harder to triage.
   - **Suggestion:** pass `header.heap_hfid` into these reports, or log it in those branches.
3. **N-3: header-read failure at commit is a fail-stop.** Reported as RH-2 and SV-2.
   - **Status:** this is the policy the PR description states. It matches the existing policy for `oos_delete` errors at commit.
   - **Edge case:** in `heap_oos_find_vfid_internal`, an `spage_get_record` failure (`heap_file.c:14541`) goes to `exit_on_error` without calling `er_set`. Debug builds then assert; release builds return `ER_FAILED`, which is not classed as permanent. A permanently unreadable heap-header slot would therefore fail-stop again on every restart.
   - **Reachability:** only through heap-header corruption.
   - **Suggestion:** classify a non-I/O header-slot failure as permanent, or accept it as the documented policy.
4. **N-4: missing tests.**
   - The PR has no regression test for the CBRD-28012 latch cycle itself; the interrupt test is a structural proxy. The reviewer's two-thread probe could become a `RUN_SERIAL` SERVER_MODE test with `CUBRID_PAGE_LATCH_TIMEOUT_IN_MSECS=2000`, as `test_oos_real_vacuum_latch_timeout` does.
   - The fail-stop branch of `oos_resolve_intent_vfid` (`g_fail_stops == 1`) has no test.
   - The `HFID_IS_NULL` branch has no test.
   - No test reruns at restart a transaction that performs DML and then DROP or TRUNCATE.
5. **N-5: hardening (RH-1).** The safety of the NULL-VFID branch rests on a convention, "this thread holds no heap page". A debug-only check in that branch would catch a future caller that breaks the convention. One option is an assertion that no heap page is fixed. It must allow the `no_logging` inline path and the test fixtures. At minimum, document on `oos_log_heap_reclaim_intent` that its postpone must never run under heap pages.

## Coverage and verification

Coverage table: [code-review-coverage.md](code-review-coverage.md). Every changed path has an owner, and every row is complete.

**Shared challenge question:** can the intent's postpone run while the thread holds a heap data page?
- concurrency-systems (opus): **no** with logging on; **yes** under `no_logging` (pre-existing, see N-1).
- recovery-ha (sonnet): **no** in normal operation, and it independently identified the same `no_logging` and immediate-run exception.
- They reached the same answer independently.

**Checks run:**

| Check | Command / artifact | Revision | Exit | Result |
|---|---|---|---|---|
| Build | `direnv exec . just configure-build-and-install`, preset `debug_gcc` with `UNIT_TEST_OOS=ON` | head | 0 | Built; no warnings in the changed files |
| Focused ctest (reviewer) | `ctest --test-dir build_preset_debug_gcc -R 'test_oos_eager_diagnostics\|test_oos_reference_errors'` | head | 0 | 4/4 passed, 11/11 gtests |
| Full OOS ctest (reviewer) | `ctest --test-dir build_preset_debug_gcc -j 3` | head | 0 | **74/74 passed**. The flaky `test_oos_update_reuse_rollback` passed. |
| Focused ctest (coordinator replay) | same command as the focused run | head | 0 | 4/4 passed |
| No-page-fix gdb window | `gdb -batch -x gdb_nofix.gdb … --gtest_filter=…EagerIntentFixesNoPage…` | head | 0 | `nfix=0`; the positive control around the commit counted `nfix=26` |
| Latch-cycle probe at head (reviewer and coordinator replay) | `CUBRID_PAGE_LATCH_TIMEOUT_IN_MSECS=2000 probe_latch_cycle --gtest_filter='OosProbe.ProbeHead_*'` | head | 0 | Returned in 0 ms with no error; after the page was released, the commit reclaimed the chain |
| Base-equivalent probe (reviewer and coordinator replay) | same command with `--gtest_filter='OosProbe.ProbeBase_*'` | head build, base call | 134 | `pgbuf_timed_sleep` latch-timeout assert, as expected for the base behaviour |
| Restart rerun of a NULL-VFID intent | `test_oos_sql_crash_recovery.FailedCommitReclaimStopsAndRestartRecoveryFinishesIt` | head | 0 | Passed; the committer child resolved file `0\|4800` |
| Static check | `cubrid-static-check --jobs 8 7bfcaf7c… 959cd7b7…` | merge-base..head | 0 | No new cppcheck, clang-tidy, or CPD findings. lizard: `oos_rv_reclaim_on_postpone` CCN 13→17, below the flag threshold. |

**Limits:**
- Only debug builds were run; no release (`NDEBUG`) build.
- The base binary was not built. The base-equivalent probe calls the same lookup function inside the head build.
- No real `heap_update_logical` or `heap_delete_logical` DML was driven under the latch cycle.
- The recovery-phase hit of `oos_resolve_intent_vfid` was not observed directly. It is supported by source and by the test's end state.
- A real `diagdb` dump of the new format was not obtained. The format and argument count were checked by source and `-Wformat`.
- Restart of prepared 2PC transactions was not traced.
- No performance measurement was taken.

## Unverified risks and dropped candidates

- No material risk remains unverified. N-1 and N-3 are source-level and low-impact, and are listed above as suggestions.
- Dropped as disproven:
  - Concurrent DDL or heap reuse changing `oos_vfid` before commit (SF-3).
  - An existing NULL-VFID producer before this change (SF-6).
  - Chains deleted at a sysop commit before the transaction commits. Only the SA click counter commits a sysop around an update, and the base behaved identically.
  - A new latch cycle from the commit-time READ (SF-1, SF-2).
  - `ER_INTERRUPTED` or a timeout at commit (SF-4).
  - The dump format and argument mismatch: 11 conversions match 11 arguments.
- Dropped counts:
  - concurrency-systems: 1 candidate kept as N-1, 7 hypotheses rejected.
  - recovery-ha: 3 kept as N-3, N-4, and N-5, 1 nit merged into N-2, 7 hypotheses rejected.
  - storage-verify: 3 kept; SV-1 merged into N-1, SV-2 into N-3, and SV-3 is N-2.
- Pre-existing issue noted outside the change: under `no_logging`, the base already had the inline latch cycle.

## Budget accounting

- **Mode:** bounded; no explicit absolute budget. No hard cap was enforced.
- **Targets:** about 45 min for each of the two source reviewers and about 60 min for the verification reviewer. All three finished within target: about 40, 40, and 30 minutes of wall time.
- **Agents:** 3 reviewers, no retries, and no continuations.
  - concurrency-systems: opus, xhigh effort.
  - recovery-ha: sonnet, xhigh effort.
  - storage-verify: sonnet, xhigh effort.
- **Usage reported by the harness for each subagent:**

  | Reviewer | Tokens | Tool calls |
  |---|---|---|
  | concurrency-systems | 213,655 | 75 |
  | recovery-ha | 282,930 | 86 |
  | storage-verify | 340,696 | 141 |

  Coordinator usage is unknown. No account allowance telemetry was available.

## Artifacts

The run directory holds the manifest, coverage, the three verbatim reviewer reports, the probe source, and the logs. It is local and not published: `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8841-959cd7b7ab/`.
