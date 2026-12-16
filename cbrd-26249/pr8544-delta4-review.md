# Fourth delta code review — CUBRID/cubrid#8544 (`[CBRD-26249]`) at `ff8c9bece4`

- **Review date (`Asia/Seoul`):** 2026-12-16
- **Jira:** [CBRD-26249](https://jira.cubrid.org/browse/CBRD-26249) · earlier reports: [pr8544-review.md](pr8544-review.md) (full, `e54b7611e6`), [pr8544-delta-review.md](pr8544-delta-review.md) (`8fe6fdcb37`), [pr8544-delta2-review.md](pr8544-delta2-review.md) (`244559bbd7`), [pr8544-delta3-review.md](pr8544-delta3-review.md) (`7f4485d0c6`, GitHub `APPROVE`)
- **Goal:** decide whether the changes since the approved head `7f4485d0c6` add a defect to `delvoldb`, or to crash recovery, `restoredb` and `restoreslave`.
- **Verdict:** **`no-confirmed-findings`**. `Follow-up review required: no` for this snapshot. GitHub review: `APPROVE`.

**Main result.** Both author commits fix real interactions, and both work in a debug build of this head.

- `ff8c9bece4`: `restoreslave` restores and then boots again in the same process. The early refusal of an unfinished restore used a stale cached mark and refused that second boot. Now the mark comes only from a header read from the log file, and the end of the restore's recovery clears it. A `restoredb` or `restoreslave` killed before its recovery ends is still refused at the next start.
- `77fc801ee9`: the sector-allocation snapshot added by `develop` (#9030) stayed alive for a volume that `delvoldb` removed. It is now dropped with the disk cache entry.

**Before the merge.** `develop` at `450e05e2e4` conflicts with this head in `recovery.h` and `recovery.c`. `develop` now uses recovery indexes 150 (`RVHF_SERIAL_UPDATE_PARTIAL`) and 151 (`RVREPL_INTERNAL_LOB_INSERT`), which this PR gives to `RVDK_DELETE_VOLUME` and `RVDK_UNLINK_VOLUME`. The author must renumber them, and that makes a new head outside this review.

## Snapshot

| Field | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR [#8544](https://github.com/CUBRID/cubrid/pull/8544) (`hornetmj`, `CBRD-26249-delvoldb-last` → `develop`) |
| Comparison | `git diff 42aec946738449b72535292a5a1ce6c4aed3ed21 ff8c9bece4979cc75e9433c7fdf94b5757f43025` (36 files, `+1511/-263`, sha256 `0b0433f39d50e2b84b4edd019ba7956e4c280870902745d91d75ce3534ff2eca`) |
| Base = merge base | `42aec946738449b72535292a5a1ce6c4aed3ed21` |
| Head | `ff8c9bece4979cc75e9433c7fdf94b5757f43025` |
| Approved snapshot | head `7f4485d0c6adfc8b8191705e3549970e2ae5672c`, merge base `2c1abdaaf429a39661c3265671d85e44a30e4c64` |
| Author commits | `77fc801ee9` (`disk_manager.c` `+3`), `ff8c9bece4` (`log_page_buffer.c`, `log_recovery.c`, `log_impl.h`, `+19/-1`) |
| `develop` merges | `0194f53e76`, `9a05651255`, `deccd0bf68` |
| Method | interdiff of the PR patch at both snapshots, `git show --remerge-diff` of the three merges, source tracing, then probes on a debug build |
| Linked TC PR | [CUBRID/cubrid-testcases-private-ex#4918](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4918), open, already approved by `vimkim` at its current head `953d3ef4b1`; not reviewed again |

The interdiff shows the two author commits, shifted context, and the error renumbering. The merges resolved conflicts only in `error_code.h`, the two `cubrid.msg` files, and one block of declarations in `disk_manager.c`. `ER_DISK_CANNOT_DELETE_VOLUME` is −1439 and `ER_LAST_ERROR` is −1440, consistently in all three files. The earlier reports cover the rest of the PR.

## Safety facts

| ID | Fact | Evidence | Result |
|---|---|---|---|
| S1 | The second boot of `restoreslave` is not refused. | `restoreslave` deletes the old logs first, so the header is first read from the file after the restore has marked it, and the static copy keeps mark 1. [`logpb_find_header_parameters`](https://github.com/CUBRID/cubrid/blob/ff8c9bece4979cc75e9433c7fdf94b5757f43025/src/transaction/log_page_buffer.c#L2575-L2589) now sets the flag only when it reads the file, and [`log_recovery`](https://github.com/CUBRID/cubrid/blob/ff8c9bece4979cc75e9433c7fdf94b5757f43025/src/transaction/log_recovery.c#L1043-L1047) clears it. Probe P2; CI. | holds |
| S2 | An unfinished restore is still refused in a new process. | A new process always reads the file, so it sees the mark on disk. The flag is cleared only after the pages are flushed and synced. If that fails, `log_recovery` ends with a fatal error before it clears the flag. [`log_initialize`](https://github.com/CUBRID/cubrid/blob/ff8c9bece4979cc75e9433c7fdf94b5757f43025/src/transaction/log_manager.c#L1530) also checks the header it read itself. Probes P3, P4, P6. | holds |
| S3 | A kill between the clear in memory and the header flush is safe. | The disk still has the mark, so the next start refuses and a new restore works. Probe P6. | holds |
| S4 | No snapshot answers for a deleted volume. | [`disk_cache_remove_volume`](https://github.com/CUBRID/cubrid/blob/ff8c9bece4979cc75e9433c7fdf94b5757f43025/src/storage/disk_manager.c#L2925-L2941) drops it before its early return. The header fix that follows uses the uncached check, which accepts page 0 of a mounted volume. Probe P7. | holds |
| S5 | Recovery does not leave a stale or missing snapshot. | Snapshots are loaded for all mounted volumes after `log_initialize` ([boot_sr.c](https://github.com/CUBRID/cubrid/blob/ff8c9bece4979cc75e9433c7fdf94b5757f43025/src/transaction/boot_sr.c#L2495-L2502)), so a deletion finished or rolled back by recovery is already resolved. Probe P1; CI runs the crash cases of `cbrd_26249`. | holds |

## Findings

No confirmed defect. `F4` (P3) of the second delta review is tracked in [CBRD-28849](https://jira.cubrid.org/browse/CBRD-28849) and does not block this PR.

## Checks run

Debug build of this head (`11.5.0.3485-ff8c9be`), in a separate install copy with its own databases and port. Processes were killed under gdb at the named function.

| Probe | Result |
|---|---|
| P1. Back up, add volume 1, delete it with `delvoldb`, then `restoredb` replays the log | volume 1 is gone, 2000 of 2000 rows, `checkdb` 0 |
| P2. `restoreslave -s master` | exit 0, the apply info row is written, `checkdb` 0 |
| P3. `restoredb` killed at `log_recovery_redo` | next start refused with −1423; a new `restoredb` works |
| P4. `restoreslave` killed at `log_recovery_redo` | next start refused; a new `restoreslave` works |
| P5. `restoreslave` killed after its second boot, at `insert_ha_apply_info` | next start works |
| P6. `restoreslave` killed at `logpb_clear_restore_incomplete_in_header`, before the header flush | next start refused; a new `restoreslave` works, `checkdb` 0 |
| Server start on the restored database | starts, the query returns 1000 rows, stops |
| P7. `delvoldb` of volume 2 under gdb | at entry of `disk_cache_remove_volume` the snapshot is set and page 0 is `DISK_VALID`; after the removal the snapshot is NULL and pages 0 and 1 are `DISK_INVALID` |
| Add volume 2 again and insert 250,000 rows | 250,000 distinct rows, `checkdb` 0. The rows filled volumes 0 and 1, so volume 2 itself held no user data |

| CI | Result |
|---|---|
| `cbrd_28693` (`restoreslave`) | ERROR at `deccd0bf68` (run [49470212183](https://github.com/CUBRID/cubrid/actions/runs/49470212183)), PASS at this head (run [49507810853](https://github.com/CUBRID/cubrid/actions/runs/49507810853)) |
| `cbrd_26249` | PASS at this head with TC `953d3ef4b1` |
| Suites at this head | builds, test_shell and test_medium pass. test_sql fails on one case, `1_nl_join.sql`, which `cubrid-tc-health` classes as flaky (36 PRs in 14 days). The optional test_sql_by_cci fails; its failures were not analyzed here |

Two setup errors of the probes were fixed and the affected steps run again: the server start step hung on output captured through a pipe, and one gdb command dropped the utility's arguments. Neither involves the PR.

## Limits

- No local release build. The author reports both testcases OK on release.
- The failure before `ff8c9bece4` was not reproduced locally; the evidence is the CI run at `deccd0bf68`.
- OS crash or power loss was not tested.

## Coverage and budget

| Path / risk | Result |
|---|---|
| `log_page_buffer.c`, `log_recovery.c`, `log_impl.h`: restore mark, all callers of `logpb_find_header_parameters`, `restoredb` and `restoreslave` flows | S1–S3 |
| `disk_manager.c`: snapshot readers and writers, forward deletion, recovery, undo of a volume creation | S4, S5 |
| `error_code.h`, `cubrid.msg` (en_US, ko_KR), merge resolutions | consistent |
| Other PR files | unchanged by the delta; earlier reports |

One coordinator and no reviewer agents, because the author delta is 22 added lines with two separate invariants. There was no second independent reviewer. No hard cap was enforced and usage was not measured.
