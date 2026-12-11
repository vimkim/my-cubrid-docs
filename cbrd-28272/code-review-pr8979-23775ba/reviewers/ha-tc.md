# HA + TC reviewer report: CUBRID/cubrid#8979 and cubrid-testcases-private-ex#5487

## 0. Identity, constraints, coverage

- Engine worktree `/home/vimkim/gh/cb/CBRD-28272`: `git rev-parse HEAD` = `23775ba7320f14ed19ed392706bca917ae04e34b`. Re-verified after the restart, status clean.
- TC worktree `/home/vimkim/gh/cb/CBRD-28272-pr-5487`: HEAD = `0e3d9ec3805aa8ed9c7431d6e11ca660e6e7a517`. Re-verified, status clean.
- Constraints observed after the restart: no build, no compile, no server, no database, no TC run. All evidence is source reading, the TC rulebook, CTP `init.sh`, and the existing CI artifacts the coordinator saved.
- Evidence level is 2-3 (pinned source plus path argument) unless stated. Nothing here is level 4 or 5.
- No evidence files were written. All raw facts are inline below with file:line.
- Coverage: HA = complete by source. TC = complete by static reading and rulebook, runtime unproven (see section 5).
- Budget: about 45 tool calls in total. The target was about 60, then about 40 after the restart.
- Verdict:
  - HA: no defect found. Every HA and log consumer I could trace handles the new undo-only plus redo-only pair correctly.
  - TC: no blocking defect. There is one unexecuted-revision risk (TC-1), one coverage-discrimination gap (TC-2) and several style nits.

## 1. HA (engine)

### 1.1 Assigned and inspected paths

- `src/query/serial.c`: `serial_update_serial_object` (:1722), `serial_repl_prepare` / `serial_repl_keeps_page` / `serial_repl_finish`, `serial_row_write_keep_value` (:2587), `serial_row_write_undo` (:2744), `serial_rv_undo_ddl_update` (:2997).
- `src/storage/heap_file.c`: `heap_update_relocation` (:30484), `heap_update_relocation_serial_keep_value` (:30894), `heap_update_home` serial branch (:31088-31096), `heap_update_logical` (:31863, merge site :32020, supplemental block ~:32047-32120), `check_supplemental_log` (:3399).
- `src/transaction/replication.c`: `repl_log_insert_serial_issue`, `repl_log_insert_serial_write_back`, `repl_add_update_lsa`, `repl_log_insert_internal`.
- `src/transaction/log_manager.c`: `log_append_redo_crumbs` (:2400-2404, the only place `repl_update_lsa` is set for `RVHF_UPDATE`), `log_append_repl_info_internal` (~:4860-4930), rollback dispatch (:7851), CDC readers (:12185, :12658).
- `src/transaction/log_applier.c`, `src/transaction/locator_sr.c` (applier force path ~:9380-9640), `src/transaction/log_writer.c`, `src/transaction/log_recovery.c` (:300), `src/transaction/recovery.c` (:936) and `recovery.h` (:212, :290), `src/transaction/flashback.c`.

### 1.2 Safety facts (item 1: replication of NEXT VALUE and cache write-back)

- **The repl item does not depend on the slot or page written.**
  - `serial_update_serial_object` (serial.c:1802-1823) calls `repl_log_insert_serial_issue` / `repl_log_insert_serial_write_back` with `serial_oidp`, the home OID.
  - That is `inst_oid` in `repl_log_insert_internal`. The serial key and RK digest are logged, and no slot or page identifier is stored.
  - The PR adds a separate `slotid` parameter, but `serial_oidp` is unchanged. `repl_add_update_lsa(serial_oidp)` matches on `OID_EQ(inst_oid)` (replication.c:246-285), so it still finds the item.
  - Level 3.
- **The repl item's `lsa` points at the redo record, not at the undo.**
  - `tdes->repl_update_lsa` is set only in `log_append_redo_crumbs` (log_manager.c:2400-2404) for `rcvindex` in {`RVHF_UPDATE`, `RVOVF_CHANGE_LINK`, `RVHF_UPDATE_NOTIFY_VACUUM`, `RVHF_INSERT_NEWHOME`}. The second site (:2731) is the same list.
  - `RVHF_SERIAL_DDL_UPDATE_UNDO` is not in that list.
  - For the NEXT VALUE write, `log_append_redo_recdes(RVHF_UPDATE)` (serial.c:1790) sets the LSA. It is a redo-only record, exactly as on a REC_HOME row before the PR.
  - So the applier reads a `LOG_REDO_DATA` record. `la_get_log_data` handles it (log_applier.c ~:4950-4990, the `LOG_REDO_DATA` arm), and this record type was already shipping for REC_HOME serial writes.
