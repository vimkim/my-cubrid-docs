# Recovery and LOB-lifecycle review: CUBRID/cubrid#8914 (CBRD-27892) at `361b4c1203`

## Result

I found **no new recovery or LOB-lifecycle defect** from combining the PR with the merged develop commits. #9462 closes the earlier REC-2, N2 and S2 notes. I have no blocking item in this lane. One contrived P3 residual is recorded below (R1).

All conclusions are source-only (evidence level 3 or lower). Nothing was built or run.

## Pinned identity

| Item | Value |
|---|---|
| Worktree | `/home/vimkim/gh/cb/CBRD-27892`, clean |
| Head (`git rev-parse HEAD`) | `361b4c120330a66f9a0d7b0462ef992e47e3186b` |
| Base = merge base | `d0f62c4400d4cb86b3452bd186981f89012cc2de` |
| Previous base / previous reviewed head | `60f8fbe6a6` / `f1d8dd7a6c` |

- The PR's added and removed lines in `heap_file.c`, `locator_sr.c`, `elo.c`, `es_posix.c` and `transaction_transient.cpp` hash the same for `60f8..f1d8` and `d0f6..HEAD`.
- The PR's only own change in `transaction_transient.cpp` is `xtx_has_lob_locator()`. The deletion-state rules and the rollback loop come from develop.
- No caller remains for the symbols #9462 removed (`lob_locator_is_valid`, `lob_locator_meta`, `lob_locator_put_meta`).

## Inspected paths

- **Read for the questions:** `transaction_transient.cpp`, `elo.c`, `es.c`, `es_posix.c`, `heap_file.c` (copy, relocation, serialization and owner-class functions).
- **Cross-boundary:** `locator_sr.c` (force, finalize, resolve, attribute force, PROMOTE relocation), `log_manager.c` and `transaction_sr.c` (abort order), `transaction_cl.c`, `work_space.c` and `locator_cl.c` (client decache), `execute_schema.c` (PROMOTE).
- **Merged commits:** #9462 and #9502 diffs; #9532 message and parts of its diff; the relevant hunks of #9330; stat or path scans of the rest.
- I did not review the `f1d8..HEAD` F1 fix (`c9af6d1081`, `6451469cb3`) beyond what Q6 needs.

## Q1. #9462 with this PR

**Order on rollback.** Heap and file undo runs first, then the locator tree is processed. Partial abort is `log_manager.c:6452` then `:6457`. Full abort is `:6096` then `:6135`. Full rollback renames nothing for files this transaction made: it only deletes the current name. It pops states only when the bottom state is `TRANSIENT_DELETED` (`transaction_transient.cpp:561`), and such entries never move.

| Source state | What moves it | ROLLBACK TO or failed statement | Full ROLLBACK |
|---|---|---|---|
| `TRANSIENT_CREATED` before the savepoint (app handle) | Server: `ces_temp` to column dir (`elo.c:442-467`). Client: `es_rename_file` to `ces_NNN` (`elo.c:287-305`), then relocation | Each level is moved back to its exact previous name (`transaction_transient.cpp:581-587`) | Current name deleted |
| `TRANSIENT_CREATED` after the savepoint | Same | Moved back through its levels, then deleted | Deleted |
| `PERMANENT_CREATED` before the savepoint | Stored rows: relocation skips a file already in the owner dir (`heap_file.c:18085`); a copy to another place never moves (`elo.c:490-512`). A reflush of a pinned object copies, because `real_locator != elo->locator` (`heap_file.c:18102`) | Copies are deleted, originals untouched | New files deleted |
| `PERMANENT_CREATED` after the savepoint | Relocation | Deleted | Deleted |
| `TRANSIENT_DELETED` / `PERMANENT_DELETED` | Relocation skips both (`heap_file.c:18063`). The server path passes `move_deleted=false`, so it copies or rebinds (`elo.c:435-439`). The client path may rename in place for `PERMANENT_DELETED` | An in-place rename is moved back exactly | As above |

- A client copy that is not yet flushed cannot straddle a SQL savepoint, because `tran_savepoint_internal()` flushes first (`transaction_cl.c:1427-1437`).
- **Previous directory exists?**
  - `ces_temp_*` is swept only by `boot_sr.c:2652`, `:3213` and `:5603`.
  - I found no runtime removal of top-level `ces_NNN`.
  - Column directories are removed by DROP or TRUNCATE as a commit postpone (`locator_sr.c:19917`), so they survive a rollback.
  - The one exception is undo of a directory created after the savepoint (`locator_sr.c:19879`); see R1.
