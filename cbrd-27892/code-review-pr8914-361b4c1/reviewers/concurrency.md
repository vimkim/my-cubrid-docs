# Concurrency / client-workspace review: CUBRID/cubrid#8914 (CBRD-27892), delta after f1d8dd7a6c

## Verdict for this role
- **No defect introduced by c9af6d1081 or 6451469cb3 found.** F1, CF-2 and CF-3 are correctly fixed. From this role: APPROVE.
- **Two pre-existing trigger defects still crash at this head.** Your `matrix2-head.txt` shows them on CFILE and plain INT tables. By source they are not PR regressions, but nothing has run on base yet. Finish the base control (Unresolved, item 1) before publishing.
- **Correction to my own analysis.** I had concluded from source that deferred triggers were safe after the fix. Your matrix disproved that; CONC-1 and CONC-2 explain why.

## Verified identity and method
- HEAD is 361b4c120330a66f9a0d7b0462ef992e47e3186b, and its merge base is d0f62c4400d4cb86b3452bd186981f89012cc2de. The tree is clean.
- An automatic merge of 6451469cb3 and d0f62c4400 gives the same tree (d636796b88), so the merge commit holds no manual edits.
- I ran no build, server or database. Level 5 below means your probe outputs, which I read but did not produce.
- I went slightly over the 60-call budget to explain the matrix failures.

**Paths inspected**
- `src/transaction/`: locator_cl.c, locator_sr.c, lock_manager.c, mvcc.c, transaction_cl.c, transaction_sr.c, transaction_transient.cpp
- `src/object/`: object_template.c, object_accessor.c, work_space.c, trigger_manager.c, schema_manager.c, authenticate_access_class.cpp
- Others: `src/query/execute_statement.c`, `src/storage/heap_file.c`, `src/storage/es.c`, `src/storage/es_posix.c`, `src/communication/network_interface_{cl.c,sr.cpp}`
- Your run's `evidence/` directory, and the server dumps in the install's `log/coredump`

## Q1. F1 fix: correct (level 3; AFTER-trigger cases level 5)
After the flush, the mop has no object and NULL_LOCK (locator_cl.c:4943-4951). The next access behaves as follows:

| Next access | Request sent | Result |
|---|---|---|
| READ, MVCC context | NULL_LOCK + MVCC | The server skips the assertion (locator_sr.c ~2846-2851). Own row is visible in RC, RR and SERIALIZABLE (mvcc.c:174-183). |
| READ inside UPDATE/DELETE | S_LOCK + DIRTY | Lock is not NULL, so the assertion holds. S is a no-op if X is held. |
| READ, RC, class lock S or >= SIX | NULL_LOCK + DIRTY | The server's class lock satisfies the assertion. |
| WRITE / UPDATE | X_LOCK + MVCC | Reads the last version under X. A moved row now really gets its X lock. No spurious -1158. |

- **Same-partition update:** the server already holds X, so the only cost is one extra request.
- **Lock set / fetch set:** the request never uses the cached lock, so dropping a stale X can only help.
- **Nested fetch:** with `quit_on_errors == false`, a NULL lock gives a lock-cache error. Any unwritten row already does this on base.
- **Runtime:**
  - `probe-f1-cs.out`: the row moved to 20, the log has 20, exit 0.
  - split1 (RC) and split2 (RR), CFILE with an AFTER trigger, return the same rows as the INT controls split5 and split6.

**Is the assertion at locator_sr.c:2937 still reachable?** Not through a LOB-class flush. It is reachable for non-LOB classes (CONC-2).

## Q2. Paths that can still leave a stale X_LOCK

| Path | Result | Attribution |
|---|---|---|
| Pinned object | Stays cached and dirty with X, so there is no fetch. A later unpinned flush resets the lock. | Same as base |
| `mflush->decache` alone, non-LOB class | **Stale X remains; the server aborts** (CONC-2) | Pre-existing |
| `mflush->decache`, LOB class | Lock was already dropped at the flush | Fixed by this PR |
| DEFERRED trigger, LOB class | The F1 crash is gone. A separate client abort remains (CONC-1). | Pre-existing |
| Nested triggers | Re-access goes through an X fetch | No defect found |
| BEFORE DELETE (object_accessor.c:2203-2375) | Pinned, and the pointer is not used after the triggers | No defect found |

