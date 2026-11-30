# R2 Concurrency + Recovery review of PR #8844 at pinned head 42671ec188

**Verdict.** I found no P0, P1 or P2 defect. Q2 is cleared. I found four P3 observations. Everything below is source analysis (evidence level 2–3); no code, test or DB was executed. The SQL scenarios in section 6 are unrun and are for coordinator replay.

## 0. Identity and scope

```
$ git rev-parse HEAD
42671ec18852ac708933aa45e42dc3b9de26497b      (matches pin)
$ git status --short            -> clean
$ git merge-base HEAD 7bfcaf7c8c -> 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5   (matches base)
$ git diff --stat 7bfcaf7c8c HEAD
  msg x2, error_code.h, schema_manager.c (+142), execute_schema.c (+90), 2 unit-test files
  No change under src/transaction or src/storage.
```

- **Server code is unchanged by the PR.** I confirmed with `git show 7bfcaf7c8c:...` that `xlocator_upgrade_instances_domain` already had `check_only`. The client recursion `do_check_rows_fit_in_hierarchy` already existed at base, and the PR's new function mirrors it.
- **Inspected paths:**
  - `src/object/schema_manager.c`: `update_class`, `flatten_subclasses`, `abort_subclasses`, `update_subclasses`, `lock_subclasses_internal`, `install_new_representation`, `allocate_disk_structures`, `sm_update_statistics_without_gathering_stats`.
  - `src/object/authenticate_access_class.cpp`: `fetch_class`, `au_fetch_class_force`, `au_fetch_class_internal`.
  - `src/query/execute_schema.c`: `do_alter`, `do_alter_one_clause_with_template` (ADD and MODIFY paths), `do_create_entity` error path, both check functions.
  - `src/transaction/locator_sr.c`: `xlocator_upgrade_instances_domain`, `xlocator_lock_and_fetch_all`.
  - Also `locator_cl.c`, `network_interface_cl.c` and `network_interface_sr.cpp`, `transaction_cl.c`, `mvcc.c`, `mvcc_table.cpp`, `heap_file.c`, `log_manager.c`, `transaction_transient.cpp`, `lock_manager.c`, `work_space.c`, `db_temp.c`, `schema_template.c`.

## 1. Q2: update_class rejection leaves every class unchanged

**Answer: yes (level 3, source path argument).**

- **State at the rejection point.** The new check runs at `schema_manager.c:13399-13408`, after `flatten_subclasses` and before `classobj_make_class`, `locator_add_class` and `install_new_representation`. At that point:
  - Existing top class: `class_->new_ == flat`.
  - Each subclass: `new_` holds its own flattened template.
  - Locks: SCH_M on the top class (`DB_FETCH_WRITE` on a class maps to SCH_M, `locator_cl.c:2108`) and on every subclass via `lock_subclasses_internal`.
  - Dirty flags: set on the top class and on each subclass. `au_fetch_class(..., AU_FETCH_UPDATE)` and `flatten_subclasses` call `locator_update_class`, which calls `ws_dirty`.
- **Error path is the same one `flatten_subclasses` failures already used.** It runs `abort_subclasses(newsubs)`, `classobj_free_template(flat)`, `class_->new_ = NULL` and `goto end`, then `ml_free` of the three lists.
  - Subclass `new_` templates are freed and NULLed in `abort_subclasses` (`:12963-12973`).
  - `flat` is freed once. `class_->new_` points at it and is NULLed afterward, so there is no double free.
  - There is no leak of `flat` or of the subclass flats.
  - For CREATE (`class_ == NULL`) the `new_` reset is skipped correctly. `newsubs` is empty, and `template_->op` is still NULL because `locator_add_class` has not run.
