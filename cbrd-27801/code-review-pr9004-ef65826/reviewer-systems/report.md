# Systems / Storage-Performance review — CUBRID/cubrid#9004 (CBRD-27801)

Reviewer: in-process subagent (opus). The coordinator saved this text verbatim, unescaping `&amp;` to `&` and `&gt;` to `>`.

Summary: source-only verification of the patched hunk at head ef6582603305. Nothing was run. No defect is introduced by the patch. The hunk is memory-safe on its success path and on its new error path. The domain it attaches to the composite key is built the same way as the one the row's own `RVREPL_DATA_UPDATE` item already ships. The PR's stale-key claim is correct. One pre-existing error-path bug in the same function is reachable through the new error branch (low priority, rare). Partition-move goes through the INSERT path, which the patch does not touch, so its NOK→OK row in the PR's table needs a check.

## Pinned identity
- `git rev-parse HEAD` = `ef6582603305cd5facdb5b1e08057b2b3ad92e8d` (matches the pinned head). Merge base = `1232b013953eefdba0fafe2610ded23443a572a2` (matches). Worktree is clean.
- Patch: one hunk in `src/transaction/locator_sr.c`, `locator_update_index ()`, lines 11472-11511 at head.

## Paths inspected
- `src/transaction/locator_sr.c`: `locator_update_index` (10892-11612) with the loop, its `continue` paths (~11059, 11117, 11138), the end-of-iteration cleanup 11413-11428, the `repl_old_key` regeneration 11431-11470, the patched OOS block 11472-11511, and the `error:` label 11558-11597; INSERT path `locator_add_or_remove_index_internal` (10361, OOS logging 10650-10671); `locator_move_record` (7275); `locator_check_primary_key_update` (6394); slave `xlocator_repl_force` OOS handling (9040-9070, 9440-9480).
- `src/storage/heap_file.c`: `heap_attrvalue_get_key` (17218-17420), `heap_midxkey_key_get` (16693-16880), `heap_midxkey_get_value` (12963), `heap_attrvalue_read_oos_inline` (12340).
- `src/object/object_primitive.c`: `pr_make_ext_value` (1839), `pr_clear_value` (1863), `pr_free_ext_value` (2084), `mr_setval_midxkey` (7511).
- `src/object/object_representation.c`: `or_pack_mem_value` (5067).
- `src/transaction/replication.c`: `repl_log_insert_internal` (409-650).
- `src/base/area_alloc.c`: `area_free` (515).
- `src/base/object_representation_sr.c`: `or_is_replication_candidate_key` (4810).
- `src/transaction/log_comm.c`: `log_does_allow_replication` (272).
- `src/object/object_domain.c`: `tp_domain_cache` (3122).
- `src/transaction/log_applier.c` (6083-6112, 7300-7320); `src/storage/btree.c` (29071-29074, 33111).

## Invariants and safety facts

**S1. `new_dbvalue` is already NULL when the new `db_make_null` overwrites it (level 3, complete path argument).**
- Every finished loop iteration clears `new_dbvalue` and NULLs `new_key` when `new_key == &new_dbvalue` (locator_sr.c:11419-11423). `pr_clear_value` always ends with `PRIM_SET_NULL` and `need_clear=false` (object_primitive.c:~2018).
- When `new_key` is not `&new_dbvalue`, it is a single-column key from `heap_attrinfo_access` (heap_file.c:17362). That path never writes `db_value`, so `new_dbvalue` keeps the NULL it had when the iteration started.
- `heap_attrvalue_get_key` asserts the NULL on entry (heap_file.c:17229). Because that assertion holds on every iteration, every iteration starts with a NULL value.
- Every `continue` (~11059, 11117, 11138) comes before that iteration's key build, so `new_dbvalue` keeps the cleared state from the previous iteration.
- An in-loop `goto error` that leaves `new_dbvalue` set is cleaned at 11560.
- Conclusion: `db_make_null (&new_dbvalue)` at 11477 never overwrites a live midxkey buffer or a `need_clear` value. It is redundant but harmless, and it guarantees the entry assertion.

