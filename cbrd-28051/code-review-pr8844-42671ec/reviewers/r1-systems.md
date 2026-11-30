I'm R1, the Systems reviewer for PR #8844 (CBRD-28051). Coverage is **complete** for my four assigned items. I found no P0 or P1 defects. Three candidates are below: two P3 gaps where a schema can still end up unable to store any row, and one P3 stale test the change breaks. None was reproduced: I ran no build, test or database, and every claim below rests on source reading (evidence levels 2–3).

## Pinned identity
- Checkout `~/gh/cb/CBRD-28051-pr-8844`. `git rev-parse HEAD` = `42671ec18852ac708933aa45e42dc3b9de26497b`. `git merge-base HEAD 7bfcaf7c8c` = `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`. Both match the pins.
- `gh-pr-info`: PR #8844, OPEN, head `CBRD-28051`, base `develop`, headRefOid matches HEAD.
- Diffstat: 7 files, +256/−24 (`cubrid.msg` en/ko, `error_code.h`, `schema_manager.c`, `execute_schema.c`, two OOS unit tests). This agrees with `patch.diff`.

## Paths inspected
- `src/object/schema_manager.c`: new code at 13066–13194, the hook at 13399–13417; also `update_class` 13290–13570, `flatten_subclasses` 12904, `abort_subclasses` 12956, `lock_subclasses_internal` 12760, `build_storage_order` 10035, the self-reference fixups 10268–10345, `install_new_representation` 12372, and `sm_delete_class` 13940–14025.
- `src/object/class_object.c` 7330–7490: how `classobj_install_template` computes `fixed_size`.
- `src/storage/heap_file.c`: 1131–1147, 3972; `heap_attrinfo_get_record_header_size` 14222; `heap_attrinfo_determine_disk_layout` 14370–14500; `heap_attrinfo_transform_columns_to_disk` 15426; `heap_attrinfo_transform_to_disk_internal` 15516–15670.
- `src/base/object_representation_sr.c` 2545, 3046, 3242 (`is_fixed`, `fixed_length`); `src/base/object_representation.h` 535, 709; `object_representation_constants.h`.
- `src/object/object_primitive.c` (every `PR_TYPE` header row, the NULL handling of the `lengthval` functions), `object_primitive.h` 454, 482, 524; `object_domain.c` 7156 (`tp_domain_disk_size`).
- `src/object/schema_template.c` 548–640, 1080; `src/parser/parse_dbi.c` 1895–1975.
- `src/communication/network_interface_cl.c` 1977; `src/object/schema_system_catalog.cpp` 138; `src/base/error_manager.h` 73, 263; `src/transaction/mvcc.c` 631.
- `error_code.h`, `msg/*/cubrid.msg`, `src/compat/dbi_compat.h`, `cubrid-cci/src/cci/base_error_code.h`, all `ER_LAST_ERROR` users.
- `unit_tests/oos/sql/test_oos_sql_bigone.cpp`, `test_oos_sql_storage.cpp`, `test_oos_sql_common.hpp`, `unit_tests/oos/test_oos_workspace.cpp`, `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/sql/CMakeLists.txt`.

## Q1 answer (explicit)
**Yes, for every reachable type, with one exception (C1 below).** `sm_min_record_size` computes the same number that `heap_attrinfo_transform_to_disk_internal` compares with `heap_Maxslotted_reclength` for a row whose variable-length values are all NULL. The exception is a self-referencing OBJECT column: at check time its size counts as 0 bytes instead of 8. Evidence level 3.

How the two computations line up:

