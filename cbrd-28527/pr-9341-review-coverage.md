# Coverage: review of CUBRID/cubrid#9341 and CUBRID/cubrid-testcases-private-ex#5957

Engine `08e7bc476669967d0b52b5831caf1f7d0c435cce`→`d301a2d061057fd493f5b4e2f4f8ac2ec3a4ad97`, TC `dcad81519472b1910539a5e8e763d9d0e6933b70`→`61e554f4bf3b694035dd6a105ac426ecf4e93d57`. Findings are in [pr-9341-review.md](pr-9341-review.md).

## Changed paths

| Path / hunk | Owner | Invariant | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `page_buffer.c`: `flushing_lsa` field, `copy_bcb`, initialization | systems | Set before use, no layout assumption | Source | OK | none |
| same: assignment in `pgbuf_bcb_flush_with_wal` | recovery + systems | SF1, SF5 | Source, both reviewers | OK | none |
| same: first fold, collection loop | recovery + systems + coordinator | SF2 | TC with and without the fix | OK | none |
| same: second fold, `pgbuf_flush_seq_list` | recovery + systems + coordinator | SF3 | Probe with and without the fix | OK | none |
| same: relock and third fold | recovery + systems | SF4 | Source; author's gdb run | OK, notes E-N2 and E-N4 | optional runtime check |
| same: `pgbuf_fi_hold_page_flush` | systems | Debug only, fires once | Source; fired in the TC runs | OK, note E-N3 | none |
| `fault_injection.c`, `fault_injection.h` | systems | Unique code, in no group | Source | OK | none |
| `cbrd_28527.sh` (new) | coordinator | Reliable, detects the defect, follows the rules | Local runs, CI log, rule check | **T-1 (P2)**, T-2, T-3 | fix and re-review |

## Outside the diff

| Item | Owner | Result |
|---|---|---|
| `logpb_checkpoint`, archive retention, restart redo start | recovery | Safe (SF7, SF8) |
| DWB retry, post-flush queue, victimization, page discard | recovery + systems | Safe (SF5, SF6) |
| Checkpoint cost, redo start moving back | systems | Note E-N1, not measured |
| SA mode, HA | recovery | No effect (SF9) |

## Shared question

Can any schedule at head still miss an unwritten change, in both the dirty check and the new fold?

| Reviewer | Model | Independent answer |
|---|---|---|
| Recovery and concurrency | opus | Not through the flushing window. Yes through CBRD-28526, CBRD-28528 and PRE-1 |
| Systems and storage | sonnet | Not without a write failure. Yes through CBRD-28526 and CBRD-28528. Did not examine PRE-1 |
| Coordinator | – | First and second folds confirmed at runtime |

## Candidates

- No candidate was dropped as disproven after adjudication. The reviewers' own rejected hypotheses (6 and 8) stayed rejected.
- Recovery: C-1 became E-N2. PRE-1 and PRE-2 are kept as unverified older risks.
- Systems: S1 became E-N3, S2 became E-N4, S3 became E-N1.