- **Clobber by the replacing rename?** I see no realistic path. A name is meta plus microsecond time plus random (`es_posix.c:110`). `es_rename_file` keeps the unique part and only that same file carries it, so nothing else can take the vacated name.
- **Failure branch.** `std::strcpy (savept->locator, entry->top->locator)` (`:587`) copies between two `ES_URI` buffers of `PATH_MAX + 8` (`es.h:33-35`), so it is safe.
  - If the move fails, the restored row names the old path and the file stays at the new one. That is #9462's own design and needs a filesystem fault or R1.

## Q2. Status of the earlier notes

| Note | Status at this head | Why |
|---|---|---|
| REC-2a = N2 (handle moved into table A, rolled back, reused in B) | **Resolved by #9462** | The file returns to `ces_temp/...K0`, not renamed inside A's directory. The reuse starts from `TRANSIENT_CREATED` again and relocates into B |
| REC-2b (flush topop abort, dirty client row keeps the old name) | **Resolved** | The topop abort calls `tx_lob_locator_clear` (`transaction_sr.c:452`), and `xtran_server_start_topop` separates the states (`:372`). The cached name is valid again |
| S2 (post-failure rename inside the column dir) | **Resolved** | Same mechanism |

Nothing got worse, apart from the narrow combination in R1.

## Q3. #9502, mixed BFILE and BLOB rows through ODKU

BFILE files go to the root's column directory and internal LOB chains go to the row's partition.

- **Server path.** The new branch in `locator_attribute_info_force` only calls `pending->set_internal_lob_class(row_class_oid)`. That value is read at `heap_file.c:18848`, inside the `TP_IS_LOB_TYPE` branch, which is BLOB/CLOB only (`object_domain.h:255-256`). BFILE goes through `heap_attrvalue_copy_lob` (`heap_file.c:17391`) and then `heap_lob_owner_class` (`:17976`), which returns the root for both the root and a partition.
- **Client-template path.** The rebuilt record is relocated at `locator_sr.c:9935`. An unrebuilt one is relocated in `locator_finalize_oos_record`. Both reach `heap_relocate_workspace_lob_values`, which uses the owner class.
- **PROMOTE** writes into the promoted class's own directory, and that class is no longer a partition.

I found no write path at this head that puts a BFILE in a partition's directory.

## Q4. #9532, interrupted partition DDL

No committed row can be left pointing to a removed file.

- `CREATE TABLE ... PARTITION BY` does not call the relocation. The only caller is `execute_schema.c:8424`, in PROMOTE.
- PROMOTE runs under `UNIQUE_PARTITION_SAVEPOINT_ALTER` (`execute_schema.c:1344`, abort at `:1575-1577`).
- `heap_object_relocate_lobs` only copies (`heap_file.c:28987` onward). The copies are added after the savepoint, so rollback restores the rows and deletes only the copies.
- A deadlock abort skips the savepoint rollback, but the full abort deletes the same copies.

## Q5. Crash after a relocation move and before commit

- **Files committed earlier are never moved.** A physical move needs `TRANSIENT_CREATED` or `PERMANENT_DELETED` (`elo.c:288-295`, `:442-455`). A pre-existing file enters the tree as `TRANSIENT_DELETED` (`elo.c:593`). A later `PERMANENT_DELETED` is converted back (`transaction_transient.cpp:316-321`). So the restored committed row names its original file, which was not moved.
- **Same-transaction files.** Their rows or row versions are undone. The moved file is left as an orphan in the column directory, which DROP removes.
- **Pre-existing, unrelated to the PR and the merges.** Commit deletes `TRANSIENT_DELETED` files directly in `tx_lob_locator_clear` (`log_manager.c:5929`), before the transaction completes. A crash in that window could restore a row naming a deleted file. This is source-only and I did not pursue it.

## Q6. Stale BFILE names after a savepoint or statement rollback

**Not for ordinary SQL.**

