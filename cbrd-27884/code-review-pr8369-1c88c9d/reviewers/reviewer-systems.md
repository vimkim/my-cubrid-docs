## Systems + Recovery review: CUBRID PR #8369 (CBRD-27884)

**Verdict:** The refactor preserves behavior exactly at both call sites, on every success and error path. I found no P0, P1 or P2 issues. The only notes are one P3 code nit and one wrong statement in the PR description about pre-existing behavior.

### Pinned identity
- Checkout: `/home/vimkim/gh/cb/CBRD-27884-pr-8369`. `git rev-parse HEAD` returned `1c88c9da614efc872aef03eac48c43f8a2e58639`, as pinned.
- `git merge-base HEAD a76b0c0f68` returned `a76b0c0f689b3148eb70d63901817872bfbdd3ce`, as pinned.
- Commits in the range are `e7f6aab918` (the refactor) and `1c88c9da61` (a merge of develop).
- Diff stat: only `src/storage/heap_file.c` changes, 64 lines added and 75 deleted.
- `gh-pr-info`: PR #8369 is OPEN. Head branch `CBRD-27881-oos-lob-copy`, base `develop`, author vimkim. Its `headRefOid` equals HEAD.

### Inspected paths (HEAD line numbers)
- `src/storage/heap_file.c:15177-15237`: the new helper `heap_attrvalue_copy_lob`
- `:15238-15294`: `heap_attrinfo_dbvalue_to_recdes`
- `:15297-15316`: `heap_attrinfo_serialize_oos_value`
- `:15338`: `heap_attrinfo_insert_to_oos`
- `:15787-15920`: `heap_attrinfo_transform_variable_to_disk`
- `:15943-16010`: `heap_attrinfo_transform_columns_to_disk`
- `:16095-16195`: `heap_attrinfo_transform_to_disk_internal` (the OOS pending/insert stage and the S_DOESNT_FIT loop)
- `:35638-35656`: the unit-test bridge `bridge_heap_oos_write_inline`
- `src/storage/heap_file.h:565, :732`: prototypes of `heap_get_class_name` and `heap_get_class_hfid`
- `src/compat/db_elo.h:38`: prototype of `db_elo_copy_with_prefix`
- The `db_get_elo` implementation in `src/compat`
- Base code: `git show a76b0c0f68:src/storage/heap_file.c` (old blocks at lines 15208 and 15863)
- History: `git show aa7e471638^:src/storage/heap_file.c` (version before CBRD-26361)

### Invariants checked
The checks below compare the new code with the base code and use evidence levels from 1 (weakest) to 5 (strongest).

**(a) Same calls, same order, same arguments.** Level 5. Line refs: helper 15199-15212, old blocks at base 15212 and 15867.
- The call order is unchanged: `db_get_elo`, then `heap_get_class_name`, then `heap_get_class_hfid(…, NULL)`, then `snprintf("%d%d%d%d", HFID_AS_ARGS(&hfid), value->attrid)`, then swap in the new `meta_data`, then `db_elo_copy_with_prefix(db_get_elo(dbvalue), prefix, &dest_elo)`.
- Class OID argument:
  - Site 1 used `&class_oid` and still passes `&class_oid`.
  - Site 2 used `&(attr_info->class_oid)` or `&attr_info->class_oid`; both are the same expression, and it still passes `&attr_info->class_oid`.
- The ELO pointer: the helper calls `db_get_elo(dbvalue)` again. That function is pure: it reads only the null flag, the type and `elo.type`, and returns `&value->data.elo`. So it returns the same pointer the caller checked. The base code also called it twice.

**(b) Error paths: same frees and same `value->state` changes.** Level 5. Line refs: helper 15201-15226.
- `heap_get_class_name` fails or returns a NULL name: return straight away with nothing freed and the state still `HEAP_WRITTEN_ATTRVALUE`. Same as before.
- `heap_get_class_hfid` fails: `free_and_init(new_meta_data)` (it was never put into the ELO), the state is unchanged, then return. Same as before.
- `db_elo_copy_with_prefix` fails (`rv < 0`): the meta data is freed and restored, then the state is set to `HEAP_WRITTEN_LOB_ATTRVALUE`, then the function returns before `pr_clear_value`. The dbvalue keeps the original ELO. Same as before.
- Success: `pr_clear_value`, then `db_make_elo(pr_type->id, &dest_elo)`, then `need_clear = true`. Same as before.

**(c) Return codes.** Level 5. Line refs: 15270-15273, 15891-15894.
- The helper returns `ER_FAILED` on all three failures and `NO_ERROR` on success.
- Both callers turn any value other than `NO_ERROR` into `S_ERROR`, which is what the base code returned at each of those three points. On success the callers fall through to the same code that followed the old block.

**(d) Lifetime of `&class_oid`.** Level 5. Line ref: 15238.
- `class_oid` is a by-value parameter of `heap_attrinfo_dbvalue_to_recdes`. Its storage lives for the whole caller frame. The helper uses it only during the call and does not keep it.
- The base code took `&class_oid` the same way. The helper's parameter type is `const OID *`, which matches both callee prototypes (`heap_file.h:565`, `:732`).

**(e) Compiler warnings, C++ compile, placement.** Level 4, from reading the code; I did not compile it.
- No unused variables remain. In both callers `elo_p` is still assigned and checked for NULL. The removed `rv`, `dest_elo`, `save_meta_data` and `new_meta_data` have no other uses in either function; I read both function bodies in full.
- The helper is defined at line 15188, before both callers, so no forward declaration is needed. It has two users, so there is no unused-function warning, and no other function has the same name.
- In C++, passing `const OID *` and reading `const PR_TYPE *->id` are valid. `PATH_MAX`, `snprintf` and `HFID_AS_ARGS` were already used at the same point in the file.
- The stack buffer `lob_path_prefix[PATH_MAX]` moves from the callers' frames into the helper's frame. Net stack depth is unchanged.

