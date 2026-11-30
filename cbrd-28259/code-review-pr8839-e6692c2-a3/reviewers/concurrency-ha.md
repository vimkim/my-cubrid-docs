# Concurrency/HA review, PR #8839 attempt 3 (pinned head `e6692c2d05`)

**Verdict: F2 is fixed by the routing change, and I found no new P0, P1 or P2 defect. The evidence is source-only (level 2-3), with no executed probe.** All residual items below are source-only risks that I could not attribute to this commit.

## Pinned identity

- `git rev-parse HEAD` printed `e6692c2d0542d0594a584a7bc6568d4d794bb0d4`.
- `git status --short | wc -l` printed `0`, so the checkout is clean.
- `gh-pr-info` printed `{"baseRefName":"develop","headRefName":"CBRD-28259","headRefOid":"e6692c2d…","number":8839,"state":"OPEN",…}`. The head repository is not in that output. The PR is vimkim's own implementation PR.
- Base and merge base are `7bfcaf7c8c`; the previous reviewed head is `3480a79914`.
- I read `incremental.diff` and the full `patch.diff`.
- `build.log` ends with `exit=0`, so the debug build passes.
- `grep` finds no remaining `has_errors_filtered_for_insert` anywhere in the tree.

## Inspected paths

- `src/loaddb/load_server_loader.cpp`: `flush_records` (`:966-1072`), `finish_line`, `init`, `start_scancache` and `stop_scancache`.
- `src/loaddb/load_error_handler.cpp`, `load_common.cpp`, `load_object.c`, `load_db.c`, `load_session.cpp`.
- `locator_sr.c`: `locator_insert_force`, `locator_multi_insert_force`, `locator_add_or_remove_index_internal`.
- `btree.c`, `btree.h`, `btree_unique.cpp`, `heap_file.c`, `heap_oos.cpp`.
- `lock_manager.c`, `log_manager.c`, `log_tran_table.c`, `replication.c`.

No commands were run to produce evidence files, so there are no evidence-directory paths.

## Invariants

### 1. Per-row path under concurrent workers: nothing in the per-row path is new

| Fact | Evidence | Level |
|---|---|---|
| Each batch runs in its own worker transaction (`logtb_assign_tran_index`), so per-row sysops are per worker. | `load_session.cpp:151-153` | 3 |
| Workers take no locks. `lock_object` for a `TT_LOADDB` thread returns `LK_GRANTED` when the class has BU, and nothing goes through the lock manager. | `lock_manager.c:7273-7305` | 2-3 |
| `lock_has_lock_on_object` redirects to the session transaction. | `lock_manager.c:9975-9983` | 2-3 |
| The per-row path uses `pruning_type = DB_NOT_PARTITIONED_CLASS`, so there is no `partition_prune_insert` and no `lock_subclass`. | `load_server_loader.cpp:971`; `locator_sr.c:6876` | 3 |
| A bulk insert takes no row lock (`lock = NULL_LOCK`) and no class IX lock. | `heap_file.c:24208` region; `:26971-26975` | 2 |
| `has_BU_lock` and `force_flags` are computed the same way on both paths. | `load_server_loader.cpp:975-977`; `locator_sr.c:16779` | 2 |

- The batch path also calls `locator_insert_force` for every record, so index insertion per row is identical on both paths.
- `lock_deferred_wake_on_row_write` (`locator_sr.c:6870`) is a cheap atomic load.
- **Unique-stats commit ordering is unchanged.** Both paths leave one net delta per B-tree per worker transaction, applied at commit under the per-B-tree mutex. The attempt-2 level-3 and level-5 argument covers it.
- `SINGLE_ROW_INSERT` changes only the stats accounting at `btree.c:33153`. A grep of `btree.c` for `op_type` shows no other insert-path use.
  - `BTREE_NEED_UNIQUE_CHECK` is true for both op types (`btree.h:62-65`).
  - `is_unique_multi_update` applies only to `MULTI_ROW_UPDATE` (`btree.c:32916`).
- The scan cache is still started with `MULTI_ROW_INSERT`, so `m_index_stats` exists. It stays all-zero on the per-row path.
  - `logtb_tran_update_unique_stats` returns early on zero stats (`log_tran_table.c:3938`).
  - The `is_unique()` check in `stop_scancache` cannot fire here. `add_row` has no callers, so `rows == keys + nulls` always holds.

### 2. HA: replication items and LSAs do not depend on `op_type`

- **Nothing keys on `op_type`:**
  - `repl_insert_lsa` is set in `log_manager.c:2349-2353` and `:2679-2684`, keyed on `rcvindex` (`RVHF_INSERT` / `RVHF_MVCC_INSERT`).
  - `repl_log_insert_internal` (`replication.c:297-550`) has no `op_type` parameter.
  - The replication call at `locator_sr.c:10474-10497` is gated on `need_replication`, `BTREE_PRIMARY_KEY` and `log_does_allow_replication`.
