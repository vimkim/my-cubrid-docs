**Concurrency + Storage review of PR #8369 (CBRD-27884): `heap_attrvalue_copy_lob` refactor**

**Verdict:** I found no behavior change at either call site. I found no P0 or P1 issues. There is one optional P3 hardening note and one P3 test-coverage gap.

## Pinned identity

- Checkout: `/home/vimkim/gh/cb/CBRD-27884-pr-8369`. `git rev-parse HEAD` returned `1c88c9da614efc872aef03eac48c43f8a2e58639`.
- Base: `a76b0c0f689b3148eb70d63901817872bfbdd3ce`.
- `gh-pr-info` reported PR #8369, state OPEN, base `develop`, head `CBRD-27881-oos-lob-copy`, headRefOid equal to HEAD.
- Diff: only `src/storage/heap_file.c` (+64/-75).
- Tree state: the worktree was clean at start. I accidentally created a stray `head.log` in the repo root through a shell mistake (my `S` variable was unset). I removed it, and `git status --short` now shows 0 entries.

## Inspected paths

- `src/storage/heap_file.c`:
  - helper at `:15189-15232`
  - `heap_attrinfo_dbvalue_to_recdes` at `:15237-15293`
  - `heap_attrinfo_serialize_oos_value` at `:15297`
  - `heap_attrinfo_prepare_oos_insert_requests` at `:15320`
  - `heap_attrinfo_insert_to_oos` at `:15383`
  - `heap_attrinfo_prepare_record` at `:15448`
  - `heap_attrinfo_transform_variable_to_disk` at `:15787-15920`
  - `heap_attrinfo_transform_columns_to_disk` at `:15943`
  - `heap_attrinfo_transform_to_disk_internal` at `:16032-16190` (the `S_DOESNT_FIT` do/while retry loop is around `:16160`)
  - test bridges `bridge_heap_oos_write_inline` and `bridge_heap_attrinfo_insert_to_oos` at about `:35640-35695`
  - `heap_attrinfo_set_uninitialized` at `:14585-14660`
- `src/compat/db_elo.c:119`
- `src/compat/dbtype_function.i:505`
- `src/object/elo.c:144,367-490`
- `src/object/lob_locator.cpp:76-130`
- `src/transaction/transaction_transient.cpp:174-215,390-495`
- `unit_tests/oos/sql/test_oos_sql_deferred_write.cpp:1375`
- `unit_tests/oos/sql/CMakeLists.txt:60-75`
- `CMakeLists.txt:232-262`
- `src/storage/heap_file.h:565,732`

## Invariants checked (shared question)

1. **Token-level equivalence.** I extracted both original blocks from the base file and the helper body from HEAD. I stripped comments, braces and whitespace, and normalized `&class_oid`, `&(attr_info->class_oid)` and `&attr_info->class_oid` to a single token. I also normalized `S_ERROR` and `ER_FAILED`.
   - Block A (`dbvalue_to_recdes`) versus the helper differs only in the removed declarations `HFID hfid; char lob_path_prefix[PATH_MAX];`, which moved to function scope.
   - Block B (`transform_variable_to_disk`) versus the helper differs only in those same declarations and in the `&attr_info->class_oid` spelling.
   - Calls, order and arguments are identical:
     - `heap_get_class_name`
     - `heap_get_class_hfid`
     - `snprintf` with `"%d%d%d%d"`, `HFID_AS_ARGS`, `value->attrid`
     - the `save_meta_data` swap
     - `db_elo_copy_with_prefix(db_get_elo(dbvalue), prefix, &dest_elo)`
     - `free_and_init(elo_p->meta_data)`, then restore
     - `value->state = HEAP_WRITTEN_LOB_ATTRVALUE`
     - `rv < 0` handling
     - `pr_clear_value`, `db_make_elo(dbvalue, pr_type->id, &dest_elo)`, `need_clear = true`

2. **Error-path equivalence.** The only change is the return code, `S_ERROR` to `ER_FAILED`. Both callers map any non-`NO_ERROR` result to `S_ERROR` (`:15270` and `:15891`). The `NO_ERROR` path falls through to the same next statements as before: `get_disk_size_of_value` at site A, and the NUMERIC precision fix-up at site B.
   - `heap_get_class_name` failure or NULL name: returns with nothing freed. State is unchanged and the ELO is untouched. Same as base.
   - `heap_get_class_hfid` failure: frees `new_meta_data` and returns. State is unchanged. Same as base.
   - Copy failure (`rv < 0`): `meta_data` is freed and restored, `value->state` is set to `HEAP_WRITTEN_LOB_ATTRVALUE`, and it returns an error. The dbvalue is left as the source ELO and `dest_elo` is not consumed. Same as base.

