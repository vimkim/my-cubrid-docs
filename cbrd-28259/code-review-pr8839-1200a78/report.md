# Code review: CUBRID PR #8839 (CBRD-28259) at head `1200a78d99`

**Goal.** Self-review gate (cubrid-pr-flow, attempt 1) of [CUBRID/cubrid#8839](https://github.com/CUBRID/cubrid/pull/8839), "Load partitions with batch inserts in server-side loaddb", at a pinned snapshot.

**Most consequential result.** One confirmed P2 regression. When `loaddb -C` loads a partition with `-670` (unique violation) in the error control file, every skipped duplicate row is still counted in the partition's unique-index statistics. The base revision counted these rows correctly for partitions. Reproduced on head and compared with base, both as debug builds.

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | `changes-required` |
| Confirmed findings | P0 0, P1 0, P2 1, P3 0 |
| Coverage | complete for every changed path; see [coverage.md](coverage.md) |
| Follow-up review required | **no**. No unresolved material risk remains. The fix for F1 will produce a new head, which needs the normal delta review of `flush_records ()` and its unique-statistics path. |

## Snapshot

| Field | Value |
|---|---|
| Repository | CUBRID/cubrid, PR #8839, base branch `develop`, head branch `CBRD-28259` |
| Base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Merge base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` (same as base) |
| Head | `1200a78d99c76a1b2e68048578357675b6b7d8cb` |
| Comparison | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 1200a78d99c76a1b2e68048578357675b6b7d8cb` |
| Patch | 2 files, +7/−31, sha256 `69ff378e76c9a507a118e5955d8449a170e4e21154e567340d039f90a78ef286` |
| Snapshot time | 2026-11-30 21:18 KST. Base and head were rechecked unchanged before publication. |

Changed paths: `src/loaddb/load_server_loader.cpp`, `src/loaddb/load_server_loader.hpp`.

## What the change does

`server_object_loader::flush_records ()` now always passes `DB_NOT_PARTITIONED_CLASS`. The branch condition for the per-row path goes back to `insert_errors_filtered || !HA_DISABLED ()`. As a result:

- **HA off, no filtered unique error.** A batch for a partition goes through `locator_multi_insert_force ()`, as it did before the OOS merge (`68a9c7766f`). The base used per-row inserts.
- **HA on, or `-670` filtered.** The per-row path uses `m_scancache` with **`MULTI_ROW_INSERT`** for partitions too. The base used a new pruning context and **`SINGLE_ROW_INSERT`** for each partition row.
- `m_pruning_type` and its computation in `start_attrinfo ()` are removed.

## Confirmed findings

### F1 [P2] Filtered unique violations inflate a partition's unique-index statistics

- **Location.** [`load_server_loader.cpp:1006-1017`](https://github.com/CUBRID/cubrid/blob/1200a78d99c76a1b2e68048578357675b6b7d8cb/src/loaddb/load_server_loader.cpp#L1006-L1017), `server_object_loader::flush_records ()`. The removed base line was `const int row_op_type = pruning_type == DB_NOT_PARTITIONED_CLASS ? op_type : SINGLE_ROW_INSERT;` (base `load_server_loader.cpp:1010`).
- **Preconditions.**
  - `cubrid loaddb -C` into a partition (`<table>__p__<name>`) that has a unique index or primary key.
  - The error control file (`-e` / `--error-control-file`) contains `-670`, so `has_errors_filtered_for_insert ()` is true.
  - The input contains rows that violate the unique key.
  - HA on or off does not matter here.
- **Mechanism.**
  1. The per-row path now passes `MULTI_ROW_INSERT` and `&m_scancache` for partitions. `locator_add_or_remove_index_internal ()` therefore hands B-tree insertion the scan cache's in-memory `m_index_stats` entry ([`locator_sr.c:10334`](https://github.com/CUBRID/cubrid/blob/1200a78d99c76a1b2e68048578357675b6b7d8cb/src/transaction/locator_sr.c#L10334)).
  2. `btree_fix_root_for_insert ()` adds the key and row increment to that entry ([`btree.c:33162`](https://github.com/CUBRID/cubrid/blob/1200a78d99c76a1b2e68048578357675b6b7d8cb/src/storage/btree.c#L33162)). This happens before the leaf-level duplicate check, which then returns `ER_BTREE_UNIQUE_FAILED` without reverting the increment.
  3. `log_sysop_abort ()` undoes the logged heap and index changes for the row. The in-memory increment is not logged, so it stays.
  4. `stop_scancache ()` publishes `m_index_stats` with `logtb_tran_update_unique_stats ()` ([`load_server_loader.cpp:1430`](https://github.com/CUBRID/cubrid/blob/1200a78d99c76a1b2e68048578357675b6b7d8cb/src/loaddb/load_server_loader.cpp#L1430)). The commit makes the inflated values durable in the B-tree root header.
  5. Under `SINGLE_ROW_INSERT` (the base partition path), the increment goes straight to the transaction's statistics with an undo record, so the row's `log_sysop_abort ()` reverts it.
- **Reproduction (coordinator, executed on both revisions).**
  - Builds: debug_gcc preset, CS mode, HA off. Head from `/home/vimkim/gh/cb/CBRD-28259-pr-8839` at `1200a78d99`. Base from a detached worktree at `7bfcaf7c8c`. Each database was served by the `cub_server` of its own revision, checked through `/proc/<pid>/exe`.
  - Schema:
    ```sql
    CREATE TABLE tn (id INT PRIMARY KEY, k INT, v VARCHAR);
    CREATE TABLE "to" (id INT PRIMARY KEY, k INT, v VARCHAR)
      PARTITION BY RANGE (id) (PARTITION p0 VALUES LESS THAN (1000), PARTITION p1 VALUES LESS THAN MAXVALUE);
    ```
  - Input `to_p1_dup.obj`: `%class to__p__p1 ([id] [k] [v])`, ids 1000–1999 with 9000-character random values, then ids 1000–1009 again as duplicates. `tn_dup.obj` has the same shape for `tn` (ids 0–999 plus 10 duplicates). The error control file holds the single line `-670`.
  - Command: `cubrid loaddb -C -u dba -d to_p1_dup.obj --error-control-file=ign_670 <db>`. On both revisions it prints `Total 1000 object(s) inserted, 0 object(s) failed.` with exit code 0.
  - Results:

    | Check | Expected | Base `7bfcaf7c8c` | Head `1200a78d99` |
    |---|---|---|---|
    | `SELECT COUNT(*) FROM to__p__p1` (uses unique statistics) | 1000 | 1000 | **1010** |
    | `... WHERE v IS NOT NULL` (full scan) | 1000 | 1000 | 1000 |
    | `SELECT COUNT(*) FROM "to"` | 2000 | 2000 | **2010** |
    | `SHOW INDEX HEADER OF to__p__p1.pk_to_id`: Num_oids / Num_keys | 1000 / 1000 | 1000 / 1000 | **1010 / 1010** |
    | Same headers for `to__p__p0` (batch path, no duplicates) | 1000 / 1000 | 1000 / 1000 | 1000 / 1000 |
    | `tn` (ordinary class) `COUNT(*)` and header | 1000 | **1010** | **1010** |

  - A second head-only run on a LIST partition (`tl__p__a`, `PRIMARY KEY (id, k)`, 10 duplicates filtered) gave the same result: `COUNT(*)` 1010 against a full-scan count of 1000.
  - SA-mode `cubrid checkdb -S` on the head database reports `-699` for the ordinary class `tn`: "the number of OIDs in the unique hierarchy: 1000 does not equal the number of OIDs: 1010 found in the unique B+tree root statistics". Run with `-i` on `dba.to__p__p1` alone, it exits 0. The partition's inflated statistics therefore go **undetected** by `checkdb`.
- **Attribution.** The PR introduces this for partitions: the base gives correct partition statistics, and head does not. Ordinary classes show the same inflation on both revisions. That is a pre-existing defect on the shared row path (the path dates from CBRD-23315, `276d0eb9dc`), and this PR now extends it to partitions.
- **Impact.**
  - Stored rows are correct.
  - `SELECT COUNT(*)` on the partitioned table or the partition returns too large a result, permanently. The query uses the unique statistics, and the commit makes the wrong values durable.
  - The optimizer and `SHOW INDEX` see wrong cardinality.
  - `checkdb` does not flag it for partitions.
  - Under HA the master's statistics differ from the slave's, because the slave applies rows itself.
- **Suggested fix.**
  - In the per-row branch, pass `SINGLE_ROW_INSERT` when `insert_errors_filtered` is true. HA alone can keep `MULTI_ROW_INSERT`, because an unfiltered unique error fails the whole load. This also fixes ordinary classes.
  - Alternatively, save and restore the row's `m_index_stats` entries when the insert fails.
  - Fix the comment at `:1008` ("we disable the unique optimization"), which does not describe the code.
  - Add a regression check that compares `COUNT(*)` or `SHOW INDEX HEADER` with a full-scan count after a `-670`-filtered load into a partition.
- **Evidence level.** 5: reproduced with the running database and utility on both revisions.
- **Independent sources.** The Concurrency/HA reviewer derived it from source (CH-1). The Greptile review on the PR flags the same mechanism. The coordinator reproduced it. The Locator/storage reviewer's safety fact S4 ("unique statistics correct after the filtered per-row path") is **refuted** by this run. It assumed that the abort of a B-tree insert undoes the increment, but in the duplicate case no insert happened.

## Safety facts and effects outside the diff

| ID | Fact that makes the change safe | Owner | Evidence | Result |
|---|---|---|---|---|
| S1 | Both flush paths insert only into `m_scancache.node.hfid` / `class_oid`, which is the class named in the load file. With `DB_NOT_PARTITIONED_CLASS`, `locator_insert_force ()` never changes the destination. | Locator/storage | Level 3 (source); level 5 (no row of `tr__p__p0` landed in `tr__p__p1`) | Cleared |
| S2 | Every queued row passed `partition_check_record_for_partition ()` in `finish_line ()`. Rows for the root class fail with -1395. A failure to load the pruning context fails the session. | Both reviewers (shared question) | Level 3; level 5: a wrong-partition row gives -1109, the root class gives -1395, and hash partitions with `-1109` filtered loaded 509+525+481+485 = 2000 rows | Cleared |
| S3 | OOS values go to the loaded partition's OOS file on both paths. | Both | Level 5: `SHOW HEAP OOS` shows 1000 OOS records each in `to__p__p0` and `to__p__p1`, and none for the root `to`. Values match by length and sum | Cleared |
| S4 | Unique statistics stay correct on every path. | Both (disagreed) | Level 5 | **Refuted on the filtered per-row path (F1).** Holds on the batch path (`to__p__p0`: 1000/1000) |
| S5 | No lock is lost. The removed pruning block's only lock call (`lock_subclass` IX) was dead under BU, and workers borrow the session's BU lock. | Concurrency/HA | Level 3 | Cleared |
| S6 | HA replication items carry the same class OID, name and key as before, because `real_class_oid` equals the partition on both revisions. Aborted rows' items are dropped by `repl_log_abort_after_lsa ()`. | Concurrency/HA | Level 3 | Cleared, from source only |
| S7 | Abort and crash recovery of a batch into a partition use the same code as ordinary classes and the pre-OOS loader (sysop, bulk page logging, postponed heap append). | Locator/storage | Level 3 | Cleared from source. No crash probe was run |
| S8 | `checkdb -C` on head after all loads exits 0. | Coordinator | Level 5 | Holds, but it does not detect F1 |

## Unverified risks and non-blocking notes

- **N1 (P3, outside the diff, pre-existing).** The class installer at `load_server_loader.cpp:405-431` takes BU on every partition when the load names the root class. Its comment says "before any worker routes a row to a child heap". No row is routed: `finish_line ()` rejects root rows with -1395. The comment is stale, and the lock fan-out is broader than needed. Both reviewers raised this (CF-1, CH-2).
- **N2 (note, not a defect).** In the batch path, partitions now use bulk page logging, the same as ordinary classes and the pre-OOS loader. Such loads emit no CDC/flashback supplemental INSERT records for partitions, where the base emitted them per row. Ordinary tables already behave this way. Source only (Concurrency/HA R-1).
- **N3 (pre-existing).** `has_errors_filtered_for_insert ()` checks only `-670`, not `-886` (`ER_UNIQUE_VIOLATION_WITHKEY`).
- **Reviewer correction.** The Locator/storage reviewer stated that every primary key on a partitioned class is a global index with a shared BTID. `SHOW INDEX HEADER` shows distinct BTIDs per partition for `pk_to_id`, so these primary keys are local. This does not affect any conclusion.

## Coverage and verification

See [coverage.md](coverage.md). Every changed hunk has an owner, and the shared question was answered independently by both reviewers.

Checks run by the coordinator:

| Check | Revision | Result |
|---|---|---|
| `just configure-build-and-install` (debug_gcc) | head | passed |
| Same build in a detached base worktree, with the `cubridmanager` and `cubrid-jdbc` submodules deinitialized to match head | base | passed |
| `loaddb -C` batch loads: hash (4 partitions, `-1109` filtered), range p0 and p1, list b | head | passed: row counts, values and partition placement correct |
| `loaddb -C` with OOS-sized incompressible values | head | passed: OOS files only in the partitions |
| Root-class load / wrong-partition row | head | rejected with -1395 / -1109 as intended |
| `-670`-filtered load with duplicates (F1) | head and base | head inflated (1010), base correct (1000) |
| `checkdb -C` | head | exit 0 |
| `checkdb -S` (all classes / `dba.to__p__p1` only) | head | exit 1 (`-699` on `tn`, pre-existing) / exit 0 |

Not run: an HA end-to-end replication test, a crash-restart probe of a partition batch, and a CDC supplemental-log comparison. The PR body reports 74 passing ctest tests and release-build timings. The coordinator did not repeat them.

## Budget accounting

| Item | Value |
|---|---|
| Mode | Bounded default. No explicit user limit, no hard cap enforced; targets were set by prompt only. |
| Agents | 2 in-process subagents: Locator/storage (opus, about 44 tool calls, 141k tokens) and Concurrency/HA (sonnet, about 107 tool calls, 331k tokens). No retries. |
| Coordinator | 2 debug builds, 2 probe databases, adjudication and publication. Usage was not measured. |
| Envelope | Within the planned 2 reviewers plus coordinator reservation. Account-level usage attribution was unavailable. |

## Artifacts

- Run directory (local): `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8839-1200a78d99/`, with the manifest, patch, reviewer reports, and probe inputs and outputs under `coordinator/probe` and `coordinator/probe-base`.
- Reviewer reports: [reviewers/locator-storage.md](reviewers/locator-storage.md), [reviewers/concurrency-ha.md](reviewers/concurrency-ha.md).
