# Review coverage: CUBRID/cubrid#9442 at `0b05b2fe30`

Coverage record for [code-review.md](code-review.md) (CBRD-28864, 2026-12-23, Asia/Seoul). `server_support.c` line numbers are at head `0b05b2fe30b1ffb4871cec4139e2273d6c65bad9`; `cbrd_28864.sh` line numbers are at testcase commit `4eeee47ae961c2338bdb2c5bafafedba675f4392`.

| Path or invariant | Reviewer | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `css_transit_ha_server_state`: removal of the disabled `IDLE -> TO_BE_STANDBY` row | HA/concurrency; coordinator | Source; TC verdict 1 | Equivalent: the live row already went straight to `STANDBY` | None |
| `css_change_ha_server_state`: folded `STANDBY` condition | HA/concurrency; coordinator | State table over original state, `force`, `heartbeat` and host count; TC verdict 2 | Equivalent for every reachable input | None |
| `css_notify_ha_log_applier_state`: removed transition | HA/concurrency; coordinator | Source; TC verdicts 3 and 4 before and after the fix | Intended change confirmed for 0 peer hosts; no change for 1 or more | F1 |
| A server in `TO_BE_STANDBY` reaches `STANDBY` once its clients leave (shared challenge) | Both reviewers independently, then coordinator probes | Source argument from both; 7 probe runs | **Violated**, see F1. The race predates the PR; the PR removes the only recovery with 0 peer hosts | F1 |
| `STANDBY` implies updates disabled | HA/concurrency | All writers of `db_Disable_modifications` and `ha_Server_state` traced | Holds without the removed call | None |
| C/C++ correctness, stale references | HA/concurrency; coordinator | `git grep`; `cubrid-static-check`; CI debug and release builds | Clean | None |
| Recovery, WAL, page I/O | HA/concurrency (combined role) | `log_append_ha_server_state` call sites unchanged | Not affected; only the time of the `STANDBY` dummy record moves | None |
| Storage and performance | Not applicable | The change touches no page, buffer or I/O path and adds no loop | Not applicable | None |
| Merge of `develop` into the PR (`0da94b89a0..0b05b2fe30`) | Coordinator; HA/concurrency | PR hunks compared line by line; `transaction_sr.c`, `boot_sr.c`, `log_recovery.c` changes read | PR hunks identical; no interaction with the drain | None |
| `shell/_06_issues/_26_2h/cbrd_28864/cases/cbrd_28864.sh` | Testcase reviewer; coordinator | Full rulebook pass; replays and probes | TC-1, TC-2 and minor items | Fix, then rerun |
| `shell/_06_issues/_26_2h/cbrd_28864/cases/ping_once.c` | Testcase reviewer | Source; TC runs | No finding | None |
| `cubrid-testcases#5344` | Coordinator | 0 changed files | Nothing to review | None |

Not covered: a real `ha_mode=replica` deployment, a run in the CI pod (the `test_shell` job of the PR was still running), and a release build of the exact head. The release evidence is from `0da94b89a0`, whose PR hunks are identical.
