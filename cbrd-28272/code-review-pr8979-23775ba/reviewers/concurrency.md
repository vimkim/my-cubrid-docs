# Concurrency reviewer report: CUBRID/cubrid#8979 (CBRD-28272) at 23775ba7

## Pinned identity
- I checked HEAD twice: `git -C /home/vimkim/gh/cb/CBRD-28272 rev-parse HEAD` returned 23775ba7320f14ed19ed392706bca917ae04e34b at the start and again after the 20:20 host restart. The worktree is clean.
- Comparison: base 7c02f03bcbb62165edde8970b5f4dce16ea41f6a against head 23775ba7. I read engine.patch in full and checked the base behaviour with `git show 7c02f03bc:src/storage/heap_file.c`.
- Evidence file with the cited source lines and a timestamp: `/home/vimkim/.local/state/cubrid-review-flow/runs/pr-8979-23775ba7/reviewer-concurrency/source-refs.txt`.
- Constraints followed: no build, no runtime, source and static evidence only, as the coordinator directed after the restart.

## Coverage: complete for items 1–4 and SQ1 (source-only, evidence level 2–3)

## Paths inspected (head line numbers)
**src/query/serial.c**
- `serial_store_cur_val_of_serial`: 1116–1277. `heap_attrinfo_start` at 1144, `heap_get_last_version` at 1158, `heap_attrinfo_read_dbvalues` at 1174, `lock_get_object_lock` at 1209, `serial_row_target` at 1223, `heap_clean_get_context` at 1260 and 1274.
- `xserial_get_next_value_internal`: 1378–1675. `heap_attrinfo_start` at 1411, `heap_get_last_version` at 1423, `heap_attrinfo_read_dbvalues` at 1439, `serial_row_target` at 1587, `heap_clean_get_context` at 1627, `serial_cache_claim_entry` at 1646 (after the pages are released), error-path clean at 1671.
- `serial_row_target`: 1688.
- `serial_update_serial_object`: 1723–1844. `lock_get_object_lock` at 1744, `log_sysop_start` at 1757, transform keep_form at 1772, space check at 1784, redo log at 1790, `spage_update` at 1793, `repl_log_insert_serial_issue` at 1817.
- Also read: `serial_get_attrid` (3152; reads a read-only array), `serial_row_write_begin` / `serial_row_write_keep_value` (2547 / 2587), `serial_rv_undo_ddl_update`, and the `xserial_get_next_value` caller (575–620).

**src/storage/heap_file.c**
- `heap_prepare_get_context`: 7853–8070. Retry at 7938–7955, BIGONE at 7981.
- `heap_get_record_data_when_all_ready`: 8175. REC_RELOCATION is always COPY (8193).
- `heap_get_last_version`: 34214. `heap_prepare_object_page`: 34277. `heap_clean_get_context`: 34325. `heap_init_get_context`: 34365 (latch mode W at 34403).
- `heap_scancache_quick_start_modify_with_class_oid`: 27665 (`page_latch` = WRITE at 27672).
- `heap_fix_header_page` / `heap_fix_forward_page`: 27904 / 27955.
- `heap_insert_newhome`: 28843.
- `heap_update_relocation`: 30484–30880. Forward fix at 30521, merge at 30540, header fix at 30559, re-read and re-merge at 30566–30592, newhome at 30653, in-place branch 30792–30855.
- `heap_update_relocation_serial_keep_value`: 30894.
- `heap_update_logical`: 31863. `serial_row_write_begin` at 31970, home_recdes COPY at 31999.
- Classrepr cache miss path: 2505–2570.
- `heap_attrinfo_recache`: 11777.
- OOS gate for system classes: 14802.

**src/storage/page_buffer.c**
- `pgbuf_ordered_fix`: 13192–13660. Sort key is group (HFID header VPID), then rank, then VPID (13112). The first attempt is CONDITIONAL when other pages are held (13269). On failure it unfixes only the held pages ordered after the request (13539), waits unconditionally, then re-fixes in order in the saved latch mode and sets `page_was_unfixed = true` on every watcher of each re-fixed page (13652, 14200).

**src/transaction/locator_sr.c**
- `locator_update_force`: for an MVCC-disabled class (the else-branch of 7699) it takes X_LOCK unconditionally at 7845.

## Safety facts and invariants checked

