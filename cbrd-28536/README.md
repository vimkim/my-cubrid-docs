# CBRD-28536: heap REC_BIGONE removal, class objects as the only exception

- Issue: https://jira.cubrid.org/browse/CBRD-28536 (survey, decision, POC plan)
- Related: CBRD-28537 (`_db_histogram` OOS POC, `../cbrd-28537/`), CBRD-27924 (SA compactdb)
- POC branch (local, not pushed): `CBRD-28536-bigone-poc`, on `origin/develop` `95d0fdc4cc`
  - `e7d1196a51` CBRD-28537 POC (`oid_is_oos_excluded_class`, early-fit toggle), rebased
  - `de82f48f33` Phase 0 detector `heap_poc_report_bigone`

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

## Next

- Phase 1: narrow `oid_is_oos_excluded_class` to the root class for the workspace path, and use it in the
  bigone rejection in `heap_attrinfo_transform_to_disk_internal`.
