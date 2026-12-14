# CUBRID/cubrid-testcases-private-ex#5492 delta review (CBRD-28496)

Goal: re-review the TC change pushed after vimkim's APPROVE at `b3035a70`, on the author's re-request.

Most consequential result: the new commit `b8da39e7` applies the prior review's optional P3 items F-1, F-2 and F-3:
- it rejects the `Invalid replication data log` line,
- it checks the server-stop wait,
- it keeps `log.dump` until after the verdict.

No defect was confirmed.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5492 |
| Engine PR | CUBRID/cubrid#8982 head `5897202a99cb747c0396562c57eb3431c3aa41f0` (already APPROVED) |
| Base | `3b7d9d2075b008e37e34a3e0684921d0307afdeb` (develop) |
| Head | `b8da39e734303bd9650d6c46f2b1cd44c8adc71e` |
| Merge base | `3b7d9d2075b008e37e34a3e0684921d0307afdeb` |
| Previously reviewed head | `b3035a7040468529e338498b22819596c76827cd` (APPROVED); [prior report](../code-review-pr8982-5897202/report.md) |
| Delta | `shell/_06_issues/_26_2h/cbrd_28496/cases/cbrd_28496.sh` (author commit `b8da39e7`) |
| Date | 2026-12-14 |

## Verdict

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no. A run of the revised TC at this head is still useful evidence; see U-1. CI and the TC merge gate are checked separately from this code verdict.

## What changed since the approved head

1. After `heartbeat stop`, the TC now waits for the server to stop. The check is `if ! wait_until 60 eval '! cubrid server status 2>&1 | grep -q "Server $db"'` (line 87). If the wait fails, the TC aborts with the content of `hb_stop.log`.
2. Scenario 3 now passes only if `diagdb` returns rc 0 and `repl.log` contains neither `C[]` nor `Invalid replication data log` (line 107).
3. `log.dump` is now removed only after scenario 3 (line 112). The scenario 3 NOK message includes `tail -5 log.dump`.

## Safety facts

| # | Fact | Evidence |
|---|---|---|
| SF-1 | The new check fires on an unreadable record. Engine head `5897202a` prints exactly `Invalid replication data log` (`log_manager.c:6479`) on the line that the TC's `grep -A1 "Type = LOG_REPLICATION_DATA" \| grep "^T\[RVREPL_"` captures. | Level 2–3. The coordinator replayed `git grep` at `5897202a`; it matches `log_manager.c:6479`. |
| SF-2 | The new check does not fire on a correct run. Every `LOG_REPLICATION_DATA` payload is packed in the layout that `repl_key_unpack_log` accepts. The one known rejected record, the zero-length `datayn == false` record, is `LOG_REPLICATION_STATEMENT`, which the TC's grep excludes. | Level 3 from source. The author reports debug 7/7 OK and release 7/7 OK at this head. This was not independently executed. |
| SF-3 | The TC still fails without the engine fix. The base engine never prints the new string (`git grep` rc 1 at `7ccb5bc8`). The added conjunct can only make scenario 3 fail more often. | Level 2–3 |
| SF-4 | A dump failure is reported: rc ≠ 0 leads to NOK with the end of the dump. | Level 2 |
| SF-5 | The shell logic follows the rulebook: `wait_until` with a handler, a `write_nok` message, the log kept until its check, `grep -F`. There is no `set -e` or `pipefail` in the CTP harness. | Level 3; `bash -n` and `sh -n` rc 0. `shellcheck` reports only info or style items, none in the delta. |

## Confirmed findings

None.

## Non-blocking observations

- **O-1 (cosmetic).** CTP `write_nok` echoes its argument unquoted. The asterisk line at the end of a full dump could glob-expand inside the scenario 3 NOK message. The verdict is not affected.
- **O-2.** These optional items from the prior review remain open and are not caused by this delta: F-4, F-5, Q-1.

## Unresolved questions

- **U-1.** This review did not execute the TC. Local builds were not allowed. The decisive evidence is one shell run at TC `b8da39e7` on engine `5897202a`, either focused or gha-ci. A failure there would be a self-diagnosing NOK, not a silent pass.

## Coverage and budget

- **Coverage:** see [coverage](coverage.md).
- **Reviewer:** one reviewer (Claude Sonnet, TC role), about 40 tool calls and about 6.6 minutes. Bounded mode, no hard cap, usage not measured per agent.
- **Coordinator:** replayed the engine string `git grep` at the engine head and at the base, and the TC line checks.
