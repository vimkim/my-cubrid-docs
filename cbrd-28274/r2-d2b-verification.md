# CBRD-28274 follow-up: verification of R-2 and D-2b (work item #1109)

**Question.** Are two unverified crash-recovery suspicions that came out of the #8690 reviews ([pr-8690-review.md](pr-8690-review.md) R-2, [pr-8690-delta-review.md](pr-8690-delta-review.md) D-2b) real defects, and do they need a JIRA issue?

**Reader.** The CBRD-28274 owner and the OOS (CBRD-26978) triage.

**Date.** 2026-12-03 (Asia/Seoul).

**Answer.**

| Suspicion | Verdict | Where | Issue |
|---|---|---|---|
| **R-2.** develop `heap_prepare_oos_record` copies a `REC_BIGONE` row's MVCC header unchanged, so a row that becomes `REC_HOME` keeps `OR_MVCC_FLAG_VALID_DELID` and crash redo trips `heap_rv_mvcc_redo_insert` | **Confirmed** on develop `09a34bf50c` (debug and release builds). It needs a user-class `REC_BIGONE` source row. Normal SQL writes cannot make one on develop, but SA `compactdb` can (CBRD-27924, Confirmed, unfixed). | develop (guava) only | Folded into [CBRD-27924](https://jira.cubrid.org/browse/CBRD-27924) by owner decision (2026-12-03): [cbrd-27924-comment.md](cbrd-27924-comment.md) |
| **D-2b.** A `REC_HOME` row with `OR_MVCC_FLAG_VALID_INSID` and `INSID == MVCCID_ALL_VISIBLE` is redistributed; crash redo sets INSID to the DDL transaction's MVCCID, which vacuum never revisits → checkdb "not vacuumed" | **Confirmed** on release/11.4 `d2048f7c` (debug). **Confirmed** on develop `09a34bf50c` (debug), again only with a `compactdb` `REC_BIGONE` source. | release/11.4, develop | **Duplicate of [CBRD-28463](https://jira.cubrid.org/browse/CBRD-28463)** (Open, filed 2026-11-27). Its "develop is not affected" statement is incomplete: comment in [cbrd-28463-comment.md](cbrd-28463-comment.md) |

The verification itself posted nothing. On 2026-12-03 the owner decided to fold R-2 into CBRD-27924 and to comment on CBRD-28463. The posted comment bodies are the two files linked above.

## Source revisions and builds

| Tree | Commit | Build | Install |
|---|---|---|---|
| develop | `09a34bf50ca317cba348ee11144a18094b6ddddf` | `debug_gcc_nounit` (CUBRID 11.5.0.3197) and `release_gcc_nounit` | `~/.cub/install/CBRD-28274-r2-develop-repro/{debug_gcc_nounit,release_gcc_nounit}` |
| release/11.4 | `d2048f7c` (11.4.7.2008) | `debug_gcc` | `~/.cub/install/CBRD-28274-d2b-114-repro/debug_gcc` |

Worktrees: `~/gh/cb/CBRD-28274-r2-develop-repro`, `~/gh/cb/CBRD-28274-d2b-114-repro` (both unmodified, removed after the comments were posted; recreate from the commits above). The ordinary `debug_gcc` preset does not build on develop `09a34bf50c`: `unit_tests/oos/test_oos_vacuum_server.cpp:1243` calls `heap_alloc_new_pages` with five arguments, and the function now takes six. The engine was built with unit tests off.

## How the defect works (develop `09a34bf50c`)

