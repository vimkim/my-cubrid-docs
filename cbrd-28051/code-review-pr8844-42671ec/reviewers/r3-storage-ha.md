# R3 report: Storage/Performance + HA/Compatibility review of PR #8844 (CBRD-28051)

## 1. Pinned identity (verified)

```
$ git rev-parse HEAD            -> 42671ec18852ac708933aa45e42dc3b9de26497b
$ git status --short            -> (clean)
$ git merge-base HEAD 7bfcaf7c8c -> 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5
$ gh-pr-info -> number 8844, OPEN, baseRefName develop, headRefName CBRD-28051,
                headRefOid 42671ec18852ac708933aa45e42dc3b9de26497b
```

- The worktree is ~/gh/cb/CBRD-28051-pr-8844.
- The patch (425 lines) and the PR body were read.
- I read the TC PR checkout ~/gh/cubrid-testcases/tc-pr-8844 (HEAD dacaf34cd), read-only.
- No source was modified. No build, no database, no agents.
- Nothing was executed against a running server, so evidence levels are 2 to 3 unless stated.

## 2. Q1: does `sm_min_record_size` equal the heap write-path size?

**Answer: yes, exactly, for a user (MVCC) class whose variable values are all NULL. I found no byte mismatch, so no false accept and no false reject from the formula (evidence level 3, source path argument).**

Term-by-term comparison of `sm_min_record_size` (schema_manager.c:13080) with the heap gate:

| Term | PR | Heap (`heap_attrinfo_determine_disk_layout`, heap_file.c:14360, and `heap_attrinfo_transform_to_disk_internal`, heap_file.c:15516) |
|---|---|---|
| Fixed vs variable | `att->type->variable_p` | `last_attrepr->is_fixed`. This is `i < n_fixed` from the stored representation (object_representation_sr.c:2546 and :3046). `build_storage_order` (schema_manager.c:10110) and transform_cl.c:726 use the same `variable_p`. The two agree. |
| Fixed size | `tp_domain_disk_size(att->domain)` | The same function on the catalog domain (heap_file.c:14391). |
| MVCC header | 16 (insert) plus the offset width decision, then +16 at the end, so 32 | 16 used for the width decision (heap_file.c:14223), then `inline_size_after_oos += MAX - INSERT` at heap_file.c:15578. This applies to insert and update alike. `is_update` only changes the header written, not the gate size. |
| Bound bits | `OR_BOUND_BIT_BYTES(fixed_count)` | `OR_BOUND_BIT_BYTES(n_attributes - n_variable)`. `n_attributes = n_fixed + n_variable` and excludes shared attributes (object_representation_sr.c:2418). |
| Offset table width | BYTE if `hdr+vt(1)+payload <= 127`; else SHORT if `<= 32767`; else INT | BYTE; promote when `> OR_MAX_BYTE` (127); promote again when `> OR_MAX_SHORT` (32767) (heap_file.c:14232-14243). Same comparisons. |
| Comparison to the limit | `new_size > max_record_size` | `heap_is_big_length(inline_size_after_oos)`, which is `> heap_Maxslotted_reclength` (heap_file.c:1131, :15585). Equality is allowed in both. |

Type classification from the type table in object_primitive.c:
- Fixed, so counted: INTEGER 4, SMALLINT 2, BIGINT 8, FLOAT 4, DOUBLE 8, TIME/DATE/TIMESTAMP/TIMESTAMPLTZ 4, DATETIME/DATETIMELTZ 8, MONETARY 12, OBJECT/OID 8, ENUM 2.
- Fixed, with a sized formula: TIMESTAMPTZ = 4 + sizeof(TZ_ID), DATETIMETZ = 8 + sizeof(TZ_ID), BIT(n) = `STR_SIZE(n, RAW_BITS)`, i.e. byte granular (mr_data_lengthmem_bit, object_primitive.c:12781).
- Variable, so counted as 0 when NULL: CHAR/NCHAR (`tp_Char.variable_p = 1`), VARCHAR, NUMERIC (`tp_Numeric.variable_p = 1`, from CBRD-26006), VARBIT, JSON, BLOB/CLOB, SET family.
- Multi-byte CHAR(n) is irrelevant because CHAR is in the variable area.
- NUMERIC is not counted. The comment at heap_file.c:12289 agrees that it sits in the variable area.

