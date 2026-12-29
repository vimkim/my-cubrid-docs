# Seventh delta code review — CUBRID/cubrid#8544 (`[CBRD-26249]`) at `9e50c15c37`

- **Review date (`Asia/Seoul`):** 2026-12-29
- **Jira:** [CBRD-26249](https://jira.cubrid.org/browse/CBRD-26249)
- **Earlier report:** [pr8544-delta6-review.md](pr8544-delta6-review.md) (`0972ac60b5`, `REQUEST_CHANGES` for `F5` and `F6`) and its [handoff](pr8544-delta6-handoff.md). The reports before it cover the rest of the PR.
- **Goal:** Check that `9e50c15c37` fixes `F5` (P1) and `F6` (P2), that the fix removes no volume that must stay, and that the `develop` merge `62577b2351` is correct.
- **Verdict:** **`no-confirmed-findings`**. **Follow-up review required: `no`** for this head. GitHub review: **`APPROVE`**.

**Main result.** Both defects are fixed. On a debug build of this head, `restoredb` now replays an undone `addvoldb` followed by `delvoldb` in every order tried, including an undone volume that was mounted but never cached. A failed read of `boot_Db_parm` stops recovery at both places before any file is removed, and the next restart or `restoredb` completes. The paired testcase passes 64 of 64 checks.

**Before merge.** The PR now conflicts with `develop` (`bcb3b0425e`). Resolving that creates a new head, which this review does not cover. See [Merge note](#merge-note).

## Snapshot

| Field | Value |
|---|---|
| Comparison | `git diff 45db690359cfd92c57bb3195267421499e0e92c3 9e50c15c37774b423517805c5afa51c8737f2b49` (37 files, `+1650/-264`, sha256 `8aeaf612a7ec2394ae42711e7911e741a11ab1b8f2a8e9bc6835dd5d9de6da86`) |
| Base = merge base | `45db690359cfd92c57bb3195267421499e0e92c3` |
| Head | `9e50c15c37774b423517805c5afa51c8737f2b49` (checked again before publishing) |
| Previous snapshot | head `0972ac60b54fbd929f8819e4959853a0c0248417`, base `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7` |
| New commits | `9e50c15c37` (`disk_manager.c`, `+56/-4`), merge `62577b2351` |
| Paired TC PR | [private-ex #4918](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4918) at `624c9c476c`, reviewed in [tc-4918-delta3-review.md](tc-4918-delta3-review.md) |

Comparing the PR patch on its old and new base shows two changes only: the fix commit, and the error number moved from −1456 to −1457 because `develop` took −1456.

## What the fix does

`addvoldb` that fails is undone, but its undo leaves only a no-op record for redo ([`:1473`](https://github.com/CUBRID/cubrid/blob/9e50c15c37774b423517805c5afa51c8737f2b49/src/storage/disk_manager.c#L1473)). When `restoredb` replays the log, redo mounts that volume again and nothing removes it. This report calls it an *undone volume*.

[`disk_rv_remove_undone_volumes`](https://github.com/CUBRID/cubrid/blob/9e50c15c37774b423517805c5afa51c8737f2b49/src/storage/disk_manager.c#L3409-L3439) removes such volumes, largest id first, before a deletion is processed. It runs at three places: during redo when a new volume takes a deleted id, at the end of redo, and at the end of undo.

**Safety fact:** when a call site passes its guard, every mounted volume with an id above the largest pending deletion is an undone volume, or one that later redo creates again. It holds because a new permanent volume always takes the id after the last one, and only the last one can be deleted. A deletion that was rolled back leaves `last_volid` at or above its id, so the guard is false and live volumes stay.

## Findings of the previous review

| ID | Status | Evidence |
|---|---|---|
| `F5` (P1): assertion in `disk_cache_remove_volume` during `restoredb` | **Fixed** (level 5) | Cached case: TC section 9, both orders. Never-cached case: probes `killdel`, `killadd`, `tempkill`. |
| `F6` (P2): recovery continued with a stale `boot_Db_parm` | **Fixed** (level 4, gdb forces the read to fail) | Stops at [`:3513`](https://github.com/CUBRID/cubrid/blob/9e50c15c37774b423517805c5afa51c8737f2b49/src/storage/disk_manager.c#L3510-L3516) before any cache removal and at [`:3577`](https://github.com/CUBRID/cubrid/blob/9e50c15c37774b423517805c5afa51c8737f2b49/src/storage/disk_manager.c#L3574-L3580) before any file removal. Four probes below. |

## Probes on the debug build

Each probe used its own database. "Fail add" is an `addvoldb` undone after the volume was formatted. "Kill add" is an `addvoldb` killed in gdb between its two `RVDK_FORMAT` records and undone by the next start, so redo mounts the volume but never caches it. The backup holds every volume that the sequence deletes. Of the 21 probes run, the table lists the 14 that decide the verdict; the text names the rest where they matter.

| Probe | Sequence after the level 0 backup, then `restoredb` | Result |
|---|---|---|
| `killdel` | kill add 2, delete 1 | Only volume 0, no file left, `checkdb` clean; a later `addvoldb` works |
| `killadd` | kill add 2, delete 1, add 1, add 2 | Volumes 0–2, `checkdb` clean |
| `tempghost` | fail add 2, delete 1, both of temporary purpose | Only volume 0, `checkdb` clean |
| `tempkill` | kill add 2 (temporary purpose), delete 1, add 1 as data | Volumes 0–1, `checkdb` clean |
| `multi` | fail add 3, delete 2, delete 1 | Only volume 0, `checkdb` clean |
| `multiadd` | as `multi`, then add 1 and 2 and insert 150,000 rows | Volumes 0–2, 150,000 rows, `checkdb` clean |
| `rolledthen` | fail add 2, deletion of 1 crashed and rolled back, delete 1, add 1 | Volumes 0–1, `checkdb` clean |
| `rolledlive` | deletion of 1 rolled back, then a real volume 2 | Volume 2 is kept, `checkdb` clean |
| `newpath` | fail add 2, delete 1, `restoredb -u` to another directory | Only volume 0, `checkdb` clean |
| `pitdel` | fail add 2, delete 1, `restoredb -d` to a time before a later add | Only volume 0, 5,001 rows, `checkdb` clean |
| `f6redo` | read fails at the end of redo; volume 1 is live | Fatal error, file kept, plain start refused, second `restoredb` succeeds with volumes 0–1 |
| `f6undo` | read fails at the end of undo in `restoredb` | Same, second `restoredb` finishes the deletion |
| `f6crash` | read fails at the end of undo after a crash past the commit (fault 100004) | Fatal error; the next start finishes the deletion |
| `f6crashback` | same after a crash before the commit (fault 100003) | Fatal error; the next start keeps volume 1 |

With `restoredb -d`, a volume added after the requested time was still restored when no other commit lay between that time and the `addvoldb` (probe `pitsize`). The same happens without `delvoldb` (probe `pitnodel`), so it is not an effect of this PR.

## Other checks

| Check | Result |
|---|---|
| Build | `debug_gcc` of the head in a separate directory: `11.5.0.3827-9e50c15` |
| `cbrd_26249.sh` at `624c9c476c` | 64 OK, 0 NOK. Run as eight independent parts in parallel with a small stand-in for CTP `init.sh`. |
| `cubrid-static-check 62577b2351 9e50c15c37` | 0 new findings (cppcheck, clang-tidy, CPD, lizard) |
| Recovery index and error number | 154 `RV_fun` entries in enum order; −1457/−1458 match both `cubrid.msg` files |
| CI at this head | [Run 52368245248](https://github.com/CUBRID/cubrid/actions/runs/52368245248): both builds, medium, shell, sql and sql_by_cci pass |

## Existing problems outside this PR

These do not need `delvoldb` and are not counted as findings.

- **`RS-2` (proposed P3, separate issue).** Level 0 backup, a failed `addvoldb` of 100M, a successful `addvoldb` of 20M, then `restoredb`: the debug build aborts at [`disk_verify_volume_header`](https://github.com/CUBRID/cubrid/blob/9e50c15c37774b423517805c5afa51c8737f2b49/src/storage/disk_manager.c#L4640), because the undone volume left its free-sector count in the cache. Reproduced on this head. The assertion ([base `:3882`](https://github.com/CUBRID/cubrid/blob/45db690359cfd92c57bb3195267421499e0e92c3/src/storage/disk_manager.c#L3882)) and the caching code are the same on the base, where it was not run.
- **An undone volume's file stays after `restoredb`** when no deletion follows it, or when that deletion was rolled back. The database is consistent, but the next `addvoldb` fails with "already exists" until the file is removed. The same happens with no `delvoldb` in the log (probe `plainghost`).

## Limits

- **`RS-1`, not reproduced, not blocking.** If a deletion of id x and a later creation of x are both in the crash redo range, recovery removes the file and creates it again. A second crash in between could leave a link to a missing file. It needs the shutdown checkpoint and the checkpoint at the end of recovery to have been missed, so I judge it too narrow to block. Removing x comes from an earlier commit of this PR; this commit extends it to higher ids.
- No release build was run here. The failing builds of `F5` and `F6` were not rebuilt; the comparison is with the reproductions in the previous report. Power loss was not tested.
- HA is not affected: the commit changes stand-alone deletion recovery only.

## Merge note

`develop` at `bcb3b0425e` conflicts in `error_code.h`, `fault_injection.c`, `fault_injection.h` and the en_US and ko_KR `cubrid.msg`.

- `ER_DISK_CANNOT_DELETE_VOLUME` must move again: `develop` now uses −1457 and later, up to `ER_LAST_ERROR` −1474.
- Fault injection ids 100003–100005 are still free; `develop` added 100006. The testcase needs no change for them.
- `F4` (P3) of an earlier review came from `dwb_synchronize` in stand-alone mode. `develop` has since changed that function. Its new comment asks for the order this PR already uses: `boot_Db_parm`, then the cut link, then the file.

## Review method and budget

Bounded mode with no hard limit enforced; token use was not measured. One independent recovery and storage reviewer (Opus) read the commit without running anything and found no blocking defect. The coordinator built the head, ran all probes and the testcase, and checked the merge. The coverage is the 56-line fix, its callers and the merge; earlier reports cover the other files.