## Q3. CF-2 fix: correct (level 3)
`locator_mflush_set_dirty()` (locator_cl.c:4094-4113) runs for every `locator_force` error except these:
- **ER_LK_UNILATERALLY_ABORTED or server down:** early return, but the whole transaction is gone. Same as base.
- **WS_MAP_FAIL exits** (malloc failure at ~4976, null HFID, `tf_mem_to_disk` error): objects already placed in the area are not restored. See CONC-3.

Other cases:
- **Multi-batch:** only the failing batch is restored. Earlier batches are already stored, so this is right.
- **`ws_Error_ignore`:** only SA loaddb uses it, and it then decaches all instances. Harmless.
- **OID test:** OIDs stay as sent after an error, so `OID_ISTEMP` identifies the right rows.

**Failed UPDATE flush (permanent OID, lock stays NULL_LOCK):** no loss found.
- A dirty cached object is never overwritten by a fetch (~3590, 3748-3752).
- A later write requests X normally.
- The next flush does not depend on the cached lock, because the server locks at force time.

## Q4. CF-3 fix: correct (level 3; nested BEFORE UPDATE level 5)
Hunk: object_template.c:2625-2676.

- **Non-LOB tables versus base:** for an already dirty row, the refetch is a client-side no-op because X and the object are cached. No server trip.
- **Row deleted by a trigger:** guarded by `!WS_IS_DELETED`. The decached-and-deleted path is unchanged.
- **TEMP OID:** the fetch is skipped. If a trigger flushed the row, it has a permanent OID and is fetched with X.
- **Nested template on the same row:** same object, still dirty.
- **Class update and VIEW:** excluded from the refetch. A view row keeps the old pointer comparison, as on base.
- **REUSE_OID:** the refetch returns the new object pointer.
- **Trigger bit:** same final value as base.
- **RR / SERIALIZABLE:** it is the transaction's own version, so no conflict.
- **Error exits:** nothing is pinned yet, and the trigger state is freed.
- **Runtime:** `probe-u1-cs.out` gives identical results for the CFILE and non-LOB tables.

## Q5 (shared Q1). Dangling BFILE name after rollback: none found (level 3, supported by level 5)
- Relocation runs inside the `xlocator_force` system operation, whose start separates earlier locator states (transaction_sr.c:372).
- On failure, the file moves back to its exact previous name (transaction_transient.cpp:578-590). That matches the image the client restores.
- On savepoint rollback, the workspace is flushed first. Then every mop the transaction dirtied is decached, including those already flushed or holding NULL_LOCK. Rows are fetched again.
- `probe-rb-cs.out` (RB1 to RB9) shows correct content after savepoint, statement and full rollback, including a partition move.

**Pre-existing limits**
- If the move back itself fails, the row can name a missing file. The code documents this.
- By source, a C API client could keep a stale cached row after a second partial rollback. This affects all types.

## Candidate findings

### CONC-1: client aborts at COMMIT when a deleted row has two or more deferred activities
- **Proposed priority:** P3 for this PR, non-blocking. File separately.
- **Location:** trigger_manager.c:6260 (`its_deleted`), locator_cl.c:643-649 (`locator_lock`), authenticate_access_class.cpp:867 (`fetch_instance`). No changed hunk.
- **Preconditions:** a DEFERRED UPDATE trigger, two rows each updated twice, one of them deleted, then COMMIT.
- **Invariant:** a fetch that returns NULL must set an error (the assertion at :867).
- **Cause:**
  1. The surviving row's trigger action sets `do_Trigger_involved` to true, and it is not reset (execute_statement.c:19909, 19937).
  2. The deleted row's first activity gets "unknown object" from the server and marks the mop deleted.
  3. Its second activity finds the mop deleted, and `locator_lock` skips `er_set` because the flag is true.
  4. `fetch_instance` asserts.
- **Repro:** `m_head_cfile_df_mvall_up_del.sql` or `m_head_int_df_mvall_up_del.sql`.
- **Expected:** commit succeeds.
- **Actual:** csql exits 134 on CFILE and INT. `probe_iso` and split3/split4 fail the same way.
- **Relation to the PR:** neither introduced nor worsened, by source. All the functions involved are byte-identical to base. By source, `cfile_df_split` reaches this abort only because F1 no longer kills the server first.
- **Impact:** debug client abort. In release, `its_deleted` would return 0 and the trigger would run on a deleted row; I did not determine the outcome.
- **Fix direction:** return "deleted" when `WS_IS_DELETED` is set, before fetching.
- **Evidence:** symptom level 5; cause level 3, and it matches which matrix cases pass and fail. Base not run.
- **Replay status:** seen in your runs on head; base pending.

