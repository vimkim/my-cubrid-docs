# Delta review: CUBRID/cubrid#8977 + CUBRID/cubrid-testcases-private-ex#5484 (CBRD-27922)

**Goal.** Both PRs were approved at older heads. This review covers what changed since then, so that the approval can apply to the current heads.

**Result.** No confirmed defect in either PR. The author answered the review notes they chose to take, and the answers work when run. The engine PR now **conflicts with current `develop`** in one function. The resolution must keep both sides (see [Merge conflict](#merge-conflict-with-current-develop)).

## Verdict and follow-up

| Item | Engine #8977 | TC #5484 |
|---|---|---|
| Verdict | `no-confirmed-findings` | `no-confirmed-findings` |
| Confirmed findings | 0 | 0 |
| Non-blocking notes | D1, D2 | D3 |
| Follow-up review required | **no** for this head. The commit that resolves the conflict will be a new head. | **no** |

The [earlier report](../code-review-pr8977-748a332/report.md) covers the rest of both PRs. Its safety arguments were rechecked only where this delta or the develop merge touches them.

## Pinned scope

| | Engine #8977 | TC #5484 |
|---|---|---|
| Earlier approved head | `748a332fd2ad31766159fc52755394bee5e47eac` | `5054c9abef71bc901653ed11c2dd3cec49c2b8bc` |
| Reviewed head | `6f35395b29631eba76798fc65be19244407fce18` | `43753c706e8ecdec9bf41630ac7071ca537915bd` |
| Base = merge base | `6ec6ac955c53ef60bc93dac01907b5c3b8285a99` | `b5658520dcbb0bceba61d2b034432a41b043c96f` |
| New non-merge commit | `e77258c53f` (2 files) | `43753c706e` (3 files) |
| Develop merge | `6f35395b29`, 116 commits, no conflict resolution (`git show --remerge-diff` is empty) | `5054c9abef`, already in the approved head |

The earlier report names TC head `13641eaef58188f46f6748b9742856fbec3068db`. The approval was recorded on `5054c9abef`. The TC's own files are identical in both; only the develop merge differs.

## Engine delta

### Unknown DML type in flashback (`flashback_cl.c`)

`flashback_print_loginfo` now unpacks `dml_type` into an `int`, checks the range 0–5, and calls `er_set (ER_GENERIC_ERROR)` before it returns. This answers N1 and N2 of the earlier report.

We ran the local release build of this head and used gdb to overwrite the DML type of the first item on the client:

| dml_type | Exit status | Undo SQL written | Client error log |
|---|---|---|---|
| 4 (unchanged control) | 0 | `update … set [y] = 10 …; delete …` | no error |
| -1 | 1 | none | `flashback_cl.c, line 1161 ERROR CODE = -2` |
| 6 | 1 | none | `flashback_cl.c, line 1161 ERROR CODE = -2` |

So a negative value and a too-large value are both rejected before any SQL is printed. A debug build stops at `assert (false)` first, as intended. The only caller (`util_cs.c:5591`) treats every nonzero return alike, so the change from `ER_FAILED` to `ER_GENERIC_ERROR` has no other effect.

### Trigger bit invariant (`work_space.h`)

The new comment at `WS_SET_DIRTY` answers N3, and it is accurate. The macro is the only writer of `dirty = 1`. It has two users: `ws_dirty_internal ()` and `ws_unhide_new_old_trigger_obj ()`. The second acts only on pinned vid instances.

### Effect of the develop merge

| Changed on develop | Why the PR still holds | Source at head |
|---|---|---|
| UPDATE and DELETE write their supplemental record later, after the pages are unfixed (#8913) | The record is still written inside `heap_update_logical` / `heap_delete_logical`, on the same thread, before `xlocator_force` clears the bit | `heap_file.c:32393,32703`; `locator_sr.c:9840,9953,10012,10019` |
| CDC and flashback read OOS values from the log (#8913) | `cdc_make_dml_loginfo` gained an LSA argument. The choice between user and trigger type is unchanged | `flashback.c:1126-1232` |
| Trigger compile and block-trigger changes | Conditions and actions still run under the one `sp_depth_guard` | `trigger_manager.c:5193` |
| `locator_sr.c`, `work_space.c` | No new path sets an object dirty or sets the server bit | symbol search over `328cd2326e..6ec6ac955c` |

## TC delta

| Earlier note | Change | Check |
|---|---|---|
| T1, T2: leftover files | `clean_files` runs at the end and on both abort paths, and includes `*_temp_diff` | read |
| T3: thin diagnostics | `error` lines of the csql and flashback logs go into the compared result | An OK run adds no line (CI and local run) |
| T4: values not checked | `tc` prints its int values. The answer `tc 1 4:11 4:999` shows the user's `x` and the trigger's `y` in one record | passes in CI and locally |
| T4: timeout was fatal | `CUBRID_LOG_EXTRACTION_TIMEOUT` is retried until the 120-second deadline | `cubrid_log_extract` returns before it writes `*lsa` on this error, so the retry asks for the same position |
| T5: title and body | Both rewritten | read |

## Merge conflict with current develop

GitHub reports #8977 as conflicting. A trial merge with `develop` `450e05e2e45b8b004b71ba82f83d934a4db95eb5` gives one conflict, in `locator_mflush_set_dirty ()` (`locator_cl.c`). Develop commit `7ad2c7b668` (#9172) added an early return for a deleted instance that has no class. This PR changed the next line. The result needs both:

```c
  /* a deleted instance was decached by locator_mflush (): it has no class dirty list to go back to */
  if (ws_class_mop (mop) == NULL)
    {
      return;
    }

  /* the changes of the object are not counted as flushed, so it keeps the trigger bit of its changes */
  ws_dirty_keep_trigger_involved (mop);
```

Taking only develop's side would silently drop the PR's handling of a failed flush. The new TC would probably not catch it, because none of its scenarios makes a flush fail.

## Non-blocking notes

- **D1. Nothing on the screen for an unknown type.** The reason goes to the client error log only; the terminal shows no message before exit status 1. This is better than before and the server never sends such a type.
- **D2. `switch` without `default`.** `clang-tidy` reports `bugprone-switch-missing-default-case` at `flashback_cl.c:1165`, because the switch is now on an `int`. The range check above it admits only the six handled values, so no path is uncovered.
- **D3. Stale header comment in `cbrd_27922.c`.** It still says each line prints only the changed column lengths. `tc` lines also print values.

N4 of the earlier report (duplicate clears of the server bit) was left as is. It is harmless.

## Checks run

| Check | Revision | Result |
|---|---|---|
| Release build (GCC) | engine `6f35395b29` | built; `cubrid_rel` reports `11.5.0.3397-6f35395` |
| `cbrd_27922.sh`, native testkit, contained | engine `6f35395b29` release + TC `43753c706e` | 1 of 1 passed, artifacts verified |
| Flashback with a changed DML type, gdb | engine `6f35395b29` release | as in the table above |
| CI [run 49038322893](https://github.com/CUBRID/cubrid/actions/runs/49038322893) | engine `6f35395b29` + TC `43753c706e` | debug and release builds, shell, SQL, and medium pass. `cbrd_27922.sh` passes (optdebug) |
| `test_sql_by_cci` in that run | same | 58 failures. The same 58 fail in five other PRs' runs (49089204831, 49089191115, 49089183230, 49089175841, 49089166792), so they are not from this PR |
| `cubrid-static-check` | `6ec6ac955c..6f35395b29` | cppcheck 0, duplicates 0, clang-tidy 2 (both D2) |
| `cubrid-tc-rules-check` | TC `43753c706e` vs `b5658520dc` | PASS, 0 errors, 3 warnings (two commit subjects; one `sleep 1`, which the script explains in a comment above it) |

The first gdb attempt was invalid: flashback ran in the same second as the insert and found nothing. The corrected probe waits three seconds. Its control case proves that it reaches the changed code.

## Limits

- The base was not rerun. That the TC fails on base rests on the author's result.
- These paths still have source evidence only, as in the earlier report: the per-row bit in a mixed multi-row update, and the bit kept after a failed flush.
- The debug assert in O1 of the earlier report (`log_manager.c:11839`, `flashback.c:1178` at this head) is unchanged. No SQL path to it is known.
- The merge with current develop was examined only for its conflict. It was not built.

## Budget

Bounded mode, no hard cap enforced. The coordinator did this review alone because the delta is one small commit in each PR. No reviewer agents were started, and usage was not measured.

[manifest.md](manifest.md) · [coverage.md](coverage.md)
