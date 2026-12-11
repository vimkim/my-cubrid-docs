# Code review: CUBRID/cubrid#8914 at 3afbd7d and TC CUBRID/cubrid-testcases-private-ex#5397 at bf4c057

Goal: first full review (Batch 5 Unit 15) of engine PR [#8914](https://github.com/CUBRID/cubrid/pull/8914) ([CBRD-27892](http://jira.cubrid.org/browse/CBRD-27892), "Keep a LOB written through a client template in its column directory so a restart does not delete it", author `hornetmj`), and of its TC PR [#5397](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5397).

**Most consequential result:** the new post-flush decache in `locator_mflush()` can free the instance memory that `obt_apply_assignments()` still uses. This happens when a BEFORE UPDATE trigger flushes a row that was already dirty, and the trigger then reads that row through `obj.<attr>`. The likely result is a lost UPDATE, or client heap corruption. Two independent reviewers (opus and sonnet) traced the same chain. Execution on a base-equivalent build confirmed every precondition up to the new decache call. The head itself could not be executed, because the user forbade local compilation during this review. So the item stays a **material unverified risk (U1)**, and it blocks APPROVE.

## Snapshot

| Item | Value |
|---|---|
| Engine repository | CUBRID/cubrid #8914, base `develop` |
| Engine base = merge base | `bb59e59b4f2906847434e6340507b5b8185ca310` |
| Engine head | `3afbd7dbb4caca8eb44755a009ca82c2d128ca32` |
| Engine comparison | `git diff bb59e59b4f2906847434e6340507b5b8185ca310 3afbd7dbb4caca8eb44755a009ca82c2d128ca32`: 18 files, +913/-89, patch sha256 `6428430f4d816540b96ed95f5ca1d67d6bf817e65e4b623033ffa1d6e9c5308f` |
| TC repository | CUBRID/cubrid-testcases-private-ex #5397 (bot-authored TC PR), base `develop` |
| TC base = merge base | `05b671881fd165791ab747b415bc8a94c08591c7` |
| TC head | `bf4c057d2fc083fe83527f8b6ee124a556330430` |
| TC comparison | 1 file (`shell/_06_issues/_26_2h/cbrd_27892/cases/cbrd_27892.sh`), +228, patch sha256 `09e33e5a1ea3e775f37f0a15e91b79e32d4205ed68fabff64214b4b2bec001a3` |
| SHAs rechecked | Both heads and bases were rechecked live before publication. They were unchanged. |

## Verdict and follow-up

| PR | Verdict | Follow-up review required | Formal review |
|---|---|---|---|
| Engine #8914 | `incomplete`, with one material unverified risk (U1). Confirmed defects: 0, because nothing was replayed on head. | **yes.** U1 must be resolved before merge: fix it, or show a head-build replay that refutes it. | `REQUEST_CHANGES` |
| TC #5397 | `no-confirmed-findings` (P3 notes only) | no | `APPROVE` |

Why the engine verdict is not `changes-required`: the policy requires a coordinator replay on the reviewed implementation, and a head build was not allowed. The risk is material: a lost update or heap corruption on a COMMIT-able, SQL-reachable path. Two seats traced it independently, and its preconditions were confirmed at runtime. Per policy it therefore blocks APPROVE.

## Unverified material risk

### U1 (proposed P1). Use-after-free of the instance MOBJ in `obt_apply_assignments()` after the new LOB-class decache

**Introduced by this PR.** The flawed `decached` heuristic already exists in base. Base never freed the object on an ordinary flush, so the heuristic was harmless there.

The chain:

1. The PR adds `decache_lob = !WS_ISPINNED (mop) && locator_class_has_lob_attribute (class)` to `locator_mflush()`, followed by `ws_decache (mop)` ([locator_cl.c:4782-4788 @3afbd7d](https://github.com/CUBRID/cubrid/blob/3afbd7dbb4caca8eb44755a009ca82c2d128ca32/src/transaction/locator_cl.c#L4782-L4788)). Every flush of a dirty, unpinned instance of a class with a BLOB/CLOB attribute now frees its MOBJ.
2. `obt_apply_assignments()` UPDATE path ([object_template.c:2516-2563](https://github.com/CUBRID/cubrid/blob/3afbd7dbb4caca8eb44755a009ca82c2d128ca32/src/object/object_template.c#L2516-L2563)):
   - It gets `mobj` from `access_object()`.
   - The row is **not pinned** across `tr_before_object()` ("set pin after before trigger").
   - It re-fetches only if `object->decached || cleaned`.
   - It then writes through `mem = mobj + offset` (line 2579 onward).
3. When the row is already dirty at template start (`was_dirty`), it is not cleaned. Inside the BEFORE trigger, `eval_action()` calls `do_flush_before_trigger()` → `locator_all_flush()` → `locator_mflush()`. On head that call decaches the row: `ws_decache` frees `mobj` and sets `decached = 1`.
4. The trigger statement evaluates `obj.<attr>` (`pt_set_trigger_obj_post` → `pt_eval_path_expr` → `db_get`). That re-fetches the row, and `ws_mop()` resets `decached = 0` ([work_space.c:716](https://github.com/CUBRID/cubrid/blob/3afbd7dbb4caca8eb44755a009ca82c2d128ca32/src/object/work_space.c#L716)).
5. Back in `obt_apply_assignments()`, `decached == 0 && !cleaned`, so there is no re-fetch. `obj_get_value` reads freed memory, and `obj_assign_value` writes into freed memory. `ws_dirty` then flushes the refetched copy, which does not contain the assignment.

**Expected impact:** the UPDATE is silently lost after COMMIT, or the client heap is corrupted, or the client crashes (csql or CAS). Any column of a LOB-class row is affected, not only LOB columns.

**Reachability.** The class needs a LOB column and a BEFORE UPDATE trigger whose action statement references `obj.*`. The row must also be dirty when its own template starts. Paths that make it dirty:
- SQL: the trigger updates another row of the same table, as in the probe below.
- C API: two `db_put` calls on the same object.
- CCI/JDBC: `oid_put`, or an updatable ResultSet updating the same row twice.
- Possibly MERGE or a multi-table UPDATE that matches one target row twice (not probed).

All of these work at the default READ COMMITTED.

**Evidence.**
- Source path: level 3. It was traced independently by the concurrency reviewer (opus, `reviewers/concurrency.md` CF-1) and the systems reviewer (sonnet, `reviewers/systems.md` C1).
- Preconditions: level 4, run against a base-equivalent build, `evidence/probe-cf1/`:
  - Install: `CUBRID 11.5.0.3371-1a586da` debug, SA mode. It is develop-based and includes the `was_dirty` logic of #8636. Its `object_template.c` is identical to base. Its diffs against base in `locator_cl.c`, `work_space.c` and `trigger_manager.c` do not touch this path.
  - Command: `gdb -batch -x cf1.gdb --args csql -S ... -i u3.sql`, exit 0.
  - Observed: on the outer template of row 2 (OID 0|5377|2), `was_dirty = true`, `cleaned = false`, `object->dirty = 1`, `pinned = 0`, `decached = 0`, `mobj == object->object`.
  - Observed: `do_flush_before_trigger → locator_all_flush → ws_map_dirty → locator_mflush (mop == that object)` is then hit with `dirty = 1 pinned = 0`. That is exactly where head's new `decache_lob` frees it.
- Base result: the same SQL returns the correct `(1,10,0),(2,10,1)` on both `cc94778` and `1a586da`.
- Not executed: steps 3b-5 on head (free, `decached` reset, write through freed memory). No head build was allowed (see Coverage).

**Probe (the next decisive check, needs a head debug build):**

```sql
CREATE TABLE tu (id INT PRIMARY KEY, x INT, y INT, b BLOB);
INSERT INTO tu (id, x, y) VALUES (1, 0, 0), (2, 0, 0);
CREATE TRIGGER tu_bu BEFORE UPDATE ON tu EXECUTE UPDATE tu SET y = y + 1 WHERE id = obj.id + 1;
COMMIT;
UPDATE tu SET x = x + 10;
COMMIT;
SELECT id, x, y FROM tu ORDER BY id;   -- expected (1,10,0),(2,10,1)
```

Run it under valgrind (look for an invalid write in `obj_assign_value`/`setmem`, freed by `ws_decache ← locator_mflush ← do_flush_before_trigger`). Alternatively, under gdb with `break object_template.c:2563` printing `mobj`, `object->object` and `object->decached`. On head the predicted value is `mobj != object->object` for row 2.

**Fix direction (either one):**
- Re-derive `mobj` after `tr_before_object()` whenever `object->object != mobj` or `object->object == NULL`, instead of trusting `object->decached`. This also closes the latent base heuristic.
- Pin the instance across the BEFORE trigger, as `obj_delete()` already does.

Add the probe as a TC case.

## Non-blocking findings and notes (P3 or coordination)

| ID | Source | Item | Attribution |
|---|---|---|---|
| N1 | recovery F2, storage F1 | A LOB entry in state `LOB_TRANSIENT_DELETED` survives a statement-level or savepoint partial rollback (`transaction_transient.cpp:463-465`), and COMMIT then deletes the file (`:421-427`). **Reproduced on develop** (`evidence/probe-td/`, SA): a committed BLOB is gone after a failed multi-row UPDATE followed by COMMIT (`External file ... was not found`). The PR's relocation gives a client-path LOB a new key (the suffix after the last `.`), so later deletes of client-created LOBs in the same transaction now take this path too. In base these LOBs were tracked as `PERMANENT_CREATED → PERMANENT_DELETED` and survived the partial rollback. They were then lost at restart anyway, so this is not a regression. | Pre-existing, tracked as [CBRD-28725](https://jira.cubrid.org/browse/CBRD-28725) (Develop). Fix work exists in #8851 / #8881. Coordinate merge order with #8851, which the PR body already flags, and rerun the rollback scenarios after whichever lands second. |
| N2 | recovery F1 | Gap in the PR's relocation invariant. A LOB handle created before a savepoint is relocated into table A, then rolled back. The rollback renames the file in place inside A's column directory. The same handle is then reused for a row of table B. The client `elo_copy` renames it again in place under a new key. Relocation sees `NOT_FOUND`, so B's committed row points into A's column directory, and `DROP TABLE A` deletes B's value. This needs a JDBC/CCI `createBlob` handle. Not a regression: base loses the same value at restart. | NEW gap, P3, source-only (level 3). Suggested fix: also copy `NOT_FOUND` values that lie under the LOB base but outside the owner's column directory. |
| N3 | recovery P-1 | An AFTER UPDATE trigger that archives `old.b` into another table reuses the `TRANSIENT_DELETED` path (`elo.c:284-294`, `:431-441`), which stays in the source table's directory. A TRUNCATE or DROP of the source table then deletes the archived value. | Pre-existing, unverified. Candidate for a separate issue. |
| N4 | HA F2, storage obs. | The column directory is named with the root's HFID plus the partition's `attrid`. This is safe only while partition attribute ids equal the root's, which holds by design: `retain_former_ids` and `partition_parent_atts`. | P3 hardening. The SQL probe is in `reviewers/ha.md`. |
| N5 | HA F4 | `xlocator_relocate_lobs()` does not check that the OID it receives is not a partition. Only a modified client can reach this, and the sibling `LC_UPGRADE_INSTANCES_DOMAIN` behaves the same way. | P3 hardening. |
| N6 | concurrency CF-2, systems C2 | A pinned instance that the server relocated keeps the stale client locator. A client `elo_read` before the re-flush then gets ENOENT. Reachable only through C API nested templates. | P3. Same family as the PR's declared risk 1. |
| N7 | concurrency CF-3 | The declared RR/SERIALIZABLE `-1158` conflict after PROMOTE also hits `SELECT ... FOR UPDATE` and client fetch-for-update, and an update of any column of a relocated row, not only LOB columns. Plain reads and READ COMMITTED are unaffected. | P3. Clarify in the PR Remarks. |
| N8 | storage F2 | PROMOTE of a LOB table X-locks and fetch-copies every row, and reads OOS payloads, even when no row needs relocation. Not measured. | P3 performance. |
| N9 | systems | `HFID hfid` in `heap_relocate_workspace_lobs` is assigned only under `hfid_read`, so a future `-Wmaybe-uninitialized` could fire. The `link()` fallback list omits ENOSYS and EACCES. The EEXIST retry is unbounded in code, the same as the copy variant. | P3 nits. |
| N10 | HA F3 | With a shared `lob-base-path` HA layout after PROMOTE, the replicated `DROP TABLE` of the old partitioned table removes files that the slave rows still name. Base loses the same data on the master. | Pre-existing in kind. Document it. |

The DROP PARTITION leak of LOBs assigned by a server UPDATE (HA F1) is already declared in the PR Remarks and is not repeated here.

## TC #5397 findings (all P3, non-blocking)

- T1. The PR title is still the bot default `[CBRD-27892] Draft: TC changes for PR CUBRID/cubrid#8914`. Per `shell/AGENTS.md:36`, replace it before the merge handoff, because the squash commit takes the title.
- T2. `dml.sql` and `read.sql` are never removed (`do_cleanup`, line 47). Add them to the cleanup.
- T3. Line 184 (`select 'x', count(*), 0 from x;`) is dead. Either assert it (`7 no row left in x`) or remove it.
- T4. No verdict proves that the bug path was taken or that the restart happened (the stop logs are not checked). Optional.
- T5. Coverage gaps against the engine PR text: REPLACE/MERGE, REORGANIZE/REMOVE PARTITIONING, PROMOTE + ROLLBACK, assignment from a stored LOB (the copy branch), SA mode, and the U1 scenario. These are suggestions, apart from U1, which should get a case together with its fix.
- T6. The TC PR body cites an older engine head (159bf109c) and gives debug results only.
- Rules check: `cubrid-tc-rules-check --repo /home/vimkim/gh/cb/CBRD-27892-pr-5397 --branch bf4c057d2fc083fe83527f8b6ee124a556330430 --base 05b671881fd165791ab747b415bc8a94c08591c7` exited 0 with PASS. The checker implements SQL rules only and skipped the shell file. Shell rulebook conformance was checked by hand against `shell/rules/writing-rules.md` and `test-perspectives.md`. `bash -n` exit 0, `git diff --check` exit 0, and shellcheck gave two harmless warnings.
- CI: `cubrid-tcc history` shows `cbrd_27892.sh` **PASS** at exactly engine `3afbd7dbb4ca` + TC `bf4c057d2fc0` (run 48080325751, shell shard 16, optdebug).

## Safety facts and effects outside the diff (cleared, source level unless noted)

| Effect | Safety fact | Owner | Level |
|---|---|---|---|
| Relocation never deletes or renames a file that a committed row references | Only states `TRANSIENT_CREATED` and `PERMANENT_CREATED` relocate. A move happens only when the locator entry still names the same top-level `ces_` file (`heap_file.c:15738-15777`). Otherwise the file is copied. Each client assignment makes its own file. | recovery, storage | 3 |
| A failed flush after relocation | The topop abort undoes the heap and index writes, and `tx_lob_locator_clear(topop_lsa)` pops the relocation state (`locator_sr.c:9916`, `transaction_sr.c:401`). A copy failure restores the source state (`heap_file.c:15786`). | recovery | 3 |
| PROMOTE | Copies only and never deletes. It runs under the ALTER savepoint. Rollback deletes the copies (`PERMANENT_CREATED` after the savepoint). Old versions are kept by an MVCC update. SCH_M lock. | recovery, concurrency | 3 |
| `link()`/`unlink()` move | EEXIST retries with a new name. A failed `unlink(src)` removes `dst` and keeps errno. No concurrent remover of the transaction's own `src` exists. A crash leaves at most an extra name. | systems, recovery | 3 |
| Rebuilt record | `heap_prepare_record_keep_header` is byte-identical to the base OOS preparation. The rebuild excludes LOB copies. Growth goes through the OOS planner. | storage | 3 |
| HA / applier | Excluded on both client and server. Replication carries the relocated (final) record. PROMOTE relocation is suppressed from replication by `do_statement`. | ha | 3 |
| DDL directory lifetime | No partition DDL deletes the root column directory while rows exist. Internal promotes do not relocate. `heap_lob_owner_class` is correct, because partitioned classes cannot be in a hierarchy. | ha | 3 |
| Protocol | The request is appended at the end of the list, as in the #8337 precedent. All tables are built from the macro. CS and SA branches exist. | systems, ha | 2-3 |
| Post-flush decache, except U1 | `locator_mflush` serialises the row before the decache. Pinned holders are skipped. The `locator_internal_flush_instance` retry no longer reads freed memory. Failure re-caches from the copy area. | concurrency, systems | 3 |
| Performance without LOB locator entries | Returns before any class representation lookup (`xtx_has_lob_locator`). The author measured +4.8% server instructions only for LOB tables in transactions that hold locator entries. | storage | 3 (author measurement) |

## Coverage and verification

See [coverage.md](coverage.md). Every changed path has an owner, and both shared challenges ran with two models each:

- Q1 (data loss after commit/rollback): recovery (opus) and storage (sonnet). Both answered "yes, through the pre-existing `TRANSIENT_DELETED` rollback hole" (N1). Recovery also found N2 and N3. Both found no loss caused by the relocation mechanism itself.
- Q2 (decache use-after-free): concurrency (opus) and systems (sonnet). Both independently found U1.

Checks actually run:

| Check | Command or source | Result |
|---|---|---|
| Existing CI at the exact head | commit statuses on `3afbd7dbb4`, run 48080325751 (`evidence/ci-*.txt`) | build debug/release, sql and medium passed. shell and sql_by_cci failed. `cubrid-tc-health pr 8914 --head 3afbd7d`: 4 shell failures, 3 flaky and 1 untriaged-repeated (`cbrd_27239_roundtrip`, 77 PRs), 0 likely-new. The PR body attributes sql_by_cci (326) to base. |
| New TC in CI | `cubrid-tcc history shell/_06_issues/_26_2h/cbrd_27892/cases/cbrd_27892.sh --suite shell` | PASS at engine 3afbd7dbb4ca + TC bf4c057d2fc0 |
| N1 reproduction | `evidence/probe-td/` (develop cc94778 debug, SA) | committed LOB lost; existing issue CBRD-28725 |
| U1 preconditions | `evidence/probe-cf1/` (1a586da debug, SA, gdb) | preconditions confirmed; base result correct |
| TC rules | `cubrid-tc-rules-check` with the head SHA | exit 0 PASS; shell file not covered |
| Static check | `cubrid-static-check bb59e59b 3afbd7db` | not run: no compile database, because the build was interrupted by a host restart and local compilation was then forbidden (`evidence/static-check.err`) |
| Head build, TC replay, U1 replay | — | **not run**: the user forbade local compilation (2026-12-11, host recovery) |

Limitations:
- No head execution.
- No HA slave measurement.
- No measurement of PROMOTE copy cost.
- MERGE and duplicate-target multi-table UPDATE were not probed for U1.
- JIRA text was not fetched; the review relies on the PR body.

## Dropped and rejected candidates

- Recovery: 11 hypotheses rejected with evidence (R1-R11 in `reviewers/recovery.md`).
- Storage: 10 (section 5).
- Concurrency: 13 (section 5).
- Systems: 7 (section 5).
- HA: 11 (section 5).
- TC: 11 (section 6).
- HA F1 (DROP PARTITION leak of LOBs assigned by a server UPDATE) is dropped as a duplicate of the PR's declared Remark.
- Storage F3 (rename-back stays in the column directory) is folded into N2 as its mechanism.

## Budget accounting

- Mode: bounded. No explicit absolute budget was given, and no hard cap was enforced.
- Agents: 6 reviewers (2 opus, 4 sonnet, effort xhigh per the pstack rule) plus the coordinator.
- Interruption: all 6 were interrupted by a host restart at 20:20 KST and resumed from their transcripts. There were no fresh restarts.
- Reported subagent tokens (measured, final segment only):

| Reviewer | Tokens | Tool calls |
|---|---|---|
| TC | 190k | 26 |
| HA | 270k | 65 |
| Storage | 358k | 36 |
| Systems | 358k | 68 |
| Recovery | 295k | 51 |
| Concurrency | 320k | 88 |

- Usage before the restart and coordinator usage: unknown.
- Every reviewer reported staying within its ~150 tool-call target.
- Coordinator runtime work: two SA probes on existing installs; no compilation.
