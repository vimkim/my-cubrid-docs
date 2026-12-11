# HA + Schema/DDL review of CUBRID/cubrid#8914 (CBRD-27892), head 3afbd7dbb4

## 1. Pinned identity, scope, coverage

- Pinned identity verified.
  - HEAD of /home/vimkim/gh/cb/CBRD-27892 is 3afbd7dbb4caca8eb44755a009ca82c2d128ca32, and the worktree is clean (`git status --short` prints 0 lines).
  - `git merge-base 3afbd7dbb4 bb59e59b4f` prints bb59e59b4f2906847434e6340507b5b8185ca310.
  - The diff is 18 files, +913/-89. `gh-pr-info` reports PR #8914, OPEN, base `develop`, head `CBRD-27892-lob-column-dir`, headRefOid equal to the pinned head.
- I read the PR body (common-brief) and the full patch (diff.patch, 1400 lines). I did not re-report the declared "남은 위험" items unless I could show they are worse or wrong.
- Assigned paths:
  - HA: `locator_finalize_oos_record`, the log-applier exclusion, replication and supplemental-log content, loaddb/unloaddb.
  - Schema/DDL: `do_promote_partition_list`, `heap_lob_owner_class`, DDL effects on column directories.
  - Protocol: `NET_SERVER_LC_RELOCATE_LOBS`.
- Inspected source (read-only, pinned worktree):
  - locator_sr.c: finalize (6760-6820), insert/update force (6860-8010), `xlocator_force` (9690-9800), `xlocator_relocate_lobs` (~15120+), `xlob_*` (17637-17725).
  - heap_file.c: `heap_class_get_partition_info`, `heap_get_class_supers`, the two transform sites, and the new functions.
  - execute_schema.c: `do_promote_partition_list` (8090-8260), `do_promote_partition`, the callers at 7244, 7454, 7654 and 7880, `do_redistribute_partitions_data`, and the LOB dir add/drop code (1518-1630, 710, 848).
  - Others:
    - schema_manager.c: id assignment, `retain_former_ids`, `build_storage_order`, truncate (15964-16050), `sm_flush_and_decache_objects`.
    - locator_cl.c: `locator_remove_class`, `locator_lob_process_dir`, `locator_mflush`.
    - log_applier.c, object_template.c, execute_statement.c (`do_statement`), replication.c, log_comm.c, log_impl.h, log_manager.c (CDC value packing), es_posix.c.
    - load_server_loader.cpp, load_db_value_converter.cpp.
    - network.h, network_sr.c, network_interface_cl.c, network_interface_sr.cpp, communication/AGENTS.md.
    - The manual (ha.rst, datatype.rst).
- Coverage: complete for the assigned slice at source level (evidence levels 2-3). Nothing was executed, as constrained. About 80 tool calls used of the ~150 budget.

## 2. Checked invariants and safety facts

### HA

**H1. The applier is excluded on both sides, and it was not guarded in base.**
- Detection on the server is `LOG_CHECK_LOG_APPLIER (thread_p)` (locator_sr.c:6788). It expands to `logtb_find_client_type (thread_p->tran_index) == DB_CLIENT_TYPE_LOG_APPLIER` (log_impl.h:198-200). In SA_MODE the macro is `(0)`, and the applier is never SA.
- The client type is set by applylogdb: util_cs.c:3791 and :3853 call `db_set_client_type (DB_CLIENT_TYPE_LOG_APPLIER)`.
- Detection on the client is `db_get_client_type ()` in `locator_class_has_lob_attribute` (locator_cl.c:4493) and in `do_promote_partition_list` (execute_schema.c:8215).
- The applier does flush through the workspace. log_applier.c builds `dbt_create_object_internal` / `dbt_put_internal` templates (lines 4387, 4471, 6236, 6474), and `xlocator_force` passes `LC_FORCE_FLAG_FROM_WORKSPACE` for every insert and update (locator_sr.c:9771). So `from_workspace` is true for the applier. That is why the exclusion is needed (level 3).
- The exclusion is also redundant. The applier's `obt_apply_assignments` skips LOB handling (object_template.c:2605), so its transactions never create LOB locator entries. `xtx_has_lob_locator` would return false and `heap_relocate_workspace_lobs` would return at once. The explicit guard is belt and suspenders.