- **Applier acceptance of the relocated image.**
  - `la_apply_update_log` rejects only `REC_ASSIGN_ADDRESS` and `REC_RELOCATION` (log_applier.c:6355). The `REC_RELOCATION` fix-up at :5814 does not trigger, because the logged record is now the forward-slot `REC_NEWHOME` record, not a link.
  - The slave re-types the image itself: `heap_update_home` sets `recdes_p->type = REC_HOME` (heap_file.c:31059), and `heap_update_relocation` sets `REC_HOME` or `REC_NEWHOME` per branch (:30679 and the REC_NEWHOME branch). So a master-relocated image applied to a slave row that is not relocated cannot create a mistyped slot.
  - Level 2-3.
- **Slave write path into a relocated row, `serial_repl_apply` honored identically.**
  - The only consumer of `thread_p->serial_repl_apply` is `serial_row_write_keep_value` (serial.c:2609-2616).
  - The relocation path calls it through `heap_update_relocation_serial_keep_value` (heap_file.c:30894) with `forward_recdes` as the old row and the client or applier image as the new row. The REC_HOME site (heap_file.c:32020) passes `home_recdes` the same way. So `serial_repl_keeps_page` (FORWARD, WRITE_BACK and TAKE rules) runs on the row that is actually stored.
  - This is a behavior change for relocated rows on the slave. On base, `heap_update_relocation` ignored `serial_write` entirely, so the slave's keep-page rules did not apply to relocated rows. After the PR they do, which is the intended direction.
  - The helper resets `serial_write->merged = false` and `context->recdes_p = client_recdes` on every call, and `client_recdes_p` is captured at function entry (:30490). The second merge after `page_was_unfixed` (:30579) therefore starts from the client image and does not double-merge.
- **`serial_row_write_undo` returns early for the applier, so the applier logs a physical undo.**
  - `if (LOG_CHECK_LOG_APPLIER (thread_p)) return NO_ERROR;` is at serial.c:2758, before any `write->undo = true` (set at the end of the function).
  - `write->undo` is initialised false in `serial_row_write_begin`.
  - In the relocation in-place branch (heap_file.c:30796-30822), `serial_write->undo` is false for the applier. It therefore takes the `else` arm, `heap_log_update_physical(... &forward_recdes, context->recdes_p, RVHF_UPDATE)` (:30815), which is the physical undo+redo pair with the before-image in `forward_recdes`. It is not logged as `RVHF_SERIAL_DDL_UPDATE_UNDO`.
  - The same early return covers the `LOG_REPLICATION_STATEMENT` replay of a DDL by the applier client. There `serial_repl_apply` is NULL and the `serial_restart` rule applies, as for REC_HOME.
  - Level 3.

### 1.3 Item 2: supplemental log and CDC

- **`_db_serial` is never supplemental-logged by the heap path.**
  - `check_supplemental_log` (heap_file.c:3399-3410) returns true only if `!oid_is_system_class(classoid)`.
  - `oid_is_system_class` → `oid_is_cached_class_oid` (oid.c:358-371) scans `oid_Cache[ROOT..SIZE)`, and `OID_CACHE_SERIAL_CLASS_ID` is in that range (oid.h:193).
  - `_db_serial` is also MVCC-disabled (mvcc.c:641), so `is_mvcc_op` is false.
- **The supp LSAs are never written or consumed for `_db_serial`.**
  - `heap_update_logical` sets `context->do_supplemental_log = false` for system classes (heap_file.c ~:32047-32062).
  - The new `LSA_COPY(&context->supp_undo_lsa, &tdes->tail_lsa)` and `LSA_COPY(&context->supp_redo_lsa, &tdes->tail_lsa)` at heap_file.c:30822-30823 are inside `if (context->do_supplemental_log)`, so they never run for these rows.
  - `log_append_supplemental_lsa(... LOG_SUPPLEMENT_UPDATE ...)` (:32117-32120) is under the same flag.