Concrete arithmetic on a 16K page, where the PR states L = 16236:
- Single fixed BIT: 16 + 16 + 4 (bound bits, 32 or fewer fixed columns) + F = 36 + F, so the maximum F is 16200. BIT(129568) with INT is accepted and BIT(129576) rejected; this matches the PR TC.
- With one variable column, the offset table is 4 bytes (SHORT width, `DB_ALIGN(2*2, 4)`), so 40 + F gives F <= 16196. This matches `t_ok_var` in the PR TC (129536 bits + INT + VARCHAR is accepted).

Alignment does not break "exactly at the limit":
- `HEAP_MAX_ALIGN` is `INT_ALIGNMENT` (4), per heap_file.h:71, so L is a multiple of 4 (16236 = 4 × 4059).
- The actual layout rounds the fixed area up to 4 (`DB_ATT_ALIGN`, object_representation_sr.c:3059).
- Every other header term is a multiple of 4, so the estimate is congruent to F mod 4.
- The stored record is therefore at most the estimate rounded up to a multiple of 4, which is <= L, even with the full 32-byte MVCC header (an updated version later deleted).
- At the boundary there is no overflow into REC_BIGONE, such as the `adjusted_size + 8` big-length branch at heap_file.c:24963.

Is the heap gate different for updates?
- No. The gate always includes the full 32-byte header.
- The write path in this repo has two safe entry points (`heap_attrinfo_prepare_record` and `heap_attrinfo_transform_to_disk*`), and both reach the same gate.

Is `heap_Maxslotted_reclength` the true limit for a non-bigone user record?
- It is the effective limit.
- It is set in `heap_manager_initialize` (heap_file.c:3972) as `DB_ALIGN_BELOW(spage_max_record_size() - DB_ALIGN(sizeof(HEAP_CHAIN), 4) - 8*SPAGE_SLOT_SIZE, 4)`.
- This leaves a margin of 8 slots under the physical capacity.
- Slot `record_length` is a 14-bit field, so it is < 16384.

One limit of the PR's check, which the PR itself states: it proves "no row can be stored" but not "some row can be stored".
- A schema with a NOT NULL variable column, or a non-NULL variable value, can still be accepted and then be unstorable.
- The TC shows this: `t_ok_var` with `v='a'` returns -1397.

## 3. Safety facts and evidence

| # | Fact | Source | Level |
|---|---|---|---|
| S1 | Premise: on base, no user-class row can be written with an over-limit fixed part. | Server-side insert/update go through `heap_attrinfo_transform_to_disk_internal` and its gate (heap_file.c:15585). Client-flush records (`tf_mem_to_disk`, locator_cl.c:4374, used by the SA loader and the object API) pass through `locator_finalize_oos_record` (locator_sr.c:6764) and `heap_oos_needs_record_preparation` (heap_oos.cpp:119). Records longer than `heap_oos_inline_target_size() - 32` (about 4 KB) are re-laid-out through `heap_prepare_oos_record` (heap_file.c:14932), which reaches the same gate. An over-limit fixed part always exceeds that target. | 3 |
| S2 | REC_BIGONE still exists in the heap layer, so rows written by older builds stay readable (heap_file.c:23982, :24355, :24507, :25921, :26149; vacuum.c:2612). | | 2 |
| S3 | Grandfathering preserves something usable: DROP COLUMN, ADD INDEX and rename keep working on an over-limit table with old REC_BIGONE rows. Shrinking the schema (`new_size <= old_size`) is allowed, and `update_class` is skipped for rename (`sm_rename_class` has no template path). Index rename, comment and status call `sm_update_class` with an unchanged attribute set, so they pass. | | 2 |
| S4 | The PR check runs before anything is installed and uses the existing abort path. | update_class, schema_manager.c:13398-13417 | 2 |
| S5 | A failed limit RPC cannot fail open. | `ASSERT_ERROR_AND_SET` forces a non-zero code (error_manager.h:263). | 2 |
| S6 | The limit comes from the server each call. No client cache exists. In SA mode it is a direct call to `xheap_get_maxslotted_reclength` (heap_file.c:1140). The handler has no action attributes, so it needs no transaction or authorization (network_sr.c:332). System-class names skip the RPC, so createdb is unaffected. | | 2 |
| S7 | `ER_LAST_ERROR` moves to -1426. Its consumers are sized from the macro: `er_Fmt_list`, `ws_Error_ignore_list`, and the error-list system parameter. Both catalogs are updated and contiguous. | | 2 |