**S1. Latch mode.** Both of the row's pages are write-latched.
- The scan cache is started with `page_latch = PGBUF_LATCH_WRITE` (heap_file.c:27672).
- So `heap_init_get_context` sets `context->latch_mode = WRITE` (34403).
- `heap_prepare_object_page` fixes the home and forward pages in that mode.
- An ordered re-fix keeps W because it saves the strongest watcher latch mode.

**S2. NEXT VALUE and write-back hold both pages and wait for nothing else.** After `heap_get_last_version` returns S_SUCCESS, this thread fixes no other page before `spage_update` (exception: R1). The code in that window is:
- `heap_attrinfo_read_dbvalues`, which has no page access when the row's repid equals the latest representation (recache short-cut at 11806).
- `serial_get_attrid` (array read), numeric and serial math, `heap_attrinfo_set`.
- `lock_get_object_lock` (a lock-table query that does not block).
- `log_sysop_start` / `log_sysop_commit`, `repl_start_flush_mark`, and `heap_attrinfo_transform_to_disk_keep_form` (writes no OOS; no page or classrepr access in `transform_to_disk_internal`).
- Log appends, the replication log, the supplemental log, and `heap_attrinfo_end` (classrepr cache mutex, released without waiting on a page).

A thread that holds pages and waits for no other latch or lock cannot be a waiter in a deadlock cycle. The longer forward-page hold therefore adds only edges into this thread, never out of it.

**S3. OOS cannot be reached.**
- System classes never get OOS columns (heap_file.c:14802; also 16119).
- So `heap_recdes_contains_oos` is false for a `_db_serial` row.
- The OOS prefetch, `heap_record_replace_oos_oids`, and the OOS block in `heap_update_relocation` are all no-ops for it.

**S4. Lock order is still entry mutex → page latch.**
- Every page fix of `_db_serial` from serial.c happens either under an entry mutex (callers at 615, 733, 869, 2090, 3531) or with no mutex held.
- Nothing takes `entry->mutex` or calls `serial_cache_claim_entry` while a page is latched: the claim at 1646 runs after `heap_clean_get_context` and `heap_scancache_end` (1627–1628), the same order as at base.
- The `serial_row_write_*` hooks in `heap_update_logical` take no serial-cache mutex.
- Change versus base: `heap_attrinfo_start`, which can do an ordered fix of the root class page on a classrepr cache miss, now runs under the entry mutex but before any serial page latch. At base it ran under both. This is strictly better.

**S5. Client writes to one serial are serialized.** `_db_serial` is MVCC-disabled, so `locator_update_force` takes `lock_object(..., X_LOCK, LK_UNCOND_LOCK)` (locator_sr.c:7845). The HA applier reaches `heap_update_logical` through the same function. NEXT VALUE takes no object lock (serial.c:605).

**S6. Vacuum does not act on `_db_serial` pages.**
- The class is MVCC-disabled, so `HEAP_UPDATE_IS_MVCC_OP` is false (31948).
- Its updates and deletes are non-MVCC (RVHF_UPDATE, physical delete), so vacuum is never notified about these pages.
- `spage_compact` runs only inside `spage_update` / `spage_insert` under the page's own W latch. It moves bytes but keeps the slot ids.

## Item 1: latching, deadlock freedom, what runs under the latches

**Fix sequence.**
- NEXT VALUE and write-back fix the home page, read the slot, and then ordered-fix the forward page with the home watcher's group (7917–7925).
- If the forward VPID orders before the home page and the conditional attempt fails, the thread unfixes home, waits for forward, and re-fixes home. This is a wait in global order.
- `page_was_unfixed` on home triggers one retry (7938–7945). In the retry the home page is already fixed (no-op) and the slot is re-read with both pages latched. If the forward OID is unchanged, `heap_prepare_object_page` is a no-op, so nothing is unfixed and the call returns S_SUCCESS.
- A second unfix happens only if the relocation link changed. That returns ER_PAGE_LATCH_ABORTED, which becomes ER_QPROC_CANNOT_FETCH_SERIAL: an error, not corruption. This fix sequence is identical to base (`heap_get_visible_version` uses the same function). Only the hold time after acquisition is new.

