# Review coverage: CUBRID/cubrid#9442 at `205ee22842`

Coverage record for [code-review-attempt5.md](code-review-attempt5.md) (CBRD-28864, 2026-12-23, Asia/Seoul). Engine head `205ee22842575d9da8709179bf232a43e7d24ddc`, testcase head `5aa06d59f1a0fe4abeff5b2a0dfa558325614e1f`. Paths that did not change since `0c73a2bab5` keep their entries in [code-review-coverage-attempt4.md](code-review-coverage-attempt4.md).

| Path or invariant | Reviewer | Evidence | Result | Remaining action |
|---|---|---|---|---|
| The drain ends when the last connected client leaves | Engine; coordinator | Source; 38 one-node rounds; prepared-transaction probes on head and base | F1 and F4 fixed | None |
| No connected client is left out of the count | Engine | Every place that sets or clears `isloose_end` read | Safe, except an older case after a restart | None for this PR |
| Ending a prepared transaction in `standby` | Engine; coordinator | Source; commit and rollback probes | Same as the base build, no assert | None |
| Waiting on `CSECT_HA_SERVER_STATE` | Coordinator | F2 and F3 probes | Still fixed | None |
| Callers of `logtb_count_clients` | Engine | All callers read | Only the drain uses it | None |
| Recovery, WAL format, page I/O | Not applicable | No log record type, redo, undo or page path changed | Not applicable | None |
| `cbrd_28864.sh` | Testcase; coordinator | Rulebook pass; full runs on three engine versions; forced applier exits | TC-11 fixed; TC-13 (P3) | Correct one sentence |
| `ping_once.c` | Testcase | Unchanged | No finding | None |
| `cubrid-testcases#5344` | Coordinator | 0 changed files | Nothing to review | None |

Not covered: a multi-node cluster, a real replica, the CI pod, a real XA transaction manager, and the CI result for this head.