**H2. Replication happens after relocation, so the slave stores the relocated locator.**
- `locator_finalize_oos_record` runs before `heap_insert_logical` / `heap_update_logical` (locator_sr.c:6966, 7990). `*record` is repointed to `converted`, the rebuilt record.
- The replication item holds the class, the key, and the LSA of the heap log record. The applier reads the recdes from that log record (`la_get_recdes`, log_applier.c:5758-5820), which is the finalized record.
- So the master's post-relocation locator string `<h>_<v>_<f>_<a>/ces_N/..` is what the slave stores. That is the same string form a server INSERT already replicated in base (level 3).

**H3. Slave resolution is unchanged.**
- The manual states that the LOB locator is replicated and LOB data is not (ha.rst:2143, datatype.rst:1980). `databases.txt` uses a local lob-base-path per node (ha.rst:350-351 and others).
- The slave cannot resolve the file before or after this PR. Only the string changes, from `ces_N/..` to the persistent column-dir path (level 2-3).
- With a shared LOB path, the post-PR string is resolvable, whereas the base string (`ces_*`) was deleted at boot. This is an improvement, not a regression.

**H4. PROMOTE relocation is not replicated.**
- `do_statement` sets `suppress_replication` for every DDL when HA is on (execute_statement.c:3724-3738; `is_stmt_based_repl_type` is true for DDL, and `is_data_repl_log_enabled` returns true by default). It calls `locator_all_flush ()` first, so no dirty instances are lost.
- `replication.c:264`, `:429` and `:799` drop the repl items when `tdes->suppress_replication != 0`. `xlocator_relocate_lobs` also sets `no_supplemental_log` and restores the saved value on every exit path, which is better than the sibling at locator_sr.c:15800-15810 (level 3).
- The slave runs the PROMOTE statement itself. The PR's `has_lob && client_type != LOG_APPLIER` guard skips both the flush/decache and the relocate request, so the applier's PROMOTE behaves exactly as in base.

**H5. CDC and flashback.**
- `cdc_make_dml_loginfo` and `cdc_put_value_to_loginfo` (log_manager.c:13538, 14748) pack `elo->locator` from the heap undo/redo recdes. That is the finalized record, so it carries the new string.
- Consumers see a different string form, but the persistent column-dir form is already emitted for server inserts. I found no consumer parsing `ces_`.
- The relocate rows write no supplemental log (`no_supplemental_log = true`).

**H6. loaddb.**
- The server loader calls `locator_insert_force` with `LC_FORCE_FLAG_DONT_CHECK_FK | HAS_BU_LOCK` (load_server_loader.cpp:977, :1021). It does not set `FROM_WORKSPACE`, so it never relocates.
- `to_db_elo_ext` builds the elo from the given locator, in state `LOB_NOT_FOUND`. Even a client-mode flush skips it, because only `TRANSIENT_CREATED` and `PERMANENT_CREATED` are relocated.
- unloaddb and loaddb only carry the locator string. A file outside the LOB base is skipped by `heap_lob_path_relative`. This is inert with respect to the PR.

### Schema and DDL

**S1. Where internal promotes call.**
- `do_promote_partition_list` has exactly one caller: the `PT_PROMOTE_PARTITION` case at execute_schema.c:7244.
- REMOVE PARTITIONING (7454), COALESCE (7654) and REORGANIZE (7880, `do_promote_partition_by_name`) call `do_promote_partition` or `_by_name`, which have no relocation. The flag is the call site itself, and no caller is missed.
- `has_lob` is computed before `do_promote_partition` invalidates `smsubclass`. It is not read after (level 3).

**S2. `heap_lob_owner_class` is correct for every class shape.**
- Both a partition and the partitioned root have `ORC_PARTITION_INDEX` set, so `has_partition_info = 1` for both (object_representation_sr.c:3472-3510).
- The root has no superclass (`super_count == 0`), so the owner stays the root.
- A partition has exactly one superclass, the root, so the owner is the root.
- A non-partitioned class takes the early return and the owner is itself. A non-partitioned class with superclasses takes the same early return, so inheritance is untouched. The subclass's own heap and the attr ids from its own repr are used, and base is unchanged.
- Partitioned classes cannot be in a hierarchy. `ER_SM_NO_PARTITION_ON_HIERARCHIES` is raised at execute_schema.c:5227 and the inheritance check is at :958 and :10706. No sub-partitions exist.
- After PROMOTE the class record has no partition info, so the owner is the class itself (level 3).

