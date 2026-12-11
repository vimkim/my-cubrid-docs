# Recovery / LOB-lifecycle reviewer report: CUBRID/cubrid#8914 (CBRD-27892)

## 1. Identity, scope, coverage

- **Pinned identity, verified twice (before and after the host restart):**
  - Worktree `/home/vimkim/gh/cb/CBRD-27892`, `git rev-parse HEAD` = `3afbd7dbb4caca8eb44755a009ca82c2d128ca32`, `git status --short` empty.
  - `git merge-base HEAD bb59e59b4f…` = `bb59e59b4f2906847434e6340507b5b8185ca310`.
  - `gh-pr-info`: PR 8914 OPEN, head `CBRD-27892-lob-column-dir`, base `develop`.
- **Assigned paths:**
  - `heap_file.c`: `heap_relocate_workspace_lobs`, `heap_lob_copy_to_column_dir`, `heap_lob_owner_class`, the server UPDATE transforms, `heap_object_relocate_lobs`.
  - `locator_sr.c`: `locator_finalize_oos_record`, `xlocator_relocate_lobs`.
  - `transaction_transient.cpp` (LOB locator table, `tx_lob_locator_clear`), `boot_sr.c` / `boot_sr.h`, `elo.c`, `es_posix.c`.
- **Also inspected:**
  - `object_template.c` (`obt_apply_assignments` LOB branch, `obt_update_internal` savepoint), `transaction_cl.c` (savepoint flush, partial abort).
  - `locator_cl.c` (`locator_mflush` decache), `log_manager.c` (commit at :5511, partial abort at :5987), `transaction_sr.c` (topop abort at :401).
  - `xlocator_force` / `locator_force_for_multi_update` / `locator_move_record`, `query_executor.c` LOB deletes, `execute_schema.c` (PROMOTE and the ALTER partition savepoint), `file_io.c` (`fileio_lob_remove_matching_dir`), `lob_locator.cpp`, `es.c`, `es_common.c`.
  - TC #5397 diff, for coverage only.
- **Context:** pending PR branches `origin/pr/8851`, `pr/8881`, `pr/8883`, `pr/9105`. None of their commits is in `origin/develop` or HEAD.
- **Coverage:** complete at source level (evidence level 3). There is no runtime evidence, as the brief requires. HA replication was not reviewed (other role).

## 2. Invariants checked and safety facts

**I1. The PR's relocation never deletes or renames a file that a committed row references.** Holds, level 3.
- `heap_relocate_workspace_lobs` acts only on states `TRANSIENT_CREATED` / `PERMANENT_CREATED` (heap_file.c:15738-15742). Only this transaction creates those states: `elo_create` (elo.c:116), copies (elo.c:315, :464), and state changes of its own entries.
- A committed file is either `NOT_FOUND` (skipped) or `TRANSIENT_DELETED` (elo.c:551; also skipped).
- A move happens only for `TRANSIENT_CREATED`, or for a `PERMANENT_CREATED` file whose entry still names exactly this top-level `ces_` path (heap_file.c:15768-15777). Everything else is copied, and a copy never touches its source (elo.c:448-470).
- Every client assignment produces its own file (object_template.c:2641 → `elo_copy`, rename at elo.c:264 or copy at :315). A second holder of the same handle therefore copies from the entry's `real_locator` after the first move. Two columns or rows sharing one LOB handle are safe.

**I2. A failed flush after relocation leaves no committed reference to a moved-away file.** Holds, level 3.
- `xlocator_force` runs inside a topop. On error, `xtran_server_end_topop(ABORT)` (locator_sr.c:9916) undoes the heap/index writes and calls `tx_lob_locator_clear(false, topop_lsa)` (transaction_sr.c:401).
- That pops the state pushed at relocation (`change_state` uses last_lsa = topop_lsa, transaction_transient.cpp:280-296).
- A copy failure restores the source state in place (heap_file.c:15786).
- The client object was decached at `locator_mflush` (locator_cl.c:4782-4788), and the partial abort also drops dirty mops (transaction_cl.c:1308-1320).

