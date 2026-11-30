# R2 report: concurrency/recovery and execute_schema, PR #8844 delta 42671ec188..37dd43c4cc

## Pinned identity
- Checkout: ~/gh/cb/CBRD-28051-pr-8844. HEAD is 37dd43c4ccdee3ad0658592b482cffb3eccedf1b, and `git status` was clean.
- `gh-pr-info` reports PR 8844, OPEN, head ref `CBRD-28051`, base `develop`, head oid matching HEAD.
- Delta: `git diff 42671ec188 37dd43c4cc`. It touches 4 files: `schema_manager.c`, `execute_schema.c`, `unit_tests/oos/CMakeLists.txt` and `unit_tests/oos/test_oos_workspace.cpp`.
- Execution: none. The source is read-only and I ran no build or database. Every claim below is evidence level 2 or 3 unless stated. All probes are proposals for the coordinator.

## Inspected paths
- `src/object/work_space.c`: `ml_add`, `ml_free`, `ml_ext_add`, `ml_ext_free`, `ws_is_same_object`
- `src/query/execute_schema.c`: lines 340, 540-720, 1380-1510, 2064, 2845-2935, and 15235-15330
- `src/transaction/transaction_cl.c`: `tran_internal_abort_upto_savepoint`
- `src/object/schema_manager.c`: `sm_delete_class_mop` (13760-14120), `flatten_subclasses`, `abort_subclasses`, `update_subclasses`, `lock_supers_drop`, `get_candidates`, `check_min_record_size`, `check_min_record_size_of_subclasses`, `sm_min_record_size`, and `update_class` as a comparison
- `src/object/class_object.c`: `classobj_make_template`, `classobj_free_template`
- `src/compat/db_class.c`: `db_drop_class_ex`
- `src/storage/heap_file.c:15540-15600`
- `src/parser/csql_grammar.y`: the CREATE and INHERIT grammar
- `msg/en_US.utf8/cubrid.msg`: messages 1397 and 1425
- `unit_tests/oos/CMakeLists.txt` and `unit_tests/oos/test_oos_workspace.cpp`

## 1. execute_schema.c: `do_check_force_inline_rows_fit_in_hierarchy` with `checked` and `ml_add`

**Safety facts (level 2-3)**
- **Allocator pairing is correct.**
  - `ml_add` allocates with `db_ws_alloc` (work_space.c:4698-4745) and `ml_free` frees with `db_ws_free` (4859-4869).
  - `ml_ext_add` and `ml_ext_free` use `Objlist_area`, a different family. The patch pairs `ml_add` with `ml_free`, so there is no mismatch.
  - `ml_free(NULL)` is a no-op.
  - Both calls are client-side, and `execute_schema.c` is not server-mode code.
- **The `added` out-param is correct.**
  - `ml_add` sets `*added_ptr = 1` only after pushing a new link (work_space.c:4725-4739).
  - It sets 0 when the MOP is already present (found, goto error, `added` still 0) and when `mop == NULL`.
  - On allocation failure it returns `er_errid()` without writing `*added_ptr`. The caller initialised `added = 0`, so that is harmless.
  - A class already in the list gives `!added` and `return error` (NO_ERROR), so it is skipped.
- **No leak on any error path.**
  - The only allocation is the `checked` links.
  - The caller calls `ml_free(checked)` unconditionally right after the call (execute_schema.c:635-636), before it examines `error`. It covers the `ml_add` failure, the `au_fetch_class_by_classmop` failure, a scan failure, and a recursive failure.
  - The recursion owns no other allocation, and the links hold no pin on a MOP.
- **The unilateral-abort guard matches existing practice in the same function.**
  - The same function's tail does the same thing for `do_update_new_notnull_cols_without_default` and `do_update_new_cols_with_default_expression` (execute_schema.c:1432 and 1446).
  - The enclosing callers also guard: line 2064 for `UNIQUE_SAVEPOINT_MULTIPLE_ALTER`, and lines 1481 and 1493 for the partition savepoint.
  - `tran_internal_abort_upto_savepoint` (transaction_cl.c:1268-1310) runs `ws_abort_mops`, then `tran_server_partial_abort`. If the server has already aborted the transaction, that call fails and can overwrite `er_errid` (the comment at 1296-1305 says so).
  - The guard therefore avoids a pointless and misleading rollback attempt.