1. **Fixed vs variable split.**
   - The heap uses `last_attrepr->is_fixed`. The server sets that from the class's `n_fixed` (`object_representation_sr.c:2545`, `:3046`, `:3242`, where `i < n_fixed`).
   - `n_fixed` and `n_variable` come from the schema manager. `build_storage_order` (`schema_manager.c:10087`, `:10106`) splits on `att->type->variable_p`; `classobj_install_template` (`class_object.c:7373`) uses `att->domain->type->variable_p`.
   - `sm_min_record_size` also splits on `att->type->variable_p`, so both sides use the same test.
   - Under that flag the fixed types are INT, SHORT, BIGINT, FLOAT, DOUBLE, TIME, TIMESTAMP/TZ/LTZ, DATETIME/TZ/LTZ, MONETARY, DATE, OBJECT, ENUM and BIT(n).
   - Variable (`variable_p=1`) are CHAR(n), VARCHAR, NUMERIC (since CBRD-28289), VARBIT, SET/MULTISET/SEQUENCE, JSON, BLOB and CLOB.
   - So CHAR(n), with any codeset, and NUMERIC are variable on both sides. The "CHAR/NUMERIC miscounted" hypotheses are void.
2. **Fixed payload.** Both sides add `tp_domain_disk_size(domain)` (heap at `heap_file.c:14391`). BIT(n) is `STR_SIZE(n, RAW_BITS)` = ceil(n/8) (`object_primitive.c:12787`).
3. **Variable payload at NULL is 0.**
   - The heap calls `pr_data_writeval_disk_size` on every value (`heap_file.c:14400`).
   - Every NULL case returns 0: CHAR (`object_primitive.c:11966`), NUMERIC (digits = 0 when NULL per `dbtype_function.i:965`, and `size_by_precision[0]=0`), set (NULL ref gives 0), JSON (NULL document gives 0), ELO.
   - A non-NULL value adds at least as much as NULL. A value over 24 bytes is replaced by a 24-byte stub; a FORCE_OUTLINE NULL is not selected. So the all-NULL row is a true lower bound.
4. **Header, bound bits, offset width.**
   - The heap (`heap_file.c:14222–14247`) uses `OR_MVCC_INSERT_HEADER_SIZE` + `OR_VAR_TABLE_SIZE_INTERNAL(n_variable, BYTE)` + `OR_BOUND_BIT_BYTES(n_attributes - n_variable)`.
   - It moves to SHORT when `header + payload > OR_MAX_BYTE`, and to INT when the SHORT version is `> OR_MAX_SHORT`.
   - `sm_min_record_size` keeps BYTE when the BYTE version is `<= OR_MAX_BYTE` and SHORT when the SHORT version is `<= OR_MAX_SHORT`. That is the same boundary and the same expression. Neither side includes the MVCC extra bytes in the width choice.
   - With zero variable columns the table size is 0 on both sides.
5. **MVCC.** The heap's final size is `header + payload + (OR_MVCC_MAX_HEADER_SIZE − OR_MVCC_INSERT_HEADER_SIZE)` (`heap_file.c:15578`, `:14497`) for both insert and update. `sm_min_record_size` adds the same 16 bytes. User classes are always MVCC (`mvcc.c:631`); only root, serial, collation and ha_apply_info are not.
6. **Comparison.** The heap rejects when `length > heap_Maxslotted_reclength` (`heap_file.c:1131`). DDL rejects when `new_size > max_record_size`. Both treat a size exactly at the limit as accepted.
7. **Alignment.**
   - The physical record pads the fixed block to `DB_ATT_ALIGN(sum)`: `class_object.c:7397` stores `fixed_size`, the server uses `fixed_length`, and `heap_file.c:15440` sets `bitmap_bound`. Neither the heap's estimate nor `sm_min_record_size` counts this padding, so they agree with each other.
   - The padding cannot push an accepted minimal record over the limit. Every other term is a multiple of 4, and the limit is `DB_ALIGN_BELOW(…, HEAP_MAX_ALIGN)`, a multiple of 8. So `estimate ≤ limit` implies `align4(estimate) ≤ limit`.
8. **Boundary arithmetic (16K page, limit 16236).**
   - `CREATE TABLE t (a BIT(129600))`: 16 + 4 + 16200 + 16 = 16236 → accepted. A NULL insert stores 16220 bytes.
   - BIT(129601): 16201 payload → 16237 → rejected.

## Candidate findings

