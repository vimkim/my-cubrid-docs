## R1 Systems review: PR #8844 delta 42671ec188..37dd43c4cc (schema_manager.c), attempt 2

**Result:** both fixes are correct. I found no regression and no compile issue. There is one new P3 finding: a template leak that was already there but that the new rejection now lets any user hit. Coverage is complete for the assigned scope. All evidence is from reading the source (levels 2–3). I ran nothing.

### Pinned identity
- Checkout `~/gh/cb/CBRD-28051-pr-8844`, HEAD `37dd43c4ccdee3ad0658592b482cffb3eccedf1b` (confirmed with `git rev-parse HEAD`). Base `7bfcaf7c8c`, previous head `42671ec188`.
- The delta was read from `~/.local/state/cubrid-code-review/runs/pr-8844-37dd43c4cc-a2/delta.diff`.
- The previous report is not at the path in the brief. F-C1 and F-C2 are in `~/.local/state/cubrid-code-review/runs/pr-8844-42671ec188/comment.md` (and `reviewer-systems/report.md` in the same directory). I read them only after reading the code.

### Inspected paths
- `src/object/schema_manager.c`:
  - `compare_domains` 7583–7625
  - `fixup_self_domain` / `fixup_attribute_self_domain` / `fixup_self_reference_domains` 10255–10340
  - `install_new_representation` 12372–12390
  - `flatten_subclasses` 12904
  - `abort_subclasses` 12956
  - `update_subclasses` 13012
  - `sm_min_record_size` 13080
  - `check_min_record_size` 13140
  - `check_min_record_size_of_subclasses` 13184
  - `sm_update_class` check site 13405–13427
  - `sm_delete_class_mop` 13741–14125
- `src/object/schema_template.c`: `resolve_class_domain` 548–583, `get_domain_internal` 585–645.
- `src/parser/parse_dbi.c`: 1883–1980 (where `TP_DOMAIN_SELF_REF` is chosen).
- `src/object/object_domain.c`: 1139–1148, and `tp_domain_disk_size` 7156.
- `src/object/object_primitive.c`: `tp_Null` 893 and `tp_Object` 1278.
- `src/query/execute_schema.c`: 8604–8608 (CTAS NULL column type).
- `src/parser/semantic_check.c`: 7788–7791.
- `src/base/object_representation.h` (macros at 535 and 709) and `object_representation_constants.h:142,148`.
- `src/communication/network_interface_cl.c:1977`.

### Invariants checked
1. **I1:** `sm_min_record_size` equals the size the heap checks for a record with every variable column NULL, for every attribute that becomes fixed at install.
2. **I2:** every path that re-flattens and then installs a new representation for a user class runs `check_min_record_size` before installing.
3. **I3:** a rejected DROP leaves the catalog and workspace as they were: the class is not deleted, no subclass gets a new representation, no template stays attached, and the savepoint rolls back the side effects.

### Safety facts

**F-C1 (`tp_Type_null` counted as `OR_OID_SIZE`)**

- **S1. Only a self-referencing OBJECT column gets `tp_Type_null`.**
  - `att->type` comes from the domain type (`schema_template.c:4616,4862`, `class_object.c:4396`).
  - The only place a template domain becomes `tp_Type_null` is `resolve_class_domain` (`schema_template.c:572-577`). That happens only for `DB_TYPE_OBJECT` with `domain->self_ref`.
  - `self_ref` is set only when the parser sees the domain name equal the template's own name (`parse_dbi.c:1897-1900` → `TP_DOMAIN_SELF_REF`, `object_domain.c:1139-1142` / `parse_dbi.c:1969-1972`).
  - `get_domain_internal` passes `tmp->name` (`schema_template.c:625`), so this applies to CREATE and to ALTER ADD/CHANGE/MODIFY on an existing class.
  - `SET OF self` keeps `att->type` as a set type (variable). Only the element domain becomes null, so it is unaffected.
  - Level 2–3.
- **S2. CTAS with a NULL-typed select column never reaches the template.**
  - A NULL literal column becomes `VARCHAR` at `semantic_check.c:7788-7791`.
  - Any other `DB_TYPE_NULL` column domain is rejected with `ER_CREATE_AS_SELECT_NULL_TYPE` at `execute_schema.c:8604-8608`.
  - CREATE … LIKE copies attributes that are already installed (`tp_Type_object`).
  - Level 2.
- **S3. Every `tp_Type_null` attribute is installed as an 8-byte fixed OBJECT column.**
  - `install_new_representation` always calls `fixup_self_reference_domains` (`schema_manager.c:12390`). That function changes every `att->type == tp_Type_null` into `tp_Type_object` (10316-10319), for instance, class and shared attributes.
  - `update_subclasses` → `install_new_representation` (13029) does the same for subclass templates.
  - `tp_Object` has `variable_p` 0 and disk size `OR_OID_SIZE` = 8 (`object_primitive.c:1279`).
  - So counting 8 bytes and one fixed column is exactly what the heap stores. Level 3.