Nothing ran at runtime. The cheapest decisive check is the R1 probe below.

## 4. Candidate findings

All are P3 or lower. I found no P0 to P2 defect.

### R3-F1 (P3): the PR's HA note is inaccurate. A rejected DDL on the slave is skipped and logged; replication does not stop.
- **Location:** log_applier.c `la_apply_statement_log` (:6767; failure counted at :6989-6996) and `la_apply_repl_log` (:7068).
- **Source argument:**
  - `error = NO_ERROR` is reset per item at :7068.
  - A non-flush, non-retry error only logs `ER_HA_LA_FAILED_TO_APPLY_STATEMENT` and does `fail_counter++`.
  - `LA_RETRY_ON_ERROR` covers only lock, latch and deadlock errors (log_applier.h:34), so -1425 and -1397 are not retried.
  - `la_log_record_process` (:7525-7560) advances `committed_lsa` for every error except network, memory, flush and TDE errors.
- **Real effect:** an old master that accepted the DDL leaves the new slave without the table or column. This is silent schema divergence, and later DML for that class fails and is logged.
- **Master side:** a newer master rejects the DDL, so no statement is replicated. DDL replicates as SQL text (`CUBRID_STMT_*`); no log record format changed.
- **Fix direction:** correct the PR text and add a release note. No code change is needed. Operators can watch `cubrid applyinfo` fail counts.
- **Disproof attempted:** I looked for a stop path for non-retry errors and found none.
- **Level 3; not run.** Replay needs a mixed-version HA pair and was not run.

### R3-F2 (P3): unloaddb then `loaddb -s` aborts the whole schema load on any grandfathered over-limit table, including a same-version reload.
- **Location:** load_db.c `ldr_exec_query_from_file` (:1051; it breaks on the first failing statement) and `ldr_load_schema_file` (status 3, "Aborting current transaction").
- **Scenario:** `CREATE TABLE t (a BIT(140000))` is valid on base and on 11.x. It is a normal schema line in the unloaded file, but CREATE now fails with -1425, and the whole schema load is rolled back.
- **What changed:**
  - A table with rows could not be loaded on base either, since the data load fails with -1397 for server and SA loaders.
  - Empty or unused over-limit tables could load their schema before and cannot now. The PR's "grandfathering" covers only in-place ALTERs, not an unload/reload round trip.
- **User impact:** the DBA must hand-edit the schema file (`-s file:line`), with no skip option.
- **Fix direction:** a release note, or an error hint naming the column.
- **Level 3; not run.**
- **Partition check on a grandfathered table:**
  - `ALTER ... PARTITION BY`, `ADD` or `REORGANIZE PARTITION` and `CREATE ... UNDER/LIKE` create new subclasses with old_size 0 and are rejected with -1425.
  - Any row move would fail with -1397 anyway. This follows the PR's intent and I regard it as acceptable.
  - `PROMOTE`, `DROP` and `COALESCE` create no class, so they pass.
  - TRUNCATE was not traced. It does not call `sm_update_class`, so it is likely unaffected.

### R3-F3 (P3, tests): stale OOS unit test that will fail if run, and is already unregistered in ctest.
- **Location:** unit_tests/oos/test_oos_workspace.cpp:285-304, `OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord`.
- **Problem:**
  - It creates `t_guard(a BIT(140000), b BIT VARYING)` and `t_plain(a BIT(140000))` through `sql()`, which asserts exit 0 and no "ERROR:" in the output.
  - After the PR, CREATE returns -1425, so the helper expectations fail, and the later `load(..., "maximum record size")` fails because the class does not exist.
- **Why ctest passes anyway:** no ctest filter registers this test. unit_tests/oos/CMakeLists.txt:485 lists a different, non-existent name, `LoaderRejectsOosBigoneButKeepsOrdinaryBigone`. The "74 pass" result therefore does not exercise it.
- **Fix direction:** update or delete it, and fix the filter name.
- **Level 2; not run.**

