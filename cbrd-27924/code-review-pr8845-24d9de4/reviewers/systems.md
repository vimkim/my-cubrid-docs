# Systems reviewer report: CUBRID PR #8845 (CBRD-27924), attempt 2 delta review

## Identity and scope

- Head: `git -C ~/gh/cb/CBRD-27924 rev-parse HEAD` returned `24d9de4fde4b58e5eb0412c5f9eea17adae2940a`. `git status --short` was empty before and after my work.
- Base `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`. Previous head `e6cea5272c`. `gh-pr-info` reports PR 8845, OPEN, `headRefName=CBRD-27924`, `baseRefName=develop`.
- Delta touches only `src/executables/compactdb.c` and `src/storage/compactdb_sr.c`. I read the two functions and `boot_sr.h` from the full patch.
- Source inspected:
  - `compactdb.c`: `compactdb_start`, `process_class`, `process_object`, `process_value`, `disk_update_instance`.
  - `compactdb_sr.c`: `process_value`, `boot_compact_rewrite_instance`.
  - `locator_sr.c`: `locator_attribute_info_force`, `locator_update_force`, `locator_check_foreign_key`.
  - `heap_file.c`: `heap_prepare_get_context`, `heap_init_get_context`, `heap_attrinfo_prepare_record`, layout, `heap_update_relocation`.
  - `heap_oos.cpp`: `heap_oos_begin_insert_publication`.
  - `oos_file.cpp`: sysop use.
  - `log_manager.c`: `log_sysop_start`, `log_sysop_abort`, `log_sysop_attach_to_outer`, `log_do_postpone`, `log_get_next_nested_top`, `log_append_postpone`, `log_rollback`.
  - `log_postpone_cache.cpp`.
  - `xtran_server_end_topop` and the `xlocator_force` row pattern.
  - `load_object.c` `desc_disk_to_obj`.
- Build log `coordinator/build.log`: `compactdb_sr.c` was compiled as CXX in both the `cubrid` and `cubridsa` targets (lines 35-37). There were no warnings, and the build completed. Only the install step failed (exit 75, environment busy).

## Verdict

- **Candidate findings: none.** F1, F2, F3 and F4 are fixed. The only change in what the fixes expose is that PE-1 still reproduces at this head.
- **Coverage: complete** for the six assigned items. **Budget:** about 75 minutes against the 30-minute target, over budget, because of the fault-injection probes.

## Safety facts per assignment item

### 1. F1: `not_check_fk = true`

**Safety fact:** the parameter disables only the FK check, which is read-only. Evidence level 3 from source, plus level 5 for the end-to-end run.

- `grep not_check_fk locator_sr.c`: the parameter is read at exactly one place, `locator_update_force` line 8046: `if (!not_check_fk && !locator_Dont_check_foreign_key)`.
- It is not passed to `locator_update_index` (call at 8001-8003), `heap_update_logical`, `locator_finalize_oos_record` or the unique-index flags. Index maintenance and unique checks are unaffected.
- `locator_check_foreign_key` (4219) only reads. It calls `xbtree_find_unique_fk_existence` and raises `ER_FK_INVALID`. The `new_record`, `is_cached` and `copyarea` outputs are unused by this caller.
- Can the rewrite change an FK key? Yes, but only to NULL.
  - An FK child column can be object/OID-typed. Probe `evidence/probe-fk-objcol.txt`: `create table pk1 (o rr primary key)` and `create table fk1 (o rr, foreign key (o) references pk1(o))` both succeed, with `rr` as `dont_reuse_oid`.
  - `process_value` can only turn a dangling OID into NULL (`OID_SET_NULL`, `compactdb_sr.c:~125`). A NULL single-column key and a multi-column key with a NULL both take the `has_null` branch and are never checked (`locator_sr.c:4281-4289`). So skipping the check only drops checks that pass trivially for the NULLed column.
  - Parent-key-change handling lives in `locator_update_index` (`!same_key` branch) and is not governed by this flag. It is unchanged from the old path.
- Side note, not new: the CS path (`compactdb_sr.c:267`) still passes `false`. This is the same F1 behavior for `-C`, as the prior report noted.
- F1 end-to-end replay is the coordinator's (`coordinator/replay-r1-a2.txt`). I did not rerun it.