- **Transaction state after the guarded return is correct.**
  - `dbt_finish_class` already consumed `ctemplate`, so there is nothing to `dbt_abort_class`. Calling it would double free.
  - The function returns the original `error` and the outer statement handlers apply their own unilateral-abort guards.
- **A diamond is scanned once per class and nothing needed is skipped.**
  - MOP identity is pointer equality (`ws_is_same_object` is `mop1 == mop2`, work_space.c:5238), and class MOPs are canonical per OID.
  - Take A with users B and C, both under D. The first visit to D either completes both the scan and the recursion over D's users, or returns an error, which stops every loop (`error == NO_ERROR` guard) and aborts the ALTER.
  - The only early-skip conditions are static class properties: not CT, or a NULL hfid. These are path-independent, so a second visit would repeat identical work.
  - The check depends only on the class and the latest schema. The old code scanned D twice, and the new code scans it once.

**Minor note.** `ml_add(NULL)` returns NO_ERROR with `added = 0`, so a NULL class MOP is silently skipped. Both call sites pass non-NULL MOPs (`vclass` after a successful finish, and a `users` link), so this is not reachable. It is rejected as a hypothesis, not a finding.

## 2. sm_delete_class_mop: effect of the new subclass check (the key question)

**Source path argument (level 3).** The order of operations in `sm_delete_class_mop` (schema_manager.c, around 13760-14120) is:

- **Step 1: partition drop (only when `subdel == 1`).** `do_drop_partitioned_class` runs under `UNIQUE_PARTITION_SAVEPOINT_DROP`, taken at 13774.
- **Step 2: the main savepoint.** `tran_system_savepoint(SM_DROP_CLASS_MOP_SAVEPOINT_NAME)` is taken at 13795, and everything below is inside it.
- **Step 3: reversible work before the new check.**
  - Locks: `locator_is_class`, `au_fetch_class(WRITE)`, `lockhint_subclasses`.
  - `sm_drop_cascade_foreign_key`: this edits the referencing class and calls `dbt_finish_class`, which does server catalog work.
  - Histogram `db_drop` calls.
  - The auto_increment serial `obj_delete`, with `serial_decache` before and after.
  - `classobj_make_template`.
  - `lock_supers_drop`, `lock_subclasses`, then `flatten_subclasses`, then the NEW `check_min_record_size_of_subclasses`.
- **Step 4: operations after the new check (not reached on rejection).**
  - `ws_mark_instances_deleted` and `locator_flush_all_instances(DECACHE)`.
  - `update_supers_drop` and `update_subclasses`, which run `install_new_representation` and `allocate_disk_structures`.
  - `transfer_disk_structures`, which drops indexes.
  - `remove_class_triggers`, the privilege revoke, `au_delete_auth_of_dropping_database_object`, `locator_remove_class`, and `ws_remove_resident_class`.

The new check sits after all of the work that only locks or is savepoint-reversible, and before every destructive or workspace-mutating step. Nothing irreversible and nothing in the workspace has changed when it fails.

**Unwind on rejection.**
- `abort_subclasses(oldsubs)` frees every `class_->new_` and sets it to NULL (13956-13975). No stale `new_` survives to confuse a later statement.
- `goto end` frees both lists. Because the error is not unilateral, it then runs `tran_abort_upto_system_savepoint(subdel ? UNIQUE_PARTITION_SAVEPOINT_DROP : SM_DROP_CLASS_MOP_SAVEPOINT_NAME)`. The `subdel` case also rolls back the partition drop.
- `tran_internal_abort_upto_savepoint` runs `ws_abort_mops(false)` and `ws_filter_dirty()`, then the server partial abort. In SA mode it calls `ws_clear()`.
- The caller `do_drop` (execute_schema.c:2875-2926) then aborts the outer `UNIQUE_SAVEPOINT_DROP_ENTITY`. This restores any earlier table in the same `DROP TABLE x, a` statement. The outer abort is guarded against unilateral abort.

