# Reviewer report: cubrid#8979 delta (systems, concurrency, storage, and recovery combined)

## Pinned identity
- PR CUBRID/cubrid#8979 (CBRD-28272). New head `1037c6d97add276d38af6fbb2028ee9eb48bc27d`. Base and merge-base `8ce528865c0ce39548089baeba220cf0f9457eb1`. Previously approved head `23775ba7` (old merge-base `7c02f03b`).
- Delta: one author commit, `80e40fa49671` "Refuse a serial row read whose pages were unfixed by an older representation lookup" (`src/query/serial.c` only, +39/−11), plus develop merges.
- `git diff 23775ba7 1037c6d97add --stat -- src/query/serial.c` gives exactly 50 lines (39+/11−). That matches `80e40fa4`, so develop did not touch `serial.c`.
- `interdiff.txt` shows the PR's `heap_file.c` hunks are textually identical to the reviewed version. Only line offsets and the blob index changed.
- Objects were read from `/home/vimkim/gh/cb/develop` via `git show`. Nothing was checked out, built, or run.

## Inspected paths and commands (key outputs inline, file:line at 1037c6d97add)
- Run dir: `manifest.md`, `interdiff.txt`, `author-commits-since-review.txt`, `diffstat.txt`. Prior report: `/home/vimkim/gh/my-cubrid-docs/cbrd-28272/code-review-pr8979-23775ba/report.md`.
- `git show 80e40fa4` (full commit). I extracted the head copies of `serial.c`, `heap_file.c` and `page_buffer.c`, plus the `23775ba7` copies of `serial.c` and `heap_file.c`, to the scratchpad and compared them function by function.
- **New helper.** `serial.c:3142-3170` `serial_read_latched_row`:
  - It clears `context->home_page_watcher.page_was_unfixed` and `fwd_page_watcher.page_was_unfixed`.
  - It calls `heap_attrinfo_read_dbvalues` (4 args; the `pending = nullptr` default is at `heap_file.h:648-649`).
  - If the read succeeded and either flag is now set, it calls `er_set(ER_QPROC_CANNOT_FETCH_SERIAL)` and returns that code.
- **Callers.**
  - `serial_store_cur_val_of_serial`: `serial.c:1177`. It serves both the block reservation (`serial_update_cur_val_of_serial`, `:1291`) and the write-back flush (`:1340`).
  - `xserial_get_next_value_internal`: `serial.c:1439`.
  - The `if (attr_info_p != NULL)` guards were dropped (`:1272`, `:1666`). `attr_info_p` is assigned at `:1152` and `:1416`, before any `goto`. The only earlier exits are plain `return`s (`:1139`, `:1150`, `:1414`). This resolves prior O2.
- **The representation lookup that unfixes pages.**
  - `heap_attrinfo_read_dbvalues` (`heap_file.c:13674`) reads the record's repid (`:13702`). When it differs from the read repr, it calls `heap_attrinfo_recache` (`:13708`) before decoding (`:13722`).
  - `heap_attrinfo_start(-1)` leaves `read_classrepr = NULL`. For a latest-repid row, the recache takes the shortcut at `:12300-12319`, which fixes no page.
  - For an older repid, the call chain is `heap_classrepr_get` → `heap_classrepr_get_from_cache` (`:2531-2588`).
  - That function first tries a conditional `pgbuf_fix` with no watcher (`:2542`), which never unfixes other pages. It then calls `heap_classrepr_get_from_record` (`:2256-2295`) → `heap_get_class_record` (`:35137`, root scan cache) → `heap_get_last_version` (`:35151`) → `heap_prepare_object_page` → `pgbuf_ordered_fix` (`:34977`).
- **What `pgbuf_ordered_fix` does to held pages.** On the lower-rank path it unfixes the held watched pages and sets `pg_watcher->page_was_unfixed = true` (`page_buffer.c:13809-13830`). It re-fixes them with their saved latch mode (`:13953-13965`). If a re-fix fails it returns `ER_PB_ORDERED_REFIX_FAILED` and leaves that watcher cleared (`:13997-14004`, `PGBUF_CLEAR_WATCHER` at `:13829`).
- **The only other unfix-of-watched-pages site** is `pgbuf_ordered_callback`. It also sets the flag (`:14378`), and its only caller is `bestspace.cpp:1901`, which is not on this read path.
- **No other fix in the guarded windows.**
  - Before the reset, `heap_get_last_version` (`:34895-34946`) runs `heap_prepare_get_context` (`:8328-8549`; it clears the home flag on its single retry at `:8420`), then `heap_get_mvcc_header` and `heap_get_record_data_when_all_ready`. Neither of the last two fixes a page.
  - After the read, up to the write: `serial_get_attrid` (`serial.c:3180-3192`, a static array) and `serial_row_target` (`:1685-1705`) fix nothing. `serial_update_serial_object` (`:1720-1795`) runs `lock_get_object_lock`, sysop start, the flush mark, and `transform_to_disk_keep_form`; none fixes a page. All of these are unchanged since `23775ba7` (md5 comparison).