3. **Pointer lifetimes.**
   - `&class_oid` at site A points at the by-value parameter of `heap_attrinfo_dbvalue_to_recdes`. It is live for the whole call. The helper takes `const OID *` and does not retain it. `heap_get_class_name` and `heap_get_class_hfid` take `const OID *` (`heap_file.h:565,732`), so there is no const mismatch.
   - `&attr_info->class_oid` at site B points into the live `attr_info`. Neither callee writes to it.

4. **ELO aliasing.** `db_get_elo` (`dbtype_function.i:505-523`) is a pure accessor. It returns NULL if the value is null or `elo.type == ELO_NULL`, and otherwise `&value->data.elo`, which lives inside `HEAP_ATTRVALUE`.
   - Between the caller's `elo_p == NULL` check and the helper's `elo_p = db_get_elo(dbvalue)`, the only code that runs is argument evaluation (the OID address, `value`, `pr_type`). Nothing mutates `dbvalue`.
   - So the helper's `elo_p` is the same non-NULL address the caller checked.
   - The helper recomputes the pointer exactly as the original recomputed `db_get_elo(dbvalue)` for the copy call. Swapping `meta_data` does not change `is_null` or `elo.type`.
   - In both callers `elo_p` is now used only for the NULL check. It is not dead and produces no warning. A compile at the release flags below printed 0 warnings.

## LOB file lifecycle and storage effects

These are pre-existing semantics, and the refactor does not touch them.

- `db_elo_copy_with_prefix` (`src/compat/db_elo.c:119`) calls `elo_copy_with_prefix` (`src/object/elo.c:367`). It uses `src_elo->meta_data` as the class-name path component. That is why the callers temporarily swap `meta_data` to the class name.
- By locator state:
  - `LOB_TRANSIENT_CREATED` or `LOB_PERMANENT_DELETED`: `es_move_file_with_prefix`, then `lob_locator_change_state(..., LOB_PERMANENT_CREATED)`. It deletes the new file if that fails.
  - `LOB_TRANSIENT_DELETED`: `lob_locator_drop`.
  - `LOB_PERMANENT_CREATED` or `LOB_NOT_FOUND`: `es_copy_file_with_prefix`, then `lob_locator_add(PERMANENT_CREATED)`. It deletes the file if that fails.
- `elo_copy_with_prefix` is self-cleaning on its own errors: it deletes the file it created and frees `locator` and `meta_data`.
- A file that was successfully created and registered is tracked per transaction. `xtx_add_lob_locator` (`transaction_transient.cpp:174`) inserts it into `tdes->lob_locator_root`.
  - On rollback, `tx_lob_locator_clear(..., at_commit=false)` (`:390-495`) runs `es_delete_file` for locators created after the savepoint, or all of them on a full rollback.
  - On commit they persist.
- So if a later step fails (an `S_ERROR` in the same call, an OOS insert failure, or a heap insert failure), the LOB files are cleaned by transaction rollback. The helper does no manual cleanup, and the base did none either. No file leaks are introduced.
- The source ELO is left intact on a copy failure, because `meta_data` is restored before returning.

**Double-copy guard (`HEAP_WRITTEN_LOB_ATTRVALUE`).** The helper sets `value->state` unconditionally, before the `rv < 0` check, on the same `HEAP_ATTRVALUE` the callers test. The callers guard on `state == HEAP_WRITTEN_ATTRVALUE`, so a second entry skips the copy. The cases:
- **Retry loop.** `heap_attrinfo_transform_to_disk_internal` re-runs only the header and `transform_columns_to_disk` on `S_DOESNT_FIT` (`:16160-16180`), enlarging the buffer by `DB_PAGESIZE`. It does not re-run `set_uninitialized` or OOS preparation. On pass 2 the BLOB/CLOB value is already `HEAP_WRITTEN_LOB_ATTRVALUE`, so there is no second copy. Site B copies, then may hit `S_DOESNT_FIT` at the buffer check, then retries without copying.
- **Selected OOS columns.** At site B they take the `oos_plan->selected` branch (stub write) and never reach the inline LOB block. For those columns the copy happens only in `heap_attrinfo_serialize_oos_value`, called from `heap_attrinfo_prepare_oos_insert_requests` or from the pending path in `transform_to_disk_internal` (`:16119-16139`).
- **No external retry.** `transform_to_disk_internal` returns only `S_SUCCESS` or `S_ERROR`, so there is no external `S_DOESNT_FIT` retry that would re-enter site A.
- **No-copy mode.** `heap_attrinfo_prepare_record(copy_lobs=false)` passes `LOB_FLAG_EXCLUDE_LOB`. Neither site enters the helper then, because the outer condition is unchanged.
- **Update path.** `heap_attrinfo_set_uninitialized` (`:14615-14655`) deletes the old ELO and re-marks the new value `HEAP_WRITTEN_ATTRVALUE`. It runs before the copy sites, so the guard state machine is the same as in base.