### 2. F2: `class_failed_objects` snapshot

**Safety fact:** every increment of `failed_objects` lies between the snapshot and the drop decision, so another class's failures cannot leak in. Evidence level 3 for the source argument, level 5 for the run.

- Writers of `failed_objects` (grep): line 443 (`desc_disk_to_obj` failure, inside the fetch loop) and line 523 (`process_object`, `disk_update_instance == 0`). Both execute inside `process_class`, after the snapshot at line 372 and before the comparison at 465.
- The early returns do not reach the drop:
  - `class_ptr == NULL`.
  - `hfid->vfid.fileid == NULL_FILEID`, the no-heap case. It prints 0 instances and does not drop, as before.
  - `locator_flush_all_instances` failure.
- A class with a heap but zero rows has `failed_objects == class_failed_objects`, so the drop runs, as before.
- `process_class` has no `goto` and no recursion. `compactdb_start` still uses the global for the exit status and message (`total_objects - failed_objects`).
- Runtime probe `evidence/probe-f2.sh`, output `evidence/probe-f2.txt`.
  - `a1` is first and has 2 rows that are rejected: 17912-byte rewritten record against the 16236 maximum. `b1` is second and rewrites 3 rows.
  - `compactdb -S -v db dba.a1 dba.b1` ended with `Only 3 out of 5 objects processed successfully` and exit 1.
  - Catalog `#Repr` (`evidence/probe-f2-repr.txt`):

    | Class | Before | After |
    |---|---|---|
    | `dba.a1` | 3 | 3 (kept) |
    | `dba.b1` | 3 | 1 (dropped) |

  - So a failure in `a1` no longer blocks cleanup of `b1`. `checkdb -S` exit 0.

### 3. F3: `OID_SET_NULL (&ref_class_oid)`

**Safety fact:** `heap_prepare_get_context` fills the class output only when it is NULL. Evidence level 2 plus 3.

- `heap_file.c:7524-7528`: `if (context->class_oid_p != NULL && OID_ISNULL (context->class_oid_p) && heap_get_class_oid_from_page (...)`. `heap_init_get_context` stores only the pointer.
- The OID is initialized before every use: `heap_get_visible_version`, `is_class (ref_oid, &ref_class_oid)`, and the `CUBRID_DEBUG` printf.
- `scan_cache` is initialized by `heap_scancache_quick_start`. `return_value` and `scan_code` are initialized or assigned.
- I found no other uninitialized local in `process_value`, `process_set` or `boot_compact_rewrite_instance`.
- The compactdb.c `process_value` passes `NULL` for the class output, so it has no such state.

### 4. New includes and `SA_MODE`

**Safety fact:** `boot_compact_rewrite_instance` is wrapped in `#if defined (SA_MODE)` (`compactdb_sr.c:~503` to the `#endif /* SA_MODE */`). Both new calls, `log_sysop_*` and `heap_oos_begin_insert_publication`, are inside that function. Evidence level 2 plus level 4.

- The includes `log_manager.h` and `heap_oos.hpp` are unconditional. They compile cleanly in the server target (build log line 35). `heap_oos.hpp` has C++ linkage and `compactdb_sr.c` is built as CXX, so there is no linkage mismatch.
- `libcubridsa` linked, and the SA probes ran under a debug build. In debug builds `assert (tdes->is_allowed_sysop ())` in `log_sysop_start` and the `assert_release`s in `log_sysop_end_begin` did not fire.

### 5. Error-path contract

**Is an error always set after a failed `locator_attribute_info_force`? Yes for this caller.** Evidence level 3 plus level 5.

- `ASSERT_ERROR ()` is debug-only. It is sound here because `rec_descriptor != NULL`, so the early `return ER_FAILED` and `return ER_MVCC_NOT_SATISFIED_REEVALUATION` branches (before the main `switch`) are unreachable.
- Reachable failures all come from callees that set an error:
  - `heap_attrinfo_prepare_record` failure: `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE`, an OOS error, or `ER_OUT_OF_VIRTUAL_MEMORY`.
  - `locator_update_force`: its `goto error` sites assert or set an error.
- Residual: if some callee returned `S_ERROR` without an error, the debug assert fires. A release build would only print an empty `er_msg ()` and continue. I found no such path.