**Retry contract of `HEAP_WRITTEN_LOB_ATTRVALUE`.** Level 5.
- `transform_to_disk_internal` repeats the header and column passes while the status is `S_DOESNT_FIT`, adding `DB_PAGESIZE` each time (16166-16190). It never resets `value->state`.
- Both callers still enter the LOB branch only when the state is `HEAP_WRITTEN_ATTRVALUE` (15257, 15878). Because the helper sets `HEAP_WRITTEN_LOB_ATTRVALUE` at the same point as the old code, a second pass skips the copy, so no second ELO copy is made.
- OOS path: `serialize_oos_value` runs before the inline loop, through both the pending-retain path (16126) and `heap_attrinfo_insert_to_oos` (15338). It calls `dbvalue_to_recdes` with `attr_info->class_oid` by value, which is the same as before. When a column is selected for OOS, the inline pass writes a stub (15845-15873) and never reaches the LOB branch.
- The unit-test bridge (35655) passes a VARCHAR value marked as selected for OOS with `lob_create_flag = 0`, so it never reaches the helper.

**`er_set` expectations.** Level 4.
- The code paths that do or do not set an error are unchanged. In particular, when `heap_get_class_name` returns `NO_ERROR` with a NULL name, `S_ERROR` is still returned without `er_set`. That was already the case before this PR and is not a regression.
- The helper does no `er_set` of its own, and neither did the old blocks.

**Recovery and HA.** Level 5.
- The helper writes no log records and adds no RV index.
- The external LOB copy through `db_elo_copy_with_prefix` was never WAL-logged, and it is the same call as before.
- For the same input, the dbvalue passed to `data_writeval` is the same. So the heap or OOS record bytes, the heap and OOS log records built from that recdes, and the HA replication records built from the same recdes are all unchanged.
- The on-disk format is unchanged.

### Commands run
- `git rev-parse HEAD; git merge-base …; git diff --stat …; git diff …; gh-pr-info`: identity confirmed; output summarized above.
- `grep` for the prototypes and for every `HEAP_WRITTEN_*` state in `src/storage`:
  - `heap_get_class_name(…, const OID *…)` at `heap_file.h:565`
  - `heap_get_class_hfid(…, const OID *…)` at `heap_file.h:732`
  - The `HEAP_WRITTEN_LOB_ATTRVALUE` state is set only at 15223.
- The `db_get_elo` source: pure, with no side effects except `CHECK_1ARG_NULL` when `API_ACTIVE_CHECKS` is defined.
- `sed` over the two call sites, the retry loop, the OOS stage and the bridge, as listed above.
- `git log -S`: the per-column writer was introduced by `aa7e471638` (CBRD-26361).
- `git show aa7e471638^:…`: before that commit, a NULL ELO did `continue;` inside the per-column loop (old line 12170).
- `git log --oneline a76b0c0f68..HEAD`: two commits, `e7f6aab918` and the merge.
- `gh pr view 8369`: read the PR body, author vimkim.

### Candidate findings

**F1 (P3, nit).** Location: the helper at `heap_file.c:15197`.
- The doc comment says the value must hold a non-NULL ELO, but the helper does not check this. It dereferences `elo_p->meta_data` with no assert.
- Both current callers check for NULL first, so nothing fails today. A future caller could crash on a NULL dereference.
- Suggestion: add `assert (elo_p != NULL);`. This is optional and does not change release builds.

**F2 (P3, PR description only, no code change).** Location: the Remarks section of the PR body.
- The body says that when the ELO is NULL, `heap_attrinfo_transform_variable_to_disk` returns `S_SUCCESS` and "남은 컬럼을 쓰지 않고" (skips the remaining columns). That is not accurate.
- The function writes one column (`index`). Its caller loop in `transform_columns_to_disk` (15962-15982) carries on to the next column on `S_SUCCESS`.
- What is actually skipped is the rest of this column's work: the value write and the `*ptr_varvals` advance. The offset was already written, so the column has zero length.
- This matches the code before CBRD-26361, which did `continue;` at the same point (aa7e471638^ line 12170). It is long-standing intended behavior ("nothing to do here"), not a skipped-columns bug.
- The fix is to correct the PR remark.
- In the OOS path, a NULL ELO in `dbvalue_to_recdes` leaves the payload empty. `serialize_oos_value` then sets `ER_GENERIC_ERROR` and returns `S_ERROR` (15309-15313). That was already the case before this PR, and a BLOB/CLOB column with a NULL ELO is very unlikely to be selected for OOS. Level 3.

### Cleared risks and rejected hypotheses
- Pointer to a by-value parameter escaping the call: rejected, it is used only during the call.
- Recomputing `elo_p` gives a different pointer: rejected, `db_get_elo` is pure.
- C++ errors from passing a `const OID *`: rejected, the callee prototypes take `const OID *`.
- Unused variables or an unused function: rejected.
- Re-entry on the retry loop making two LOB copies: rejected, the state is set at the same point.
- Changes to error codes, frees or state ordering: rejected.
- Changes to logs, the on-disk format or replication: rejected.
- Stack growth: about neutral.

### Unresolved questions
- I did not compile the code (the coordinator runs builds). Confirmation that `-Wall` builds cleanly for both the C++ server and SA targets is still pending.
- I did not locate the exact line where the reader turns a zero-length variable column into NULL. This only affects the pre-existing F2 note, not this PR.

### Coverage
**Complete** for the scope I was given, except for the actual compile.
