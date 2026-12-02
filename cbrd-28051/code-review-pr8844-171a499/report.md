# Code review: CUBRID/cubrid PR #8844 (CBRD-28051) at head 171a4991d1 (attempt 5, D-1 follow-up)

- **Goal:** `cubrid-pr-flow` review, attempt 5, of Draft PR [#8844](https://github.com/CUBRID/cubrid/pull/8844) at the pinned head `171a4991d1`. The round checks that commit `171a4991d1` resolves decision D-1 from the [attempt-4 report](../code-review-pr8844-0b5698b/report.md) without a regression. It also runs the round-5 ping-pong check.
- **Most consequential result:** the commit implements option A of D-1, and every clause that attempt 4 reproduced is now rejected: `ADD SUPERCLASS`, `INHERIT`, `DROP SUPERCLASS` and `DROP TABLE` of a superclass. So are `DROP COLUMN` and `RENAME COLUMN` of a superclass column that a subclass resolved. After each rejection the schema is unchanged and the row still updates. Every DROP and transaction edge case tested behaves correctly, and every earlier replay is unchanged. **One clause still gets through (F-E1, P2):** `ALTER … ADD <column> INHERIT x OF <wider superclass>`. The new code's own comment says it covers a resolution "alone or attached to another clause". **Verdict: `changes-required`.**

| Field | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | #8844, Draft, author `vimkim`, base `develop` |
| Base and merge base | `fc874e82ad819596628c9503d260dfd7b7b0756a` |
| Head | `171a4991d1b545c5a80eea324c19f763251ed2cc` (parent `0b5698b5d8`) |
| Previous reviewed head | `0b5698b5d8879a8e337459a10ea0557e98e01232` |
| PR comparison | `git diff fc874e82ad819596628c9503d260dfd7b7b0756a 171a4991d1b545c5a80eea324c19f763251ed2cc`: sha256 `77c0ed426f88dee9df3701387096d23bcbceaf490aaaa88a0991fd055ba550c3` |
| Incremental comparison (reviewed first) | `git diff 0b5698b5d8879a8e337459a10ea0557e98e01232 171a4991d1b545c5a80eea324c19f763251ed2cc`: `schema_manager.c`, `schema_manager.h`, `execute_schema.c`; +268/−19; sha256 `02bd69b29ab5f2bb30e54d9ddeb51d4701e68191f21622ab392209e92ed8f383` |
| Snapshot | 2026-12-03 KST. The PR head and base were rechecked before publication. |
| Review mode | `cubrid-code-review`, coordinator only (0 reviewer agents; the reason is under Budget) |

## Verdict and follow-up

- **Verdict:** `changes-required`. One confirmed defect: F-E1, P2.
- **Findings by severity:** P0 0, P1 0, P2 1, P3 0. **Blocking count:** 1.
- **Follow-up review required:** **yes**, a delta review of the F-E1 fix. Its scope is one predicate, the savepoint it rolls back to, and one TC case.

## Incremental change

- `sm_min_record_size` is now exported through `schema_manager.h`.
- New helpers in `execute_schema.c`:
  - `do_save_min_record_sizes` records `sm_min_record_size` for the class and every class under it.
  - `do_check_force_inline_rows_of_widened_classes` runs the check-only scan after the DDL on each class whose minimum grew. It skips classes marked `WS_IS_DELETED`.
  - `do_alter_may_widen_instance_attributes` decides which ALTER clauses are checked.
- **ALTER:** for those clauses, sizes are saved under a new savepoint `UNIQUE_SAVEPOINT_CHANGE_INHERITANCE` just before the final `dbt_finish_class` ([L1430-1474](https://github.com/CUBRID/cubrid/blob/171a4991d1b545c5a80eea324c19f763251ed2cc/src/query/execute_schema.c#L1430-L1474)). A rejection rolls back to that savepoint.
- **DROP:** `do_drop` saves sizes under every dropped class before any class is dropped. It checks after all of them are dropped and rolls back to `UNIQUE_SAVEPOINT_DROP_ENTITY` on rejection ([L2959-3008](https://github.com/CUBRID/cubrid/blob/171a4991d1b545c5a80eea324c19f763251ed2cc/src/query/execute_schema.c#L2959-L3008)).

## Confirmed findings

### F-E1 [P2]: `ADD … INHERIT` widens a class without the FORCE_INLINE row check

- **Location:** `do_alter_may_widen_instance_attributes` returns `false` for `PT_ADD_ATTR_MTHD` ([execute_schema.c:15461](https://github.com/CUBRID/cubrid/blob/171a4991d1b545c5a80eea324c19f763251ed2cc/src/query/execute_schema.c#L15461)). The grammar accepts a resolution list on `ADD` (`alter_clause_cubrid_specific: ADD alter_add_clause_cubrid_specific opt_resolution_list_for_alter`, `csql_grammar.y:6039`). The `ADD` branch runs its own row check after its first `dbt_finish_class` (L634-650), which installs only the new column. It then re-opens the template (L667), and `do_add_resolutions` applies the `INHERIT` after the switch (L1399). The final `dbt_finish_class` (L1445) installs the wider resolved attribute, and `min_sizes` is `NULL` for this clause, so no check runs.
- **Contradicted intent:** the function's note says "INHERIT (a resolution, alone or attached to another clause) … can make that class resolve the name to a wider attribute". The commit message and the D-1 option A that this commit implements say the same.
- **Probe** ([replay/a5_paths.sql](replay/a5_paths.sql), case 5):
  ```sql
  create table ai_a (x bit(8));
  create table ai_b (x bit(1600));
  create table ai_c under ai_a, ai_b (id int, v int, content bit varying storage force_inline) inherit x of ai_a;
  insert into ai_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
  alter table ai_c add attribute z int inherit x of ai_b;
  update ai_c set v = v + 1;
  ```
- **Expected:** the ALTER is rejected with -1397, as the `INHERIT` clause alone now is (`inherit_resolution.out`, line 6). Then `x` keeps `BIT(8)` and the row still updates.
- **Actual** ([replay/a5_paths.out](replay/a5_paths.out)): the ALTER succeeds; `x` becomes `BIT(1600)` from `ai_b`, and `z` is added. The next UPDATE fails with "size (16360 bytes) exceeds the maximum record size (16236 bytes)", and `v` stays 0. This is the failure D-1 set out to prevent: the row can no longer be updated, and its unloaded data cannot be loaded again.
- **Coordinator replay:** run at `171a4991d1` on a fresh `revdb6`, `debug_gcc`, 16K page.
- **Attribution:** `ADD … INHERIT` was also accepted before this commit. The defect belongs to the D-1 fix: the commit's declared coverage leaves out this clause.
- **Needed action:**
  - Run the widening check for `PT_ADD_ATTR_MTHD` when `alter->info.alter.super.resolution_list != NULL`.
  - On rejection, roll back to `UNIQUE_SAVEPOINT_ADD_ATTR_MTHD`, not to `UNIQUE_SAVEPOINT_CHANGE_INHERITANCE`. The new savepoint is taken after the `ADD` branch's first `dbt_finish_class`, so rolling back to it would keep the added column and drop only the resolution, leaving the ALTER half applied.
  - Add the probe as a case in `cbrd_28051_force_inline_inheritance.sql` of TC PR cubrid-testcases#4582.

## Resolved from attempt 4

**D-1** is resolved by option A, except for F-E1. Coordinator replays at `171a4991d1`:

| Clause | Result | Evidence |
|---|---|---|
| `ADD SUPERCLASS` on the class with the row, or on its superclass (the row in a subclass) | Rejected with -1397. No `pad` column added; the row updates. | [addsuper.out](replay/addsuper.out), [a5_paths.out](replay/a5_paths.out) case 1 |
| `ADD SUPERCLASS` that still fits (control, `BIT(64)`) | Accepted; the row updates | a5_paths case 2 |
| `INHERIT x OF`, `DROP SUPERCLASS` | Rejected; `x` keeps `BIT(8)` from the narrow superclass; the row updates | [inherit_resolution.out](replay/inherit_resolution.out) |
| `DROP TABLE` of a superclass | Rejected; the superclass stays; the row updates | [dropsuper_resolution.out](replay/dropsuper_resolution.out) |
| `DROP COLUMN`, `RENAME COLUMN` of the superclass column a subclass resolved | Rejected; the superclass keeps `x`; the row updates | a5_paths cases 3 and 4 |

## Safety facts

| Fact | Evidence |
|---|---|
| A dropped class is never checked, so ordinary DROPs still succeed | [a5_drop.out](replay/a5_drop.out): a plain FORCE_INLINE table with a 16100-byte row, a superclass and its subclass in one statement, a 3-way hash-partitioned FORCE_INLINE table, and a view all drop. `DROP TABLE IF EXISTS` on a missing table succeeds. A missing table without IF EXISTS still gets the parser's "Unknown class" error. Level 5. |
| A rejected multi-table DROP restores every table | a5_drop case 10: `DROP TABLE dm_other, dm_a` is rejected, all four tables remain, and `dm_other` keeps its row. Level 5. |
| A rejection rolls back only the DDL | [a5_txn.out](replay/a5_txn.out) (`--no-auto-commit`): an INSERT made before the rejected `ADD SUPERCLASS` survives the rollback to the savepoint and is committed. No superclass is added. A second rejection followed by `ROLLBACK` leaves no superclass. Level 5. |
| Reading `super.resolution_list` for any clause code is safe | `super` is a member of `PT_ALTER_INFO` outside the `alter_clause` union (`parse_tree.h`), and the existing code reads it for every code (L1397). Level 2. |
| `PT_DROP_RESOLUTION` excluded | The parser never produces it; only `parse_tree_cl.c` prints it. Level 2. |
| Memory | `min_sizes` is freed on every exit after it is filled: on a `dbt_finish_class` failure, after the check, and in both `do_drop` exits. Level 2. |
| No regression in the earlier behavior | `errcode`, `fc1_fc2`, `drop_unwind`, `drop_unwind2`, and the threshold differential at T=0 and T=16236 are byte-identical to attempt 4 with timing lines removed. Level 5. |
| No storage damage | `cubrid checkdb -S revdb6` exits 0 after all replays. Level 5. |

## Unverified risks

- **R-1 (low, source only).** `do_save_min_record_sizes` now fetches every class under the altered or dropped class with `AU_FETCH_READ` before the DDL locks them for update. Two concurrent DDLs on the same hierarchy could then both hold the read lock and both request the upgrade, which ends in a deadlock that aborts one of them. Before this commit, the second DDL may have waited instead. The consequence is availability only: the deadlock detector aborts one transaction, and no data is lost. Next check: two sessions, each running `ALTER TABLE <sibling> ADD SUPERCLASS …` against a shared subclass. Not required before merge.

## Ping-pong check (round 5)

| Round | Head | Result |
|---|---|---|
| 1 | `42671ec188` | F-C1 to F-C4 (P3), fixed |
| 2 | `37dd43c4cc` | F-D1 (P3), fixed |
| 3 | `7bcd434255` / `fe04a2e1a4` | Merge clean; no confirmed findings |
| 4 | `0b5698b5d8` | needs-decision D-1 (a human reviewer's scope request) |
| 5 | `171a4991d1` | D-1 resolved by option A; F-E1 (P2) found in the new code |

The rounds did not oscillate. D-1's scope question is settled: the author chose option A, which covers every widening clause. F-E1 is an implementation gap measured against that chosen scope and against the commit's own comment, so it needs no new design decision. The fix is one predicate, the savepoint it rolls back to, and one TC case.

## Coverage and verification

See [coverage.md](coverage.md). Every check ran at `171a4991d1`. The build was `ninja -k 0` with `JAVA_HOME=/usr/lib/jvm/java-17-openjdk`, then `cmake --install`, and it raised no warnings in the changed files. Two unit-test objects fail to compile: `test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp`. The cause is in `develop` (`heap_alloc_new_pages`, CBRD-27761) and was already documented in attempt 4.

| Check | Command | Result |
|---|---|---|
| D-1 replays | `csql -S -u dba revdb6 -i replay/{addsuper,inherit_resolution,dropsuper_resolution}.sql` | All rejected; the rows update |
| New paths and edge cases | `replay/a5_paths.sql`, `replay/a5_drop.sql`, `--no-auto-commit replay/a5_txn.sql` | As above; F-E1 reproduced |
| Regression replays | `replay/{errcode,fc1_fc2,drop_unwind}.sql`, `--no-auto-commit replay/drop_unwind2.sql` | Identical to attempt 4 |
| Threshold differential | `python3 -I replay/threshold_diff.py {t0,tm}`, default config and `CUBRID_CONF_FILE=replay/cubrid_tmax.conf` | Identical to attempt 4 |
| ctest | `ctest -R "oos_sql_\|oos_workspace"` | 33/33 passed |
| checkdb | `cubrid checkdb -S revdb6` | Exit 0 |

**Not run:** the TC SQL suite (TC PR cubrid-testcases#4582 adds `cbrd_28051_force_inline_inheritance.sql`, which has no `ADD … INHERIT` case), client/server mode, HA, page sizes other than 16K, a concurrent-DDL probe for R-1, and the full ctest suite.

## Non-blocking notes (carried over)

1. A DROP rejected by the subclass size check reports -1428 as "Cannot define class <subclass> …". The PR Remarks already state this.

## Budget accounting

- **Mode:** bounded (the default). No hard cap was enforced.
- **Agents:** none; the coordinator worked alone. The delta is one commit in one file pair. The coordinator traced each clause's path to the final `dbt_finish_class` and replayed each covered clause and each DROP edge case. A reviewer agent would have repeated that work. The remaining concurrency question (R-1) is low impact.
- **Work:** one incremental build and install, ten replay scripts (one run twice for two configurations), one ctest subset and one `checkdb`.
- **Usage:** no usage telemetry was available.

## Artifacts

- **Published with this report:** [coverage.md](coverage.md), [manifest.md](manifest.md), [handoff.md](handoff.md) and [replay/](replay/). The large generated threshold SQL files are left out; `threshold_diff.py` regenerates them.
- **Local run directory:** `~/.local/state/cubrid-code-review/runs/pr-8844-171a4991d1-a5/`.
