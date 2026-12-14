# CUBRID/cubrid#8806 delta review (CBRD-27779)

Goal: re-review what changed after vimkim's APPROVE at `fb557da3`, on the author's re-request. Result: the author changed only a code comment (`74e3d662`), and the new comment is correct. The rest of the delta is develop merges, and none of them affects the PR's logic. No defect was confirmed.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/8806 |
| Base | `6ec6ac955c53ef60bc93dac01907b5c3b8285a99` (develop) |
| Head | `203add6c17c37275cd43685ef6a9e9fb13a70cb3` |
| Merge base | `6ec6ac955c53ef60bc93dac01907b5c3b8285a99` |
| Previously reviewed head | `fb557da3ba60de45b58df9565d74a1620171992a` (APPROVED); [prior report](pr-8806-review.md) |
| Delta | `74e3d66203f7f846eddc6b691802a65765536ec1` (comment in `cdc_check_lsa_range`, `src/transaction/log_manager.c`) plus 11 develop commits |
| Date | 2026-12-14 |

## Verdict

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no.

## What changed since the approved head

The PR patch is identical to the reviewed patch except for one comment. The coordinator compared the two patches with `index` and `@@` lines removed.

- **Old comment:** every writer of `nxio_lsa` and of the archive numbers holds LOG_CS in write mode.
- **New comment:** only the archive numbers change under LOG_CS write mode. `nxio_lsa` is atomic and only moves forward. In HA mode a flush sets it while holding LOG_CS in read mode, so it may grow after the reader reads it.

## Safety facts

| # | Fact | Location (head) | Evidence |
|---|---|---|---|
| F1 | The new comment is correct. With HA on, the runtime `set_nxio_lsa` stores at lines 3911, 3924 and 3931 sit between `LOG_CS_DEMOTE` (line 3598) and `LOG_CS_PROMOTE` (line 4038), so they run in read mode. The archive numbers change only under write mode. | [log_page_buffer.c:3598-4038](https://github.com/CUBRID/cubrid/blob/203add6c17c37275cd43685ef6a9e9fb13a70cb3/src/transaction/log_page_buffer.c#L3598-L4038) | Level 3. The coordinator replayed `git grep` for `LOG_CS_DEMOTE`, `LOG_CS_PROMOTE` and `set_nxio_lsa`. |
| F2 | A stale read of `nxio_lsa` is conservative. Each store follows `fileio_synchronize`, and the producer re-reads `nxio_lsa` in its `LSA_GE (next_extraction_lsa, nxio_lsa)` guard. | `log_page_buffer.c:3911`, `log_manager.c:12025-12027` | Level 3 |
| F3 | Develop's CBRD-26939 changes (pending-DML rebuild on resume, the archive-header shortcut in `cdc_check_lsa_range`) keep the PR's invariants. The producer guard runs before the rebuild and before extraction. The rebuild reads `[from, to)` with a strict bound. The archive-header shortcut depends on `begin`, which the PR now reads under LOG_CS. | `log_manager.c:12025-12127`, `log_manager.c:17075-17112`, `log_manager.c:17338-17375` | Level 3 |
| F4 | Develop changed nothing else this PR depends on. The `nxio_lsa` writers, the demote/promote pair and the archive-number writers are unchanged, and so is `cdc_validate_lsa`. CBRD-28286 changes only the shutdown order. | function diffs `fb557da3..203add6c` | Level 2–3 |

No execution was possible because local builds were not allowed. A gdb probe of the forced `at_end` branch passed on the prior head (level 4). It was not repeated on the merged head. This is low risk: the delta since that probe is a comment plus merges that do not touch the path.

## Confirmed findings

None.

## Non-blocking notes

- **N1 (P3, PR description only).** The Korean Implementation section still says every writer of these values holds LOG_CS in write mode ("이 값들을 바꾸는 곳은 모두 LOG_CS write를 잡으므로"). Commit `74e3d662` removed that claim from the code. Editing the sentence before squash would keep a wrong statement out of the commit message.

## Coverage and budget

- **Reviewer:** one combined systems/concurrency/HA reviewer (Claude Sonnet). It covered this PR and TC #5234 in about 70 tool calls over 8.5 minutes. The reviewer's evidence is in [delta-review-reviewer-203add6c.md](delta-review-reviewer-203add6c.md).
- **Coordinator:** replayed the demote, promote and store sites and the normalised patch comparison.
- **Budget:** bounded mode with no hard cap. Usage per agent was not measured.
- **TC:** reviewed separately in [tc-pr-5234-delta-review.md](tc-pr-5234-delta-review.md).