This is the same unwind that the existing `flatten_subclasses` failure already used. The delta adds no new unwind code.

**Locks and concurrency.**
- Subclasses are write-locked by `lock_subclasses`.
- The other superclasses that influence the flatten are read by `get_candidates` with `au_fetch_class_force(AU_FETCH_READ)` (schema_manager.c:8122). That takes a schema read lock held to transaction end.
- So no concurrent DDL can change the inputs between the check and the install.
- A rejected DROP keeps its locks until the user's transaction ends. This is the same as every failing DDL, so it is not new.

**Recovery.**
- Everything before the check is logged inside the savepoint and compensated by the partial abort.
- Nothing is logged after the check on the reject path.
- A crash at any point leaves an uncommitted transaction that normal restart undo handles. The delta adds no new log record type.

**Cost.** For a normal hierarchy, the check returns early when `new_size <= old_size`, without the `heap_get_maxslotted_reclength` round trip. With no subclasses the loop has zero iterations. The partition callers (execute_schema.c:5794, 7283, 7540, 7736) drop partitions that have no subclasses, so they are unaffected.

**Residual unproven items.** They need the probes below to confirm.
- After a rolled-back DROP, the serial cache entry removed by `serial_decache` must be reloaded cleanly from the restored heap row.
- The multi-table `DROP TABLE x, a` rollback must restore the workspace for `x`.

## Candidate findings

### R2-1 (proposed P3): a rejected DROP leaks `template_` (pre-existing leak, now user-reachable)
- **Location.** schema_manager.c:13976-13986, the new branch. The same defect already exists on the `flatten_subclasses` failure, the flush failure, and every later `goto end`.
- **Source argument (level 3).**
  - `template_ = classobj_make_template(NULL, op, class_)` copies the attribute list, the properties, and the trigger cache from `Template_area` (class_object.c:6151).
  - It is freed only in three places: after `lock_supers_drop` fails, after `lock_subclasses` fails, and on the success path.
  - On `abort_subclasses(oldsubs); goto end;` it is never freed. `end:` does not free it, and `template_` is not initialised to NULL, so a fix cannot simply free it in `end:`.
- **Delta effect.** Before the delta, this branch was hard to reach. A deterministic user-level SQL error (-1425) now reaches it, so each rejected DROP of such a superclass leaks one template in the client workspace, in CAS or csql.
- **Impact.** Bounded and small, but it accumulates in long-lived CAS processes.
- **Fix direction.** Add `classobj_free_template(template_)` before `goto end` in the new failure branch. The lock failure branches just above already do this.
- **Probe, optional.** In `csql -S`, run 5000 repetitions of the rejected DROP from Probe A, and a control with 5000 `DROP TABLE nonexistent`. Compare peak RSS using `/usr/bin/time -v`. Expect monotone growth only for the rejected DROP.
- **Evidence.** Level 3; unproven by execution.

### R2-2 (proposed P3): no regression test for the DROP-time check or the diamond dedupe
- The delta adds no SQL or unit test for the `sm_delete_class_mop` rejection, the diamond-visited-once behaviour, or the `tp_Type_null` self-reference count in `sm_min_record_size`.
- Suggested coverage: Probe A, Probe B, and `CREATE TABLE s (x BIT(70000), me s)`, whose self-column is `tp_Type_null` until install.

### R2-3 (proposed P3, UX)
- A rejected `DROP TABLE a` reports -1425 "Cannot define class c because its fixed-length columns alone ...". The verb "define" and the class name `c` (not `a`) can confuse a user who only dropped `a`.
- The message predates the delta. The delta makes it reachable from DROP.

### R2-4 (note): the loader test was never selected by ctest in the base
- `git log -S` shows the stale name `LoaderRejectsOosBigoneButKeepsOrdinaryBigone` entered with 68a9c7766f, and this delta is the one that fixes it.
- The test body `LoaderRejectsEveryBigoneUserRecord` therefore has never run through ctest. The rewrite is the first execution under that filter, so the coordinator must run it. I cannot claim it passes.

