# Code review: CUBRID PR #8839 at `ca127dd6ed` (CBRD-28259), attempt 2

**Goal.** This is the second round of the cubrid-pr-flow self-review gate for [CUBRID/cubrid#8839](https://github.com/CUBRID/cubrid/pull/8839), "Load partitions with batch inserts in server-side loaddb". This round reviews the fix commit for the attempt-1 finding F1, and the full PR at the new head.

**Most consequential result.** F1 is fixed. No new defect was found.
- When errors are filtered, the per-row path now uses `SINGLE_ROW_INSERT`. Each skipped row's unique statistics are then rolled back with that row's system operation.
- On the head debug build, every unique index matched the actual rows after `-670`-filtered loads into partitions and ordinary tables. This includes rows where one unique index succeeded and a later one failed, NULL keys, a rolled-back load, a crash after commit, and a crash in the middle of a load.
- The fix also corrects the same inflation in ordinary tables, which existed before this PR.
- What remains is non-blocking:
  - The PR description is out of date.
  - Ordinary-table loads that filter `-670` are about 20% slower in a debug measurement. This is the cost of correct statistics, the same cost partitions already had on base.
  - Three notes from attempt 1 are carried over.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no. The fix has execution evidence on head, and both reviewers' source chains agree. The open items are minor and do not need to be resolved before merge.
- **Findings:** P0 0, P1 0, P2 0, P3 0 confirmed. Minor, non-blocking items: M1 to M4 below.
- **Attempt-1 finding F1 [P2]:** fixed and verified at `ca127dd6ed` (see "F1 fix verification").

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid, PR #8839 (draft, open), `CBRD-28259` → `develop` |
| Base = merge base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Previous reviewed head | `1200a78d99c76a1b2e68048578357675b6b7d8cb` ([attempt-1 report](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28259/code-review-pr8839-1200a78/report.md)) |
| Head | `ca127dd6ed8299fe5844b3c47ffc44c6d8f1cfc1` (child of `1200a78d99`) |
| Full comparison | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 ca127dd6ed8299fe5844b3c47ffc44c6d8f1cfc1`. Changes `src/loaddb/load_server_loader.cpp` and `src/loaddb/load_server_loader.hpp` (11 lines added, 32 removed). Patch sha256 `4b3ad96e…4537`. |
| Incremental comparison | `git diff 1200a78d99c76a1b2e68048578357675b6b7d8cb ca127dd6ed8299fe5844b3c47ffc44c6d8f1cfc1`. Changes `src/loaddb/load_server_loader.cpp` only (5 lines added, 2 removed). Patch sha256 `39d4308a…0500`. |
| Snapshot time | 2026-11-30T23:34+09:00. Base and head were rechecked before publication. |

## What the fix changes

[`load_server_loader.cpp:1008-1017`](https://github.com/CUBRID/cubrid/blob/ca127dd6ed8299fe5844b3c47ffc44c6d8f1cfc1/src/loaddb/load_server_loader.cpp#L1008-L1017), in `flush_records ()`:

```cpp
const int row_op_type = insert_errors_filtered ? SINGLE_ROW_INSERT : op_type;
... locator_insert_force (..., row_op_type, &m_scancache, ...);
```

The stale comment "we disable the unique optimization" was also replaced with an accurate one. This resolves the attempt-1 note about that comment.
- **Errors filtered:** the per-row path uses `SINGLE_ROW_INSERT` for all classes.
- **HA enabled and no errors filtered:** the per-row path keeps `op_type` (`MULTI_ROW_INSERT`), as in attempt 1.
- **Batch path:** unchanged.

## F1 fix verification

**Why it is correct (source, level 3, both reviewers independently).**
1. With `SINGLE_ROW_INSERT`, `locator_add_or_remove_index_internal` passes `unique_stat_info = NULL` (`locator_sr.c:10334-10341`). `btree_fix_root_for_insert` then adds the increment to the transaction's own statistics and writes an `RVBT_MVCC_INCREMENTS_UPD` undo record (`btree.c:33153-33175`, `log_tran_table.c:3894-3928`). This happens once per insert because of the `is_first_try` guard (`btree.c:33048`).
2. `log_sysop_abort` → `log_rollback` → `log_rollback_record` runs that logical undo, `btree_rv_update_tran_stats` (`log_manager.c:4291, 7777-7783, 8157-8192`, `btree.c:23369`). This reverts the in-memory transaction statistics for every index the failed row counted, including an index whose insert succeeded before a later unique index failed. The B-tree undo of an insert does not touch the statistics (`btree.c:36736-36741`), so nothing is reverted twice.
3. The scan cache's `m_index_stats` stays all-zero on this path. `stop_scancache ()` publishes nothing (`btree_unique.cpp:112-121`, `log_tran_table.c:3938-3941`), so nothing is counted twice.
4. At commit, the transaction's net change is applied to the global statistics under the per-B-tree mutex (`log_tran_table.c:4645, 5546`). Restart treats `RVBT_MVCC_INCREMENTS_UPD` as a no-op (`log_recovery.c:285`).

**Execution (coordinator, level 5).**
- Builds: head debug `11.5.0.3141-ca127dd`; base debug `11.5.0.3139-7bfcaf7`, retained from attempt 1.
- Each load ran `cubrid loaddb -C -u dba -d <obj> --error-control-file=<file containing -670> <db>`.
- Each case compared `SHOW ALL INDEXES HEADER` with a full-scan `COUNT(*)`, using the `WHERE v IS NOT NULL` filter.

| Case | Actual rows | Index header (Num_oids / Num_nulls / Num_keys) | Attempt-1 head `1200a78d99` |
|---|---|---|---|
| Partition `to__p__p1`, 1000 rows + 10 duplicate PKs | 1000 | `pk_to_id` 1000 / 0 / 1000 | 1010 / 0 / 1010 |
| Ordinary `tn`, same input | 1000 | `pk_tn_id` 1000 / 0 / 1000 | 1010 / 0 / 1010 (also on base) |
| Ordinary `tu (id PK, u UNIQUE)`, 1000 rows + 10 rows with new id and duplicate u + 10 rows with duplicate id and new u | 1000 | `pk_tu_id` and `u_tu_u` both 1000 / 0 / 1000 | not run |
| Partition `tpu__p__p0`, PK (id, u) and UNIQUE (u), new PK with duplicate u, and both duplicated | 1000 | both 1000 / 0 / 1000 | not run |
| Ordinary `tw (id PK, u UNIQUE, w UNIQUE)`, with NULL u, a duplicate w after NULL or new u, and a duplicate u | 1010 (`COUNT(u)` 1000) | `pk` 1010/0/1010, `u` **1010/10/1000**, `w` 1010/0/1010 | not run |
| Partition `tpw__p__p0`, 3 unique indexes, same pattern | 1020 | all three 1020 / 0 / 1020 | not run |
| Rollback: partition `tpr__p__p0` and ordinary `trb`, with 5 filtered duplicates and then an unfiltered error (-1109 or NOT NULL) | 0 | all 0 / 0 / 0 | not run |
| Crash after commit: `kill -9` on the verified `cub_server` PID, then restart | unchanged | all headers unchanged | not run |
| Crash mid-load: 400,010-row `tk` load with `-670`, `kill -9` after 4 s, then restart | 174,080 (17 committed batches of 10,240) | `pk_tk_id` and `u_tk_u` 174080 / 0 / 174080 | not run |
| `cubrid checkdb -S` (all classes) after the loads and after the crash restarts | | exit 0. Attempt 1 head and base: exit 1 with `-699` on `tn`. | |
| `cubrid checkdb -C` | | exit 0 | |

Attribution: the only behavioral change between `1200a78d99` and `ca127dd6ed` is `row_op_type`. `tn` and `to__p__p1` went from 1010 to 1000 with identical input.

## Safety facts and effects outside the diff

| ID | Fact | Owner | Evidence | Status |
|---|---|---|---|---|
| SF1 | A system-operation abort reverts the failed row's per-index statistics on the worker's own transaction record | Both | Level 3 (both reviewers); level 5 on head (all rows of the table above) | Holds |
| SF2 | The B-tree undo of an insert does not change the statistics, so nothing is reverted twice | Both | `btree.c:36736-36741`, level 3; level 5 via exact headers | Holds |
| SF3 | `m_index_stats` stays zero on the filtered path and is published as a no-op | Both | `locator_sr.c:10334-10341`, `btree_unique.cpp:112-121`, level 3; level 5 (no double count) | Holds |
| SF4 | Concurrent loader workers commit their net changes serialized per B-tree | Concurrency/HA | `log_tran_table.c:5396, 5546`, `load_session.cpp:185`, level 3. The `tk` and `tp*` loads ran 20 to 40 batches through the worker pool with exact results. Duplicates were not spread across concurrent batches. | Holds; limited execution |
| SF5 | Restart leaves committed statistics exact and discards a loser's statistics | Both | `log_recovery.c:285`, level 3; level 5 (both crash cases) | Holds |
| SF6 | HA replication items and their LSAs do not depend on `op_type` | Concurrency/HA | `locator_sr.c:~10467-10497`, `replication.c:461-465, 814`, level 3 | Holds by source; HA was not run |
| SF7 | `SINGLE_ROW_INSERT` changes no unique-check timing, heap or OOS, or locking behavior on this path | Both | `btree.c:32916, 33153`, `heap_file.c:6917`, `locator_sr.c:7102`, level 2-3 | Holds |

**Behavior change for ordinary classes.** Before this commit, ordinary tables loaded with `-670` filtered used `MULTI_ROW_INSERT` per row. That inflated their unique statistics on both base and attempt-1 head. They now use `SINGLE_ROW_INSERT`, which gives exact statistics plus one extra undo-only log record per unique index per row.
- Coordinator timing, debug builds, one run on each of two tables: an ordinary table with PK and one UNIQUE, 200,000 rows plus 100 filtered duplicates.

  | Build | `tp1` | `tp2` | Primary key statistics |
  |---|---|---|---|
  | head | 5.19 s | 5.36 s | 200,000 (exact) |
  | base | 4.27 s | 4.38 s | 200,100 (inflated by the 100 skipped rows) |

- This is an indicative cost of about 20%, not a release-build measurement. It applies only when `-670` is filtered. Default loads (HA off, nothing filtered) still take the unchanged batch path.

## Minor and non-blocking items

- **M1 (PR description, non-blocking).** The description is out of date in three places:
  - It says the per-row path drops `SINGLE_ROW_INSERT` and uses `MULTI_ROW_INSERT`.
  - It says the results do not change.
  - It says ordinary tables run the same code with no timing difference.

  After `ca127dd6ed`, `-670`-filtered loads use `SINGLE_ROW_INSERT` for every class. Their unique statistics are now exact, which fixes the pre-existing inflation in ordinary tables. Those loads are slower, about 20% in the debug measurement above. Suggested action: update Implementation and Remarks to say this. The commit message already says it.
- **M2 (P3 risk, carried from attempt-1 N3, pre-existing, source only).** `has_errors_filtered_for_insert ()` matches only `-670` (`locator_sr.c:16925-16934`), not `-886` (`ER_UNIQUE_VIOLATION_WITHKEY`).
  - `-886` is raised only with the hidden, deprecated parameter `print_key_value_on_unique_error=yes`.
  - If only `-886` is filtered, the batch path aborts the whole batch on one duplicate, drops that batch's rows, and publishes the scan-cache statistics.
  - This is pre-existing for ordinary classes. For partitions, base always used the per-row `SINGLE_ROW_INSERT` path, so this PR extends the condition to partitions.
  - Suggested fix: also match `ER_UNIQUE_VIOLATION_WITHKEY`.
  - Not reproduced. Both reviewers raised it (locator-storage SR-1, concurrency-ha R1).
- **M3 (P3, carried from attempt-1 N1, outside the diff).** The comment "before any worker routes a row to a child heap" and the BU lock fan-out to all partitions at `load_server_loader.cpp:405-431` are out of date.
- **M4 (note, carried from attempt-1 N2).** Partition batch loads now use bulk page logging and emit no CDC supplemental INSERT records, the same as ordinary tables.

## Coverage and verification

See [coverage.md](coverage.md).
- **Shared challenge question.** Both seats answered it independently: Locator/storage (opus) and Concurrency/HA (sonnet). Question: "With `row_op_type = insert_errors_filtered ? SINGLE_ROW_INSERT : op_type`, are unique statistics exact after filtered failures … and does SINGLE_ROW_INSERT change anything else on this path?"
- **Answers.** Both answered yes by source and found nothing else of consequence. Neither had execution evidence on head; the coordinator supplied it (table above).
- **Checks run:**
  - head `just build-and-install` (debug_gcc): build passed. The first install was refused (exit 75) by a leftover `cub_master` from this checkout's attempt-1 probe. I stopped it by its verified PID and retried; the install passed.
  - Probe sets `coordinator/probe` and `coordinator/probe2`: passed (all tables above).
  - `coordinator/perf-head` and `coordinator/perf-base`: timing as shown.
  - `checkdb -S` and `-C`: exit 0.
- **Not run:**
  - HA replication (source only, SF6).
  - Concurrent workers with duplicates spread across concurrently running batches (source only, SF4).
  - Release-build performance.
  - The `-886` scenario (M2).

## Unverified risks and dropped candidates

- **Locator/storage:** 0 candidates. 1 source-only risk (SR-1, which became M2). 3 hypotheses rejected with evidence.
- **Concurrency/HA:** 0 candidates. 2 source-only risks: R1, which became M2, and R2, the log-volume note covered by the coordinator timing. 7 hypotheses rejected with evidence.
- No material unverified risk remains.

## Budget accounting

- **Mode:** bounded default. No explicit user limit and no hard cap was enforced; targets were set in the prompts only.
- **Agents:** 2, with no retries.
  - Locator/storage (opus): about 38 tool calls, 115k tokens, about 4.5 min.
  - Concurrency/HA (sonnet): about 74 tool calls, 221k tokens, about 8.3 min.
- Both were within the targets of about 80 calls and about 25 min.
- **Coordinator:** one incremental build, three probe sets, adjudication, and publication. Usage was not measured separately. Account-level telemetry cannot attribute usage per agent while other sessions are active.

## Artifacts

- Run directory, local: `/home/vimkim/.local/state/cubrid-pr-flow/runs/review-8839-ca127dd6ed-a2/`. It holds the manifest, patches, `build.log`, `install.log`, the reviewer reports, and the coordinator probes with their raw outputs.
- Published copies sit next to this report: `manifest.md`, `coverage.md`, `reviewers/locator-storage.md`, `reviewers/concurrency-ha.md`.
