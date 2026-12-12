# Third delta code review — CUBRID/cubrid#8544 (`[CBRD-26249]`) at `7f4485d0c6`

- **Review date (`Asia/Seoul`):** 2026-12-12
- **Jira:** [CBRD-26249](https://jira.cubrid.org/browse/CBRD-26249) · earlier reports: [pr8544-review.md](pr8544-review.md) (full, `e54b7611e6`), [pr8544-delta-review.md](pr8544-delta-review.md) (first delta, `8fe6fdcb37`), [pr8544-delta2-review.md](pr8544-delta2-review.md) (second delta, `244559bbd7`; GitHub `APPROVE` there)
- **Goal:** decide whether the changes since the approved head `244559bbd7` add a defect to stand-alone `cubrid delvoldb`.
- **Verdict:** **`no-confirmed-findings`**. `Follow-up review required: no`. GitHub review: `APPROVE`.

**Main result.** The delta has one author commit and one `develop` merge. The commit `7f4485d0c6` puts `pgbuf_invalidate_all` back after `disk_cache_remove_volume` in `disk_delete_volume_finish`. This is the order that was approved at `7d49f6924a`, and `disk_rv_undo_format` uses the same order. `disk_cache_remove_volume` fixes the header page `(V,0)` again to read `nsect_total`/`nsect_max`. With the new order, `pgbuf_invalidate_all` also drops that page, so no buffer of the deleted volume stays behind. This closes the observation `RS-2` of the second delta review. The merge renumbers `ER_DISK_CANNOT_DELETE_VOLUME` from −1434 to −1435 and `ER_LAST_ERROR` to −1436, because `develop` took −1434 for `ER_CDC_OOS_VALUE_NOT_IN_LOG`. The renumbering is consistent in `error_code.h` and in the en_US and ko_KR `cubrid.msg`. The PR's TC `cbrd_26249` passed in gha-ci at the exact engine and TC pair (`7f4485d0c6` + `43803d24e4`, optdebug shell). The six other CI failures fail on other PRs too and are not caused by this PR.

## Snapshot

| Field | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR [#8544](https://github.com/CUBRID/cubrid/pull/8544) (`hornetmj`, `CBRD-26249-delvoldb-last` → `develop`) |
| Comparison | `git diff 2c1abdaaf429a39661c3265671d85e44a30e4c64 7f4485d0c6adfc8b8191705e3549970e2ae5672c` (36 files, `+1490/-263`, sha256 `8bb9d4a27a6dc356c91dce269bc7a690e3ace0eeafd3463e9d790a19fb07296b`) |
| Base = merge base | `2c1abdaaf429a39661c3265671d85e44a30e4c64` |
| Head | `7f4485d0c6adfc8b8191705e3549970e2ae5672c` (checked again on GitHub before publishing) |
| Approved snapshot | head `244559bbd7bd356be3f59ec6816c0f6625d6d34a`, merge base `dd84074ab80659cbc9300d01b36803c032a7a06c` |
| Delta commits | `aa8cc6181b` (merge of `develop` `2c1abdaaf4`), `7f4485d0c6` (`src/storage/disk_manager.c` `+2/-2`) |
| Delta method | interdiff of the PR patch at the approved snapshot and at this head (hunk headers and `index` lines removed), then reading the author commit and the unchanged code it depends on |
| Linked TC PR | [CUBRID/cubrid-testcases-private-ex#4918](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4918) at `43803d24e4f6`, reviewed in [tc-4918-delta2-review.md](tc-4918-delta2-review.md) |
| Local build | not run. The Space Lead brief forbids local compiles to protect the server's memory. Runtime evidence is the CI run below. |

The interdiff has only two parts:

1. The error-number change. The PR patch on `error_code.h` and on the two `cubrid.msg` files now adds −1435/1435 after `develop`'s −1434/1434.
2. The order in `disk_delete_volume_finish`.

No other PR hunk changed. The `develop` commits in the merge do not change `disk_manager.c`, `page_buffer.c`, `log_recovery.c`, `boot_sr.c`, `recovery.h`/`recovery.c`, or `double_write_buffer.cpp`. `RVDK_DELETE_VOLUME` stays 150, `RVDK_UNLINK_VOLUME` stays 151, and `RV_LAST_LOGID` is `RVDK_UNLINK_VOLUME`.

## The delta

```c
-      /* drop the pages before the cache entry, so that nothing finds a page of a volume the cache no longer knows */
-      (void) pgbuf_invalidate_all (thread_p, volid);
+      /* disk_cache_remove_volume fixes the volume header page again, so drop the pages after it */
       disk_cache_remove_volume (thread_p, volid);
+      (void) pgbuf_invalidate_all (thread_p, volid);
```

[`disk_delete_volume_finish`](https://github.com/CUBRID/cubrid/blob/7f4485d0c6adfc8b8191705e3549970e2ae5672c/src/storage/disk_manager.c#L2953-L2989) is the common end of the three paths that finish a deletion:

- the forward path ([`disk_delete_volume_extension`](https://github.com/CUBRID/cubrid/blob/7f4485d0c6adfc8b8191705e3549970e2ae5672c/src/storage/disk_manager.c#L2847));
- redo meeting a new volume with the same id ([`disk_rv_finish_pending_delete_volume`](https://github.com/CUBRID/cubrid/blob/7f4485d0c6adfc8b8191705e3549970e2ae5672c/src/storage/disk_manager.c#L3185));
- the end of recovery ([`disk_rv_complete_delete_volume`](https://github.com/CUBRID/cubrid/blob/7f4485d0c6adfc8b8191705e3549970e2ae5672c/src/storage/disk_manager.c#L3252)).

## Safety facts

| ID | Fact | Evidence | Result |
|---|---|---|---|
| S1 | No buffer of the deleted volume remains after `disk_delete_volume_finish`. | [`disk_cache_remove_volume`](https://github.com/CUBRID/cubrid/blob/7f4485d0c6adfc8b8191705e3549970e2ae5672c/src/storage/disk_manager.c#L2869-L2938) fixes `(V,0)` with `PGBUF_LATCH_READ` and unfixes it before it returns. [`pgbuf_invalidate_all`](https://github.com/CUBRID/cubrid/blob/7f4485d0c6adfc8b8191705e3549970e2ae5672c/src/storage/page_buffer.c#L3492-L3551) then invalidates every unfixed BCB of the volume. It skips only fixed BCBs (`fcnt > 0`) and BCBs it must avoid as victims. In SA mode no other thread holds them. Source, level 3. | holds; closes `RS-2` of the second delta |
| S2 | A dirty page of the deleted volume is flushed with the right volume type, or there is no such page. | `pgbuf_invalidate_all` flushes a dirty BCB through `pgbuf_bcb_flush_with_wal`. That function calls `pgbuf_is_temporary_volume`, and after the cache removal `xdisk_get_purpose` sees an invalid volid (`volid == nvols_perm`) and asserts in a debug build. The check runs only when `LOG_ISRESTARTED ()`. Recovery calls both recovery paths before `rcv_phase = LOG_RESTARTED` ([log_recovery.c:975](https://github.com/CUBRID/cubrid/blob/7f4485d0c6adfc8b8191705e3549970e2ae5672c/src/transaction/log_recovery.c#L975), [log_manager.c:1625](https://github.com/CUBRID/cubrid/blob/7f4485d0c6adfc8b8191705e3549970e2ae5672c/src/transaction/log_manager.c#L1625)), so for them `pgbuf_is_temporary_volume` returns `false` early. In the forward path, step 1's `logpb_checkpoint` flushes every dirty page of a permanent-purpose volume. `pgbuf_flush_checkpoint` skips temporary-purpose volumes ([page_buffer.c:4830](https://github.com/CUBRID/cubrid/blob/7f4485d0c6adfc8b8191705e3549970e2ae5672c/src/storage/page_buffer.c#L4830)). But the boot's `disk_stab_init` flushes their sector table at once, because it runs before `log_initialize` ([disk_manager.c:5767-5773](https://github.com/CUBRID/cubrid/blob/7f4485d0c6adfc8b8191705e3549970e2ae5672c/src/storage/disk_manager.c#L5767-L5773), [boot_sr.c:2435](https://github.com/CUBRID/cubrid/blob/7f4485d0c6adfc8b8191705e3549970e2ae5672c/src/transaction/boot_sr.c#L2435)). After that, `delvoldb` only logs in and checks the volume ([util_sa.c](https://github.com/CUBRID/cubrid/blob/7f4485d0c6adfc8b8191705e3549970e2ae5672c/src/executables/util_sa.c)); it runs no query that could reserve and free temporary sectors. Source, level 3. | holds for the reachable paths; see observation `O-1` |
| S3 | The order matches the approved one and the existing undo of a volume creation. | At `7d49f6924a` the code was `disk_cache_remove_volume` then `pgbuf_invalidate_all` (the same lines). `e72841f350` swapped them, and this commit swaps them back. The full review, the first delta review and gha-ci ran with this order, including the deletion of a temporary-purpose volume in a debug build. | holds |
| S4 | The renumbering is consistent. | `ER_DISK_CANNOT_DELETE_VOLUME -1435`, `ER_LAST_ERROR -1436` in [error_code.h:1855-1859](https://github.com/CUBRID/cubrid/blob/7f4485d0c6adfc8b8191705e3549970e2ae5672c/src/base/error_code.h#L1855-L1859). Messages 1434 (develop), 1435 (delvoldb) and 1436 (Last Error) are in `msg/en_US.utf8/cubrid.msg` and `msg/ko_KR.utf8/cubrid.msg`. The author says the PR body was updated too and will be aligned once more right before the merge. | holds |

## Findings

No confirmed defect. `F4` (P3) of the second delta review is unchanged and is now tracked in [CBRD-28849](https://jira.cubrid.org/browse/CBRD-28849); it does not block this PR.

### Observation `O-1` (no change required)

`O-1` concerns `xdisk_get_purpose` in the forward path. If a page of a temporary-purpose permanent volume were dirty when `delvoldb` deletes the volume, `pgbuf_invalidate_all` would flush it after the cache removal. The flush would ask `xdisk_get_purpose` for a volid the cache no longer knows, which hits `assert (false)` in a debug build. A release build treats the page as permanent and writes it to the doomed file, which is harmless.

A page becomes dirty this way only if the same SA session reserved and then freed temporary sectors in that volume. `delvoldb` runs no query, so this is not reachable through the utility (S2). It is the same exposure that the approved order at `7d49f6924a` had. Nothing to change. If the deletion is ever called from a session that runs queries, invalidate the pages before the cache removal and fix them again after it, or skip the `xdisk_get_purpose` call for a volid outside the cache.

## Checks run

| Check | Command / source | Result |
|---|---|---|
| Interdiff of the PR patch | `git diff dd84074ab8 244559bbd7` vs `git diff 2c1abdaaf4 7f4485d0c6` with hunk headers and `index` lines removed | only the error-number change and the reorder |
| `develop` merge scope | `git diff --stat dd84074ab8 2c1abdaaf4 -- src/storage src/transaction src/executables src/base/error_code.h` | no change to the files the reorder depends on |
| CI status | `cubrid-ci --json status 8544` (2026-12-12 08:34 UTC) | gha-ci run [48703162853](https://github.com/CUBRID/cubrid/actions/runs/48703162853) at `7f4485d0c6`: build release/debug PASS; test_shell, test_sql and test_medium FAIL |
| TC of this PR | `cubrid-tcc history --engine 7f4485d0c6… shell/_06_issues/_26_1h/cbrd_26249/cases/cbrd_26249.sh` | **PASS** at engine `7f4485d0c6`, TC `43803d24e4` (optdebug shell, shard 45) |
| Other failures | `cubrid-tcc failures --run 48703162853`, `cubrid-tc-health pr 8544` | 6 failures, none new: `cbrd_28399.sh`, `cbrd_28482.sh` (shell), `cbrd_28680.sql` (sql) are untriaged repeated failures on 83–122 other PRs; `6670.sql`, `num_minmax.sql`, `test_to_number_QA.sql` (medium shard 00) are flaky. Recommendation of the tool: force-merge possible |
| Local build and tests | not run (no local compiles for this review) | — |

Merge state, outside this code review: GitHub reports the PR `CONFLICTING` with the current `develop`, and the `Check TC PRs` gate fails because the TC PRs are open. Both are for the author and the merge handoff.

## Coverage

| Path / risk | Owner | Result |
|---|---|---|
| `src/storage/disk_manager.c` reorder in `disk_delete_volume_finish`, its three callers, `disk_cache_remove_volume`, `pgbuf_invalidate_all`, `pgbuf_bcb_flush_with_wal`, `xdisk_get_purpose` | coordinator | S1–S3, `O-1` |
| `src/base/error_code.h`, `msg/{en_US,ko_KR}.utf8/cubrid.msg` renumbering | coordinator | S4 |
| Other 32 PR files | unchanged by the delta (interdiff) | covered by the earlier reports |
| `develop` merge content | not reviewed as part of this PR, except to confirm that it does not touch the files above | — |

## Budget

Delta mode with one coordinator and no reviewer agents, because the author delta is two lines in one function and the merge only shifts error numbers. No hard cap was enforced, and token usage was not measured.
