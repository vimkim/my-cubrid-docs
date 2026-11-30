# Code review: CUBRID/cubrid PR #8844 (CBRD-28051) at head 42671ec188

- **Goal:** self-review gate of `cubrid-pr-flow` for Draft PR [#8844](https://github.com/CUBRID/cubrid/pull/8844), "Reject tables whose fixed-length part exceeds a page", at the pinned head.
- **Most consequential result:** no P0/P1/P2 defect. The DDL-time minimum-record-size check matches the heap write path byte-for-byte for every ordinary column type, and the rejection path leaves the schema unchanged. Four **P3** defects were reproduced against a build of the pinned head. In two of them the new check does not cover a DDL path (self-referencing OBJECT columns, DROP of a superclass under multiple inheritance). One is a stale OOS unit test that the change breaks. The fourth is a misleading code comment about which rows the `ADD COLUMN` scan can skip. None is a regression from `develop`.

| Field | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | #8844, Draft, author `vimkim`, base `develop` |
| Base (PR base ref) | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Head | `42671ec18852ac708933aa45e42dc3b9de26497b` |
| Merge base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Comparison | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 42671ec18852ac708933aa45e42dc3b9de26497b` (7 files, +256/−24, patch sha256 `6535919f1758dd52ef0efa9dca5110bcd610c786e8714677e549128a8dcc3441`) |
| Snapshot | 2026-11-30; PR head and base rechecked unchanged at 21:41 KST before publication |
| Review mode | `cubrid-code-review`, attempt 1, bounded budget, 3 specialist reviewers + coordinator replay |

## Verdict and follow-up

- **Verdict:** `changes-required`. These are low-severity P3 defects with a concrete consequence; they should be fixed, but they do not block merge (`blocking_count = 0`).
- **Follow-up review required:** **no**. No material unverified safety fact remains. The unverified items below are performance and documentation notes, not correctness or durability risks. A delta review of the P3 fixes is enough.

Findings by severity: P0 0, P1 0, P2 0, **P3 4**.

## Confirmed findings

All four were replayed by the coordinator with `csql -S` (standalone mode) or the gtest binary. The build was `debug_gcc` of the pinned head, on a fresh 16K-page `testdb`, where the limit L = 16236.

### F-C1 [P3] A self-referencing OBJECT column counts as 0 bytes, so an over-limit schema is accepted

- **Location:** `src/object/schema_manager.c` `sm_min_record_size` ([L13080](https://github.com/CUBRID/cubrid/blob/42671ec18852ac708933aa45e42dc3b9de26497b/src/object/schema_manager.c#L13080)) is called from `check_min_record_size` in `update_class` (hook at [L13403](https://github.com/CUBRID/cubrid/blob/42671ec18852ac708933aa45e42dc3b9de26497b/src/object/schema_manager.c#L13403)). The hook runs before `install_new_representation` → `fixup_self_reference_domains` (L12390).
- **Mechanism:** a column whose domain is its own class is parsed as `TP_DOMAIN_SELF_REF`. `resolve_class_domain` sets `domain->type = tp_Type_null` (`schema_template.c:572–577`), and the domain is changed to `tp_Type_object` only at install time. `tp_Null` has `variable_p = 0` and `disksize = 0`, so the check counts 0 bytes for a column that takes `OR_OID_SIZE` (8 bytes) on disk.
- **Preconditions:** a `DONT_REUSE_OID` class with a column whose domain is the class itself, near the page limit. Each such column undercounts by 8 bytes. This applies to `CREATE` and to `ALTER … ADD`.
- **Replay** (`coordinator/replay/c1_c2_v2.sql`):
  ```sql
  CREATE TABLE t_self (r t_self, a BIT(129600)) DONT_REUSE_OID;  -- Execute OK   (expected -1425)
  INSERT INTO t_self (a) VALUES (NULL);                           -- -1397: size 16244 > 16236
  CREATE TABLE t_tgt (i INT) DONT_REUSE_OID;
  CREATE TABLE t_ctl (r t_tgt, a BIT(129600));                    -- -1425 "at least 16244 bytes"  (control)
  CREATE TABLE t_self2 (a BIT(129600)) DONT_REUSE_OID;
  ALTER TABLE t_self2 ADD COLUMN r t_self2;                       -- Execute OK   (expected -1425)
  INSERT INTO t_self2 (a) VALUES (NULL);                          -- -1397: size 16244
  ```
- **Attribution:** this is a coverage gap in the new invariant. On `develop` the same tables were accepted too; the write-time -1397 is unchanged.
- **Fix direction:** in `sm_min_record_size`, count a self-reference domain (`domain->self_ref`, or `type == tp_Type_null` from an OBJECT declaration) as `OR_OID_SIZE`. Add the `t_self` case to the TC.

### F-C2 [P3] DROP of a superclass can grow a subclass's fixed part with no check

- **Location:** `sm_delete_class` (`schema_manager.c` L13969 → `flatten_subclasses(oldsubs, op)` → `update_subclasses` L14021). This path reflattens and installs subclasses without calling `check_min_record_size_of_subclasses`.
- **Mechanism:** dropping a superclass removes its `INHERIT x OF <dropped>` resolution. The subclass then inherits the same-named attribute from the remaining superclass, which can be wider.
- **Replay** (`coordinator/replay/c1_c2_v2.sql`):
  ```sql
  CREATE TABLE a_sup (x BIT(8));
  CREATE TABLE b_sup (x BIT(129000));
  CREATE TABLE c_sub UNDER a_sup, b_sup (c1 BIGINT, …, c10 BIGINT) INHERIT x OF a_sup;  -- OK
  INSERT INTO c_sub (c1) VALUES (1);   -- 1 row
  DROP TABLE a_sup;                    -- Execute OK   (c_sub minimum is now 16241 > 16236)
  INSERT INTO c_sub (c1) VALUES (2);   -- -1397: size 16241
  ```
- **Attribution:** a DDL path the new check misses. It needs multiple inheritance with conflict resolution, so it is rare.
- **Fix direction:** in `sm_delete_class`, after `flatten_subclasses`, call `check_min_record_size_of_subclasses(oldsubs)` and run `abort_subclasses` on error. Otherwise, list DROP as a known gap.

### F-C3 [P3] `OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord` fails at the head, and ctest never runs it

- **Location:** `unit_tests/oos/test_oos_workspace.cpp:285–304`. It creates `t_guard(a BIT(140000), b BIT VARYING)` and `t_plain(a BIT(140000))`, which this PR now rejects at DDL time.
- **Replay** (`coordinator/replay/c3.out`): `./test_oos_workspace --gtest_filter=OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord` exits 1. The output shows `ERROR: Cannot define class dba.t_guard … at least 17540 bytes`, then `No class named t_guard, ignoring tuples`, then `[  FAILED  ]`.
- **Why CI is green:** the ctest filter at `unit_tests/oos/CMakeLists.txt:485` names a test that does not exist (`LoaderRejectsOosBigoneButKeepsOrdinaryBigone`), so this test is never selected. The filter typo predates the PR (68a9c7766f). The failure is caused by this PR.
- **Fix direction:** rewrite the test to use a `STORAGE FORCE_INLINE` value, as the PR already did for `test_oos_sql_bigone`. Fix the filter name so the test runs.

### F-C4 [P3] `ADD COLUMN` row check skips tables without FORCE_INLINE, though short inline values cannot move to OOS either

- **Location:** `src/query/execute_schema.c` `do_check_force_inline_rows_fit_in_hierarchy` ([L15274](https://github.com/CUBRID/cubrid/blob/42671ec18852ac708933aa45e42dc3b9de26497b/src/query/execute_schema.c#L15274)). Its comment says that without a FORCE_INLINE column "every variable-length value that does not fit can move to OOS".
- **Why the premise is false:** only values larger than `OR_OOS_INLINE_SIZE` (24 bytes) are demoted (`heap_file.c:14458`). Values of 24 bytes or less, and existing OOS stubs, stay inline.
- **Replay** (`coordinator/replay/f2.sql`):
  - Table `f2(k INT, a BIT(129408), v VARCHAR(100))`, no FORCE_INLINE column. Rows with `v` of 4, 8 and 12 characters insert fine.
  - `ALTER TABLE f2 ADD COLUMN c BIGINT` succeeds: no -1425, and no scan.
  - `UPDATE f2 SET c = 1 WHERE k = 8` then fails with -1397 (16240 > 16236), and `k = 12` fails with -1397 (16244). Only `k = 4` updates.
- **Attribution:** `develop` behaves the same, because it has no ADD COLUMN check at all. The PR records a reviewer decision to scan only FORCE_INLINE hierarchies, and its Remarks mention only OOS stubs as an out-of-scope case.
- **Fix direction:** keep the agreed scope. Correct the code comment and the PR Remarks to say that short (≤ 24-byte) variable values and stubs can also leave a row unable to grow after `ADD COLUMN`. Extending the scan to every table is a separate cost decision and is not requested here.

## Safety facts and effects outside the diff

| # | Fact that makes the change safe | Owner | Evidence | Level | Result |
|---|---|---|---|---|---|
| S1 | `sm_min_record_size` equals the size the heap compares to `heap_Maxslotted_reclength` for an all-NULL-variable row. Both sides use the same fixed/variable split (`type->variable_p`, matching `build_storage_order` and `n_fixed`), `tp_domain_disk_size`, bound bits, offset width chosen with the same `> OR_MAX_BYTE` / `> OR_MAX_SHORT` boundaries, and the +16-byte MVCC header extension. CHAR/NCHAR and NUMERIC are variable on both sides. | R1, R3 (shared Q1, independent) | `heap_file.c:14222–14247`, `14385–14400`, `15569–15589`, `1131`; `schema_manager.c:13080–13115` | 4 | Exact boundary: `BIT(129600)` accepted and NULL insert OK; `BIT(129601)` → -1425 "16237". `(INT, BIT(129568))` accepted; insert, two updates and delete all OK. `(INT, BIT(129576))` → -1425 "16237". `(INT, BIT(129536), VARCHAR)` accepted, insert and update OK. |
| S2 | Rejection in `update_class` happens after `flatten_subclasses` and before anything is installed. The existing abort path (`abort_subclasses`, free `flat`, clear `class_->new_`) leaves classes, subclasses and the server catalog unchanged, and the transaction stays usable. | R2 (shared Q2), R1 | `schema_manager.c:13399–13421`, `12956–12973` | 4 | `ALTER TABLE p2 ADD g BIT(60000)` → -1425 naming subclass `c2`. A following `ADD h INT` and `INSERT INTO c2` succeed, and `c2` attributes are `id, h, f`. |
| S3 | Grandfathering: a change is rejected only when the minimum grows, so DROP COLUMN, ADD INDEX and RENAME on a legacy over-limit table still work. | R1, R3 | `check_min_record_size` `new_size <= old_size` | 2 | The PR author reports a runtime check with a check-disabled build. Not replayed here. |
| S4 | The `ADD COLUMN` check-only scan reads the new representation: `dbt_finish_class` → `update_class` has already flushed the class and its subclasses (`allocate_disk_structures`, statistics update) before the RPC. Check-only mode writes no row. The -1397 error survives `tran_abort_upto_system_savepoint`. | R2 | `schema_manager.c:11595–11603`, `12433–12446`; `locator_sr.c:14788–14797`; `transaction_cl.c:1294–1317` | 4 | `t_fi` (FORCE_INLINE 12000 B) `ADD COLUMN b BIT(48000)` → -1397 "18052 > 16236". `b` is absent from `db_attribute`, and a following `UPDATE` succeeds. |
| S5 | The `ADD COLUMN` scan cannot race DML: SCH_M is held on the class and every subclass from `dbt_edit_class` through the scan. | R2 | `locator_cl.c:2108`; `lock_manager.c:4069–4076` | 3 | Source argument. |
| S6 | Error code plumbing: `ER_LAST_ERROR` consumers size themselves from the macro. Both message catalogs are updated, and the positional `%1$s %2$d %3$d` arguments match `ERROR3`. | R1, R3 | `error_manager.h:73` | 4 | The CS/SA message texts printed correctly in the replays. |
| S7 | `heap_get_maxslotted_reclength` fails closed (`ASSERT_ERROR_AND_SET`), and system classes are skipped before the RPC, so createdb is unaffected. | R1, R3 | `network_interface_cl.c:1977–2003` | 4 | createdb by `cub-workenv init` and the oos ctest fixtures succeeded on this build. |

**Effects outside the diff:**
- DDL is replicated as statement text. No log record or on-disk format changed.
- `unloaddb`/`loaddb -s` of a legacy over-limit table now stops at its `CREATE` (see the minor notes).
- `ADD COLUMN` on a FORCE_INLINE hierarchy is now O(rows).

## Coverage and verification

Full table: [coverage.md](coverage.md). Every changed path has an owner:

| Path | Reviewer(s) | Result |
|---|---|---|
| `src/object/schema_manager.c` | R1 (opus), R2 (sonnet), R3 (sonnet) | complete; F-C1, F-C2 |
| `src/query/execute_schema.c` | R2, R3 | complete; F-C4 plus minor notes |
| `src/base/error_code.h`, `msg/{en_US,ko_KR}.utf8/cubrid.msg` | R1, R3 | complete; no defect |
| `unit_tests/oos/sql/test_oos_sql_bigone.cpp`, `test_oos_sql_storage.cpp` | R1, coordinator | complete; the tests pass |
| Unchanged consumer `unit_tests/oos/test_oos_workspace.cpp` | R1, R3, coordinator | F-C3 |

- **Shared Q1** (formula equals heap size): R1 (opus) and R3 (sonnet), working independently, both answered **yes**. R1 alone found the self-reference exception (F-C1). R3 independently derived the same boundary arithmetic and the TC values.
- **Shared Q2** (rejection leaves state unchanged): R2 (sonnet) traced it in full and R1 (opus) checked the hook. Both answered **yes**, and the coordinator confirmed it at runtime (S2).

**Checks run** (pinned head `42671ec188`, preset `debug_gcc`, install `~/.cub/install/CBRD-28051-pr-8844/debug_gcc`, 16K pages):

| Check | Command | Result |
|---|---|---|
| Build and install | `just configure-build-and-install` | exit 0 |
| PR's OOS SQL tests | `ctest -R '^test_oos_sql_(bigone\|storage\|ddl)$'` (after reconfiguring so the fixture sees `CUBRID_DATABASES`) | 5/5 passed (including setup and cleanup) |
| Stale workspace test | `test_oos_workspace --gtest_filter=OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord` | **FAILED** (F-C3) |
| DDL replay: boundary, self-reference, DROP superclass | `csql -S -u dba --no-auto-commit -i c1_c2_v2.sql testdb` (plus `c1_c2_boundary.sql`) | F-C1 and F-C2 reproduced; boundary as in S1 |
| ALTER ADD replay: FORCE_INLINE scan, subclass rejection | `csql -S … -i r2_alter.sql testdb` | S2 and S4 hold |
| Short-value gap | `csql -S … -i f2.sql testdb` | F-C4 reproduced |
| Exact-limit DML and clause order | `csql -S … -i r3_limit.sql testdb` | S1 holds; clause-order note reproduced |

**Not run:**
- The full ctest suite. The PR body reports 74/74.
- CS-mode replays (the PR author ran CS mode for -1425).
- The `tc/pr-8844` SQL TCs.
- An HA pair.
- `unloaddb`/`loaddb` round trip.
- A large-table `ADD COLUMN` timing.
- Pages other than 16K.

## Minor, non-blocking notes (not counted as defects)

1. **`ADD COLUMN` cost on FORCE_INLINE hierarchies.** The check reuses the existing server `check_only` path, which also:
   - runs `heap_vacuum_all_objects`, which logs vacuum work;
   - X-locks every row (implicit under SCH_M);
   - calls `lock_global_oldest_visible_mvccid()` (`locator_sr.c:14739`), so the global oldest-visible MVCCID stays pinned until the transaction ends.

   A multi-clause `ALTER … ADD a, ADD b` repeats the scan per clause, and a diamond hierarchy scans a shared subclass twice. This is a source-only finding (level 2–3); nothing was measured. Consider skipping the vacuum and the oldest-visible pin when `check_only`, or coalescing the scan per statement.
2. **The PR's HA remark is inaccurate.** A statement that fails on the slave is logged (`ER_HA_LA_FAILED_TO_APPLY_STATEMENT`) and counted in the fail counter. `committed_lsa` advances; replication does not stop (`log_applier.c:6989–6996`, `7525–7560`; -1425 and -1397 are not in `LA_RETRY_ON_ERROR`). The real effect during a rolling upgrade is silent schema divergence. This is source-only; correct the PR text or the release note.
3. **`unloaddb` → `loaddb -s` of a legacy over-limit table aborts the whole schema load at its `CREATE`.** This applies even to empty tables. It is intended by the spec, but it deserves a release note.
4. **Multi-clause clause order.** `ALTER TABLE t ADD x BIT(100000), DROP y` → -1425, while `DROP y, ADD x BIT(100000)` succeeds (replayed). This matches CUBRID's per-clause ALTER semantics; document it.
5. **Unilateral-abort guard.** The new rollback branch in `do_alter_one_clause_with_template` calls `tran_abort_upto_system_savepoint` without the `error != ER_LK_UNILATERALLY_ABORTED` guard that its sibling branches use. This is hygiene; reachability is low.
6. **One limit RPC per growing class.** Negligible; the value could be fetched once per `update_class`.
7. **Test hygiene.** `test_oos_sql_*` could also assert `rc == ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE`. A pre-existing stale "large fixed BIT" comment remains in `UpdateIntoOosBigoneRejected`.

## Unverified risks and dropped candidates

- **No material unverified risk.** The only source-only items are minor notes 1, 2, 3 and 5. None affects correctness, atomicity or durability.
- **Dropped or cleared candidates:**
  - **R1:** cleared 12 hypotheses: CHAR/NUMERIC classification, offset-width boundary, MVCC header, alignment, shared-attribute leakage, inheritance/partition handling, grandfathering bypass, and others. All are confirmed by S1 replays.
  - **R2:** cleared flush ordering, `att_id` misuse, error clobbering by rollback, MVCC visibility false rejects, and stale `smclass` pointer.
    - Its "check is read-only" premise was corrected (vacuum writes; note 1).
    - R2-F3 ("other row-widening DDL has no row scan") is folded into F-C4's scope note.
  - **R3:** cleared client-flush bypass, page-size caching, and createdb impact.
    - R3-F3 duplicates F-C3. R3-F4 is merged into note 1.
- **Pre-existing, not attributed to this PR:**
  - The ctest filter typo in `unit_tests/oos/CMakeLists.txt:485`.
  - `schema_template.c:3069–3073`, `3252–3257`, `5019–5024` comments claim `sm_update_class` frees the template on error, so those callers leak on failure. These callers cannot hit the new error.

## Budget accounting

- **Mode:** bounded (default). No hard cap was enforced; per-reviewer targets were about 80 tool calls.
- **Agents:** 3 reviewers, no retries:

  | Reviewer | Tool uses | Subagent tokens | Duration |
  |---|---|---|---|
  | R1 (opus) | 80 | 184k | ~10 min |
  | R2 (sonnet) | 86 | 267k | ~11 min |
  | R3 (sonnet) | 102 | 306k | ~18 min |

  R3 overshot its target by about 25%. The coordinator's usage was not measured. A cold build took most of the wall-clock time.
- **Telemetry:** no account-level allowance telemetry was available, so per-assignment compliance with any optional allowance target is unverifiable.

## Artifacts

- [coverage.md](coverage.md), [manifest.md](manifest.md)
- Reviewer reports, saved verbatim: [reviewers/r1-systems.md](reviewers/r1-systems.md), [reviewers/r2-concurrency-recovery.md](reviewers/r2-concurrency-recovery.md), [reviewers/r3-storage-ha.md](reviewers/r3-storage-ha.md)
- [Replay SQL and outputs](replay/)
