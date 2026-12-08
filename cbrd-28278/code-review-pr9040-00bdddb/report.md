# Code review: CUBRID/cubrid#9040 (CBRD-28278) at `00bdddbcac`

**Goal.** This is attempt 1 of the `cubrid-pr-flow` self-review gate for [CUBRID/cubrid#9040](https://github.com/CUBRID/cubrid/pull/9040), "[CBRD-28278] Reduce OOS latch scope, reclaim stats, and per-row overhead". The PR makes six performance changes to Out-of-row Overflow Storage (OOS):
1. `heap_oos_find_vfid_internal` first takes the heap-header page with a READ latch and moves to WRITE only to create the OOS file.
2. OOS reclaim gets a single-chunk fast path, holds the latch across same-page deletes, and batches the header `best[]` updates.
3. Vacuum skips the OOS-file lookup unless the record will be removed (#3B).
4. `heap_attrinfo_determine_disk_layout` no longer allocates a per-row size vector.
5. A `FORCE_OUTLINE` flag on the class representation, cached in the scan cache.
6. A loaddb batch-limit fix that uses `size()` instead of `capacity()`.

**Most consequential result.** We found **no P0, P1 or P2 defect**:
- **Latch order and reclaim parity.** The reclaim batching and latch holding keep latch order, WAL order and restart idempotence. They keep every check that the old `oos_delete` → `oos_collect_chain_prefix` path made. Two reviewers established this independently.
- **Vacuum (#3B).** It computes `can_vacuum` exactly as the base does on every path. Only records that will be removed need the OOS file.
- **Execution.** The full configured ctest suite passes at the pinned head (82/82).

There is **one confirmed P3 defect (F1)**, replayed at head. When `oos_delete` fails partway through a multi-chunk chain while the OOS header page is busy, the deferred header-hint flush calls `er_clear ()` and wipes the error being returned. In a debug build this can fail `ASSERT_ERROR ()` in vacuum's shutdown-interruption check. The other items are non-blocking: test strength, a PR-description inaccuracy, dead code, and an unmeasured extra page fix for multi-chunk chains.

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` (no blocking defect; P3 items only) |
| Confirmed findings | P0 0, P1 0, P2 0, **P3 1** (F1) |
| Blocking count | 0 |
| Minor (non-blocking) items | F1 plus M1–M8 below |
| Follow-up review required | **No.** No material unresolved data-loss, concurrency or recovery risk remains. A fix for F1 or M-items needs only a narrow recheck of the touched lines. |
| Coverage | Complete for every changed path; limits are listed below |

## Pinned snapshot

- Repository `CUBRID/cubrid`, PR #9040 (Draft, author `vimkim`), head `CBRD-28278` → `develop`.
- base `fbe655f64acfc41e3eab17456bb800b86f8398d9`
- head `00bdddbcacdda69da8f566e5176abf3104e8acd6`
- merge base `e228a2a9d0342c4c0c04950932300f467a1d3a5c`
- Comparison: `git diff e228a2a9d0342c4c0c04950932300f467a1d3a5c 00bdddbcacdda69da8f566e5176abf3104e8acd6`. 16 files, +1034/−187. Patch sha256 `12d3c68f44c6ce2d17777bf160513ea069daecc6843f3a267f8024d694f3a390`.
- **Base drift.** The base is 15 commits past the merge base. One of them touches a file this PR changes: `src/storage/heap_file.c`, through `5d89ad57b5` (CBRD-28399, +4 lines). `git merge-tree --write-tree fbe655f64a 00bdddbcac` is clean (exit 0). The merged tree was not built.
- The PR base and head were rechecked immediately before publication and were unchanged.

## Confirmed findings

### F1 [P3] The deferred OOS header-hint flush clears the error that a failing `oos_delete` returns

- **Location:**
  - [`src/storage/oos_file.cpp:3799-3811`](https://github.com/vimkim/cubrid/blob/00bdddbcacdda69da8f566e5176abf3104e8acd6/src/storage/oos_file.cpp#L3799-L3811): `scope_exit hdr_flusher` in `oos_delete_chain`. It runs on **every** return, error returns included, whenever the function owns its pending list.
  - [`src/storage/oos_file.cpp:1115-1124`](https://github.com/vimkim/cubrid/blob/00bdddbcacdda69da8f566e5176abf3104e8acd6/src/storage/oos_file.cpp#L1115-L1124): `oos_stats_flush_header_updates`. When its conditional WRITE fix of the header is refused, it calls `er_clear ()`.
- **Preconditions:**
  1. The single-ref path `oos_delete` → `oos_delete_chain`: `refs.size () <= 1` in `oos_rv_reclaim_on_postpone` and in `oos_reclaim_notified_chains`.
  2. A chain of at least two chunks whose tail delete left its page more than `OOS_DROP_FREE_SPACE` free, so a header update is pending.
  3. A later step fails, for example `ER_INTERRUPTED` from a page wait at shutdown, a latch timeout, or `spage_delete`.
  4. At that moment another thread holds the OOS header page. Every OOS insert holds it during its page search (`oos_find_best_page`).
- **Consequence:**
  - `oos_delete` returns the error code, but `er_errid ()` is `NO_ERROR`.
  - In the vacuum path, `vacuum_check_shutdown_interruption` (`src/query/vacuum.c:8475-8477`) starts with `ASSERT_ERROR ()`, so a debug or CI build can abort in this narrow shutdown race.
  - Release builds lose only the error stack. Fail-stop and transient deferral decide from the return code, and the original `er_set` was already logged.
- **Change attribution:** the base updated the header inline right after each **successful** chunk delete (base `oos_file.cpp:3707`, `oos_stats_update`). Its `er_clear` could not wipe an error that did not exist yet. The PR moved the update to a scope-exit flush, which also runs on error exits. The batch path (`oos_reclaim_batch_context`) is not affected: it flushes only on success and before defer, and defer sets its own error.
- **Found by:** the oos-reclaim (opus) and recovery (sonnet) reviewers, independently.
- **Coordinator replay (evidence level 4):**
  - Probe: `evidence/f1-replay/probe_hdr_flush_er_clear.patch`. It adds `OosDeleteServerTest.ProbeFailedDeleteKeepsItsErrorWhenOosHeaderIsBusy` to `unit_tests/oos/test_oos_delete_server.cpp` (SERVER_MODE).
  - Setup: a worker thread READ-latches the OOS sticky header page. The main thread then runs `oos_delete` on a 2-chunk chain with `oos_test_fail_reclaim_after_chunk_deletes (1)`.
  - The patch was applied temporarily at the pinned head. The target was built with `cmake --build build_preset_debug_gcc --target test_oos_delete_server` (exit 0) and run with `ctest -R '^test_oos_delete_server$'`.
  - Output: `PROBE header_held=1 oos_delete_rc=-2 er_errid_after=0`, then an EXPECT failure ("the deferred header best[] flush cleared the error oos_delete returned"), and the test ended in SIGTRAP. The 9 existing tests in that binary passed. See `evidence/f1-replay/ctest-excerpt.txt`.
  - The patch was then reverted. The worktree is clean (`git status --short` empty, HEAD equals the pinned head), and the target was rebuilt clean.
  - A base control run was not executed. Attribution rests on the base source above.
- **Fix direction:** wrap the body of `oos_stats_flush_header_updates` in `er_stack_push ()`/`er_stack_pop ()`, as `oos_reclaim_fix_candidate` already does. Alternatively, flush owned updates only on a `NO_ERROR` return. The same protection also covers `oos_stats_add_bestspace`'s OOM `er_set` when a page is finished on an error exit.

## Minor, non-blocking items

| ID | Item | Source |
|---|---|---|
| M1 | **PR description, claim #4.** The PR says `pr_data_writeval_disk_size` is computed "only when OOS demotion is needed". The first loop of `heap_attrinfo_determine_disk_layout` still computes it for every variable, non-reused column on every row (`heap_file.c:14925`). The candidate loop computes it a second time for oversized rows (`heap_file.c:14982`), which is an extra O(n) walk for JSON and set values. The only per-row saving is the `std::vector<int>` for tables with more than 8 columns, which matches the measured −0.26%. Correct the PR text, or keep the sizes for rows that go over the target. | systems |
| M2 | **Multi-chunk reclaim takes extra head-page WRITE fixes.** For a chain of two or more chunks, the new single-chunk probe adds one WRITE fix of the head page through `oos_delete`; through the batch's `delete_ref` it adds two. Skips that reach the head now take WRITE instead of READ. This is derived from code and was not measured. Let `delete_ref` tell `oos_delete_chain` to skip the probe. | oos-reclaim R3, recovery U-1 |
| M3 | **The same-page loop is untested.** The hold-across-chunks branch of `oos_delete_chain` is effectively unreachable for chains that production code writes, because non-tail chunks fill a page. The PR tests do not exercise it, and they do not test STAMP_MISMATCH on a held page: in `BatchIntentReclaimsSamePageSingleChunkAndMixedChains` the `stale` ref is processed after `s0` is already deleted, so it only tests SLOT_EMPTY, and its outcome is not asserted. Proposed tests are in `reviewer-recovery/report.md` §6. | recovery U-2, systems S4 |
| M4 | **`UpdateScancacheOosPrepGateCachesAndResets` cannot tell a memo hit from a recompute.** No class reset hook and no older-representation record is exercised. `UpdateOverEightColumnsDemotesAndReusesStubs` checks only data equality, not OOS use or stub reuse. | systems S3, S5 |
| M5 | **Dead code.** `or_get_old_representation` never assigns `att->oos_storage`, so its new `has_oos_force_outline` block cannot fire (`object_representation_sr.c:3112-3117`). The direct header-fix branch of `oos_stats_record_delete` (`oos_file.cpp:1188-1218`) is now unreachable, because every caller passes a pending list. The `oos_delete_chain` doc comment now sits above `oos_consume_test_reclaim_failure`. | systems S2, oos-reclaim, recovery |
| M6 | **Test hygiene.** In `FindVfidWithCreateDoesNotBlock…`, `result` is declared after the pool and unfix guards, so a failing run writes to it after its lifetime ends. The new SQL tests leave `t_wide16` and `t_oos_forced` behind. | systems S6 |
| M7 | **The scan-cache memo has no representation-generation binding.** Changing the OOS storage attribute does not create a new representation id. Correctness today rests on the reset hooks for class update and delete, and on scan-cache lifetime being one request. A future long-lived scan cache with `from_copyarea=true` across DDL would skip `FORCE_OUTLINE` preparation. This is a design note; a comment or a debug assert would document the contract. | systems U2 |
| M8 | **Diagnostics.** `vacuum_oos_report_missing_oos_file` no longer fires for non-REMOVE records that carry the OOS flag on a heap with no OOS file. The deferred `best[]` flush can re-insert a page that a sweep deallocated in between. That is a benign hint, revalidated on lookup. | vacuum-latch O1, oos-reclaim R1 |

## Safety facts and effects outside the diff

| Changed behavior | Fact that makes it safe | Owner | Evidence |
|---|---|---|---|
| Reclaim holds an OOS data page WRITE-latched across deletes and refs | At most one data page is held. It is released before every other fix, and the header is fixed only after release and only conditionally. Inserters and the deallocator fix data pages only conditionally while holding the header. No page can be deallocated or retyped while the WRITE latch is held. | oos-reclaim | L3 (source), L4 (`test_oos_reclaim`, `test_oos_growth_sweep` and the real-vacuum tests pass) |
| WAL with held pages | One redo-only `RVOOS_DELETE` per chunk, logged before `spage_delete` under a continuous latch. The page LSA is set on every append. Log order is identical to base. | recovery | L3 |
| Restart idempotence of batched postpone reclaim | Crash points CP0–CP5 were enumerated (`reviewer-recovery/report.md` §3). Each record applies at most once. The rerun maps already-deleted chunks to SLOT_EMPTY or PAGE_GONE skips. The header `best[]` is unlogged and only a hint. | recovery | L3, plus the PR's `BatchIntentFailStopsAtExactChunkAndRerunFinishes` (L4, passes) |
| Batch and fast path versus `oos_delete` | `oos_delete` only adds a debug line, defaults the sink and copies the outcome. The head checks (page type, slot, length, stamp, `chunk_index == 0`) are kept under the WRITE latch, and multi-chunk heads go to the unchanged generic path. | shared question (both) | L3, independent agreement |
| Vacuum `can_vacuum` moved into `prepare` | Every return path either sets it from the final MVCC header or leaves `CANNOT_VACUUM` on a path whose value is never read. `mvcc_satisfies_vacuum` is a pure function. Non-REMOVE outcomes never read `oos_vfid`. | vacuum-latch | L3, L4 (`test_oos_real_vacuum_*` pass) |
| `heap_oos_find_vfid_internal` READ then WRITE | Re-peek and recheck under WRITE before `log_sysop_start`, so exactly one file is created. Holders that can block a READ are a subset of those that can block a WRITE, so no new deadlock. The no-create and conditional paths are unchanged. | vacuum-latch | L3, L4 (`FindVfidWithCreateDoesNotBlock…` passes) |
| `heap_attrinfo_determine_disk_layout` | Same payload, candidates and sizes for every column category. Values are not mutated between the loops, and string compression is idempotent (`DB_TRIED_COMPRESSION`). | systems | L3 plus a model of both algorithms (400,000 trials, 0 mismatches; `reviewer-systems/evidence/layout_model.*`) |
| Scan-cache `oos_prep` memo | Every start path resets it. It is keyed by class OID. Class update and delete reset it. Cross-transaction DDL is excluded by the SCH-M lock. loaddb never reaches it. | systems | L3, L4 (`test_oos_sql_deferred_write_*` pass) |
| `has_oos_force_outline` | Zeroed at all three `OR_CLASSREP` allocation sites. Computed for the current representation with the same predicate the base loop used. | systems | L3 |
| loaddb `size()` | `retained_bytes` already counts the other buffers. The vector's own storage stays within about twice its high-water size. | systems | L3 |
| HA | No new or changed log record type or payload. `RVOOS_*` and `RVVAC_*` are unchanged. Replication's logical heap and btree records are not touched. | coordinator | L2 |

No material safety fact is left unproven.

## Coverage and verification

See [coverage.md](coverage.md). Every changed path has an owner and a result.

Checks run by the coordinator against the pinned head (`debug_gcc`, isolated install `~/.cub/install/CBRD-28278-pr-9040/debug_gcc`):

| Check | Command | Result |
|---|---|---|
| Build | `direnv exec . just configure-build` | exit 0. No compiler warning in a changed file. |
| Full configured ctest | `direnv exec . just ctest` (after `just install`, `cub-workenv init`, and a reconfigure so the ctest environment receives `CUBRID_DATABASES`) | **82/82 passed** in 348.6 s (`evidence/ctest-summary.txt`). Two earlier attempts failed in fixture setup (no install, then an empty `CUBRID_DATABASES`). Those were environment failures, not code failures. |
| F1 replay | see F1 | reproduced (L4) |
| Static check | `cubrid-static-check e228a2a9d0… 00bdddbcac…` | cppcheck 0 new. clang-tidy 1: `bugprone-empty-catch` at `oos_file.cpp:1173`, intentional and commented (best[] is a hint). CPD 0. Lizard: large complexity growth in `oos_delete_chain` (CCN 19→36), `oos_reclaim_notified_chains` (21→30), `oos_rv_reclaim_on_postpone` (17→24) and the new `delete_ref` (15). The single-chunk delete sequence now exists in three copies. (`evidence/static-check.md`) |
| Formatting | GNU indent 2.2.11 and astyle, run by the systems reviewer | zero diff |
| TC rules, cubrid-testcases | `cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 9040 --base origin/develop --fetch` | PASS, 0 errors, 0 TC files (`evidence/tc-rules-check-cubrid-testcases.txt`) |
| TC rules, private-ex | same, with `--repo ~/gh/cubrid-testcases-private-ex/develop` | PASS, 0 errors, 1 warning (`rulebook-missing`: the checker targets the sql rulebook, which the shell repo does not have), 0 TC files (`evidence/tc-rules-check-private-ex.txt`) |

**Linked TC PRs.**
- [CUBRID/cubrid-testcases#4841](https://github.com/CUBRID/cubrid-testcases/pull/4841) and [CUBRID/cubrid-testcases-private-ex#5570](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5570) are both Draft. Each has `changed_files = 0`: only the `TC Branch Sync` init commit.
- There is no TC content to judge against the rulebook (`sql/AGENTS.md`, `sql/rules/*.md`; `shell/AGENTS.md`, `shell/rules/*.md` on `origin/develop`), so there is no rulebook breach.
- The engine change is a performance refactor with no SQL-visible behavior change. The PR backs it with engine unit tests, so a SQL or shell TC is not required.
- Per the personal policy, the unchanged TC PRs stay open until the `/cubrid-pr-merge` handoff. That policy overrides the rulebook's "close the Draft TC PR" rule.

**Limits.**
- No release (`-Werror`) build was compiled.
- No base-control run of F1, and no base run of the new tests. A reviewer notes that `test_oos_real_vacuum_server.cpp` did not compile at the merge base without this PR's argument fix.
- The merged tree (base drift) was not built.
- Performance claims were not re-measured.
- The interleavings were argued from source (L3). The race-oriented unit tests that exist pass, but a passing stress run does not prove the absence of a race.

**Shared challenge question.** "Do the batch and fast paths keep every check and side effect of `oos_delete` → `oos_delete_chain` → `oos_collect_chain_prefix`?"
- **oos-reclaim (opus):** yes, apart from when side effects run, plus F1.
- **recovery (sonnet):** yes, apart from R-1 (= F1).
- Both answers were reached independently, and both found the same root cause.

## Unverified risks and dropped candidates

- No material unverified risk remains. M2 (performance) and M7 (future-contract) are non-blocking and carry their own checks in the reviewer reports.
- Dropped candidates, by reviewer (all disproven at L3, with reasons in each reviewer's report):
  - **oos-reclaim:** 6 rejected: wrong-chain or double delete, stale held page, FI counter drift, emptied-list OOM, replay difference, loss beyond 32 entries.
  - **recovery:** 7 rejected (§4 table).
  - **vacuum-latch:** 7 schedules S1–S7 rejected.
  - **systems:** 8 rejected (§5).
- Duplicates: oos-reclaim F1 and recovery R-1 are merged into F1. Recovery U-2 and systems S4 are merged into M3. Recovery U-1 and oos-reclaim R3 are merged into M2.
- Pre-existing (not attributed to this PR): `test_oos_real_vacuum_server.cpp` called `heap_alloc_new_pages` with 5 arguments at the merge base, and this PR fixes it.

## Budget accounting

| Item | Value |
|---|---|
| Mode | Bounded (no absolute budget from the user). **No hard cap was enforced**; targets were prompt-level only. |
| Agents | 4 reviewers (opus ×2, sonnet ×2, effort xhigh per the pstack config). No retries, no continuation agents. |
| Measured usage | Subagent token totals reported by the harness: vacuum-latch 184,959; recovery 304,243; oos-reclaim 232,793; systems 327,352. Coordinator usage: unknown. |
| Account telemetry | Not available, so per-agent attribution is limited to the figures above. |
| Coordinator verification | One build, three ctest attempts (two blocked by the environment), one probe replay, static check, TC checks. |
| Optional 5%/10% allowance targets | Unverifiable (allowance unknown). |

## Approval

No formal approval was submitted. The authenticated GitHub account (`vimkim`) is the PR author, and the clean-review approval requires a reviewer other than the author.

## Artifacts

- Reviewer reports: `reviewer-oos-reclaim/report.md`, `reviewer-recovery/report.md`, `reviewer-vacuum-latch/report.md`, `reviewer-systems/report.md`
- Manifest: `manifest.md`; coverage: `coverage.md`
- Evidence: `evidence/`
