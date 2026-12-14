# CUBRID/cubrid-testcases-private-ex#5777 review (CBRD-28142)

Goal: first review of hornetmj's rewrite of the CBRD-28142 shell TC, which makes it follow the shell writing rules. The review was requested from vimkim.

Result: the rewrite preserves behaviour. It has the same scenario, the same 8 verdicts, the same setup preconditions, and the same NOK and abort paths. It also moves the TC to the directory the rules require. No defect was confirmed.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5777 |
| Base | `b5658520dcbb0bceba61d2b034432a41b043c96f` (develop) |
| Head | `f4a8b80e307c507c6becd1b46053cbd4795f13cf` (commits `c015f5c65f`, `f4a8b80e30`) |
| Merge base | `b5658520dcbb0bceba61d2b034432a41b043c96f` |
| Change | `shell/_40_guava/cbrd_28142/cases/cbrd_28142.sh` → `shell/_06_issues/_26_2h/cbrd_28142/cases/cbrd_28142.sh` (R063, +60/-44) |
| Related | TC added in [#5126](tc5126-review.md) (`332465eaab`); engine fix CUBRID/cubrid#8721 (`ac6996ddef`) |
| Date | 2026-12-14 |

## Verdict

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no.

## Change summary

1. A `:<<'DESCRIPTION'` block now starts on line 2 and holds the issue key. The text is unchanged.
2. The TC moved to `_06_issues/_26_2h`, the directory for Correct Error TCs written in 2026 H2.
3. `cubrid createdb … en_US.utf8` became the CTP helper `cubrid_createdb`.
4. The two `for i in $(seq 1 24); do churn; check && break; sleep 10; done` loops became `wait_until -i 5 300 churn_until_removed0` and `wait_until -i 5 300 churn_until_passed`. The explicit post-checks that call `stop_here` on a timeout are unchanged.
5. A comment justifies the remaining `sleep 10`. Another explains the 64M volume.
6. `< /dev/null` was added to backupdb, restoredb and deletedb.

## Safety facts

| # | Fact | Evidence |
|---|---|---|
| S1 | The scenario and verdicts are unchanged. Every `write_ok`, `write_nok` and `stop_here` line is byte-identical apart from the stdin redirect and the createdb helper. The `-S` path still fails deterministically before the engine fix, and the `-C` path stays the timing-dependent guard the description states. | Level 3 |
| S2 | The wait semantics are preserved. Each iteration still churns, then tests, then pauses. The bound changed from 24 × 10 s to 300 s at 5 s intervals. On a timeout, execution falls through to the same `stop_here` post-check. | Level 3, plus a level-4 stub probe of the real CTP `wait_until` driving the two condition functions |
| S3 | The change adds no new false OK. An empty or invalid `syscrashes` value makes the `[ ]` test false, so the wait continues and then NOKs. | Level 3, plus the probe (`passed(empty syscrashes) rc=1`) |
| S4 | `cubrid_createdb` runs `cubrid createdb $* $CUBRID_CHARSET` as its last command, so `\|\| stop_here` still sees its exit status. The ASCII data fits in either charset. | Level 2 |
| S5 | `< /dev/null` turns a would-be prompt into an immediate NOK instead of a hang until the TC timeout. | Level 2 |
| S6 | The worst-case runtime is about 730 s, within the 1200 s pod limit. A normal run takes 253 s. | Level 3, estimated |
| S7 | Cleanup still removes everything the TC creates. | Level 2 |

The coordinator replayed the rename status and the key lines at head: description block, `cubrid_createdb`, `wait_until` calls, `< /dev/null`.

## Confirmed findings

None.

## Non-blocking note (P3)

- **R5777-1.** The new `churn_until_passed` uses `[ "$(syscrashes)" -gt "$1" ] 2>/dev/null` (line 99), and line 213 has the same pattern. The writing rules ask to put a command substitution into a variable and test it with a default value, for example `sc=$(syscrashes); [ "${sc:--1}" -gt "$1" ]`. Verdicts are not affected: the error path only waits or NOKs.

## Limitations

- The TC was not executed, because local builds were not allowed. The author reports 4 runs on debug build `9e89f9699`, each with 8 OK.
- The Jira issue type (Correct Error) that decides the new placement was taken from the PR body.

## Coverage and budget

- One reviewer: Claude Opus, TC role, about 22 tool calls, about 3.3 minutes. Its report is in [tc-pr-5777-review-reviewer.md](tc5777-review-reviewer.md).
- Bounded mode, no hard cap.
