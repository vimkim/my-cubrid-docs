# CBRD-28536: heap REC_BIGONE removal, class objects as the only exception

- Issue: https://jira.cubrid.org/browse/CBRD-28536 (survey, decision, POC plan)
- Related: CBRD-28537 (`_db_histogram` OOS POC, `../cbrd-28537/`), CBRD-27924 (SA compactdb)
- POC branch (local, not pushed): `CBRD-28536-bigone-poc`, on `origin/develop` `95d0fdc4cc`
  - `e7d1196a51` CBRD-28537 POC (`oid_is_oos_excluded_class`, early-fit toggle), rebased
  - `de82f48f33` Phase 0 detector `heap_poc_report_bigone`
  - `5bcb9fea8f` Phase 1 toggle `CUBRID_POC_SYSCLASS_OOS=1`: only the root class stays out of OOS on the
    workspace/copy-area path, and the REC_BIGONE rejection uses the same predicate
  - `044f2db45e` Phase 1 fix: `heap_prepare_oos_record` no longer copies MVCC flags onto a row of an
    MVCC-disabled class
  - `e543516e47` HA: `CUBRID_POC_SERIAL_INLINE=1` also keeps `_db_serial` out of OOS

## Phase 0 result (2026-12-01): REC_BIGONE writes outside the root class

Build: `debug_gcc`, `WITH_CMSERVER=OFF` (cub_manager does not link on this host: the libevent bundled in
the cubridmanager submodule `1837048` references `sysctl`). Script: [`phase0/phase0.sh`](phase0/phase0.sh).

The detector logs every `heap_ovf_insert`/`heap_ovf_update` call in `heap_file.c` whose class is not the
root class. Each scenario ran in CS mode, then on a fresh database in SA mode (`csql -S`), at 16 KiB and
4 KiB pages. CS and SA gave the same records.

| Scenario | Class | Catalog write path | Record length | 16 KiB | 4 KiB | Site |
|---|---|---|---|---|---|---|
| createdb | (none outside the root class) | | | 0 | 0 | |
| 20 KB view | `_db_query_spec` | catcls | 20,368 | yes | yes | `heap_update_home` |
| ALTER VIEW 21 KB | `_db_query_spec` | catcls | 21,380 | yes | yes | `heap_update_bigone` |
| 20 KB trigger action | `_db_trigger` | workspace | 20,164 | yes | yes | `heap_insert_handle_multipage_record` |
| 2000-value list partition | `_db_partition` | catcls | 56,096 | yes | yes | `heap_update_home` |
| 30 KB PL/CSQL source | `_db_stored_procedure_code` | workspace | 64,656–64,768 | yes | yes | `heap_insert_handle_multipage_record` |
| 1000-bucket histogram | `_db_histogram` | workspace | 40,128 then 72,128 | yes | yes | `heap_update_home` |
| 250 columns, 1000 B comments | `_db_class` | catcls | 4,220 | no | yes | `heap_update_home`, `heap_update_bigone` |
| ADD COLUMN on that table | `_db_class` | catcls | 4,236 | no | yes | `heap_update_bigone` |
| max-length class/serial/user comments | | | | 0 | 0 | |

No delete site (`heap_delete_relocation`, `heap_delete_home`) wrote REC_BIGONE.

Findings:

- `_db_stored_procedure_code` is confirmed (the survey listed it only as a schema-level candidate):
  30 KB of PL/CSQL source gives a 64 KB row (`scode` plus `ocode`).
- `_db_class` crosses the 4 KiB heap limit (3,948 B) with a 250-column table; it does not at 16 KiB.
- Both write paths produce REC_BIGONE: workspace (`_db_trigger`, `_db_stored_procedure_code`,
  `_db_histogram`; Phase 1) and catcls (`_db_query_spec`, `_db_partition`, `_db_class`; Phase 2).

Test-data caveat: a first run used single-character fillers (`'vvvv...'`). String compression shrank
them to a few hundred bytes and no view, trigger, or SP row reached REC_BIGONE. The script now uses
random alphanumeric text. Measurements of string-heavy catalog rows must use incompressible data.

## Phase 0 baseline (2026-12-01, release_gcc, before any change)