- **The new subclass loop adds no locks and no new dirty marks.**
  - `check_min_record_size_of_subclasses` calls `au_fetch_class_force(sub->op, ..., AU_FETCH_UPDATE)` on exactly the list `flatten_subclasses` just fetched. `fetch_class` uses `locator_update_class`, which calls `locator_fetch_class(DB_FETCH_WRITE)` on an already-SCH_M, cached class and then `ws_dirty` again (`authenticate_access_class.cpp:456-470`).
  - `heap_get_maxslotted_reclength` is a constant-returning RPC that touches no lock and no workspace.
  - Nothing is installed: `install_new_representation`, `allocate_disk_structures`, `update_supers`, `update_subclasses` and the statistics update are all unreached.
- **Template ownership.** `update_class` does not free `template_` on failure; `dbt_finish_class` documents that the caller keeps it.
  - ALTER ADD path (`execute_schema.c:616-623`): `dbt_abort_class(ctemplate)` followed by `tran_abort_upto_system_savepoint(UNIQUE_SAVEPOINT_ADD_ATTR_MTHD)`.
  - Generic ALTER tail (`:1402-1410`): the same pair.
  - CREATE `error_exit` (`:10523-10541`): `dbt_abort_class` plus rollback to `UNIQUE_SAVEPOINT_CREATE_ENTITY`. That rollback drops the reserved class name via `locator_drop_transient_class_name_entries` (`log_manager.c:5415`).
- **Error preservation.** Nothing between `ERROR3` and the caller's `er_errid()` clears the error. I checked `abort_subclasses`, `fetch_class` (no `er_clear` in `authenticate_access_class.cpp`), `classobj_free_template` and `ml_free`.
- **Transaction usability.**
  - Locks persist until transaction end, the same as for any failed DDL.
  - The class and subclass objects stay dirty in the workspace until the caller's rollback (`ws_abort_mops` / `ws_filter_dirty`) clears them. Without a rollback they would be re-flushed unchanged at commit, which is harmless because the representation id is unchanged.
  - No catalog or heap state is touched.
- **Cleared hypotheses:**
  - Check cannot fire for non-raising updates: `new_size <= old_size` returns early. Constraint rename, comment and status callers at `schema_template.c:3070`, `:3253` and `:5020` therefore cannot hit the new error.
  - Calls with `needs_hierarchy_lock=false` skip both flatten and the subclass check consistently. `sm_update_class_with_auth` has no external caller anyway.
  - System-class creation is excluded by `sm_issystem` / `sm_check_system_class_by_name` before any server RPC.
- **Not verified here:** the `att->type` non-NULL assumption inside `sm_min_record_size` for flattened attributes, and the byte arithmetic of the lower bound. Both belong to the Systems and Storage reviewers.

## 2. ALTER ADD COLUMN check path

- **Flush is not needed in `do_run_upgrade_instances_domain`, and the check is not a no-op (level 2–3).**
  - It does not flush. It only calls `locator_upgrade_instances_domain`, the client RPC stub.
  - The flush has already happened inside `dbt_finish_class` → `update_class`:
    - `allocate_disk_structures` (outermost call, `dont_decache_constraints_or_flush == 0`) runs `locator_update_class` then `locator_flush_class` (`schema_manager.c:11595-11603`).
    - `update_subclasses` calls `allocate_disk_structures` per subclass.
    - `update_class` ends with `sm_update_statistics_without_gathering_stats`, which calls `locator_flush_all_instances` and `locator_flush_class`.
  - `install_new_representation` with `needrep` (always true for ADD COLUMN) flushes resident instance MOPs and DECACHEs them first (`:12433-12446`), so the server sees the transaction's own uncommitted rows.
  - On the server, the class update goes through `catalog_update` (`locator_sr.c:7579`), which adds the new representation. `heap_attrinfo_start(..., -1, ...)` in the scan then loads the latest one.
  - The base MODIFY path (`:11101-11110`) relies on the same ordering after its `dbt_finish_class`.
- **Check-only lock and scan behaviour.**
  - `xlocator_lock_and_fetch_all` takes class SCH_M (already held, so granted) and X on each instance. Instance X is granted implicitly because the class lock is SCH_M (`lock_manager.c:4069-4076`, `:9916-9920`). There is no per-row lock-table growth.