**I3. Commit keeps relocated files; rollback deletes only this transaction's created or changed entries.** Holds, level 3.
- At commit only `state != PERMANENT_CREATED` is deleted (transaction_transient.cpp:421-427).
- Rollback deletes entries at or after the savepoint (:463-465). The rename-back for a popped state is in-place: `es_rename_file` keeps the directory of the current file (es_posix.c `es_rename_path`, transaction_transient.cpp:449-453).
- **Caveat (feeds F1):** the PR description says rollback "restores the old name" (옛 이름으로 되돌린다). That is imprecise. After a move, rollback renames the file inside the column directory. It never moves it back to the top-level `ces_` directory, and the name gets mangled (the meta keeps its leading '/' and the suffix is duplicated). Values survive only through key-based lookup.

**I4. PROMOTE never deletes and rolls back atomically.** Holds, level 3.
- `heap_object_relocate_lobs` copies. It marks the value `HEAP_WRITTEN_LOB_ATTRVALUE` (heap_file.c:25950), so `heap_attrinfo_set_uninitialized` does not delete the old value (its delete runs only for `HEAP_WRITTEN_ATTRVALUE`, heap_file.c:14625).
- The statement runs under `UNIQUE_PARTITION_SAVEPOINT_ALTER` (execute_schema.c:1349, rollback at :1512). The copies are `PERMANENT_CREATED` after the savepoint, so a rollback deletes them and restores the rows to their intact root-directory files.

**I5. Moves never overwrite and lose nothing on a partial failure.** Holds, level 2-3.
- `link()` fails with EEXIST and the name is retried (es_posix.c:897-905, :942).
- If `link()` succeeds and `unlink(src)` fails, `dst` is removed and `src` stays (es_posix.c:951-955).
- No concurrent remover of this transaction's own `src` exists: entries are per-tdes, and the `ces_` cleanup runs only at boot, or at shutdown after `log_abort_all_active_transaction` (boot_sr.c:3160-3178).

**I6. Boot and shutdown cleanup touch only top-level `ces_*`.** Holds, level 2.
- `fileio_lob_remove_matching_dir("ces_")` uses a prefix match on base-dir entries only (file_io.c:6516-6580).
- Column directory names start with a digit (`es_make_lob_dir_name`, es_posix.c:997).

**I7. All client flush entry points relocate.** Holds, level 2.
- Insert: `LC_FORCE_FLAG_FROM_WORKSPACE` (locator_sr.c:9771).
- Update: locator_sr.c:9795.
- Multi-update: from_workspace=true at :8889.
- Partition move: `locator_move_record` propagates the flag at :7324 and :7342.

**I8. Crash points.**
- Crash after flush and before commit: the record is undone by recovery and the column-dir file leaks (declared risk).
- Process crash after commit: safe, because the link/unlink completes before the record write.
- OS power loss: there is no fsync of the directory. This is pre-existing and declared, and `rename()` in base had the same exposure.

## 3. Candidate findings

### F1: the relocation misses a transaction-created LOB whose key changed in a move and that the client then renamed in place
- **Proposed priority:** P3 (coordinator may raise to P2). NEW gap in the PR's fix; not a regression against base.
- **Failure:** a client-flushed row of table B commits with a LOB file inside table A's column directory. DROP or TRUNCATE of A (or DROP COLUMN of that attribute) later deletes B's value.
- **Location:**
  - heap_file.c:15738-15742: `lob_locator_find(elo->locator)` looks up by key, the text after the last '.' (lob_locator.cpp:56-62). It returns `NOT_FOUND` and skips the value.
  - elo.c:415 / es_posix.c:880: a move generates a new key K2, but the locator entry stays keyed by K.
  - elo.c:264: the client `elo_copy` renames a `TRANSIENT_CREATED` / `PERMANENT_DELETED` file in place in its current directory.