- **S4. Bound-bit bytes did not change.** The old code already did `fixed_count++` for `tp_Type_null`: `tp_Null` has `variable_p` 0, so it took the else branch and added `tp_domain_disk_size` (0 bytes). The only effect of the delta is the 8 extra payload bytes. Level 3.
- **S5. Arithmetic check against the earlier repro.** For `(r t_self, a BIT(129600))`: 16 + `OR_BOUND_BIT_BYTES(2)` (4) + var table 0 (`vars==0` → 0, `object_representation.h:535`) + 8 + 16200 + (32 − 16) = **16244**. This matches the heap's reported −1397 "16244 > 16236". The old code computed 16236 and accepted it. Level 3.
- **S6. Grandfathering cannot see `tp_Type_null` on the old side.** `old_size` is computed from `class_->attributes`, which are always installed and fixed up. A subclass's flattened template copies the super's `tp_Type_null` attribute, which correctly counts 8 bytes. Level 3.

**F-C2 (subclass check after `flatten_subclasses` in `sm_delete_class_mop`)**

- **S7. The function and its declaration exist.** It is declared static at `schema_manager.c:397`, before the new call at 13979. It is defined at 13184.
  - For each subclass it fetches the class with `AU_FETCH_UPDATE`, the same mode `flatten_subclasses` uses.
  - It checks `class_->new_` (the template just flattened by `flatten_subclasses(oldsubs, op)`, not installed yet) against `class_` (the subclass's current installed representation).
  - So grandfathering compares against each subclass's own installed minimum. Level 2.
- **S8. Skips and error reporting.**
  - `check_min_record_size` skips views (`flat->class_type != SM_CLASS_CT`), system classes (`sm_issystem`) and system names (13147-13150). Views reached as subclasses are therefore skipped.
  - On rejection, `ERROR3` (an `er_set` wrapper) sets `ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE`. The message names the subclass, not the dropped class.
  - The server-call failure uses `ASSERT_ERROR_AND_SET`.
  - Level 2.
- **S9. The rejection uses the existing flatten-failure path, and that path is complete except for one leak (F-R1-1).**
  - The path at 13981-13985 calls `abort_subclasses(oldsubs)`, which frees every `class_->new_` (12956-12976), then goes to `end`.
  - `end` frees `oldsupers` and `oldsubs`. For any error other than the unilateral-abort codes, it rolls back to `SM_DROP_CLASS_MOP_SAVEPOINT_NAME`, or to `UNIQUE_PARTITION_SAVEPOINT_DROP` when partitions were dropped first (14097-14108).
  - The savepoint is taken at 13792, before everything that has already happened by then: FK cascade drop, histogram `db_drop`, and the auto-increment serial `obj_delete`. All of these are rolled back.
  - The check runs before `ws_mark_instances_deleted`, the flush, `update_supers_drop`, `update_subclasses` and `locator_remove_class`. So nothing has been installed or removed, and the class is not deleted.
  - Locks are held until the transaction ends, as on every DROP error path that existed before.
  - Level 3.
- **S10. An ordinary DROP of a superclass still succeeds.**
  - `flatten_template(..., deleted_class)` removes the class from `inheritance` (9781-9783) and filters out its resolutions (9195).
  - Without a resolved name conflict, the subclass only loses attributes, so new ≤ old and the check returns early. `heap_get_maxslotted_reclength` is not called either.
  - Level 3.
- **S11. A partitioned table is dropped in a safe order.** `do_drop_partitioned_class` drops the partitions first (13770-13787). The partitions then have no subclasses of their own. Level 2.
- **S12. Every flatten-and-install path is now covered.**
  - `install_new_representation` is static. Its only callers are `sm_update_class` (13500) and `update_subclasses` (13029).
  - `update_subclasses` is reached only from `sm_update_class` (13524) and `sm_delete_class_mop` (14032). Both now run the checks first (13409/13412 and 13979).
  - ALTER … DROP/REMOVE SUPERCLASS goes through `smt_*` → `sm_update_class`, which checks the flattened template of the class itself. Covered.
  - Rename (`sm_rename_class`) does not flatten.
  - Level 2–3.
- **S13. No compile issues.**
  - `tp_Type_null` is already compared with `att->type` in the same file (10316). The comparison has type `const PR_TYPE *`, so C++ accepts it.
  - The new call matches the existing prototype.
  - Level 2.

### Candidate findings

**F-R1-1 [P3]: on the new rejection path, `sm_delete_class_mop` leaks `template_`.**
- `template_ = classobj_make_template (NULL, op, class_)` at 13935 copies the class's attributes, resolutions and so on.
- It is freed only on the success path (14077) and on the `lock_supers_drop` / `lock_subclasses` failure paths. The flatten/check failure path (13981-13985) and `end` do not free it.
- **What is new:** the leak already existed on that path, but a flatten failure used to be practically unreachable (OOM-class errors). The delta makes it reachable on purpose and repeatedly, with an ordinary DROP that is expected to fail.
- **Impact:** client-side (CAS/csql) memory only. The size is one class's template per rejected DROP. No correctness impact.
- **Fix:** call `classobj_free_template (template_);` before `goto end` in that branch.
- **Evidence:** level 2 (`schema_manager.c:13935, 13961-13977, 13981-13985, 14077, 14085-14108`).
- **Probe:** none practical in SQL. The repeated F-C2 rejection probe below under valgrind/ASan would show it as a definitely-lost block allocated from `classobj_make_template`.

### SQL probes for coordinator replay (16 KB page, limit 16236)

**Probe A: F-C1 on CREATE, plus the boundary case**
```sql
CREATE TABLE t_self (r t_self, a BIT(129600)) DONT_REUSE_OID;
-- expected: ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE (16244 > 16236). Before the delta it was accepted.
CREATE TABLE t_self_ok (r t_self_ok, a BIT(129536)) DONT_REUSE_OID;
-- predicted min 16+4+0+8+16192+16 = 16236 -> accepted
INSERT INTO t_self_ok (a) VALUES (B'1');
-- expected: succeeds (proves the formula matches the heap at the limit)
```

**Probe B: F-C1 on ALTER ADD of a self-reference to an existing class (the CREATE probe does not cover this)**
```sql
CREATE TABLE t_alt (a BIT(129600)) DONT_REUSE_OID;   -- min 16+4+16200+16 = 16236 -> accepted
ALTER TABLE t_alt ADD COLUMN r t_alt;                 -- expected: rejected (16244). Before the delta: accepted (new 16236 = old).
```

**Probe C: F-C1 through a subclass that inherits the self-reference**
```sql
CREATE TABLE p_sr (a INT) DONT_REUSE_OID;
CREATE TABLE c_sr UNDER p_sr (b BIT(129536)) DONT_REUSE_OID;   -- min 16+4+4+16192+16 = 16232 -> accepted
ALTER TABLE p_sr ADD COLUMN r p_sr;
-- expected: rejected with the error naming c_sr (16240 > 16236); p_sr unchanged (SHOW COLUMNS FROM p_sr has no r)
```

**Probe D: F-C2**
```sql
CREATE TABLE a_sup (x INT);
CREATE TABLE b_sup (x BIT(100000));
CREATE TABLE s_sub UNDER a_sup, b_sup (y BIT(30000)) INHERIT x OF a_sup;   -- min 3790 -> accepted
DROP TABLE a_sup;
-- expected: ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE naming s_sub (predicted 16+4+12500+3750+16 = 16286)
SELECT class_name FROM db_class WHERE class_name IN ('a_sup','s_sub');   -- both still present
SHOW COLUMNS FROM s_sub;                                                   -- x is still INTEGER
INSERT INTO s_sub (x, y) VALUES (1, B'1');                                 -- succeeds
DROP TABLE b_sup;   -- expected: succeeds (s_sub loses nothing wider)
DROP TABLE a_sup;   -- expected: succeeds now
```

**Probe E: regression check for an ordinary DROP**
```sql
CREATE TABLE p2 (a INT, big BIT(120000)); CREATE TABLE c2 UNDER p2 (b INT);
DROP TABLE p2;   -- expected: succeeds; c2 remains with column b only
```

### Cleared risks
- **CTAS `SELECT NULL` counted as 8 bytes:** impossible (S2).
- **Shared and class attributes with a self domain:** `sm_min_record_size` skips anything that is not `ID_ATTRIBUTE`.
- **Bound-bit drift:** none (S4).
- **Delete-path rejection leaves subclass `new_` templates attached or the class half-deleted:** no (S9).
- **Views or system classes as subclasses:** skipped (S8).
- **DROP of a partitioned table:** unaffected (S11).
- **Install paths without a check:** none remain (S12).

### Rejected hypotheses
- **H1: some non-self-reference attribute could carry `tp_Type_null`** (a not-yet-created class, LIKE, CTAS NULL). Rejected: a domain naming a class that does not exist fails in `db_find_class` with `ER_SM_DOMAIN_NOT_A_CLASS` (`parse_dbi.c:1904-1908`), and S1/S2 cover the rest.
- **H2: the new check compares a subclass against the deleted superclass's minimum.** Rejected: it compares against the subclass's own `class_` (S7).

### Notes outside the delta (existing behavior, not findings for this PR)
- When a subclass inherits a self-reference that a superclass ALTER just added, `install_new_representation(sub)` → `fixup_self_reference_domains(sub->op, …)` may point the inherited column's domain at the subclass instead of the superclass. This does not affect the size (8 bytes either way). I did not verify it further.
- With N partitions, `check_min_record_size_of_subclasses` makes one `heap_get_maxslotted_reclength` server round trip per subclass, but only when new > old. That comes from the previous delta's `sm_update_class` site.

### Open questions
- None blocking. Probes A–E give execution evidence; my current evidence is source only (levels 2–3).

### Coverage and budget
- **Coverage:** complete for the assigned `schema_manager.c` delta (items 1a–c, 2 and 3). The `execute_schema.c` and unit-test parts of the delta were not assigned to me and I did not review them.
- **Budget:** about 22 of 50 tool calls used.