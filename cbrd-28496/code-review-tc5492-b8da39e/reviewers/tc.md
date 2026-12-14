# Reviewer report: private-ex#5492 delta

Model: sonnet (Claude Code in-process subagent). Read-only, no execution of CUBRID or the TC, no builds, no worktrees, no repo edits, no posts, no spawned agents. The coordinator saves this text verbatim.

## Pinned identity

- Repo: CUBRID/cubrid-testcases-private-ex PR #5492 (CBRD-28496), objects read from `/home/vimkim/gh/cb/develop`.
- TC base = merge-base: `3b7d9d2075b008e37e34a3e0684921d0307afdeb`.
- Previously reviewed head (vimkim APPROVED): `b3035a7040468529e338498b22819596c76827cd`.
- New head: `b8da39e734303bd9650d6c46f2b1cd44c8adc71e` (`gh pr view` read-only: `headRefOid` matches, PR OPEN, not draft, `statusCheckRollup` empty).
- Delta: one file, `shell/_06_issues/_26_2h/cbrd_28496/cases/cbrd_28496.sh`, blob `6ab2beb8a2` (matches the `index` line in `diff.patch`). Interdiff is +9/-6 in effect (117 vs 114 lines).
- Engine counterpart: CUBRID/cubrid#8982 head `5897202a99cb747c0396562c57eb3431c3aa41f0` (already approved), base `7ccb5bc8`.
- Run dir (read-only): `/home/vimkim/.local/state/cubrid-code-review/runs/private-ex-5492-b8da39e73430`.

## Inspected paths and commands (key outputs inline)

- Method contract: `/home/vimkim/.claude/skills/cubrid-code-review/references/reviewers.md`, "Shared investigation method" and "Candidate finding record".
- Run dir: `manifest.md`, `interdiff.txt`, `diff.patch`, `delta-author-commits.patch`.
  - The author commit b8da39e7 changes three things: (1) a `wait_until` result check after `heartbeat stop`, (2) an `Invalid replication data log` conjunct in scenario 3, (3) `log.dump` kept until after scenario 3, plus `tail -5 log.dump` in the scenario 3 NOK message.
- Prior published report: `/home/vimkim/gh/my-cubrid-docs/cbrd-28496/code-review-pr8982-5897202/report.md` and `reviewers/tc.md`.
  - The delta implements exactly the prior optional P3 items F-1 (Invalid line not rejected), F-2 (stop wait unchecked) and F-3 (`log.dump` removed before the verdict). F-4 to F-7 are not touched.
- Rulebook (from the base tree):
  - `git ls-tree 3b7d9d20` shows `AGENTS.md`, `CLAUDE.md`, `shell/AGENTS.md`, `shell/CLAUDE.md`.
  - `git show 3b7d9d20:shell/rules/writing-rules.md` and `shell/rules/test-perspectives.md` were read in full.
- Engine at `5897202a`: `git show 5897202a:<path>` for `src/transaction/log_manager.c`, `src/base/replication_key.c`, `src/transaction/replication.c`, `src/transaction/locator_sr.c`, `src/query/serial.c`, `src/executables/util_sa.c`, `src/executables/util_service.c`.
  - `git grep -n "Invalid replication data log" 5897202a -- src` returns only `log_manager.c:6479`.
  - Base engine: `git grep -n "Invalid replication data log" 7ccb5bc8 -- src` returns nothing (rc 1).
- CTP harness: `git show origin/develop:CTP/shell/init_path/init.sh` in `/home/vimkim/gh/ctp/cubrid-testtools` (commit 2306858d). Read `wait_until`, `write_ok`, `write_nok`, `finish`. There is no `set -e`, `set -u` or `pipefail` anywhere in `init.sh` (grep returned nothing).
- Neighbor TC `cbrd_28322.sh` at the base: same `abort_tc`, `wait_until`, `heartbeat stop` and cleanup scaffold.
- Static checks only:
  - `bash -n` rc 0 and `sh -n` rc 0 on the new blob.
  - `shellcheck` reports only info and style items (SC2086, SC2035, SC2164, SC2103, SC2016). The SC2016 hits are the required single-quoted `eval` strings. None come from the delta's logic.
  - The file is ASCII and has no trailing whitespace.
- `gh pr view 5492 --json ...` (read-only):
  - The PR body's first line is now `https://jira.cubrid.org/browse/CBRD-28496`.
  - The PR body says: "리뷰 반영(TC 커밋 b8da39e73) 뒤 고친 TC를 #8982 head로 다시 돌렸습니다: debug OK 7/7, release OK 7/7." This is an author-reported run, not ours.
  - The commits are Add (32e880c), Revise (b3035a7), Revise (b8da39e7), each with a body.
- `cubrid-tcc history cbrd_28496` (offline index): only the `b3035a704046` run on engine `5897202a99cb` (PASS). There is no observation for `b8da39e7` yet.
- No retained run artifacts exist: `/home/vimkim/tk/r8982h/.../current_runtime_logs` is gone, and no `repl.log` or `log.dump` exists anywhere under `/home/vimkim/tk` or `/home/vimkim/gh/cb`.
- Source files were copied from git objects into the session scratchpad for reading only. No repo was modified.