### R3-F4 (P3, possibly P2 on huge FORCE_INLINE tables): ADD COLUMN becomes an O(rows) full scan with side effects.
- **Location:** `xlocator_upgrade_instances_domain` (locator_sr.c:14688), reached via execute_schema.c:633. The code predates the PR; its trigger is the PR's.
- **Side effects of the check-only scan, per ADD COLUMN in a hierarchy that has a FORCE_INLINE column:**
  - `heap_vacuum_all_objects` runs even in check-only mode, so it writes and logs.
  - `xlocator_lock_and_fetch_all` takes an X lock on every row (locator_sr.c:14386; `oid_lock = X_LOCK`), with the class held at SCH_M.
  - Rows are fetched with `HEAP_RECDES_CONSUME_RAW_BYTES`, so OOS chains are read.
  - `heap_attrinfo_prepare_record` re-plans and serializes OOS candidates for every row.
  - Before the PR, ADD COLUMN on such tables was metadata-only.
- **Related costs:**
  - **Multiple clauses:** the multi-clause ALTER loop (execute_schema.c:2043) runs `do_alter_one_clause_with_template` once per clause, so `ADD COLUMN a, ADD COLUMN b, ...` repeats the full scan and vacuum per clause.
  - **Diamond hierarchy:** the recursion over `smclass->users` visits a multiple-inheritance diamond more than once (the existing `do_check_rows_fit_in_hierarchy` does the same).
  - **Scan breadth:** the scan is not restricted to tables or rows that could actually be affected.
- **Level 2.** This is from code and a model only; no benchmark was run.
- **Cheapest decisive check:** R4 below.
- **Fix direction:** `check_only` should skip the vacuum and avoid X-locking every row (for example by taking read locks instead). The scan could also be coalesced across clauses.

### R3-F5 (P3): clause-order sensitivity in a multi-clause ALTER.
- **Scenario:** each clause is applied and checked on its own (`update_class` plus the scan per clause). An interim state that exceeds the limit is rejected even if a later clause would restore it.
- **Example:** `ALTER TABLE t ADD COLUMN x BIT(100000), DROP COLUMN y` fails with -1425, while `DROP COLUMN y, ADD COLUMN x BIT(100000)` passes.
- **Level 3; not run.**
- **Fix direction:** document it. It is arguably consistent with how a multi-clause ALTER works today.

### R3-F6 (P3, perf): one limit RPC per growing class.
- **Location:** `check_min_record_size` calls `heap_get_maxslotted_reclength` for every growing class, for example ADD COLUMN on a superclass with P partitions makes P+1 sequential RPCs.
- **Cost:** microseconds each; negligible next to the per-class catalog flush.
- **Fix direction:** hoist the value once per `update_class`. Per-class `au_fetch_class_force` is a workspace lookup and is cheap.

### R3-F7 (info): test coverage gap.
- The TC covers INSERT at the exact limit but not UPDATE or DELETE or vacuum at the limit.
- My modular argument predicts these pass, but there is no execution evidence (R1 below).

## 5. Reproductions for the coordinator

None of these have been run. All are predicted outcomes against the pinned head, on a 16K-page database.

**R1: update, delete and vacuum at the exact limit (tests Q1, fills the TC gap).**
```
create table t_ok (id int, b bit(129568));      -- 16 + 16 + 4 + 4 + 16196 = 16236
insert into t_ok values (1, B'1');
update t_ok set id = 3 where id = 1;            -- predicted: OK
update t_ok set id = 4 where id = 3;            -- predicted: OK
delete from t_ok where id = 4;                  -- predicted: OK
-- run vacuum, then cubrid checkdb: predicted clean
```
Add the variants `(id int, b bit(129536), v varchar(10))` and `bit(129537)` for the odd-byte pad. Expected: accepted, and rejected one byte above.

**R2: HA statement failure (R3-F1).**
- Run a master/slave pair, apply a master log containing `CREATE TABLE t (a BIT(140000))` onto a slave running the pinned build.
- Predicted: applylogdb stays up, logs `ER_HA_LA_FAILED_TO_APPLY_STATEMENT` (-1425), and `cubrid applyinfo -a` shows the Fail count increased and the applied LSA advanced.

**R3: unload and reload of a grandfathered table (R3-F2).**
- On a base build, create the table with `BIT(140000)`, then run `cubrid unloaddb -S -s <db>`.
- On the pinned build, run `cubrid loaddb -S -u dba -s <schema> <db>`.
- Predicted: "Error occurred during schema loading ... Aborting current transaction", status 3.

