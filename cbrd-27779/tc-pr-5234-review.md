# TC review: CUBRID/cubrid-testcases-private-ex#5234 (CBRD-27779) at `2a6aaa7257`

Review goal: first review of [CUBRID/cubrid-testcases-private-ex#5234](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5234). It adds TC `cbrd_27779` for engine PR [CUBRID/cubrid#8806](https://github.com/CUBRID/cubrid/pull/8806), which has its own report: [pr-8806-review.md](pr-8806-review.md).

**Result: no blocking defect.** The TC passes on the engine head debug build in a focused native run. No path gives a wrong verdict, and no flaky path was found. Three rulebook deviations are non-blocking; earlier reviews treated deviations like these the same way:

- placement
- `hostname -I`
- the TC does not take the bug path

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid-testcases-private-ex`, PR #5234 (opened by `cubrid-tc-sync-bot`, content by `hornetmj`), `develop` ← `tc/pr-8806` |
| Base | `ee7df44e6916180d11c376c2a434f38a4ec1127d` |
| Head | `2a6aaa72579bfa0b1bf5ea9996787f24a1d7bb3f` |
| Merge base | `ee7df44e6916180d11c376c2a434f38a4ec1127d` (same as base) |
| Patch | 2 new files, +339; sha256 `671717ebcf50e6130f59c2644034e5618cdbfacff6bd6c91bda56147e198e973`: [`cbrd_27779.sh`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a6aaa72579bfa0b1bf5ea9996787f24a1d7bb3f/shell/_37_elderberry/cbrd_23842_cdc/bug/cbrd_27779/cases/cbrd_27779.sh) (147 lines) and [`test.c`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a6aaa72579bfa0b1bf5ea9996787f24a1d7bb3f/shell/_37_elderberry/cbrd_23842_cdc/bug/cbrd_27779/cases/test.c) (192 lines) |
| Engine under test | `CUBRID/cubrid` head `fb557da3ba60de45b58df9565d74a1620171992a` (debug_gcc) |
| Reviewed | 2026-12-10 for `vimkim`. Base and head rechecked as unchanged before publishing. |

## Verdict and follow-up

- **Verdict: `no-confirmed-findings`.** P0/P1/P2 = 0. Every finding below is P3 or non-blocking.
- **Follow-up review required: no.**

## What the TC checks

- **case1:** five times, read to the end of the log, disconnect, reconnect, and extract from that LSA. The result must be 0, 1 or -6.
- **case2:** `end + 8 bytes` and `end pageid + 1` must stay -5.
- **case3:** after the end LSA, INSERT one row. The extraction must contain exactly one INSERT item.

## Verification

| Check | Command | Result |
|---|---|---|
| Focused native shell run | `cubrid-test-shell-run`: `TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1 testkit shell` on a contained copy of the head debug install. `scenario_disk=on`, 1 slot, no retry, selection `shell/_37_elderberry/cbrd_23842_cdc/bug/cbrd_27779` | `testkit-focused.py verify`: total 1, success 1, fail 0. case1 `ONCE rc=0` ×5, case2 `ONCE rc=-5` and `ONCE rc=-5`, case3 `INSERTS rc=0 count=1`. Case time about 50 s. |
| Format checker | `cubrid-tc-rules-check --repo … --branch HEAD --base ee7df44e69…` | exit 0, but it reports "rules not implemented for this suite" and skipped both files. The shell rules were therefore checked by hand. |
| Syntax | `bash -n cbrd_27779.sh`; `gcc -fsyntax-only -Wall -Wextra -O2 test.c` | OK; no warnings |
| LSA arithmetic | bash probe of `end + (8<<48)` and `end + 1` against `log_lsa.hpp` (`pageid:48`, `offset:16`) | offset+8 and pageid+1 as intended. No signed overflow, because offset < 2^14. |
| API usage | `cubrid_log.h:134-151`, `cubrid_log.c`. `DATA_ITEM_TYPE_DML` = 1 (`cubrid_log.c:100-104`), `CDC_INSERT` = 0 (`log_impl.h:933-941`) | matches |

A release-build run was not repeated here. The PR reports release 3/3.

## Findings (all non-blocking)

| ID | Finding | Rule | Suggested action |
|---|---|---|---|
| T1 (P3) | **Placement.** CBRD-27779 is a `Sub-task` with Planned Version `guava` and no Fix Version. The placement rule, merged 2026-11-16 in `ddc1e61bbf` before this TC was written, therefore points to `shell/_40_guava/cbrd_27779/cases/cbrd_27779.sh`, not `_37_elderberry/cbrd_23842_cdc/bug/`. Every neighbouring CDC bug TC predates the rule. Placement does not change the CI verdict. The CBRD-26939 review treated the same `_37_elderberry` placement (following `cbrd_27179`) as non-blocking. | `shell/rules/writing-rules.md` "Place and files" (rule on the Fix/Planned Version code-name directory) | Move to `_40_guava/cbrd_27779/`, or record why the CDC bug directory is kept. |
| T2 (P3) | **`hostname -I`.** [`cbrd_27779.sh:64`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a6aaa72579bfa0b1bf5ea9996787f24a1d7bb3f/shell/_37_elderberry/cbrd_23842_cdc/bug/cbrd_27779/cases/cbrd_27779.sh#L64) uses `hostip=$(hostname -I \| awk '{print $1}')`. On a dual-stack host the first address can be IPv6. The neighbours use the same pattern and pass CI, so the practical risk is low. | `writing-rules.md` "Use `localhost` …" | `hostip=localhost` (CBRD-27026 made localhost honour the port) or `127.0.0.1`. |
| T3 (non-blocking, disclosed) | **The TC passes without the fix.** It does not reach `lsa == nxio_lsa` deterministically, for two reasons. The server writes `LOG_DUMMY_HA_SERVER_STATE` about every second. `cubrid_log_finalize()` takes at least 1 s, because `cdc_pause_producer()` sleeps 1 s. So no case fails when the engine fix is reverted. The TC PR and the DESCRIPTION block say this. The discriminating scenario, reconnecting while `backupdb` holds LOG_CS, cannot go into CI yet (CBRD-28457 race, CBRD-28464 core) and is deferred to the CBRD-28457 TC. The TC still guards neighbouring behaviour. case2 catches over-acceptance of non-record LSAs and of LSAs past the end. case1 and case3 catch over-rejection, crashes, and lost or duplicated items after reconnect. The engine review covered the `at_end` branch with a gdb probe instead. | `shell/AGENTS.md` "For a bug fix, run the TC on a develop build without the engine fix…"; `test-perspectives.md` "Evidence in a verdict" | Keep as a regression guard, as the PR states. Add the discriminating case with the CBRD-28457 TC. |
| T4 (P3) | **CDC client error log left in `cases/`.** On an error return the CDC client library writes `<db>_cubridlog_<time>.err` in its working directory. In the probe runs here it appeared only in runs with client errors. case2 expects -5, so `cases/db27779_cubridlog_*.err` is likely left behind. `cleanup()` removes only `$db_name $file` ([L67-L71](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/2a6aaa72579bfa0b1bf5ea9996787f24a1d7bb3f/shell/_37_elderberry/cbrd_23842_cdc/bug/cbrd_27779/cases/cbrd_27779.sh#L67-L71)). `cbrd_27179` sweeps `${db}*.err` for this reason. | `writing-rules.md` "Create temporary files … in `cases/` … and remove them at cleanup" | Add `rm -f ${db_name}_cubridlog_*.err csql.err` to `cleanup()`. |
| T5 (P3) | **Setup steps are not checked.** `cubrid_createdb` (L58), `cubrid server start` (L62) and the setup `csql` (L82) are not checked. A failed setup always leads to NOK, so no path gives a false OK. | `test-perspectives.md` "Check that each setup step succeeded" | Optional: check and take the abort path. |
| T6 (P3) | **Minor items.** The compile-failure abort ends with bare `exit` (L79), not `exit 1`. There is a blank line 2 before the description block. `cubrid deletedb` has no `< /dev/null` (L69). `test.c` ignores the return values of the setters, and leaves `cubrid_log_finalize()` uncalled on connect and `find_lsa` failure. The PR and DESCRIPTION list rc `1` as possible, but `cubrid_log_extract` maps no-item to `CUBRID_LOG_SUCCESS` at this head (`cubrid_log.c:2193-2250`), so `0\|1\|-6` is a harmless superset. | various | Optional. |

## Cleared risks

- **The end detection in `end` mode (0.5 s) is sound.** `cdc_make_loginfo` polls an empty queue with `sleep (1)`, so any call that waits takes at least 1 s. A premature break would still return a record-start LSA.
- **The case3 count is exact.** The producer skips system-class DML. The setup INSERT(1) is before every `end` LSA. The shell steps run sequentially.
- **Cleanup runs on every path, including failures.** `finish` restores `cubrid.conf` from the `.org` backup (`change_db_section_parameter`) and stops services.
- **The client receive timeout does not race with the server's -6.**

## Coverage

The TC reviewer (sonnet) read the rulebook and checked every rule by hand (the format checker skips shell files). The reviewer also checked API and LSA correctness, determinism, and how well the TC discriminates. The coordinator ran the focused native run and checked T1 (Jira fields and the date of the placement rule), T2 (rule text) and T4 (probe directory). U3, the optional mutation build that would confirm case2 catches a dropped upper bound, was not run.