- **"att_id is not used" is verified.** In the server, `att_id` is used only in the `att_id < 0` argument check and in `heap_object_upgrade_domain`, which is the non-check branch. The check branch (`locator_sr.c:14788-14797`) runs `heap_attrinfo_read_dbvalues` then `heap_attrinfo_prepare_record(..., false)` on every row. Nothing is skipped on attribute lookup and nothing depends on the value changing. The client asserts `att_id >= 0`, and installed `att->id` is always assigned.
- **Row layout and writes.**
  - `prepare_record` is given a `heap_pending_record`, so OOS payloads are retained in memory and not inserted (`heap_file.c:15611-15637`).
  - The row-size check `heap_is_big_length(inline_size_after_oos)` runs before any OOS write, so the layout step writes nothing. The same rule produces -1397 later at a real UPDATE.
  - LOBs are excluded (`copy_lobs=false`).
- **Error code preservation.**
  - The server returns `error` and calls `return_error_to_client`; the client unpacks `success` (`network_interface_sr.cpp:10532-10541`, `network_interface_cl.c:11027-11032`). The code is -1397 (`ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE`).
  - The new path returns the local `error`, so the return value is correct by construction.
  - `tran_abort_upto_system_savepoint` → `tran_internal_abort_upto_savepoint` sets no error on a successful abort (`transaction_cl.c:1294-1317`). I found no `er_clear` in that function, `sm_transaction_boundary`, `ws_filter_dirty`, `au_reset_authorization_caches` or the `log_abort_partial` region. The message therefore survives.
  - Adjacent precedent exists: `do_update_new_notnull_cols_without_default` returns a server error after the same rollback.
- **Rollback correctness.**
  - The savepoint is taken after `dbt_edit_class`, so the rollback undoes the catalog representation, the class record and the subclass flushes.
  - Client: `ws_abort_mops(false)` decaches every MOP on the commit list, which includes the SCH_M-locked class MOPs, and clears lock hints (`work_space.c:3558-3603`). In SA_MODE `ws_clear()` runs.
  - Server: class-representation caches are decached for classes modified after the savepoint LSA (`log_manager.c:5413`, `transaction_transient.cpp:127`).
  - After the first rollback, `do_alter`'s `error_exit` rolls back again to `UNIQUE_SAVEPOINT_MULTIPLE_ALTER`, which is harmless.
- **Stale ctemplate.** After the successful `dbt_finish_class` the template is freed and the new error path does not use it. The new early `return` is consistent with the neighbouring `dbt_edit_class` failure return.

## 3. Recursion through `smclass->users`

- **Partitions.**
  - Partitions are subclasses in `users` and inherit the FORCE_INLINE flag. `classobj_copy_att` copies `SM_ATTFLAG_OOS_STORAGE_MASK` (`class_object.c:6485`).
  - Each partition heap is scanned once. The partitioned parent has an empty heap, so its scan is trivial.
  - A class with a NULL HFID is skipped. The client creates the heap lazily and sets `ch_heap` itself (`locator_create_heap_if_needed`, `locator_cl.c:5543-5570`), so NULL means the class never held rows.
- **Diamond inheritance** visits the shared subclass twice. That is a redundant scan, not an incorrect one. Level 2.
- **Authorization.**
  - `AU_SAVE_AND_DISABLE` is needed only around the fetch. `xlocator_upgrade_instances_domain` performs no authorization check.
  - The ALTER privilege was already checked at `dbt_edit_class`.
- **Stale-pointer risk is no worse than the base pattern.**
  - Between `smclass` and the recursion, the only calls are a server RPC that never touches the client workspace and `au_fetch_class_by_classmop(AU_FETCH_READ)` on a class that already holds SCH_M and a cached object.
  - `do_check_rows_fit_in_hierarchy` (base) and `lock_subclasses_internal` iterate `->users` across recursion and fetches the same way.
  - The server's `LC_FETCH_DECACHE_LOCK` objects are consumed server-side in the scan loop.