**R4: ADD COLUMN cost (R3-F4).**
```
create table t (id int, c varchar storage force_inline);
-- load ~1M rows, then time and note lock counts:
alter table t add column x int;
-- compare against the same table without FORCE_INLINE
-- and against: alter table t add column a int, add column b int, add column c int;
```
Predicted: O(rows) work for the FORCE_INLINE table versus metadata-only otherwise, and one scan per clause.

**R5: stale test (R3-F3).**
- Run `./test_oos_workspace --gtest_filter=OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord` from the unit-test build dir.
- Predicted: FAIL on head (`ERROR:-1425` from CREATE), PASS on base.

## 6. Cleared hypotheses

| Hypothesis | Verdict |
|---|---|
| Formula mismatch (fixed vs variable, CHAR/NCHAR/NUMERIC, multi-byte charset) | Cleared: CHAR and NUMERIC are variable; one classification (`variable_p`) is used in both places. |
| Wrong MVCC header (insert vs max) | Cleared: both use 16 for the width decision plus 16, and user classes are MVCC (`mvcc_is_mvcc_disabled_class` covers only the root, serial, collation and HA-apply-info classes). |
| Offset-width boundary off by one | Cleared: identical comparisons. |
| Alignment pushes a boundary record over L | Cleared by the modular argument in section 2. |
| Client-flush path bypasses the gate and makes the premise false | Cleared (S1). |
| A failed RPC leaves the limit at 0 | Cleared: the function fails closed. |
| New class in createdb or HA-info creation hits the check | Cleared: system names and `sm_issystem` classes skip it before the RPC. |
| Page-size client cache | None exists. |
| `loaddb` or `unloaddb` block on boot | No startup validation of existing classes was added. |
| Message and error-code compatibility | Cleared (S7). |

## 7. Unresolved questions

- Execution evidence for S1 and Q1 (the R1 probe).
- Whether `dbt_finish_class` flushes the new representation to the server before the check-only scan reads it. The PR's TC passes in CS mode; I did not trace the flush.
- Whether any TC in the wider corpus creates a wide fixed table that now fails.
  - The develop checkout only shows `1003.sql`, which the PR already changed, and `7612.sql` (2 KB), which is fine.
  - Only BIT and column-name patterns were grepped.
  - I did not scan for tables with thousands of INT or DOUBLE columns.
  - Page sizes below 16K were not checked.
- HA with differing slave page sizes: replicated CREATE TABLE between the two limits would fail on the smaller slave. I did not verify how copylogdb or applylogdb enforce page-size equality.
- TRUNCATE on a grandfathered table (see R3-F2).

## 8. Paths inspected

- src/object/schema_manager.c (13063-13200, 13290-13420, build_storage_order at 10035)
- src/query/execute_schema.c (560-760, 1405-1470, 2015-2060, 15195-15320)
- src/storage/heap_file.c (1115-1150, 3960-3985, 14090-14520, 15300-15600, 23635-24010, 24935-25010)
- src/storage/heap_oos.cpp
- src/storage/oid.c
- src/transaction/locator_sr.c (14386-14850, 6764-6960)
- src/transaction/mvcc.c
- src/transaction/log_applier.c (170-190, 2323-2360, 6767-7260, 7480-7600, 9593)
- src/transaction/log_applier.h
- src/communication/network_interface_cl.c, network_interface_sr.cpp, network_sr.c
- src/loaddb/load_db.c, load_server_loader.cpp, load_sa_loader.cpp
- src/object/object_primitive.c, object_domain.c, object_primitive.h
- src/base/object_representation*.h, object_representation_sr.c, memory_alloc.h, error_manager.h, error_code.h, system_parameter.c
- msg/en_US.utf8/cubrid.msg, msg/ko_KR.utf8/cubrid.msg
- unit_tests/oos/test_oos_workspace.cpp, unit_tests/oos/CMakeLists.txt, unit_tests/oos/sql/*.cpp
- ~/gh/cubrid-testcases/tc-pr-8844/sql/_36_guava/cbrd_28051/*

## 9. Coverage and budget

- Coverage: **partial**. Scopes 1 to 4 were fully traced at source level. There is no execution evidence, and the TC-corpus sweep and the HA page-size question are open.
- About 80 tool calls were used.