# Code review: PR #8845 (CBRD-27924), attempt 2 at `24d9de4fde`

**Goal.** This is the `cubrid-pr-flow` self-review of [CUBRID/cubrid#8845](https://github.com/CUBRID/cubrid/pull/8845). The PR makes standalone `compactdb -S` rewrite each row through the attribute layer (`boot_compact_rewrite_instance`). As a result, the OOS layout and the rejection of records that need a big record follow the normal update path. Attempt 1 at `e6cea5272c` found one blocking defect: F1 [P2]. This attempt reviews the fix commit first, then the whole PR at the new head.

**Result.** The blocking defect F1 is fixed, and so are the P3 findings F2, F3 and F4. The new per-row system operation that fixes F4 was tested by fault injection at three write points and by crash restart at four points. Its abort leaves the row, its OOS chains and its index entries unchanged, and no reclaim postpone from an aborted row runs. **There is no confirmed defect at this head.** What remains is one carried-over performance note (F5, model only), two optional suggestions, and two pre-existing issues for separate tickets.

## Verdict

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings | none (P0 0, P1 0, P2 0, P3 0) |
| Blocking | 0 |
| Follow-up review required | **no**. Every assigned invariant has execution evidence (level 4–5) or a complete source argument. The open items in [Limits](#limits-and-unverified-risks) are not material for this change: they are callee error exits shared with every other per-row system-operation caller. |
| Approval | Not submitted: the PR author (`vimkim`) is the authenticated account. |

## Snapshot

- Comparison: `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 24d9de4fde4b58e5eb0412c5f9eea17adae2940a`
  - base (develop) = merge base `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`
  - head `24d9de4fde4b58e5eb0412c5f9eea17adae2940a` (rechecked before publication: unchanged, draft, open)
  - previous reviewed head `e6cea5272c7e6d8d93b0dbd68c46bd37056f2537`
  - Patch sha256: full PR `44f054d6…0507`, delta `efbc0a21…1f54`.
- Delta `e6cea5272c..24d9de4fde`, one commit, "Skip the foreign-key check and roll back a failed row in standalone compactdb":
  - `src/storage/compactdb_sr.c` (+24/−1)
  - `src/executables/compactdb.c` (+4/−1)
- Full PR paths: `compactdb.c`, `compactdb_sr.c`, `heap_file.c`, `boot_sr.h`. `heap_file.c` and `boot_sr.h` did not change since attempt 1, which cleared them.
- Previous report: [attempt 1](../code-review-pr8845-e6cea52/report.md).

## Status of the attempt-1 findings

| ID | Attempt 1 | Change at `24d9de4fde` | Evidence | Status |
|---|---|---|---|---|
| F1 [P2] | FK check made `compactdb -S` fail on an orphan child row loaded by `loaddb -S` | `not_check_fk = true` ([compactdb_sr.c:603](https://github.com/CUBRID/cubrid/blob/24d9de4fde4b58e5eb0412c5f9eea17adae2940a/src/storage/compactdb_sr.c#L600-L616)) | Coordinator replay of attempt 1's probe: `3 objects processed`, exit 0, `checkdb` 0. Before the fix: `Only 2 out of 3`, exit 1. ([evidence/coordinator/replay-r1-a2.txt](evidence/coordinator/replay-r1-a2.txt)) | **Fixed** |
| F2 [P3] | Global `failed_objects` blocked dropping old representations of later classes | Per-class snapshot `class_failed_objects` (compactdb.c:369–468) | Replay: class `a1` with rejected rows keeps `#Repr = 3`; the next class `b1` drops from 3 to 1; `checkdb` 0 ([evidence/coordinator/replay-f2-repr.txt](evidence/coordinator/replay-f2-repr.txt)) | **Fixed** |
| F3 [P3] | `ref_class_oid` read uninitialized in `process_value` | `OID_SET_NULL` before use (compactdb_sr.c:103) | `heap_prepare_get_context` fills the class only when it is NULL (heap_file.c:7524–7528). Level 3. | **Fixed** |
| F4 [P3] | No per-row rollback, so a failed row could commit a partial write | Per-row system operation: abort on failure, attach on success | See [Per-row system operation](#per-row-system-operation-f4-fix). Level 5. | **Fixed** |
| F5 [P3] | Per-row setup cost and duplicated reference probe (model only) | Unchanged. The fix adds one system operation per row. | Model only, not measured | Carried over as a non-blocking note |

Both Greptile threads are resolved:
- Thread 1, the P1 about `DB_TYPE_OBJECT`, was disproved in attempt 1.
- Thread 2, about a failed write being committed, is the same issue as F4 and is fixed by the system operation.

## Per-row system operation (F4 fix)

The function now runs `log_sysop_start` → `locator_attribute_info_force (…, not_check_fk = true, …, UPDATE_INPLACE_CURRENT_MVCCID, …)`. On failure it calls `heap_oos_begin_insert_publication` and then `log_sysop_abort`. On success it calls `log_sysop_attach_to_outer`.

### Safety facts and evidence

The recovery/OOS reviewer (R1, opus) and the systems reviewer (R2, sonnet) answered the same question independently: does a failed row's aborted operation leave the row, its OOS chains and its index entries as they were, with no postpone from it running at commit, and is the operation stack balanced? Both answered yes with executed evidence.

| Fact | Why it holds | Evidence |
|---|---|---|
| The abort undoes the row's OOS insert, heap update and B-tree changes | `log_sysop_abort` → `log_rollback` up to the operation's last-parent LSA (log_manager.c:4259–4314). Committed nested operations such as page or OOS-file allocation stay. That is consistent, because the heap header's `oos_vfid` changes in the same nested operation (heap_file.c:14580–14607). | Errors injected after `locator_finalize_oos_record` (locator_sr.c:7969), after `heap_update_logical` (7978) and after `locator_update_index` (8004). The aborted row reads back unchanged, and its old OOS chain is intact. OOS record count is 9/120324 before and after. The index value count is restored (2 → 2). `checkdb` 0. Level 5 (R1, R2; coordinator replay). |
| A reclaim postpone logged inside an aborted operation never runs | `log_rollback` ends with `m_log_postpone_cache.reset ()` (log_manager.c:8334), so commit falls back to the log scan. `log_get_next_nested_top` collects the `LOG_SYSOP_END_ABORT` range, and `log_do_postpone` skips it (8605–8625). Restart postpone uses the same path (log_recovery.c:1669, 4614). | Trace with a failure at row 3 of 5: 4 reclaims (rows 1, 2, 4, 5). Row 3's old chain `4931\|0` is untouched, and run 2 reclaims it with outcome `RECLAIMED`. Coordinator replay is identical ([evidence/coordinator/replay-oos-row3-none.txt](evidence/coordinator/replay-oos-row3-none.txt)). Level 5. |
| Attach hands the postpones of a successful row to the transaction | With `topops.last == 0`, `log_sysop_attach_to_outer` copies `posp_lsa` to `tdes->posp_nxlsa` when that is NULL (log_manager.c:4373–4378). It writes no `SYSOP_END`, so later postpones stay in the scanned range. | `posp_nxlsa` goes from -1\|-1 to 166\|9488 after row 1. The postpones of rows 2, 4 and 5 run. Level 5. |
| The operation stack is balanced | `locator_attribute_info_force` and `locator_update_force` open no operation of their own. The nested heap and OOS operations pair start with commit or abort on every exit. | The stack level is -1 before each row's start and 0 at abort or attach, for every row, including rows after an abort. Level 4. Callee error exits: level 2–3 (see Limits). |
| Crash restart is consistent | The undo of a loser transaction covers attached records. Restart postpone skips aborted ranges. | SIGKILL after a log flush at four points: (a) before the abort, (b) after `LOG_SYSOP_END_ABORT`, (c) at commit entry, (d) at the 2nd reclaim during commit. (a)–(c) roll back fully. (d) reruns exactly rows 2, 4 and 5. Data md5 is unchanged and `checkdb` is 0 in every case. Coordinator replayed (d) ([evidence/coordinator/replay-oos2-row3-killd.txt](evidence/coordinator/replay-oos2-row3-killd.txt)). Level 5. |
| Resetting the OOS publication state before the abort is harmless | It clears only `thread_p->oos_oids` and `tdes->oos_insert_lsa_queue`, which only replication reads (heap_oos.cpp:892–905). It matches loaddb (load_server_loader.cpp:1031, 1062). | Level 3. |
| Plain `log_sysop_abort` rather than `…_and_defer_wake` is correct | The function is SA-only. `lock_deferred_wake_mark` has a body only in SERVER_MODE (lock_manager.c:8400–8409), and SA has no waiters. | Level 3. |

### Skipping the FK check (F1 fix)

- `not_check_fk` is read only at `locator_update_force` (locator_sr.c:8046), where it gates the read-only `locator_check_foreign_key`. Index maintenance, unique checks and parent-key handling (`locator_update_index`) do not depend on it.
- The rewrite can change a key in only one way: it sets an FK on an object-typed column to NULL (`process_value`). The FK check never flags a NULL key (locator_sr.c:4281–4289). R2 confirmed that an FK can be defined on an object column (`probe-fk-objcol.txt`).
- So the skipped check could only have rejected rows that were already orphans, which is the F1 failure.

### Error path

- `ASSERT_ERROR ()` holds: `rec_descriptor != NULL` makes the early returns that set no error unreachable.
- The injected error text survives the abort.
- The caller's `er_clear ()`, `return 0` and `failed_objects++` let the next row continue, and the run commits.

## Non-blocking notes (`minor_findings`)

1. **F5 (carried over, model only).** Per-row `heap_scancache_start_modify`/`heap_attrinfo_start` and a duplicated reference probe. The fix adds one system operation per row. Measure on a large table if compactdb time matters.
2. **Optional debug check.** Add `assert (log_get_system_op_level (thread_p) == 0)` before the abort and the attach in `boot_compact_rewrite_instance`. A callee that leaked a nested operation would then fail in debug instead of having only its inner level aborted.
3. **Optional consistency.** The client-server path (`process_object`, compactdb_sr.c:~267) still passes `not_check_fk = false`, so `compactdb -C` still fails on an orphan child row. That is the behaviour before this PR. Changing it too would keep `-S` and `-C` the same.
4. The publication reset at compactdb_sr.c:610 duplicates the one in `locator_attribute_info_force` (locator_sr.c:10073–10076). It is harmless and can stay for symmetry with loaddb.

## Pre-existing issues (not attributed to this PR)

| ID | Issue | Evidence | Suggested action |
|---|---|---|---|
| PE-1 | The client probe leaves `ER_HEAP_UNKNOWN_OBJECT` set after a successful rewrite of a row that references a deleted object. `desc_disk_to_obj` returns that stale error for the next row. | Reproduced again at this head: `Only 1 out of 3`, exit 1. A second run processes 3/3 (R2 `probe-ep-control-dangling.txt`). | Separate ticket, or `er_clear ()` after the probe |
| PE-4 (new) | `desc_obj->updated_flag` is set by `get_desc_old` (load_object.c:891) and cleared only once per class (load_object.c:103). After the first old-representation row, every later row of that class is rewritten, even rows already in the last representation. | Observed by both reviewers: run 2 rewrites the aborted row and every row after it (`stored_repr=2 last_repr=2`). With OOS this repeats the chain copy and the reclaim. There is no correctness impact. | Separate ticket (clear the flag per row) |
| PE-2 | `heap_update_relocation` logs the reclaim postpone before `heap_insert_newhome` | Still unverified. For compactdb the postpone is now inside the row's operation, so a later failure aborts it. That contains the issue here but does not fix it. | Separate ticket (unchanged) |

## Limits and unverified risks

- **Callee-internal error exits were not injected.** Examples: an OOS insert failing partway through a batch, or a B-tree insert or delete failing after a split or merge operation. Faults were injected only after a callee returned.
  - Next check: gdb `return` with `er_set` inside `oos_insert_many` after its first chunk and inside `btree_insert_internal` after a split, then check the operation level and `checkdb`.
  - Not material for this PR. The same contract already backs the per-row operation in `load_server_loader.cpp:1022–1042` and `xlocator_force`, and the source audit found no leaking path.
- **The new chain of a failed row was not counted directly by R1.** R2's OOS record count (9 before and after) covers it for the three injection points.
- **The `heap_update_relocation` failure path (PE-2) was not executed.**
- **Release build not tested.** All runs used a debug_gcc build of the pinned head.
- **Not applicable.**
  - HA, replication and CDC: SA-only path, no replication log.
  - Server mode: `boot_compact_rewrite_instance` is compiled only under `SA_MODE`.

## Coverage and checks

Coverage is in [coverage.md](coverage.md). Reviewer reports: [R1 recovery/OOS](reviewers/recovery-oos.md), [R2 systems](reviewers/systems.md). The reviewers' raw probe outputs stay in the local review run directory; the coordinator replays below and their scripts are published with this report.

| Check | Command (through `coordinator/env.sh`, private install of the pinned head) | Result | Artifact |
|---|---|---|---|
| Build | `just build-and-install` in the author worktree at `24d9de4fde`, then `cmake --install build_preset_debug_gcc --prefix <private>` | Compiled `compactdb_sr.c` for the `cubrid` and `cubridsa` targets. The shared-prefix install was refused because the author's `cub_master` was running, so the private prefix was used. | `coordinator/build.log` |
| F1 replay | [`replay-r1.sh`](evidence/coordinator/replay-r1.sh) `<work>` (attempt 1 probe) | 3/3, exit 0, `checkdb` 0 | [replay-r1-a2.txt](evidence/coordinator/replay-r1-a2.txt) |
| F2 replay | R2 [`probe-f2.sh`](evidence/coordinator/probe-f2.sh) `<work>` | `a1` 3→3, `b1` 3→1, `checkdb` 0 | [replay-f2-repr.txt](evidence/coordinator/replay-f2-repr.txt) |
| Abort / postpone replay | R1 [`probe-oos.sh`](evidence/coordinator/replay-probe-oos.sh) `<work> <db> 3 none` | 4 reclaims, row 3's chain intact, run 2 reclaims it, `checkdb` 0 twice | [replay-oos-row3-none.txt](evidence/coordinator/replay-oos-row3-none.txt) |
| Restart replay | R1 [`probe-oos2.sh`](evidence/coordinator/replay-probe-oos2.sh) `<work> <db> 3 d` | Restart reran rows 2, 4, 5 only, data unchanged, `checkdb` 0 | [replay-oos2-row3-killd.txt](evidence/coordinator/replay-oos2-row3-killd.txt) |
| Reviewer probes | R1: 9 gdb or kill runs. R2: 10 injection or control runs. | As above | `reviewers/*.md` |

All probe databases were deleted after their runs.

## Budget

- **Mode:** bounded, with no user limit and no hard cap enforced. Two reviewers plus the coordinator.
- **Targets and actuals:**

  | Seat | Target | Actual |
  |---|---|---|
  | R1 | 40 min | about 55 min, about 237k subagent tokens |
  | R2 | 30 min | about 75 min, about 291k subagent tokens |

  Both reviewers went over their targets. The extra time went into building the OOS fault-injection harness and correcting the probe setup.
- **Coordinator:** spent extra time on a private install because the shared one was busy and the first environment wrapper was missing Java and the temporary directory.
- **Usage:** account-wide usage cannot be attributed per agent. There were no retries and no continuation agents.
