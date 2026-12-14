# Reviewer report: private-ex#5662 delta (aeb7b7f2 -> a6124335, CBRD-28695 TC)

## Pinned identity

- Repo and PR: CUBRID/cubrid-testcases-private-ex #5662, TC for engine CUBRID/cubrid#9107 (head c8ace6340e46e4a1de561d2c6f7ca3cfc6b55d8e, already approved).
- Merge-base: 455686a718283d1b05748d493cc3aaf534e4a8ee.
- Previously reviewed head: aeb7b7f25e0bc06811103054643d4636f8d430ed.
- New head: a61243357adf139781acd2a9691630fec272cc3d. Its parent is aeb7b7f2.
- `git log 455686a7..a6124335` shows 5 commits. The only one after aeb7b7f2 is a61243357a.
- Delta `git diff aeb7b7f2 a6124335`: 1 file, `shell/_06_issues/_26_2h/cbrd_28695/cases/cbrd_28695.sh`, +11/-4.
- `git diff 455686a7 a6124335 | sha256sum` is `ca58708b0bde471d961d8095f202b809e2b24dd030f6dbbde7da5e29d31615da`. This equals `sha256sum` of the run's `diff.patch`, so the run snapshot matches the git objects.
- Full TC file: still the single file in `cases/` (`git ls-tree a6124335 .../cases/`, blob 3656d614fa).

## Inspected paths and commands

- Run dir: `manifest.md`, `diff.patch`, `old-reviewed.patch`, `interdiff.txt`, `delta-author-commits.patch`, `files.txt`.
- Method contract: `reviewers.md` ("Shared investigation method", "Candidate finding record").
- Rules: `git show 455686a7:shell/rules/writing-rules.md`. Relevant rules: command substitution into a variable before `[ ]`; abort path; verdicts on every path; `rm -f` of created files after the last check; `rm -rf $db; mkdir $db` before createdb; stop, deletedb, rm, `finish` order.
- Prior report `/home/vimkim/gh/my-cubrid-docs/cbrd-28695/pr-9107-review.md`. The delta targets its notes T1 (createdb rc), T2 (command substitution in `[ ]`), T3 (broad `rm -f *.log *.sql`, stale appended `.sql`) and T5 (`grep assert` in the NOK message).
- Full new script via `git show a6124335:<path>`, plus the old one. Scratch copies are in `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-my-cubrid/fdb1a758-30f7-47e7-9cd3-ffb5086abb1b/scratchpad/r5662/` (`new.sh`, `old.sh`, `bashn.txt`).
- Commands run:
  - `bash -n new.sh`: rc 0.
  - `sh -n new.sh`: rc 0.
  - `shellcheck -s bash new.sh`: only info/warning items on lines the delta did not touch (`cd $db`, `. $init_path/init.sh`, `-v c=$2`). One SC2086 on `$CUBRID` unquoted in the new `tail` line, which is harmless.
  - `grep -n '>>' new.sh`: exactly 4 appends, all to `create.sql` and `drop.sql`.
  - Check for CR, trailing blanks and the final newline: clean.
- CTP, local checkout `/home/vimkim/CTP/shell/init_path`:
  - `init.sh`: `cubrid_createdb` (l.1614), `xkill_pid`, `write_ok`/`write_nok` (l.584-625), `init` (l.693-), `finish` (l.1684).
  - `cubrid` wrapper and `shell_utils.sh` `do_check_more_errors`.
  - This checkout has no `wait_until`; that line is unchanged by the delta.
- Engine source at c8ace634: `src/executables/util_sa.c` `createdb` (returns `EXIT_SUCCESS` or `EXIT_FAILURE`), `util_service.c` (`process_admin` -> `proc_execute*`, `WEXITSTATUS`), `error_manager.c` err-log format.
- Engine diff `76748341..c8ace634`: `log_manager.c`, `log_recovery.c` and `AGENTS.md`. This is the same change set the prior report covered.
- Sibling TCs at 455686a7: many check `cubrid_createdb ... || abort` (for example `cbrd_26859`, `cbrd_27101`, `cbrd_27287`, `cbrd_27481`), and `_26_1h` TCs use `createdb_rc=$?`.

## Delta summary, safety facts (evidence level), candidate findings, cleared risks, unresolved questions

### Delta summary (6 hunks)

1. `cleanup`: `rm -f *.log *.sql checkdb.out csql.err csql.access` becomes the explicit list `createdb.log create.log drop.log recreate.log start*.log stop.log create.sql drop.sql checkdb.out csql.err csql.access`.
2. `server_runs`: the command substitution goes into `local one` before `[ "$one" = "1" ]`.
3. After `cubrid_createdb`: `createdb_rc=$?`, then `cd ..`, then `[ $createdb_rc -eq 0 ] || abort "createdb failed: $(tail -3 createdb.log ...)"`.
4. New `rm -f create.sql drop.sql` before the generation loop.
5. NOK message of the commit check: `grep -h -m1 -i assert <err>` becomes `tail -q -n 3 <err> | tr '\n' ' '`.
6. `srv_count=$(echo $srv_pid | wc -w)` goes into a variable before `[ "$srv_count" -eq 1 ]`.

