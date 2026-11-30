# Reviewer report: CUBRID PR #8845 (CBRD-27924), Systems, Concurrency and HA

I found one real behaviour change in this PR, reproduced in the running utility: `compactdb -S` now fails rows whose foreign-key value has no parent. I also reproduced an older defect in the same row loop: one reference to a deleted object makes the rest of that fetch batch fail. Neither is a crash or data corruption. The shared challenge answer is no: I found no reachable path that writes a user-class row as REC_BIGONE.

## Identity, coverage, budget
- **Checkout:** `/home/vimkim/gh/cb/CBRD-27924-pr-8845`. `git rev-parse HEAD` = `e6cea5272c7e6d8d93b0dbd68c46bd37056f2537`. Base is `7bfcaf7c8c`. I verified the patch file against it.
- **Probes:** run against the existing debug_gcc install of the sibling worktree `/home/vimkim/gh/cb/CBRD-27924`, at the same HEAD (`$HOME/.cub/install/CBRD-27924/debug_gcc`, `libcubridsa.so.11.5` mtime 2026-11-30 19:17). I built nothing. I deleted the probe database (`rvw8845db`) afterwards and checked that `databases.txt` no longer lists it.
- **Inspected:** `compactdb.c` (whole SA flow); `compactdb_sr.c` (new `boot_compact_rewrite_instance`, the static `process_value`/`process_set`, the CS `process_object`/`process_class`); `boot_sr.h`. Also:
  - In `locator_sr.c`: `locator_attribute_info_force`, `locator_update_force`, `locator_update_index`, `locator_check_foreign_key`, `locator_finalize_oos_record`, `xlocator_repl_force`, `xlocator_force`.
  - In `heap_file.c`: `heap_attrinfo_start/end/read_dbvalues`, `heap_attrinfo_transform_to_disk_internal`, `heap_get_last_version`, `heap_get_visible_version_internal`, `heap_prepare_get_context`, `check_supplemental_log`.
  - Elsewhere: `heap_oos.cpp`, `oid.c` (`oid_is_system_class`), `log_comm.c`, `replication.c`, `load_object.c` (`desc_disk_to_obj`), `log_applier.c` (`la_get_recdes`), `catalog_class.c`.
- **Coverage:** complete for items 1–5. Recovery details of the OOS reclaim postpone are left to the recovery reviewer.
- **Budget:** about 40 minutes.

## Candidate findings

### R1 (P2, introduced, reproduced, level 5): compactdb -S now fails rows whose foreign key has no parent
- **Where:** `src/storage/compactdb_sr.c:590-593` passes `not_check_fk=false`.
- **Why it happens:**
  - A row rewritten only because its representation changed has `n_atts_id == 0`.
  - `locator_index_has_attr` returns true when `n_att_id <= 0` (`locator_sr.c:4186-4189`). So `locator_check_foreign_key` checks every foreign key of every rewritten row (`locator_sr.c:8046`, loop at 4277-4290).
  - The old SA path never checked foreign keys. It used `heap_update_logical` plus `locator_update_index`.
- **How such rows exist:** SA loaddb sets `locator_Dont_check_foreign_key = true` (`load_sa_loader.cpp:6766`), so it can load child rows with no parent.
- **Repro (PR head):** probe output in `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-27924-pr-8845/1baaa6ea-3aab-4082-b9e6-e238efe3edf6/scratchpad/probe/probe-run1-fk.txt`.
  - Steps: `create table p(id int primary key)`, insert 1; `create table ch(id int, pid int, foreign key(pid) references p(id))`; SA loaddb of rows `(1,1),(2,99),(3,1)`; `alter table ch add column x int default 7`; `cubrid compactdb -S -v db dba.ch`.
  - Output: `Couldn't update object / oid: 0|4929|2, The constraint of the foreign key 'fk_ch_pid' is invalid, due to value '99'. / Only 2 out of 3 objects processed successfully.` Exit status 1.
  - Base (source argument, level 3): no foreign-key check on that path, so the row would have been rewritten and the exit status 0.