**S2. Ownership of the returned key on success (level 3).**
- Composite RK: `new_key == &new_dbvalue`.
  - The buffer is `aligned_newbuf` when the size is at most `DBVAL_BUFSIZE` (heap_file.c:17312). Otherwise it comes from `db_private_alloc` with `need_clear=true` (17339).
  - `aligned_newbuf` has no other live reference here. The loop's last midxkey was cleared at 11419. `repl_old_key` is either a deep copy (`mr_setval_midxkey` copy=true, object_primitive.c:7556-7567) or uses `aligned_oldbuf`/`old_dbvalue`, which are separate.
  - The value is freed at 11506-11510 after every `repl_log_insert`.
- Single-column RK: the key points into `new_attrinfo` and the caller does not own it. `heap_attrinfo_end` releases it.
- `key_domain` is a `tp_domain_cache`'d domain (heap_file.c:16849), so the caller does not own it, and clearing the value does not free the domain.
- `repl_log_insert_internal` packs the key at once into a malloc'd `repl_rec->repl_data` (replication.c:530-545, `or_pack_mem_value`). No reference to `new_key` or its buffer is kept after the call, so nothing dangles.

**S3. Cleanup on the new `new_key == NULL` error path (level 3), new-key side only.**
- On failure, `heap_attrvalue_get_key`'s midxkey branch frees its own buffer and clears `db_value` (heap_file.c:17320-17334).
- `new_key` is NULL at `error:`, so the label does not touch `new_dbvalue`. That is correct because nothing remains to clear.
- See the separate OOM-only leak note (P2) and the `repl_old_key` mishandling in the same function's error label (P1).

