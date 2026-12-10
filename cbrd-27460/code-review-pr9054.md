# Code review: CUBRID/cubrid#9054 (CBRD-27460) at `8dc82f6df2`

Goal: a full first review of [CUBRID/cubrid#9054](https://github.com/CUBRID/cubrid/pull/9054), "Merge the perfmon statistics of parallel capacity and index build workers into the parent" (author InChiJun). The review covers Batch 3 of the Dev2 PR review queue, due 2026-12-11.

**Result: no confirmed defects.** The PR gives each parallel worker its own perfmon array, has the worker hand it back, and has the leader merge it. Two reviewers checked every hand-over and merge path independently and found it correct. The new TC passed 12/12 on a debug build of the PR head.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. Confirmed defects: 0 (P0 0 / P1 0 / P2 0 / P3 0).
- **Follow-up review required:** no.
  - All planned coverage is complete.
  - The ownership and join facts were proven from source by two independent reviewers (level 3).
  - A run of the PR's new TC on a debug build exercised them at runtime (level 5).
  - The remaining open items are optional evidence, not merge blockers (see below).
- **Formal review:** `APPROVE`. This approval covers code review only. CI and the TC Merge Gate must be checked separately.

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | #9054, `CBRD-27460` → `develop`, open, not draft |
| Base (develop tip at review) | `84d8905c76a944f1880aeba4dba9f7ed3e1cf783` |
| Merge base (comparison base) | `ce346033393437f62ad6550c5ad7a3dff64c8203` |
| Head | `8dc82f6df2b44ac9eb7c162ff3f7447a1eb41349` (one commit) |
| Comparison | `git diff ce346033393437f62ad6550c5ad7a3dff64c8203 8dc82f6df2b44ac9eb7c162ff3f7447a1eb41349` |
| Changed paths | `src/base/perf_monitor.c` (+23), `src/base/perf_monitor.h` (+1), `src/storage/btree.c` (+22/-9), `src/storage/btree_sort.c` (+86/-9), `src/storage/heap_file.c` (+42/-11). Totals: 5 files, +174/-29, no renames, binaries, or submodules |
| Linked TC PR | CUBRID/cubrid-testcases-private-ex#5588 (draft), reviewed separately in [code-review-tc-pr5588.md](code-review-tc-pr5588.md) |

The remote base and head were rechecked immediately before publication, and both were unchanged.

## What changed

The fix applies the develop rule from CBRD-27604 to three parallel paths:

- the workers of SHOW INDEX CAPACITY (`btree_capacity_parallel_worker`)
- the workers of SHOW HEAP CAPACITY (`heap_capacity_parallel_worker`)
- the sort-phase and leaf-phase workers of parallel CREATE INDEX (`btsort_listfile_execute`, `btsort_put_result_index_leaf`)

Each worker now creates a private perfmon array when `perfmon_parallel_stats_needed` is true, which happens when the query is traced or when the transaction's statistics are watched. Before this change it did so only when `on_trace` was set.

- **Hand-over:** before its task returns, the worker detaches the array with the new `perfmon_take_parallel_stats()` and stores it in a per-worker slot.
- **Merge:** after the join, the leader merges each slot with `perfmon_add_values_to_local()` and frees it.
- **CREATE INDEX:** both phases share `BTSORT_PARAM::px_stats`. A second hand-over adds to the first, and `btree_sort()` cleanup merges once, whether or not the build succeeded.
- **Exit reset:** workers also reset `on_trace` and `conn_entry` on exit, as `task_execution_guard` in `px_task_manager.hpp` does.

## Safety facts and effects outside the diff

| # | Safety fact | Owner | Evidence (pinned source) | Level |
|---|---|---|---|---|
| S1 | Every `px_stats` slot starts NULL. | both | btree: `db_private_alloc` + `memset` (btree.c 10686-10696). heap: `std::vector<HEAP_CAPACITY_WORKER_ARG>(n)` value-initializes a POD aggregate (heap_file.c 10996). btsort: `sort_param->px_stats = NULL` (btree_sort.c 1094), and `btsort_copy_sort_param` sets each slot NULL after the memcpy (2162). | 3 |
| S2 | Each slot has one writer, and the write happens before the leader reads it. | both | Each worker writes only its own slot. Capacity paths: `retire()` → `pop_task()` does `m_active_tasks.fetch_sub(release)` (px_worker_manager.cpp 130), and `wait_workers` waits with `load(acquire)` (110). btsort: the hand-over precedes the `px_status` store under `px_mtx` (2346→2357, 4599→4608), and `BTSORT_WAIT_PARALLEL` plus `wait_workers` come before cleanup. The sort and leaf phases on slot i are strictly sequential, and `n_shards <= parallel_num`. | 3 |
| S3 | Each slot is merged and freed exactly once on every path: success, worker error, interrupt, a task that never ran, push failure, and a failed UNIQUE build. | both | btree: the merge loop runs right after `wait_workers` and before every later `goto cleanup`. heap: the merge runs after both `release_workers()` (push-OOM) and `wait_workers()`, and `wm = NULL` prevents a double release. btsort: the cleanup loop at 1259-1270 runs whenever `px_parallel_num > 1 && px_sort_param != NULL`. `free_and_init` NULLs the slot. | 3 |
| S4 | The pool's recycle cannot free a handed-over array. | px-capacity | Order is execute → retire → `recycle_context` (thread_worker_pool_impl.hpp 1862-1875). The take NULLs `m_px_stats` first, so `perfmon_destroy_parallel_stats` in `recycle_context` (thread_entry_task.cpp 102-104) is a no-op. | 3 |
| S5 | No worker body runs on the leader's thread entry, so neither the exit reset nor the take can clobber the leader. | both (shared challenge) | `cubthread::manager::push_task` runs a task inline only when the pool is NULL (thread_manager.cpp 158-163). `worker_manager_global` grants no reservation without a pool (px_worker_manager_global.cpp 54-78). The btsort worker bodies are reachable only through `BTSORT_EXECUTE_PARALLEL` (btree_sort.c 1215, 4732). | 3 |
| S6 | The allocator pairs correctly. | both | `calloc` in `perfmon_initialize_parallel_stats` (perf_monitor.c 3425) is freed with `free_and_init` (`free`). All translation units include `memory_wrapper.hpp`, and the pairing is the same as the existing destroy and external sort. | 2-3 |
| S7 | No perfmon add happens after the take. Such an add would go back to a racy `tran_stats +=`. | both | After the take there is only the field resets, `completed->fetch_add` (heap), mutex and cond operations, and pool retire and recycle. None of these adds to perfmon. | 3 |
| S8 | Merged counts equal serial counts at runtime. | coordinator | The PR's TC passed on a debug build of the head. Traced index capacity fetch: 2892 parallel vs 2896 serial. Traced heap capacity: 3380 vs 3368. Exec statistics: 2914/2918 and 3402/3390. CREATE INDEX: session fetches 41179 = statdump growth 41179, at parallel degree 5. No core and no assert. | 5 |

Changes outside the diff that consumers depend on:

- `perfmon_add_values_to_local` on the leader adds the merged array to the leader's own private array if the leader has one, otherwise to `tran_stats` when the transaction is watched or traced. If watching stopped mid-statement, the values are dropped; that is benign, because global statistics were already counted atomically.
- The exit-time reset of `on_trace` and `conn_entry` changes state on a pooled thread entry. Nothing after the reset reads either field: error-context swap, `pop_task`, `lock_end_parallel_task`, and `recycle_context` were all checked. The next task to use the entry sets both fields again.

## Confirmed findings

None.

## Non-blocking notes

These are pre-existing or theoretical and need no change in this PR.

- **N1. OOM fallback is pre-existing and documented.** If `calloc` fails for the private array, that worker clears the OOM and adds to the shared `tran_stats` with a non-atomic `+=`, as before. Counters can be lost, with no memory-safety impact. The PR now logs it with `er_log_debug`. This matches the external sort.
- **N2. Inline execution at final shutdown is theoretical and pre-existing.** `worker_manager_global::destroy()` sets the pool to NULL during final shutdown (boot_sr.c 2865, 3218). Only a CREATE INDEX reserving workers after that could run a worker inline on the leader's entry. The base code already asserts in that state, and clients are gone. If you want hardening, add `assert (&thread_ref != px_orig_thread_p)` in the worker bodies. It is not required.
- **N3. The hand-over position is a maintenance hazard.** Stats are handed over at the end of each worker body, so a future early `return` between initialization and hand-over would lose them silently. Today no such return exists. The comments on `perfmon_take_parallel_stats` and `btsort_px_hand_over_stats` state the contract.

## Coverage and verification

See [coverage.md](code-review-pr9054/coverage.md). Every changed path has an owner, and coverage is **complete**.

| Check | Command or identity | Result |
|---|---|---|
| Build, debug_gcc | `just configure-build` at `8dc82f6df2`, in `build_preset_debug_gcc` | PASS: 1697/1697. No warnings in the changed files; the 15 warnings are pre-existing, in network_interface_cl.c and the grammar |
| Static check | `cubrid-static-check --compile-db build_preset_debug_gcc/compile_commands.json ce34603339 8dc82f6df2` | 0 new cppcheck, 0 clang-tidy bugprone, 0 clones. No complexity flag (largest change +2 CCN). [static-check.md](code-review-pr9054/evidence/static-check.md) |
| Runtime: the PR's TC on a debug build | native cubrid-testkit, shell, contained. TC `8e1867f28e`, install `11.5.0.3298-8dc82f6 (64bit debug build)`, `nproc` 80, `running_parallelism=8`. Attempt `~/tk/r9054a` | PASS: `testkit-focused.py verify` gave total=1, success=1, fail=0, and all 12 checks OK. [tc-run-pr-head-debug.md](code-review-pr9054/evidence/tc-run-pr-head-debug.md) |
| Not run | Base (develop) run of the TC; ASAN/TSAN; forced-OOM probe; failing parallel UNIQUE build | The author reports develop NOK 4/12 and the failing-UNIQUE behavior. These are optional evidence, not blockers |

Shared challenge question: is every slot NULL-initialized, written by one writer, and merged and freed once after the join on every path, and can a worker body run on the leader's entry?

- It went to two reviewers with different models and was answered independently.
- `px-capacity` (opus) covered btree.c, heap_file.c and perf_monitor.c. `btsort` (sonnet) covered btree_sort.c.
- Both answered "holds, and no worker body can run on the leader's entry", from independent traces of the pool's inline path. Both raised the same theoretical shutdown-only case, recorded here as N2.

Domains judged not applicable:

- **Recovery:** no log record, WAL, undo/redo, or page-image change. Only in-memory perfmon counters and thread-entry fields change.
- **HA:** no replication, log, or protocol change.
- **Storage I/O:** page access is unchanged. The only new cost is one `calloc` of `PERFMON_VALUES_MEMSIZE` per worker, and only while statistics are watched or traced.

## Unverified risks and dropped candidates

- **Unverified risks: none material.** Optional runtime evidence still missing:
  - ASAN/LSAN on the failing-UNIQUE and interrupt paths, to confirm S3.
  - A forced-OOM gdb probe, to exercise N1.
  - Proof that the leaf phase actually ran in parallel in the TC configuration. The TC shows the sort degree only.
- **Dropped candidates.**
  - px-capacity: 7 hypotheses were disproven. They covered inline execution on the leader, use-after-free from recycle, a merge race, a leak or double free on heap push-OOM, a skipped merge in btree cleanup, allocator mismatch, and the order of `stats_needed` against the `tran_index` copy.
  - btsort: 9 hypotheses were disproven. They covered uninitialized slots after a partial start, a free before publication, phase overlap, more shards than slots, racy adds after the take, `conn_entry` reset breaking the epilogue, a stale `m_px_stats`, two-level merge semantics, and compile variants.
- **Pre-existing, outside this PR:** the external sort workers do not reset `on_trace` or `conn_entry` on exit. The parallel GROUP BY and histogram sampler paths have the same stats issue; the PR description defers them to a separate issue.

## Budget accounting

- **Mode:** bounded (the default). No hard cap was enforced; the targets were prompt-level.
- **Agents:** 4 in total, with no retries:
  - 3 reviewers: px-capacity on opus, about 31 tool calls; btsort on sonnet, about 53; tc on sonnet, about 57.
  - 1 runtime-verification worker on sonnet, about 29 tool calls.
- **Per-assignment target:** about 60 tool calls. All were met except tc, which reached about 57 against its 45 target, a small overshoot.
- **Usage:** measured per-agent tokens (harness-reported) were about 109k, 185k, 197k and 106k. Coordinator usage was not measured.