**Deadlock freedom against each named actor.**
- **(a) ALTER through `heap_update_relocation`.** Home (via `heap_get_record_location`), forward (27955), header (rank HDR, sorts first in the group) and the new page in `heap_insert_newhome` are all fixed with `pgbuf_ordered_fix`. A conditional failure unfixes the higher-ordered pages before any unconditional wait.
- **(b) NEXT VALUE on another serial that shares a page.** Example: serial A with H=P1, F=P2 and serial C with H=P2, F=P1. Every unconditional wait is ordered, so no cycle can form.
  - Schedule: T_A holds P1 and waits for P2 (P1<P2, so it keeps P1). T_C holds P2 and tries P1 conditionally; that fails.
  - T_C then unfixes P2, because P2 is ordered after P1, and waits for P1. T_A gets P2, writes, and releases both pages.
  - T_C gets P1, re-fixes P2, retries once (the home slot is unchanged), and succeeds.
- **(c) Vacuum and compaction.** Vacuum does not apply (S6). Compaction is a same-page operation under a W latch.
- **(d) Out-of-order holders.**
  - The classrepr cache's class-page fix under `hash_mutex` is CONDITIONAL (2535), so it never waits.
  - Rollback undo of RVHF_SERIAL_DDL_UPDATE_UNDO touches only `rcv->pgptr` (`serial_rv_undo_ddl_update` uses no other page), so it holds one page.
  - I found no `_db_serial` page holder that waits non-ordered for another `_db_serial` page.

**What runs under both latches:** see S2. No lock request blocks, and no mutex in that window is held across a page wait. `lock_get_object_lock` (1209, 1744) and the log appends were already under the home latch at base.

## Item 2: the moved `heap_attrinfo_start`

**The author's claim is confirmed.**
- On a cache miss, `heap_attrinfo_start` calls `heap_classrepr_get` with NULL_REPRID.
- That first tries a CONDITIONAL fix of the class page (2535). If that fails it calls `heap_classrepr_get_from_record` (2547), which reaches `heap_get_class_record` with the root-HFID scan cache, i.e. `pgbuf_ordered_fix` with the root group.
- The root heap's header VPID (created first) normally sorts before `_db_serial`'s group. A conditional failure (a writer holding the root class page during DDL) therefore unfixes the held `_db_serial` pages and re-fixes them.
- At base this ran after the read, with the home page held in the scan cache. Running it before any latch closes that window for the start call.

**Nothing else in the window can unfix (S2, S3), with one exception, R1.**
- `heap_attrinfo_read_dbvalues` calls `heap_attrinfo_recache` (13207) when the row's repid differs from `read_classrepr`.
- For a row with the latest repid the short-cut (11806) touches no page.
- For a row written under an older `_db_serial` representation, `heap_classrepr_get(reprid)` can miss and follow the same ordered-fix path. That would unfix the row's pages between the read and the write.
- This is not closed by the move. It is pre-existing: base had it for the home page, and the ALTER merge in `serial_row_write_keep_value` has it too.

**Other window items checked:**
- `serial_get_attrid` reads a read-only array.
- Numeric ops are pure.
- No OOS (S3).
- `heap_scancache_quick_start_modify_with_class_oid` / `heap_get_class_info` still run before any latch, as at base.

## Item 3: `heap_update_relocation` for a `_db_serial` row

**(a) In-place branch, from merge to write.** The forward page stays continuously W-latched from the merge (30540), or the re-merge (30579), to `heap_update_physical` (30846).
- With no header fix, no page is fixed in between.
- With a header fix, the re-merge happens after `heap_fix_header_page` returns.
- After that, the only steps are the branch decision, `serial_row_write_undo` (attribute values only), the log appends and `heap_update_physical`.
- `is_mvcc_op` is false, so no prev-version fix runs.
- NEXT VALUE needs the home page then the forward page in W mode and cannot interleave. Any NEXT VALUE before `heap_fix_forward_page` is seen by the forward read at 30529.
- The move-to-home branch is also continuous: home update, then delete of the forward slot, with no fix in between.

**(b) Unfix in `heap_fix_header_page`, then NEXT VALUE, then re-read: correct.** Schedule:
1. ALTER (A, holding the X lock) holds home H and forward F in W, reads F with COPY (cur=10), merges, finds neither page fits, and calls `heap_fix_header_page`.
2. Its conditional fix fails because another transaction's CREATE SERIAL holds the header. Header rank HDR sorts first, so A unfixes H and F and waits for the header.
3. NEXT VALUE (B) fixes H then F in W, writes cur=11 to the forward slot (`spage_update`, slot id unchanged), and releases.
4. A gets the header and re-fixes H then F in W. `page_was_unfixed` is set on both watchers.
5. A re-reads F by slot id (cur=11), re-merges, and recomputes `fits_in_home` / `fits_in_forward`.
   - In-place branch: it writes cur=11 under continuous latches.
   - Move-to-home branch: it writes cur=11.
   - `heap_insert_newhome` branch: the documented gap.