**The ignored return of `heap_oos_begin_insert_publication`.** Evidence level 3.

- It returns `S_ERROR` only when `LOG_FIND_TDES` is NULL, which is not reachable in SA.
- `locator_attribute_info_force` already calls it itself on every post-`switch` error (`locator_sr.c:10075`), so the caller's call is redundant but harmless.
- It clears `thread_p->oos_oids` and `tdes->oos_insert_lsa_queue`. Nothing in `log_sysop_abort` or `log_rollback` reads them. The queue is only pushed in `log_manager.c:2357` and `2687`, for replication, which is off in SA.

**Caller after the abort (`disk_update_instance`).**

- The error survives the sysop abort. Traced runs printed `Couldn't update object` followed by `oid: 0|4801|N, The constraint of the foreign key 'fk_injected' is invalid, due to value '42'.` The text came from the injected error and survived `log_rollback` (`probe-ep-E1-heapupd-hit2.txt`).
- `er_clear ()` and `return 0` are followed by `failed_objects++`. The next row proceeds normally, and the run commits.

**PE-1 still applies at this head, and the delta does not change it.** Evidence level 5. See "Pre-existing, observed again" below.

### 6. Regression elsewhere

- The delta only adds the includes, `OID_SET_NULL`, the sysop and `not_check_fk` change, and the per-class snapshot.
- The `boot_sr.h` declaration is unchanged by the delta and matches the definition.
- `heap_file.c` is untouched by the delta. The base-to-head `heap_file.c` asserts were reviewed in round 1.
- No new regression found.

## Shared challenge question

**Question:** when `locator_attribute_info_force` fails after writing something, does the sysop leave the row, its OOS chains and its index entries exactly as before? Does no postpone logged inside the aborted sysop run at commit? Is the sysop stack balanced on every error return?

**Answer: yes, on the paths I could drive.** Evidence level 5 for the injected paths. Level 3 for the rest.

### Method

I injected an error with `gdb -batch` on the first or n-th pass through a chosen line of `locator_update_force` for a class with an OOS column (`varchar(60000)`, rows of 40000 random characters, 3 chunks each), a PK and an index on an object column.

- Injection: break at `locator_sr.c:LINE`, `call er_set (…, -922, 2, "fk_injected", "42")`, `set var error_code = -922`. This forces a real error through the real `ASSERT_ERROR`, sysop abort and `er_clear` code in `boot_compact_rewrite_instance`.
- `LINE` is 7969 (after `locator_finalize_oos_record`, new chain written), 7978 (after `heap_update_logical`, heap row and reclaim postpone logged), or 8004 (after `locator_update_index`).
- Script `evidence/probe-ep.sh`. Metric: `show heap oos of o` gives live OOS chunk records `Oos_num_recs` and `Oos_recs_sumlen`. Before the run these are `9` and `120324`.

### Results

| Case | Injection | Rows 1 and 3 (committed) | Aborted row | OOS recs / sumlen after run 1 | checkdb |
|---|---|---|---|---|---|
| E1, hit 2 (middle) | 7978, row `4801\|2` | rewritten | old row intact | 9 / 120324 | 0 |
| E1, hit 1 and hit 3 | 7978 | rewritten (success rows) | old row intact | 9 / 120324 | 0 |
| E2, hit 2 | 7969 (OOS chain written, heap not) | rewritten | old row intact | 9 / 120324 | 0 |
| E3, hit 1, dangling ref | 8004 (index already updated) | rewritten | old row intact, index entry restored | 9 / 120324 | 0 |

- **Orphan chains and postponed reclaim.** With 9 records both before and after, row 1's and row 3's old chains were reclaimed by the commit postpone. The aborted row's new chain was undone, so there are no orphans. The aborted row's old chain was not reclaimed: its `substr(v, ...)` and `char_length(v)` reads match the original on all three offsets (`'8hzkkKrJ'`/`'UwmYkwnv'`/`'40uxYBg4'` for row 1, and so on). If its postpone had run, its data would be unreadable.
- **A second run rewrites the aborted row.** Run 2 ended with 9 records and checkdb 0.
- **Index entries.** In E3 the dangling key sits in `i_rf`. `diagdb -d 4` gave `Total Value Count: 2` before, 2 after the aborted run (the entry was deleted by the rewrite and restored by the abort), and 1 after a clean second run that nulls it. The control without injection ended at 1 after run 1.
- **Sysop stack.** Tracing at `compactdb_sr.c:600` for every row showed `sysop_level_before_start=-1`, and before abort or attach `=0`. So the stack returned to empty after every abort and attach, including rows that follow an abort (`probe-ep-E1-trace2-hit1.txt`, `probe-ep-E2-finalize-hit2.txt`, `probe-ep-E3-index-dangling-hit1.txt`). The F2 rejection path (`ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE`, nothing logged) also left the class processable and committable afterward.