- **So the concern you named does not arise.** The supp LSAs would both point at the redo-only record after two appends, but nothing reads them for `_db_serial`.
  - `heap_update_home` has the same shape for a non-NULL `serial_undo` (:31088-31112). It sets `supp_undo_lsa` to the tail after both appends and fills `supp_redo_lsa` only if NULL. The relocation branch is consistent with it, and it is equally unobservable for system classes.
- **User tables are not touched.** Their in-place forward branch still takes the `else` arm (`serial_write == NULL`), the physical `undoredo` as before.
- **CDC and flashback readers only follow supplemental records.**
  - The readers at log_manager.c:12185 and :12658 (`rcvindex == RVHF_UPDATE`) are reached through `LOG_SUPPLEMENT_*` LSAs.
  - flashback.c:557 asserts `oid_is_system_class(&classoid) == false` for what it processes.
- **The serial-specific supplemental record is unaffected.**
  - `log_append_supplemental_serial` (log_manager.c:5312) builds `SELECT SERIAL_NEXT_VALUE(name, n)` plus OIDs. It carries no LSA into the heap log.
  - It is called from serial.c:1252 and :1616, whose logic the PR does not change except for the new slot parameter.

### 1.4 Item 3: SERIAL_DDL_UNDO version 2

- **Who executes the undo.**
  - `RVHF_SERIAL_DDL_UPDATE_UNDO` is in `RCV_IS_LOGICAL_COMPENSATE_MANUAL` (recovery.h:283-290). It is executed only by the local engine, through `log_rollback_record` (log_manager.c:7851) and restart undo (log_recovery.c:300). The table entry is at recovery.c:936-941 (undo function present, redo function NULL).
  - The HA applier never runs master undo records.
    - It acts on `LOG_REPLICATION_DATA` and `LOG_REPLICATION_STATEMENT` (log_applier.c:7704-7705). The switch's `default` arm is `break` (:7858), so `LOG_UNDO_DATA` and `LOG_UNDOREDO_DATA` are ignored.
    - It reads the data record only through `repl->lsa`.
  - `log_writer.c` (log copy) has zero references to record types or `rcvindex`. It copies raw log pages.
  - The slave engine does not run recovery over the copied logs.
- **Rolling upgrade or downgrade.** I did not invent one; it is not a requirement. The only older-engine exposure is an old binary reading a log written by the new binary after an unclean stop, which is an unsupported downgrade.
- **The new binary reading old logs.** It is handled: the version check at the top of `serial_rv_undo_ddl_update` (:2997 onward) accepts 1 or 2, and `type` defaults to `REC_HOME` for v1.
  - `rec_type` reuses a padding byte after `new_cyclic`.
  - By field arithmetic, `repid` sits at offset 8 and the struct is 112 bytes, matching the `static_assert`. The `static_assert` and the compile are untested here. CI built debug and release successfully at this head (`gha-ci: build (debug)` and `build (release)` passed).
  - `serial_row_write_undo` zero-fills the header before use (`memset (&header, 0, ...)`), as before.
- **Verdict:** no HA or log-copy compatibility issue.

### 1.5 Cleared risks

| Risk | Evidence | Limit |
|---|---|---|
| Repl `lsa` points at the wrong record after the undo-only append | `repl_update_lsa` is set only by the `RVHF_UPDATE` redo append; the undo type is not in the list (log_manager.c:2400-2404) | Source only |
| Applier fails on a `REC_NEWHOME`-typed image | Rejected types are only ASSIGN_ADDRESS and RELOCATION (log_applier.c:6355); slave heap re-types the image | Source only; the same image shape already exists for ordinary relocated user rows |
| Relocation path skips the applier's keep-page rule | `serial_row_write_keep_value` is shared; the call site gives the correct old row | Source only |
| Applier logs a logical undo it cannot roll back | `serial_row_write_undo` early return (serial.c:2758) → physical branch (heap_file.c:30815) | Source only |
| CDC or supplemental LSA mismatch | `_db_serial` is a system class and the flag is off (see 1.3) | Source only |

### 1.6 Rejected hypotheses

- "Repl item uses the slot or page": no, it uses the home OID and key (above).
- "`la_get_next_update_log` scanning forward skips redo-only records":
  - It runs only when the target record is a `REC_ASSIGN_ADDRESS` or `REC_RELOCATION` `RVHF_UPDATE` (log_applier.c:5814).
  - The target here is the forward-slot `REC_NEWHOME` redo.
  - It is not triggered.