- **Error cleanup.** `heap_clean_get_context` (`heap_file.c:35006-35031`) unfixes only non-NULL watchers and hands the home page to the scan cache. The `exit_on_error` paths are `serial.c:1268-1277` and `:1662-1671`.
- **Callers' error handling (unchanged code).**
  - `xserial_get_next_value` (`:603-621`) drops the INIT entry on error.
  - The FAST reserve (`:993-998`, "durable first") and the SLOW reserve (`:735-739`) both return before advancing `last_cached_val`.
  - The flush is `serial_flush_entry_best_effort` (`:1362-1368`), which logs at debug level, calls `er_clear`, and accepts a bounded gap.
  - The client maps `ER_QPROC_CANNOT_FETCH_SERIAL` to `MSGCAT_SEMANTIC_SERIAL_IO_ERROR` (`parse_evaluate.c:1157`).
  - `ER_QPROC_CANNOT_FETCH_SERIAL` was already returned by both functions when the fetch fails (`:1171`, `:1433`).
- **Develop-merge dependency check** (md5 of each function body, `23775ba7` vs `1037c6d97add`):
  - Identical: `heap_prepare_get_context`, `heap_get_last_version`, `heap_init_get_context`, `heap_clean_get_context`, `heap_attrinfo_read_dbvalues`, `heap_attrinfo_recache`, `heap_classrepr_get_from_cache`, `heap_classrepr_get_from_record`, `heap_get_class_record`, `heap_attrinfo_start`, `heap_attrinfo_end`, `heap_prepare_object_page`, `heap_fix_header_page`, `heap_fix_forward_page`, `heap_attrvalue_read`, `heap_attrinfo_read_dbvalues_with_oos_prefetch`, `heap_update_relocation_serial_keep_value`, `heap_get_record_data_when_all_ready`, `heap_get_mvcc_header`, `heap_scancache_quick_start_modify_with_class_oid`.
  - Identical in `serial.c`: `serial_update_serial_object`, `serial_row_target`, `serial_row_write_keep_value`, `serial_row_write_undo`, `serial_rv_undo_ddl_update`, `serial_row_has_entry_definition`, `serial_entry_next_value`, `serial_get_next_cached_value`.
  - Changed: only `heap_update_home` and `heap_update_relocation`. Each gained one block from 38c177dc (CBRD-26939): `if (context->do_supplemental_log) heap_oos_capture_supplemental_old_refs(...)` (`heap_file.c:31211-31219`, and the matching block in `heap_update_home`).
  - Other develop changes: `pgbuf_ordered_fix` was not touched (`page_buffer.c` diff hunks are in flush, init, and promote code only). `heap_attrinfo_transform_to_disk_internal` changed only in its OOS scratch handling (CBRD-28312/28614).

## Delta summary
`80e40fa4` closes the prior review's R1 for the two NEXT VALUE / cache-write readers in `serial.c`.
- **Problem.** A row stored under an older `_db_serial` representation makes the read recache that representation while the row's pages are latched. On a cache miss the recache can ordered-fix the root class page, and that can unfix and re-fix the serial row's pages.
- **Fix.** The helper clears both watcher flags, reads, and refuses with `ER_QPROC_CANNOT_FETCH_SERIAL` when either flag became set.
- **Where it fires.** The refusal happens before `heap_attrinfo_set`, the sysop, any log append, and `spage_update`. No durable or replicated state is produced.