## 3. Test changes (level 2)

**CMake filter.**
- All three names in `oos_workspace_loader_filter` exist as `TEST_F` in `test_oos_workspace.cpp`: `StandaloneLoaderStoresOos` (278), `LoaderRejectsEveryBigoneUserRecord` (285), and `LoaderPreservesForwardAndBackwardReferences` (315).
- I also cross-checked the other seven `add_test` filters. All 13 `TEST_F` names are covered and every filter name resolves.
- The separator is `:` and `string(CONCAT)` yields a valid `--gtest_filter`.

**Test semantics.**
- `payload` is 5000 random bytes, so `bigone` is 20000 bytes. That exceeds the 16K page, since `createdb --db-page-size=16K` is used and the limit `heap_Maxslotted_reclength` is about 16.2K.
- `t_plain` has a single FORCE_INLINE column, so it is a user class with no OOS. In `heap_attrinfo_transform_to_disk_internal` (heap_file.c:15576-15592), the reject condition is `heap_is_big_length(...) && (has_oos || !oid_is_system_class)`, and it errors with 1397.
- `t_guard` has a FORCE_INLINE `a` (20000 B) and `b` (5000 B). `b` is OOS-eligible, so `has_oos` is true and the record is still over the limit. The reject runs before any OOS record is written (the comment at 15576), so the later assertion of `COUNT(*)=0` and `Oos_num_recs=0` is consistent.
- Message 1397 contains "maximum record size", so the `expected_error` regex matches.
- The test covers both branches of the reject condition and exercises the intended behaviour: the loader rejects a FORCE_INLINE record larger than a page.
- The CREATE syntax `BIT VARYING STORAGE FORCE_INLINE` matches the form used in `test_oos_sql_bigone.cpp:68`.
- Open question: the loader lexer must accept a 40000-hex-character `X'...'` token (payload tokens are 10000 characters elsewhere). That needs a run.

## Probes for the coordinator (default db_page_size 16K)

### Probe A: DROP rejection and cleanliness (path-argument check)

```sql
-- setup, in one session
CREATE TABLE a (id INT AUTO_INCREMENT PRIMARY KEY, x BIT(8));
CREATE TABLE b (x BIT(100000));
CREATE TABLE c UNDER a, b (y BIT(48000)) INHERIT x OF a;
CREATE TABLE other (i INT);
INSERT INTO a (x) VALUES (B'1');
INSERT INTO c (x, y) VALUES (B'1', B'1');
CREATE TRIGGER trg_a AFTER INSERT ON a EXECUTE PRINT 'fired';
COMMIT;
```
- Run `DROP TABLE a;`. Expected: ERROR -1425, "Cannot define class c ... at least 18500+ bytes ... exceeds ... (about 16240)".
- Then run the checks below. Each must return the stated result.

```sql
SELECT COUNT(*) FROM a;                          -- 2
SELECT COUNT(*) FROM ONLY a;                     -- 1
SELECT class_name, super_class_name FROM db_direct_super_class WHERE class_name='c';   -- 2 rows: a and b
SELECT name FROM db_serial WHERE name LIKE 'a%';        -- the a_ai_id serial still present
SELECT name FROM db_trig WHERE name='trg_a';            -- 1 row
SHOW INDEXES FROM a;                                     -- the primary key is still present
INSERT INTO a (x) VALUES (B'0');                         -- succeeds, no duplicate key
ALTER TABLE c ADD COLUMN z INT;                          -- succeeds
DROP TABLE a;                                            -- the same -1425 again; no ER_SM_CORRUPTED
DROP TABLE other, a;                                     -- -1425, and then SELECT * FROM other works
```
- Run `cubrid checkdb` and restart the server. Expected: no inconsistency, and the same state.
- Control: `DROP TABLE c; DROP TABLE a;` must succeed.

### Probe A2: partial rollback in a user transaction