Script: [`phase0/catbench.sh`](phase0/catbench.sh) (`N=10` objects per kind, 3 partitioned tables). It
measures the catalog rows that Phase 0 found as REC_BIGONE, except `_db_histogram`, which
`../cbrd-28537/` measured. All values are random alphanumeric text. One pass; page fetch counts are
deterministic, timings are not recorded (host load). "Cold" means the first statements after a server
restart; later cold statements may hit pages that earlier ones loaded.

| Metric | 16 KiB | 4 KiB |
|---|---|---|
| WAL per 20 KB view create / 21 KB ALTER VIEW (KB) | 86 / 145 | 90 / 147 |
| WAL per 20 KB trigger create (KB) | 31 | 35 |
| WAL per 2000-value partitioned table create (KB) | 186 | 212 |
| WAL per 30 KB PL/CSQL procedure create (KB) | 66 | 73 |
| WAL of 250-column create / ADD COLUMN (KB) | 2,334 / 1,763 | 2,553 / 1,822 |
| `_db_query_spec` heap: recs, overflowed, pages | 54, 10, 25 | 54, 10, 73 |
| `_db_trigger` heap | 10, 10, 21 | 10, 10, 51 |
| `_db_partition` heap | 9, 3, 13 | 9, 3, 43 |
| `_db_stored_procedure_code` heap | 10, 10, 41 | 10, 10, 163 |
| `_db_class` heap | 104, 0, 5 | 104, 1, 15 |

Page fetches of one fresh session (warm buffer; cold in parentheses as fetches / I/O reads):

| Statement | 16 KiB | 4 KiB |
|---|---|---|
| `SUM(LENGTH(spec))` over `_db_query_spec` | 39 (80 / 32) | 92 (133 / 83) |
| `COUNT(class_of)` over `_db_query_spec` (value not read) | 42 | 97 |
| `SUM(LENGTH(action_definition))` over `_db_trigger` | 35 (73 / 3) | 69 (115 / 3) |
| fire 10 triggers (client loads trigger objects) | 180 (240 / 31) | 180 (250 / 41) |
| `COUNT(pname)` over `_db_partition` | 21 (49 / 17) | 54 (82 / 50) |
| query 3 partitioned tables | 27 (150 / 14) | 36 (276 / 23) |
| `SUM(LENGTH(scode))` over `_db_stored_procedure_code` | 56 (86 / 45) | 182 (212 / 171) |
| `COUNT(name)` over `_db_stored_procedure_code` | 5 | 5 |
| call 10 procedures | 410 (415 / 3) | 676 (681 / 4) |
| `COUNT(class_name)` over `_db_class` | 9 (54 / 7) | 27 (74 / 20) |

Open observation: the scan of `_db_query_spec` that does not read `spec` fetches as many pages as the one
that does (42 vs 39), while the `_db_stored_procedure_code` scan without `scode` fetches 5 pages against
56. Not yet explained; compare again after Phase 2. The procedure call count includes the PL server's
own catalog reads, which the session statistics may only partly include.

## Phase 1 result (2026-12-01): workspace-path system classes in OOS

Toggle `CUBRID_POC_SYSCLASS_OOS=1`. Phase 0 detector (debug_gcc), same scenarios, CS and SA, 16 and 4 KiB:
REC_BIGONE remains only on the catcls path (`_db_query_spec` view create/alter, `_db_partition`, and
`_db_class` at 4 KiB). `_db_trigger`, `_db_stored_procedure_code` and `_db_histogram` no longer write it.
No errors.

Defect found and fixed in the POC: on a 4 KiB page, `CREATE SERIAL ... COMMENT '<1024 B>'` asserted in
`or_mvcc_set_header` (`object_representation_sr.c:4394`) under `heap_prepare_oos_record`. The `_db_serial`
row exceeds the 988 B target, so the copy-area preparation ran for an MVCC-disabled class for the first time.
`heap_attrinfo_prepare_record` lays out that row with the non-MVCC header, but the header copied from the
received row carried MVCC flags and needed room the row did not have. User classes are never MVCC-disabled,
so this was unreachable before. The row-level attrinfo path (`serial_update_serial_object`) was not affected.

Storage after the writes (heap pages + OOS pages; overflowed heap records):