## Delta summary, safety facts (evidence level), candidate findings, cleared risks, unresolved questions

### Delta summary

1. `if ! wait_until 60 eval '! cubrid server status 2>&1 | grep -q "Server $db"'; then abort_tc "the server did not stop: $(cat hb_stop.log)"; fi`
2. Scenario 3 condition: `[ "$rc" -eq 0 ] && ! grep -aqF "C[]" repl.log && ! grep -aqF "Invalid replication data log" repl.log`.
3. `rm -f log.dump` moves from before the verdicts to right after scenario 3. The scenario 3 NOK message adds `; end of the dump: $(tail -5 log.dump)`.
4. The description block's scenario 3 line is updated to match.

### Safety facts

**SF-1. The new detection fires on an unreadable record (level 2 to 3, source).**
- `log_repl_data_dump` (`log_manager.c:6469-6491` at 5897202a) prints exactly `Invalid replication data log\n` when `repl_key_unpack_log` returns false.
- `log_dump_record_replication` (`log_manager.c:6963-7022`) prints `", Target log lsa = ...\n"`, then `"T[%s] "`, then calls the dumper. So the line is `T[RVREPL_<type>] Invalid replication data log`.
- The record header is printed as `...\n     Type = LOG_REPLICATION_DATA` with no newline (`log_manager.c:7660-7664`). The `, Target log lsa` text follows on the same line.
- Therefore `grep -a -A1 "Type = LOG_REPLICATION_DATA" | grep -a "^T\[RVREPL_"` captures the Invalid line, and `grep -aqF "Invalid replication data log" repl.log` matches the literal string. This is a fixed-string match, so there is no regex or quoting hazard.
- `xlog_dump` calls `fflush (out_fp)` after every record (`log_manager.c` around 7677). Earlier records survive an abort, so `tail -5 log.dump` is useful.