## Safety facts
| # | Fact | Owner | Location | Evidence level |
|---|---|---|---|---|
| F1 | Every way the read can unfix a watched serial page goes through `pgbuf_ordered_fix` or `pgbuf_ordered_callback`, and both set `page_was_unfixed` on that page's watcher. The cache-miss conditional `pgbuf_fix` holds no watcher and unfixes nothing. So the detection is complete for this window. | systems/concurrency | `page_buffer.c:13809-13830`, `:14373-14378`; `heap_file.c:2542`, `:2276`, `:34977` | 3 |
| F2 | No false refusal on the normal path: a latest-repid row takes the recache shortcut, which fixes no page, so no flag can be set. | systems | `heap_file.c:13705-13708`, `:12300-12319` | 3 |
| F3 | Clearing the flags first loses nothing. `heap_get_last_version` has already validated the peeked record under both latches (retry at `:8413-8427`), nothing reads the flags between that call and the helper, and nothing downstream reads them (`serial_row_target`, `heap_clean_get_context`). | concurrency | `serial.c:1161-1177`, `:1423-1439`; `heap_file.c:8413-8431` | 3 |
| F4 | Page fixes stay balanced on the refusal and on a failed re-fix. Error paths go through the existing `exit_on_error` → `heap_attrinfo_end` → `heap_clean_get_context` (NULL-safe) → `heap_scancache_end`. Re-fixed pages come back in their saved (write) latch mode. The helper itself fixes and unfixes nothing. | systems/storage | `serial.c:1268-1277`, `:1662-1671`; `heap_file.c:35018-35030`; `page_buffer.c:13953-13965` | 3 |
| F5 | Callers handle the new error without corrupting the cache. The claimed entry is dropped while still INIT. A failed reservation does not advance `last_cached_val`. The flush is best effort with a bounded gap. All of these paths already handled `ER_QPROC_CANNOT_FETCH_SERIAL` from the fetch failure. | concurrency | `serial.c:603-621`, `:735-739`, `:993-998`, `:1362-1368` | 2–3 |
| F6 | Recovery and HA see nothing: the refusal comes before `log_sysop_start`, `repl_start_flush_mark`, and any log record. | recovery/HA | `serial.c:1752-1787` (not reached) | 3 |
| F7 | The develop merge does not change the semantics this PR relies on. The added CDC capture in `heap_update_relocation` runs after the PR's forward-record re-read and re-merge, so it sees the current record. It is gated by `do_supplemental_log`, which is false for system classes. | systems/recovery | `heap_file.c:31175-31219`, `:3879-3883`, `:32783-32822` | 3 |
| F8 | No semantic conflict with b4531167 (CBRD-28706): its new slot-reuse check is under `!mvcc_is_mvcc_disabled_class`, and `_db_serial` is MVCC-disabled. No conflict with 079b934f (CBRD-28614): it changes only the OOS paths of `transform_to_disk_internal`, and system classes keep inline form. | concurrency/storage | develop diff `retry:` hunk at `heap_file.c` ~29247; `transform_to_disk_internal` diff | 2–3 |

Execution status: none. F1–F8 are source arguments. The refusal branch itself has never run (no fault injection exists for it), so it is **unproven at runtime**. I judge that not material, because the branch only adds an error exit in front of the existing cleanup.

## Candidate findings
No P0–P2 defect. Three P3 or informational items, none blocking.

**D1. The ALTER-path reader has the same window that `80e40fa4` closed for the NEXT VALUE readers.**
- **Priority:** P3. Unverified residual risk; partly pre-existing.
- **Failure.** `serial_row_write_keep_value` reads the latched page row (`old_recdes`) with `heap_attrinfo_read_dbvalues` into `write->old_info`. `old_info` was started with -1, so `read_classrepr` is NULL. For an older-repid row with a cold classrepr cache, that read can ordered-fix the root class page and unfix the row's pages while a concurrent NEXT VALUE advances `cur_val`. The merge then keeps the stale page value, and ALTER writes it back, so already-issued values can be issued again.
- **Location.**
  - The read: `serial.c:2598`.
  - PR-added call site in `heap_update_relocation`: `heap_file.c:31151`. Its sticky-flag re-check at `:31175` runs only inside the header-fix branch (`:31165`). The in-place and move-to-home branches have no check.
  - The REC_HOME call site in `heap_update_logical`, `heap_file.c:32687`, is unchanged develop code and also has no check.
- **Preconditions (all required):**
  - a `_db_serial` row still at an older repid, with no NEXT VALUE since the schema change (any NEXT VALUE rewrites the row at the latest repid)
  - a classrepr cache miss for that repid
  - a failed conditional fix of the root class page
  - a concurrent NEXT VALUE inside that window
  - a concurrent ALTER SERIAL on the same row
- **Violated invariant.** The `src/storage/AGENTS.md:88` rule: after an ordered fix, check `page_was_unfixed` and re-validate.
- **Introduced or exposed?** Not introduced by `80e40fa4`. The commit message says "Both readers of a latched serial row". That is accurate for the two `serial.c` NEXT VALUE / cache-write readers, but this third reader is outside its scope. The relocation call site belongs to the PR's earlier, already-approved commits. The author's comment at `heap_file.c:31086-31090` already documents a sibling limit of the same kind (a move to a new forward page is not merged).
- **Evidence.** Level 3 source path; no execution. Disproof attempts:
  - The client row is always at the latest repid, so only `old_info` triggers the read.
  - The relocation re-check catches the unfix only when a header fix follows.
  - `forward_recdes` and `home_recdes` are COPY, so memory stays safe and only the value is stale.