### C1 (P3): A self-referencing OBJECT column counts as 0 bytes, so an over-limit schema is accepted
- **Location:** `src/object/schema_manager.c:13089–13099` (`sm_min_record_size`), called from `check_min_record_size` at 13147, which runs before `install_new_representation` → `fixup_self_reference_domains` (`schema_manager.c:12390`).
- **Mechanism:**
  1. For `CREATE TABLE t (r t, …)`, and for `ALTER TABLE t ADD r t`, `pt_data_type_to_db_domain` marks the domain `TP_DOMAIN_SELF_REF` (`parse_dbi.c:1897–1900`, `:1969–1972`).
  2. `resolve_class_domain` then sets `domain->type = tp_Type_null` (`schema_template.c:572–577`), and the attribute's `att->type` is copied from it (`schema_template.c:1080`).
  3. The fixup to `tp_Type_object` happens only at install time (`schema_manager.c:10268–10320`, called at 12390).
  4. At check time, `tp_Null` has `variable_p=0` and `disksize=0`, so `tp_domain_disk_size` returns 0 instead of `OR_OID_SIZE` (8). No assert fires: `object_primitive.h:490` allows `DB_TYPE_NULL`.
  5. Subclasses that inherit the new attribute through the superclass's `new_` template undercount the same way.
- **Violated invariant:** the PR's own contract that DDL rejects any user class whose minimal record exceeds `heap_get_maxslotted_reclength`.
- **Reproduction (not run; for the coordinator, 16K pages):**
  ```sql
  CREATE TABLE t_self (r t_self, a BIT(129600));
  -- expected: ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE (-1425)
  -- predicted: success (computed 16+4+0+16200+16 = 16236; real 16244)
  INSERT INTO t_self (a) VALUES (NULL);
  -- predicted: fails with ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE, args 16244 / 16236
  CREATE TABLE t_tgt (i INT);
  CREATE TABLE t_ctl (r t_tgt, a BIT(129600));   -- control, predicted: -1425
  ```
- **Introduced or exposed:** introduced by the new check. Before the PR these inserts already failed, so this is incomplete coverage, not a regression. The impact is narrow: OO self-reference columns near the limit, worst case 8 bytes per self-ref column.
- **Fix direction:** in `sm_min_record_size`, treat a domain with `self_ref`, or with `type == tp_Type_null` and an OBJECT origin, as `OR_OID_SIZE`. Alternatively, run the check after `fixup_self_reference_domains`.
- **Evidence:** level 3. Disproof tried: I looked for any fixup inside `flatten_template` (grep `self_ref` / `tp_Type_null` in `schema_manager.c`; the only fixup is at 12390) and found none. Replay status: not run.

### C2 (P3): DROP of a superclass can grow a subclass's fixed part with no check
- **Location:** `sm_delete_class` at `schema_manager.c:13969` → `flatten_subclasses(oldsubs, op)` → `update_subclasses` at 14021. This path never calls `check_min_record_size_of_subclasses`. `install_new_representation` is reached only from `update_class` and `update_subclasses` (grep: 12496, 13029, 13494).
- **Mechanism:** `filter_resolutions`/`filter_reslist` remove the `INHERIT x OF dropped_super` resolution (`schema_manager.c:8973–8983`, `9195`), so the subclass picks up the same-named attribute from the remaining superclass.
- **Reproduction (not run; 16K pages):**
  ```sql
  CREATE TABLE a_sup (x INT);
  CREATE TABLE b_sup (x BIT(129000));            -- 16+4+16125+16 = 16161, accepted
  CREATE TABLE c_sub UNDER a_sup, b_sup
    (c1 BIGINT, c2 BIGINT, c3 BIGINT, c4 BIGINT, c5 BIGINT,
     c6 BIGINT, c7 BIGINT, c8 BIGINT, c9 BIGINT, c10 BIGINT)
    INHERIT x OF a_sup;                          -- 16+4+84+16, accepted
  DROP TABLE a_sup;
  -- predicted: success; c_sub now 16+4+(16125+80)+16 = 16241 > 16236
  INSERT INTO c_sub (c1) VALUES (1);
  -- predicted: ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE
  ```
