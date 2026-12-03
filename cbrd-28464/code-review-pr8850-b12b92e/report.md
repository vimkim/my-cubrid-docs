# Code re-review: CUBRID/cubrid#8850 [CBRD-28464] and TC CUBRID/cubrid-testcases-private-ex#5289

Goal: re-review the engine fix and its TC since the previous review (engine `647a0db69ea0`, TC `d10870c4144c`/`88ff8138675b`). The fix keeps a connection entry until its running requests end, so a late CDC request cannot release a packet into a reused connection (`DMRBMemoryPool::restore` assert). Three checks: whether the previous notes were resolved, what changed, and whether the TC verifies the engine fix.

**Engine verdict: `no-confirmed-findings`. Recommended event: APPROVE.** Since `647a0db` the PR changed only two comments (`1b7867db6`), which resolve the previous notes N-1 and N-2. It also merged develop `09a34bf50`, which changes no file that the fix or its invariant depends on.

**TC verdict: `no-confirmed-findings` (no functional defect). It does not conform to the repo rulebook. Recommended event: COMMENT.** The two previous nits are fixed (`fc7ecc5af`). The TC reliably tells base from head, but only through hunk 4 (the `cdc_make_loginfo` early exit). It does not reach the race the issue reports (A/C 1–3), so a build with hunk 4 alone would pass it. The script also misses several rules of the shell rulebook. The most visible is placement: CBRD-28464 is a Correct Error issue, so the TC belongs under `shell/_06_issues/_26_2h/`, not under `_40_guava/`.

**Follow-up review required: no.** No material unverified risk was added. The TC items are for the author and the TC reviewers, before the final merge handoff.

## Snapshot

| Item | Engine #8850 | TC #5289 |
|---|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/8850 (author hornetmj) | https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5289 (bot, commits by hornetmj) |
| Head | `b12b92e33cd598f15b345a02ce45cf4ec34c9c4d` | `fc7ecc5af891e909fa16a88b580bb788dc69e247` |
| Base (merge base) | `09a34bf50ca317cba348ee11144a18094b6ddddf` (= PR baseRefOid) | `0c6a7c045466055d4fd4e0bc3c2024b95f32fd41` |
| Comparison | `git diff 09a34bf50ca317cba348ee11144a18094b6ddddf b12b92e33cd598f15b345a02ce45cf4ec34c9c4d` | `git diff 0c6a7c045466055d4fd4e0bc3c2024b95f32fd41 fc7ecc5af891e909fa16a88b580bb788dc69e247` |
| Patch sha256 | `520e85fb…47fcae` ([evidence/engine.patch](evidence/engine.patch)), identical to the cubrid-review-flow draft except abbreviated index hashes | `6acc3dab…77580b` ([evidence/tc.patch](evidence/tc.patch)) |
| Files | network_sr.c, connection_support.cpp, server_support.c, log_manager.c (+27/−3) | `shell/_40_guava/cbrd_28464/cases/cbrd_28464.{c,sh}` (+72) |
| Previous review | `647a0db69ea0`, [../code-review-pr8850-647a0db/report.md](../code-review-pr8850-647a0db/report.md) | `d10870c4144c` (same report, [reviewers/tc-5289.md](../code-review-pr8850-647a0db/reviewers/tc-5289.md)) |
| Remote recheck at report time (2026-12-03 KST) | unchanged | unchanged |

## Engine: what changed since 647a0db

| Commit | Change | Assessment |
|---|---|---|
| `1b7867db6` | Comment in `cdc_make_loginfo` (log_manager.c:16748-16749 at head): "The reply is best effort: a closing connection still sends…" | Resolves **N-1**. The wording now matches `css_send_data_to_client`, which refuses only `CONN_CLOSED`. Comment only ([evidence/engine-delta-647a0db-1b7867db.patch](evidence/engine-delta-647a0db-1b7867db.patch)). |
| `1b7867db6` | Comment in `css_server_task::execute` (server_support.c:2209-2212): every task that ends while closing asks for the close, because two tasks ending together can both see count 2 before either decrements | Resolves **N-2** with a correct reason. A `count == 1` test before the decrement can be lost when two tasks end at once, and `m_conn` cannot be touched after the decrement. The author's reply also names CLOSING setters that do not request a close (`xboot_notify_unregister_client`, `css_end_server_request`). For them the per-task request is what drives the close. The extra retry chains still end when the context is removed (previous report). Comment only. |
| `b12b92e33` | Merge develop `09a34bf50` (55 commits from `26c69b7c6`) | No conflict. None of connection_worker.cpp, server_support.c, network_sr.c, connection_support.cpp, connection_sr.c or connection_defs.h changed in that range. CBRD-28270 (`fc874e82a`) changes only *which* connection the coordinator places or moves (`placement.cpp`). The migration message path is unchanged, and its own description says the move "holds the `cmutex`, as before". The log_manager.c changes (deferred restart checkpoint, bestspace feedback in rollback) do not touch `cdc_make_loginfo`. The thread_entry changes (CBRD-28191, resume-status classification) do not touch `conn_entry` or `working_task_count`. Evidence: [evidence/develop-merge-impact.txt](evidence/develop-merge-impact.txt). L2. |