On reliability of `page_was_unfixed`:
- **It cannot miss an unfix.** Only `pgbuf_ordered_fix` unfixes these watchers behind the caller's back, and it always sets the flag on every watcher of a re-fixed page (13652, 14200).
- **It can be stale-true** (sticky from `heap_get_record_location` or `heap_fix_forward_page`). That only causes a redundant re-read under latch, which is harmless.
- The home slot itself (the relocation link, kept as a COPY at 31999) cannot change while it is unfixed. Other client writers are excluded by the X lock (S5), and NEXT VALUE now never writes the home slot of a relocated row.

**Behaviour change for all tables (generalized re-read).** At base, the forward record was read only after the header fix, and `fits_*` stayed at the stale false/false, so the row always moved to a new forward page. At head, after an unfix, the code re-reads under latch and may choose the in-place or move-to-home branch. Each branch logs exactly as it would without an unfix, and the header just stays latched longer (it is lowest-ordered). For MVCC tables the forward record cannot be changed by another updater (object lock); a vacuum change is captured by the re-read. I found no concurrency regression.

**(c) `heap_insert_newhome` and the other branches.** Only the documented gap.
- `heap_insert_newhome` (via `heap_find_location_and_insert_rec_newhome`, using its own ordered best-page fix) can unfix H and F.
- A NEXT VALUE in that window writes the old forward slot. The new record then carries the earlier merged value, so on commit the issued value is lost. The header comment at 30481–30483 states this.
- The pre-existing re-read at 30746 only refreshes the undo image of the old forward slot.
- The move branches (to home, to a new forward page) use physical undo, so a rollback brings back the old current_val. The PR's Remarks list this under CBRD-28741.
- The REC_BIGONE branch is out of scope.
- I found no other unfix point between the merge and the write in any branch.

**(d) No reverse-order latching.**
- NEXT VALUE always starts from the home page (34293 path). It reaches the forward page only through an ordered fix, and re-fixes home only through the ordered re-fix machinery. Holding F while waiting for H happens only when F < H, which is in global order.
- On retry, a changed link unfixes F and ordered-fixes F′.
- `heap_clean_get_context` unfixes the forward page first, then home (through `heap_scancache_end`), as the function's note asks.

**(e) Confirmed: ALTERs on the same serial are serialized.** X_LOCK is taken unconditionally (locator_sr.c:7845) and held to commit or rollback. That includes the rollback undo of RVHF_SERIAL_DDL_UPDATE_UNDO, which therefore never races another client write.

## Item 4: does NEXT VALUE succeeding on relocated rows expose a C7-class hole beyond CBRD-28741?

I enumerated the client writes on a relocated row and found nothing beyond the declared scope.
- **In-place forward branch.** Commit is safe: the forward page is latched from merge to write, and later NEXT VALUEs write the same slot. Rollback uses the logical undo on F only; its merge semantics belong to the recovery reviewer.
- **Move to home, move to a new forward page, and the home → relocation move in `heap_update_home`.** All in the documented CBRD-28741 set.
- **Rollback of a move.** Undo applies one record and one page at a time, so NEXT VALUE can see intermediate states:
  - H → N while the old F has been restored: consistent; NEXT VALUE writes N.
  - H → F (old image) before N is deleted: NEXT VALUE reads the old current_val. That is the same physical-undo gap, now reachable because NEXT VALUE succeeds.
  - No intermediate state makes the NEXT VALUE write target a wrong slot.
- **DROP SERIAL on a relocated row.** Both slots are deleted under both latches. NEXT VALUE either sees the row or gets S_DOESNT_EXIST. A rollback restores an image taken when NEXT VALUE could not run.
- **Slot reuse after a committed DROP** (a stale OID in a cache or plan) and slot reuse before the undo of a move-branch rollback are generic and pre-existing, and not changed by this PR.

## SQ1 answer (independent)

**Yes for both (a) and (b), for REC_HOME and REC_RELOCATION, including after unfix, re-fix and retry. One pre-existing caveat: R1.**