| Class | 16 KiB before | 16 KiB Phase 1 | 4 KiB before | 4 KiB Phase 1 |
|---|---|---|---|---|
| `_db_trigger` (10 rows) | 21, 10 overflowed | 1 + 21, 0 | 51, 10 | 1 + 61, 0 |
| `_db_stored_procedure_code` (10 rows) | 41, 10 overflowed | 1 + 51, 0 | 163, 10 | 1 + 171, 0 |

Page fetches (release_gcc). "fit" adds `CUBRID_POC_OOS_EARLY_FIT=1`, the CBRD-28550 fix:

| Statement | 16 KiB before / Phase 1 / +fit | 4 KiB before / Phase 1 / +fit |
|---|---|---|
| call 10 procedures, warm | 410 / 510 / 420 | 676 / 830 / 620 |
| fire 10 triggers, warm | 180 / 170 / 170 | 180 / 170 / 170 |
| `SUM(LENGTH(scode))`, warm | 56 / 45 / 45 | 182 / 108 / 108 |
| `COUNT(name)` over `_db_trigger`, warm | 35 / 5 / 5 | 69 / 8 / 8 |
| `SUM(LENGTH(action_definition))`, warm | 35 / 45 / 45 | 69 / 88 / 88 |
| WAL per procedure create (KB) | 66 / 68 / 68 | 73 / 76 / 76 |
| WAL per trigger create (KB) | 31 / 31 / 31 | 35 / 37 / 37 |

- Without the CBRD-28550 fix, a procedure call costs 23–24 % more fetches (the PL server fetches the code row
  into a copy area and the OOS expansion reads the chain twice). With it, +2 % at 16 KiB and -8 % at 4 KiB.
- Scans that skip the large value drop to a few pages; scans that read it cost 10–20 fetches more for
  triggers (head and chunk pages), less for procedure source.
- Cold I/O of a procedure call rose (16 KiB: 3 to 33 reads), but this follows the statement order: the
  preceding full scan of `scode` loaded every overflow page in the baseline, while with OOS it loads only the
  `scode` chunks and the call then loads `ocode`. The sum of both statements is 48 vs 58 reads at 16 KiB
  and 175 vs 182 at 4 KiB.
- WAL of a create is unchanged within 3 KB; repeated-update WAL was measured for `_db_histogram` in
  CBRD-28537 (37-58 % less).

## Phase 2 result (2026-12-02): catcls rows in OOS

POC commit `55b9e5c6a7`. `catcls_insert_instance`, `catcls_update_instance` and `catcls_update_class_stats`
pass the row `catcls_put_or_value_into_record` built through `heap_prepare_oos_record` and
`heap_oos_finalize_record` before `heap_update_logical` (same toggle). Index maintenance keeps the built row.
The catcls readers of an existing row use `HEAP_RECDES_CONSUME_RAW_BYTES`, so they receive expanded values;
the in-place heap update already reclaims the old row's OOS chains.

- Detector (debug_gcc, CS and SA, 16 and 4 KiB): 0 REC_BIGONE writes outside the root class.
- Correctness (`phase0/p2check.sh`, 16 and 4 KiB): view length, `_db_query_spec.spec`, partition pruning,
  `_db_partition.pvalues` and 1000 B column comments are right after create, `ALTER VIEW`/`ADD COLUMN`/
  `UPDATE STATISTICS`, and a server restart; after DROP, `cubrid checkdb -S` passes (it does not yet check
  OOS references, CBRD-28275).

Release_gcc with the CBRD-28550 fix, before / Phase 1+fit / Phase 2+fit:

| Measure | 16 KiB | 4 KiB |
|---|---|---|
| WAL per `ALTER VIEW` (KB) | 145 / 145 / 107 | 147 / 147 / 113 |
| WAL of `ADD COLUMN` on 250 columns (KB) | 1763 / 1763 / 1761 | 1822 / 1822 / 1732 |
| WAL per view / partition create (KB) | 86, 186 / same / 86, 187 | 90, 212 / same / 91, 215 |
| `COUNT(class_of)` over `_db_query_spec`, warm | 42 / 42 / 12 | 97 / 97 / 21 |
| `SUM(LENGTH(spec))`, warm | 39 / 39 / 49 | 92 / 92 / 126 |
| `SUM(LENGTH(spec))`, cold I/O reads | 32 / 32 / 32 | 83 / 83 / 83 |
| `COUNT(pname)` over `_db_partition`, warm | 21 / 21 / 5 | 54 / 54 / 8 |
| same, cold I/O reads | 17 / 17 / 5 | 50 / 50 / 8 |
| pruned query on 3 partitioned tables, warm | 27 / 27 / 27 | 36 / 36 / 36 |
| `COUNT(class_name)` over `_db_class`, warm | 9 / 9 / 9 | 27 / 27 / 24 |
| heap + OOS pages of `_db_query_spec` | 25 / 25 / 5 + 21 | 73 / 73 / 9 + 65 |
| heap + OOS pages of `_db_partition` | 13 / 13 / 1 + 13 | 43 / 43 / 1 + 46 |