1. `redistribute_partition_data` ([locator_sr.c:15168](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/transaction/locator_sr.c#L15168)) sends **every** visible row, `REC_HOME`, `REC_BIGONE` or `REC_RELOCATION`, through `heap_prepare_oos_record` ([locator_sr.c:15355](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/transaction/locator_sr.c#L15355)) and inserts it with `UPDATE_INPLACE_OLD_MVCCID`.
2. `heap_prepare_oos_record` ([heap_file.c:15136-15167](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/storage/heap_file.c#L15136-L15167)) re-lays out the row with the OOS planner, then copies the source header verbatim (`or_mvcc_get_header (source)`, `header.repid = ...`, `or_mvcc_set_header`, lines 15154-15162). Only `HAS_OOS` is recomputed.
3. A `REC_BIGONE` header always carries the maximum-size flag set: `HEAP_MVCC_SET_HEADER_MAXIMUM_SIZE` ([heap_file.c:156-170](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/storage/heap_file.c#L156-L170)) adds `VALID_INSID` (`MVCCID_ALL_VISIBLE`) and `VALID_DELID` (`MVCCID_NULL`). Vacuum keeps `VALID_INSID` on `REC_BIGONE` and only rewrites the value to `MVCCID_ALL_VISIBLE` ([vacuum.c:2495](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/query/vacuum.c#L2495)).
4. When the re-laid-out row fits in a page (its large values now in OOS), it is inserted as `REC_HOME` with those flags. `heap_insert_adjust_recdes_header` does not strip them on the `UPDATE_INPLACE_OLD_MVCCID` path for a page-sized row. `heap_mvcc_log_insert` ([heap_file.c:23343](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/storage/heap_file.c#L23343)) logs the flag word, the CHN and the data after the header, but no INSID or DELID value.
5. Crash redo `heap_rv_mvcc_redo_insert` ([heap_file.c:23412-23476](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/storage/heap_file.c#L23412-L23476)) asserts `!(record_flags & OR_MVCC_FLAG_VALID_DELID)` (line 23454). It then rebuilds the header from an uninitialized stack `MVCC_REC_HEADER` (line 23417): it sets INSID to the redo transaction's MVCCID (line 23471) but never sets DELID, so `or_mvcc_add_header` (line 23476) writes stack memory into the DELID field.

Consequences:

- **R-2 (DELID flag).** In a debug build, every restart fails the assertion. In a release build, the row comes back with `VALID_DELID` and a garbage DELID.
- **D-2b (INSID flag).** INSID becomes the DDL transaction's MVCCID instead of `ALL_VISIBLE`. If vacuum already passed that log block before the crash, nothing clears it.

Precedents that strip exactly these flags:

- `locator_update_force`, `UPDATE_INPLACE_OLD_MVCCID` branch ([locator_sr.c:7787-7815](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/transaction/locator_sr.c#L7787-L7815)), clears `VALID_DELID` unless `MVCC_IS_HEADER_DELID_VALID`.
- #8690's `locator_rebuild_record_in_latest_rep` (release/11.4 PR head `182431bea7`, [locator_sr.c:12708-12745](https://github.com/CUBRID/cubrid/blob/182431bea7e7af4b3d6f8d1f16dd7ac68bcda914/src/transaction/locator_sr.c#L12708-L12745)) clears `VALID_DELID` the same way. It also clears `VALID_INSID` when INSID is `MVCCID_ALL_VISIBLE`.

### Which writers can produce a user `REC_BIGONE` on develop

The OOS specification (`OOS-CONTEXT.md`, bigone rejection, accepted 2026-11-09) rejects any non-system row laid out by `heap_attrinfo_transform_to_disk_internal` that would need `REC_BIGONE` ([heap_file.c:15785-15794](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/storage/heap_file.c#L15785-L15794)). CHAR is variable-length there (CBRD-26663). The specification names the writers that skip this layout:

- SA compactdb (CBRD-27924);
- HA replica apply, which stores the master image, and the master itself cannot produce such a row;
- system-class and class-object records, which cannot be partitioned.

Runtime checks below confirm that SQL paths cannot make the precondition and that SA `compactdb` can. The SA writer calls `desc_obj_to_disk` and `heap_update_logical` directly ([compactdb.c:741](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/executables/compactdb.c#L741)).

D-2b on release/11.4 needs no compactdb. There, the precondition comes from `ALTER ... CHANGE`, which runs `heap_object_upgrade_domain` → `locator_update_force (UPDATE_INPLACE_OLD_MVCCID)` on a vacuumed `REC_BIGONE` row that now fits in a page. This is the path CBRD-28463 documents. Vacuum cannot create the state on `REC_NEWHOME`: it clears `VALID_INSID` there and keeps it only on `REC_BIGONE`.

## Runtime evidence

Harness: [wt1109-evidence/probe/crash_case.sh](wt1109-evidence/probe/crash_case.sh), adapted from the #8690 delta harness. It runs in CS mode, because SA never logs MVCC inserts:

1. `createdb`, then start the server.
2. `csql -C` setup and optional sleeps.
3. Optional SA `compactdb` and an optional `csql -C` mid step.
4. The DDL, followed by `COMMIT`.
5. `kill -9 cub_server`.
6. Restart, then the `csql -C` check and `checkdb -C`, then a server stop and `checkdb -S`.

Headers are read in SA mode under gdb at three points, before the DDL, at crash recovery and after restart. [mkgdb.sh](wt1109-evidence/probe/mkgdb.sh) generates the breakpoint script per source tree. On the release build, headers are decoded from the stopped volume with [decode_hdr.py](wt1109-evidence/probe/decode_hdr.py). Raw outputs are in `/home/vimkim/temp/cbrd-28274-r2/out/`. Curated copies are in [wt1109-evidence/out/](wt1109-evidence/out/). `flag` is the 5-bit record flag: 0x1 INSID, 0x2 DELID, 0x4 PREV_VERSION, 0x8 HAS_OOS. `rtype` 2 is `REC_HOME` and 5 is `REC_BIGONE`.

| Case (develop unless noted) | Setup | Header before DDL | Result after `kill -9` |
|---|---|---|---|
| `dev_a_drop` | 10 × `CHAR(2048)` rows (11.4 F1 shape), DROP the CHAR columns, REORGANIZE | `rtype=2 flag=0x1` (no BIGONE; CHAR is variable on develop) | restart 0, values identical, checkdb 0 |
| `dev_b_oos` | `VARCHAR STORAGE FORCE_INLINE` incompressible 17,000 B value; `BIT(140000)` | INSERT rejected: "size (17064 bytes) exceeds the maximum record size (16236 bytes)"; BIT: 17540 B rejected | no row to move |
| `dev_c_nocompact` (control) | `ADD COLUMN d VARCHAR(30000) DEFAULT '<21,000 random chars>'` (lazy default), REORGANIZE | `rtype=2 flag=0x1` | restart 0, checkdb 0 |
| **`dev_c_compact`** | same, then SA `cubrid compactdb -S -v r1109 dba.t dba.t__p__p0`, REORGANIZE | **`rtype=5 flag=0x7 insid=3`** (user `REC_BIGONE`) | **SA recovery, `cub_server` restart (exit 1) and SA checkdb (exit 254) all abort: `heap_file.c:23454: heap_rv_mvcc_redo_insert: Assertion '!(record_flags & OR_MVCC_FLAG_VALID_DELID)' failed`**. Every restart repeats it; the database cannot be opened by a debug build. |
| `dev_c_compact_nokill` (control) | as `dev_c_compact`, clean `server stop` instead of `kill -9` | `rtype=5 flag=0x7` | redistributed rows on disk: **`rtype=2 flag=0xb insid=3 delid=0`** (HOME with VALID_DELID and VALID_INSID=ALL_VISIBLE). UPDATE/DELETE on them succeed; checkdb 0 ([dml_after.sh](wt1109-evidence/probe/dml_after.sh)). Harm needs a crash. |
| **`dev_c_compact_release{1,2}`** | as `dev_c_compact`, **release** build | — | restart 0, values identical, checkdb 0 (2/2). Volume headers: the 3 rows of partition `q1` have **`flags=0x0b`/`0x0a` with `delid=16777442 (0x10000e2)`**, stack garbage; the 2 rows of `q0` got `delid=0`. Run 1 also kept `insid=7` (the DDL transaction). |
| **`dev_d2_compact_change`** (D-2b) | compactdb `REC_BIGONE` → `ALTER TABLE t CHANGE v v BIGINT` → REORGANIZE + 100k-row filler, 20 s sleep → `kill -9` | after CHANGE: `rtype=2 flag=0x9 insid=3` | after redo: `flag=0x9 insid=8`; checkdb -C and -S exit 254 at `vacuum.c:7916` assertion; server log: `Found not vacuumed HEAP record with oid=0\|4993\|1, ... insert_id=8, delete_id=missing, oldest_mvcc_id=11` |
| **`r114_d`** (release/11.4, D-2b) | 10 × `CHAR(2048)`, DROP CHAR columns, filler, 20 s vacuum → `ALTER TABLE t CHANGE v v BIGINT` → REORGANIZE + filler, 20 s → `kill -9` | after CHANGE: `rtype=2 flag=0x1 insid=3` | after redo: `flag=0x1 insid=11`; checkdb -C and -S exit 254 at `vacuum.c:7392`; `Found not vacuumed HEAP record ... insert_id=11, ... oldest_mvcc_id=14`. Same result as CBRD-28463. |

### Release-build consequence (inference, not executed)

A row restored with `VALID_DELID` and a garbage DELID looks deleted by transaction 16777442. `mvcc_satisfies_snapshot` ([mvcc.c:156](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/transaction/mvcc.c#L156)) keeps it visible only while that MVCCID is in or after the snapshot's active range. Once the database's lowest active MVCCID passes it, the row returns `TOO_OLD_FOR_SNAPSHOT` and disappears from every query. In the observed runs that happens after about 16.7 million more transactions. The value is uninitialized stack memory. A smaller value would hide the row right after restart, and zero (seen on `q0`) is harmless. This consequence was not driven to the point of invisibility.

## What remains open

- Whether R-2 stays reachable once CBRD-27924 makes SA compactdb honor the bigone guard. The specification lists no other user `REC_BIGONE` writer, so the defensive fix in `heap_prepare_oos_record` may then be hardening, not a live defect. [CBRD-28536](https://jira.cubrid.org/browse/CBRD-28536) (Confirmed, the REC_BIGONE survey) reaches the same conclusion: for user tables only SA `compactdb -S` remains. It plans to remove that path. Triage should decide whether to fold this into CBRD-27924, raising its impact from a placement difference to a crash-recovery failure, or keep it as a separate issue.
- `heap_rv_mvcc_redo_insert` builds the header from an uninitialized `MVCC_REC_HEADER` (pre-existing, both branches). With a correct logger, no logged flag word should ever carry `VALID_DELID`, but the redo still has no defense against garbage.
- Not run: HA replica, the release-build invisibility after the MVCCID passes the garbage value, and REMOVE PARTITIONING or COALESCE (REORGANIZE only; all three share `redistribute_partition_data`).