**S4. Domain correctness (level 3 for production equivalence; slave decoding is the HA reviewer's).**
- `heap_midxkey_key_get` builds the domain from the index attribute domains plus `asc_desc` and caches it (16793-16850).
- The same producer and the same index build `repl_old_key` for `RVREPL_DATA_UPDATE`. In the loop it is assigned at 11195; `pr_clone_value` keeps `.domain` (object_primitive.c:7543). In the regeneration it is assigned at 11466.
- The OOS item's key is therefore encoded exactly like the row item's key, which slaves already decode. `or_pack_mem_value` uses the domain through `tp_domain_resolve_value` (object_representation.c:~5105).
- The INSERT path instead gets `btid_int->key_type` from `btree_fix_root_for_insert` (btree.c:29071-29074). That domain is equivalent but comes from a different producer. The update path's `RVREPL_DATA_UPDATE` has always used the heap-built domain.
- Single-column RK: `key_domain` is computed but unused, because `or_pack_mem_value` resolves the domain from the value itself.
- Function-index RK is possible only with `PRM_ID_HA_ENABLE_REPLICATION_OPTION` and a unique, NOT NULL index (object_representation_sr.c:4831-4855). It is handled by the same code paths the loop already uses with `key_domain` (17269, 17351-17359).
- Prefix-length RK is not a concern: a PK always qualifies, and a PK never has a prefix length (existing comment, locator_sr.c:~10597).

**S5. Recache is a no-op (level 2).**
- `new_attrinfo` was read from `new_recdes` at 11030.
- `heap_attrvalue_get_key` recaches only when `or_rep_id (new_recdes)` differs from `read_classrepr->id` (17241-17252).
- Nothing changes `new_recdes` between the loop and 11479. `locator_check_primary_key_update` only reads `upd_recdes` (6394, used at ~6649).
- `last_classrepr` and the `indexes[rk_btid_index]` pointer passed to `repl_log_insert` stay stable.

**S6. The behaviour-change claim is confirmed (level 3).**
- The loop clears only `&new_dbvalue` keys (11419). A single-column key from the last processed index (no prefix, no function) therefore survives as `new_key`.
- The old `if (new_key == NULL)` guard then logged that other index's value as the OOS item key.
- Nothing downstream depended on the old value:
  - The slave applies an OOS item through `locator_oos_insert_force` (locator_sr.c:9467), which does not look anything up by key.
  - Client-side pairing with the following row is positional (`pending_oos_item`, locator_cl.c:~7095).
  - The digest is per index (`repl_get_key_digest (index)`, replication.c:~516), and that index was already `indexes[rk_btid_index]`.
- Corollary: before the patch, a composite-PK table whose last processed index was single-column logged a non-empty but wrong key and did not stop the applier. The bug fired only when the last processed key was composite or when no key was computed.

**S7. Recovery and concurrency: not applicable (level 2).**
- `repl_log_insert` only appends to the transaction-private `tdes->repl_records` array (replication.c:448-460, 545-650). No WAL record is written here, and no undo/redo or page LSA is involved.
- The key rebuild takes no lock.
- The only page access is the OOS read for a key column stored out of row. It uses the same call, record, and `pending=NULL` as the loop's own RK iteration and as the old regeneration, so the latch pattern is not new.
- The FK-action swap of `oos_oids` and `oos_insert_lsa_queue` (11370-11395) finishes before this block, which reads the restored parent containers.
- Replication is disabled in SA_MODE (log_comm.c:274), so the block runs only in SERVER_MODE.

**S8. Build variants: no issue found (level 2).**
- The hunk has no C++ constructs and no throwing STL calls.
- The `pending` argument takes its default `nullptr` from the declaration (heap_file.h:634).
- Release builds compile out only the debug assertions and do not change control flow.

## Storage and performance (source-based, not measured)
- Before the patch, a composite RK was already rebuilt in the common case (`new_key == NULL`).
- What the patch adds:
  - (a) The `key_domain` build: one `tp_domain_copy` per key column, one `tp_domain_construct`, and a `tp_domain_cache` lookup. When the domain is already cached, the lookup is lock-free and frees the temporary copy (object_domain.c:3122-3200). The loop already does the same once per index per row for `old_key`.
  - (b) A full rebuild in the case where the old code reused a stale single-column pointer.
- OOS I/O: `heap_midxkey_get_value` calls `heap_attrvalue_read_oos_inline` / `oos_ref.read_into` (12340-12390) only for a key column that is itself stored out of row. That re-reads OOS pages this transaction just wrote, which are very likely still in the buffer pool. Each read copies at most one page into stack scratch, or allocates if the value is larger. The loop already did the same read for the RK index.
- Verdict: O(key columns) small allocations and possibly one buffer-pool OOS read per updated row. Heap, B-tree, and log work dominate the UPDATE cost, so this is not material.
- Optional, not a defect: reusing the loop's RK `new_key` would avoid the second build.

## Q1 (independent answer)
After the patch, every OOS replication item written by `locator_update_index` carries a non-empty RK key with a domain, built from the post-image, and nothing leaks or dangles on success.
- Normal, multi-row, and MERGE UPDATE: each row goes through `locator_update_force` → `locator_update_index`, and the block runs per row against that row's `thread_p->oos_oids`.
- FK-action children: each child gets its own `locator_update_index` frame, with its own locals, its own `new_dbvalue`, and its own swapped-in `oos_oids`. The patched block runs for the child's RK. The parent's block runs after the containers are restored (11394).
- Partition move: `locator_move_record` performs `locator_insert_force` and then `locator_delete_force_for_moving` (7275-7340). Its OOS items are logged by the INSERT path (10650-10671), which the patch does not change, and its key gets a domain from `btree_insert` (btree.c:29071).
- The only error-path exception is P1 below, which the patch does not introduce.

## Candidate findings introduced by the patch
None. All findings below are source-only and not reproduced.

## Pre-existing defects (reported separately)

**P1. `error:` frees `repl_old_key` with `pr_free_ext_value` even when it is not an ext value. Low priority, source-only, level 3.**
- Location: locator_sr.c:11571-11574. The non-ext cases are created at 11431-11466.
- Failure: when the loop never processes the RK index, `repl_old_key` is rebuilt to point at `&old_dbvalue` (composite key, on the stack) or into `old_attrinfo` (single-column key), with `free_old_key=false`. Any later `goto error` then calls `pr_free_ext_value (repl_old_key)`, which calls `area_free (Value_area, <non-area pointer>)`, and `area_find_block` returns NULL (area_alloc.c:540-545).
  - Debug: `assert (false)` aborts the server.
  - Release: `ER_AREA_ILLEGAL_POINTER` overwrites the real error. For the attrinfo case, `pr_clear_value` also clears the attrinfo slot, which is harmless before `heap_attrinfo_end`.
- Preconditions:
  - The RK index is skipped by `continue` in the loop:
    - (a) a class with MVCC disabled, where the att_id filter applies (11074), or
    - (b) a filtered unique RK (requires `ha_enable_replication_option`) where neither the old nor the new row satisfies the filter (11117).
  - And a later failure occurs: the `pr_type` lookup at 11451, the new rebuild at 11485, or the OOS `repl_log_insert` at 11499 (OOM, an OOS read error, or an interrupt).
- Relation to the patch: the error paths at 11451 and 11499 already existed. The patch makes the rebuild error at 11485 reachable on every OOS update instead of only when `new_key == NULL`. Exposure widens slightly; the patch does not introduce the bug.
- Fix direction: mirror the success path at 11518-11526. Call `pr_free_ext_value` only when the key is ext, `pr_clear_value` when it is `&old_dbvalue`, and nothing when it points into the attrinfo.
- Replay: not reproduced. It needs fault injection (for example, OOM in `heap_attrvalue_get_key`) in a debug build on a filtered-unique-RK table.

**P2. Minor leaks in `heap_attrvalue_get_key` under OOM. Source-only, level 2.**
- When `prefix_dom` cannot be built, the earlier `pr_clone_value` result in `db_value` leaks (heap_file.c:17368 → 17405-17408).
- When the midxkey buffer allocation fails, a function-index result in `db_value` leaks (17306-17310 do not clear it).
- Callers see NULL and do not clear the value.
- The patch now passes `&key_domain`, which reaches the prefix branch, but a PK RK has no prefix. Out of scope and negligible.

**P3. The real error from the key build is replaced by `ER_FAILED`. Pre-existing pattern.**
- Error paths at 11485-11488, matching 11443-11446: an OOS read error or `ER_INTERRUPTED` set by the callee is returned as `ER_FAILED`.
- Cosmetic, because `er_errid ()` still holds the real error.

**P4. The INSERT-path OOS key gets its domain only as a side effect of `btree_insert`. Hypothesis, level 2.**
- If `locator_was_index_already_applied` skips the RK B-tree insert (10488), `btree_fix_root_for_insert` never sets the domain. The OOS items logged at 10654-10666 could then carry an empty composite key.
- I did not confirm that this condition is reachable for an RK. Outside this patch.

## Rejected hypotheses
- The overwrite leaks a midxkey buffer: rejected by S1.
- A domain mismatch between the OOS key and the row key breaks the slave: rejected by S4, because both come from the same producer on the same index.
- The FK-action swap leaves stale `oos_oids` for the parent's block: rejected. The swap is restored at 11394 on both success and error, before 11492.
- The rebuilt `new_key` aliases `repl_old_key`: rejected. They use separate attrinfo, values, and buffers.
- Downstream code relied on the stale single-column key: rejected by S6.

## Unresolved questions
1. Partition move NOK→OK. The PR's test table lists "다른 파티션으로 옮기는 UPDATE" (UPDATE that moves a row to another partition) as NOK→OK. That path is the INSERT path, which the patch does not change (S/Q1). The result most likely comes from the in-partition UPDATE in the same scenario. Cheapest decisive check: on base develop, run only a cross-partition UPDATE with a composite PK on a fresh 2-node HA cluster and confirm the applier does not stop with -1040.
2. P1 reachability. Cheapest check: a debug build with a fault injected into `heap_attrvalue_get_key` at the rebuild call, on a table with a filtered unique RK and `ha_enable_replication_option=yes`.

## Commands run
`git rev-parse HEAD` and `git merge-base` (exit 0, values above), plus `sed`/`grep` reads of the cited files. No build, server, or probe was run, and no files were written.

## Coverage and budget
- Coverage: **complete** for assignment items 1-7, from source only. No item reached evidence level 4 or 5.
- Budget: within the ~45-minute target (about 4.5 min wall time, 35 tool calls).