- **Preconditions:**
  - A LOB handle created before a savepoint: JDBC `createBlob`, CCI `cci_blob_new`, or C API `db_create_fbo`.
  - A client-path statement on table A (trigger, partition, view, ODKU…) whose flush relocates the LOB.
  - A rollback to a savepoint taken after the handle was created and before A's client rename. Three kinds qualify:
    - the template savepoint (`obt_update_internal`, object_template.c:2941/:2975; taken for PK/unique, FK, function index or force_flush);
    - a statement savepoint;
    - a user `ROLLBACK TO SAVEPOINT`.
  - The same handle reused in a client-path statement on table B, or on another LOB column; then COMMIT.
- **Schedule (code-traced):**
  1. `createBlob`: K = `ces_N/ces_temp.K`, `TRANSIENT_CREATED`, savept X.
  2. INSERT into A (PK + BEFORE INSERT trigger) with a duplicate id. Template savepoint S2. The client renames to `ces_N/dba.a.K` (`PERMANENT_CREATED`, push at S2). The flush in topop T relocates: `PERMANENT_DELETED`, then a move to `<A dir>/ces_x/dba.a.K2`, entry K → that path (push at T). The btree unique violation aborts topop T and the file is renamed in place inside A's column directory. `tran_abort_upto_system_savepoint(S2)` renames in place again and pops to `TRANSIENT_CREATED` with the locator in A's column directory. It is not deleted, because X < S2.
  3. INSERT into B (trigger) with the same Blob. The client `elo_copy` finds K as `TRANSIENT_CREATED` and calls `es_rename_file` in A's column directory. The new locator has key K2 and state `PERMANENT_CREATED`. The server relocation finds K2 as `NOT_FOUND`, skips it, and B's row stores A's column-dir path.
  4. COMMIT: entry K is `PERMANENT_CREATED` and is kept.
  5. DROP TABLE A: B's LOB is gone.
- **Attribution:**
  - Base (bb59e59b4) loses the same value at the next restart, because the client path leaves it in top-level `ces_`.
  - A server-path first attempt already produced the same misplacement in base.
  - So this is not a regression. It is a hole in the PR's stated invariant "every LOB this transaction created outside the owner's column directory is relocated".
- **Fix direction:** in `heap_relocate_workspace_lobs`, copy any `NOT_FOUND` value that lies under the LOB base path but outside the owner's column directory. Copying is always data-safe; the cost is a leak of the original. Alternatives: make the client `elo_copy` copy rather than rename when `real_locator` is under a column directory, or make the partial-rollback undo of a move restore the original directory.
- **Probe:** JDBC, autocommit off.
  - Setup: table t (PK id, b BLOB, BEFORE INSERT trigger) holding a committed row id=1; table t2 (id, b BLOB, BEFORE INSERT trigger).
  - Steps: `b = conn.createBlob(); b.setBytes(1, {0xaa})`; `INSERT INTO t VALUES(1, ?)` (expect -670); `INSERT INTO t2 VALUES(1, ?)` with the same `b`; commit; `SELECT b FROM t2` and print the locator; `DROP TABLE t`; commit; `SELECT blob_to_bit(b) FROM t2`.
  - Expected: the locator is under `<t2 hfid>_<attr>`, and the final select returns X'AA'.
  - Predicted failure: the locator is under `<t hfid>_<attr>`, and the final select fails with "External file … was not found".
- **Evidence level:** 3. Unproven at runtime.

### F2: a savepoint rollback still loses a client-path LOB at COMMIT, through the pre-existing TRANSIENT_DELETED bug
- **Proposed priority:** P2 if this PR may merge before #8851 or #8881; P3 otherwise. Pre-existing root cause, newly reached by this PR's target tables.
- **Failure:** a row inserted in this transaction through the client path, whose LOB is deleted after a savepoint and then rolled back, loses its LOB at commit.
- **Location:**
  - transaction_transient.cpp:463-465: a partial rollback keeps a `TRANSIENT_DELETED` entry added after the savepoint.
  - :421-427: commit then deletes that file.