## 4. Concurrency

- **DML cannot interleave.**
  - The ALTER holds SCH_M on the class and every subclass. SCH_M is incompatible with every other lock, so a concurrent DML transaction either holds IX and the ALTER waited, or it waits until the ALTER commits.
  - This holds from `dbt_edit_class` through the check.
- **No false reject from MVCC visibility.** The scan uses `mvcc_satisfies_dirty`. The snapshot struct is only partly initialised on the stack (`locator_sr.c:14713`), but `mvcc_satisfies_dirty` only writes `lowest_active_mvccid` and `highest_completed_mvccid` and does not read the other fields (`mvcc.c:516-533`).
  - Rows deleted by the transaction itself return `TOO_OLD_FOR_SNAPSHOT` and are skipped.
  - Rows deleted by a committed transaction are skipped.
  - Rows inserted by the same transaction are visible and checked.
  - Rows touched by other active transactions cannot exist under SCH_M.
  - Skipping own-deleted rows is safe: no savepoint can undo the DELETE while keeping the ALTER.
  - `heap_vacuum_all_objects` is bounded by the global oldest-visible threshold, which this transaction's own active state holds back.
- **The scan is an in-place re-layout of the latest version only.** It does not use the transaction snapshot, so rows committed after the snapshot are covered too.

## 5. Recovery

- **The "check is read-only" premise is not fully true (details in finding F1).** In `check_only` mode the server still runs `heap_vacuum_all_objects` (`locator_sr.c:14733`), which calls `vacuum_heap_page` and writes vacuum log records on the user thread. Those records are system-op work, committed and not undone by the savepoint rollback.
  - They remove only records invisible to everyone at or above the threshold, so this is a side effect and not an atomicity break.
- **Everything else is read-only.** The row layout writes nothing, as shown in section 2.
- **Crash during the ALTER is ordinary DDL atomicity.** Catalog and class-record writes are ordinary transactional log records. Rollback to the savepoint, or restart undo of the uncommitted ALTER, removes the new representation. The check adds no durable state of its own.
- **HA is not applicable.** The PR adds no log record kind, and the only new log traffic is the existing vacuum records.

## 6. Candidate findings (all source-only, evidence level 2, none reproduced)

### F1. P3, ADD COLUMN on FORCE_INLINE tables becomes a full-heap scan plus vacuum plus vacuum freeze

- **What.** The check runs under SCH_M and does the following per scanned class:
  - It calls `lock_global_oldest_visible_mvccid()` (`locator_sr.c:14729`). That raises `m_ov_lock_count`, which stops `update_global_oldest_visible` from advancing until this transaction commits or aborts (`mvcc_table.cpp:664-690`, `log_manager.c:6026` and `:6313`).
  - It runs `heap_vacuum_all_objects` over the whole heap.
  - It scans every row.
- **Why it matters.** Before the PR, ADD COLUMN was metadata-only. Now it is O(table) under SCH_M, and in a multi-statement transaction the system-wide vacuum progress is held back until commit.
- **Change.** The server code is pre-existing; the PR extends its reach.
- **Suggested direction.** Document it, or skip the vacuum pass when `check_only`. Ask the Storage/Performance reviewer to size it.

### F2. P3, FORCE_INLINE gating is narrower than its stated premise

- **What.** The comment on `do_check_force_inline_rows_fit_in_hierarchy` says that without a FORCE_INLINE column "every variable-length value that does not fit can move to OOS". That is not true:
  - Only values larger than `OR_OOS_INLINE_SIZE` are demotable (`heap_file.c:14458`).
  - An already-stubbed value keeps its stub inline (`:14395-14399`).
- **Gap.** A row near the limit made of fixed columns plus short variable values can overflow after ADD COLUMN even when `min_record(F+add) <= L`. The DDL check passes because it assumes every variable value is NULL, and no scan runs because there is no FORCE_INLINE column.
- **Unproven.** No run was done and the byte arithmetic is not checked. Needs coordinator replay. Parametric repro in section 7, R5.

