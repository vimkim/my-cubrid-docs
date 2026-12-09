# Code review: CUBRID/cubrid#8901 (CBRD-28107) and TC CUBRID/cubrid-testcases-private-ex#5372

Review goal: check whether PR #8901 fixes two bugs. First, partition redistribution logged an uninitialized delete MVCCID (DELID), so crash recovery could bring deleted rows back. Second (X1), REORGANIZE PARTITION gave deleted rows live index keys. The review also checks that the fix adds no new defect in heap redo, MVCC visibility, unique and FK checks, vacuum, checkdb, or HA. It also reviews the paired shell TC.

**Result: no blocking defect.**
- The redo fix (D1–D4) is correct. Writer and reader now agree on every byte, and the new assert always holds.
- The X1 fix removes the orphan live keys for every snapshot taken after the DDL commits.
- One confirmed **P3** limitation remains (C1). Under REPEATABLE READ, the transaction that runs the redistribution sees heap and index disagree, before it commits, for a row that another transaction deleted after its snapshot. Coordinator replay reproduced this on head and confirmed it is absent on a base-equivalent build. It contradicts one sentence of the PR description, but it is narrow and not a regression in any committed state. It needs only a wording fix.
- The new TC passes 43/43 on a head debug build.

## Snapshot

| Item | Value |
|---|---|
| Engine PR | https://github.com/CUBRID/cubrid/pull/8901 (author `hornetmj`, `develop` ← `CBRD-28107-redistribute-delid`) |
| Base | `7ccb5bc867707a637f8bd82ea8dbf30522b3466f` (equals merge base) |
| Head | `e6af3b90b20cabb69eef89e0c225b0cde579bb1a` |
| Comparison | `git diff 7ccb5bc867707a637f8bd82ea8dbf30522b3466f e6af3b90b20cabb69eef89e0c225b0cde579bb1a`. Patch sha256 `260c67195f81cde630e002c5adb8ab7e1497bb47a08deb8a80e59f4189ea4cc5`. |
| Changed paths | `src/storage/heap_file.c` (+11/-3), `src/transaction/locator_sr.c` (+19/-4) |
| TC PR | https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5372. Base `57e5665dbe5ce3f5588c89c25493c22f243e3173`, head `927a1ffbb93e202d869075b5e571b1ebc9b1f343`. One new file, `shell/_06_issues/_26_2h/cbrd_28107/cases/cbrd_28107.sh` (+235). |
| Snapshot time | 2026-12-09 KST. Both live heads were rechecked unchanged before publication. |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings` at blocking level: P0, P1, P2 = 0. One confirmed **P3** (C1) is listed as a non-blocking minor finding.
- **Follow-up review required:** no. Nothing must precede merge. The C1 wording correction and the TC notes are optional improvements.
- **Pre-existing defect found while verifying C1 (PRE-1):** not caused by this PR, and identical on base. It is reported separately below and should get its own issue.

## Confirmed findings

### C1 (P3): under RR, the redistributing transaction's own view becomes plan-dependent for a row deleted after its snapshot

- **Location:** [`locator_sr.c:15536-15545`](https://github.com/CUBRID/cubrid/blob/e6af3b90b20cabb69eef89e0c225b0cde579bb1a/src/transaction/locator_sr.c#L15536-L15545) (`insert_index_keys = !MVCC_IS_HEADER_DELID_VALID (...)`) and [`:15569`](https://github.com/CUBRID/cubrid/blob/e6af3b90b20cabb69eef89e0c225b0cde579bb1a/src/transaction/locator_sr.c#L15569), in `redistribute_partition_data`.
- **Preconditions** (all are required):
  1. Server mode, with transaction R at REPEATABLE READ or SERIALIZABLE and autocommit off.
  2. R reads the table, which takes snapshot S_R and an IS lock.
  3. Another transaction D deletes row r and commits. IX is compatible with R's IS.
  4. R then runs `ALTER TABLE ... REORGANIZE PARTITION` over r's partition and reads the table again before it commits.
- **Mechanism:**
  - RR snapshots are not refreshed by DDL (`logtb_invalidate_snapshot_data` returns early for RR).
  - `threshold_mvccid` is ≤ S_R's oldest active ID ≤ D, so r is copied with DELID = D.
  - Head inserts r with no key. For R, the heap path still shows r, because D is active in S_R, but the index path cannot find it.
  - On base, the key was inserted with INSID = R, which is R's own and visible to it, so R's view stayed consistent.
- **Violated statement:** the PR description says "키를 빼도 어느 스냅숏의 결과도 달라지지 않아" (removing the key changes no snapshot's result). That holds for every snapshot except R's own pre-commit RR snapshot.
- **Coordinator replay:** two sessions, debug builds, one fresh database per run, with session R fed through a FIFO.
  - Setup: `t (id int primary key, v int)` RANGE p0 (<10), p1 (<100), ids 1..5.
  - R runs `set transaction isolation level repeatable read; select count(*) from t;`. The lock table then shows R's IS on `dba.t`.
  - D runs `delete from t where id = 2` (autocommit).
  - R runs `alter table t reorganize partition p0 into (partition p0a values less than (3), partition p0b values less than (10));` and then the statements below.

  | R statement | Head `e6af3b9` (PR) | Base-equivalent `eace3b7` |
  |---|---|---|
  | heap path `where id + 0 > 0` | `1 2 3 4 5` | `1 2 3 4 5` |
  | covering `using index pk_t_id(+)` | **`1 3 4 5`** | `1 2 3 4 5` |
  | PK lookup `where id = 2 using index pk_t_id` | **no row** | `2 20` |
  | heap lookup `where id + 0 = 2` | `2 20` | `2 20` |
  | after `commit`: heap path | `1 3 4 5` | `1 3 4 5` |
  | after `commit`: covering | `1 3 4 5` (correct) | **`1 2 3 4 5`** (X1, the bug this PR fixes) |

  - The base-equivalent build is the `CBRD-28571-pr-8972` debug install at `eace3b777d` (the head of PR #8972, not an ancestor of base). Its `locator_sr.c`, `heap_file.c`, `btree.c`, `mvcc.h`, `mvcc.c`, `log_tran_table.c` and `scan_manager.c` are byte-identical to base. It differs from base only in `page_buffer.c` and `fault_injection.h` (the PR #8972 page-buffer trylock change) and in an `execute_schema.c` `realloc` size fix for more than 10 partition names. This test reaches neither difference in a way that affects MVCC visibility. (Corrected 2026-12-09: an earlier revision called this build an ancestor of base.)
  - Raw transcripts are in the review run directory, under `evidence/coordinator-c1/` in `work/R.out` and `work-base/R.out`.
- **Impact:**
  - Query results inside the DDL transaction depend on the plan, until the transaction ends.
  - READ COMMITTED (the default) is not affected, because the next statement takes a fresh snapshot.
  - There is no crash and no persistent effect. After commit, head is correct where base keeps a permanent orphan key.
  - Context that lowers severity: RR across a redistribution in the same transaction is already broken on base for updated rows (PRE-1).
- **Suggested action:** none is required in the code.
  - Correct the PR description sentence, and optionally add a note at the `insert_index_keys` comment, to exclude the redistributing RR transaction's own pre-commit view.
  - The only complete fix is the author's rejected alternative: insert the key delete-marked with DELID and notify vacuum.
  - A live key only when D is active in S_R does not work: it brings X1 back after commit.
- **Evidence level:** 5 (running database, head and base-equivalent). Found independently by both the recovery seat (REC-1) and the concurrency seat (C1).

## Pre-existing defect (not attributed to this PR)

### PRE-1: RR plus a concurrent UPDATE plus REORGANIZE in the same transaction: the row vanishes from R's heap view, and a PK lookup trips a debug assert

- **Probe:** the same probe as C1, with D running `update t set v = 21 where id = 2` instead of the delete.
- **Result, identical on base-equivalent and head:**
  - R's heap path returns `1 3 4 5`. Id 2 has vanished, although R's snapshot predates the update.
  - The covering path returns `1 2 3 4 5`.
  - The PK lookup of id 2 aborts the debug server with `assert (sp_scan == S_SUCCESS || sp_scan == S_SUCCESS_CHN_UPTODATE)` in `scan_next_index_lookup_heap` ([`scan_manager.c:8680`](https://github.com/CUBRID/cubrid/blob/e6af3b90b20cabb69eef89e0c225b0cde579bb1a/src/query/scan_manager.c#L8680)).
  - Both call stacks are saved as `evidence/coordinator-c1/o1-{base,head}-cub_server-callstack.txt`.
- **Cause (source-level, concurrency seat):** `heap_insert_adjust_recdes_header` clears PREV_VERSION for every redistributed record (`heap_file.c:28145`). R's snapshot therefore cannot reach the pre-update version, while the key's INSID = R is visible to R.
- **Not tested:** release-build behaviour.
- This is independent of #8901. It is filed as [CBRD-28788](https://jira.cubrid.org/browse/CBRD-28788) (2026-12-09), which also covers the variant where another session runs the redistribution: the updated row vanishes from the heap path and index paths return no rows.

## Safety facts and effects outside the diff

| # | Fact | Source | Level | Owner |
|---|---|---|---|---|
| S1 | Writer and redo agree on every crumb: type (INT16, host order), repid+flags (copied in disk order, read with `OR_GET_INT`), DELID (`OR_PUT_MVCCID` = `swap64` + `memcpy`, read with `OR_GET_MVCCID`), and body from `OR_HEADER_SIZE`. Base wrote an uninitialized, host-order `delid`. | `heap_file.c:33090,33121-33125,33186-33194`; `object_representation.h:171-195,593-595` | 3 + TC run (5) | recovery, systems, HA (Q2) |
| S2 | `packed_delid` only needs to live until `log_append_*_crumbs` returns, because `prior_lsa_alloc_and_copy_crumbs` copies every crumb synchronously. `memcpy` makes alignment irrelevant. | `log_manager.c:2286-2368`; `log_append.cpp:435-480` | 2-3 | systems |
| S3 | The new redo assert always holds. The only producer is `heap_log_insert_physical` under `is_redistribute_insert_with_delid`, which is set only when `UPDATE_INPLACE_OLD_MVCCID` and `MVCC_IS_HEADER_DELID_VALID` are both true. `REC_BIGONE` takes the other redo branch. Logs written by old binaries carry the flag too, but their DELID payload is still garbage, so they are not repaired. | `heap_file.c:28140-28143,28974-28977,33116,33194`; `locator_sr.c:15569` | 3 | recovery, HA |
| S4 | `data_buffer` at function scope removes the stack-use-after-scope, because `recdes.data` is read by `spage_insert_for_recovery` outside the old block. The frame size equals the twin `heap_rv_mvcc_redo_insert`. | `heap_file.c:33161,23743` | 3 | systems, recovery |
| S5 | `MVCC_REC_HEADER_INITIALIZER` gives `NULL_CHN` after redo. Every CHN consumer requires the caller's CHN to be different from `NULL_CHN`, so this cannot produce a false up-to-date. | `mvcc.h:47-48,140-142`; `heap_file.c:6977-6990,33783` | 2 | recovery, systems |
| S6 | Only crash and media redo interpret this record's redo bytes. Undo (`heap_rv_undo_insert`, offset only), dump (hex), TDE (opaque), vacuum (header only; decides from the page), CDC and flashback (supplemental log suppressed; only `RVHF_MVCC_INSERT`), and the HA applier (`repl_insert_lsa` only for `RVHF_INSERT`/`RVHF_MVCC_INSERT`) never parse it. | `recovery.c:365-370`; `vacuum.c:4435-4439`; `log_manager.c:2398-2415,12353`; `heap_file.c:3393-3401` | 2-3 | recovery, HA (Q2, independent agreement) |
| S7 | `has_index` gates exactly two things in `locator_insert_force`: the index insert, which includes unique stats, online-index dispatch and the row/OOS `repl_log_insert`, and the FK check. Heap insert, OOS finalization, pruning and the log type are unchanged. | `locator_sr.c:7107,7122,10528-10534,10634-10665` | 2 | concurrency, systems (Q1) |
| S8 | The locator's key-skip predicate equals the heap's log-type predicate for every record type. `heap_prepare_oos_record` keeps the INSID, DELID and PREV_VERSION bits, and a `REC_BIGONE` max-size header (flag set, NULL value) still gets a key. | `mvcc.h:90-92`; `heap_file.c:15476-15487,28140-28143` | 3 | concurrency, systems |
| S9 | Every foreign DELID is committed when the redistribution runs. SCH_M is held on the root and on promoted partitions, and an aborting deleter finishes undo before it releases its locks. | `schema_template.c:773`; `execute_schema.c:8300` | 2-3 | concurrency |
| S10 | Only REORGANIZE keeps indexes during redistribution. REMOVE PARTITIONING and COALESCE drop all constraints except NOT NULL and rebuild them, so `has_index=false` is a no-op for them. | `execute_schema.c:6164-6177,6205-6208` | 2 | concurrency, systems |
| S11 | Vacuum removes the copied heap record through `RVHF_MVCC_REDISTRIBUTE` and never looks for a key. B-tree vacuum is driven only by RVBT logs, and head writes none for a skipped record. | `mvcc.h:254-260`; `vacuum.c:3727-3830` | 2 | concurrency, recovery |
| S12 | checkdb is consistent. Heap↔btree checks read the heap through a snapshot, and head's unique stats count live rows only. Base failed TYPE5 because the stale key incremented `num_oids`. The TC's final `checkdb -S` passes on head. | `locator_sr.c:12078-12140,12895-12940`; `btree.c:33163-33193` | 2 + TC run (5) | concurrency, systems |
| S13 | Undo, rollback and restart undo never act on a missing key. No b-tree log is written for a skipped record, undo is per record and LIFO, and the FK check writes no log. | `heap_file.c:23829-23841,33137-33140` | 3 | recovery, concurrency |
| S14 | The new `goto exit` (failure of `or_mvcc_get_header`) precedes `heap_oos_begin_insert_publication` and `prepared`, and `exit:` releases the watchers and scan caches as the sibling branches do. Nothing leaks or is left unbalanced. | `locator_sr.c:15536-15540,15549,15593-15612`; `heap_oos.cpp:892-904` | 3 | systems |
| S15 | HA is unaffected. Partition DDL is statement-replicated (`suppress_replication`), and the slave runs the same server code on its own binary, so the fix applies there independently. | `execute_statement.c:516-525,3737-3752,4141-4160`; `replication.c:263-266,428-436` | 2-3 | HA |

Cleared risks are limited to the stated conditions. The only unproven safety fact is old-snapshot behaviour for transactions other than R. It is unchanged from base, because every redistributed key has INSID = R and is invisible to them for live and deleted rows alike (concurrency O2).

## Coverage and verification

See [coverage](pr-8901-review-coverage.md) for the per-path and per-invariant table.

Shared challenge questions:
- **Q1:** is skipping the key for DELID-valid records safe? The concurrency seat (opus) answered "yes except C1". The systems seat (sonnet) answered "yes", having noted the old-snapshot gap as base-identical but missing R's own-snapshot case. The coordinator's replay settled the difference in favour of C1.
- **Q2:** do writer and readers agree on the redo bytes? The recovery seat (opus) and the HA seat (sonnet) both answered "yes", with matching reader inventories.

Checks run:

| Check | Revision / config | Result | Artifact |
|---|---|---|---|
| Debug build `debug_gcc_nounit` | head `e6af3b9`, install `~/.cub/install/CBRD-28107/debug_gcc_nounit` | exit 0. No warnings in the changed files. | `evidence/systems/build-debug_gcc_nounit.log` |
| Debug build `debug_gcc` (with unit tests) | head | exit 1 on a pre-existing unit-test signature mismatch (`unit_tests/oos/test_oos_*vacuum_server.cpp` call the 6-argument `heap_alloc_new_pages` with 5 arguments). Present on base too, so not a PR defect. | `evidence/systems/build-debug_gcc-attempt1.log` |
| Focused shell TC `shell/_06_issues/_26_2h/cbrd_28107` (native cubrid-testkit, contained) | engine head debug, TC `927a1ffbb93e` | **43/43 OK**. Runner exit 0, verify `total=1 success=1 fail=0`. The kill and restart (redo) ran, and `checkdb -S` passed. | `evidence/systems/verify.txt`, `tc-assertion-counts.txt` |
| C1 replay | head debug, base-equivalent `eace3b7` debug | reproduced on head, absent on base before commit (table above) | `evidence/coordinator-c1/` |
| PRE-1 probe | same two builds | identical on both: debug assert in `scan_next_index_lookup_heap` | `evidence/coordinator-c1/o1-*` |
| `cubrid-static-check 7ccb5bc8677 e6af3b90b2` | merge base equals base | cppcheck 0, clang-tidy 0, CPD 0 new findings. Lizard: `redistribute_partition_data` CCN 38→39 (below the flag threshold). | `evidence/static-check.md` |
| `cubrid-tc-rules-check` | TC `57e5665d..927a1ffb` | exit 0, but it says "rules not implemented for this suite" (shell), so the TC was checked by hand against `shell/rules/*.md` | `reviewer-ha-tc/tc-rules-check.txt` |

Not run, and why:
- The TC on base: the author reports NOK 13/33 (base) and NOK 15/43 (redo fix only).
- A release build: not needed for the source-level conclusions.
- An ASAN replay of D3: the author reports base ASAN stack-use-after-scope and a clean head run, and source review confirms it (S4).
- HA two-node execution: source-level not-applicable (S15).

Coverage limits:
- Interleavings beyond the replayed C1/PRE-1 schedules are source-argued only.
- Global unique indexes combined with REORGANIZE promotion were not traced end to end (concurrency U2). That path does not depend on the DELID branch.

## TC PR #5372 assessment

The TC is well designed:
- It covers all three redistribution DDLs, OOS rows, a same-transaction delete, and a vacuum-pinned committed delete.
- It kills the server inside the commit-to-checkpoint window and checks heap and PK paths before and after restart, plus a forced covering scan, re-insertion of the deleted ids (X1), and `checkdb`.
- It complies with the shell rulebook: placement, DESCRIPTION, `change_db_parameter`, killing a verified PID with `xkill_pid`, `wait_until` instead of `sleep`, and `write_nok` plus cleanup on every abort path.
- The hold transaction removes vacuum-timing flakiness, and no checkpoint trigger falls inside the window.
- It passed 43/43 on the head debug build.

Non-blocking notes (P3):
1. **Line 47:** `exec 7>&- 2> /dev/null` silences the script's stderr for the rest of the run, including `finish` diagnostics. `exec 7>&-` is enough.
2. **No verdict proves the redo path ran.** If the page flusher writes a moved page before the kill, that table yields a false OK on base; a false NOK is impossible. A cheap guard is checking that the server log after restart shows recovery ran, for example `Log recovery is started`.
3. **Line 126:** this matches the exact `paramdump` text `checkpoint_interval=3600.000 sec`, so a display-format change would turn it into a setup NOK.
4. **Line 96:** the "index scan" checks for the small `tx`/`ts`/`t4` tables do not force the PK plan. The forced covering check on line 105 keeps X1 covered.
5. **Rule form only:** command substitution is used directly inside `[ ]` (lines 161, 185, 199, 211, 228), `grep -ci error` serves as the success test, and `rm -f *.sql *.out` would delete future committed `.sql`/`.out` files.
6. **Backports to OOS-free branches** (the PR states 10.2+) need a TC without the OOS cases 2 and 4.

## Unverified risks and dropped candidates

- **Unverified risks:** none material.
  - The concurrency and recovery seats both noted a possible pre-existing space leak (O3): when D > R and the vacuum job for R's block runs with threshold ≤ D, the copied deleted record may never be reclaimed.
  - It is level 1 and the same on base. It is invisible and keyless on head. Its next check is a vacuum-timing probe, which is optional.
- **Dropped candidates:**

  | Seat | Dropped | Count | Reason |
  |---|---|---|---|
  | Systems | SYS-1 (P3) | 1 | Wording: the new `has_index` doc comment omits that false also skips unique stats and row/OOS replication items. Kept as an optional minor note: replication is already suppressed for DDL, and unique stats for deleted rows are the intended change. |
  | HA | unchecked `or_mvcc_get_header` return in `heap_mvcc_log_redistribute` | 1 | Pre-existing and unreachable: the same record was parsed successfully moments earlier in `heap_insert_adjust_recdes_header`. |
  | Recovery | REC-1 | 0 | Merged into C1, same root cause. |
  | Concurrency | none | 0 | — |

## Minor notes for the author (optional)

- **M-1 (C1):** correct the PR description's "어느 스냅숏의 결과도 달라지지 않아" so it excludes the redistributing RR transaction's own pre-commit view. Optionally say so in the `insert_index_keys` comment.
- **M-2 (SYS-1):** the `has_index` doc comment could say that false also skips the unique-statistics update and row replication items (the whole `locator_add_or_remove_index` call).
- **M-3:** the TC notes 1–6 above.

## Budget accounting

| Item | Value |
|---|---|
| Mode | Bounded (no absolute budget). pstack budget large (xhigh). No hard cap enforced; overshoot possible. |
| Agents | 4 in-process reviewers, no retries: systems (sonnet, about 115 tool calls including build and TC run; target about 80, **exceeded** because of build waits under host load 125–300), recovery (opus, about 62 / 60), concurrency (opus, about 49 / 60), HA+TC (sonnet, about 77 / 60, **exceeded**). Storage/perf was folded into systems. |
| Coordinator | Scope pinning, C1 and PRE-1 replays (4 database runs), static check, adjudication, publication. |
| Usage | Per-agent token counts reported by the harness: systems about 280k, HA+TC about 240k, recovery about 167k, concurrency about 153k. Coordinator usage unmeasured. Account-wide attribution unavailable. |

## Artifacts

- Run directory (local): `~/.local/state/cubrid-code-review/pr-8901-e6af3b90b2/`. It holds `manifest.md`, `coverage.md`, `reviewer-*/report.md`, `evidence/`, and `verdict.json`.
- Published: this report and [pr-8901-review-coverage.md](pr-8901-review-coverage.md).