### Source argument for why it works (level 3)

- `log_sysop_abort` rolls back to `LOG_TDES_LAST_SYSOP_PARENT_LSA` and appends a `LOG_SYSOP_END_ABORT` record with `lastparent_lsa`, chained through `tail_topresult_lsa` (`log_manager.c:4259-4312`).
- The aborted sysop's postpone slot is discarded at `log_sysop_end_final`. `log_do_postpone` starts at `posp_nxlsa`, which the aborted frame never sets.
- If a postpone from an earlier attached row precedes the abort, `log_get_next_nested_top` includes the abort record's `[lastparent, end]` range. `log_do_postpone` skips it, so a `LOG_POSTPONE` logged inside the aborted sysop does not run at commit.
- `log_rollback` ends with `m_log_postpone_cache.reset ()`, which empties the whole transaction's cache. That is only a performance side effect. `log_tran_do_postpone` falls back to the log-scan path when `posp_nxlsa` is not found in the cache (`log_postpone_cache::do_postpone` returns false). The E1 hit-2 run exercised exactly this "success, abort, success" order and the counts above were correct.

### Differences from the server `xlocator_force` pattern (not a defect in SA)

`xtran_server_end_topop` aborts with `log_sysop_abort_and_defer_wake` and `tx_lob_locator_clear`, and wraps in `er_stack_push`. The new code does none of these.

- No other transaction can wait on a stamp in SA.
- LOB copies only happen for `HEAP_WRITTEN_ATTRVALUE` values (`heap_file.c:14690`, `15345`). Here only OID and set values are marked written.
- The error text survives the abort, as shown above.

### Remaining unproven paths

- A nested sysop left open by a deeper failure (for example inside a B-tree structure operation) would have the `log_sysop_abort` here pop the wrong frame. I found no leaking path in the source. It would affect every statement and every `xlocator_force` caller equally.
- `log_sysop_start` is `void`. On `topops` OOM it returns without a push, and the later abort would assert in debug. This is a codebase-wide pattern and not specific to this PR.
- No crash and restart injection was run. Recovery of the aborted sysop is the Recovery reviewer's boundary. The abort record logs the undo with CLRs through the normal `log_rollback`, so I have no specific recovery concern.

## Pre-existing, observed again (not attributable to the delta)

- **PE-1 reproduces at this head.** Control with a deleted referenced object and 3 rows (`evidence/probe-ep-control-dangling.txt`): `Only 1 out of 3 objects processed successfully` and `compactdb exit=1`.
  - Trace `evidence/probe-ep-trace.txt`: `ROW oid=0|4801|2 errid_before=-48` then `DESC_DISK_TO_OBJ FAILED ... errid=-48`. The stale `ER_HEAP_UNKNOWN_OBJECT` comes from the client probe. A second run then processes all 3.
  - The PR's `er_clear ()` in `disk_update_instance` is new in the PR (the base has none), but it runs only after a failed rewrite. For a successful rewrite the stale error stays.
  - Incidental: when the row with the dangling ref is itself aborted, the `er_clear ()` removes the stale error and the next rows proceed (E3: 2 rows rewritten in run 1).
  - Cheap fix direction, if wanted: `er_clear ()` after the probe, or before `desc_disk_to_obj`.
- **Sticky `updated_flag`.** `get_desc_old` sets `obj->updated_flag = 1` (`load_object.c:891`), and nothing resets it between rows. `desc_obj` is created once per class (`make_desc_obj` in `process_class`). So after one old-representation row is read, every later row in that class is rewritten again. Traces confirm it: the aborted row and every row after it are rewritten in the next run (hit 1: 3 rows, hit 2: 2, hit 3: 1), even rows whose stored representation is already the last one (`stored_repr=2 last_repr=2`, `evidence/probe-ep-E1-trace3-hit1.txt`). This is harmless extra work, not data loss.