- "Stale first-merge state after re-merge":
  - A re-merge after `page_was_unfixed` can, in theory, leave `apply->kept` and `apply->page_cur` set from the first call. `serial_repl_finish` would then report a notification.
  - `pr_clone_value` of a numeric is inline, so there is no leak.
  - The notification is cosmetic only. Keep → take is not reachable, because concurrent NEXT VALUE only advances the page value. I do not file this as a candidate.

### 1.7 Candidate findings (HA)

None.

## 2. SQ2 answer (independent): does every consumer handle undo-only RVHF_SERIAL_DDL_UPDATE_UNDO + redo-only RVHF_UPDATE?

The pair is logged at heap_file.c:30809 (undo append) and :30810 (redo append). It is guarded by `serial_write != NULL && serial_write->undo`, so only a client write whose undo payload was built takes this path. The address is the forward page and slot: `LOG_DATA_ADDR address (&context->hfid.vfid, forward page, forward_oid.slotid)`.

| Consumer | file:line | Verdict |
|---|---|---|
| Transaction rollback (full) | log_manager.c:7851 → `serial_rv_undo_ddl_update` (serial.c:2997); the redo-only record is skipped in the undo walk | OK by source. It uses `rcv->pgptr` / `rcv->offset` (the forward page and slot), reads `type` from the v2 payload, and appends a CLR as `RVHF_UPDATE` with a type prefix (serial.c:3088). Recovery reviewer owns the CLR and idempotence detail |
| Savepoint rollback | same dispatch as above (`log_rollback_record`) | OK by source. It uses the same undo function; I did not read the savepoint driver separately |
| Restart undo (loser) | log_recovery.c:300, `in_redo` false after redo completes | OK by source. It uses the same function. The crash window between the undo append and the page write is handled by the function's own "page still holds the replaced row" test, as for REC_HOME. Recovery reviewer owns it |
| Restart redo | redo-only `RVHF_UPDATE` is a standard payload (type + row); undo-only has redofun NULL (recovery.c:936-941) | OK by source. The undo-only record is skipped in redo. The redo payload shape is unchanged from the old `undoredo` pair |
| CDC / supplemental (`supp_undo_lsa`, `supp_redo_lsa`) | heap_file.c:3399-3410, ~:32047-32062, :30822-30823, :32117-32120 | Not applicable. `_db_serial` is never supplemental-logged; the LSAs are set only under `do_supplemental_log`, which is false here |
| Flashback | flashback.c:557 (asserts non-system class); log_manager.c:12185 and :12658 readers are reached via supplemental records | Not applicable, same reason |
| HA log applier | log_applier.c:7704-7705, :7858 (default `break`), :6355, `la_get_log_data` `LOG_REDO_DATA` arm; `repl_update_lsa` at log_manager.c:2400-2404 | OK by source. The repl `lsa` points at the redo-only record, the same shape as REC_HOME NEXT VALUE. Master undo records are never read |
| Log copy | log_writer.c (0 record-type references) | OK. Raw page copy |

## 3. Candidate findings (TC), using the candidate record

**TC-1: the head TC's relocation counter has never been executed in CI (unproven, medium-low).**
- **Location:** `shell/_06_issues/_26_2h/cbrd_28272/cases/cbrd_28272.sh`, function `relocated_slots` (about line 52), introduced by commit `0e3d9ec380`.
- **Evidence for the gap:**
  - TCC (coordinator `tcc-cbrd_28272.txt`) shows `cbrd_28272.sh` PASS in run 47518465791, shell shard 36, `linux_shell_64bit_optdebug`, at engine `23775ba7320f` and TC revision `bef0d9a954c5`.
  - The coordinator's `tc-delta-ci-to-head.patch` shows the only difference between that TC revision and head is `relocated_slots`. It moved from `show heap header` plus per-page `show slotted page slots | grep -c RELOCATION` to `show heap capacity of _db_serial | awk -F': ' '/Num_relocated_recs/ {print $2}'`.
  - So everything except checks 1 and 2's relocation counts has a CI pass. Those two use the new, unrun counter.
- **Static support for correctness:**
  - `Num_relocated_recs` is a real column (parser/show_meta.c:347).
  - It counts `REC_RELOCATION` records (heap_file.c:10583).
  - The `-l` output format and the `awk -F': '` split is the same idiom the old `Header_page_id` parse used, and the `sed` parse of `<00001> name: value` passed in CI.
  - The counter also skips bestspace and map pages by construction.