**S3. Per-DDL result: can a committed row's LOB end up in a directory the DDL later deletes?** Directories that DDL removes:
- DROP TABLE: all `<hfid>_*` of the class (`locator_remove_class`, locator_cl.c:5789-5815).
- TRUNCATE: all dirs of the old hfid, for the root and each partition (schema_manager.c:15990-16032).
- DROP COLUMN: `<hfid>_<attrid>` of the class being altered (`lob_process_dir_drop_attr`).
- DROP PARTITION: that partition's hfid dir.

| DDL | Where the row's LOB lives after the PR | Loss path? |
|---|---|---|
| PARTITION BY on an existing table | Root OID and hfid are unchanged. Rows move by `UPDATE .. SET key=key` plus raw record move (execute_schema.c:6159-6195), so LOB paths stay in the root dir. New rows go to the root dir. | No |
| ADD PARTITION (hash), RANGE ADD | Same as above. New partition dirs stay empty. | No |
| DROP PARTITION | Deletes only the partition dir. After the PR no partition row has a LOB there. | Leak only (F1) |
| COALESCE, REORGANIZE, REMOVE PARTITIONING | Rows are redistributed as raw records (`locator_redistribute_partition_data`, no LOB change) and the promoted classes are then dropped, but the LOBs are in the root dir. Internal promote does not relocate (S1). | No (this is the PR's goal) |
| PROMOTE (statement) | Rows are copied to the promoted class's dir, and the old file stays in the root dir. | No new loss. Leak of the old copy, declared. |
| TRUNCATE (root or partition) | Whole class dirs go. | Rows are gone as well. |
| DROP COLUMN of a LOB column | Removes `<root hfid>_<attrid>`. | The column is gone. See F2 for the attr-id hazard. |
| DROP / RENAME TABLE | The hfid is unchanged for RENAME. | No |
| CREATE TABLE AS SELECT / LIKE | LIKE has no data. CTAS is a server INSERT into the new class (same as base). | No |
| ALTER CHANGE (domain upgrade) | `xlocator_upgrade_instances_domain` is a server path with no `FROM_WORKSPACE`. LOB values stay in the read state. The LOB copy branch only runs for `HEAP_WRITTEN_ATTRVALUE` (heap_file.c:15269, 16165). | No |
| ALTER TABLE .. ADD COLUMN lob | `lob_process_dir_add_attr` creates the root dir. Copy and move create dirs lazily (`es_make_dirs_with_prefix` is used by copy at es_posix.c:786 and by move at :893). | No |

- Net conclusion: I found no DDL that deletes a directory holding a live committed row's LOB. The PR moves partition-row LOBs from the partition dir (base UPDATE) and the doomed `ces_` dir (base client flush) to the root dir. The root dir survives every partition DDL.
- Hash-partition "UPDATE .. SET key=key" assigns no LOB column, so it does not copy LOBs.

**S4. Partition attr ids equal the root's, by design, so root hfid plus the partition's `value->attrid` equals the root's naming.**
- The partition keeps the parent's ids at creation (schema_manager.c:10169-10190, `partition_parent_atts`).
- For attributes added later, `retain_former_ids` copies the parent's new id for a partition (`is_partition`, lines 9335-9345 and 9435-9445) and `build_storage_order` has a comment saying a partition takes its parent's ids. Level 3 (source only). See F2 and the probe.

**S5. PROMOTE relocation timing and locks.**
- `sm_flush_and_decache_objects (subclass, true)` calls `locator_flush_class` first (schema_manager.c:6598). The server therefore sees the promoted class before `xlocator_relocate_lobs`. The flush plus decache also means no cached instance keeps the old locator.
- `do_statement` has already flushed every dirty object before the PROMOTE (execute_statement.c:3733), so the extra flush cannot lose replication items. The hypothesis that a flush under suppression loses items is rejected.
- The PR's SCH_M plus `mvcc_satisfies_dirty` rationale is consistent with the sibling `xlocator_upgrade_instances_domain`. The sibling uses the dirty snapshot only for `check_only`.

### Protocol

**P1. Compliant with the documented checklist (src/communication/AGENTS.md:40-54).**
- The request is appended at the end of `NET_SERVER_REQUEST_LIST` (network.h:321), so no number moves.
- The worker `xlocator_relocate_lobs` is declared in xserver_interface.h and builds in SA. The client has both CS and SA branches. The server handler is declared in network_interface_sr.h and dispatched in network_sr.c:294.
- The flags `CHECK_DB_MODIFICATION | IN_TRANSACTION` are the same as the sibling `LC_UPGRADE_INSTANCES_DOMAIN`. The handler and client replicate the sibling's unpack and reply pattern line for line (network_interface_sr.cpp:10525-10560).
- Precedent: #8337 (AU_CHALLENGE/RESPONSE, commit 97a8309ce5) and the CDC auth requests are also appended with a comment saying "so no existing request number moves". No NET_CAP bit or version gate is used by any recent request addition. No gate is required by repository policy.

**P2. Mixed versions.**
- A new client against an old server: the old server answers `ER_NET_UNKNOWN_SERVER_REQ` (network_sr.c:936-938). That happens only on PROMOTE of a table with LOB columns, after the class change, and the DDL aborts.
- An old client against a new server: the old client never sends the request and does not decache after flush. After the server moves the file, the old client's cached instance keeps a stale locator, so it gets ENOENT if it re-reads in the same transaction. This is within the PR's stated "same build" rule for the dev line.
- Neither case is a data-loss path. It is acceptable under repository practice (level 2-3).

## 3. Candidate findings (none P0 or P1; all are residual or hardening)

### F1 (proposed P3). The disk leak after DROP PARTITION now also covers UPDATE-assigned LOBs.
- **NEW in part.**
- **Failure.**
  - Base: a server UPDATE put the LOB in the partition's own dir, which DROP PARTITION removed.
  - Head: it goes to the root dir (heap_file.c `heap_attrinfo_transform_variable_to_disk` and `heap_attrinfo_dbvalue_to_recdes` call `heap_lob_owner_class`). DROP PARTITION removes only `<partition hfid>_*`, so the files stay until the table is dropped or truncated.
  - Client-path rows were lost at restart in base, so that case is not a regression.
- **Preconditions.** A partitioned table with a LOB column, UPDATE assigning LOBs, and routine DROP PARTITION rotation.
- **Violated invariant.** Bounded disk use for a time-series pattern.
- **Source argument.** DROP PARTITION calls `locator_remove_class` on the partition only. The PR's own Remark 7 names the leak but says "서버 INSERT 행은 base부터 같다". That statement does not cover UPDATE-assigned rows, which base cleaned. Evidence level 2.
- **Probe.**
  1. Create a hash or range partitioned table with a BLOB.
  2. INSERT a row, then UPDATE the blob with a server-assigned value.
  3. `ALTER TABLE .. DROP PARTITION p`.
  4. `find $lob_base -type f | wc -l`. Base removes the UPDATE-assigned copy (partition dir). Head leaves it in the `<root>_<attr>` dir.
- **Impact.** Disk growth only, no value error.
- **Fix direction.** None needed for correctness. Either document the PR's tradeoff or delete a dropped partition's row LOBs at DROP PARTITION.

### F2 (proposed P3, unproven and hardening). The directory name mixes the root's hfid with the partition's attr id.
- **NEW.**
- **Location.** `heap_relocate_workspace_lobs` (heap_file.c ~15745-15764), `heap_attrinfo_transform_variable_to_disk` (~16180), and `heap_attrinfo_dbvalue_to_recdes` (~15286). Each uses `value->attrid` from the partition's `attr_info` with the owner (root) hfid.
- **Base comparison.**
  - Base INSERT used the root's `attr_info` and so the root's ids.
  - Base UPDATE used the partition's own hfid and the partition's id (consistent).
  - DROP COLUMN, which acts on the root, removes `<root hfid>_<root attrid>` (execute_schema.c:1603-1622).
- **Hazard.** If a partition's id for column X ever equals a different root column Y's id, a later `DROP COLUMN Y` on the root would delete the files of X's rows.
- **Why I believe it does not occur normally.**
  - Partitions take the parent's ids at creation and for later-added columns (S4).
  - Divergence is possible only if some code path assigns a partition its own `att_ids++`. Examples: legacy DBs, or `retain_former_ids` falling through when `sclass->new_` is NULL.
- **Evidence level 2-3, unproven.**
- **Probe (cheap, SQL only).**
  1. `create table t(a int, b blob, c int); alter table t drop column c; alter table t partition by hash(a) partitions 2; alter table t add column d blob; alter table t add column e blob;`
  2. Insert one row by a server INSERT, and one through a BEFORE INSERT trigger (client path), with d and e set.
  3. `select d, e from t`, and compare the `<h>_<v>_<f>_<attrid>` token for each column across the two paths. The ids must be equal.
  4. Then `alter table t drop column d;` and restart. `select e` must still read.
- **Fix direction.** Derive the attr id from the owner class by attribute name, or assert equality.

### F3 (proposed P3, residual HA, not new). Shared-LOB-path HA after PROMOTE.
- **Pre-existing in kind, so not new loss.**
- **Failure.** The PR argues that the slave rows keep the old locator and "LOB files are not replicated anyway".
- **Gap.** That does not cover a deployment where master and slave share `lob-base-path` (the manual's wording, "if storage of a LOB type is located on the local machine", implies shared storage is possible). The slave's rows point into the old partitioned class's root dir. The replicated `DROP TABLE` of the old partitioned class removes that dir, so slave rows and post-failover rows dangle, while the master's relocated rows survive.
- **Versus base.** Base has the same loss on the master itself.
- **Evidence level 2.** There is no slave measurement, and the PR says so.
- **Fix direction.** Document the limitation, or replicate the relocation.

### F4 (proposed P3, hardening). `xlocator_relocate_lobs` trusts the class OID it is sent.
- **Location.** network_sr.c:294-296 and `xlocator_relocate_lobs`. There is no `CHECK_AUTHORIZATION`, and the worker does not verify that the class is not a partition.
- **Failure.** If a raw client sends a partition's OID, the rows' LOBs are copied into the partition's own dir. That breaks the root-dir invariant, and DROP PARTITION would then delete them. The request also takes SCH_M_LOCK on an arbitrary class OID.
- **Versus the sibling.** `LC_UPGRADE_INSTANCES_DOMAIN` has the same exposure, so this is consistent with existing practice. The request is only reachable by modified clients.
- **Evidence level 2.**
- **Fix direction.** `assert` or return an error unless `heap_lob_owner_class (class_oid) == *class_oid`.

## 4. Shared-challenge answer
No shared challenge was assigned to this role.

## 5. Rejected hypotheses, unresolved questions, budget

Rejected hypotheses, with evidence:

- **The applier relocates and corrupts slave rows.** Rejected. H1 and H4 show the server guard, the client guard, and the absence of locator entries in applier transactions.
- **Relocation happens after the repl log is written, so the slave gets a stale locator.** Rejected. Finalize precedes the heap log record that the repl item points at (H2).
- **PROMOTE relocation produces repl items that overwrite slave rows with master locators.** Rejected. `suppress_replication` is set by `do_statement` for all DDL (execute_statement.c:3724-3738) and honored at replication.c:264, :429, :799.
- **An internal promote (REMOVE PARTITIONING, COALESCE, REORGANIZE) triggers relocation or flush.** Rejected. Every caller is enumerated (S1).
- **Another DDL deletes the root column dir while rows exist.** Rejected. The root dir lives as long as the root (S3). PARTITION BY and REMOVE PARTITIONING keep the hfid.
- **Redistribution rewrites LOBs.** Rejected. It uses raw records, and the hash re-key `UPDATE` assigns no LOB column.
- **`heap_lob_owner_class` is wrong for the root, a non-partitioned class, an inherited subclass, or a sub-partition.** Rejected (S2). Hierarchies and sub-partitions are prohibited for partitioned classes.
- **The relocation target dir does not exist, so PROMOTE fails where base succeeded.** Rejected. Copy and move create dirs lazily (es_posix.c:786, :893).
- **The new request breaks existing request numbers.** Rejected (P1).
- **The loaddb server loader relocates.** Rejected (H6).
- **`link()` plus `unlink()` creates a data-loss window.** Rejected at this level. A crash between the two leaves an extra name in `ces_`, which is removed at boot, and `link` failures fall back to `rename`. This is the storage reviewer's area.

Unresolved questions:

- F2 attr-id equality has no executed check. The SQL probe above is cheap.
- No HA slave measurement exists, either in the PR or here.
- The effect of an old client against a new server on the same-transaction stale cache is by source reasoning only.

Budget: complete for the assigned slice, at about 80 of ~150 tool calls. No build, no DB run, no file written.