- **Impact:**
  - Exit status 1.
  - Old representations of that class are not dropped. Because `failed_objects` is global (see R3), every class processed after it keeps its old representations too.
  - The heap row (`locator_sr.c:7977`) and its index entries were already rewritten before the check failed, and the transaction commits at the end. The data stays consistent; only the failure count is spurious.
  - Each rewritten row also pays a parent B-tree lookup for every foreign key.
- **Fix direction:** pass `not_check_fk = true`. Compaction does not change key values, and a NULLed reference cannot be a foreign-key key. The CS path has the same flag; consider changing it there too.

### R2 (P2, pre-existing, reproduced on PR head; base attribution level 3): one deleted reference makes later rows in the same fetch batch fail
- **Mechanism:**
  - The reference probe (client `process_value` in `compactdb.c`, and now also the server `process_value` at `compactdb_sr.c:110`) calls `heap_get_visible_version`.
  - For a deleted slot, `heap_prepare_get_context` calls `er_set` with `ER_HEAP_UNKNOWN_OBJECT` (`heap_file.c` ~7659-7690).
  - Nothing clears that error on the success path.
  - `desc_disk_to_obj` then returns the stale id for the next row (`load_object.c:979`: `if (er_errid () != NO_ERROR) return er_errid ();`), and `process_class` counts the row as failed (`compactdb.c:435-441`).
- **Repro:** probe output in `…/scratchpad/probe/probe-run3-ref.txt`.
  - Steps: `r(id) dont_reuse_oid`; `o(id, rf r)` with 4 rows; delete the object that row 1 references; `alter table o add column c int default 5`; `compactdb -S -v db dba.o`.
  - Output: `Updating object. 4 instances. Only 1 out of 4 objects processed successfully.` Exit 1. Rows 2–4 were not rewritten.
  - Control without the delete (`probe-run4-control.txt`): `4 objects processed`, exit 0.
- **Why I call it pre-existing:** base `compactdb.c` has no `er_clear` or `er_errid`. The old update path (`desc_obj_to_disk`, `locator_update_index`, `heap_update_logical`) calls no `er_clear` (grep of those regions is empty).
- **Effect of this PR:** it adds `er_clear()` only on the failure branch (`compactdb.c:673`), so the bug is unchanged.
- **Impact:** compactdb fails to compact exactly the databases it exists for (ones with deleted references). This is safe, not corrupting, because old representations are then kept.
- **Fix direction:** call `er_clear()` before `desc_disk_to_obj`, or after a successful `disk_update_instance`. The coordinator can run the same probe on a base build to confirm attribution.

### R3 (P3, newly exposed): failures from this PR's rewrite now block old-representation cleanup for every later class
- `failed_objects` is a file-level global and is never reset per class (`compactdb.c:463` checks `failed_objects == 0`).
- The PR newly counts rewrite failures (`compactdb.c:517-521`): REC_BIGONE rejection (`ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE`), R1 foreign-key failures, and S_ERROR probes.
- One bad row anywhere therefore suppresses `catalog_drop_old_representations` for all classes processed after it.
- Counting the failure is correct and fixes an old corruption: before this PR, failed rewrites went uncounted, the old representation was dropped, and the stale row became unreadable. The cascade to other classes is the over-conservative part.
- **Fix:** a per-class counter. Level 2.

### R4 (P3, introduced): a failed row rewrite is not rolled back, and failure after the OOS write can leave unreferenced OOS chains
- **Order inside `locator_update_force`:**
  1. `locator_finalize_oos_record` inserts the new row's OOS chains (`locator_sr.c:7966`).
  2. `heap_update_logical` (7977).
  3. `locator_update_index` (8000).
  4. Foreign-key check (8046).
- compactdb runs one transaction and commits at the end, even after failures (`compactdb.c:248`). There is no per-row savepoint or system operation.
- **Consequences:**
  - If step 2 fails after step 1 (interrupt, disk full, I/O), the new chains are committed with nothing referencing them: leaked space. The old path wrote no OOS.
  - If step 3 fails part-way, the rewritten heap row and partial index changes are committed. The old path was no better: it updated indexes before the heap and ignored index errors.