- **Introduced or exposed:** a DDL path the new check does not cover. DROP is not on the PR's list, but the result breaks the PR's invariant. Requires multiple inheritance with conflict resolution, so it is rare.
- **Fix direction:** call `check_min_record_size_of_subclasses(oldsubs)` after `flatten_subclasses` in `sm_delete_class`, and on error call `abort_subclasses`. Or document the gap.
- **Evidence:** level 3. Replay status: not run.

### C3 (P3): `OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord` now fails, and ctest never selects it
- **Location:** `unit_tests/oos/test_oos_workspace.cpp:285–301`, which runs `CREATE TABLE t_guard(a BIT(140000), b BIT VARYING); CREATE TABLE t_plain(a BIT(140000))`.
- **What breaks:** after this PR both CREATEs fail with -1425 (17500-byte fixed part).
  - `sql()` passes an empty expected error, so `EXPECT_EQ(output.find("ERROR:"), npos)` fails.
  - The later `load(..., "maximum record size")` then fails on a missing class rather than the heap guard.
- **Why CI does not see it:** the ctest filter at `unit_tests/oos/CMakeLists.txt:485` names `LoaderRejectsOosBigoneButKeepsOrdinaryBigone`, which does not exist. So `LoaderRejectsEveryBigoneUserRecord` is never run. The filter mismatch predates this PR (introduced in 68a9c7766f).
- **Impact:** a stale test that fails under a plain run of the gtest binary; it also no longer guards the loader path.
- **Fix direction:** rewrite it to use a STORAGE FORCE_INLINE varbit, as the PR did in `test_oos_sql_bigone`, and fix the filter name.
- **Evidence:** level 2–3 (`grep -rn LoaderRejects…` shows only the .cpp definition and the stale filter). Replay status: not run.

## Safety facts (item 2: hook and helpers)
| Fact | Evidence | Level |
|---|---|---|
| `class_` is NULL for a new class: `au_fetch_class` runs only when `template_->op != NULL`, and `class_` is created after the hook. | `schema_manager.c:13317–13321`, `13428` | 3 |
| `flat->attributes` before install holds instance and shared attributes; class attributes are in `class_attributes`. Filtering on `ID_ATTRIBUTE` matches the split `build_storage_order` makes. | `schema_manager.c:10043` (`classobj_filter_components(&flat->attributes, ID_ATTRIBUTE)`) | 3 |
| `class_->attributes` on an installed class is a threaded array of instance attributes only. | `class_object.c:7360–7398` | 2 |
| `flat->class_type` is copied from `def` in `flatten_template`, and from `class_` in `classobj_make_template` for subclasses. Views and ADTs are skipped. | `schema_manager.c:9775`; `class_object.c:6197` | 3 |
| `newsubs` is the full transitive subclass set, partitions included. Each subclass is already flattened with `class_->new_` set, so the extra `au_fetch_class_force(AU_FETCH_UPDATE)` in the new loop repeats the fetch `flatten_subclasses` did and adds no new side effect. | `schema_manager.c:12760–12830`, `12914`, `12931` | 3 |
| On rejection, `abort_subclasses` frees every subclass `new_`, the superclass's `new_` is cleared, `flat` is freed, and the caller's `smt_quit` frees `template_`. Nothing was installed or sent to the server. This is the same path a flatten error takes. | `schema_manager.c:13409–13421` | 3 |
| `needs_hierarchy_lock=false` (non-unique index add) leaves `newsubs` NULL. No attribute changes on that path, so `new_size == old_size`. | `schema_manager.c:15133` | 3 |
| `heap_get_maxslotted_reclength(int&)`: CS does a `NET_SERVER_HEAP_GET_MAXSLOTTED_RECLENGTH` request (registered at `network_sr.c:332`); SA uses `enter_server`. A failure sets er and the caller uses `ASSERT_ERROR_AND_SET`. `schema_manager.c` is not built in SERVER_MODE. | `network_interface_cl.c:1977–2003`; `heap_file.c:1140` | 2 |
| System classes: `sm_issystem(class_)` for existing classes; for new ones `sm_check_system_class_by_name` checks the unqualified catalog name list, so catalogs created during createdb before `sm_mark_system_classes` are skipped. User names are owner-qualified and cannot collide. | `schema_system_catalog.cpp:138` | 2 |
| `ERROR3` sets `error = code` and calls `er_set` at WARNING severity with 3 args (`const char*, int, int`), which matches `%1$s %2$d %3$d`. Severity matches other `sm_*` errors. `(int) MIN(INT64, INT_MAX)` is safe. | `error_manager.h:73` | 3 |
| The check runs after `flatten_subclasses` and before `classobj_make_class`/`locator_add_class`, so a rejected CREATE adds no workspace class. | `schema_manager.c:13399–13430` | 3 |

