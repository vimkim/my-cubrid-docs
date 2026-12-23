# Review coverage: CUBRID/cubrid#9442 at `0c73a2bab5`

Coverage record for [code-review-attempt4.md](code-review-attempt4.md) (CBRD-28864, 2026-12-23, Asia/Seoul). Engine head `0c73a2bab57211b898a0cf4f331afa9b67c4e656`, testcase head `e99aa18f9c7fcf380758feebf15407057ce08981`. Paths that did not change since `b8d08a3045` keep their entries in [code-review-coverage-attempt3.md](code-review-coverage-attempt3.md).

| Path or invariant | Reviewer | Evidence | Result | Remaining action |
|---|---|---|---|---|
| The drain ends when the last connected client leaves | Engine; coordinator | Source; 37 one-node rounds; F4 probe on four builds | F1 fixed. **Violated** for a prepared transaction (F4) | Fix, then delta review |
| A connection worker never waits long on `CSECT_HA_SERVER_STATE` | Engine; coordinator | Source; F2 and F3 probes, debug and release | F2 and F3 fixed. A bounded wait remains for the last leaver in `TO_BE_STANDBY` | None |
| State read without the lock | Engine | Source: order of state change, count and index release | Safe | None |
| `server_support.h`, new enum | Engine | Source; CI debug and release builds passed | Clean | None |
| Callers of `logtb_count_clients` | Coordinator | All callers read | Only the drain uses it, so the F4 fix stays local | None |
| Recovery, WAL format, page I/O | Not applicable | No log record type, redo, undo or page path changed | Not applicable | None |
| `cbrd_28864.sh` | Testcase; coordinator | Rulebook pass; full runs; missing-directory and leftover probes; 150 prepare-step repetitions | TC-7 to TC-9 fixed, TC-10 addressed. **TC-11** | Fix the wait, survive a lost applier |
| `ping_once.c` | Testcase | Unchanged | No finding | None |
| `cubrid-testcases#5344` | Coordinator | 0 changed files | Nothing to review | None |

Not covered: a multi-node cluster, a real replica, the CI pod, and a real XA transaction manager.
