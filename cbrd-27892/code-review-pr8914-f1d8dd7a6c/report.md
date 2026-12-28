# Code review: CUBRID/cubrid#8914 (CBRD-27892) re-review at `f1d8dd7a6ccd`

Goal: re-review engine PR [#8914](https://github.com/CUBRID/cubrid/pull/8914) ([CBRD-27892](http://jira.cubrid.org/browse/CBRD-27892), "Keep the file of a BFILE/CFILE in the column directory of its table so that a later DDL does not lose it", author `hornetmj`) at head `f1d8dd7a6ccd` after the prior `CHANGES_REQUESTED` review at [`3afbd7dbb4`](../code-review-pr8914-3afbd7d/report.md).

**Most consequential result:** The prior U1 use-after-free / lost-update risk in `obt_apply_assignments()` is **fixed** and verified at runtime on head `f1d8dd7a6ccd`. However, a **new confirmed P1 blocking defect (`F1`)** crashes `cub_server` (`SIGABRT` at `src/transaction/locator_sr.c:2929`) on a 6-line SQL statement whenever a client `UPDATE` moves a row across partitions on a `BFILE`/`CFILE` table that has an `AFTER UPDATE` trigger (even when the `BFILE`/`CFILE` column is `NULL`). The crash was reproduced against a `debug_gcc` `cub_server` build (`evidence/probe-cf1-cs.out`, `evidence/probe-cf1-coredump-excerpt.txt`), while an identical control table without a `BFILE`/`CFILE` column succeeded (`evidence/probe-cf1-control-cs.out`).

## Snapshot

| Item | Value |
|---|---|
| Repository / PR | `CUBRID/cubrid` #8914 (`develop` <- `CBRD-27892-lob-column-dir`) |
| Base = Merge base SHA | `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7` |
| Head SHA | `f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1` |
| Prior reviewed snapshot | base `bb59e59b4f2906847434e6340507b5b8185ca310` / head `3afbd7dbb4caca8eb44755a009ca82c2d128ca32` |
| Comparison command | `git diff 60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7 f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1` |
| Diff stats & SHA-256 | 20 files, +1076 / -88, patch SHA-256 `c97ebf060efdb411177bf30c10e6ba4a53653ce7e6d2d5ee61b305f9e10334f8` |
| Review date (KST) | `2026-12-28` |

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | **`changes-required`** |
| Confirmed findings | 1 (`P1`: 1) |
| Blocking count | `1` |
| Follow-up review required | **`yes`** — `F1` must be fixed before merge, followed by a focused delta re-review of `locator_cl.c`. |
| Formal GitHub review | **`REQUEST_CHANGES`** |

---

## Confirmed findings

### F1 (`P1`, Blocking). Partition-moving `LC_FLUSH_UPDATE_PRUNE` on a `BFILE`/`CFILE` class leaves a stale `X_LOCK` on the decached MOP, crashing `cub_server` (`SIGABRT`) on the next read fetch

- **Pinned locations & symbols:**
  - [`src/transaction/locator_cl.c:4932-4944`](https://github.com/CUBRID/cubrid/blob/f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1/src/transaction/locator_cl.c#L4932-L4944) (`locator_mflush`)
  - [`src/transaction/locator_cl.c:4298-4302`](https://github.com/CUBRID/cubrid/blob/f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1/src/transaction/locator_cl.c#L4298-L4302) (`locator_mflush_force`)
  - Crash site: [`src/transaction/locator_sr.c:2920-2929`](https://github.com/CUBRID/cubrid/blob/f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1/src/transaction/locator_sr.c#L2920-L2929) (`locator_fetch_object`)
- **Reachable preconditions & actors:** CS_MODE debug build (`cub_server` + `csql -C`, default `READ COMMITTED`, also RR/SERIALIZABLE). Any partitioned table with a `BFILE`/`CFILE` column (even `NULL`) and an `AFTER UPDATE` trigger referencing `obj.<col>` (or a `DEFERRED` trigger). (SA_MODE masks this because `lock_get_object_lock()` hardcodes `return X_LOCK;` under `#if !defined (SERVER_MODE)`.)
- **Violated invariant:** A decached workspace MOP (`mop->object == NULL`) must not keep `mop->lock != NULL_LOCK` unless the server actually holds a row lock on its current `(oid, class_oid)` or `S_LOCK`/`>= SIX_LOCK` on the class/root (`locator_sr.c:2919-2926`).
- **Root cause & failure sequence:**
  1. `UPDATE pt_cf1 SET id = 20 WHERE id = 1` runs via the client object template (`obt_edit_object` locks `(O_old, p0)` with `X_LOCK`; `p1` is not scanned or locked).
  2. After assigning `id = 20`, `obt_apply_assignments()` unpins `object` and calls `tr_after_object()` -> `eval_action()` -> `do_flush_before_trigger()` -> `locator_all_flush()` -> `locator_mflush()`.
  3. In `locator_mflush()`, `operation == LC_FLUSH_UPDATE_PRUNE` and `decache_lob = !WS_ISPINNED(mop) && locator_class_has_lobfile_attribute(...) == true`, so `ws_decache(mop)` clears `mop->object = NULL`. However, line 4939 only resets `ws_set_lock(mop, NULL_LOCK)` for `LC_IS_FLUSH_INSERT(operation)`, leaving `mop->lock == X_LOCK`.
  4. On the server, `locator_update_force()` acquires only `IX_LOCK` (`6 < SIX_LOCK`) on destination partition `p1`, and `locator_move_record()` inserts `O_new` in `p1` with **no row lock**. `locator_mflush_force()` (`locator_cl.c:4301`) calls `ws_update_oid_and_class(mop, &O_new, &p1)`, which preserves `mop->lock == X_LOCK`.
  5. Next, `eval_action()` evaluates `obj.id` (`AU_FETCH_READ` -> `locator_lock(..., NULL_LOCK, LC_FETCH_MVCC_VERSION)`). Seeing `mop->object == NULL` and `ws_get_lock(mop) == X_LOCK != NULL_LOCK`, `locator_lock()` (`locator_cl.c:674-678`) upgrades the request to `LC_FETCH_DIRTY_VERSION` with `NULL_LOCK`, tripping `assert(...)` in `locator_fetch_object()` (`locator_sr.c:2920-2929`) and crashing `cub_server` with `SIGABRT`.
- **How this PR introduces it:** Base (`60f8fbe6a6`) did not decache `mop` during `locator_all_flush()`, so `mop->object` stayed cached and `locator_can_skip_fetch_from_server()` skipped the server fetch. This PR adds `decache_lob` in `locator_mflush()` and clears `X_LOCK` only for `LC_IS_FLUSH_INSERT`, omitting `LC_FLUSH_UPDATE_PRUNE`.
- **Reproduction & coordinator replay (Evidence Level 5):**
  - SQL probe (`CS_MODE`, `csql -C -u dba testdb`):
    ```sql
    CREATE TABLE pt_cf1 (id INT PRIMARY KEY, b BFILE) PARTITION BY RANGE (id) (
      PARTITION p0 VALUES LESS THAN (10),
      PARTITION p1 VALUES LESS THAN MAXVALUE
    );
    CREATE TABLE log_cf1 (id INT);
    CREATE TRIGGER pt_cf1_au AFTER UPDATE ON pt_cf1 EXECUTE INSERT INTO log_cf1 VALUES (obj.id);
    INSERT INTO pt_cf1 VALUES (1, NULL);
    COMMIT;
    UPDATE pt_cf1 SET id = 20 WHERE id = 1;
    ```
  - **Actual observed output (`evidence/probe-cf1-cs.out`):** `ERROR: Server no longer responding.` on line 10 (`UPDATE pt_cf1 SET id = 20 WHERE id = 1;`); `cubrid server status` shows `testdb` stopped; `evidence/probe-cf1-coredump-excerpt.txt` shows `__assert_fail` at `locator_fetch_object` (`src/transaction/locator_sr.c:2929`) <- `xlocator_fetch` (`:2794`) <- `slocator_fetch` (`network_interface_sr.cpp:772`).
  - **Control run (`evidence/probe-cf1-control-cs.out`, exit 0):** Same 6-line SQL on a non-BFILE partitioned table `pt_nobfile (id INT PRIMARY KEY, x INT)` in the same `testdb` server succeeded (`1 row affected`, `ctrl_pt: (20, 100)`, `ctrl_log: (20)`).
- **Fix direction:** In `locator_mflush_force()` (`src/transaction/locator_cl.c:4298-4302`), call `ws_set_lock (mop_toid->mop, NULL_LOCK);` whenever `ws_update_oid_and_class()` moves the decached MOP to another partition (where the server inserted a new row without a row lock). Moving the `LC_IS_FLUSH_INSERT` lock reset from `locator_mflush()` to `locator_mflush_force()` after `ws_update_oid_and_class()` succeeds (when `mop->object == NULL`) also addresses the unverified `CF-2` risk on failed insert flushes in one unified place.

---

## Verification of prior review (`3afbd7d`) & delta commits (`3afbd7d..f1d8dd7a`)

| Item / Commit | Disposition at `f1d8dd7a6ccd` | Verification Evidence |
|---|---|---|
| **U1 (prior P1):** UAF / lost update in `obt_apply_assignments()` (`42e028a283`, `301f72bd73`) | **FIXED** (closed) | `evidence/probe-u1-sa.out` (exit 0, returns `(1,10,0,'a'),(2,10,1,'b')`), `evidence/probe-u1-gdb.out` (observed `mobj=0x555558c946a8 != obj_mobj=0x555558c94830, decached=0, cleaned=0` triggering re-fetch), `evidence/probe-u1-valgrind-check.txt` (0 invalid read/write hits). Class update (`mobj == NULL`) and nested templates cleared at Level 3. |
| **N1 (prior):** `LOB_TRANSIENT_DELETED` lost on partial rollback | **Resolved in base** (`#9105`) | Verified source in `transaction_transient.cpp` + runtime savepoint rollback (`evidence/probe-delta-sa.out`, exit 0). |
| **N3 (prior):** `AFTER UPDATE` archiving `old.b` (`083b5bc193`, `f2bf4cec1a`, `261a210ff7`) | **Resolved** (with P3 edge note `REC-1` for non-`ENOENT` stat errors) | Verified in `evidence/probe-delta-sa.out`: `old.b` archived in `t_arc` survives `DROP TABLE t_src`, and savepoint rollback preserves same-txn BFILE in `t_src2`. |
| **Mixed `BLOB`/`CLOB` + `BFILE`/`CFILE` row** (`0422005b2f`) | **Verified** | All 5 callers of `locator_resolve_internal_lob_dml_slots()` audited (Level 3, `reviewer-storage/report.md`); runtime `t_mix` (`CFILE` + `CLOB` in `BEFORE UPDATE` trigger) passed (`evidence/probe-delta-sa.out`). |
| **Older-version `ces_NNN` + `#9536` alignment** (`4288056c4e`–`f1d8dd7a6c`) | **Verified** (Level 3 source) | Traced across `heap_attrinfo_set_uninitialized`, `obt_apply_assignments` (`is_same_lob`), `xtx_change_state_of_locator`, `heap_relocate_workspace_lob_values`, and `heap_object_relocate_lobs` (`reviewer-recovery/report.md`, `reviewer-storage/report.md`). |
| **Partition `DROP` / `PROMOTE PARTITION` + `DROP TABLE`** | **Verified** | `evidence/probe-promote-sa.out` (exit 0): cross-partition row update survives `DROP PARTITION p0` and `PROMOTE PARTITION p1` + `DROP TABLE t_part`; `t_part__p__p1` places files under `6017_0_6016_0/ces_*`; `DROP TABLE t_part__p__p1` leaves 0 files in `lobfile/`. |
| **`es_posix.c` `ENOSYS` & `elo.c` OOM/error fixes** (`952dbf4de9`, `f2bf4cec1a`, `ae4df645a0`) | **Verified** (Level 3 source) | `ENOSYS` added to `link()` fallback; `er_errid()` and `es_delete_file(out_uri)` on `elo_copy` OOM/`lob_locator_add` failure fixed (`reviewer-systems/report.md`). |

---

## Non-blocking findings and notes (P3)

| ID | Source | Summary | Disposition |
|---|---|---|---|
| **CF-3** | Concurrency | ABA pointer reuse in `db_ws_alloc` (`hl_lea_alloc`) can match `object->object == mobj` in `obt_apply_assignments()` (`object_template.c:2647`) when `cleaned == false` (dirty row or updatable VIEW), skipping `au_fetch_instance_force(AU_FETCH_UPDATE)` and entering the assignment loop with `dirty == 0` and `lock == NULL_LOCK`. No UAF or lost update occurs (`mobj` is live and `ws_dirty` runs on success), but a mid-loop failure without a savepoint leaves a clean MOP mutated in cache. Adding `!WS_ISDIRTY (object)` to the check closes ABA completely. | **P3** (hardening) |
| **S1** | Storage | `xlocator_relocate_lobs()` (`locator_sr.c:17210`) reads all columns (`HEAP_READ_ATTRVALUE`), so `heap_attrinfo_plan_reused_oos_stubs()` skips stub reuse and `PROMOTE PARTITION` clones untouched internal `BLOB`/`CLOB` and ordinary OOS chains (supersedes prior N8). | **P3** (already measured, explained, and explicitly accepted in the PR Remarks; vacuum reclaims old chains) |
| **REC-1** | Recovery | `elo_file_is_missing()` (`elo.c:211-221`) treats every `es_get_file_size() < 0` failure (`EACCES`, `EIO`, OOM, RPC error) as missing and discards the error via `er_stack_pop()`, allowing `UPDATE t SET b1 = NULL, b2 = b1` under a trigger to commit a cross-column pointer when `b1` hits `EACCES`. | **P3** (already disclosed in PR Remarks; not a regression vs base `60f8fbe6a6`, which always kept `LOB_TRANSIENT_DELETED`) |
| **REC-2** | Recovery | `tx_lob_locator_clear()` rolls back moved files via in-place `es_rename_file()` (retains prior **N2** for pre-savepoint handle reused across table A rollback -> client-template table B, and leaks/stale-reads on non-rolled-back C API flush retry). | **P3** (retained N2 + non-SQL retry edge case) |
| **REC-3** | Recovery | Three hardening nits in `heap_relocate_workspace_lob_values()`: missing-file tolerance applies to any `LOB_PERMANENT_CREATED` (not only rebound `LOB_TRANSIENT_DELETED`), copies rebound external absolute paths (`heap_lob_path_relative == NULL`), and sets `*relocated = true` when a savepoint-rebound `ces_NNN` locator is kept unchanged. | **P3** |
| **S2** | Storage | Post-failure in-place rename inside `<owner_hfid>_<attr>/ces_NNN/` leaves non-rolled-back C API object locators stale until re-flush (`ENOENT` on `elo_read`). | **P3** |
| **N4–N7, N9, N10** | Prior review | Partition `attrid` assumption (N4), `xlocator_relocate_lobs` partition-OID check (N5), pinned nested-template stale locator (N6), PROMOTE RR/SERIALIZABLE `-1158` scope (N7, documented in PR), `HFID` init / unbounded `EEXIST` retry (N9), shared `lob-base-path` HA slave behavior (N10, documented). | **P3** (unchanged) |

---

## Unverified risks and dropped candidates

### Unverified source-level risk (non-blocking relative to F1, fixable together)
- **CF-2 / SYS-2 (`src/transaction/locator_cl.c:4939-4943`, `4340-4354`, `7017`):** `locator_mflush()` clears `ws_set_lock(mop, NULL_LOCK)` for `decache_lob && LC_IS_FLUSH_INSERT(operation)` *before* `locator_mflush_force()` calls `locator_force()`. If `locator_force()` fails while the object still holds a TEMP OID (`OID_ISTEMP == true`), `locator_mflush_force()` recovers the MOP via `locator_mflush_set_dirty()` without restoring `X_LOCK`. A subsequent write/read (`db_put`/`db_get`) bypasses `OID_ISTEMP` protection in `locator_can_skip_fetch_from_server()` (`crt_lock != NULL_LOCK`) and sends a TEMP OID to `locator_fetch()`.
  - **Coordinator probe result (`evidence/probe-cf2-v10.out`, `evidence/probe-cf2-cs-gdb.out`):** In `probe_cf2_v10_cs` (`dbt_create_object` + `dbt_put(b)` + `dbt_finish_object` followed by `chmod 000` before `db_commit_transaction()`), `commit1` failed `-1016` (`Permission denied`), **but** `SET_DIRTY` observed `is_temp=0` (`oid=0|6145|3`, `lock=9`) because the OID had already been updated before `SET_DIRTY`, so `db_put`/`db_get`/`commit2` succeeded. The condition where `locator_force()` fails *before* `obj->oid` becomes permanent (e.g., an earlier object in the batch failing or `ER_OUT_OF_VIRTUAL_MEMORY`/network error) was not triggered by this probe and remains an **unverified source-level risk** (Level 3). Moving `ws_set_lock(mop, NULL_LOCK)` into `locator_mflush_force()` after `ws_update_oid_and_class()` succeeds cleanly resolves both confirmed `F1` and `CF-2`.

### Dropped / disproved candidates
- **SYS-1 (ABA on `LC_FLUSH_INSERT` + subsequent `db_put` causing lost update on `REUSE_OID`):** **Disproved at source level.** `locator_cache_have_object()` (`src/transaction/locator_cl.c:3749`) checks `!WS_ISDIRTY (*mop_p)` and never overwrites a dirty MOP via `ws_cache()`.
- **Reviewer rejected hypotheses (cleared at source level):** Systems rejected 8 hypotheses (`reviewer-systems/report.md` §7), Storage rejected 8 (`reviewer-storage/report.md` §8), Concurrency rejected 7 (`reviewer-concurrency/report.md` §7), and Recovery rejected its cleared hypotheses (`reviewer-recovery/report.md` §7).

---

## Safety facts and effects outside the diff

| Behavior / Effect | Safety Fact | Owner | Level |
|---|---|---|---|
| Wire protocol & CS/SA parity | `NET_SERVER_LC_RELOCATE_LOBS` appended after `NET_SERVER_INTERNAL_LOB_READ` without shifting ordinals; `CHECK_DB_MODIFICATION \| IN_TRANSACTION`; CS & SA branches and CMake targets verified. | Systems | 4 (built & linked) |
| HA / Log Applier exclusion | Applier skipped symmetrically on client (`DB_CLIENT_TYPE_LOG_APPLIER`) and server (`LOG_CHECK_LOG_APPLIER`); PROMOTE sets `no_supplemental_log = true` and `do_statement` suppresses DDL data replication. | Systems | 3 |
| Non-replacing POSIX move | `link()`/`unlink()` with `EEXIST` retry, `ENOSYS`/`EPERM`/`ENOTSUP`/`EOPNOTSUPP`/`EMLINK` fallback, and `errno` preservation. | Systems, Recovery | 3 |
| `obt_apply_assignments()` class update & nested templates | `mobj != NULL && object->object != mobj` avoids class-update false refetch; outer object pinned across recursion; `locator_internal_flush_instance()` checks `inst_mop->object != NULL`. | Concurrency, Systems | 3 |
| `is_same_lob` & older-version `ces_NNN` | Self-assignment keeps `ces_NNN` path across commit/savepoint; cross-column/trigger-archive copies to target column directory. | Concurrency, Recovery, Storage | 3-4 |
| Mixed internal LOB + BFILE/CFILE | `locator_resolve_internal_lob_dml_slots()` relocates BFILEs once to root dir without double-copying untouched or relocated BFILEs via `LOB_FLAG_INCLUDE_LOBFILE`. | Storage | 4 (SA runtime `t_mix`) |

---

## Coverage and verification

See [coverage.md](coverage.md) for the per-file/per-invariant matrix and shared-challenge details.

| Check | Command / Source | Outcome & Artifact |
|---|---|---|
| Head `debug_gcc` build & install | `direnv exec . just configure-build-and-install` (`f1d8dd7a6ccd`) | **PASS** (exit 0, 4m30s) |
| Static analysis | `cubrid-static-check 60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7 f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1` | **Partial** (`evidence/static-check.md`, exit 1): 0 new cppcheck (base `heap_file.c` timed out at 180s; 18 head findings uncompared), 0 new clang-tidy, 0 PMD CPD duplicates, 6 lizard CCN increases. |
| GitHub CI at head `f1d8dd7a6ccd` | `gh pr checks 8914`, `cubrid-tc-health pr 8914 --head f1d8dd7a6ccd...`, `cubrid-tcc history ...cbrd_27892.sh` | **Reported** (`evidence/ci-status.txt`): build/medium/sql/sql_by_cci/lints PASS; `test_shell` failed on 3 flaky TCs (`likely_new=0`); `cbrd_27892.sh` PASS at `f8ddad258cb1`. |
| U1 replay (SA + GDB + Valgrind) | `csql -S`, `gdb -nx -batch`, `valgrind --tool=memcheck` on `probe_u1_v2.sql` | **PASS** (`evidence/probe-u1-sa.out`, `evidence/probe-u1-gdb.out`, `evidence/probe-u1-valgrind-check.txt`): `(1,10,0,'a'),(2,10,1,'b')`, 0 invalid reads/writes. |
| Delta & PROMOTE probes (SA) | `probe_delta_v3.sql`, `probe_paths2.sql` via `csql -S` | **PASS** (`evidence/probe-delta-sa.out`, `evidence/probe-promote-sa.out`): `t_mix` (`CFILE`+`CLOB`), `N3` archive + savepoint rollback + `DROP`, partition move + `DROP PARTITION` + `PROMOTE` + `DROP` -> 0 leaked files. |
| **F1 (`CF-1`) CS_MODE crash** | `probe_cf1_cs.sql` via `csql -C -u dba testdb` | **CRASH REPRODUCED (`SIGABRT`)** (`evidence/probe-cf1-cs.out`, `evidence/probe-cf1-coredump-excerpt.txt`): assertion at `locator_sr.c:2929`. |
| **F1 attribution control (CS_MODE)** | `probe_cf1_ctrl.sql` (non-BFILE table `pt_nobfile`) via `csql -C -u dba testdb` | **PASS** (`evidence/probe-cf1-control-cs.out`, exit 0): `(20, 100)`, `log: (20)`. |
| `CF-2` C API probe (SA & CS) | `probe_cf2_v10_{sa,cs}` + `gdb -nx -batch` | **Inconclusive for CF-2** (`evidence/probe-cf2-v10.out`, `evidence/probe-cf2-cs-gdb.out`): `SET_DIRTY` saw `is_temp=0, lock=9`; `commit2` succeeded. |

---

## Budget accounting

- **Mode:** Bounded (no explicit absolute ceiling supplied; no hard cap enforced by harness; overshoot possible).
- **Agents:** 4 specialist reviewers launched (`Concurrency`: `Gemini Neon (XHigh)`, `Recovery`: `Gemini Neon (XHigh)`, `Storage`: `Gemini Neon (High)`, `Systems`: `Gemini Hydrogen (High)` failed with generation error after 4 retries and was re-invoked with `Gemini Neon (High)`) plus coordinator build, static check, and runtime probes.
- **Measured tool calls per completed reviewer:** Concurrency: 133, Storage: 124, Systems: 91, Recovery: 88 (all within ~120–135 target range; exact token totals unavailable in this harness).

---

## Artifacts

- Local run directory: `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8914-f1d8dd7a6c`
- Coverage matrix: [coverage.md](coverage.md)
- Delta review handoff: [handoff.md](handoff.md)
- Specialist reports: [concurrency](reviewers/concurrency.md), [recovery](reviewers/recovery.md), [storage](reviewers/storage.md), [systems](reviewers/systems.md)
