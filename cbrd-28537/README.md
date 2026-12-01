# CBRD-28537 POC: `_db_histogram.histogram_values` in OOS

Base: `develop` `3d9a7b4ea8`. POC commit: `e34d5d32b4` on local branch `CBRD-28537` (not pushed).

## Summary

- Correctness: OOS storage for `_db_histogram` works. Debug build stress (repeated `UPDATE STATISTICS` with 1000/300/50 buckets racing optimizer recompiles and full value reads, 120 s, 4 KiB and 16 KiB pages): 0 errors, `checkdb` clean, no core.
- Optimizer read path (the only frequent reader): OOS alone needs **34–76 % more page fetches**. A side defect causes most of it: an OOS expansion reads the whole chain before it finds that the client copy area is too small, so the grow-and-retry reads the chain twice. Sizing the expansion from the inline stubs first (POC toggle `CUBRID_POC_OOS_EARLY_FIT`) removes the double read. Values larger than the copy area then cost the same as `REC_BIGONE`, or 9 % fewer fetches. Mid-size values (between the OOS trigger, about 4 KB, and the page size) still cost +44 %. In the baseline they are inline in one page; with OOS they need a home page and a chunk page.
- Write path: WAL per `UPDATE STATISTICS` is **37–58 % lower** with OOS. This was not expected. Elapsed time shows no measurable difference, because table sampling dominates it.
- Scan without `histogram_values` (`db_histogram` view): **−98 %** page fetches.
- Storage: total pages are about the same. At 16 KiB pages with 300 buckets OOS uses fewer pages (62 vs 101), because one 8.3 KB inline row takes a whole page. At 4 KiB pages with 1000 buckets OOS uses 8 % more. Old OOS chains stay until vacuum passes their log block (2x pages after repeated updates). The stress run shows this stays bounded.

## Variants

| Variant | Setting | Storage |
|---|---|---|
| A | baseline | inline `REC_HOME`, or `REC_BIGONE` when the row exceeds the page |
| B | `CUBRID_POC_HISTOGRAM_OOS=1` | OOS |
| C | B + `CUBRID_POC_OOS_EARLY_FIT=1` | OOS, expansion sized before chunks are read |

## Results (release_gcc, median of 3 passes; page fetch counts identical in all 4 passes)

5 tables x 100k rows, 20 columns (16 BIGINT, 4 VARCHAR) = 100 histograms. 300 buckets -> 8,328 B per value; 1000 buckets -> 47,248 B.

| Metric | 16K/300 A | B | C | 16K/1000 A | B | C | 4K/300 A | B | C | 4K/1000 A | B | C |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `REC_BIGONE` rows | 0 | 0 | 0 | 100 | 0 | 0 | 100 | 0 | 0 | 100 | 0 | 0 |
| heap + OOS pages after create | 101 | 62 | 62 | 341 | 342 | 342 | 245 | 246 | 246 | 1185 | 1286 | 1286 |
| WAL KB per UPDATE STATISTICS (after vacuum) | 826 | 518 | 525 | 5148 | 2143 | 2142 | 1224 | 761 | 770 | 5463 | 3266 | 3268 |
| **optimizer compile, page fetches** | 463 | 665 | 665 | 1105 | 1545 | 1005 | 993 | 1327 | 903 | 1955 | 3437 | 1957 |
| optimizer compile cold, disk reads | 107 | 69 | 69 | 349 | 349 | 349 | 252 | 253 | 253 | 1192 | 1293 | 1293 |
| full value scan, page fetches | 219 | 321 | 321 | 463 | 561 | 561 | 369 | 469 | 469 | 1310 | 1509 | 1509 |
| scan without values, page fetches | 202 | 4 | 4 | 446 | 4 | 4 | 352 | 12 | 12 | 1293 | 12 | 12 |

"optimizer compile" = a fresh csql session compiling (optimization level 2, no execution) one query per table, which loads all 100 histograms through `db_get_histogram_for_optimizer`. Its fetch count includes the class and statistics loads common to all variants.

Wall-clock timings are in `results/*/summary.tsv`. The host load average was about 36, and timings varied up to 10x between passes, so they show no difference smaller than that noise. The optimizer delta is about 2–15 page fetches per histogram, all buffer hits when warm. It occurs once per client per statistics change.

## Double read in the OOS client fetch

`xlocator_fetch` → `locator_get_object` (COPY, `HEAP_RECDES_CONSUME_RAW_BYTES`) expands OOS into the copy area (`locator_sr.c:2477`). `heap_record_replace_oos_oids` reads every chunk (`heap_oos_read_values` → `oos_read_many`) before `heap_oos_build_record` compares the expanded length with `area_size` and returns `S_DOESNT_FIT`. The client grows the area and fetches again. gdb (`dprintf heap_oos_build_record`) showed 2 builds per histogram fetch: area 16,332 → `S_DOESNT_FIT` for a 40,108 B record, then area 49,100 → success. The inline stub carries the full length, so the size check can run before any chunk is read. This affects every OOS row that a client fetches into the workspace and that is larger than the copy area, not only catalog rows.

## Why WAL is lower

- OOS chunk insert: `RVOOS_INSERT` with the payload as redo and only the VFID as undo (`oos_file.cpp:3361`).
- OOS chunk delete by vacuum: `RVOOS_DELETE`, redo-only with no image (`oos_log_delete_physical`, ADR-0008).
- Baseline: inline `REC_HOME` rows log the record image on update. `REC_BIGONE` writes overflow pages with page-image redo (`RVOVF_NEWPAGE_INSERT`) and logs undo images for page updates (`overflow_file.c:454-514`).

## Artifacts

- `bench/bench.sh`: one cell (create, load, UPDATE STATISTICS, storage, WAL, reads, fetch counts, cold reads).
- `bench/matrix.sh`: 2 page sizes x 2 bucket counts x 3 variants.
- `bench/conc.sh`: concurrency stress and `checkdb`.
- `results/release*/`: 4 release passes; `results/release-median.txt`: medians; `results/debug-conc/`: stress logs.