- **Why the PR changes it:**
  - Base: the client-path row keeps key K, so a later delete makes K `PERMANENT_DELETED`, which a savepoint rollback pops. The value survives until restart.
  - Head: the relocation move gives the row key K2. The later delete finds `NOT_FOUND` and adds a `TRANSIENT_DELETED` K2 entry (elo.c:551), which survives the partial rollback. COMMIT deletes the file.
- **Schedule:** csql in CS mode with autocommit off (deterministic).
  ```
  create table t (id int, b blob);
  create trigger tri before insert on t if new.id < 0 execute reject;
  create trigger tru before update on t if new.id < 0 execute reject;
  commit;
  insert into t values (1, bit_to_blob(X'aa'));
  savepoint s1;                                    -- flushes (transaction_cl.c:1183): relocation K -> coldir, key K2
  update t set b = bit_to_blob(X'bb') where id=1;  -- refetched old value: TRANSIENT_DELETED K2
  rollback to savepoint s1;
  commit;
  select blob_to_bit(b) from t;
  ```
  - Expected after a complete fix: X'aa'.
  - Predicted on head: "External file … not found" immediately, with no restart.
  - Predicted on base: X'aa' until restart.
  - Control: the same script without triggers fails on both base and head. That is the pre-existing CBRD-28540 / CBRD-27964 bug.
- **Fix:** already exists in pending PRs #8851 (commit 5dff2aa4ec, same author) and #8881 (commit 9d04e2804e). Recommend making #8914 depend on #8851 (merge order), or add this case to the `cbrd_27892` TC.
- **Further hazard:** the #8881 commit message claims "Such entries are only created for files the transaction did not create". Key-changing moves make that claim false, and this PR adds such moves to the client path.
- **Evidence level:** 3.

### P-1: PRE-EXISTING, not this PR (separate issue candidate)
- **Proposed priority:** P2.
- **Failure:** `TRANSIENT_DELETED` reuse ignores the destination table. elo.c:284-294 (client `elo_copy`) and elo.c:431-441 (`elo_copy_with_prefix`) reuse the same path and drop the entry.
- **Example:** an AFTER UPDATE trigger that archives `old.b` into a history table h:
  - `update t set b=...` puts the old L0 in `TRANSIENT_DELETED` (object_template.c:2624).
  - The trigger's `INSERT INTO h VALUES(obj.id, old.b)` reuses L0, which sits in t's column directory.
  - `TRUNCATE t` or `DROP TABLE t` then deletes h's value.
- **Paths:** affects both the server and client paths in base and head. The PR's relocation skips it (`NOT_FOUND`).
- **Probe:** the CSQL schedule above. Confirm that the `old` correlation is accepted in an AFTER UPDATE action.
- **Evidence level:** 3.

### P-2: PRE-EXISTING, outside the PR's claim
- Rows that base's server UPDATE wrote with the LOB in the partition's own directory stay vulnerable to a later partition move plus DROP PARTITION. The PR fixes new writes only.
- PROMOTE handles such files; DROP PARTITION does not.
- A `TRANSIENT_DELETED` entry that survived a partial rollback (pre-existing bug state) makes PROMOTE's copy a no-op (elo.c:431-441). That row keeps pointing into the root column directory, so a later DROP of the root loses it. #8851/#8881 fix this.

## 4. Shared-challenge answer (independent)

**Yes, reachable sequences exist.** None of them comes from the PR's relocation (client flush, server UPDATE to the root column directory, or PROMOTE) deleting or renaming a file that a committed row references.

