# Code review: CUBRID/cubrid PR #8844 (CBRD-28051) at head 37dd43c4cc (attempt 2)

- **Goal:** `cubrid-pr-flow` self-review gate, attempt 2, for Draft PR [#8844](https://github.com/CUBRID/cubrid/pull/8844), "Reject tables whose fixed-length part exceeds a page". The pinned head adds commit `37dd43c4cc` ("Close fixed-part check gaps found in review") on top of the previously reviewed head `42671ec188` ([previous report](../code-review-pr8844-42671ec/report.md)).
- **Most consequential result:** all four P3 findings from attempt 1 (F-C1 to F-C4) are fixed, and each fix was replayed against a build of the pinned head. The diamond-hierarchy duplicate scan that Greptile flagged is also fixed. The delta introduces no regression in correctness, rollback or recovery. One new **P3** remains: a DROP rejected by the new subclass check leaks the class template in the client workspace (F-D1). Two reviewers and Greptile found it independently; a gdb trace confirms it.

| Field | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | #8844, Draft, author `vimkim`, base `develop` |
| Base (PR base ref) | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Head | `37dd43c4ccdee3ad0658592b482cffb3eccedf1b` |
| Merge base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Previous reviewed head | `42671ec18852ac708933aa45e42dc3b9de26497b` (ancestor of the head) |
| Full comparison | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 37dd43c4ccdee3ad0658592b482cffb3eccedf1b`: 9 files, +296/−29, patch sha256 `92c95c443038e6350c132bfabd7a88cc10c34261c312c1c1f0d95ab33a8a0141` |
| Incremental comparison (reviewed first) | `git diff 42671ec18852ac708933aa45e42dc3b9de26497b 37dd43c4ccdee3ad0658592b482cffb3eccedf1b`: 4 files, +49/−14, sha256 `d8f5edc28175eb1e3bb72999951ba0808369fd8552333beb452e76fa83352d6e` |
| Snapshot | 2026-12-01 KST. PR head and base were rechecked as unchanged before publication. |
| Review mode | `cubrid-code-review`, attempt 2 (delta review), bounded budget, 2 specialist reviewers plus coordinator replay |

## Verdict and follow-up

- **Verdict:** `changes-required`, with no blocking defects (`blocking_count = 0`). The single confirmed defect is a P3 client-memory leak with a one-line fix.
- **Follow-up review required:** **no**. No unverified safety fact remains. Fixing F-D1 needs only a delta check of the one-line change.
- **Findings by severity:** P0 0, P1 0, P2 0, **P3 1**.

## Status of attempt-1 findings

| ID | Attempt-1 finding | Change in `37dd43c4cc` | Replay at the pinned head | Status |
|---|---|---|---|---|
| F-C1 | A self-referencing OBJECT column was counted as 0 bytes | `sm_min_record_size` counts `att->type == tp_Type_null` as one fixed column of `OR_OID_SIZE` ([schema_manager.c#L13092](https://github.com/CUBRID/cubrid/blob/37dd43c4ccdee3ad0658592b482cffb3eccedf1b/src/object/schema_manager.c#L13092)) | `CREATE TABLE t_self (r t_self, a BIT(129600)) DONT_REUSE_OID` is rejected with -1425 at 16244 bytes. `ALTER TABLE t_alt ADD COLUMN r t_alt` is rejected (16244). `ALTER TABLE p_sr ADD COLUMN r p_sr` is rejected for subclass `c_sr` (16240). The boundary table `t_self_ok (r t_self_ok, a BIT(129536))` at exactly 16236 bytes is accepted, and its INSERT and self-reference UPDATE succeed. | **Fixed** |
| F-C2 | DROP of a superclass could widen a subclass with no check | `sm_delete_class_mop` calls `check_min_record_size_of_subclasses (oldsubs)` after `flatten_subclasses` ([#L13979](https://github.com/CUBRID/cubrid/blob/37dd43c4ccdee3ad0658592b482cffb3eccedf1b/src/object/schema_manager.c#L13979)) | The attempt-1 repro `DROP TABLE a_sup` is now rejected with -1425 (`c_sub`, 16241). `a_sup`, its row and index `i_a` remain, `c_sub.x` stays `BIT(8)` from `a_sup`, and `c_sub` accepts inserts. `DROP b_sup` followed by `DROP a_sup` succeeds. An ordinary superclass DROP (`p2`/`c2`) still succeeds. | **Fixed** |
| F-C3 | The gtest `LoaderRejectsEveryBigoneUserRecord` failed and ctest never selected it | The test is rewritten with a 20000-byte FORCE_INLINE value. The ctest filter typo at `unit_tests/oos/CMakeLists.txt:485` is fixed. | `ctest -R test_oos_workspace_loader -V` runs the three filtered cases, including `LoaderRejectsEveryBigoneUserRecord`, and all three pass. | **Fixed** |
| F-C4 | The comment premise in `do_check_force_inline_rows_fit_in_hierarchy` was wrong | The comment now states that values of `OR_OOS_INLINE_SIZE` bytes or less, and OOS stubs, also stay in the row, and that such rows are deliberately not scanned. The PR body documents the same scope limit. | Comment-only change; source read at the head. | **Fixed** (the scope trade-off itself is documented and was accepted in attempt 1) |

These attempt-1 non-blocking notes are also resolved:
- The missing `ER_LK_UNILATERALLY_ABORTED` guard is added ([execute_schema.c#L639](https://github.com/CUBRID/cubrid/blob/37dd43c4ccdee3ad0658592b482cffb3eccedf1b/src/query/execute_schema.c#L639)). It matches the sibling guards at L1432 and L1446.
- The PR body's HA remark is corrected: the slave skips the failed statement and replication continues, but the schema differs from the master.
- The PR body adds release-note items: `unloaddb`/`loaddb -s` on a legacy over-limit table, and the clause-order sensitivity of multi-clause ALTER.

Greptile's P2 comment that a diamond hierarchy is scanned twice ([review comment](https://github.com/CUBRID/cubrid/pull/8844#discussion_r4739096841)) is fixed by the `DB_OBJLIST` visited list. The replay below shows each class scanned once.

## Confirmed findings

### F-D1 [P3] A DROP rejected by the new subclass check leaks the class template

- **Location:** `sm_delete_class_mop`, `src/object/schema_manager.c`:
  - `template_ = classobj_make_template (NULL, op, class_)` at [L13937](https://github.com/CUBRID/cubrid/blob/37dd43c4ccdee3ad0658592b482cffb3eccedf1b/src/object/schema_manager.c#L13937).
  - The new check is at [L13979](https://github.com/CUBRID/cubrid/blob/37dd43c4ccdee3ad0658592b482cffb3eccedf1b/src/object/schema_manager.c#L13979). Its failure branch does `abort_subclasses (oldsubs); goto end;` and never frees `template_`.
  - `template_` is freed only after a `lock_supers_drop` failure, after a `lock_subclasses` failure, and on the success path. The `end:` label does not free it, and `template_` is not initialised to NULL.
- **Preconditions:** `DROP TABLE` of a superclass whose subclass resolved a name conflict in its favour (`INHERIT x OF <dropped>`), so that the subclass would inherit a wider attribute and exceed the limit. Each rejected DROP leaks one `SM_TEMPLATE` from `Template_area`, plus its copied attribute and resolution lists, in the client process (CAS or csql). The leak lasts for the life of the process.
- **Attribution:** the missing free already existed on the `flatten_subclasses` failure branch. Before this PR, only allocation-class failures could reach that branch. The PR makes it reachable deterministically with ordinary SQL (-1425).
- **Replay** (`replay/leak2.gdb`, `replay/leak2.gdb.out`): run in `csql -S` on the replay database with `dprintf` at L13938 (after `template_` is assigned), at L13983 (the reject branch) and on `classobj_free_template`.
  ```
  MAKE template_=0x555555648b90 (sm_delete_class_mop)
  FREE 0x555555648c48
  REJECT path: abort_subclasses, error=-1425, template_=0x555555648b90
  FREE 0x555555648d00
  ERROR: Cannot define class dba.lc_sub because ... at least 16241 bytes ...
  MAKE template_=0x555555648c48 (sm_delete_class_mop)
  FREE 0x555555648d00
  REJECT path: abort_subclasses, error=-1425, template_=0x555555648c48
  FREE 0x555555648db8
  ```
  Neither template address reaches `classobj_free_template`. The frees shown belong to the subclass `new_` templates that `abort_subclasses` releases.
- **valgrind** (`replay/leak.valgrind.txt`) reports `definitely lost: 0`. This does not refute the leak: `Template_area` blocks are pooled and released at shutdown, so valgrind cannot see a block that is lost until then.
- **Impact:** a small amount of client memory per rejected DROP. There is no effect on correctness or durability.
- **Fix direction:** call `classobj_free_template (template_);` before `goto end` in the failure branch, as the two lock-failure branches above it already do.
- **Evidence level:** 4 (gdb trace against the pinned build). It was found independently by R1 (F-R1-1), R2 (R2-1) and [Greptile](https://github.com/CUBRID/cubrid/pull/8844#discussion_r4741040614).

## Safety facts and effects outside the diff

| Effect | Safety fact | Owner | Evidence |
|---|---|---|---|
| F-C1 fix counts `tp_Type_null` as 8 bytes | Only a self-referencing OBJECT domain becomes `tp_Type_null`: `resolve_class_domain` (`schema_template.c:572-577`) for `self_ref`. A CTAS NULL column becomes VARCHAR or is rejected (`semantic_check.c:7788`, `execute_schema.c:8604`). `install_new_representation` always converts it to `tp_Type_object`, which is fixed and 8 bytes (`schema_manager.c:12390`, 10316). Bound-bit bytes are unchanged, because `tp_Null` was already counted as fixed. | R1 | Level 3 source argument. Level 5 replay: rejected at 16244 and 16240, accepted at exactly 16236, and the INSERT and UPDATE succeed. |
| The F-C2 check runs before anything destructive in DROP | The check runs inside `SM_DROP_CLASS_MOP_SAVEPOINT_NAME`. It comes after the FK cascade, histogram drop and serial delete, which the savepoint undoes. It comes before `ws_mark_instances_deleted`, the flush, `update_supers_drop`, `update_subclasses`, `transfer_disk_structures`, trigger removal, `locator_remove_class` and the auth deletes. The unwind is the existing `flatten_subclasses` failure path. | R2 | Level 3 source argument. Level 5 replay below. |
| A rejected DROP leaves the database intact | — | Coordinator | `DROP TABLE pa CASCADE CONSTRAINTS` was rejected with -1425. Afterwards: rows intact; supers of `pc` still `pa` and `pb`; PK `pk_pa_id` present; trigger `trg_pa` still fires; FK `fk_pf_aid` still enforced (value 999 rejected); auto-increment serial `pa_ai_id` intact and continuing (ids 1, 2, 3, 4). `DROP TABLE pother, pa CASCADE CONSTRAINTS` was rejected and `pother` survives. With `--no-auto-commit`, an earlier uncommitted INSERT survives the rejected DROP and commits. `cubrid checkdb -S` returned exit 0. |
| The visited list in the `ADD COLUMN` scan | `ml_add` and `ml_free` pair through `db_ws_alloc` and `db_ws_free`. `ml_add` sets `added` only on insert, and the caller frees the list on every path. Class MOPs are canonical, so pointer equality identifies a class. Skip conditions depend only on the class, so a second visit could not find anything new. | R2 | Level 3. Level 5 replay: in diamond `g_a ← g_b, g_c ← g_d`, a 16175-byte FORCE_INLINE row in `g_d` rejects `ADD COLUMN z BIGINT` with -1397 (16244). The scan visits g_a, g_b and g_d, then stops on the error, and no `z` is left on any class. After the row is deleted, the scan visits g_a, g_b, g_d and g_c once each, and `z` reaches all four classes. |
| The unilateral-abort guard | After the server has unilaterally aborted the transaction, the partial-abort call can only fail and overwrite `er_errid`. The template was already consumed by `dbt_finish_class`, and outer handlers apply their own guards. | R2 | Level 3. A deadlock-victim interleaving was not staged. |
| No reflatten path is left unchecked | `install_new_representation` is called only from `sm_update_class` and `update_subclasses`. `update_subclasses` is called only from `sm_update_class` and `sm_delete_class_mop`, and both now run the check before installing. Rename does not reflatten. | R1 | Level 2–3. |
| Recovery and HA | The delta adds no log record type and no new server-side write. On rejection, everything already logged is inside the savepoint and is compensated. DDL replication is by statement and is unchanged since attempt 1. | R2 | Level 3. |

## Coverage and verification

See [coverage.md](coverage.md). Every changed path in the delta has an owner. The rest of the PR diff is unchanged since attempt 1, and the [attempt-1 coverage](../code-review-pr8844-42671ec/coverage.md) applies to it.

Checks run against the pinned head `37dd43c4cc` (build `debug_gcc`, 16K page, limit 16236, `csql -S` standalone):

| Check | Command or artifact | Result |
|---|---|---|
| Build and install | `just build-and-install` (`coordinator/build.log`) | Passed. Exit 0, no warnings. |
| OOS ctest | `ctest -R "oos_workspace\|oos_sql_(ddl\|bigone\|storage)" --output-on-failure` ([replay/ctest-oos.out](replay/ctest-oos.out)) | Passed, 11/11, including `test_oos_workspace_loader`. |
| Loader filter selects the rewritten test | `ctest -R ^test_oos_workspace_loader$ -V` ([replay/ctest-loader-verbose-excerpt.out](replay/ctest-loader-verbose-excerpt.out)) | Passed, 3/3 cases, including `LoaderRejectsEveryBigoneUserRecord`. |
| F-C1 and F-C2 replay, ordinary DROP control | [replay/fc1_fc2.sql](replay/fc1_fc2.sql) and `.out` | As in the table above. |
| DROP unwind | [replay/drop_unwind.sql](replay/drop_unwind.sql), [drop_unwind2.sql](replay/drop_unwind2.sql), `serial_check.out` | As in the safety facts table. |
| Diamond ADD COLUMN scan | [replay/diamond2_setup.py](replay/diamond2_setup.py) (generates the random-data setup SQL; result in `diamond2_setup.out`), [diamond2_alter.sql](replay/diamond2_alter.sql), `diamond2.gdb`, `diamond2_alter.out` | As in the safety facts table. |
| F-D1 leak | [replay/leak.sql](replay/leak.sql), [leak2.gdb](replay/leak2.gdb), `leak2.gdb.out`, `leak.valgrind-summary.txt` | Confirmed by the gdb trace; valgrind inconclusive because of the pooled area. |

An earlier diamond attempt (`diamond.sql`, `probe_len.sql`) used `REPEAT('x', n)`. That VARCHAR data is compressed, so the rows never came near the limit and the attempt proved nothing about rejection. It is kept only for transparency; the random-data `diamond2` replay replaces it.

**Not run:** the full ctest suite, client/server (CS) mode, the testcase SQL suite, an HA pair, a timing run on a large table, page sizes other than 16K, and a deadlock-victim interleaving for the `ER_LK_UNILATERALLY_ABORTED` guard. None of these is needed for a verdict on this delta.

## Minor, non-blocking notes (not counted as defects)

1. **N1 (message wording):** a rejected `DROP TABLE pa` reports -1425 as "Cannot define class dba.pc because …". The verb "define" and the name of a subclass, rather than of the table being dropped, may confuse a user who issued only a DROP. A DROP-specific message, or a mention of the dropped superclass, would read better. (R2-3; seen in every DROP replay.)
2. **N2 (tests):** no SQL or unit regression test covers the three new behaviours: the DROP-time subclass check, the self-reference size count, and the diamond scan that visits each class once. This review's replay SQL (`fc1_fc2.sql`, `drop_unwind.sql`, `diamond2_*`) can serve as their basis. (R2-2.)
3. **Carried over from attempt 1 and unchanged:** the `ADD COLUMN` FORCE_INLINE check reuses `do_run_upgrade_instances_domain (check_only=true)`, which also vacuums, X-locks every row and pins the oldest-visible MVCCID while it runs. The PR body now states the scan scope. The cost profile was not measured.

## Unverified risks and dropped candidates

- **Unverified risks:** none material.
- **Dropped candidates:**
  - R1: `tp_Type_null` from CTAS NULL, LIKE, or a class that does not exist yet. Disproven at level 2 (S2, H1).
  - R1: comparison against the dropped class's minimum. Disproven (S7).
  - R2: `ml_add(NULL)` skips silently. Not reachable.
  - R2: guard should also cover `ER_TM_SERVER_DOWN_UNILATERALLY_ABORTED`. Rejected, because it matches the sibling guards and the local error is returned intact.
  - R2: partition DROP is affected. Rejected, because partitions have no subclasses.
- **Duplicates:** R1 F-R1-1, R2 R2-1 and Greptile's P2 comment are all F-D1.
- **Pre-existing, unrelated to this PR:** R1 noted that `fixup_self_reference_domains (sub->op, …)` may point an inherited self-reference column at the subclass. The size is the same either way, so it was not pursued.

## Budget accounting

- **Mode:** bounded (the default; no absolute budget was given). No hard cap was enforced, and the targets are prompt-level only.
- **Agents:** 2 reviewers, with no retries.
  - R1 Systems (opus): target about 50 tool calls, used 25.
  - R2 Concurrency/recovery and `execute_schema` (sonnet): target about 50, used 46.
- **Coordinator:** build, ctest, about 10 replay runs including three gdb sessions and one valgrind run, adjudication and publication.
- **Usage:** no per-agent usage telemetry was available beyond the tool-call counts and the subagent token totals (R1 about 91K and R2 about 152K tokens, as reported by the harness). No target was exceeded.

## Artifacts

- **Published with this report:** [coverage.md](coverage.md), [manifest.md](manifest.md), [reviewers/r1-systems.md](reviewers/r1-systems.md), [reviewers/r2-concurrency-recovery.md](reviewers/r2-concurrency-recovery.md) and [replay/](replay/).
- **Local run directory:** `~/.local/state/cubrid-code-review/runs/pr-8844-37dd43c4cc-a2/`, holding the full logs and the build log.