- The Phase 0 observation (`_db_query_spec` scan without the value costs as much as the full scan) is
  explained: a heap scan assembles a REC_BIGONE record and reads every overflow page. In OOS it reads the
  heap pages only.
- A full read of an OOS value costs about 1 fetch more per value at 16 KiB and 3 at 4 KiB, like the trigger
  action in Phase 1. Cold reads are the same. Cause not yet confirmed (chunk-wise reads suspected). View
  definitions for compilation come from the class object, so only catalog queries pay it.
- ALTER of a large catalog row writes 23-26 % less WAL: REC_BIGONE rewrites every overflow page, OOS writes
  only the new chains.

## Phase 3 result (2026-12-02): MVCC and vacuum REC_BIGONE branches

POC commit `a1f03fc5d5` reports every REC_BIGONE record reached by an MVCC delete (`heap_delete_bigone`, the
`RVHF_MVCC_DELETE_OVERFLOW` branch), an MVCC update (`heap_update_bigone`), an MVCC header read from an overflow
page (`heap_get_mvcc_header`) and vacuum (`vacuum_heap_prepare_record`). `phase0.sh` with `SETTLE=40` (vacuum
runs before the server stops), debug_gcc, CS then SA, distinct processes per line:

| Branch | 16 KiB toggle off | 16 KiB toggle on | 4 KiB off | 4 KiB on |
|---|---|---|---|---|
| MVCC delete of REC_BIGONE | 4 (query_spec, trigger, partition, SP code) | 0 | 4 | 0 |
| MVCC update of REC_BIGONE | 1 (query_spec) | 0 | 3 (query_spec, `_db_class` x2) | 0 |
| vacuum of REC_BIGONE | 9 | 0 | 13 | 0 |
| MVCC header read, non-root | 45 (trigger, SP code) | 0 | 48 | 0 |
| MVCC header read, root class object | 5 processes | 5 | 11 | 11 |

- The toggle-off run is the positive control: the probes fire on catalog rows.
- With the toggle, MVCC delete/update and vacuum never meet a REC_BIGONE record. Class objects reach only
  `heap_get_mvcc_header`, which every class object fetch uses (its header has no MVCC fields).

Removal scope this supports, once no database can hold an MVCC REC_BIGONE record:

- Removable (replace with an assert): the MVCC branch of `heap_delete_bigone` and its
  `RVHF_MVCC_DELETE_OVERFLOW` log/redo; the MVCC branch of `heap_update_bigone`; the vacuum REC_BIGONE cases
  (`vacuum_heap_prepare_record`, insid removal with `heap_set_mvcc_rec_header_on_overflow`, record removal,
  `RVVAC_REMOVE_OVF_INSID` and its redo, the REC_BIGONE case of `vacuum_rv_check_at_undo`). Recovery index values
  stay (they are on disk); their handlers assert.
- Kept: the REC_BIGONE case of `heap_get_mvcc_header`, non-MVCC overflow insert/update/delete of class objects,
  and `overflow_file.c` (B-tree, sort, extendible hash).
- Condition: a database created by a build before the change holds MVCC catalog REC_BIGONE rows, which vacuum
  would then reach. 11.4 and older are refused by the disk compatibility check (unload/load), so only
  pre-release 11.5 databases are affected. OOS-ADR-0006 says to bump `DISK_STORAGE_FORMAT_REVISION`
  (`disk_manager.h:42`, now 1) when an unreleased change makes existing databases unreadable; the change
  should bump it to 2 (decision for the product change).

