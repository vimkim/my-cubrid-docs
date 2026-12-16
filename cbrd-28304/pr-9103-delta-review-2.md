# CUBRID/cubrid#9103 second delta review (CBRD-28304)

Goal: re-review what changed after vimkim's APPROVE at `ae1bbd04`, on the author's re-request.

**Result:** no confirmed defect. The only new commit rewords one comment, as its title says, and the new wording is correct. It resolves note N-a of the [previous delta review](code-review-pr9103-ae1bbd0/report.md). The develop merges do not change the behaviour of this PR.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/9103 (author hornetmj) |
| Base = merge base | `89c0e7a6e231a33a5b7469ef7a01f58ef52d5ead` (develop) |
| Head | `1ac2341bd8627584d5e5654950a7d5c80af96238` |
| Previously reviewed head | `ae1bbd04e09f5015e975e8e8b2d73c0a9461b174` (APPROVED), merge base `6ec6ac955c53ef60bc93dac01907b5c3b8285a99` |
| Delta | `8bd7ecd2d299` (`src/storage/disk_manager.c`, comment only) and develop merges `c325eb4bf7`, `1ac2341bd8` |
| Date | 2026-12-16 |

The approval applies to the whole PR at the new head. The [first review](code-review-pr9103-01722a2/report.md) and the [first delta review](code-review-pr9103-ae1bbd0/report.md) cover the parts that did not change.

## Verdict

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no. The code that earlier reviews covered is unchanged, and no material risk is open.

## Safety facts

| # | Fact | Evidence |
|---|---|---|
| D1 | Apart from the two reworded comment lines, the PR's patch is the same as the approved one. The other differences are line numbers, blob ids and one context line from develop. | Compared the two merge-base patches |
| D2 | The new comment in `disk_rv_undo_format ()` is true. It says this media recovery did not redo the volume creation, because that redo stops on the name conflict. `disk_rv_redo_dboutside_newvol ()` returns `ER_BO_VOLUME_EXISTS` for the same conflict. | `disk_manager.c` at head, both functions |
| D3 | Both develop merges are clean. | `--remerge-diff` of both merges is empty |
| D4 | CBRD-28187 (#9030) adds a sector bitmap cache and invalidates it at the start of `disk_rv_undo_format ()` and in `disk_rv_redo_format ()`. The cache is indexed by volume id, not by path, so moving a volume to the restored directory cannot make it refer to the wrong volume. In the branch that keeps another volume's file, only the undone volume's id is invalidated. | `disk_manager.c:1362`, `1492`, `3099-3106` |
| D5 | CBRD-28534 (#8879) changes errors that `fileio_format ()` sets. Two of them had wrong or missing message arguments. The PR depends on a failed `fileio_format ()` returning `NULL_VOLDES` with an error set, and that still holds for the changed paths. | Develop diff of `file_io.c` |
| D6 | The other develop commits in the PR's files (#8940 redo diff of heap updates, #8731 commit batching) do not touch the volume records or `logpb_restore ()` code that this PR changes. | Develop diff of the PR's files |

## Earlier notes

| Note | State |
|---|---|
| N-a, comment wording | Resolved by `8bd7ecd2d2` |
| N-b, the keep branch writes only a debug line | Unchanged; optional |
| N-c, no TC for a file-name collision | Unchanged; optional. The author ran this case by hand for `614ad77648`, before and after the fix, and reported the result in the review thread. |
| U-1 and N-2, lifetime of the relocation flag | Unchanged by this delta. U-1 is not a regression; see the first review. |

Both Greptile threads have an author reply with a fix: the root directory case (`1b124b45ba`) and the undo that removed another volume (`614ad77648`).

## Checks

| Check | Result |
|---|---|
| CI run [49508660272](https://github.com/CUBRID/cubrid/actions/runs/49508660272) at this head | Builds (debug, release), `test_medium` and `test_shell` pass. `test_sql` and `test_sql_by_cci` fail. |
| TC `cbrd_28304` in that run (engine `1ac2341bd862`, TC `f81d0bf18529`, optdebug) | PASS, per `cubrid-tcc` |
| `cubrid-tc-health pr 9103 --head 1ac2341b` | 1 failed TC, `1_nl_join.sql`. It is classed as flaky and also fails in other PRs. It does not list `test_sql_by_cci` failures, which were not analysed here. |

No local build or test was run: the delta changes no code, and CI built and tested this exact head.

## Coverage and budget

The coordinator reviewed the delta alone. A comment change and two clean merges leave no separate question for a specialist. The budget was bounded, with no hard cap.