### F3. P3, other row-widening DDL has no row check

- ADD SUPERCLASS and similar paths end in the generic `dbt_finish_class`. They are checked at DDL time only on the fixed part, with no row scan. A FORCE_INLINE child whose rows were near the limit can later fail UPDATE.
- The PR scopes the row check to ADD COLUMN, so this is coverage, not a regression.

### F4. P3 hygiene, rollback is not guarded for unilateral abort

- **What.** The new branch rolls back to the savepoint unconditionally. Sibling branches (`do_update_new_notnull_cols_without_default` and the MODIFY `exit` path) guard with `error != ER_LK_UNILATERALLY_ABORTED`.
- **Impact.** If the server had already aborted the transaction, the partial abort could fail and replace the original error. Reachability is low because the check's class lock is already held and instance locks are implicit.

### Unrelated old defect (not caused by the PR)

- `schema_template.c:3069-3073`, `:3252-3257` and `:5019-5024` claim "sm_update_class() frees the template even on error". `update_class` frees `template_` only on success. These callers therefore leak on failure.
- None of these three callers can trigger the new error.

## 7. Replay scenarios (not executed)

Default 16K page; the maximum record size L is printed in -1425 and -1397 messages. Syntax is taken from the unit tests (`BIT VARYING STORAGE FORCE_INLINE`); adapt the inheritance syntax if needed.

- **R1, the check fires.**
  ```sql
  CREATE TABLE t_fi (id INT, a BIT VARYING STORAGE FORCE_INLINE);
  INSERT INTO t_fi VALUES (1, CAST(REPEAT('AA', 12000) AS BIT VARYING));
  COMMIT;
  ALTER TABLE t_fi ADD COLUMN b BIT(48000);
  ```
  - Predicted: error -1397 and column `b` absent from `db_attribute`.
  - `UPDATE t_fi SET id = 2;` should then succeed under the old schema.
  - Base (7bfcaf7c8c): ALTER succeeds and a later UPDATE fails with -1397.
- **R2, hierarchy.** Create `p(id INT)` and `c` under `p` with a FORCE_INLINE column (adapt the inheritance syntax if needed). Insert a 12000-byte value into `c`. Run `ALTER TABLE p ADD COLUMN b BIT(48000);`.
  - Predicted: -1397 raised by the scan of `c`, nothing installed.
- **R3, partitioned.** Create a table with a FORCE_INLINE column `PARTITION BY HASH(id) PARTITIONS 2`, insert two big rows, then run the ADD COLUMN.
  - Predicted: -1397 once; both partitions unchanged.
- **R4, Q2 rejection plus reuse.**
  ```sql
  CREATE TABLE p2 (id INT);
  CREATE TABLE c2 UNDER p2 (f BIT(100000));
  ALTER TABLE p2 ADD COLUMN g BIT(60000);   -- predicted -1425 naming c2
  ALTER TABLE p2 ADD COLUMN h INT;          -- predicted success
  ```
  - After the rejection: `p2` and `c2` unchanged; the later ALTER and `INSERT INTO c2 (id) VALUES (1)` succeed.
  - Run on an assert-enabled build.
- **R5, F2 hole (parametric).**
  - Derive L from the -1425 message (the %3$d value) with a probe table.
  - Choose a fixed part F so that `min_record(F + add)` is just below L.
  - Seed one row with a short VARCHAR value (about 10-20 characters).
  - Add a fixed column of about 100 bytes.
  - Predicted: the ALTER succeeds, and a later UPDATE of that row fails with -1397.

## 8. Unresolved and coverage

- The lower-bound arithmetic and the `att->type` non-NULL assumption are not verified.
- Instance X-lock implicitness (`lock_manager.c:4069-4076`) is source-argued, not measured.
- **Coverage: partial.** All assigned questions are traced to source at levels 2–3. No execution was possible under the read-only, no-build, no-database rules. Tool budget: about 70 calls used of roughly 80.