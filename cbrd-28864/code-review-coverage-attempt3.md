# Review coverage: CUBRID/cubrid#9442 at `b8d08a3045`

Coverage record for [code-review-attempt3.md](code-review-attempt3.md) (CBRD-28864, 2026-12-23, Asia/Seoul). Engine head `b8d08a3045ca4be61b8c47b83975c84310ba48da`, testcase head `8d9ebb38cef2980414f6ec49d621ff5e52d491f1`. Paths that did not change since `0b05b2fe30` keep their entries in [code-review-coverage.md](code-review-coverage.md).

| Path or invariant | Reviewer | Evidence | Result | Remaining action |
|---|---|---|---|---|
| Every release of a normal client's index re-tests the drain | Engine; coordinator | Source table of release paths; 40 drain rounds | F1 fixed; two rare 2PC cases remain, older than the PR | None |
| A connection worker never waits long on `CSECT_HA_SERVER_STATE` | Engine; coordinator (independent on F2) | Source; paired runs on both heads | **Violated**: F2 and F3 | Fix, then delta review |
| Lock order | Engine | All holders of `CSECT_HA_SERVER_STATE` and `TR_TABLE_CS` read | No inversion | None |
| Use of the system transaction index | Engine | Asserts and existing daemon use | Safe | None |
| Error stack in the registration paths | Engine; testcase | Source; exact rejection message in the testcase | Unchanged for the client | None |
| Ownership and lifetime in `xboot_register_client` and `xboot_unregister_client` | Engine | Source | Safe | None |
| Shutdown | Engine | Source only | A stop during a maintenance switch also waits (F2) | Covered by the F2 fix |
| `SA_MODE` | Engine; coordinator | Guards read; CI debug and release builds passed | Clean | None |
| Recovery, WAL format, page I/O | Not applicable | No log record type, redo, undo or page path changed | Not applicable | None |
| `cbrd_28864.sh` | Testcase; coordinator | Rulebook pass; replays; missing-directory, leftover and delay probes | TC-1 to TC-4 fixed; TC-7 and minor items | Delete line 2 |
| `ping_once.c` | Testcase | Unchanged | No finding | None |
| `cubrid-testcases#5344` | Coordinator | 0 changed files | Nothing to review | None |

Not covered: a multi-node cluster, a real replica, the CI pod, `ha_copy_log_timeout = -1`, and a run of `cbrd_27649`, which did not get past its setup in the review environment.
