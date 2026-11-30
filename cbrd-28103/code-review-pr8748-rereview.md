# Code Re-review: `CUBRID/cubrid#8748` (`CBRD-28103`) at `849c516b56`

- **PR:** [CUBRID/cubrid#8748](https://github.com/CUBRID/cubrid/pull/8748): `[CBRD-28103] Keep a reference whose object compactdb fails to read, and count the object as failed`. Author `YeunjunLee`. 3 files, `+68/-14`.
- **Reviewed snapshot:**
  - `base` (`develop`, the PR's `baseRefOid`, which is also the merge base): `d8ba77aa36211b2315eb82c9906a3bed9a8c37aa`
  - `head`: `849c516b566eade3234cd8cc8f0b78f64b04e441`
  - Comparison: `git diff d8ba77aa36211b2315eb82c9906a3bed9a8c37aa 849c516b566eade3234cd8cc8f0b78f64b04e441`. Patch SHA-256 is `3a098dd67ffe364c029c6c9bffba2dcb76f449f39c69ce867b4f1a3052c28b31`.
  - Delta since the previous review: `8815efd22b..849c516b56`. That range is a develop merge (`ec07cd6fc8`) plus `849c516b56`. The code change in the PR files is `git diff ec07cd6fc8 849c516b56`: 2 files, `+8/-2`.
- **Previous review:** [code-review-pr8748.md](code-review-pr8748.md) at `8815efd22b`. It found `F1` (P2) and `F2` (P3) and requested changes.
- **JIRA:** [CBRD-28103](https://jira.cubrid.org/browse/CBRD-28103)
- **Review date:** 2026-11-30 (Asia/Seoul)

## Goal and verdict

This round checks whether `849c516b56` fixes the two findings from the previous review:

- `F1`: CS `compactdb_sr.c` did not call `er_clear()`, so one failed object made later objects fail in the same server call.
- `F2`: SA `compactdb` wrote an empty error message to the utility log.

It also checks whether the two new `er_clear()` calls swallow an error that should stop the run or the transaction.

- **Verdict:** `no-confirmed-findings` (no confirmed defect introduced or exposed by this PR).
- **Follow-up review required:** `no`.
- **F1:** resolved. With one injected `ER_IO_READ`/`S_ERROR`, `compactdb -C -d` now reports `Failed objects: 1, Modified objects: 199`, both with `-p 1` and with the default `-p`. At `8815efd22b` the same injection reported 3 failed objects with `-p 1`. The author's own control measured 3 with `-p 1` and 55 with the default `-p`.
- **F2:** resolved. SA `compactdb` exits 1, and `cubrid_utility.log` gets `FAILURE: Only 199 out of 200 objects processed successfully.` It no longer writes `No error message available.`
- **New er_clear() calls:** neither swallows an error that base used to act on. Both reviewers reached this result independently.
- **Remaining non-blocking item:** one pre-existing gap, `PRE7` (P3). The PR does not introduce it, and the PR's new `er_clear()` limits its effect. `PRE7` is reproduced below and recommended as an optional follow-up.

## Status of the previous findings

### `F1` (P2): resolved

- **Fix:** two `er_clear()` calls in `src/storage/compactdb_sr.c`:
  - [`process_value`, L120-123](https://github.com/CUBRID/cubrid/blob/849c516b566eade3234cd8cc8f0b78f64b04e441/src/storage/compactdb_sr.c#L119-L127): the referenced object does not exist.
  - [`process_class`, L455-460](https://github.com/CUBRID/cubrid/blob/849c516b566eade3234cd8cc8f0b78f64b04e441/src/storage/compactdb_sr.c#L455-L461): the code counts `object_processed < 0` as a failed object, then clears the error.
- **Replay (Level 5, `debug_gcc` build of `849c516b56`):**
  - Table: 200 rows of `CHAR(2000)`, each with a reference to a `DONT_REUSE_OID` class. A `VARCHAR(1000) DEFAULT repeat('T', 800)` column is added afterwards, so each conversion moves the record to another page.
  - Injection: gdb attached to `cub_server`. On the 2nd reference read in `process_value`, it sets `scan_code = S_ERROR` and `er_set (ER_ERROR_SEVERITY, …, ER_IO_READ, …)`, then detaches.

| Command | Result at `849c516b56` | Previous results for comparison |
|---|---|---|
| `cubrid compactdb -C -d -p 1 -v f1db dba.f1_t` | `Total 200, Failed 1, Modified 199`, `Old class representations preserved in catalog.`, exit 0 | At `8815efd22b`: `Failed 3, Modified 197` (previous review). Author's control: `Failed 3` |
| `cubrid compactdb -C -d -v f1db dba.f1_t` (default `-p`) | `Total 200, Failed 1, Modified 199`, representations preserved, exit 0 | Author's control (the two `er_clear()` calls removed): `Failed 55, Modified 145` |

  - After each run, the server was restarted (cold cache) and the rows were checked:
    - `select count(*), count(r), count(r.k), min(char_length(tag)) from f1_t` returned `200 200 200 800`.
    - `cubrid checkdb -C f1db` exited 0.
    - The reference that failed to read is kept, and every row stays readable.

### `F2` (P3): resolved

- **Fix:**
  - [`compactdb.c:154-158`](https://github.com/CUBRID/cubrid/blob/849c516b566eade3234cd8cc8f0b78f64b04e441/src/executables/compactdb.c#L152-L159) writes `db_error_string (3)` only when `er_errid () != NO_ERROR`.
  - [`compactdb.c:262-263`](https://github.com/CUBRID/cubrid/blob/849c516b566eade3234cd8cc8f0b78f64b04e441/src/executables/compactdb.c#L258-L264) logs the failed count.
- **Replay (Level 5):** `gdb -batch -x inject-sa.gdb --args $CUBRID/bin/cub_admin compactdb -S f1db dba.f1_t`. It is the same injection on the SA `process_value` (`compactdb.c:591`), and the server is stopped.
  - stdout: `Only 199 out of 200 objects processed successfully.`
  - The process exited with code 1.
  - `cubrid_utility.log`: `FAILURE: Only 199 out of 200 objects processed successfully.` There is no `No error message available.` line.
- The comment that ran past 120 columns at `compactdb.c:449` is also fixed.

## Safety facts and effects outside the diff

| Behaviour | Safety fact | Evidence |
|---|---|---|
| New `er_clear()` in CS `process_class` on `object_processed < 0` | CS per-object errors never reached the client in base or head. `process_class` returns `NO_ERROR` whatever happens to individual objects. `sboot_compact_db` calls `return_error_to_client` only when `xboot_compact_db` fails. The client commits after every call that returns `NO_ERROR` (`compactdb_cl.c` ~L505-530). So clearing the error changes no commit or abort decision. | Level 3, from both reviewers independently |
| Deadlock victim (`ER_LK_UNILATERALLY_ABORTED`) | The abort reason is kept in `tdes->tran_abort_reason` (`lock_manager.c` ~L2991), and `er_clear()` leaves it alone. `need_to_abort_tran` re-raises it on any later `return_error_to_client`. Base also committed in this case. | Level 2-3 |
| Interrupt (`ER_INTERRUPTED`) | `pgbuf_fix` consumes the interrupt flag (`logtb_is_interrupted (..., true, ...)`). No version stops the run on an interrupt raised inside `process_object`: base did not even count that object (`== -1` only). Head counts it and keeps going. | Level 3. Policy question Q1 below |
| New `er_clear()` in `process_value` for a missing reference | With `NULL_CHN` and a NULL recdes, `heap_get_visible_version` returns only `S_SUCCESS`, `S_ERROR`, `S_DOESNT_EXIST` or `S_SNAPSHOT_NOT_SATISFIED`. Every real read failure returns `S_ERROR` and takes the branch that keeps the reference. The cleared errors are only not-found diagnostics (`ER_HEAP_UNKNOWN_OBJECT`, `ER_HEAP_NODATA_NEWADDRESS`). | Level 3 |
| State reused by the next object | `desc_disk_to_attr_info` → `heap_attrinfo_clear_dbvalues` resets every attribute value before the next object. A failed `locator_attribute_info_force` clears the OOS insert publication state. | Level 2-3, and the 199 converted rows are readable (Level 5) |
| `COMPACTDB_REPR_KEEP` (-3) has the same value as `COMPACTDB_UNPROCESSED_CLASS` (-3) | They live in different arrays (`initial_last_repr_id[]` versus `total_objects[]`). Every client reader of `initial_last_repr` compares only against `COMPACTDB_REPR_DELETED`. `heap_get_class_repr_id` never returns -3. | Level 3 |
| Representation drop gate (`COMPACTDB_REPR_KEEP`, `big_objects[i] == 0`) | Unchanged since `8815efd22b`, where it was verified at Level 5. The catalog drop and the object updates are in the same user transaction. | `git diff 8815efd22b 849c516b56 -- src/storage/compactdb_sr.c src/base/server_interface.h` shows only the two `er_clear()` calls |
| HA | `er_clear()` touches only the thread's error context. Replication items come from `repl_log_insert` and `repl_add_update_lsa`, and they are flushed at commit regardless of `er_errid()`. | Level 3. Not applicable |

## Pre-existing items (not attributed to this PR)

### `PRE7` (P3, reproduced): a failure in `desc_disk_to_attr_info` still leaves a stale error, which fails one more object

- **Location:**
  - CS: [`compactdb_sr.c:467-470`](https://github.com/CUBRID/cubrid/blob/849c516b566eade3234cd8cc8f0b78f64b04e441/src/storage/compactdb_sr.c#L467-L470). This is the `else { (*failed_objects)++; }` branch after `desc_disk_to_attr_info (...) != NO_ERROR`. It does not call `er_clear()`.
  - SA: [`compactdb.c:454-457`](https://github.com/CUBRID/cubrid/blob/849c516b566eade3234cd8cc8f0b78f64b04e441/src/executables/compactdb.c#L454-L457). This is the same branch for a `desc_disk_to_obj` failure, which the previous report called `PRE5`. The PR body lists it under "Not in this PR".
- **Mechanism:** this is the same mechanism as `F1`. `heap_attrinfo_read_dbvalues` sets an error and the object is counted as failed, but the error stays set. A later object of the same call whose update moves its record fails in `pgbuf_ordered_fix ()` (`er_errid_if_has_error ()`) on that stale error. The cascade stops at the next `er_clear()`, which is the PR's new `er_clear()` on that failed object, or one for a missing reference.
- **Replay (Level 5, same table, CS `-C -d -p 1`):**
  - gdb sets `ER_IO_READ` on the 2nd object at `compactdb_sr.c:317`, then `return -1` from `desc_disk_to_attr_info`. Result: `Failed objects: 2, Modified objects: 198`.
  - Control: the same injection, but `er_clear ()` is called before `return -1`. Result: `Failed objects: 1, Modified objects: 199`.
  - After both runs, all 200 rows are readable, references and representations are kept, and `checkdb -C` exits 0.
- **Attribution:** pre-existing. At base, no branch cleared the error, so the cascade was longer. The PR's new `er_clear()` limits the spurious failure to one object per such error. The PR's stated property, that one failed object no longer makes later objects of the same call fail, holds only for failures raised inside `process_object`.
- **Impact:** a healthy object is reported as failed and is not converted in that run. No data is lost: the reference is kept and the old representations are kept. A rerun converts it.
- **Suggested change (optional, non-blocking):** call `er_clear ();` in the CS `else` branch above, and in the SA `desc_disk_to_obj` `else` branch.

### Others, unchanged since the previous report

- `PRE2`: SA Phase 2 still runs when `failed_objects != 0`.
- `PRE4`: double-acquired X lock.
- `PRE6`: `attr_info` is decoded from the snapshot.
- No sysop or savepoint around a per-object update. `locator_attribute_info_force` and `heap_update_*` have none. An update that fails after part of it was applied is counted as failed, and its partial work is committed with the call. This was the same at base and at `8815efd22b`. The new `er_clear()` reduces how often it happens, because the stale-error failures happened before the object's log records. This is a source-level observation (Level 2-3) and was not executed.

## Open questions (non-blocking)

- **Q1 (policy, pre-existing):** an `ER_INTERRUPTED` or a deadlock victim raised while one object is processed only fails that object. The call still returns `NO_ERROR` and commits. This is the same at base and at `8815efd22b`. Should compactdb instead stop the call when `er_errid ()` is `ER_INTERRUPTED` or `ER_LK_UNILATERALLY_ABORTED`, or when `tran_abort_reason` is set? It would return an error so that `return_error_to_client` rolls the call back. This could be a separate issue.

## Coverage and verification

Every changed path has an owner:

| Path / invariant | Owner | Result |
|---|---|---|
| `compactdb_sr.c` `process_value` `er_clear` | errors (primary), atomicity | Safe (Level 3). F1 replay Level 5 |
| `compactdb_sr.c` `process_class` `er_clear` (shared question) | errors and atomicity, independently | Both: no regression versus base or `8815efd22b`. Interrupt/abort is a pre-existing policy (Q1) |
| `compactdb_sr.c` `boot_compact_db` drop gate | coordinator | Unchanged since `8815efd22b` (Level 5 then) |
| `server_interface.h` `COMPACTDB_REPR_KEEP` | errors | No collision (Level 3) |
| `compactdb.c` utility log guard and failed-count log | errors, coordinator | F2 replay Level 5 |
| `compactdb.c` SA `process_value`/`process_set`/`process_object` | unchanged since `8815efd22b` (Level 5 then) | - |
| Atomicity of a failed update, HA | atomicity | Pre-existing, unchanged. HA not applicable |

Checks run (all on `849c516b566eade3234cd8cc8f0b78f64b04e441`, preset `debug_gcc`, per-worktree install prefix):

| Check | Result |
|---|---|
| `just configure-build-and-install` | exit 0 |
| `cubrid-static-check d8ba77aa36 849c516b56` | exit 0. New issues: 0 from cppcheck, clang-tidy, CPD and lizard. `boot_compact_db` CCN 35 → 39, under the flag threshold |
| F1 replay with `-p 1` and with the default `-p` (gdb `S_ERROR` injection) | `Failed 1, Modified 199` both times. Cold-restart readback and `checkdb -C` exit 0 |
| F2 replay (SA gdb injection on `cub_admin`) | exit 1. The utility log gets the failed count, with no empty error line |
| PRE7 replay with its control | `Failed 2` versus `Failed 1` (control). `checkdb -C` exit 0 |
| Utility log for an invalid class name (`cubrid compactdb -S f1db 'bad name!'`) | exit 255. `FAILURE: Invalid format for owner_name.class_name ...` is logged. The reviewer's candidate S2 (lost reason when `compactdb_start` fails without an error) was not reproduced by this input. It is cosmetic and dropped |

Harness incidents, not PR defects:

- In the first CS injection attempt, gdb could not call the variadic `er_set`. The server reached `ASSERT_ERROR_AND_SET` with no error set and aborted (debug assert). The harness was fixed by calling `er_set` through a function-pointer cast, the tables were recreated, and the attempt was rerun.
- One SA attempt followed the `addr2line` child process. The database was then checked with `checkdb -S` (exit 0) and recreated.

Not covered: release-mode build (no `-Werror` risk, since the delta adds only `er_clear ()` calls and one logging call); concurrent DML during compactdb; crash restart in the middle of a call (covered at Level 3 by the single-transaction argument).

Repro inputs:

```sql
create table f1_r (k int) dont_reuse_oid;
insert into f1_r select rownum from db_class a, db_class b limit 200;
create table f1_t (id int, pad char(2000), r f1_r);
insert into f1_t (id, pad, r) select k, 'x', f1_r from f1_r;
alter table f1_t add column tag varchar(1000) default repeat('T', 800);
```

```gdb
# attached to cub_server (CS) or run under cub_admin (SA, compactdb.c:591)
break compactdb_sr.c:114          # if (scan_code == S_ERROR) in process_value
commands
  silent
  set $hit = $hit + 1
  if $hit == 2
    set var scan_code = S_ERROR
    call ((void (*) (int, const char *, int, int, int, ...)) &er_set) (1, "gdb_inject", 1, -13, 2, 1, "injected")
    delete
    detach
    quit
  else
    continue
  end
end
# PRE7: break compactdb_sr.c:317 (desc_disk_to_attr_info), er_set the same way, then `return (int) -1`
```

## Unverified risks and dropped candidates

- `errors` reviewer: 2 candidates.
  - S1 is the same root cause as `PRE7` and was merged into it (reproduced).
  - S2 was dropped: not reproduced with an invalid class name, and the launcher still logs the failure.
  - 6 hypotheses were rejected with source disproof (H1-H6 in the reviewer report).
- `atomicity` reviewer: 5 items.
  - F1 is the same as `PRE7`.
  - F2 is the partial-update atomicity question, pre-existing and unchanged.
  - F3 is the interrupt/abort policy, now Q1.
  - F4 (HA) is not applicable.
  - F5 (drop gate) is unchanged and safe.
- No material unproven safety fact remains for the change itself.

## Budget accounting

- Mode: bounded, with no absolute budget given and no hard cap enforced. Overshoot was possible.
- Agents: 2 reviewers, with no retries.
  - `errors` (opus): about 49 tool calls, about 147k subagent tokens.
  - `atomicity` (sonnet): about 57 tool calls, about 210k subagent tokens.
  - Both overran their target of about 40 tool calls (the target was not enforced).
- Coordinator: one build, one static check, and 7 gdb replay runs. Coordinator token usage was not measured.
