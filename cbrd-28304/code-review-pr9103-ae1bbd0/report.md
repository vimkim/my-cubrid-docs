# CUBRID/cubrid#9103 delta review (CBRD-28304)

Goal: re-review the change made after vimkim's APPROVE at `01722a21`, on the author's re-request.

The most consequential result is that commit `614ad776` closes the prior review's U-2 correctly. During `restoredb -u`, undoing an interrupted volume creation no longer unformats a different volume of the restored database that already uses the relocated file name. No defect was confirmed.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/9103 |
| Base | `6ec6ac955c53ef60bc93dac01907b5c3b8285a99` (develop) |
| Head | `ae1bbd04e09f5015e975e8e8b2d73c0a9461b174` (clean merge of `614ad776` and develop) |
| Merge base | `6ec6ac955c53ef60bc93dac01907b5c3b8285a99` |
| Previously reviewed head | `01722a217c5c1566ffe5d3b76c603362090a7f1d` (APPROVED); [prior report](../code-review-pr9103-01722a2/report.md) |
| Delta | `614ad77648dc`: `src/storage/disk_manager.c` +10/-1, in `disk_rv_undo_format` |
| Date | 2026-12-14 |

## Verdict

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no.

## What changed since the approved head

`disk_rv_undo_format` now asks which mounted volume owns the relocated label. It skips `disk_unformat` when that volume is a different volid: [disk_manager.c:1399-1407](https://github.com/CUBRID/cubrid/blob/ae1bbd04e09f5015e975e8e8b2d73c0a9461b174/src/storage/disk_manager.c#L1399-L1407). Every branch still rebuilds the volume info file and appends the NOOP CLR.

## Safety facts

| # | Fact | Evidence |
|---|---|---|
| F1 | With relocation off, which covers normal restart, runtime rollback and HA servers, the guard does no lookup. Behaviour is identical to `01722a21`. | Level 3 (`disk_manager.c:1400`, `log_recovery.c:3530`) |
| F2 | The undo guard decides exactly like the NEWVOL redo guard. Both use the same comparator, the same mounted set and the same relocated string. When the two volids differ, redo stops with `ER_BO_VOLUME_EXISTS` and undo keeps the file. So the keep branch runs only when NEWVOL was not replayed in this restore. | Level 3. Coordinator compared `disk_manager.c:1274-1280` with `disk_manager.c:1400-1401` at head. |
| F3 | When the keep branch runs, no file of the undone volume exists at the relocated path. It is created there only by a NEWVOL redo. Keeping therefore leaves nothing behind, and the file of the other volid is never deleted. | Level 3 |
| F4 | Replay is deterministic. The keep branch returns `NO_ERROR` and logs the same CLR, so a crash during recovery followed by a rerun reaches the same decision. | Level 3 |
| F5 | The develop merge (`cd9645e5` CBRD-28305, `d3a6f5d8` CBRD-28286, `9d502d5a` CBRD-28280) touches no function this PR depends on. `--remerge-diff` of the head merge is empty. | Level 2–3 |

No execution was possible because local builds were not allowed. The keep branch is therefore unproven at runtime. It only skips a deletion that F2 and F3 show would have been wrong, so this is not material.

## Confirmed findings

None.

## Non-blocking notes

- **N-a, comment wording.** The new comment says "the crash came before the redo of the volume creation". A more exact statement is "the NEWVOL record was not replayed by this media recovery". The conclusion is the same.
- **N-b, observability.** The keep branch writes only a `disk_log` debug line.
- **N-c, coverage.** TC #5657 does not cover a basename collision. It was already APPROVED by vimkim at its current head `9ba167f1`.
- **Carried over.** Prior U-1/N-2 (relocation flag lifetime) are unchanged by this delta.

## Coverage and budget

- One reviewer: combined systems/storage/recovery/HA role, Claude Opus. About 22 tool calls, about 3 minutes. Its report is in [reviewers/combined.md](reviewers/combined.md).
- The coordinator replayed the new guard and the redo guard at head.
- Bounded mode with no hard cap. Usage was not measured per agent.