- **Not proven:** that the line prints `Num_relocated_recs: 2` in this exact shape, and that the value is 2 at this setup. The TC PR body table says check 1 uses this counter and reports `6 OK` on debug, release and optdebug, but it does not state which TC revision those runs used.
- **Evidence level:** 2. See the deferred probe P1.
- **Fix direction:** none needed if P1 passes; otherwise adjust the parse.

**TC-2: the new in-place forward path has no discriminating TC (coverage, low).**
- Check 2 (ALTER SERIAL, savepoint, full rollback, then commit) is a regression guard, not a discriminator.
  - The TC PR body states that check 2 also passes on `04a3d1d84` and that base checks 1-2 are OK.
  - Its verdict asserts the committed and rolled-back comment and that relocated slots stay 2. That count is also satisfied by the "new forward record" branch (heap_file.c ~:30650), not only by the in-place branch at :30796-30822.
  - The TC does not assert that `RVHF_SERIAL_DDL_UPDATE_UNDO` was logged, or that the undo ran with v2 payload on the forward slot.
- The merge path (`serial_write->merged == true`, plus the re-merge after `page_was_unfixed`) is also unexercised. No `NEXT VALUE` is issued between the ALTER's client read and its write.
  - The PR body states why this was left out: it needs two ordered sessions, and it stays in the engine script `cbrd28272-c7.sh`. That meets the rulebook's "write why you leave a scenario out" (test-perspectives.md:7).
