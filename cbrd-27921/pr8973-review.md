# PR #8973 code review: CBRD-27921 (CDC/flashback dml_type for inserts that reserve an OID and then update it)

Goal: first review of [CUBRID/cubrid#8973](https://github.com/CUBRID/cubrid/pull/8973) ("Classify an insert made by OID reservation and update as a trigger insert only when a trigger made it") and its testcase PR CUBRID/cubrid-testcases-private-ex#5480.

**Result:** neither PR has a confirmed defect.
- **Engine change.** On the branch for inserts that reserve an OID and then update it, CDC and flashback now take `dml_type` from the supplemental record type (`rec_type`), not from the record's shape. As a result:
  - User inserts that the client flushes after it assigns permanent OIDs come out as `0` (insert), not `3` (trigger insert).
  - The debug-only `assert (rec_type == LOG_SUPPLEMENT_TRIGGER_UPDATE)` is gone.
  - The column payload is unchanged. For CDC, the only other difference is that the primary-key lookup is skipped, as it already is for ordinary inserts.
- **New TC `cbrd_27921`.**
  - It passed in CI (`gha-ci` run 47453976978, shell shard 31, optdebug) at the exact engine head, with TC revision `a9e3d490b`.
  - The TC head `72d1b22c6` only moves the SQL into a heredoc. The coordinator checked that the moved SQL is byte-identical.
- **Recommendation:**
  - Approve #8973.
  - #5480 is correct as a TC. Before the merge handoff, it should get a proper title and body (rulebook requirement) and, optionally, the small robustness fixes below.
- **Main limitation:** the classification is now only as accurate as the producer's trigger mark. That mark has known gaps:
  - two that the PR acknowledges;
  - two more, pre-existing and source-only, found in this review.
  None of them is reachable from plain SQL. They are worth a separate follow-up issue.

## Snapshot

| Item | Value |
| --- | --- |
| Engine PR | CUBRID/cubrid #8973, author hornetmj, `develop` ← `CBRD-27921-cdc-assign-insert` |
| Base / merge base | `8af5558c64ae102e2148f75e33bfb8a44797ff01` (same commit) |
| Head | `81480b5833ce36fad77820446487cc767a328d60` (2 commits: `49cad56931` code, `81480b5833` comment only) |
| Comparison | `git diff 8af5558c64ae102e2148f75e33bfb8a44797ff01 81480b5833ce36fad77820446487cc767a328d60` |
| Patch SHA-256 | `ea9023f04aece14a09741c504a91ca39cc368014a1ad25d85b5fa3004425e023` |
| Changed paths | `src/transaction/log_manager.c` (+7/−6), `src/transaction/flashback.c` (+7/−6). No renames, deletions, submodules, or binaries |
| TC PR | CUBRID/cubrid-testcases-private-ex #5480, `tc/pr-8973`, base `57e5665dbe5ce3f5588c89c25493c22f243e3173`, head `72d1b22c63a63f065952f8ecbf9c967d33abd96d` |
| TC patch | 3 new files in `shell/_06_issues/_26_2h/cbrd_27921/cases/` (`.sh` 107, `.c` 152, `.answer` 19 lines), SHA-256 `cb77b984a51beb45894a604c0b8999fa65f7ef665f6d13e5a59a35181208db58` |
| Snapshot | 2026-12-08 KST. Both heads were rechecked as unchanged before publication |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings` (engine and TC).
- **Follow-up review required:** no.
  - The open producer-side questions (U-1, U-2 below) predate this PR. They are not reachable from SQL and do not block merge.
  - The TC items are P3 hygiene.
- **Merge prerequisites outside code review:**
  - CI. Failures at the head are PR-unrelated: `cbrd_28239` (sql) fails repeatedly on other PRs, and `bug_bts_14565` (shell) is a known flaky test (`cubrid-tc-health pr 8973`).
  - Finalizing the TC PR through the TC Merge Gate.

## Confirmed findings

None.

## What changed and why it is safe

### The bug

A client can give a new object a permanent OID before flushing it, typically at commit through `locator_assign_all_permanent_oids`. In that case the server first reserves the slot (`heap_assign_address`, `REC_ASSIGN_ADDRESS`, no supplemental record) and later fills it with an in-place update. That update writes `LOG_SUPPLEMENT_UPDATE`, or `LOG_SUPPLEMENT_TRIGGER_UPDATE` if a trigger made the object.

Before the fix, the extractor assumed that only class creation and trigger actions produce this shape. It emitted `CDC_TRIGGER_INSERT` for every such row and asserted `rec_type == TRIGGER_UPDATE`. As a result:
- User inserts on tables without a unique key that have a row INSERT trigger (print action or BEFORE statement action), and client-mode inserts such as `INSERT_EXECUTION_MODE(0)`, came out as trigger DML.
- CDC consumers skip trigger DML, so these rows were lost on the replica.
- Flashback printed nothing for them.
- A debug server aborted.

### The fix

[log_manager.c:11636-11651](https://github.com/CUBRID/cubrid/blob/81480b5833ce36fad77820446487cc767a328d60/src/transaction/log_manager.c#L11636-L11651) and [flashback.c:1169-1184](https://github.com/CUBRID/cubrid/blob/81480b5833ce36fad77820446487cc767a328d60/src/transaction/flashback.c#L1169-L1184) now pass `rec_type == LOG_SUPPLEMENT_UPDATE ? CDC_INSERT : CDC_TRIGGER_INSERT`. This is the same ternary form as the existing INSERT, UPDATE and DELETE cases. The PR also removes the assert and corrects the comment.

### Safety facts

| # | Fact that makes the change safe | Owner | Evidence | Level |
| --- | --- | --- | --- | --- |
| S1 | Inside `cdc_make_dml_loginfo`, `CDC_INSERT` and `CDC_TRIGGER_INSERT` differ only in the packed integer and the CDC-only primary-key lookup ([log_manager.c:13766](https://github.com/CUBRID/cubrid/blob/81480b5833ce36fad77820446487cc767a328d60/src/transaction/log_manager.c#L13766)). The insert case packs every column the same way for both. For flashback, only the integer differs. | semantics | Source: log_manager.c:13716-13845 | 3 |
| S2 | Both callers already handle every return code of the `CDC_INSERT` path. `CDC_INSERT` drops one failure source (`has_pk < 0`) and one pre-existing leak (see P-1). | semantics | log_manager.c:11660-11668, flashback.c:1193 | 3 |
| S3 | In this branch `rec_type` can only be `UPDATE` or `TRIGGER_UPDATE` (case labels), so the ternary is exhaustive. | producer | log_manager.c:11616-11617 | 3 |
| S4 | The reservation writes no supplemental record (the `type != REC_ASSIGN_ADDRESS` guard at heap_file.c:31501), so no row produces two DML items. Only the first update of a reserved slot has the reserved-slot undo image. Later updates fall into the ordinary UPDATE branch. | producer | heap_file.c:31501-31502, 30885-30990 | 3 |
| S5 | System classes (class objects, `_db_serial`, catalog rows) never get here: `check_supplemental_log` requires `!oid_is_system_class`. The rows that remain are user-class objects flushed by a client. Their `rec_type` comes from the per-object `LC_FLAG_TRIGGER_INVOLVED` → `thread_p->trigger_involved` → [heap_file.c:32005](https://github.com/CUBRID/cubrid/blob/81480b5833ce36fad77820446487cc767a328d60/src/storage/heap_file.c#L32005). | both | heap_file.c:3393-3406, locator_sr.c:9701 | 3 |
| S6 | No in-tree consumer depends on the old value. `cubrid_log.c:1754` passes `dml_type` through unchanged. `flashback_cl.c:1154` maps 0 to the same reverse `DELETE` as a direct insert. The log format, replication stream, and HA applier are untouched: `applylogdb` never reads `LOG_SUPPLEMENTAL_INFO`. | both | cubrid_log.c:1754, flashback_cl.c:1154-1170, log_applier.c | 2 |
| S7 | `rec_type` was already written as UPDATE or TRIGGER_UPDATE before this PR, so a new server reading old logs also classifies those rows correctly. | producer | log_record.hpp:428-441 (unchanged since the CDC merge) | 2 (not executed) |
| S8 | The changed files compile in the server (`cubrid`) and SA (`cubridsa`) builds with no new warnings. Static analysis of the delta finds nothing new. | coordinator | Local debug_gcc build, CI debug and release builds, `cubrid-static-check` | 4 |

### Effects outside the diff: how reliable the trigger mark is

The PR moves the decision onto the producer's trigger mark, so that mark's reliability now matters for this branch too. Both reviewers traced it independently (shared question Q1).

- **Producer chain.** The client sets the mark in `ws_dirty` ([work_space.c:1669](https://github.com/CUBRID/cubrid/blob/81480b5833ce36fad77820446487cc767a328d60/src/object/work_space.c#L1669)) from the thread-local `cdc_Trigger_involved`. That variable is set by `do_insert` and `prepare_and_execute_query` from `do_Trigger_involved` inside trigger actions. `WS_SET_TRIGGER_INVOLVED` assigns rather than ORs, so the last client writer wins.
- **SQL paths: mark is correct (both reviewers, Level 3).**
  - Client-side trigger-action inserts are marked 1, and cascaded triggers keep the mark. This is the t4_log case of the TC.
  - User statements are marked 0.
  - SQL statements flush the class before they touch it, so an unflushed trigger-made object is never re-dirtied by user SQL.
  - Stored procedures, the server-side loader, serial and auto-increment, partition data movement, and the HA applier never produce a user-class row with a reserved-slot undo and a wrong mark.
- **Known gaps.** None of them is reachable from SQL.
  - **(가) acknowledged by the PR.** A C API `db_put` on an unflushed trigger-made object rewrites the mark to 0. The row now comes out as `0`; before the PR it was correctly `3`. This is the PR's only regression direction. It is limited to embedded C API applications, and the author measured it.
  - **(나) acknowledged by the PR.** A client trigger that re-dirties a user's unflushed row leaves it as `3`. Unchanged.
  - **U-1, pre-existing, source-only.**
    - Deferred and user-event triggers call `execute_activity` without the `CDC_TRIGGER_INVOLVED_BACKUP/RESTORE` that `tr_execute_activities` uses (trigger_manager.c:5362, 6228 vs 5286/5314). `cdc_Trigger_involved` can therefore stay true until the next SQL statement.
    - A C API `db_create`/`db_put` before that statement marks a user row as trigger-made, so it stays `3` as before.
  - **U-2, pre-existing, source-only.**
    - In `xlocator_force`, multi-update objects are skipped with `continue` after `thread_p->trigger_involved` is set (locator_sr.c:9701, 9708-9712). The reset at :9814 is never reached.
    - `locator_force_for_multi_update` (:9865) never sets the flag per object, so its updates inherit the last skipped object's flag.
    - The coordinator confirmed this at Level 2. It mostly affects `CDC_UPDATE` vs `CDC_TRIGGER_UPDATE` and predates the PR.
    - To affect the changed branch, a trigger-made object with a permanent OID would have to be unflushed in a client multi-update batch, which is contrived.
  - **Failed-flush re-dirty (semantics C2, unverified).** `locator_mflush_set_dirty` re-dirties a failed batch with the current flag (locator_cl.c:4035, 4229). This matters only if a trigger-made object survives a failed statement and is committed later. That would be a larger workspace-rollback problem in its own right. Not material to this PR.
- **Recommendation (non-blocking).** One follow-up issue for producer-side mark reliability: keep the mark from object creation, back up and restore around `execute_activity` for deferred and user triggers, and set or reset the flag per object in multi-update. The PR's Remarks already propose the first part.

## Testcase PR #5480

The TC compares, per table, CDC-extracted `dml_type` and column lengths and the flashback reverse statement of t7 against a sorted answer.

| Scenario | Before the fix | After the fix | Role |
| --- | --- | --- | --- |
| t1: no unique key, print trigger, 2 rows (one wide) | 3, 3 | 0, 0 | catches the bug |
| t1c: same rows, no trigger | 0, 0 | 0, 0 | control (column lengths) |
| t2: primary key and trigger | 0 | 0 | control |
| t3 / t3_log: BEFORE trigger inserts into t3_log | t3 has one 3 / 3,3,3 | 0,0,0 / 3,3,3 | catches the bug; trigger rows stay 3 |
| t4 / t4_log: AFTER trigger, t4_log has its own trigger | 0 / 3 | 0 / 3 | covers the trigger arm of the new ternary |
| t5: auto-commit off, explicit commit | 3 | 0 | catches the bug |
| t6: insert then update in one transaction | 0, 1 | 0, 1 | control |
| t7: `INSERT_EXECUTION_MODE(0)`, no trigger | 3 | 0 | catches the bug |
| flashback t7 | empty | `delete from [dba.t7] where [a] = 1 limit 1;` | catches the bug |

- **Correctness.**
  - The expected values encode correct semantics: user rows 0, trigger rows 3.
  - The whole sorted output is compared, so a single wrong row fails. `LC_ALL=C sort` of the answer leaves it unchanged.
  - The CDC API usage (timeouts, `find_lsa`, extraction loop, `clear_log_item`, `finalize`) is correct.
  - Conf is restored by `finish`.
  - `bash -n` passes.
- **CI.** PASS at engine `81480b5833ce`, TC `a9e3d490bff8` (run 47453976978, shard 31). The only change from `a9e3d490b` to `72d1b22c6` moves `cbrd_27921.sql` into a heredoc. The coordinator diffed the moved SQL against the old file: identical, exit 0.
- **Not replayed by the coordinator.** The "before the fix" column (base release NOK and base debug assert core) comes from the author's runs. Both reviewers checked it against the source.

Non-blocking TC items (P3):

1. **F1. Leftover files.** `compare_result_between_files` leaves `listdrv`, `cbrd_27921.result_sorted_temp_diff` and `cbrd_27921.answer_temp_diff` behind (CTP `init.sh:228, 318-319`). Add them to the `rm -f` at `cbrd_27921.sh:106`, as sibling TCs do.
2. **F2. An extraction timeout (−6) is fatal.**
   - `cbrd_27921.c:114` treats `CUBRID_LOG_EXTRACTION_TIMEOUT` as fatal, but the server returns it after 10 s with no items (`cubrid_log.c:1591`). One stall on a loaded runner ends the TC even though the comment promises 120 s.
   - Retry until the deadline, as `cbrd_27081`'s extractor does.
   - The `SUCCESS_WITH_NO_LOGITEM` branch is unreachable, because the public API turns it into `SUCCESS` with a NULL list (`cubrid_log.c:2228-2231`).
3. **F3. Small start-time margin.**
   - `cubrid_log_find_lsa` starts at the first COMMIT/ABORT/dummy-HA record at or after `stime` (log_manager.c:16674-16693).
   - Only the `sleep 1` and about 1 s of dummy-record cadence keep `create class t1` inside the window. A longer stall would print `unknown` rows.
   - Taking `stime` a few seconds earlier, before the server start, removes the dependency. Source argument, low probability.
4. **F4.** `createdb`, `server start` and `xgcc` exit statuses are not checked, and their logs are deleted. A NOK shows only the diff. There is no false pass.
5. **F5.** The comment at `cbrd_27921.sh:87` ("C collation …") belongs to the `sort` at :100.
6. **F6.** `xgcc -lcubridcs -o $file ${file}.c` puts the library before the source. It works on the CI image, but the after-source order is more portable.
7. **F7. Process.**
   - The TC PR title is still the default `Draft: TC changes for PR …`, and the body is boilerplate.
   - The shell rulebook requires a descriptive title, because the squash keeps it, and the without-fix/with-fix results.
   - Fix both before the `/cubrid-pr-merge` handoff.

## Coverage and verification

Full table: [Coverage table](#coverage-table) at the end of this report.

| Reviewer | Model | Scope | Status |
| --- | --- | --- | --- |
| semantics | opus | `cdc_make_dml_loginfo`/flashback consumer semantics, error and memory paths, compile variants, Q1 | complete for items 1, 2 and 4; Q1 at Levels 2-3 |
| producer | sonnet | rec_type producer chain, reserved-slot producers, Q1, HA and compatibility | complete (source-level) |
| tc | sonnet | TC #5480: discrimination, CDC API usage, rulebook, flakiness | complete (source-level) |
| storage/perf | n/a | not applicable: a ternary in log-extraction code, no I/O, page, or buffer change | n/a |
| recovery | n/a | not applicable: no log record is produced or changed, no redo or undo logic changes; extraction only reads the log | n/a |

**Shared question Q1** (semantics/opus and producer/sonnet, answered independently): "Can an update whose undo image is a reserved slot have `rec_type == UPDATE` for a row that is not a user insert, or `TRIGGER_UPDATE` for a user insert?" Both reviewers reached the same answer:
- not reachable from SQL;
- reachable only through last-writer overwrites of the client mark ((가), (나)) and the stale-flag paths U-1 and U-2.

The semantics reviewer additionally raised U-2 and the failed-flush re-dirty. The producer reviewer additionally raised U-1, and the semantics reviewer found it independently.

Checks the coordinator ran:

| Check | Command / source | Result |
| --- | --- | --- |
| Head build (debug_gcc, no install) | `just configure-build` in the review worktree | `cubrid` and `cubridsa` built and linked, including both changed files, with no warnings in them. The build stopped in `unit_tests/oos`: `test_oos_*vacuum_server.cpp` call `heap_alloc_new_pages` with an old signature. Those files are outside the PR and enabled only by the personal preset. |
| Static delta | `cubrid-static-check --compile-db build_preset_debug_gcc/compile_commands.json 8af5558c64ae… 81480b5833ce…` | cppcheck 0, clang-tidy 0, CPD 0 new. CCN +1 in each changed function |
| Exact-head CI | `cubrid-ci status 8973`, `cubrid-tcc failures --pr 8973`, `cubrid-tcc history cbrd_27921` | build debug and release, test_medium: success. `cbrd_27921`: PASS (shard 31). Failures: `bug_bts_14565`, `cbrd_28239` |
| Failure attribution | `cubrid-tc-health pr 8973` | `cbrd_28239`: failing repeatedly (133 PRs/14 d). `bug_bts_14565`: flaky. Neither is attributable to this PR |
| TC delta identity | `diff <(git show a9e3d490bff8:…/cbrd_27921.sql) <(heredoc of 72d1b22c6 .sh)` | identical (exit 0) |
| TC findings F1 and F2 | CTP `init.sh:228,318-319`; `cubrid_log.h:59,66`, `cubrid_log.c:1591,2228-2231` | confirmed in source |
| U-2 stale flag | locator_sr.c:9701, 9708-9712, 9814, 9865 | confirmed in source (Level 2) |
| P-1 classrepr leak | log_manager.c: `cdc_find_primary_key` calls `heap_classrepr_get`; no `heap_classrepr_free` anywhere in the file | confirmed in source (Level 2) |

Not run:
- A local TC replay on base and head. CI covers the head, and the author reported base NOK in release and debug.
- A C API reproduction of (가) or U-1.
- Extraction of logs written by an older server.
- OOS or LOB rows. The PR does not touch record restore.

## Pre-existing issues (not introduced by this PR)

- **P-1.**
  - `cdc_find_primary_key` (log_manager.c:13280-13343) takes a class representation with `heap_classrepr_get` and never frees it. Each CDC UPDATE/DELETE/TRIGGER_* extraction with `all_in_cond == 0` therefore leaves one more fix count on that cache entry.
  - `pk_attr_index` also leaks on the `CDC_TRIGGER_INSERT` path and on the update `cnt == 0` early exit.
  - This PR makes it less frequent, because user inserts no longer go through the lookup. Worth a separate issue.
- **P-2.**
  - The flashback client switch (`flashback_cl.c:1154-1170`) has no case for dml types 3-5, and `default:` does not advance `ptr`. The PR's Remarks note this.
  - Trigger-made rows still emit 3.
- **P-3.** The flashback summary counts this branch as `Num_update` (flashback.c:330-343). The PR's Remarks note this. The PR does not make it worse.
- **P-4.**
  - The DELETE branch of extraction does not handle a reserved-slot undo image (log_manager.c:11672-11699).
  - Only reachable by a C API create-then-delete before flush.
- **Personal-preset build.** `unit_tests/oos/test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp:1048,1096,1431` do not compile against the current `heap_alloc_new_pages` signature at this base (`UNIT_TEST_OOS=ON`).

## Dropped and merged candidates

- **semantics:**
  - C1 was merged into U-2. It is pre-existing, and its effect on the changed branch is contrived.
  - C2 (failed-flush re-dirty) is kept as unverified and non-material.
  - The rest are rejected with evidence: error codes, payload, compilation, system classes, parameter mismatch (`PRM_FORCE_SERVER`), and other asserts.
- **producer:**
  - R1 matches the acknowledged limitation (가).
  - O1 became U-1. O5 is the same root cause as U-2.
  - O3 became P-2, and O4 became P-4.
  - U1, partitioned reference fixup: classification still follows `rec_type`, and it is not reachable from plain SQL. Open, non-blocking.
- **tc:** seven P3 items, all kept as non-blocking suggestions.

## Budget accounting

- **Mode:** bounded default. The user set no absolute budget, and no hard cap was enforced.
- **Targets:** semantics and producer about 45 minutes each, tc about 30 minutes.
- **Actual:**
  - semantics about 8 min wall time, 169k tokens.
  - producer about 12 min, 228k tokens.
  - tc about 11 min, 265k tokens.
  These are subagent-reported totals.
- **Coordinator usage:** not separately measured.
- **Retries:** none. There were 3 reviewer agents and no continuation agents.
- **Overshoot:** none observed against the time targets. Account-level usage cannot be attributed per agent.

## Coverage table

| Path / invariant | Primary reviewer | Second | Invariant | Evidence | Result | Remaining |
| --- | --- | --- | --- | --- | --- | --- |
| `src/transaction/log_manager.c` `cdc_log_extract` reserved-slot branch (11636-11651) | semantics (opus) | producer (sonnet) | `dml_type` 0 for a user insert, 3 only for a trigger-made row; identical payload | Source L3; CI TC PASS (L4); local build L4 | safe | none |
| `src/transaction/flashback.c` `flashback_make_loginfo` reserved-slot branch (1169-1184) | semantics | producer | same; flashback prints the reverse DELETE for user inserts | Source L3; author flashback runs; TC flashback line PASS in CI | safe | flashback trigger arm not testable through the client (P-2) |
| `cdc_make_dml_loginfo` INSERT vs TRIGGER_INSERT | semantics | — | only the packed int and the CDC-only PK lookup differ | Source L3 | safe | none |
| Caller error handling and memory | semantics | — | every return code handled; no new leak | Source L3 | safe (removes a leak occurrence) | P-1 pre-existing |
| Compile variants (server/SA, debug/release) | semantics + coordinator | — | ternary compiles; no unused variable | local debug build (cubrid, cubridsa) L4; CI debug+release L4; static check 0 new | safe | none |
| Producer `rec_type` mark chain (client `ws_dirty` → `LC_FLAG_TRIGGER_INVOLVED` → `heap_update_logical`) | producer | semantics (Q1) | mark reflects the creator | Source L2-3, both reviewers independently | correct for SQL paths | U-1, U-2, (가), (나) as separate follow-up |
| Reserved-slot producers (commit assign, auto-commit, reference fixups, SA loaddb, system classes) | producer | semantics | only user-class client flushes reach the branch; no duplicate item | Source L3 | safe | U1 partitioned reference fixup (open, non-blocking) |
| HA / replication / log format | producer | — | no log byte or replication change | Source L2-3 | not applicable (no change) | old-log extraction not executed |
| CDC consumers (`cubrid_log.c`, flashback client, cci, jdbc) | semantics + producer | — | no consumer depends on value 3 here | Source L2 | safe | cubrid-jdbc submodule not checked out (no CDC API there by design) |
| Storage/performance | — | — | — | n/a: no I/O, page or buffer change | not applicable | — |
| Recovery | — | — | — | n/a: no log record produced or changed; extraction reads logs only | not applicable | — |
| TC `cbrd_27921.{sh,c,answer}` | tc (sonnet) | coordinator | discriminates base vs head; correct expected values; hygiene | Source L2-3; CI PASS at a9e3d490b (L4); SQL move identity diff (L4) | correct; 7 P3 items | base NOK not replayed by the coordinator (author evidence) |

Shared challenge Q1: semantics (opus) and producer (sonnet), answered independently; consistent results (see report).

## Addendum 2026-12-16: formal review of TC PR #5480

The first review of #5480 was a comment. On 2026-12-16 the TC head `72d1b22c63a63f065952f8ecbf9c967d33abd96d`, its base `57e5665dbe5ce3f5588c89c25493c22f243e3173` and the engine head `81480b5833ce36fad77820446487cc767a328d60` were unchanged, and the author had not replied to the notes. The conclusion above stands, and #5480 was [approved](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5480#pullrequestreview-6366338636). Nothing was run again.

Since the first review, GitHub reports that engine PR #8973 conflicts with `develop`, which has changed `log_manager.c`, `flashback.c` or `cubrid_log.c` in 19 commits since the PR's base. The author has to resolve the conflict. This approval does not cover the result. The default PR title of #5480 also still has to be replaced before the merge.