- **Fix direction (optional).** In both `keep_value` call sites, clear the context watchers' flags before the call and test them after. In `heap_update_relocation`, re-read and re-merge (the code at `:31179-31194` already does this). In `heap_update_logical`'s REC_HOME path, re-read `home_recdes` or fail.
- **Cheapest decisive check.** Prior R1 named it: confirm from the upgrade and migration scripts whether a `_db_serial` row can stay at an older repid at all. If it cannot, D1 and R1 are both moot.

**D2. The decode runs before the check, so the record it parses may be stale.**
- **Priority:** P3, informational, pre-existing.
- **Detail.** `heap_attrinfo_read_dbvalues` reads `header_size` and the repid from the peeked bytes, recaches, then decodes from `recdesc->data` (`heap_file.c:13694-13722`). If an unfix happened, that decode parses a peek pointer into a frame that may have been compacted or reused.
- **Consequence.** The values are discarded by the new check, or the decode fails with its own error, which also goes to `exit_on_error`. The base and `23775ba7` code did the same. `80e40fa4` only stops a stale write; it neither adds nor removes the stale decode.
- **Remaining risk.** A debug-build assert or an over-read on garbage offsets. I see no path to a release-build write. Evidence level 2–3; not material.

**D3. The refusal branch has no test.**
- **Priority:** P3, coverage.
- **Detail.** Reaching it needs an older-repid row plus forced contention on the root class page. That would take fault injection or gdb, as in the prior deferred C4. Not material: the branch reuses existing cleanup.

## Cleared risks
- A false refusal on the normal path (F2).
- An unfix through a path that does not set the flag (F1). The cache-miss `pgbuf_fix` is conditional and holds no watcher.
- The flag reset hiding a real unfix from `heap_get_last_version` (F3).
- A page leak or double unfix on refusal or on a failed re-fix (F4).
- A wrong latch mode after a re-fix (F4).
- A log record or sysop before the refusal (F6).
- Cache-entry inconsistency after the error (F5).
- A develop merge that silently changed a dependent function (F7, F8).
- The unconditional `heap_attrinfo_end` hitting an uninitialized `attr_info` (assigned before every `goto`).
- Prior O2 is resolved by this commit.

## Rejected hypotheses
- **"The reset clears a flag that a later step needs."** Rejected: no reader of the flags exists between `heap_get_last_version` and the write. `serial_row_target` uses the record type and pointers only.
- **"An error inside the recache leaves the watcher pgptr NULL, and the code then writes to it."** Rejected: that error returns `ret != NO_ERROR` → `exit_on_error`, and `serial_row_target` (with its `assert(*pgptr != NULL)`) is never reached.
- **"HA applier retry semantics change."** Rejected: the applier writes `_db_serial` rows through `heap_update` (`keep_value` / `serial_repl_apply`), not through these readers. `LA_RETRY_ON_ERROR` (`log_applier.h:37-48`) is not involved.
- **"The CDC capture added by develop reads a stale `forward_recdes`."** Rejected: it runs after the PR's re-read, and it is off for system classes.

## Unresolved questions
- Can a `_db_serial` row exist at an older repid after an upgrade or migration? This decides whether R1, D1 and D2 are reachable at all. It was not checked in this budget.
- CI at `1037c6d97add`: I did not check it, because the brief gave me no CI access. The coordinator should confirm the debug and release builds and `cbrd_28272`.

## Recommended verdict
**no-confirmed-findings.** `80e40fa4` is correct and complete for the two latched-row readers it targets:
- Its detection covers every unfix path.
- It cannot fire on the normal path.
- Its error exit leaks no page fix, latch, lock, or cache entry, and comes before any log record.
- The develop merge did not change any function this PR depends on, except the CDC capture block, which is ordered correctly and is off for system classes.

D1 is a narrow residual risk of the same class as prior R1, which was accepted. It is not introduced by this delta, and it should be raised as an optional follow-up comment. D1 through D3 are all P3, and none is a material unverified risk that blocks APPROVE.

## Budget status
About 35 tool calls and roughly 35 minutes. Coverage of the assigned scope (`80e40fa4`, the interdiff, its direct callers and callees, and the develop-merge dependency check) is **complete** at source level (evidence level 2–3). The TC delta and CI were not inspected, as they were out of scope. No execution was performed.