- **Failed-row handling is unchanged.** `log_sysop_abort` calls `repl_log_abort_after_lsa` (`log_manager.c:4283`; `replication.c:814`). This marks the failed row's items `DONT_NEED_FLUSH`, and it is identical for `-670` and for any other code.
- **HA on and no error control file:** `m_ignored_errors` is empty, so `insert_errors_filtered` is false. The loop is still taken because `!HA_DISABLED ()`, and `row_op_type = op_type = MULTI_ROW_INSERT` (`load_server_loader.cpp:972, 1011, 1016`). This is unchanged from the previous head and from base.
- **HA on and an error control file:** `SINGLE_ROW_INSERT`. This was already the case for `-670` and `-886`, and the replication argument above covers it. Level 3, source only; HA was not run.

### 3. Error-filter semantics

- **What the filter vector contains.** `load_db.c:720-741` calls `get_ignored_errors` only when `--error-control-file` is given. `init_load_err_filter` (`load_object.c:1000-1015`) pre-sets these defaults:
  - code `0`;
  - the `ER_DISK_*ALMOST_OUT_OF_SPACE` range;
  - `ER_BO_NOTIFY_AUTO_VOLEXT`;
  - `ER_LOG_MAX_ARCHIVES_HAS_BEEN_EXCEEDED`.
  
  `get_ignored_errors` (`load_object.c:1156-1166`) emits all of them. `+DEFAULT` does not clear `ER_LOG_MAX_ARCHIVES_HAS_BEEN_EXCEEDED` (`:1023-1032`).
- **Consequence.** `m_ignored_errors.empty()` is true exactly when no error control file was given. A comment-only or empty control file also yields a non-empty vector, so it is routed per-row even though only the default warnings are filtered.
- **Server-side matching.** `on_failure` and `is_last_error_filtered` match `er_errid()` against the packed vector (`load_error_handler.cpp:76-82, 162-185`). The vector is serialized and deserialized in `load_common.cpp:252-256, 296-302`. It is read-only after construction, and `get_args()` returns a const reference, so there is no race between workers.
- **The batch path cannot see a filtered error.** With an empty vector `is_error_filtered` is always false, so any batch failure fails the session. `locator_multi_insert_force` can therefore never hit the F2 "filtered, batch silently dropped" case (level 3).
- **Interrupt.** `session::interrupt()` also calls `fail(true)` (`load_session.cpp:439-450`). So an interrupt that is filtered still ends with `is_failed()` true, and the loop returns after `on_failure`.
- **No lock timeout or deadlock victim.** Workers take no locks, so these errors cannot arise on the per-row path. Errors that remain are disk/log exhaustion and fatal errors, and those need the user to list them explicitly.
- **Classification against base:**
  - Partitions on base were always per-row, with the same filter semantics. New: none.
  - Ordinary classes on base were batch unless `-670` was filtered.
    - **Pre-existing defect, now fixed:** a non-unique filtered error dropped the whole batch silently.
    - **New and intentional:** loads whose control file does not list `-670` or `-886` now take the per-row path.
    - **Population is small:** most control-file users list `-670`, which was already per-row.

### 4. Performance and contention (code and model only; the coordinator measures)

- **What is the same on both paths:** the per-row index insertion (see item 1).
- **What differs per row:**
  - one `log_sysop_start` / `log_sysop_attach_to_outer` pair;
  - one `RVHF_INSERT` redo/undo record, instead of a bulk page redo (`pgbuf_log_redo_new_page`);
  - one `RVBT_MVCC_INCREMENTS_UPD` undo record per unique index (`log_tran_table.c:3908-3925`);
  - heap placement through the shared best-space structure (`heap_find_bestpage`, `heap_file.c:4926`) instead of private pages from `heap_alloc_new_page`.
- **Contention model.**
  - The batch path gives each worker private pages and takes no shared latches in the loop.
  - The per-row path lets `loaddb_worker_count` workers contend on best-space pages and the heap header.
  - Each worker's `insert_hint_vpid` reduces this but does not remove it.
- **Abort cost.** A worker abort now undoes each row's log records instead of deallocating bulk pages. This costs more only on session failure.
- **Prior measurement.** Attempt 2 saw about 20% in a debug build for a PK+UNIQUE table loaded with `-670`. Contention scaling with more workers is unmeasured.

## Shared challenge question

**Is every load that can raise a filtered error during insert routed to the per-row path?** Yes (level 3). A filtered error requires a non-empty vector, and a non-empty vector forces the per-row loop at `load_server_loader.cpp:1011`.

**Is every load without an error control file still on the batch path?** Yes when HA is off, because the vector is empty (`load_db.c:720`) and `insert_errors_filtered` is false. With HA on, those loads take the per-row loop with `MULTI_ROW_INSERT`, unchanged.

**Does any load lose rows, corrupt unique stats, or leave partial state after a filtered error?** I found none.

- **Atomicity of a skipped row.** The row's heap insert, OOS inserts and index inserts happen inside the one per-row sysop.
  - `locator_finalize_oos_record` runs inside `locator_insert_force`, after `log_sysop_start` at `:1019`.
  - `log_sysop_abort` rolls back heap, index and OOS work together.