The delta touches no line of the scenario or of the detection logic: DROP transaction, leaf-count premise, `server_runs` after the commit, `kill -9`, restart, 0 rows and 0 keys, checkdb, recreate 400.

### Safety facts

**F1. The createdb check is correct and aborts properly (level 3, source path).**
- `cubrid_createdb` (`init.sh:1614`) runs `parse_build_version` and then the `if/else` that ends in `cubrid createdb ...`. The function returns that command's status.
- The wrapper `shell/init_path/cubrid` falls through to `cubrid "$@"` for createdb, so the status is not masked.
- `process_admin` returns `WEXITSTATUS` of `cub_admin`.
- `createdb()` in `util_sa.c` returns `EXIT_FAILURE` on every error path and `EXIT_SUCCESS` only at the end. It has no "rc != 0 but database usable" path: `db_init` failure, timezone checksum, catalog compile and statistics failures all `goto error_exit`.
- The rc is captured on the line right after the redirected call. `cd ..` comes after the capture and before the check, so `abort` -> `cleanup` runs `rm -rf $db` with cwd = `cases/` (as the old script had it).
- `abort` evaluates its argument first (`tail -3 createdb.log` while the file still exists), then does `write_nok "$1"`, `cleanup` (server stop, deletedb, `rm`, `finish`) and `exit 1`. That is the abort-path shape the rules require.
- `[ $createdb_rc -eq 0 ]` is unquoted, but `$?` is always a number.
- Sibling TCs already check createdb rc with `|| abort` and pass in CI, which supports rc 0 on success in the CI environment.
- Cleanup after a failed createdb: `cubrid server stop` and `cubrid deletedb $db` hit a missing or partial database. This prints an error and does no harm. If a stale registry entry caused the failure, `deletedb` clears it for the next run.
- Before the delta, a createdb failure showed up later as "server start failed". Now it fails earlier with a clearer message. The result is a NOK either way, so no new vacuous pass.

**F2. The `rm -f create.sql drop.sql` before the loop covers exactly the appended files (level 2, source).**
- The only `>>` in the script are `create.sql` (loop) and `drop.sql` (loop, `show index capacity`, `commit`). Every other output file uses a truncating `>` (createdb.log, start*.log, create.log, drop.log, stop.log, checkdb.out, recreate.log).
- The files are removed before the first append, so a stale `create.sql` or `drop.sql` from a killed run cannot add serials or `drop` lines.
- The removal sits after `server start` and before generation. Any earlier abort already goes through `cleanup`, which removes both files.
- It deletes no file the TC needs: the PR commits only `cbrd_28695.sh`, so the `cases/` dir holds no committed `.sql`.
- Closes T3's stale-append hazard.

**F3. The narrowed cleanup removes everything the TC creates and nothing it did not create (level 2).**
- Redirect targets in `cases/`:
  - `createdb.log` is listed.
  - `start.log`, `start2.log`, `start3.log` and `start4.log` fall under `start*.log`.
  - `create.log`, `drop.log`, `stop.log` and `recreate.log` are listed.
  - `checkdb.out` is listed.
  - `create.sql` and `drop.sql` are listed.
  - `csql.err` and `csql.access` are retained from the old list.
  - `$db/` goes with `rm -rf $db`.
- CTP-owned files in cwd are not touched: the `.result` file (created by `init test`, never matched by the old globs either), and `cubrid_failure_*.txt` (self-removed by the wrapper).
- `finish` removes `./lob`, `userver.err.*` and similar files. Those are separate from the TC list.
- The TC runs one `cleanup` after the last check, and no check reads a log after that point. `rm -f` is used, so missing files give no error.
- The narrower list can only leave behind a file that the TC did not create by redirect. I found none in the script or in the CTP code I read (`init`, `finish`, `do_check_more_errors`). That would be untracked noise in a developer checkout at worst, not a verdict effect.
- The old broad glob could never have hit committed files in this directory. The change is hygiene, as T3 asked.