**Thread safety.** I see no difference.
- The helper has no statics or globals. It uses only locals (`dest_elo`, `lob_path_prefix`, `hfid`) and the caller's `value`.
- It passes `thread_p` to the same two heap functions. `db_elo_copy_with_prefix` takes no thread argument. In SERVER_MODE, `xtx_add_lob_locator(NULL, ...)` resolves the transaction through `LOG_FIND_THREAD_TRAN_INDEX(NULL)`, which is the current worker thread.
- Latch acquisition order inside `heap_get_class_name` and `heap_get_class_hfid` is unchanged, because they are called from the same thread and in the same position relative to the caller's state.

**Performance.** The change is neutral on the cold LOB path and a small gain on the hot path.
- I compiled both versions with the repo's own flags (taken from `compile_commands.json`), forcing release options: `-O2 -DNDEBUG -finline-functions -fstack-usage`. The files compiled as C++ via `-x c++`. Both builds had 0 warnings.

| Function | Base frame | HEAD frame |
|---|---|---|
| `heap_attrinfo_transform_variable_to_disk` (hot: once per variable column per row) | 4272 B (`sub $0x1068,%rsp`) | 80 B (static) |
| `heap_attrinfo_dbvalue_to_recdes` (OOS path) | 4272 B (`.constprop.0`) | inlined into `heap_attrinfo_serialize_oos_value`, whose frame is `sub $0x48,%rsp` |
| `heap_attrvalue_copy_lob` | n/a | 4256 B (`sub $0x1058,%rsp`), out-of-line (separate symbol, not inlined) |

- The PATH_MAX buffer is now paid only when a BLOB/CLOB copy happens, not on every inline variable-column write. The base paid a ~4 KB frame (a stack-clash probe, and the canary under `-fstack-protector-strong` in optdebug) on every variable column of every row. Whether the inlining decision is stable across compilers does not matter, since either way the base's worst case is the same.
- Debug builds use `-fno-inline`, so there the helper is always a separate frame.

## Unit tests

- `OosSqlDeferredWrite.LobPreparationPreservesSourceAndDestinationValues` (`test_oos_sql_deferred_write.cpp:1375`) is registered through the `LobPreparation*` filter in the `test_oos_sql_deferred_write_routing` ctest (`unit_tests/oos/sql/CMakeLists.txt:~72`).
- Scenario: a CLOB source table with `CHAR_TO_CLOB`, then `INSERT ... SELECT` into a partitioned table whose CLOB is `STORAGE FORCE_OUTLINE`. Asserts:
  - values match
  - the source survives `DROP TABLE`
  - the destination partition has `has_oos == 1`
- Coverage:
  - **Site A:** the `FORCE_OUTLINE` CLOB with `has_oos == 1` goes through `heap_attrinfo_serialize_oos_value` and `heap_attrinfo_dbvalue_to_recdes`, with the source in `LOB_PERMANENT_CREATED` (copy branch). Evidence level 3 (inferred from code and test shape; I did not run it).
  - **Site B:** only indirectly. The preliminary `INSERT ... CHAR_TO_CLOB(...)` into the plain-inline `t_oos_show_no` table goes through the inline writer with a transient locator. No LOB test in this suite asserts it directly, though it is broadly exercised by regression suites.
- There is no coverage of the error paths (class-name or hfid lookup failure, copy failure) or of the S_DOESNT_FIT no-double-copy property at either site.
- The `bridge_heap_oos_write_inline` test bridge calls `transform_variable_to_disk` with `lob_create_flag = 0` (not `LOB_FLAG_INCLUDE_LOB`) and a VARCHAR, so it does not reach the helper.
- I did not run any tests or a full build. The `-fstack-usage` compiles are the only compile evidence, plus the static comparison.

## Safety facts

Evidence level: 1 = mechanical or compiler-verified, 3 = inferred from reading code, 5 = runtime-proven.