- **(a) F2:** INSERT (trigger table); SAVEPOINT; UPDATE or DELETE; ROLLBACK TO; COMMIT. The committed row points to a deleted file, at commit time. Root cause: pre-existing locator-table partial rollback, newly reached for client-path rows.
- **(b) P-1:** UPDATE with an archiving AFTER trigger, COMMIT, then TRUNCATE or DROP of the source table. The archived row loses its file. Pre-existing.
- **(c) F1:** a LOB handle reused after a rollback into another table, then DROP of the first table. A gap in the PR's fix.
- **"Rollback leaves the pre-statement committed value pointing to a missing file":** yes, but pre-existing and unchanged by this PR. A committed L0 is deleted inside a failed statement or after a savepoint (`TRANSIENT_DELETED`), the rollback restores the row, and COMMIT deletes L0 (transaction_transient.cpp:463-465, :421-427). Fixed by #8851/#8881, neither of which is in develop.
- **No new loss path from the PR's own mechanisms.** Decisive facts: I1 (move only for this transaction's `TRANSIENT_CREATED` file or a top-level file named by its own entry; otherwise copy; heap_file.c:15738-15790), I2 (topop abort pops the relocation; locator_sr.c:9916, transaction_sr.c:401), I3 (commit keeps `PERMANENT_CREATED`), I4 (PROMOTE copies only, under a savepoint), and I5 (no overwrite).
- **Items from the question I traced:**
  - Unique-violation retry, multiple flushes of one object, two rows or columns sharing one value, INSERT…SELECT, triggers reading the new row: each traced and found safe for committed values, apart from F1 and the declared leaks.
  - A pinned re-flush copies from `real_locator`; it leaks but loses nothing.

## 5. Rejected hypotheses (with evidence)

- **R1. A move removes a file that another live row still uses.** Rejected: every assignment produces its own file, and a second holder copies from `real_locator` (heap_file.c:15768-15770 strcmp gate; elo.c:448-470).
- **R2. A topop or template-savepoint abort after relocation leaves the record pointing to a moved file.** Rejected: the record is undone by the same abort, the entry is reverted, and the file is renamed in place.
- **R3. A copy failure leaves the source `PERMANENT_DELETED` and commit deletes it.** Rejected: the state is restored at heap_file.c:15786, and the topop abort pops it anyway.
- **R4. `elo_copy_with_prefix` loses the only copy after a move.** The PR fixed the allocation case. The remaining `change_state` failure path (elo.c:421-425, `es_delete_file(out_uri)`) is unreachable today: `xtx_change_state_of_locator` errors only on a missing key or tdes. It needs a re-check if #8883's new ER_ES_INVALID_PATH refusal lands; I traced it as still unreachable.
- **R5. A link/unlink partial failure deletes `dst` after `src` is gone.** Rejected: `src` has no concurrent remover (I5). A hardening idea: skip `unlink(dst)` when `unlink(src)` fails with ENOENT.
- **R6. Boot or shutdown cleanup hits column directories.** Rejected (I6).
- **R7. PROMOTE deletes or moves files that old snapshots still use.** Rejected (I4).
  - Old versions keep root column-directory files until the root is DROPped.
  - Unproven edge: an RR reader that pins only the former partition and reads after a later root DROP would get ENOENT. Read failure, not committed loss; P3 at most.
- **R8. PROMOTE fails part-way and leaves the class promoted.** Rejected: savepoint at execute_schema.c:1349/:1512.
- **R9. The multi-update or partition-move flush skips relocation.** Rejected (I7).
- **R10. A pinned, stale workspace record carrying a column-dir path whose file was moved away skips relocation and stores a dangling path.** Reachable only through nested C API templates combined with a server-side update of the same row. Not reachable from SQL; stale-overwrite is a general pre-existing workspace issue.
- **R11. The `xtx_has_lob_locator` fast path skips a needed relocation.** Rejected: any transaction-created value has an entry; entries are removed only together with their file, or by the `TRANSIENT_DELETED` drop (see P-1).

## 6. Unresolved questions

- Whether a BLOB is allowed as a CLASS or SHARED attribute. Those live in class objects, which relocation skips (`OID_IS_ROOTOID` / system class gate, locator_sr.c:6775). If allowed, base and head both lose them at restart.
- Key collisions: the key is the µs timestamp plus `rand()%10000` (es_common.c:104-110). This is a theoretical pre-existing aliasing risk in the locator table.
- No runtime confirmation for F1, F2 or P-1. The cheapest decisive probes are listed above: F2 and P-1 are pure CSQL; F1 needs JDBC or CCI.

## 7. Budget

About 80 tool calls, read-only throughout. Nothing was built, run, or written.