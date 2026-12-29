# TC re-review: CUBRID/cubrid-testcases-private-ex#5289 [CBRD-28464]

Goal: decide whether the shell TC `cbrd_28464`, as rewritten since the last review (`fb5b5cc4b014`), still detects the missing engine fix, passes reliably with the fix, and follows the shell rulebook.

**Verdict: `no-confirmed-findings` (`blocking_count: 0`; P0 0, P1 0, P2 0, P3 0; two non-blocking notes).**
**Follow-up review required: `no`.**
**Formal GitHub review event: `APPROVE`.**

Principal result: with the engine fix the unmodified TC passed 3 of 3 local debug runs. Without it, verdict 1 was NOK for all three rounds. Two more runs with an added log listing also passed.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5289 (`tc/pr-8850`, OPEN) |
| Base = merge base | `7256a6b198b8cfc70b6e16358cd3422d652fcbba` |
| Head | `d4bdf9a297a85271745dacc3ca37ff93df009b59` |
| Comparison | `git diff 7256a6b198b8cfc70b6e16358cd3422d652fcbba d4bdf9a297a85271745dacc3ca37ff93df009b59` |
| Patch SHA-256 | `b9924b7c348b34d1f30dee11f0bfd931472fdc21d2567b17255bb2ebfa348c4c` |
| Changed files | `shell/_06_issues/_26_2h/cbrd_28464/cases/cbrd_28464.c` (+27), `cbrd_28464.sh` (+56) |
| Engine with the fix | CUBRID/cubrid#8850 head `9af9ffc56ec0365f0fbd57068d8145f0cedb4345`, `debug_gcc` |
| Engine without the fix | its merge base `6626f31b3b8274c32683bea81dfa16171020b65b`, `debug_gcc` |
| Analysis date | 2026-12-29 (Asia/Seoul) |

## What changed since the last review

1. The client ends itself with `SIGALRM` 0.5 s after each extraction request. Before, the script ran `kill -9` 3 s after `ready`.
2. The client exits when `cubrid_log_extract ()` returns a negative code, so it no longer loops on a dead server.
3. The client accepts `CUBRID_LOG_SUCCESS_WITH_ADJUSTED_LSA` from `cubrid_log_find_lsa ()`.
4. The script requires exit status 142 (128 + `SIGALRM`) in every round, and caps the client at 60 s with `timeout -s KILL`.

## Confirmed findings

None.

## Non-blocking notes

- **N-1, PR title.** `shell/AGENTS.md` ("The PR") asks for `[CBRD-28464] Add testcase for ...`. The title is `[CBRD-28464] Add a shell TC for ...`, and the bot uses the PR title as the squash commit title.
- **N-2, doubled count in the NOK message.** `$CUBRID/log/server/${db}_*.err` also matches `${db}_latest.err`, a symlink to the same log, so every `-4` line counts twice (`prev` went 0, 2, 4, 6). The verdict only asks whether the count grew, so it is unaffected. Only `(total N)` in the NOK message is doubled.

## Safety facts

| Fact | Evidence | Level |
|---|---|---|
| The 0.5 s death falls inside a server wait. `cdc_make_loginfo` sleeps 1 s while the queue is empty and checks the connection state before it looks at the queue again. | Engine `src/transaction/log_manager.c:19661-19687` at `9af9ffc56ec0`; exit status 142 in all rounds of the three unmodified with-fix runs | 5 |
| Verdict 1 observes the fix itself. | Two probe runs: exactly one `CODE = -4` per round, three per run, each logged from `log_manager.c` line 19685, the line the engine PR adds | 5 |
| One round cannot satisfy the next. | One real line per round; the doubling comes from the symlink and is re-read into `prev` after each wait | 5 |
| The TC fails without the fix. | Run at `6626f31b3b82`: `NOK kill rounds without an interrupted extraction: 1(...) 2(...) 3(...) (total 0)`; each round waited the full 60 s | 5 |
| A client that fails early cannot pass. | A return code other than 142 adds the round to `miss` (script lines 31-34) | 3 |

## Verification

All runs used native `cubrid-testkit` (shell family, contained, one slot, `scenario_disk=on`), CTP `3c2e99197967`.

| Check | Result |
|---|---|
| Engine with the fix, unmodified TC, 3 runs in parallel | OK 2/2 in each run, about 60 s each including runner setup |
| Engine without the fix, unmodified TC, 1 run | Verdict 1 NOK (rounds 1 2 3), verdict 2 OK, 243 s |
| Engine with the fix, TC plus a log listing before cleanup, 2 runs | OK 2/2 in each run; used only to explain the doubled count |
| `cubrid-tc-rules-check` against `origin/develop` | PASS, 0 errors, 7 warnings (commit subject form in pushed history) |
| CI history (`cubrid-tcc`) | The TC passed in all four indexed `test_shell` runs of #8850. Three of them used earlier versions of the TC; the latest is run 52250002242 |

The host was heavily loaded during this work (load average 646.34, 625.44, 560.99 on 80 CPUs right after the first four runs). The first four attempts stopped in preflight because the new worktrees had no initialized runtime. No test ran in them, and they are not counted.

## Limits

- **Reported race not covered.** The TC checks the early end of a waiting extraction (the `cdc_make_loginfo` hunk). It does not reach the `DMRBMemoryPool` assert or separate the connection-close hunks. The description block and the PR body say so and point to the CBRD-27779 script. This was accepted in earlier reviews.
- **Release build not run here.** The author's results for the current version are debug only; CI runs optdebug. The checked engine path is the same in all builds.
- **Residual timing assumption.** If the server took more than 0.5 s to notice the closed socket and a new item arrived in that window, a round could end without `-4`. This is a source argument only and did not occur in any run.

## Budget accounting

Bounded mode, no hard cap enforced. Coordinator only, no specialist agents: the change is 83 lines in one TC, and execution answered the main questions. Usage telemetry is unavailable (`measured usage: unknown`).

Coverage: [coverage.md](coverage.md). Earlier TC reviews: [647a0db](../code-review-pr8850-647a0db/reviewers/tc-5289.md), [b12b92e](../code-review-pr8850-b12b92e/report.md).