| # | Fact | Level | Location |
|---|---|---|---|
| F1 | Helper body is token-equivalent to both originals, modulo declaration scope and the OID-address spelling | 1 | helper `:15189-15232` vs base `:15212-15248` and `:15867-15906` |
| F2 | Both callers map any non-`NO_ERROR` helper result to `S_ERROR` | 1 | `:15270`, `:15891` |
| F3 | `elo_p` re-derivation yields the same non-NULL pointer, because `db_get_elo` is pure and nothing intervenes | 1/3 | `dbtype_function.i:505`, helper `:15200` |
| F4 | `HEAP_WRITTEN_LOB_ATTRVALUE` is set before the error return and on the same `value` pointer, so the double-copy guard is preserved on every path | 1 | `:15223`, callers' guards `:15257`, `:15878` |
| F5 | The retry loop re-runs only header and columns, not `set_uninitialized` or OOS preparation | 3 | `:16160-16180` |
| F6 | Created LOB files are rolled back by `tx_lob_locator_clear` via `tdes->lob_locator_root`, with no manual cleanup needed | 3 | `transaction_transient.cpp:174-215,390-495` |
| F7 | Frame sizes as in the table above | 1 (compiler output) | `.su` / `objdump` |
| F8 | No new shared state or thread-safety difference | 3 | helper `:15189-15232` |

## Commands run (outputs summarized)

- `git rev-parse HEAD` returned `1c88c9da...`. `git diff --stat` showed 1 file, +64/-75.
- `python3 -I tok.py base.c heap_file.c` printed `lenA 151 lenB 154 lenH 142`. The residual diffs were only A deleting `HFID hfid; char lob_path_prefix[PATH_MAX];` and B deleting the same plus replacing `& attr_info -> class_oid` with `CO`.
- `g++ ... -O2 -DNDEBUG -finline-functions -fstack-usage` on base and HEAD, both `rc=0`, 0 warnings. Frame sizes are in the performance table above.
- `git status --short` returned 0 entries, `rev-parse HEAD` unchanged. Scratch artifacts are under `/mnt/nvme/data-5/tmp/claude-1000/s/748147330056/scratchpad/`.

## Candidate findings

**C1 — P3 (hardening, optional).** Location: helper at `heap_file.c:15189-15200`.
- The helper's contract says "dbvalue holds a non-NULL ELO", but it dereferences `elo_p` (`elo_p->meta_data`) without an `assert (elo_p != NULL)`.
- Both current callers guarantee non-NULL, so there is no live failure. A future third caller that skipped the check would NULL-deref in release builds.
- Evidence: level 3. Suggested fix: add `assert (elo_p != NULL);` right after `elo_p = db_get_elo (dbvalue);`.

**C2 — P3 (test coverage, optional).** Location: `unit_tests/oos/sql/test_oos_sql_deferred_write.cpp:1375`.
- The only test exercising the helper covers the OOS path (site A) with a happy-path copy. It does not directly assert site B, any helper error path, or that no second LOB file is created across an `S_DOESNT_FIT` retry.
- This is not a regression. The base had no such coverage either. A refactor-only PR does not need to add it, and the risk is mitigated by F1, F2 and F4.

## Cleared risks and rejected hypotheses

- **Behavior difference on an error path:** rejected by F1 and F2.
- **Pointer dangling for the by-value `class_oid` or `&attr_info->class_oid`:** rejected. The pointers are live for the call and not retained.
- **`elo_p` pointing at a different ELO than the one checked:** rejected by F3.
- **Double LOB copy after `S_DOESNT_FIT` or OOS retry:** rejected by F4 and F5.
- **LOB file leak on a later failure introduced by the refactor:** rejected. Cleanup is transaction-driven (F6), and the base had no extra cleanup either.
- **Thread-safety or shared-state change:** rejected by F8.
- **Performance regression from the PATH_MAX buffer moving to a separate frame:** rejected. It is a net improvement on the hot path (F7).
- **"Set but unused" warning for `elo_p` in the callers:** rejected. It is used for the NULL check, and the compile printed 0 warnings.

## Unresolved questions

- The unit and ctest suites were not run, so there is no runtime evidence. The behavior-preservation conclusion rests on the mechanical token comparison and static reading.
- Pre-existing, not introduced here (flagging only): the `elo_p == NULL` early `return S_SUCCESS` at site B (`:15884-15888`) returns before `*ptr_varvals` is advanced, and at site A it leaves `payload->data == NULL`, which `heap_attrinfo_serialize_oos_value` then reports as `ER_GENERIC_ERROR`. This is unchanged and out of scope.

**Coverage status: complete** for the assigned scope (equivalence, LOB lifecycle, retry and guard tracing, thread safety, performance, unit-test mapping). The one limitation is that no tests were executed.