### CONC-2: server aborts for non-LOB partitioned tables (same root cause as F1)
- **Proposed priority:** P3 for this PR, non-blocking. As a product defect it deserves its own issue, because one client stops a debug server.
- **Location:** locator_cl.c:4700-4708 (clean mop, `sm_decache_mop`) and 4943-4951 (reset only for LOB cases); assertion at locator_sr.c:2937.
- **Preconditions:** a partitioned table without LOB columns, a DEFERRED UPDATE trigger, a partition-moving UPDATE, a server-side DELETE that decaches the class (execute_statement.c:12665), then COMMIT.
- **Invariant:** a DIRTY fetch with NULL_LOCK requires a lock already held (comment at locator_sr.c ~2935).
- **Cause:** the decache leaves the cached X on a moved row that the server never locked.
- **Repro:** `m_head_int_df_mvall_del.sql` or `m_head_int_df_split.sql`.
- **Expected:** commit succeeds.
- **Actual:** the server goes down. Dumps `cub_server_20261229212508.775` and `212519.482` both show `locator_fetch_object` failing that assertion.
- **Relation to the PR:** pre-existing by source. Base resets the lock only for `decache_upload` (base locator_cl.c:4899-4905). The PR closes this path for LOB classes; `cfile_df_mvall_del` passes.
- **Impact:** debug server abort. Release has no assertion; I did not check it further.
- **Fix direction:** drop the lock on every instance decache, including the clean-mop path.
- **Evidence:** symptom level 5; cause level 3. Base not run.
- **Replay status:** seen in your runs on head; base pending.

### CONC-3: objects already batched are not restored when a later object fails to pack
- **Proposed priority:** P3, non-blocking.
- **Location:** `locator_mflush` WS_MAP_FAIL exits; `locator_mflush_end` (locator_cl.c:4015-4052) only frees memory.
- **Preconditions:** out of memory or a transform error in the middle of a batch.
- **Expected / actual:** the changes should stay dirty; instead they are silently dropped from the workspace.
- **Relation to the PR:** the root cause is pre-existing. For a LOB class, a new row is now left uncached with NULL_LOCK, so the next access sends a TEMP OID (client assertion, network_interface_cl.c:316).
- **Impact and scope:** the unflushed changes of that batch are lost, only on these error paths.
- **Fix direction:** run the same restore over the unsent area.
- **Evidence:** level 3. No repro was run; it needs fault injection. Not replayed.

## Rejected hypotheses
- **Own version invisible, or -1158 under RR/SERIALIZABLE:** a row inserted by the same transaction always satisfies the snapshot.
- **Deadlock from the new S/X request on a moved row:** a waiter on our MVCCID hands the row to its owner (lock_manager.c:4598-4676). Source only.
- **CF-2 restore gives X to a row that exists on the server:** excluded by the TEMP OID test.
- **CF-3 adds server traffic for non-LOB tables:** the fetch is skipped.
- **A CFILE-only failure in the matrix:** none. Every failing CFILE case also fails for INT.

## Unresolved, with the cheapest decisive check
1. **Base attribution of CONC-1 and CONC-2.** When I looked, the base build was at step 94 of 1744. Then run `matrix2.sh /home/vimkim/gh/cb/CBRD-27892-base-control base`. I expect the INT rows to fail exactly as on head. If they pass on base, my attribution is wrong and the verdict must be reopened.
2. **CONC-1 cause.** Use a non-partitioned INT table with two rows and a DEFERRED UPDATE trigger. Update all rows twice, delete one, then commit. I expect csql to exit 134 on both base and head.
3. **SERIALIZABLE was never executed.** `probe_iso.sql` aborted in its READ COMMITTED section, so its RR and SERIALIZABLE sections did not run. Remove the `td_*` deferred triggers and rerun.
4. **Two-session hand-off.** T1 moves a row to id 20 with a trigger that touches `obj`. T2 inserts id 20 and waits. T1 updates the row again and commits. Expect no deadlock and a unique violation in T2.
5. **Failed flush through the C API.** Put a BFILE row, `chmod 000` the directory, and commit (fails). Then read and write the row, restore the mode, and commit. The value should be kept.

## Coverage status
- **Source: complete** for all five questions.
- **Runtime: partial.** RC is covered for AFTER, DEFERRED and savepoint cases, and RR for AFTER. SERIALIZABLE, two-session, C API and base runs are missing.