HA serial replication (static reading, not run): the applier ships the record image to the replica through
`ws_add_to_repl_obj_list` like any user-table OOS row (`RVREPL_OOS_REUSE` included), and a value-issuing serial
write is marked `LOG_REPL_SERIAL_ISSUE_MAGIC`, from which the replica takes only `current_val` and `started`.
The OOS column of a serial row is its comment, which only DDL changes and DDL replicates as a statement. A
serial row exceeds the OOS target only on a 4 KiB page with a long comment (988 B target; 16 KiB target is
about 4 KB, above the 1024 B comment limit). Needs an HA test before the product change.

Not explained yet: a full read of an OOS value costs about 1 more fetch per value at 16 KiB and 3 at 4 KiB.
It is not specific to catalog rows; follow up with the per-value OOS read cost (CBRD-28064) if it matters.

## HA result (2026-12-03): `_db_serial` must stay inline

Setup: two podman containers (`ha1` master, `ha2` slave, UBI 9) on one host, each with its own copy of the
`debug_gcc` install, 4 KiB data and log pages, `ha_copy_sync_mode=sync:sync`. Scripts: [`ha/`](ha/). `run.sh`
creates both databases, starts heartbeat, runs `gen.sh`'s workload on the master, waits until the slave has
applied the copied log, compares `verify.sql` output (values and md5) between the nodes, and runs `checkdb` and
the Phase 0/3 detectors on both.

Workload: four serials (three with 1,020–1,024 B random comments, one cached), 30 inserts that call
`NEXT_VALUE` on three serials, `ALTER SERIAL ... COMMENT`, `DROP SERIAL`, a 21 KB view (create + alter), a 20 KB
trigger, a 251-column table with 1,000 B column comments (create + ADD COLUMN), a 2,000-value list partition,
`UPDATE STATISTICS`.

| Run | Toggles | Slave apply | Master = slave | checkdb | Non-root REC_BIGONE (master / slave) |
|---|---|---|---|---|---|
| run0 | off (control) | caught up | yes | 0 / 0 | 7 writes, 34 / 31 MVCC hits |
| run1, run3 | `SYSCLASS_OOS=1` | stops | no | 0 / 0 | 0 / 0 |
| run2 | `SYSCLASS_OOS=1`, `SERIAL_INLINE=1` | caught up | yes | 0 / 0 | 0 / 0 |

run1 and run3 fail the same way: the applier stops at the first `NEXT_VALUE` of a serial whose row holds an OOS
stub, with `HA generic: missing OOS OID while applying replicated heap record`, and retries forever (151 times
in 20 min in run3). The slave keeps `s1` at its start value and `t` empty. The master is unaffected.

Cause: `serial.c` updates the `_db_serial` row with `heap_attrinfo_transform_to_disk_keep_form`, so the row keeps
its OOS stub, and logs it with `repl_log_insert_serial_issue`, which ships the row image but no OOS OIDs. The
replica's `locator_fixup_oos_oids_in_recdes` (`locator_sr.c`) rejects a stub without a shipped OID. The comments
at `serial.c` (`keep this node's storage form ...`) already assume a `_db_serial` row is inline.

Keeping `_db_serial` inline does not break the invariant: the parser limits a comment to 1,024 bytes
(`comment_value` in `csql_grammar.y`), identifiers are at most 255 bytes, so the row stays near 2.2 KB (estimate),
under the 3,948 B heap limit of a 4 KiB page. Phase 0's max-length serial comment case wrote no REC_BIGONE.

Also seen: in run1, `cubrid heartbeat stop` on the stuck slave did not return for hours; the containers were
removed by force. Not investigated further.

## Next

- Product change (CBRD-28567): drop the toggle, narrow `oid_is_oos_excluded_class` to the root class, keep the
  MVCC-disabled header fix and the catcls preparation, enforce the invariant with an assert at the six REC_BIGONE
  write sites, replace the MVCC/vacuum REC_BIGONE branches with asserts, bump the storage format revision.
  Keep `_db_serial` out of OOS as well (HA result above), pending the decision recorded in CBRD-28567.
- QA regression, including HA.
- POC subtask: CBRD-28567 (`my-cubrid-jira/issues/CBRD-28567-oos-poc-sysclass-bigone-removal.md`).