- **Fix:** wrap each row in a savepoint or `log_sysop_start`/`log_sysop_abort`, and attach to the outer transaction on success. The recovery reviewer should check that against the OOS reclaim postpone.
- Level 3 by source; rare error paths only.

### R5 (P3, pre-existing code newly reached in SA): `ref_class_oid` is used uninitialized
- **Where:** `compactdb_sr.c:96` declares `OID ref_class_oid;` and passes it to `heap_get_visible_version` (line 110) as an in/out parameter.
- **Why it matters:** `heap_prepare_get_context` fills it only when the value is NULL (`heap_file.c:7524`). Otherwise the garbage value feeds:
  - the snapshot decision `mvcc_is_mvcc_disabled_class (context->class_oid_p)` (`heap_file.c:29364`);
  - the warning-or-error choice in the SA deleted-record branch;
  - `is_class` (line 126).
- In practice it almost always behaves correctly, but it is undefined behaviour that sanitizers or valgrind will flag. Until now only the CS server path used it; this PR makes SA compactdb call it.
- **Fix:** `OID_SET_NULL (&ref_class_oid);`. Level 2.

### R6 (P3, cleanup/performance, introduced): per-row setup and a duplicate reference probe
- Every rewritten row repeats `heap_scancache_start_modify`, `heap_attrinfo_start` (a class-representation cache lookup) and an allocation; the CS path does this once per class.
- The client `process_value` still probes every reference, and the server probes each one again.
- In SA, `reuse_oos_stubs` is always false (`HEAP_UPDATE_IS_MVCC_OP` is false in SA, `heap_file.h:288`). Each rewritten row with OOS columns therefore rewrites all its OOS values, and the old chains are reclaimed only at the single final commit. OOS space can peak near twice its size during a large run. This is expected for an in-place update, but worth noting for compactdb.
- No measurement; based on reading the code only.

## Cleared hypotheses and safety facts
- **Scan-cache area aliasing:** `copy_recdes` lives in the `upd_scancache` area and is passed as `rec_descriptor`, so it is not re-read (`locator_sr.c:9898`). Nothing in the in-place path reuses that area:
  - `heap_get_bigone_content` into the scan-cache area runs only for MVCC operations, which never happen in SA.
  - `process_value` uses its own quick scan caches.
  - The CS `process_object` uses the same pattern.

  Cleared at level 3.
- **Error macros:** after `heap_get_last_version`, `ASSERT_ERROR_AND_SET` sees an error in every outcome:
  - S_DOESNT_EXIST: `ER_HEAP_UNKNOWN_OBJECT` warning, or `ER_HEAP_NODATA_NEWADDRESS`.
  - S_ERROR: an error is set.
  - S_SUCCESS_CHN_UPTODATE cannot happen because `NULL_CHN` is passed.

  `heap_attrinfo_start` ends itself on failure, so the `attr_info_started` guard prevents a double end. No `attr_info` leak: `heap_attrinfo_end` clears the values, including sets unpacked by `set_tform_disk_set`. `atts_id` is freed on every path.
- **Sets:** `set_get_setobj` unpacks the disk set and clears `disk_set` (`set_object.c:2118-2137`), so NULLing an OID inside a set reaches the rewritten row.
- **Skipped or extra rewrites:** the decision is still made on the client (`updated_flag || update_flag`, `compactdb.c:511`), and the server always forces once called. No row the old path rewrote is skipped. Rows with a current representation and no changes are not rewritten.
  - Behaviour change: a probe returning S_ERROR now fails the row; the client used to NULL the reference.