**F4. The TC still detects the missing engine fix (level 3 for unchanged logic, plus level 2 for the fix mapping).**
- None of the changed lines sits on a detection path. Hunks 1, 3 and 4 are setup and cleanup. Hunk 5 only affects the NOK message text. Hunks 2 and 6 are rule-driven refactors with the same semantics: `server_runs` is still "csql `select 1` returned 1", and `srv_count` is still `wc -w` of the pgrep result. In `server_runs`, `local one` is a separate statement, so `one=$(...)` keeps its own status, and the function's rc comes from `[`.
- Engine #9107 (`log_execute_run_postpone` now sets `rcv.pgptr = NULL` for `RCV_IS_LOGICAL_RUN_POSTPONE_MANUAL`; two debug-only assert relaxations) is what the TC exercises. Unfixed debug: the commit aborts the server, so `server_runs` is false. Unfixed release: keys of dropped serials stay, which `index_stat` reports as 129 and `checkdb` as -1180. The prior report's detection matrix is unchanged.
- The previous CI pass (run 48611964908) was for aeb7b7f2. I did not re-collect CI for a6124335.

**F5. Rules compliance (level 2).**
- Abort path is `write_nok`, `cleanup` (which calls `finish`), `exit 1`.
- No `exit` at the normal end: the script ends with `cleanup`.
- Every path writes a verdict.
- Command substitutions are put into variables before `[ ]` (`one`, `srv_count`, `rows`, `leaves`).
- `rm -f` after the last check.
- `rm -rf $db; mkdir $db` before createdb.
- Stop, deletedb, rm, `finish` order in `cleanup`.
- `change_db_parameter` still used for `auto_restart_server`.
- Temp files stay in `cases/`.
- `local` is bash and POSIX-mode safe.
- `bash -n` and `sh -n` pass.

**F6. The NOK-message change is safe (level 2).**
- `init` runs `rm -rf $CUBRID/log/*` (`init.sh:727`) and `rm $CUBRID/log/server/*.err` (l.760). The `${db}_2*.err` glob therefore only sees this run's server error log, so stale logs cannot pollute the message.
- When nothing matches, `2>/dev/null` hides the tail error and the message is empty after the semicolon. The verdict is unaffected.

### Candidate findings

**None at P0–P3.** The delta does not introduce a defect.

Observations that are not defects, no action required:
- O1 (cosmetic): CTP `write_nok` does `echo "$case_name-$case_no : NOK" $1 >> ...` with `$1` unquoted (`init.sh:621-622`). Server err lines have the form `Time: ... - FATAL ERROR *** file ..., line N ...` (`error_manager.c:266`). So a bare `***` word in the new tail message can glob-expand to the file names of `cases/` in the `.result` line. This only changes the text of a NOK that has already failed. The old `grep -m1 assert` line had the same exposure. No verdict effect.
- O2 (style): `[ "$srv_count" -eq 1 ]` and `[ $createdb_rc -eq 0 ]` have no `${x:-0}` default. Both values are always numeric, so there is no practical risk.

### Cleared risks and rejected hypotheses

- Stale append false result: rejected (F2).
- createdb rc non-zero while the database is usable, which would newly fail the TC in CI: rejected by the `util_sa.c` source and by sibling TCs that gate on the same rc.
- Abort path running in the wrong directory (`rm -rf $db` relative to `$db`): rejected, because `cd ..` precedes the check.
- The abort message losing `createdb.log` because cleanup removed it first: rejected, because the argument is expanded before `abort` runs cleanup.
- Narrowed cleanup deleting a committed or CTP file: rejected (F3).
- Narrowed cleanup leaving a TC-created file: not found (F3, limit below).
- The scenario or the `kill -9` recovery path changed: rejected, those lines are untouched.
- `server_runs` semantic drift from `local`: rejected.

### Unresolved questions

- None that block approval.
- The delta was not executed. I did not run the TC or CUBRID, per the contract. Evidence stays at level 2 for source-based facts and level 3 for the createdb and rm paths. The only executed checks are syntax checks (`bash -n`, `sh -n`, shellcheck).
- The explicit cleanup list was derived from the script's redirects, from the CTP code I read, and from the previous run's evidence that the TC only creates its own files. It was not confirmed by a post-run `ls` of `cases/`. A residual file would be untracked noise only. The cheapest check is one run of the TC in a scratch checkout followed by `git status --short`.
- Not re-collected: CI for a6124335 (the prior pass is for aeb7b7f2).

## Recommended verdict

**APPROVE (delta clean).** The delta is limited to hygiene, diagnostics and rule conformance. It closes T1, T2, T3 and T5 of the earlier report. It does not change what the TC detects, and it adds no vacuous-pass path. No material unverified risk blocks APPROVE. The residual items are cosmetic O1 and O2, plus the optional `git status` check after one run. The earlier verdict "TC still fails without the engine fix" carries over unchanged.

## Budget status

- About 12 minutes of the 15-minute target.
- Coverage: complete for the assigned checks (createdb check, files appended and removed, narrowed cleanup, rules, detection).
- No builds, no TC or CUBRID execution, no worktree, no repo edits, no GitHub posts, no agents spawned. Scratch files are only under the session scratchpad.
