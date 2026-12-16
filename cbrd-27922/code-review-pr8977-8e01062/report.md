# Delta review: CUBRID/cubrid#8977 + CUBRID/cubrid-testcases-private-ex#5484 (CBRD-27922), develop merge

**Goal.** Both PRs were approved earlier on 2026-12-16. Their heads then moved by one develop merge each. This review checks those merges, so that the approval can apply to the current heads.

**Result.** No confirmed defect in either PR. Both hand edits in the engine merge are correct, and the merged head builds and passes the new TC.

## Verdict and follow-up

| Item | Engine #8977 | TC #5484 |
|---|---|---|
| Verdict | `no-confirmed-findings` | `no-confirmed-findings` |
| Confirmed findings | 0 | 0 |
| Follow-up review required | **no** | **no** |

The [previous report](../code-review-pr8977-6f35395/report.md) and the [first report](../code-review-pr8977-748a332/report.md) cover the rest of both PRs. The minor notes D1 to D3 of the previous report are unchanged and do not block.

## Pinned scope

| | Engine #8977 | TC #5484 |
|---|---|---|
| Earlier approved head | `6f35395b29631eba76798fc65be19244407fce18` | `43753c706e8ecdec9bf41630ac7071ca537915bd` |
| Reviewed head | `8e0106226af64135b200cde02d9036c6281027dc` | `b6ff6f389bc1d05b5345a47efbed5be6ee8923a7` |
| Base = merge base | `075eb7beb7b5dcd783d8fe1c84b5d7bac547896b` | `07b78895946c453b87ed6b28fece68a572a6dda1` |
| New first-parent commit | the develop merge only (117 develop commits) | the develop merge only |

## Engine: the two hand edits

### `execute_query_begin ()` in `query_cl.c`

The merge removes this block from the develop side:

```c
  if (prm_get_integer_value (PRM_ID_SUPPLEMENTAL_LOG))
    {
      cdc_Trigger_involved = false;
    }
```

**Where it came from.** Develop commit `c1d6e687bf` ("Add internal BLOB/CLOB up to 4GB with streaming", #8884, CBRD-26929). The block is not new logic. It was in `execute_query ()` before, and #8884 moved it into a helper, `execute_query_begin ()`, that the new streamed LOB path also calls.

**Why the removal is right.** The PR had already removed the block at its old place, together with the variable `cdc_Trigger_involved`. It replaces the variable with `sp_In_trigger_depth > 0`, which does not depend on the query that ran last (`work_space.c:5311`). So there is nothing left to reset.

**Why a hand edit was needed.** Git reports no conflict in this file. A trial automatic merge of the two parents keeps the block at its new place, and it is then the only use of `cdc_Trigger_involved` in `src`. The variable has no declaration any more, so that tree could not compile.

**No stale mark.**

| Mark | Set and cleared by | Effect of the merge |
|---|---|---|
| Client: "a trigger runs now" | `sp_depth_guard` around the trigger condition and action (`trigger_manager.c:5193`), which also restores the depth on an error | None. No develop commit in the range touches it |
| Client: bit of each object | `ws_dirty_internal ()`, set again at every clean-to-dirty change | None. Develop adds no other writer of the dirty flag |
| Server: `thread_p->trigger_involved` for a query | `TRIGGER_IS_INVOLVED` flag, set and cleared inside one request (`query_manager.c:1632,1935,2161,2255`) | The new `prepare_and_execute_query_with_internal_lob_dml ()` sets the same flag |
| Server: the same field for a flush | `locator_force_for_multi_update ()` and `xlocator_force ()` | #8884 adds LOB steps inside both loops. Their error exits reach the PR's clearing code |

`git grep` finds no remaining use of `cdc_Trigger_involved` or its backup and restore macros.

### `locator_mflush_set_dirty ()` in `locator_cl.c`

The resolution is the one the previous report asked for. The null-class check of #9172 comes first, then `ws_dirty_keep_trigger_involved (mop)`.

### The rest of the PR's change

The PR's diff against the new base has the same size as before: 9 files, +85/-55. Besides the moved block, its added and removed lines are the same as at the earlier head.

## TC

The three files of #5484 have identical blob IDs at the old and new heads. The merge has no hand edit (`git show --remerge-diff` is empty).

## Checks run

| Check | Revision | Result |
|---|---|---|
| Release build (GCC) | engine `8e0106226a` | built without errors; `cubrid_rel` reports `11.5.0.3515-8e01062` |
| `cbrd_27922.sh`, native testkit, contained | engine `8e0106226a` release + TC `b6ff6f389b` | 1 of 1 passed, artifacts verified |
| Trigger and streamed LOB in one session (below) | same build | every type as expected |
| `cubrid-static-check` | `075eb7beb7..8e0106226a` | cppcheck 0, duplicates 0, clang-tidy 2 (both are the earlier note D2) |
| GitHub checks | engine `8e0106226a` | code-style, cppcheck, license, pr-style and memory-monitor-check pass. `Check TC PRs` fails, as it did at the earlier head. **No build or regression suite has run on this head** |

### Trigger and streamed LOB

The TC has no LOB case, and the removed block was on the LOB path. So we ran one csql session with `supplemental_log=1` and read the CDC items with the TC's own extractor. `clob_from_file` read a 300,000-byte file.

| Statement | CDC items | Expected |
|---|---|---|
| user inserts a CLOB into `la` | `la` 0 | user insert |
| user inserts into `lt`; its trigger inserts a CLOB into `la` | `lt` 0, `la` 3 | user, then trigger insert |
| user inserts a CLOB into `la` again | `la` 0 | no stale mark from the trigger |
| user updates `td`; its trigger changes the object in the workspace | `td` 1, `td` 4 | user, then trigger update |
| user inserts a CLOB into `la` again | `la` 0 | no stale mark from the trigger |
| user inserts a CLOB into `lw`; its trigger changes the object in the workspace | `lw` 0, `lw` 4 | user, then trigger update |

## Outside this PR

CDC also returned the rows of a statement that failed and was rolled back. A second probe without a trigger or a LOB shows the same: a two-row `INSERT` fails on a duplicate key, the table keeps one row, and CDC returns three inserts. This is the known issue [CBRD-28460](http://jira.cubrid.org/browse/CBRD-28460). The PR does not change that code.

## Limits

- Only a release build was tested. The debug build and the full regression suites have not run on this head.
- The 117 develop commits were searched for changes to the trigger mark, the dirty flag and the supplemental log. They were not reviewed as such.
- These paths still have source evidence only, as before: the per-row bit in a mixed multi-row update, and the bit kept after a failed flush.

## Budget

Bounded mode, no hard cap enforced. The coordinator did this review alone, because the delta is two hand edits. No reviewer agents were started, and usage was not measured.

[manifest.md](manifest.md) · [coverage.md](coverage.md)