- **Server locator tree.** #9462 restores exact names. A second entry keyed by a post-move name can only be created after the move, so a rollback that undoes the move also forgets that entry. In the states I traced it is never `need_to_delete`.
- **Client workspace, CS mode.** `ws_abort_mops(false)` decaches every MOP on the commit list. `WS_SET_LOCK` puts a MOP there (`work_space.h:315-323`). The PR's later reset to `NULL_LOCK` (`locator_cl.c:4951`) does not remove it.
- **Client workspace, SA mode.** `ws_clear()` drops everything.
- **#9330 deferred free** only detaches memory and set references (`object_accessor.c:2173`); it has no LOB side effect.

The exceptions are R1, an `es_move_file` failure, and the already known pinned-object stale name after a *successful* flush (N6), which is not a rollback issue.

## Candidate findings

No blocking candidate.

### R1 (proposed P3, informational, non-blocking): a handle held across a savepoint is lost if it goes into a table created after that savepoint

- **Location:** PR hunk `heap_relocate_workspace_lob_values` (`heap_file.c:18100-18112`) with undo of `xlob_create_dir` (`locator_sr.c:19879`) and `tx_lob_locator_clear` (`transaction_transient.cpp:581-587`).
- **Preconditions:**
  - The application holds a BFILE handle created before `SAVEPOINT s1` (JDBC, CCI or a host variable).
  - After `s1` it creates a BFILE table that uses the client-template path (for example, with a trigger).
  - It inserts the handle, runs `ROLLBACK TO s1`, and reuses the handle.
- **Source argument:** relocation moves the file into the new table's column directory. The undo removes that directory with the file before `es_move_file` runs, so the move fails.
- **Relation to the PR:**
  - A server-path INSERT already does this on base, since it also moves a transient file into the new directory.
  - The PR extends it to the client-template path. On develop alone that path leaves the file in `ces_NNN`, and #9462 moves it back.
- **Impact:** the reused handle reports a missing file. No committed row is affected at the time of the rollback.
- **Fix direction:** none needed for this PR.
- **Evidence:** level 3, not executed, coordinator replay not done.

## Rejected hypotheses

| Hypothesis | Why rejected |
|---|---|
| The replacing rename overwrites another file | Unique names are not reused (Q1) |
| Relocation inside a topop overwrites the old name without saving a level | `tx_lob_locator_separate_sysop` forces a new interval before the topop |
| A second entry on the same file deletes it before the first moves it back | Such an entry is `TRANSIENT_DELETED` at its bottom and is forgotten |
| A committed older-version `ces_NNN` file rebound across a savepoint gets moved | The conversion at `transaction_transient.cpp:316-321` makes it `TRANSIENT_DELETED`, so `elo_copy_with_prefix` does not move it |
| #9502 routes a BFILE to the partition | The internal LOB class is used for BLOB/CLOB only |
| #9330 changes break the PR's `heap_classrepr_get` use or the abort order | The get and free calls are paired; `tx_lob_locator_clear` call sites are unchanged |
| The merged #9462 doc contradicts the PR's behaviour | I saw no conflict in the rollback section of `external-storage-lob.md` |

## Unresolved questions and cheapest checks

1. **Runtime confirmation of Q1 and Q6 on the client path.** On a debug server, with `csql --no-auto-commit`:

```sql
CREATE TABLE t (id INT PRIMARY KEY, b BFILE);
CREATE TABLE tlog (id INT);
CREATE TRIGGER t_ai AFTER INSERT ON t EXECUTE INSERT INTO tlog VALUES (obj.id);
CREATE TRIGGER t_au AFTER UPDATE ON t EXECUTE INSERT INTO tlog VALUES (obj.id);
INSERT INTO t VALUES (1, bit_to_bfile(X'41'));
SAVEPOINT s1;
UPDATE t SET b = b WHERE id = 1;
UPDATE t SET b = bit_to_bfile(X'42') WHERE id = 1;
ROLLBACK TO SAVEPOINT s1;
SELECT bfile_to_bit (b) FROM t;
COMMIT;
SELECT bfile_to_bit (b) FROM t;
```

Both SELECTs should return `X'41'`.

2. **REC-2a closure at runtime.** It needs a handle held across a savepoint. `SELECT char_to_bfile('abc') INTO :h FROM db_root;` may work in csql, but I have not verified that csql accepts a BFILE variable; CCI or JDBC is the fallback. Then run: savepoint, insert `:h` into A, roll back, insert `:h` into a trigger table B, commit, drop A, read B.

## Coverage

**Complete** for the six questions, by source inspection. No build, server, database or runtime probe was used.