**Path.**
1. `heap_get_last_version` (34214) calls `heap_prepare_get_context`. With latch_mode W (S1) it fixes H, reads the slot (`record_type`, `forward_oid`), and for REC_RELOCATION ordered-fixes F.
2. If H was unfixed during the F fix, it retries once and re-reads the slot with both pages latched. If F is unchanged, no fix happens, so the slot and F stay latched. Any further unfix fails the call.
3. `heap_get_record_data_when_all_ready` then takes the record:
   - REC_HOME: a PEEK of (H, `oid.slotid`).
   - REC_RELOCATION: a COPY of (F, `forward_oid.slotid`) (8193), typed REC_NEWHOME.
4. `serial_row_target` (1688) returns exactly those coordinates: `home_page_watcher.pgptr` / `oid_p->slotid`, or `fwd_page_watcher.pgptr` / `forward_oid.slotid`. `serial_update_serial_object` uses that single (page, slot) for the space check (1784), the redo address (1790) and `spage_update` (1793).

**Fact that makes it safe.** Both pages stay W-latched without any unfix from the last slot check in `heap_prepare_get_context` until `heap_clean_get_context` (1260/1627). This holds because:
- `heap_attrinfo_start` now runs before latching.
- Nothing in the window fixes a page (S2, S3).
- A W latch excludes every other reader and writer, including `spage_compact`, and any row move requires a W latch on these pages.

So the slot written is the slot whose bytes were read and merged. The PEEK bytes (REC_HOME) stay valid, and the COPY (REC_RELOCATION) equals the slot's content at write time.

**Caveat.** If the row's repid is older than the latest `_db_serial` representation, `heap_attrinfo_read_dbvalues` at 1174/1439 recaches. On a classrepr miss plus a failed conditional fix of the root page, the ordered fix of the root page can unfix and re-fix H and F mid-window, and nothing checks `page_was_unfixed` afterwards. See R1. This is pre-existing and the same at base for REC_HOME. I found no counterexample for rows at the latest repid.

## Candidate findings

### CONC-R1 (priority: low; pre-existing, not introduced; unverified risk; evidence level 2–3)
- **Failure.** A row-page unfix window remains in `heap_attrinfo_read_dbvalues` → `heap_attrinfo_recache` for a `_db_serial` row whose repid is not the latest. The PR closes the same window for `heap_attrinfo_start` only.
- **Location.**
  - serial.c:1174 (write-back) and 1439 (NEXT VALUE).
  - heap_file.c:13207 → 11845 → classrepr miss at 2535 (conditional) → 2547 (`heap_get_class_record`, ordered fix with the root group).
  - Also `serial_row_write_keep_value` (serial.c:2587) inside `heap_update_relocation` at 30540/30579 and in `heap_update_logical`'s REC_HOME block.