- **Index maintenance with `att_id != NULL, n == 0`:** SA has `use_mvcc = false`, so indexes not touching changed attributes are skipped (`locator_sr.c:10877-10900`). That is safe because a representation change does not change key values: defaults come from `default_value`, the original value, as at index build. Indexes on NULLed OID columns are covered through `att_id`.
- **Partitions:** each partition is processed as its own class, and the partition key is never changed, so `DB_NOT_PARTITIONED_CLASS` is correct. LOBs are copied only for `HEAP_WRITTEN` values, which are never LOBs here. Zero-attribute classes are handled by `MAX(num_values,1)`.
- **Concurrency:** SA is single-user. `rec_descriptor != NULL` skips the `lock_has_xlock_or_self_lock` assert. The in-place MVCC-enabled branch neither locks nor re-reads; SA `lock_object` always grants. `UPDATE_INPLACE_CURRENT_MVCCID` header handling is the same as the old path. Client workspace staleness is unchanged.
- **HA/replication (not applicable):** `log_does_allow_replication()` returns false under SA_MODE (`log_comm.c:272-275`). So `pk_btid_index` stays -1 (`locator_sr.c:10874`), and neither `repl_log_insert` nor `repl_add_update_lsa` runs. CDC/supplemental logging is decided inside `heap_update_logical` (`check_supplemental_log`), which both the old and new paths call. No new log-record fields or kinds. Changes made by SA compactdb are not replicated, before or after this PR.

## Shared challenge: can a user-class row reach `heap_may_write_bigone` as REC_BIGONE?
**Answer: no reachable path found** (level 3).
- **Asserted sites:** the multipage insert handler (`heap_file.c` ~24005), and the update paths `heap_update_bigone`, `heap_update_relocation` and `heap_update_home`. Delete paths (25118, 25611) are intentionally not asserted.
- **Writers checked:**
  - Attribute-layer rows: the size rule (`heap_file.c:15603-15609`) uses the same `oid_is_system_class` predicate and reserves the full MVCC header.
  - Workspace or copy-area flushes (`xlocator_force` 9586/9612, `locator_force_for_multi_update` 8854): `locator_finalize_oos_record` re-lays out any user-class row longer than the OOS target size (about a quarter page), which is below the maximum slotted record length, so the rule applies.
  - Server loaddb and multi-insert: laid out by the attribute layer.
  - HA apply (`xlocator_repl_force`): skips re-layout and trusts the master's image. That image already passed the rule. The slave adds at most the reserved MVCC header bytes (`log_applier.c:5668-5712`), so it cannot cross the limit.
  - Catalog rows (`catalog_class.c`), serial (`keep_form`, a system class), root/boot parameter (root class), TDE key info (NULL or root class): all system classes or class-less heaps.
  - `heap_insert_newhome`: does not use the multipage handler.
  - The only bypass was the old SA compactdb `heap_update_logical`, which this PR removes.
- **`oid_is_system_class` semantics:** it checks the OID cache (`oid.c:87-117`). That covers root, all `_db_*` catalog classes, `_db_serial`, `_db_charset` and `db_root`, but not `dual` or `_db_global_tran`. Those two go through the same size rule, so assert and rule stay consistent.
- **Residual caveat:** the cache is only partly filled during `createdb` until `catcls_find_and_set_cached_class_oid` runs at restart (`boot_sr.c:2481`). A catalog row over the maximum slotted record length written during createdb would trip the debug assert. No system-class row is that large at createdb, so I consider it unreachable.

## Probe artifacts (scratchpad)
Directory: `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-27924-pr-8845/1baaa6ea-3aab-4082-b9e6-e238efe3edf6/scratchpad/probe/`

| File | Contents |
|---|---|
| `probe-run1-fk.txt` | R1 output |
| `probe-run3-ref.txt` | R2 output |
| `probe-run4-control.txt` | R2 control (no delete) |
| `probe-control.sh` | control script |
| `probe.sh` | current form holds the R2 part only; the R1 commands are listed under R1 above |

All probes ran with `direnv exec /home/vimkim/gh/cb/CBRD-27924 bash <script> <workdir>`.

## Open questions for the coordinator
1. Run the R2 probe on a base `7bfcaf7c8c` install to confirm it is pre-existing.
2. Decide whether `not_check_fk` should also be true on the CS compactdb path.