- The `fits_in_home` condition makes the in-place branch likely but not asserted. Home has no room before the drops (the home page already could not hold the 1000-character row, which is why the setup relocated it), and the forward page holds a same-size row. This is by construction, not by a verdict.
- **Fix direction (optional):** after check 2, dump the log with `cubrid diagdb -d3 $db` and grep for the undo record on a forward page, or add a two-session overlap (FIFO or coprocess) for the merge case.
- **Evidence level:** 2 (source plus the author's statement). Probe P3 is the cheapest decisive check.

## 4. TC review against the rulebook and correctness

### 4.1 Rulebook (read by me: AGENTS.md, shell/AGENTS.md, test-perspectives.md, writing-rules.md)

The coordinator's checker skipped this TC (shell rules not implemented), so this is my own comparison.

Passing:
- **Placement:** `shell/_06_issues/_26_2h/cbrd_28272/cases/cbrd_28272.sh`. The directory and script share the name `cbrd_28272`, and `_26_2h` is the correct half-year for a TC written in December 2026.
  - This assumes the Jira type is Correct Error. I did not query Jira; if the type is not Correct Error the TC belongs in a code-name directory instead (writing-rules.md:13-15).
- **Header:**
  - Line 1 is `#!/bin/bash`.
  - Line 2 is `:<<'DESCRIPTION'` with `Issue: CBRD-28272` and `Test:`, plus `Setup:` and `Checks:` sections.
  - `. $init_path/init.sh` and `init test` follow immediately.
  - No heredocs elsewhere, no Windows branch, no `exit` at the normal end, ends with `finish`.
- **Environment:**
  - It uses `cubrid_createdb` with `--db-volume-size=20M --log-volume-size=20M`, plus `--db-page-size=4K --log-page-size=4K`.
  - It removes a leftover `$db` before creating the database.
  - It creates and removes its files in `cases/` and uses no absolute paths.
  - `cubrid_createdb` (init.sh:1614-1623) appends `$CUBRID_CHARSET` for versions 9.2 and later.
- **Verdicts:** each check ends in `write_ok` or `write_nok` with a message or a file. Counts use `-eq`. Command substitutions are held in variables.
- **Abort path:** `abort_test` is `write_nok "$1"; cleanup; finish; exit 1`, the exact form of writing-rules.md:125.
- **`write_nok` argument:** `write_nok` accepts a file name (init.sh:602-624). The branches are empty, `[ -f "$1" ]` (writes `NOK` then `cat`s the file) and otherwise a message. So `write_nok createdb.log`, `write_nok start.log`, `write_nok query.log` and `write_nok checkdb.log` all work, as do the message calls in `abort_test`.
- **`change_db_parameter "auto_restart_server=no"`:**
  - The parameter is valid (system_parameter.c:333).
  - It is restored at `finish`. `finish` (init.sh:1684-1695) calls `delete_ini`, which copies `cubrid.conf.org` back, and `restore_all_conf`.
  - The `.org` copy is made by the first `change_db_parameter` call.
  - The use matches writing-rules.md:117, since a debug base server stops on an assert and auto-restart could mask it.
- **Server stop on every abort path:** `abort_test` runs `cleanup`, which runs `cubrid server stop` under `timeout 60`, then `cubrid deletedb`, then `rm -rf $db`, then `rm -f *.log *.sql csql.err cubrid_failure_*.txt`. A leftover server is also killed by `finish`'s `cubrid service stop` and `pkill cub`.
  - The abort after createdb failure calls `deletedb` on a possibly absent database. That is harmless.
- **Cleanup order at normal end:** stop server → deletedb → remove files → `finish`. This follows writing-rules.md:159.
- **Timeouts:** `timeout 60` and `timeout 120` on stops. `cubrid server start` has no timeout, which is acceptable under the 1200 s CI cap.
- **Do-not-run constraint:** respected.

### 4.2 Does each check exercise the bug path?

| Check | Bug path | Detail |
|---|---|---|
| 1 | Precondition | `Num_relocated_recs == 2`, an `-eq` count with the abort path on mismatch. Relocation is real: heap_file.c:10583 counts `REC_RELOCATION`. See TC-1 for the unrun counter |
| 2 | Regression guard of the new ALTER path | See TC-2 |
| 3 | Yes, on debug; on release only when room exists | The NEXT VALUE of a relocated no-cache serial. On a debug base it stops on an assert, so the values are empty and the check NOKs. On a release base with room it can return 1 and 2, so checks 5 and 6 catch the loss. With no room it fails with -1082, which is not checked. The TC PR body claims base debug and release: checks 3-6 NOK and the second `s29` NEXT VALUE fails, `db_serial` count 69 on debug. This is the author's claim and I could not verify it. P2 asks for confirmation |
| 4 | Yes | The cache write-back, through the shutdown flush of `serial_store_cur_val_of_serial` on a relocated row. `1 2 3` then restart → `4` distinguishes a successful write-back from `11`. The PR body reports it NOK when only the write-back is reverted |
| 5 | Yes | `select count(*) from db_serial` = 70 detects a heap scan that loses rows. This assumes the fresh database has no other serials; CI passed it at the earlier TC revision |
| 6 | Yes | `checkdb -S` exit status. It also uses a log and `write_nok checkdb.log` |

`show heap capacity` does count what the TC needs (see TC-1).

### 4.3 Determinism

- **Random comments.** `head -c 3000 /dev/urandom | base64 -w0 | tr -dc 'A-Za-z0-9' | head -c 1000` always yields 1000 characters (about 3875 alnum characters are available). Row size varies at most by a few bytes through LZ4, against a margin of hundreds of bytes. This is not a flakiness source, but a failing run does not log the comment text (a nit, below).
- **Placement dependence.**
  - Check 2 relies on the home page having no room before the drops, true by construction: the page could not hold the 1000-character row at setup.
  - After the drops, home-page room matters only for base discrimination, not for passing on a fixed build. A fixed build writes the forward slot regardless of home room.
  - Whether `s31..s40` share the home page of `s29` and `s30` is not asserted. If they do not, base fails with -1082 instead of corrupting, which is still a check 3 NOK but a different failure mode. This is not a reliability problem.
  - The TC PR body's base runs suggest the corrupting mode occurs. P4 asks to confirm.
- **`vacuumdb -S` frees no home room for `_db_serial`.**
  - `_db_serial` is MVCC-disabled (mvcc.c:631-643), so its drops are physical and the room comes from the drops themselves.
  - The vacuumdb step is harmless but the description's "and a vacuum" wording is slightly misleading. I did not read the non-MVCC delete path, so this is a likely nit, not a proven one.

### 4.4 `query_value` parsing

- `sed -nE 's/^<00001> [^:]+: *//p'` takes the first (only) row of a `-l` result. The names used are `count(*)` and `s29.next_value`, neither of which contains a colon. CI passed checks 3-5 with it.
- It cannot distinguish a dead server from an empty value, but every such case NOKs at its own check.

### 4.5 Style nits (not defects)

1. **Verdict numbering drift.** On a failure the TC can emit two `write_nok` calls for one check.
   - Check 2, 3 and 4 do `write_nok "<message>"` then `write_nok query.log`.
   - `restart_server || write_nok restart.log` then check 4's own verdict adds a third.
   - `write_nok` increments `case_no` each call (init.sh:602-624), so later verdicts shift from 1-6. A single `write_nok query.log` or one combined message would keep the numbering aligned with the six listed checks.
2. **`cubrid deletedb $db` without `< /dev/null`.** writing-rules.md:115 asks for `/dev/null` stdin on `deletedb`, although the rulebook's own examples at :153 and :159 use it bare. Low.
3. **Broad `rm -f *.log *.sql`.** It deletes any committed `.sql` or `.log` in `cases/`. There are none now (only the `.sh`), so it is safe today. Use explicit names instead.
4. **The random comments are not logged on failure.** Printing a short digest, or using a seeded pseudo-random source, would make a NOK replayable.
5. **Check 2's description** says "rolled back after a savepoint". The statement is `savepoint sp1; rollback;`, which is a full rollback that includes the change flushed at the savepoint, not `rollback to savepoint`. The wording is fine, but it is a transaction rollback, not a savepoint rollback. The savepoint-rollback consumer of the new undo is therefore not exercised.

## 5. Requested coordinator probes (deferred)

Per instruction, no runtime in this round. These are what I would still want, in priority order.

- **P1 (decides TC-1).**
  - Run the head TC (`0e3d9ec3`) once on the debug head build (23775ba7).
  - Expect six OK lines, with `cbrd_28272-1` fed by `show heap capacity of _db_serial` printing `<0000N> Num_relocated_recs: 2`.
  - Failure shape: empty or non-2 counter at check 1 → `abort_test`.
- **P2 (base discrimination).**
  - Run the same TC on the base build, `7c02f03bc`, debug and release.
  - Expect checks 1-2 OK and checks 3-6 NOK, and a debug core for the first NEXT VALUE or the restart. This confirms the author's table in the TC PR body.
- **P3 (TC-2, bug-path evidence).**
  - After check 2's commit on the head debug build, run `cubrid diagdb -d3 db28272` (or the environment's log dump) and grep for `RVHF_SERIAL_DDL_UPDATE_UNDO` followed by a `LOG_REDO_DATA` `RVHF_UPDATE` on the forward page and slot.
  - Expected: one pair per ALTER. Absent: the in-place branch was not taken and check 2 degenerates to the new-forward-record branch.