- **Stats.** The B-tree stats increment is logged as an undo record in the same sysop, so abort reverts it. This holds for any failure point because it does not depend on the error code (SF1-SF3, attempt 2, level 3 and 5).
- **OOS bookkeeping.** `heap_oos_begin_insert_publication` clears `thread_p->oos_oids` and `oos_insert_lsa_queue` on the failure path.
- **Rows that are dropped (all pre-existing semantics):**
  - A skipped row is counted neither as inserted nor as failed.
  - A user-listed systemic error silently skips every later row. The batch path lost whole batches instead, so this is no worse.

## Candidate findings

None. I have no reproduced defect, and none of the items below is attributable to `e6692c2d05`.

## Source-only risks (unproven, not attributable to this commit)

- **SR-A (P3, pre-existing, widened by routing).** The error-control-file defaults include code `0`.
  - If a failure returns an error code while `er_errid() == NO_ERROR`, `is_error_filtered(0)` is true. The row (or, on the batch path, the whole batch) is then skipped silently.
  - Debug builds assert (`ASSERT_ERROR`). Release builds do not.
  - By contract every failure sets an error, so this is theoretical.
  - Cheap check: `grep` the `locator_insert_force` error exits for `ER_FAILED` returns without `er_set`.
- **SR-B (P3, pre-existing for `-670` per-row loads on base).** A transient duplicate-key window between concurrent workers.
  - Mechanism: under BU, `use_mvcc = false` (`locator_sr.c:10236`), so index entries carry no MVCC info. Worker A inserts PK key K, then fails at a later index (a filtered `-670` or `-784`) and its sysop abort removes K. Worker B, in an adjacent batch, can see A's transient K, raise `-670`, and have its own valid row skipped.
  - Result: K ends up missing, although sequential semantics would load B's row.
  - Needs a duplicate key across concurrently running batches plus an earlier row failing at a later index.
  - The commit widens the set of "later-index" failures only to any filtered code.
  - Not reproduced. A deterministic repro needs a debugger gate.
- **SR-C (P3, pre-existing for `-670` and partition per-row loads).** CDC visibility depends on the error control file.
  - The per-row path calls `check_supplemental_log` and appends `LOG_SUPPLEMENT_INSERT` per row (`heap_file.c:27071-27077`, `:3062-3076`) when `supplemental_log > 0`. The bulk-logging batch path emits none, so loaded rows are CDC-visible only when an error control file is given.
  - For a row that fails at the index stage the supplemental record stays in the log after the sysop abort. The CDC extractor (`log_manager.c:~11524-11550`) builds `CDC_INSERT` directly from it, so I suspect a phantom INSERT event.
  - Unverified. CDC is outside my assigned HA contract; the coordinator should decide whether to probe it.
- **SR-D (note).** There is no regression test for F2 in this PR's diff. The earlier report asked for one: a partition load with a function index, one bad row, and the error filtered. TC branches live in the separate TC PRs.

## Cleared risks and rejected hypotheses

- **A filtered error inside `locator_multi_insert_force`.** Impossible with an empty vector (level 3).
- **Extra per-row locks on the new path.** Rejected: workers take no locks, there is no partition pruning, and `lock = NULL_LOCK` for bulk (level 2-3).
- **HA replication LSA or item drift from the `op_type` change.** Rejected (level 3, source only; HA not run).
- **Stats double-count or missed revert on a non-unique filtered error.** Rejected. The increment and its undo are in one sysop, and zero stats publish as a no-op (level 3).
- **Interrupt filtered then continuing silently.** Rejected, because the session is failed in `interrupt()`.
- **Commit-ordering change.** Rejected. Both paths yield one delta per B-tree per worker transaction.
- **Compile or ABI break from removing `has_errors_filtered_for_insert`.** Rejected. It had no remaining callers and the debug build passes. A release build is not run.

## Suggested probes (for the coordinator)

1. **F2 replay.** Re-run `coordinator/probe-fidx` from the attempt-2 run on head. It is the function-index probe with the control file listing `-784`. Expect `tf__p__p0` = 99 rows with exit 0. The ordinary control table `tfo` should now also load 99 rows (base: 0), which also confirms the ordinary-class side effect.
2. **Control-file negative.** Use a control file listing only `-784` and input with duplicate PKs. Expect the session to fail on `-670`, showing the batch/per-row switch does not mask unlisted errors.
3. **Default-only control file.** Use an empty or comment-only file and a clean load. The rows and stats should be identical to a no-file run. Timing shows the per-row cost for a file with no real filters.
4. **Concurrency.** Run a multi-batch partition and ordinary load with `-670`, duplicates spread across batches, `loaddb_worker_count` ≥ 4, then `checkdb -S`. For SR-B, interpret survivor-row nondeterminism cautiously.
5. **Release build.** Not run; `-Werror` is the only mode that could surface an unused-symbol issue.

## Coverage and budget

- **Coverage: complete for assigned invariants 1-4 at source level; partial on execution.** No runtime probe was run, and HA, CDC and the release build are unexecuted.
- **Budget:** about 50 tool calls and roughly 20 minutes, within target. No agents were spawned, and no source edits, builds or databases were made.