```sql
;autocommit off
INSERT INTO a (x) VALUES (B'1');
DROP TABLE a;                              -- the same error
SELECT COUNT(*) FROM ONLY a;               -- includes the uncommitted row
COMMIT;
```
- Reconnect and verify the row persists. This shows the savepoint abort is partial and does not kill the earlier work.

### Probe A3: FK cascade is reversed

```sql
CREATE TABLE a2 (id INT PRIMARY KEY, x BIT(8));
CREATE TABLE b2 (x BIT(100000));
CREATE TABLE c2 UNDER a2, b2 (y BIT(48000)) INHERIT x OF a2;
CREATE TABLE f2 (aid INT, FOREIGN KEY (aid) REFERENCES a2(id));
COMMIT;
DROP TABLE a2 CASCADE CONSTRAINTS;         -- ER -1425
SHOW CREATE TABLE f2;                      -- the FOREIGN KEY on a2 is still there
INSERT INTO f2 VALUES (999);               -- FK violation error, which proves the FK is intact
```
- The DROP attempts to cascade-drop the FK before the check, and the savepoint must restore it.

### Probe B: ADD COLUMN diamond, one scan per class
- Use gdb on `csql -S`: `break do_run_upgrade_instances_domain`.

```sql
CREATE TABLE a (fa BIT VARYING STORAGE FORCE_INLINE);
CREATE TABLE b UNDER a ();
CREATE TABLE c UNDER a ();
CREATE TABLE d UNDER b, c ();
INSERT INTO a VALUES (X'AA');
INSERT INTO d VALUES (X'AA');
COMMIT;
ALTER TABLE a ADD COLUMN z INT;
```
- `fa` is inherited, so each of a, b, c and d has the FORCE_INLINE flag. Expected breakpoint hits: 4 (before the fix, d was hit twice: 5).

A functional variant checks the reject path:

```sql
INSERT INTO d VALUES (X'<15000 bytes of data>');
ALTER TABLE a ADD COLUMN z BIT(40000);    -- ER 1397
SHOW COLUMNS FROM a;                      -- z must be absent (the class was restored)
```
- Expected: the same error text, and a rolled-back ALTER.
- If the ALTER is issued from a session that is a deadlock victim, `ER_LK_UNILATERALLY_ABORTED` should return without a rollback call. This is hard to stage and is covered by the source argument.

## Cleared risks (with limits)
- **`ml_add` / `ml_free` allocator mismatch:** cleared at level 2.
- **`added` semantics when the class is already present:** cleared at level 2.
- **Leak of `checked` on every error path:** cleared at level 3.
- **Diamond skip hiding a needed check:** cleared at level 3.
- **Irreversible server or workspace work before the new check in `sm_delete_class_mop`:** cleared at level 3. The unwind is the pre-existing one used for a `flatten_subclasses` failure.
- **Lock consistency of the check inputs:** cleared at level 2-3.
- **Recovery or crash exposure from the reject path:** cleared at level 3.
- **CMake filter names:** cleared at level 2.

## Rejected hypotheses
- **`ml_add(NULL)` silently skipping a check:** not reachable, since neither call site passes NULL.
- **Missing `ER_TM_SERVER_DOWN_UNILATERALLY_ABORTED` in the guard:**
  - It matches the sibling guards at execute_schema.c:1432 and 1446.
  - In the server-down case the rollback call only fails and its return value is ignored.
  - The local `error` is returned intact, so I found no defect.
- **Partition callers being affected:** their dropped classes have no subclasses, so the loop is empty.
- **A stale `class_->new_` surviving after rejection:** `abort_subclasses` frees and NULLs it.

## Open questions
- Does the serial cache reload cleanly after a rejected DROP? Probe A covers it by observing the `INSERT` and the `db_serial` row.
- Does the loader accept the 40000-hex-character literal in the rewritten test? It needs a run.
- Is the partitioned-plus-INHERIT DROP reject path reachable? It is rolled back by the same `end:` logic, but I did not construct a probe.

## Coverage and budget
- Coverage: complete for the assigned source questions. Execution is blocked by assignment, so all statements are at level 2-3 and need the coordinator's replay.
- Budget: about 52 tool calls used, near the 50-call target, and no unfinished assigned items.