**DDL entry points.**
- Checked through `update_class`:
  - SQL CREATE, CREATE … UNDER, CREATE … LIKE, CREATE … AS SELECT
  - each partition at partitioned CREATE and at ADD/REORGANIZE PARTITION (new partition, so `class_` is NULL)
  - ALTER ADD/MODIFY/CHANGE/DROP column, ADD/DROP SUPERCLASS, INHERIT, RENAME
  - ALTER on a partitioned parent (partitions checked as subclasses)
  - index and constraint adds (no size change)
  - the `dbt_*` C API (`sm_finish_class`, `sm_update_class`, `sm_update_class_auto`, `sm_update_class_with_auth`)
  - loaddb schema files, which are SQL
  - createdb catalog creation, skipped as system classes
- Not checked: `sm_delete_class` subclass reflattening (C2).
- Grandfathered over-limit tables now fail at CREATE LIKE, at new partitions, and when reloaded through unloaddb/loaddb. That matches the spec; rows in such tables cannot be written on this branch anyway.

## Item 3: error code plumbing
- `error_code.h` defines -1425, and `ER_LAST_ERROR` moves to -1426. `msg/` has only en_US and ko_KR, and both are updated; "Last Error" moves to 1426.
- `dbi_compat.h` just includes `error_code.h`.
- The most recent comparable commit, 0e1c852d54 (-1424), changed the same three files plus a function export, so the plumbing follows precedent.
- The `cubrid-cci` submodule `base_error_code.h` is stale at -1386. That predates this PR and is not required: the CAUTION note covers "common" codes only.
- Runtime `ER_LAST_ERROR` users (`er_Fmt_list`, `ws_Error_ignore_list`, `network_interface_sr.cpp:1842`, `error_context.cpp`, `query_replace.c`) size themselves from the macro. No static assert or test pins the value.
- The ko message reorders positional args (`%2$d … %3$d … %1$s`), which existing ko entries already do (lines 53, 68, 79).

## Item 4: rewritten tests
- `BigoneWithoutOosColumnRejected`, BIT(140000): 16+4+17500+16 = 17536 > 16236, so -1425. Correct.
- `FixedTypeNonOosBigoneIsRejected`, (INT, BIT(136000)): 16+4+17004+16 = 17040, so -1425. Correct.
- Checking `db_class` with an unqualified `class_name` is valid.
- `OosColumnWithBigoneRejected`: `REPEAT('AA',17000)` cast to BIT VARYING is 17000 bytes, read as hex like the old BIT(136000) cast. `b` (1000 bytes, not FORCE_INLINE, over 24) becomes an OOS candidate and sets `has_oos`. The residual of about 17 KB exceeds the limit, so `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE` is raised before any OOS write. The comment's claim holds.
  - Limit: the heap raises the same error for any user class whether or not `has_oos` is set (`heap_file.c:15584`), so the test cannot tell the "after demotion" case apart. The old test had the same weakness.
- `er_errid()` after the failed CREATE: `exec_sql` returns `rc` from `db_compile_and_execute_local`, and nothing obvious clears er on the DDL-failure path. Not verified by execution.
  - Suggestion: also `EXPECT_EQ(rc, ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE)`.
  - `OosColumnInlineBetween4kAnd16kSucceeds` (BIT(100000) = 12500 bytes) still fits.