**SF-2. The new detection does not fire on a correct run (level 3 source plus the author's report, not independently executed).**
- All `LOG_REPLICATION_DATA` payloads come from `repl_log_insert_internal` (`replication.c:~409-700`). It always packs `[key len][class name][pad to 8][key][metadata len = 8][8-byte digest]`, plus a tail for `_db_serial`. `repl_key_unpack_log` (`replication_key.c:301-384`) accepts this layout, and the tail does not need to end the record.
- For the TC workload this covers four INSERTs, one UPDATE, one DELETE and one `_db_serial` issue UPDATE. `suppress_replication` is set for DDL, so CREATE TABLE and CREATE SERIAL add no data rows. This is not proven by execution.
- The only known source of a rejected `LOG_REPLICATION_*` record is the zero-length record with `datayn == false` (`locator_sr.c:10664`). It is written as `LOG_REPLICATION_STATEMENT`. The TC's `grep "Type = LOG_REPLICATION_DATA"` excludes that type, so the Invalid check is scoped away from it. The delta did not widen the scan to the whole `log.dump`, which is the right choice.
- Pre-#7374 logs (the prior SH-1 item) cannot occur because the TC creates a fresh database.
- Evidence: the prior coordinator run at b3035a70 gave 7/7 OK on engine 5897202a. That run proves the six checked records and rc 0, not the absence of Invalid lines. The author reports 7/7 OK on debug and release at b8da39e7 against the #8982 head. We have no execution of our own for this delta.

**SF-3. The TC still fails without the engine fix (level 2 to 3).**
- The base engine's `log_repl_data_dump` reads the class name from byte 0 and prints `C[]` for every record. The string "Invalid replication data log" does not exist in base source, so the new conjunct cannot change the old-engine outcome.
- Scenarios 1 and 2 (the six `check_record` calls) fail because no `C[dba.…]` line exists. These calls are unchanged.
- Scenario 3 fails on `C[]` or on a nonzero rc, as before. The delta only adds a conjunct to the `&&` chain, so it can only make scenario 3 fail more often, never less.
- This agrees with the author's reported NOK 7/7 on the base. We did not run it.

**SF-4. A dump failure is reported (level 2).**
- A `db_restart` failure, such as a server still holding the DB, goes through `PRINT_AND_LOG_ERR_MSG` to stderr (`util_sa.c:1841-1843`). `2>&1` puts it in `log.dump`, and `error_exit` gives a nonzero rc.
- Scenario 3 then goes NOK with rc plus `tail -5 log.dump`. The text of the failure is no longer lost, since `log.dump` is removed only after the verdict (prior F-3).

**SF-5. Shell logic (level 3).**
- `if ! wait_until 60 eval '...'; then abort_tc ...; fi` is the same form as the HA-start check on line 64 and as `cbrd_28322`.
- `wait_until` returns 1 on timeout and 0 on success (init.sh:134-150). The single-quoted `eval` re-expands `$db` on each try, and the `!` inside `eval` negates the pipeline. `cubrid server status` prints `Server <db>` only while the server runs (`util_service.c` STATUS case uses `commdb -P`). In HA the line may read `HA-Server <db>`, which the grep substring also matches. So a normal stop returns 0, and the abort fires only after more than 60 s.
- `rc=$?` is the rc of the last pipeline element (`cubrid diagdb`). There is no `set -e` or `pipefail`, so nothing else interacts. `repl.log` is always created by the redirect, so the greps never see a missing file.
- `abort_tc` follows the rulebook form: `write_nok`, cleanup, `finish`, `exit 1` (`writing-rules.md` abort-path rule).
- The `$(tail -5 log.dump)` expansion runs inside the `else` branch, before the `rm -f log.dump` that follows. The normal path removes `log.dump` explicitly, because `*.log` does not match `*.dump`.
- Rulebook compliance of the delta:
  - A `wait_until` limit with a handler.
  - A message in `write_nok`.
  - A log not removed before the check that needs it.
  - An anchored `grep -F`.
  - A quoted heredoc delimiter.
  - No new `sleep`, no `exit` at the normal end.
  - Cleanup order is unchanged.

### Candidate findings

None (no P0 to P3 defect confirmed or suspected in the delta).

### Cleared risks and rejected hypotheses

- **False NOK from the new Invalid conjunct:** rejected at source level (SF-2) and consistent with the author's reported 7/7 on both builds. Limits: no independent run, and no CI observation at b8da39e7.
- **False abort after `heartbeat stop` on a slow stop:** the limit is 60 s after `heartbeat stop` has already returned. Before the delta, a slow stop would have produced seven unexplained NOKs, since `diagdb` would fail on a busy database. The new abort path is strictly more informative and not more fragile.
- **`abort_tc` on a stop failure runs `deletedb` against a still-running server:** same pattern as the existing abort sites and `cbrd_28322`. `finish` then runs `cubrid service stop` and `pkill cub`. The path is reachable only when the stop already failed. Not a regression.
- **Stale or missing files:** `log.dump`, `repl.log` and all `*.log` files are removed on the normal path. `$db` is removed. The `*.dump` entry in `abort_tc` is dead code (the abort paths run before `diagdb`). This is the existing prior F-7 nit and not worth a finding.
- **PR metadata items F-6 and F-7 from the prior review:** both are now met (the Jira URL is on the first line of the body, and each Revise commit has a body).

### Non-blocking observations (below P3, not defects)

- **O-1 (cosmetic, evidence level 2).** CTP `write_nok` does `echo "..." $1` with `$1` unquoted (init.sh ~662-690). A full dump ends with a line of 54 asterisks (`log_manager.c` "FINISH DUMPING LOG_RECORDS" and the `****` line), which `tail -5` will include. Those asterisks glob-expand to the file names in `cases/` in the NOK message of scenario 3. This is not a verdict problem. The rc, `repl.log` content and Invalid line remain readable. A fix would be a harness change or `tr -d '*'`, not needed.
- **O-2.** Prior optional P3 items still open, none caused by the delta: F-4 (setup checked only through the last `NEXT` row), F-5 (interactive piped prompts; `diagdb -- $db 1 -1 -1 -1 < /dev/null` is the non-interactive form), Q-1 (description says "partition `cp__p__p1`" but the check accepts `p[01]`).
- **O-3.** `log_dump: Incomplete log_record.. Quit` (`log_manager.c` around 7665) is not detected by scenario 3 and does not change rc. A truncated dump still fails the six exact-record checks. Not in scope.

### Unresolved questions

- U-1. No independent execution of the revised TC. The decisive check is one focused shell run at TC b8da39e7 on engine 5897202a (for example, `cubrid-test-shell-run`) that prints `grep -c "Invalid replication data log" log.dump` and `repl.log`. It would turn SF-2 from level 3 into level 4/5 for this delta. A gha-ci run on the engine PR at the new TC head would also settle it (`cubrid-tcc` currently has an observation only for `b3035a704046`). The same run would confirm that the revised TC fails on base engine 7ccb5bc8, which we also did not run.

## Recommended verdict

**no-confirmed-findings.**

- The delta only adds failure conditions to scenario 3 and a guarded abort. Its matched strings (`Invalid replication data log`, rc, the stop-wait return) agree exactly with what engine 5897202a prints. The old-engine NOK result is unchanged, because the new string is absent from the base engine.
- No material unverified risk blocks APPROVE. The one open fact, "no correct-run `LOG_REPLICATION_DATA` record prints Invalid", has a level 3 source argument and an author-reported 7/7 OK on debug and release at this head. If it were wrong, the result would be a loud, self-diagnosing NOK in CI (the message now shows `repl.log`), not a silent pass or a hidden regression.
- As in the previous review, CI results and the TC merge gate at b8da39e7 are separate from this code verdict. The coordinator should confirm the CI run at the new head before merge.

## Budget status

- Within the ~20 minute target and finite scope (the delta plus the engine output strings it matches).
- No subagents, no builds, no runs, no worktrees.
- Read-only commands only: git object reads, `gh pr view`, `cubrid-tcc find` and `history`, `bash -n`, `sh -n` and `shellcheck` on a scratch copy.
- Coverage: complete for the delta at evidence level 2 to 3. No level 4 or 5 evidence was obtained, because execution was out of scope (U-1).
