# Fifth delta code review — CUBRID/cubrid#8544 (`[CBRD-26249]`) at `ea95832f84`

- **Review date (`Asia/Seoul`):** 2026-12-16
- **Jira:** [CBRD-26249](https://jira.cubrid.org/browse/CBRD-26249)
- **Earlier report:** [pr8544-delta4-review.md](pr8544-delta4-review.md) (`ff8c9bece4`, GitHub `APPROVE`). It links the reports before it, which cover the rest of the PR.
- **Goal:** decide whether the merge of `develop` that resolved the recovery index conflict is correct, and whether the merged `develop` commits break `delvoldb` or its recovery.
- **Verdict:** **`no-confirmed-findings`**. `Follow-up review required: no` for this snapshot. GitHub review: `APPROVE`.

**Main result.** The delta is one merge commit and no author commit. The conflict is resolved correctly. `develop` keeps recovery indexes 150 and 151, and this PR moves to 152 and 153. All 154 entries of `RV_fun` are at the position of their enum value. In a debug build of this head, crash recovery and `restoredb` replay a log that holds the new `develop` record 150 and both records of this PR. The author's testcase passes 52 of 52 checks.

## Snapshot

| Field | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR [#8544](https://github.com/CUBRID/cubrid/pull/8544) (`hornetmj`, `CBRD-26249-delvoldb-last` → `develop`) |
| Comparison | `git diff 075eb7beb7b5dcd783d8fe1c84b5d7bac547896b ea95832f840ef81573a00ca9f82bd755ee7173e2` (36 files, `+1512/-264`, sha256 `8b88c55ae094981183a1625fa81f530e776f2e173d3122c0a7a7c084724d6088`) |
| Base = merge base | `075eb7beb7b5dcd783d8fe1c84b5d7bac547896b` |
| Head | `ea95832f840ef81573a00ca9f82bd755ee7173e2` |
| Approved snapshot | head `ff8c9bece4979cc75e9433c7fdf94b5757f43025`, merge base `42aec946738449b72535292a5a1ce6c4aed3ed21` |
| New first-parent commits | `ea95832f84` (merge of `develop`), no author commit |
| Method | `git show --remerge-diff` of the merge, interdiff of the PR patch at both snapshots, reading the merged `develop` changes next to this PR's code, then probes on a debug build |
| Linked TC PR | [CUBRID/cubrid-testcases-private-ex#4918](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4918), open, unchanged at `953d3ef4b1`, already approved by `vimkim`; run here, not reviewed again |

## Conflict resolution

The merge had conflicts in five files. The interdiff shows no other change to the PR's patch.

| File | Result |
|---|---|
| [`recovery.h`](https://github.com/CUBRID/cubrid/blob/ea95832f840ef81573a00ca9f82bd755ee7173e2/src/transaction/recovery.h#L218-L227) | `RVHF_SERIAL_UPDATE_PARTIAL` = 150 and `RVREPL_INTERNAL_LOB_INSERT` = 151 stay. `RVDK_DELETE_VOLUME` = 152, `RVDK_UNLINK_VOLUME` = 153, `RV_LAST_LOGID` = 153. No duplicate value. |
| [`recovery.c`](https://github.com/CUBRID/cubrid/blob/ea95832f840ef81573a00ca9f82bd755ee7173e2/src/transaction/recovery.c#L967-L991) | The four entries are in the same order, with their own undo, redo and dump functions. |
| [`error_code.h`](https://github.com/CUBRID/cubrid/blob/ea95832f840ef81573a00ca9f82bd755ee7173e2/src/base/error_code.h#L1863-L1867) | `ER_DISK_CANNOT_DELETE_VOLUME` = −1443, `ER_LAST_ERROR` = −1444. No duplicate code. |
| `cubrid.msg` (`en_US`, `ko_KR`) | Message 1443 is the volume message and 1444 is the last message. No duplicate or missing number at the end of the set. |

Every other place that uses these indexes or codes uses the symbol, not the number. `RCV_IS_LOGICAL_LOG` still contains `RVDK_UNLINK_VOLUME`.

## Safety facts

| ID | Fact | Evidence | Result |
|---|---|---|---|
| S1 | The table position equals the enum value for every recovery index. | A script over both files: 154 entries, no mismatch. `rv_check_rvfuns` also asserts this at every start of a debug build. | holds |
| S2 | Recovery calls the right function for 150, 152 and 153. | Breakpoints in the restart after a kill: `log_rv_redo_record_modify` ran once for the killed serial update. After a crash before the commit of a deletion, `disk_rv_redo_delete_volume` and `disk_rv_undo_unlink_volume` ran once each. | holds |
| S3 | The merged `develop` commits keep what this PR depends on. | `disk_manager.c`, `log_recovery.c` and `log_page_buffer.c` change almost only printf formats. `boot_sr.c` renames the LOB path names, reorders the server shutdown and passes on the DWB creation error. The new error of `fileio_synchronize_directory` is only on the volume creation path. | holds |
| S4 | The new internal LOB file type cannot hide used space from `delvoldb`. | [`disk_check_delete_volume`](https://github.com/CUBRID/cubrid/blob/ea95832f840ef81573a00ca9f82bd755ee7173e2/src/storage/disk_manager.c#L2697) counts reserved sectors and does not look at file types. | holds |

## Findings

No confirmed defect. `F4` (P3) of the second delta review stays in [CBRD-28849](https://jira.cubrid.org/browse/CBRD-28849) and does not block this PR.

## Checks run

Debug build of this head (`11.5.0.3548-ea95832`), in a separate install copy with its own databases and port, in stand-alone mode. Each step did serial updates, internal CLOB inserts and row inserts around the deletion. After each step the serial value, the CLOB lengths, the row counts, the volume list and `checkdb` were correct.

| Probe | Result |
|---|---|
| A. Crash after the commit of the deletion (fault injection 100004) | the next start finishes the deletion |
| B. Add the volume again, crash before the commit (100003) | the next start keeps the volume |
| C. Delete the volume, then more work | correct |
| D. `restoredb` from a backup taken before A | replays A to C; the volume is gone, 4000 of 4000 rows, 4 CLOB values with the same MD5 |
| E. Delete, then kill `csql` after its commits | the next start redoes the serial record; 5000 of 5000 rows |
| F. Crash before the commit again, with breakpoints in the restart | redo of 152 and undo of 153 run once each; the volume is kept |
| `diagdb` log dump | 13 records of 150, 6 of 152 and 6 of 153, each printed by its own dump function |
| `cbrd_26249.sh` at `953d3ef4b1` | 52 OK, 0 NOK. Run with a small replacement for the CTP helper functions, not with CTP |

## Limits

- Record 151 was not in the probe log. The server writes it only for replication, and it has no undo or redo function.
- CI has not run the test suites at this head. The `github-checks` jobs pass. `Check TC PRs` fails, which is the testcase merge gate and not part of this review.
- `restoreslave` was not run again. The PR code for it did not change since the approved head.
- No local release build, and no test of an OS crash or power loss.
- Databases and logs made by an earlier build of this PR branch cannot be used with this head, because the recovery indexes moved and `develop` raised the storage format revision to 3. This affects test databases only.

`develop` has since moved to `2439c09ae4`. That commit (#9192, index statistics) does not touch these files, and GitHub reports the PR as mergeable.

## Coverage and budget

| Path / risk | Result |
|---|---|
| Five conflicted files | S1, conflict table |
| Recovery dispatch of the renumbered records | S2, probes A to F |
| Merged `develop` changes in disk manager, file I/O, page buffer, file manager, log, recovery, boot and utilities | S3, S4 |
| Other PR files | unchanged by the delta; earlier reports |

One coordinator and no reviewer agents, because the delta is one merge commit with a mechanical renumbering. There was no second independent reviewer. No hard cap was enforced and usage was not measured.