- Pre-existing stale comment, not from this PR: lines 126–130 of `UpdateIntoOosBigoneRejected` still describe "large fixed BIT".

## Rejected hypotheses / cleared risks
- CHAR(n) with utf8 miscounted: CHAR is `variable_p=1`, NULL contributes 0, and both sides treat it as variable. Cleared (L3).
- NUMERIC disk size: variable on both sides (`tp_Numeric variable_p=1`); NULL gives digits 0, size 0. Cleared (L3).
- ENUM (2), OBJECT (8), TZ types, MONETARY: fixed `disksize`, same function on both sides. Cleared, except self-ref OBJECT (C1).
- Zero variable columns: `OR_VAR_TABLE_SIZE_INTERNAL(0, ·)=0` on both sides. Cleared.
- Offset-width boundary `<` vs `<=`: equivalent. Cleared.
- Insert vs max MVCC header: both add `MAX − INSERT` on top of the insert header for insert and update. Cleared.
- Fixed-block `DB_ATT_ALIGN` padding: not counted on either side and cannot cause a false accept (multiple-of-4 argument above). Cleared.
- Shared or class attributes leaking in: filtered by `ID_ATTRIBUTE`. Cleared.
- Inherited, UNDER and partition cases: `flat` includes inherited attributes, and partitions are checked as subclasses or as new classes. Cleared.
- Grandfathering letting a growing change through: when `new > old` the code still compares against the limit. Cleared.
- A brand-new class with non-NULL `class_`: not possible. Cleared.
- ALTER CHANGE from variable to fixed: `flat` carries the new type and `variable_p`. Cleared.
- Spec limitation, not a defect: a NOT NULL variable column, or any non-NULL value of 24 bytes or less, adds bytes the all-NULL minimum ignores. A schema near the limit can therefore be accepted while most non-NULL rows fail, for example `BIT(129536)` + `VARCHAR NOT NULL` gives min 16232. This follows the stated design.

## Unresolved / follow-up
- No execution evidence. Cheapest decisive checks:
  1. Run the C1 SQL and the C2 SQL on a build of the pinned head.
  2. `ctest -R 'test_oos_sql_(bigone|storage)'`.
  3. `test_oos_workspace --gtest_filter=OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord` (expect failure, C3).
- Outside my scope, for the other reviewers: `do_check_force_inline_rows_fit_in_hierarchy` (`execute_schema.c`) does a full-table server scan for every ALTER ADD on a class with a FORCE_INLINE column, and recurses over `smclass->users` after a server call. Check whether `smclass` stays valid across `do_run_upgrade_instances_domain`.
- Whether `BIT` with `TP_FLOATING_PRECISION_VALUE` can reach a column domain (for example through CREATE … AS SELECT): `tp_domain_disk_size` would return −1. The heap would make the same error, so it is not a mismatch. Not investigated.

## Commands run (read-only; key output)
- `git rev-parse HEAD` → `42671ec188…`; `git merge-base` → `7bfcaf7c8c…`; `gh-pr-info` → PR 8844 OPEN, head `CBRD-28051`, base `develop`.
- `grep -A1 '^const PR_TYPE tp_' object_primitive.c` → the `variable_p`/`disksize` table summarized in Q1, e.g. `"character", DB_TYPE_CHAR, 1`, `"numeric", DB_TYPE_NUMERIC, 1`, `"bit", DB_TYPE_BIT, 0`, `"object", DB_TYPE_OBJECT, 0, …, OR_OID_SIZE`.
- `grep -n "fixup_self_reference_domains (" schema_manager.c` → only 359 (declaration) and 12390 (in `install_new_representation`).
- `grep -n "flatten_subclasses (\|update_subclasses (" schema_manager.c` → callers at 13399/13518 (`update_class`) and 13969/14021 (`sm_delete_class`).
- `grep -rn "LoaderRejectsOosBigoneButKeepsOrdinaryBigone\|LoaderRejectsEveryBigoneUserRecord"` → `CMakeLists.txt:485` (filter only) and `test_oos_workspace.cpp:285` (definition only).

Budget: about 55 tool calls.