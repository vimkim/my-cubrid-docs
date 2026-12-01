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

## Next

- Phase 0 baseline performance with the CBRD-28537 bench scripts (release build).
- Phase 1: narrow `oid_is_oos_excluded_class` to the root class for the workspace path, and use it in the
  bigone rejection in `heap_attrinfo_transform_to_disk_internal`.
