# Code review: CUBRID/cubrid#8956 (CBRD-28614): partition UPDATE reuses OOS chains

- **Request:** a self-review gate for `cubrid-pr-flow` (attempt 1). It reviews the pinned head for defects introduced or exposed by the PR, and reviews the linked TC PRs.
- **Result:** within the inspected scope, no P0–P3 defect is confirmed. Coordinator runtime replays confirm the PR's safety claims:
  - same-partition reuse
  - the copy on a partition move
  - rollback and savepoint rollback after reuse then move
  - ODKU and MERGE on partitioned tables
  - vacuum and checkdb

  Three non-blocking suggestions remain: hardening, a comment fix, and test additions.

## Verdict and follow-up

| Field | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings | P0 0 / P1 0 / P2 0 / P3 0 |
| Blocking | 0 |
| Non-blocking suggestions | 3 (S1–S3 below) |
| Follow-up review required | **no** |

**Why no follow-up is required:**
- Every changed path has an owner and a terminal result.
- Each material safety fact reached at least level 3 (complete source path argument). Every safety fact a replay could reach was replayed at level 4–5 against the pinned build: chain-file affinity, copy-before-delete, no early reclaim, no double reclaim, rollback, and HA marker emission.
- One residual risk stays at level 3: the replica applying a reuse marker into a partition row (R-HA-1). It reuses an unchanged, class-agnostic apply path. It is recorded below and does not block merge.
- A crash/restart replay was not run. The PR adds no new log record type, and the reclaim protocol (ADR-0008) is unchanged.

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR [#8956](https://github.com/CUBRID/cubrid/pull/8956) (head `vimkim/cubrid:CBRD-28614`, base `develop`) |
| base_sha | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` |
| head_sha | `10af6e1583bbef9b140d8c1178b62fd7cc40592b` |
| merge_base_sha | `64f49d205457b91858c125c99513f1e372ef15ef` |
| Comparison | `git diff 64f49d205457b91858c125c99513f1e372ef15ef 10af6e1583bbef9b140d8c1178b62fd7cc40592b` |
| Patch | 7 files, +266/−25, sha256 `d8b4747dc8e34ab496d4bc6379592d30debc47b4010bfa688b0c293fb8ce5c20`. No renames, binaries, or submodules. |
| Snapshot time | 2026-12-04T21:05:55+09:00. Base and head were rechecked as unchanged before publication. |
| TC PRs | [CUBRID/cubrid-testcases#4734](https://github.com/CUBRID/cubrid-testcases/pull/4734) (0 files) and [CUBRID/cubrid-testcases-private-ex#5463](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5463) (0 files) |

## What changed

1. [`locator_attribute_info_force`](https://github.com/CUBRID/cubrid/blob/10af6e1583bbef9b140d8c1178b62fd7cc40592b/src/transaction/locator_sr.c#L10162): `reuse_oos_stubs` is now set for every MVCC UPDATE. The old guard `pruning_type == DB_NOT_PARTITIONED_CLASS` is removed. Partitioned UPDATE, MERGE, increment, and ODKU now enter the reuse plan.
2. [`heap_oos_finalize_record`](https://github.com/CUBRID/cubrid/blob/10af6e1583bbef9b140d8c1178b62fd7cc40592b/src/storage/heap_oos.cpp#L305-L329) handles a disk stub in one of three ways:
   - **No reuse plan:** it rejects the stub as before (`ER_GENERIC_ERROR`).
   - **Same class as the destination:** it keeps the stub.
   - **Different class** (a partition move, or ODKU whose `attr_info` is the root): it reads the value through the stub ([`heap_oos_copy_reused_value`](https://github.com/CUBRID/cubrid/blob/10af6e1583bbef9b140d8c1178b62fd7cc40592b/src/storage/heap_oos.cpp#L190-L222)) and writes a new chain into the destination's OOS file.
3. `heap_pending_record::reuses_stubs ()` is new. The other changes are comment updates and unit tests:
   - HASH/RANGE/LIST reuse
   - a key change within one partition
   - a move
   - vacuum reclaim
   - HA items

## Confirmed findings

None.

## Non-blocking suggestions (minor, not defects)

| ID | Source | Suggestion |
|---|---|---|
| S1 | R2-01, R3-C1 (two independent reviewers) | **Hardening.** The same-class decision compares `attr_info->class_oid` ([heap_file.c:16071](https://github.com/CUBRID/cubrid/blob/10af6e1583bbef9b140d8c1178b62fd7cc40592b/src/storage/heap_file.c#L16071)) with the destination ([heap_oos.cpp:311](https://github.com/CUBRID/cubrid/blob/10af6e1583bbef9b140d8c1178b62fd7cc40592b/src/storage/heap_oos.cpp#L311)). Nothing asserts that the row that supplied `old_recdes` belongs to `attr_info->class_oid`. Every current route satisfies it: the executor restarts `attr_info` per row class, and ODKU uses the root, which is never a destination. Before this PR, a mismatch failed loudly. A future caller that broke the equality would keep a stub that names another file's chain. Suggested fix: a debug `assert` in `locator_update_force` after `heap_get_class_oid (oid)`, or derive the reused-stubs class from the row's own class. |
| S2 | R1-C2 | **Comment accuracy.** The comments at `heap_pending_record.hpp` (`set_reused_stubs_class`) and `heap_file.c:16066-16069` say the recorded class's OOS file holds the chains. For ODKU on a partitioned table the recorded class is the root, which owns no OOS file. The decision is still correct (root ≠ partition, so the value is copied), but the comments should state this case. |
| S3 | R1-C1/C3, R2-02/03, R3-C2 | **Test additions.** The coordinator replays below already exercise these paths at runtime. A regression test is still missing for each: (a) reuse, then a move, then vacuum reclaims the source chain once; (b) abort of a moving UPDATE whose `pending` reuses stubs; (c) ODKU on a partitioned table with an old row that holds OOS columns (the existing ODKU partition tests use inline `X'AB'` values); (d) the replica applying a reuse marker into a partition row through `xlocator_repl_force`. |

## Safety facts and effects outside the diff

| # | Safety fact | Owner | Pinned source | Evidence (level) |
|---|---|---|---|---|
| F1 | **Chain–file affinity.** A stub is kept only if its chain lives in the destination's OOS file. Otherwise the value is copied. | R1, R2, R3 | `heap_file.c:16071`, `heap_oos.cpp:311-318`, `query_executor.c:20109-20147` (per-row class restart), `locator_sr.c:7922/7952` | The gdb replay hits `heap_oos_copy_reused_value` exactly twice (len=6008) in `PartitionMoveWritesChainsInTheDestination` and 0 times in the same-partition tests (4) |
| F2 | **The copy reads C before anything can reclaim C.** `old_recdes` is the X-locked latest version. `locator_move_record` inserts into the destination before the MVCC delete of the source. An MVCC delete reclaims nothing eagerly. `oos_read` checks the identity stamp. | R2 | `locator_sr.c:7303/7334`, `heap_file.c:30113-30120`, `oos_file.cpp:2944-2975` | Source (3). SQL probe values are correct after a move (5). |
| F3 | **Exactly-once reclaim.** A same-partition reuse logs no drop for a shared chain. The source chain is reclaimed only by the vacuum REMOVE of the moved-out version. | R2, R3 (shared Q1) | `heap_oos.cpp:1092-1159`, `vacuum.c:2622-2775` | Both reviewers agree independently (3). `VacuumReclaimsOnlyTheChainAPartitionRowDrops` passes (4). SQL probe plus vacuum, then `checkdb -C` and `-S` rc 0, with no OOS or assert line in the server error log (5). |
| F4 | **Rollback.** Undo of a move deletes only the copied chain C′ (`RVOOS_INSERT` undo). The copy itself is read-only, so C survives. | R2, R3 | `heap_oos.cpp:318-339` | SQL probe (5): reuse then move in one transaction, then `ROLLBACK`; also a savepoint rollback of a move. Values equal the originals. |
| F5 | **HA master side.** A moved row emits no `RVREPL_OOS_REUSE`, because every column is `reused=false`, so `values.size()==reused.size()`. A same-partition reuse emits markers in attribute order under the partition class. | R1, R3 | `heap_oos.cpp:354-357` | `PartitionReplicatesReusedColumnsAsMarkersAndMovedOnesAsInserts` passes (4) |
| F6 | **HA replica side.** `xlocator_repl_force` finds `old_recdes` by key on the item's class (the partition), and `locator_fixup_oos_oids_in_recdes` copies the stub from the replica's own previous version. The path is class-agnostic and unchanged. | R3 | `locator_sr.c:9405-9460`, `locator_sr.c:17181-17260` | Source (3). **Not executed** (R-HA-1). |
| F7 | **No new log records or recovery indexes.** Copied chains use the existing `RVOOS_INSERT`. SA_MODE never reuses (`HEAP_UPDATE_IS_MVCC_OP` is false). | R2 | `heap_file.h:289-294` | Source (2–3) |
| F8 | **Memory, I/O, and ownership.** The copy buffer is `malloc`ed. It is owned by `pending` after `retain`, and freed on the failure branch otherwise. A move holds one copy per column, which is no more than the base path held. A same-partition update does no OOS I/O. | R1 | `heap_oos.cpp:200-222`, `heap_pending_record.cpp:52-75` | Source (3). Log volume, 5 × `n=n+1` on a ~24 KB OOS row in a LIST partition: Current_append moved from `(193\|9216)` to `(193\|10768)`, about 1.5 KB and no new log page (5). |
| F9 | **Representation and layout.** The plan is gated on `or_rep_id (old_recdes) == last_classrepr->id`. | R3 | `heap_file.c:14497-14530` | SQL probe (5): `ALTER TABLE ... ADD COLUMN v ... FIRST` on the partitioned table, then ODKU, a root UPDATE, and an UPDATE directly on `t3__p__p0`. All values are correct. |

## Coverage and verification

Coverage table: [coverage.md](coverage.md). Reviewer reports: [reviewer-systems-storage.md](reviewer-systems-storage.md), [reviewer-concurrency-recovery.md](reviewer-concurrency-recovery.md), [reviewer-ha-partition.md](reviewer-ha-partition.md).

Checks the coordinator ran (build `debug_gcc`, head `10af6e1583`, install prefix `~/.cub/install/CBRD-28614-pr-8956/debug_gcc`, scratch databases under the worktree's `.cub-workenv`):

| Check | Result |
|---|---|
| `just configure-build` (`debug_gcc`, `UNIT_TEST_OOS=ON`) | **Failed, pre-existing, not attributable to the PR.** `test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp:1048/1096/1431` call `heap_alloc_new_pages` with too few arguments. The PR does not touch these files (`git diff --quiet` over them is clean). The PR body says #8895 (CBRD-28605) fixes them. |
| `ninja -k 0` (keep going) | Everything else builds, including `test_oos_update_reuse_server`. |
| `ctest -R test_oos_update_reuse` | 6/6 passed (write 13, reclaim 6, rollback 4 gtests). |
| `ctest -E 'test_oos_vacuum_server\|test_oos_real_vacuum'` | **75/75 passed** (372.6 s). The 7 excluded tests are those whose binaries do not compile on develop. |
| gdb hit count on `heap_oos_copy_reused_value` | Move test: 2 hits, len=6008. Same-partition HASH/RANGE/LIST and key-change tests: 0 hits. All 3 tests OK. |
| SQL probe 1 (CS mode, LIST partitions) | Reuse log volume as in F8. Reuse then move then `ROLLBACK`: values intact. Savepoint rollback of a move: intact. Committed moves p0→p1→p0: intact. A mixed multi-row UPDATE (one row moves, two stay): intact. |
| SQL probe 2 | ODKU on a RANGE-partitioned table, staying and moving: values intact (`2 rows affected`, as usual for ODKU). |
| SQL probe 3 | `ADD COLUMN ... FIRST`, then ODKU, a root UPDATE, an UPDATE directly on a partition, MERGE staying, and MERGE moving: values intact. |
| `cubrid checkdb -C` / `-S` after the probes | rc 0, rc 0, rc 0 |
| Server error log | No OOS error or assert line. |
| `cubrid-tc-rules-check --repo cubrid-testcases --pr 8956 --base origin/develop --fetch` | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked` |
| Same check on `cubrid-testcases-private-ex` | `PASS: 0 error(s), 1 warning(s)`. The warning is `rulebook-missing` on the base (`sql/rules/writing-rules.md`); this repo's rulebook is `shell/`. No TC files. |

Not run:
- HA end-to-end replica apply (R-HA-1)
- a crash/restart replay
- the 7 OOS vacuum tests that do not compile on develop
- the full SQL, medium, and shell regression, which the PR's CI runs.

## TC review

- Both linked TC PRs carry 0 changed files, and the checker passes for both. The PR body states that no TC changes are required.
- The change is a storage optimization with identical SQL results. The PR body names `sql/_01_object/_09_partition/_004_manipulation` (867 partition DML cases) as passing.
- Correctness of the new path is covered by unit tests plus the coordinator probes above. No rulebook breach was found.
- The `sql` rulebook says to close an empty Draft TC PR. The personal policy keeps both PRs open until `/cubrid-pr-merge`, so they stay open.

## Unverified risks and dropped candidates

| ID | Risk | Owner | Level | Why not blocking | Cheapest decisive check |
|---|---|---|---|---|---|
| R-HA-1 | The replica applies `RVREPL_OOS_REUSE` into a partition row. Partitioned tables now emit markers where they used to emit `OOS_INSERT` only. | R3 | 3 | The apply path is unchanged and class-agnostic. `old_recdes` is found by key on the item's partition class, the same lookup every replicated partition UPDATE already uses, and the stub is copied from it. The master side is tested. | An HA shell or unit test: a same-partition reuse UPDATE on the master, then compare replica values and `checkdb` (S3d). |

Dropped candidates by reviewer. All were disproven by source and, where marked, by replay:
- **R1:** 12 rejected hypotheses:
  - double free or leak
  - dangling `payload`
  - `read_into` needing the source VFID
  - latch deadlock (S6)
  - `reused`/`values` misalignment
  - stale `m_reused_stubs_class`
  - mutated `attr_info->class_oid`
  - memory or I/O regression
  - ODKU error (replayed: OK)
  - three test-harness items
- **R2:** 6 rejected:
  - H1, cross-file reuse
  - H2, reclaim before the copy
  - H3, double reclaim
  - H4, undo frees C (replayed: OK)
  - H5, partition DDL
  - H6, SA or non-MVCC
- **R3:** 8 rejected:
  - R-a, marker under the root class
  - R-b, marker for a moved row (test passes)
  - R-c, ODKU wrong reuse
  - R-d, double reclaim
  - R-e, early reclaim
  - R-f, repr mix-up
  - R-g, subpartitions
  - R-h, DDL redistribute
- **R3-C3** (pre-existing ODKU root/partition layout assumption): replayed with `ADD COLUMN ... FIRST`. Values are correct, so it is closed as a non-finding.

Pre-existing (not attributable): develop does not compile `test_oos_vacuum_server` or `test_oos_real_vacuum_server` (CBRD-28605 / #8895).

## Design notes (no decision required)

- ODKU on partitioned tables still copies instead of reusing, because its `attr_info` is the root. The PR body documents this as a follow-up.
- On a move, the copy allocates the full value at once, bounded by `DB_MAX_STRING_LENGTH` per column. This is no worse than the base path.

## Budget accounting

- **Mode:** bounded (no explicit user limit), with no hard cap enforced. Per-reviewer targets were scope slices plus a 60–90 minute time target, and all three finished under target.
- **Agents:** 3 (R1 Sonnet, R2 Opus, R3 Sonnet; pool `interrogate reviewers: opus, sonnet`). No retries or continuations.
- **Reported subagent usage:** R1 ~337k tokens, R2 ~150k, R3 ~86k.
- **Coordinator usage:** not measured.
- The coordinator reservation covered the build, two ctest runs, the gdb replay, three SQL probes, and publication.