- **Preconditions.** All of these must hold:
  1. A `_db_serial` row stored under an older representation. This needs a `_db_serial` schema change since the row was last written, for example an upgrade or migration path. Every NEXT VALUE, write-back and ALTER rewrites the row at the latest repid.
  2. A classrepr cache miss for that repid.
  3. A concurrent W holder of the root class page, so the conditional fix fails.
  4. A concurrent mover of the row (another transaction's ALTER, which needs the X lock) inside that window, or a NEXT VALUE racing an ALTER merge.
- **Schedule (NEXT VALUE).**
  1. T1 latches H and F in W and calls `read_dbvalues` with an old repid. `recache` misses; the conditional fix of the root page fails (T3, running DDL, holds it in W).
  2. T1's ordered fix unfixes H and F (root group < serial group) and waits for the root page.
  3. T2 (ALTER COMMENT, X lock) fixes H and F. Neither fits, so it moves the row to a new forward page N, deletes the old F slot, commits, and releases.
  4. T3 releases. T1 re-fixes H and F; `page_was_unfixed` is set but never checked.
  5. T1 writes its COPY (read before step 2) into F's old slot, which is now deleted or reused. `spage_update` on a deleted slot returns an error (benign). If the slot was reused, the result is corruption.
  - The ALTER-merge variant: a NEXT VALUE in the window is not merged, so the issued value is lost.
- **Invariant violated.** The latch must be held continuously from read to write (the PR's own rationale in commit 23775ba73).
- **Why not introduced.** At base the same call ran under the home latch. The REC_HOME path had the identical exposure, and the relocated path was already broken.
- **Suggested fix (cheap).** After `heap_attrinfo_read_dbvalues` in both serial.c callers, if `context.home_page_watcher.page_was_unfixed || context.fwd_page_watcher.page_was_unfixed`, fail with ER_QPROC_CANNOT_FETCH_SERIAL or restart the read. Optionally guard `heap_update_relocation` the same way after each merge.
- **Disproof attempts.** Rows at the latest repid take the short-cut at 11806 with no page access. OOS is excluded (14802). I could not confirm whether any supported upgrade path leaves old-repid `_db_serial` rows. That is the cheapest decisive check (a migration-script read). No runtime evidence. Coordinator replay: not run (deferred).

No defect introduced or exposed by this PR was found in my scope.

## Cleared risks
- Deadlock between NEXT VALUE or write-back holding H and F and an ALTER, another NEXT VALUE, or the header/newhome fixes: cleared by ordered fixing plus hold-and-no-wait (S2, item 1).
- Entry mutex → latch order reversal: cleared (S4).
- Re-merge after the header unfix is stale or misses an unfix: cleared (item 3b).
- The in-place forward write loses a concurrent NEXT VALUE: cleared, the latch is continuous (item 3a).
- Two ALTERs interleaving on one serial: cleared by X_LOCK (S5).
- OOS reads under the latch: cleared (S3).
- The error path leaks a page latch: cleared. `exit_on_error` always calls `heap_clean_get_context`. The early return after a `heap_attrinfo_start` failure happens before the context or scan cache exists.
- The generalized "re-read after unfix" for every table: cleared as conservative and correct (item 3b).
- Limit: all of the above is source evidence only; no forced-interleaving run.

## Rejected hypotheses
- "NEXT VALUE can hold F then wait for H in reverse order": rejected. That only happens when F < H, which is in order (item 3d).
- "The rollback undo on F needs H": rejected. `serial_rv_undo_ddl_update` touches only `rcv->pgptr`.
- "`heap_get_last_version` differs from `heap_get_visible_version` in visibility for `_db_serial`": rejected. The class is non-MVCC and the scan cache has no snapshot.
- "Vacuum may compact or remove `_db_serial` records mid-window": rejected (S6).

## Observation (pre-existing, not a finding)
- NEXT VALUE can be entered while the query thread holds another heap page; serial.c:605 says so. The cached path waits for serial page latches under `entry->mutex`.
- A three-party cycle (query page U → entry mutex → serial page → U) would need a holder of a `_db_serial` page that waits for U. I found no such path.
- The PR adds the forward page to the set of pages waited on under the mutex, only for relocated rows. Otherwise the shape is the same as base.

## Requested coordinator probes (deferred; no runtime this round)
1. **P1: header-unfix re-merge.**
   - Setup: 4K page DB, serial S relocated (as in TC cbrd_28272).
   - Session C: `CREATE SERIAL` with gdb stopped in `heap_insert_logical` after the header page is fixed for `_db_serial`.
   - Session A: `ALTER SERIAL S COMMENT '<long>'` (sized so neither page fits) blocks in `heap_fix_header_page`.
   - Session B: `SELECT S.NEXT_VALUE` three times. Expected: all succeed.
   - Release C, then A commits. Expected: a breakpoint at heap_file.c:30569 is hit, the next `S.NEXT_VALUE` continues after B's last value with no duplicate, and checkdb returns 0. Repeat with A rolling back.
2. **P2: forced retry in `heap_prepare_get_context` for a relocated row with F < H.**
   - Hold F from another session (gdb in a second NEXT VALUE whose home is F), then issue NEXT VALUE on S.
   - Expected: line 7945 is hit once, then success, the correct value, and checkdb 0.
3. **P3: cross-page stress.**
   - Two serials whose home and forward pages cross (H_A = F_C, F_A = H_C), 4 sessions × 10k NEXT VALUE, plus an ALTER COMMENT loop on each.
   - Expected: no hang (latch-wait watchdog), no duplicates, checkdb 0.
4. **P4: R1 reachability.** Read the upgrade/migration scripts for any `_db_serial` schema change that leaves rows at an old repid. If one exists, a gdb-forced root-page conditional failure during NEXT VALUE on such a row.

## Budget status
About 62 tool calls in total (about 30 before the restart, about 32 after; the coordinator asked for about 40 after the restart). I stopped once all assigned invariants had source evidence. No agents were spawned, nothing was built, and nothing was posted. One evidence file was written (path above).