- **P4 (home room after drops).**
  - Before the first `s29` NEXT VALUE, run `show slotted page header` (or the free-space equivalent) on the home page of `s29`. Expected: free space at least the size of the relocated row.
  - Otherwise base takes the -1082 mode, not the corrupting mode.
- **P5 (optional HA).**
  - On a 2-node HA pair, relocate `_db_serial` rows on the master only, run NEXT VALUE and a cache write-back, and compare `current_val` on the slave.
  - Source says correct (section 1). This is a belt-and-braces runtime check.

## 6. Existing CI evidence

I used the coordinator files `ci-status.txt`, `tcc-cbrd_28272.txt`, `tc-health.txt` and `tc-delta-ci-to-head.patch`, plus `gh run view` and `gh pr checks 8979`.

- Engine PR head = `23775ba7320f` (4 commits, confirmed with `gh pr view`).
- Run 47518465791 at that head:
  - `gha-ci: build (debug)` and `build (release)` passed.
  - `test_medium` passed.
  - `test_sql`, `test_sql_by_cci` (shard 03 each) and `test_shell` (shard 46) are red.
- `tc-health.txt` attributes the failures to `cbrd_28239` (sql, repeated across PRs) and `cbrd_27099` (shell, flaky). I did not independently map these to the failed shards.
- `cbrd_28272.sh` PASS in shell shard 36 (optdebug) at TC revision `bef0d9a954c5` (see TC-1).
- `Check TC PRs` is red, as expected while the TC PRs stay open.
- Style, license, memory-monitor and cppcheck jobs passed on this head (run 47511436691).

## 7. Final status

- **HA:** not affected apart from the two intended behavior changes. The relocation path now follows the same applier rules as REC_HOME (improvement). The replication item and its LSA are unchanged in shape. No candidate defects.
- **TC:** correct and rulebook-conformant by reading, with one unrun-revision item (TC-1), one coverage-discrimination gap (TC-2), and the style nits in 4.5.
- **Coverage:** HA complete (source); TC complete (static), runtime items deferred as P1-P5.