## Rejected hypotheses

- Rows after the aborted row lose their rewrite. Rejected: trace shows `stored_repr=2` for them in the next run, and OOS counts and data are consistent. The repeated "Updating object" is the sticky `updated_flag` above.
- A postpone logged inside the aborted sysop runs at commit. Rejected by the source argument and by E1/E2/E3 (9 records, readable data).
- An FK check skipped for a changed key could miss a violation. Rejected: the only possible key change is OID to NULL, which the check treats as no violation. Parent-key handling is a separate branch.
- `log_rollback`'s postpone-cache reset breaks commit postpones. Rejected: it only forces the log-scan fallback, which the E1 run exercised.

## Commands and results (raw output in the evidence directory)

All commands were run with `coordinator/env.sh` and these exports:
- `CUBRID_DATABASES=…/scratchpad/rv-systems/dbs`
- `CUBRID_TMP=/run/user/1000/rv8845/sys`

| Command | Exit | Output file |
|---|---|---|
| `probe-f2.sh <work>` (two classes, a1 rejected, b1 rewritten) | 0 (script); compactdb inside it exits 1 as expected | `probe-f2.txt`, `probe-f2-repr.txt` |
| `probe-ep.sh <work> <db> 0` (control, dangling ref, PE-1) | 0 | `probe-ep-control.txt`, `probe-ep-control-dangling.txt` |
| `NODEL=1 probe-ep.sh <work> <db> 0` (control, no dangling ref) | 0 | `probe-ep-control-nodel.txt` |
| `probe-ep.sh … 7978 {1,2,3}` | 0 | `probe-ep-E1-trace-hit1.txt`, `probe-ep-E1-heapupd-hit2.txt`, `probe-ep-E1-trace-hit3.txt` |
| `probe-ep.sh … 7969 2` | 0 | `probe-ep-E2-finalize-hit2.txt` |
| `probe-ep.sh … 8004 1` (dangling) | 0 | `probe-ep-E3-index-dangling-hit1.txt` |
| FK and PK on an object column | 0 | `probe-fk-objcol.txt` |

- gdb scripts are `gdb-extra-trace.txt`, `gdb-extra-trace2.txt`, `gdb-extra-trace3.txt` and `gdb-extra-flags.txt`. They set `follow-fork-mode child`, `debuginfod off`, `overload-resolution off`.
- `probe-ep-E1-heapupd-hit2.txt` has one failed first attempt in git history of my runs, where `call er_set` could not resolve. It was rerun with `set overload-resolution off`, and the final file is the successful run.
- One cosmetic gap: `evidence/probe-ep-flags-run4.txt` is empty. The shell expanded `$CUBRID` before `env.sh` set it. Its purpose was served by `probe-ep-E1-trace3-hit1.txt`.
- All evidence is in `~/.local/state/cubrid-code-review/runs/pr-8845-24d9de4fde-a2/reviewer-systems/evidence/`.
- Cleanup: every `rvsys*` database was removed with `cubrid deletedb` (13 databases, each exit 0). `databases.txt` holds only the header line. No `cub_master` or server was started. No leftover `rvsys` processes.

## Unverified risks and the next check

- **A real (not injected) failure.** An interrupt or disk full inside a B-tree structure modification during the index step. Next check: fault-inject at `btree_*` allocation with `FI_TEST`, or run under a tiny volume. I judge this low risk because it uses the same `xlocator_force` abort pattern.
- **Release build behavior** of `ASSERT_ERROR` removal (empty message only). Not run. A release build was not available.
- **SERVER_MODE.** `boot_compact_rewrite_instance` is not compiled there, so none of this applies.

## Coverage status

**Complete** for items 1 to 6 and the shared challenge. Level 5 evidence for F2, the error-path abort, the index restore and PE-1. Level 3 source arguments for F1, F3, the postpone skip and the error-contract details.

**Budget:** about 75 minutes of wall time, above the 30-minute target and the 20-minute checkpoint. The extra time went into building the OOS and index injection harness and tracing the sticky `updated_flag`. Subagents spawned: none. Tool calls: roughly 110.