The PR's code (all four hunks) is byte-identical to the code reviewed at `647a0db` (`git diff 647a0db 1b7867db6` touches comments only). The safety facts of the previous report therefore still hold for this head. They are not re-derived here:

- A connection is freed only when its working-task count is 0 (except during shutdown).
- The close is requested before the decrement, and `m_conn` is not touched after it.
- The assert cannot fire while increments and decrements pair up.
- The early return in `cdc_make_loginfo` changes no CDC state and holds no lock.

Remaining from the previous review, unchanged and non-blocking: N-3 (client sees `CUBRID_LOG_FAILED_EXTRACT` for -4), N-4 (pre-existing takeover close never sets CLOSING, tracked in local draft `CBRD-28570`), R-1 (CDC waits that the new check does not cover hold the connection slot; source-level, optional).

## TC #5289

### Previous nits: resolved

[evidence/tc-delta-d10870c-fc7ecc5.patch](evidence/tc-delta-d10870c-fc7ecc5.patch)

- T-1: each kill round now checks that the `CODE = -4,` count grew. Missing rounds are collected and reported in one NOK (cbrd_28464.sh:24-41).
- T-2: `cubrid_log_clear_log_item (l)` replaces `(NULL)` (cbrd_28464.c:16).

### Does the TC verify the engine fix?

Only the early-exit part (hunk 4). Not the race the issue reports.

| Hunk | What a build without it does in this TC | Caught? |
|---|---|---|
| 4: `cdc_make_loginfo` stops when `conn_entry->status != CONN_OPEN` | The extraction keeps waiting until the 300 s extraction timeout, so no `-4` appears within the 6 s window | **Yes**. Author: base `26c69b7c6` debug NOK in rounds 1 2 3; head OK 2 on debug, release, and optdebug |
| 1–3: close waits on `working_task_count`; close request before the decrement; assert | With hunk 4 alone, the kill makes the close free the entry at once. `css_free_conn` → `css_shutdown_conn` sets `CONN_CLOSED` (connection_sr.c:375-377 at head). The waiting task sees `!= CONN_OPEN` at its next 1 s poll, logs -4 and ends. The next client connects 6 s later, after the task ended. So the entry is reused (LIFO free list: `css_dealloc_conn` pushes and `css_make_conn` pops `css_Free_conn_anchor`) only after the old request is gone. No late release into a reused pool, no negative count | **No** (L3 source argument, [evidence/tc-race-coverage-source.txt](evidence/tc-race-coverage-source.txt); not executed) |

The issue's acceptance criteria are: 1 close only after running requests end, 2 count never negative on a reused connection, 3 the repro script 3× on debug with no core, 4 no CDC regression. A/C 1–3 are verified only by the author's local runs of the CBRD-27779 repro script (base core 3/4, head 0/3) and gdb dprintf. That script is a Jira attachment and is not in either TC repository (`git grep 27779` at the TC head finds no TC). So after merge, nothing in CI reaches the reported race. The rulebook asks for this to be stated: "Cover every scenario and acceptance criterion of the issue, and write in the TC PR why you leave any of them out" (shell/rules/test-perspectives.md). The PR body does not say it.

A possible extension, not verified: start the next client right after the kill, with no 6 s gap. Then a build without hunks 1–3 would reuse the freed entry while the old request still polls. The old task would see `CONN_OPEN` again, miss its -4 for that round, and keep waiting, so the per-round check would turn NOK. With the full fix, the old entry is held until the task ends, and the new client gets another entry. The outcome is timing-dependent (the 1 s poll against the reconnect time), and the interaction with CDC session takeover (N-4) was not traced, so treat this as a suggestion only.

### Rulebook conformance (shell/AGENTS.md and shell/rules/* at TC head)

The previous review compared the TC with neighboring CDC TCs. The rulebook itself says it overrides neighboring TCs. Checked against the rulebook files at `fc7ecc5`:

| ID | Rule | TC at fc7ecc5 | Needed |
|---|---|---|---|
| TR-1 | Place a Correct Error issue's TC under `_06_issues/_<yy>_<1\|2>h/` for the half-year it is written, even when the issue names a version (writing-rules "Place and files") | CBRD-28464 Type = **Correct Error** (Jira); TC is at `shell/_40_guava/cbrd_28464/` | `git mv` to `shell/_06_issues/_26_2h/cbrd_28464/` |
| TR-2 | Line 1 `#!/bin/bash`, line 2 a description block `:<<'DESCRIPTION'` (writing-rules "Script") | `#!/bin/sh` and `#` comments (lines 1-6) | Change the shebang; move the comment into the block |
| TR-3 | Use `localhost`/`127.0.0.1`, not `hostname -I` (first address can be IPv6) (writing-rules "Environment") | line 18 `hostname -I \| awk '{print $1}'` | `hostip=127.0.0.1` (if libcubridlog accepts it; most likely) |
| TR-4 | Wait for a state with `wait_until`; a fixed `sleep` only when time itself is the condition, with a reason comment. Judge by states, not elapsed time (writing-rules "Waiting and processes", test-perspectives) | line 19 `sleep 1` after server start; line 28 `sleep 8`; line 30 `sleep 6` then a one-shot count. The verdict is effectively "within 6 s" | e.g. `wait_until 60 eval '[ "$(cat …err \| grep -c "CODE = -4,")" -gt "$prev" ]' \|\| miss="$miss $r"`. Base waits 300 s, so a 60 s limit still discriminates, and a slow CI pod no longer makes it flaky. Comment the pacing `sleep 8` |
| TR-5 | Cover each A/C or say in the TC PR why not (test-perspectives "Scenarios to cover") | A/C 1–3 not covered, not stated | One line in the TC PR body (see above) |
| TR-6 | Before merge, replace the default `Draft: TC changes for PR` title (shell/AGENTS.md, "The PR") | Title `[CBRD-28464] Draft: TC changes for PR CUBRID/cubrid#8850` | Rename before the merge handoff |
| TR-7 (minor) | Check setup steps (abort path); `/dev/null` stdin for `deletedb`; `wait $pid` after killing a background job | `cubrid_createdb`/`server start` unchecked (lines 12, 17); line 52 `cubrid deletedb $db`; no `wait $pid` after line 29 | Optional polish |

`kill -9 $pid` is equivalent to CTP's `xkill_pid` (`kill -9 $@`, CTP init.sh:1161), so it is not listed. The commit prefix `Add shell testcase for …` applies only to future commits. Pushed history is not rewritten.

## CI at engine head (commit statuses, [evidence/gh-pr-checks.txt](evidence/gh-pr-checks.txt))

- Pass: gha-ci build (debug, release), test_medium, test_sql, test_sql_by_cci; cppcheck, code-style, pr-style, license, memory-monitor-check.
- `gha-ci: test_shell` fail (run 47001853967): 2 TCs, both unrelated to the PR ([evidence/tc-health-pr8850.txt](evidence/tc-health-pr8850.txt), `cubrid-tc-health pr 8850`):
  - `cbrd_27139`: untriaged repeated failure, 116F/0P across 57 PRs in 14 days.
  - `cbrd_28270`: known blocker, 49F/11P.
  - The PR's own `cbrd_28464` passed (PR body).
- `Check TC PRs` fail: TC Merge Gate, expected while the TC PRs are open. It clears only at the final merge handoff.

## Coverage, checks, dropped candidates

See [coverage.md](coverage.md). All 4 engine paths and 2 TC paths have a disposition.

| Check | Result | Artifact |
|---|---|---|
| Delta diff engine 647a0db..1b7867db6, patch identity at head | comments only; patch identical to the draft | [evidence/engine-delta-647a0db-1b7867db.patch](evidence/engine-delta-647a0db-1b7867db.patch), [evidence/engine.patch](evidence/engine.patch) |
| Develop-merge impact on the fix's files and invariant | none (L2) | [evidence/develop-merge-impact.txt](evidence/develop-merge-impact.txt) |
| TC delta, rulebook read at TC head, Jira type | 2 nits fixed; TR-1..TR-7 | [evidence/tc-delta-d10870c-fc7ecc5.patch](evidence/tc-delta-d10870c-fc7ecc5.patch) |
| TC race coverage (hunk-4-only build) | not caught (L3, source) | [evidence/tc-race-coverage-source.txt](evidence/tc-race-coverage-source.txt) |
| Failing CI TCs | both pre-existing | [evidence/tc-health-pr8850.txt](evidence/tc-health-pr8850.txt) |
| Local build, TC run, hunk-4-only variant run | not run (shared slot; heavy). Cheapest decisive check if wanted: build head minus hunks 1–3, run `cbrd_28464` (expect OK = TC blind to the race) | — |

Dropped or disproven: "CBRD-28270 rebalancing can move a connection whose close is pending, changing the close rule". Disproven: the migration mechanics did not change, the move under `cmutex` predates the merge, and only the selection policy changed. `kill -9` vs `xkill_pid`: equivalent.

## Budget

Bounded mode, no hard cap. Coordinator only: 0 specialist agents. The engine delta is comment-only, and the manager asked to avoid fan-out on the shared slot. About 45 tool calls, no builds or test runs. Usage telemetry unavailable, so measured usage is unknown.
