# Reviewer report — TC (cubrid-testcases-private-ex#5492)

Model: sonnet (Claude Code in-process subagent). Saved verbatim by the coordinator from the agent's final text.
Usage reported by harness: 193097 subagent tokens, 66 tool uses, 534369 ms.

---

# Testcase review: CUBRID/cubrid-testcases-private-ex#5492 (engine PR CUBRID/cubrid#8982, CBRD-28496)

**Result:** no P0, P1 or P2 findings. The TC placement, structure and logic follow the rulebook. The diagdb prompt answers and the expected record lines match the engine code at 5897202a99cb. By code reasoning, the TC fails on the old dump and passes with the fix. The TC passed in engine CI at the pinned TC revision. I found seven P3 items, all hardening or metadata.

## Pinned identity
- TC checkout: `/home/vimkim/gh/cb/CBRD-28496-pr-5492`.
- `git rev-parse HEAD` returns `b3035a7040468529e338498b22819596c76827cd`, the PR head (`headRefName` `tc/pr-8982`, base `develop`).
- The worktree is clean and the merge-base is `3b7d9d2075b008e37e34a3e0684921d0307afdeb`.
- `gh-pr-info` found PR #5492, OPEN, not draft.
- The only new file is `shell/_06_issues/_26_2h/cbrd_28496/cases/cbrd_28496.sh` (+114, mode 100644 like neighbor cbrd_28322). `bash -n` and `sh -n` pass, and the file is ASCII with no trailing whitespace.
- Engine checkout `/home/vimkim/gh/cb/CBRD-28496` is at `5897202a99cb747c0396562c57eb3431c3aa41f0`.

## Inspected paths
- **Rulebook:** `AGENTS.md`, `CLAUDE.md`, `shell/AGENTS.md`, `shell/CLAUDE.md`, `shell/rules/writing-rules.md`, `shell/rules/test-perspectives.md`.
- **TC and PR material:** the TC file, `tc.diff.patch`, `brief.md`, and the PR body and commits (read-only `gh pr view`).
- **Neighbor TCs:** `shell/_06_issues/_26_2h/cbrd_28322/cases/cbrd_28322.sh` (near-identical single-node HA scaffold) and `shell/_06_issues/_23_1h/cbrd_24751/cases/cbrd_24751.sh`. cbrd_27494 is not under `shell/_06_issues` at this checkout (it is under `_25_unstable`), so I did not read it.
- **CTP:** `/home/vimkim/CTP/shell/init_path/init.sh`, `shell_utils.sh`, the `cubrid` wrapper, and `origin/develop` of `/home/vimkim/gh/ctp/cubrid-testtools`.
- **Engine:** `src/transaction/log_manager.c`, `src/base/replication_key.c`, `src/transaction/replication.c`, `src/query/serial.c`, `src/executables/util_sa.c`, `src/executables/util_cs.c`, `src/executables/util_service.c`, `src/compat/db_value_printer.cpp`, and `msg/en_US.utf8/utils.msg`.

## 1. Rulebook (rule text is cited by line number in the rules file)

| Rule | Citation | TC line | Verdict |
|---|---|---|---|
| Entry script at `<name>/cases/<name>.sh` | `shell/rules/writing-rules.md:11` | path as required | OK |
| Correct Error issue goes under `_06_issues/_26_2h` | `writing-rules.md:13` | CBRD-28496 is a bug and today is 2026-12 | OK |
| Line 1 `#!/bin/bash`, description block on line 2 with issue key | `writing-rules.md:41` | 1-2 | OK |
| `. $init_path/init.sh`, then `init test` | `writing-rules.md:50` | 25-26 | OK |
| Quoted heredoc delimiters | `writing-rules.md:54` | `'DESCRIPTION'`, `'EOF2'` | OK |
| `cubrid_createdb`, `change_db_parameter`, `change_ha_parameter` helpers | `writing-rules.md:88` | 55, 58-61 | OK |
| 20M volumes | `writing-rules.md:90` | 55 | OK |
| `wait_until` with whole-second limit and `eval` | `writing-rules.md:100-106` | 63, 86 | OK |
| Stdin from `/dev/null` for `deletedb` | `writing-rules.md:115` | `cubrid deletedb $db < /dev/null` | OK |
| Abort path ends `write_nok`, cleanup, `finish`, `exit 1` | `writing-rules.md:125` | 31-39 | OK |
| No `exit` at the normal end | `writing-rules.md:127` | 114 | OK |
| `write_nok` with a message or file | `writing-rules.md:129` | all | OK |
| Anchored greps | `writing-rules.md:131` | 45, 81 | OK |
| Grep, not an answer file, for a line or two | `writing-rules.md:139` | none needed | OK |
| Cleanup order: stop, `deletedb`, `rm -f`, `finish` | `writing-rules.md:153-161` | 85, 110-114 | OK |
| Leftover DB removed first | `writing-rules.md:157` | 52 (`rm -rf $db`) | OK |
| Run time well below the 1200 s timeout | `writing-rules.md:74` | worst case about 3-4 minutes (120 s + 60 s waits) | OK |
| Bug-path evidence in verdicts | `test-perspectives.md:17` | each verdict needs the exact class and key | OK |
| Setup steps verified before the main check | `test-perspectives.md:23` | partly (see F-4) | partial |
| PR: bug-fix before/after on release and debug | `shell/AGENTS.md:28-30` | PR body has the table (develop 7ccb5bc86 NOK 7/7, head OK 7/7, both builds) | OK |
| PR: Jira link on the first line of the body | `shell/AGENTS.md:34` | first line is `Engine PR: CUBRID/cubrid#8982 (CBRD-28496)`, no Jira URL | F-6 |
| Commit message prefix and a why/what body | `shell/AGENTS.md:46` | commit 1 has a body; commit 2 has none | F-7 |

**Helper existence:**
- `/home/vimkim/CTP` is stale. Its `init.sh` lacks `wait_until`.
- `wait_until` is defined at `origin/develop` of cubrid-testtools, `CTP/shell/init_path/init.sh:134-153`.
- `cubrid_createdb` (`init.sh:1614`), `change_db_parameter` (875), `change_ha_parameter` (969), `write_ok`/`write_nok` (584/602) and `finish` (1684) exist locally. `finish` runs `cubrid service stop`, `pkill cub`, `delete_ini` and `restore_all_conf`.
- cubrid-tcc shows neighbor cbrd_28322, with the same HA scaffold (`cubrid changemode`, hostname node list, `heartbeat stop`), at 1299 PASS and 0 FAIL in 1165 runs over the last 2 weeks.

## 2. Correctness of the logic

- **Prompts.** `util_sa.c:1861-1875` asks `isforward`, `start_logpageid`, `dump_npages`, `desired_tranid`, then `(y/n)`, looping until `y`. The input `1 -1 -1 -1 y` means forward, first page (`xlog_dump` clamps `<0` to 0), all pages, all transactions. It matches the TC comment.
- **Dump format.** `log_manager.c:7660-7664` prints `...\n     Type = LOG_REPLICATION_DATA`. `log_dump_record_replication` (6963-7022) then prints `", Target log lsa = %lld|%d\n"` and `"T[%s] "`. `log_repl_data_dump` (6469-6492) ends the line with `"C[%s] K[%s]\n"`. So `grep -A1 "Type = LOG_REPLICATION_DATA" | grep "^T\[RVREPL_"` captures exactly the record line.
- **STATEMENT records.** `LOG_REPLICATION_STATEMENT` ("Type = LOG_REPLICATION_STATEMENT") does not match the DATA grep.
- **Anchored patterns.** The record lines have no trailing whitespace. The double-quoted patterns keep `\[` and `\.`, and `check_record` anchors with `^...$`.
- **Key printing.**
  - An INT key prints bare (`K[11]`), from `describe_data`.
  - A VARCHAR key prints single-quoted (`K['dba.sq']`), from `db_value_printer.cpp:277-287`. No charset introducer is printed when the key codeset equals `LANG_SYS_CODESET`.
  - The packed layout `[key_len][name_len][name][pad][key][digest]` agrees between `replication.c:553-565` and `repl_key_unpack_log` (`replication_key.c:310-384`).
- **Serial.** `SELECT sq.NEXT_VALUE` runs `serial_get_next_value`. There `key_val` is cloned from `unique_name`, and `serial_update_serial_object` calls `repl_log_insert_serial_issue` (`serial.c:1758`). That passes `RVREPL_DATA_UPDATE`, class `_db_serial`, key `unique_name`.
- **UPDATE and DELETE.** `query_executor.c:19937-19946` and `19977-19994` set `MULTI_ROW_UPDATE` (START/END types) only when more than one row is selected. A single-row UPDATE therefore stays `RVREPL_DATA_UPDATE` (`replication.c:463-475`). A DELETE is `RVREPL_DATA_DELETE`.
- **Server-state checks.**
  - `changemode` prints `The server '%1$s''s current HA running mode is %2$s.`, so `grep "is active"` matches.
  - `cubrid server status` lists `Server $db` while the server runs.
- **Exit code.** In `printf ... | cubrid diagdb ...; rc=$?`, `$?` is the last pipeline element. The CTP `cubrid` wrapper ends with `cubrid "$@"`, so the rc propagates.
- **Setup grep.** The `'NEXT' 1` pattern is the same form that cbrd_28322 uses for `'ROWS'`.

## 3. Robustness and flakiness

**Cleared risks:**
- **Hostname-dependent `ha_node_list`:** identical to cbrd_28322, which has 0 failures over 1299 observations. The failure mode is a clean abort_tc NOK, not a silent pass.
- **Heartbeat start:** waits up to 120 s for "active", then aborts with `hb_start.log` in the NOK message.
- **Config restoration:** `change_*` creates `.org` copies and `finish` restores them (`init.sh:1684-1700`). This is the same mechanism as cbrd_28322, and cbrd_24751 additionally calls `restore_all_conf` before `finish` (24751:49), which is redundant because `finish` already does it.
- **Leftover files:**
  - Normal path: `rm -f *.log csql.err` removes `hb_start.log`, `hb_stop.log`, `setup.log` and `repl.log`.
  - Normal path: `log.dump` is removed at line 92 and `$db/` at 113.
  - Abort path: `rm -rf $db; rm -f *.log *.dump csql.err`.
  - Utility `.err` files go to `$CUBRID/log` (`er_init` → `envvar_logdir_file`), not `cases/`.
- **Names and sizes:** `$db` (`cbrd28496`) differs from the directory name (`cbrd_28496`). DB volume sizes are minimal. diagdb output is small.
- **Dump coverage:** the dump covers all active-log pages (`dump_npages` clamps to `hdr.npages`). The workload is tiny, so no archive rollover is expected.
- **FATAL ERROR and core files:** the deletedb wrapper's core/FATAL ERROR check is satisfied after the fix. `SKIP_CHECK_FATAL_ERROR` is not needed because the TC does not write FATAL ERROR on purpose.
- **Port collisions:** same as the neighbor (see Q-2).
- **CI evidence:** cubrid-tcc records PASS for this TC at TC revision `b3035a704046` on engine `5897202a99cb` (run 47563946810, snapshots 257727 and 257838, optdebug xml). It records no failures.

## 4. Fails on the old engine, passes on the fix

The old `log_repl_data_dump` called `or_unpack_string_nocopy` on a payload that starts with the 4-byte packed key length (`replication.c:554` shows the layout).
- It read that key length as the string length and took the string pointer at `data+4`. That is the high byte of `name_len` (a big-endian int below 2^24), so it printed an empty string. Every record printed `C[]`.
- It then advanced by the key length and unpacked the key from inside the class-name bytes. Keys came out as garbage or NULL, or an invalid type led to a stop (rc 254 in debug).

Consequences for the TC:
- All six `check_record` calls require a non-empty, exact class name, so they all fail on the old engine.
- Scenario 3 fails too, from `C[]` or a nonzero rc.
- This agrees with the brief's before/after table (NOK 7/7 before, OK 7/7 after, debug and release). I could not run it (read-only).
- With the fix, `repl_key_unpack_log` rejects an empty name, so `C[]` can no longer appear.

## Candidate findings (all P3, hardening)

**F-1 (P3). Scenario 3 does not catch the new fallback line.**
- File: `cbrd_28496.sh:104-110`.
- Scenario: the fix prints `Invalid replication data log` (`log_manager.c:6479`) when `repl_key_unpack_log` rejects a payload. That line starts with `T[RVREPL_...] `, so it lands in `repl.log`. The `C[]` test is vacuous after the fix, so an unparseable record outside the six checked ones passes scenario 3.
- Suggested fix: change the scenario 3 condition to `[ "$rc" -eq 0 ] && ! grep -aqF "C[]" repl.log && ! grep -aqF "Invalid replication data log" repl.log`.

**F-2 (P3). Result of the stop wait is unchecked.**
- File: `cbrd_28496.sh:86`.
- Scenario: if the server is still up after 60 s, `diagdb` fails because the DB is in use. All seven verdicts then fail with an empty `repl.log`, and nothing says the server was still running.
- Evidence: `wait_until` returns 1 on timeout and the line has no `||` handler. See the P3 note below on `heartbeat stop` (`util_service.c:4754`).
- Suggested fix: `wait_until 60 eval '...' || abort_tc "the server did not stop: $(cat hb_stop.log)"`.

**F-3 (P3). The diagdb error text is lost on a nonzero rc.**
- File: `cbrd_28496.sh:92` against `108`.
- Scenario: `rm -f log.dump` runs before the verdicts. If rc is not 0 (for example "database in use" or a crash), the NOK message shows only `rc N` and the filtered `repl.log`.
- Rule: `writing-rules.md:161` (do not remove a log before the check that may need it) and `:129`.
- Suggested fix: keep `log.dump` until after scenario 3 and add `$(tail -n 5 log.dump)` to the scenario 3 NOK message, or remove it after the checks.

**F-4 (P3). Setup is checked only through its last statement.**
- File: `cbrd_28496.sh:67-83`.
- Scenario: only the final `NEXT 1` row is verified. An earlier setup failure (for example the `CREATE TABLE cp` partition DDL) shows up only as "no record [...]" with no `setup.log` in the message. `rm -f *.log` also deletes `setup.log`.
- Rule: `test-perspectives.md:23`. The record checks themselves prove most setup steps ran, so this is a diagnostics gap, not a missed regression.
- Suggested fix: add a ROWS-style count check like cbrd_28322, or append `$(cat setup.log)` to the NOK messages.

**F-5 (P3). Interactive prompt loop is a hang risk if the prompts change.**
- File: `cbrd_28496.sh:89`.
- Scenario: `diagdb` loops on `scanf("%1s")` until it reads `y` (`util_sa.c:1861-1875`). If prompts are added or reordered, the piped answers misalign, and at EOF the loop spins and floods `log.dump` until the 1200 s timeout.
- Evidence: cbrd_28328 line 178 uses the non-interactive form `cubrid diagdb -d 8 -- $db 1 <page> -1 -1 < /dev/null`.
- Suggested fix: `cubrid diagdb -d 8 -- $db 1 -1 -1 -1 < /dev/null > log.dump 2>&1`. The existing `_02_dump_type` TC and cbrd_24910 use the same piped form, so this is precedent-consistent either way.

**F-6 (P3, PR metadata). The first body line has no Jira link.**
- Rule: `shell/AGENTS.md:34`. The title format is correct.
- Suggested fix: make the first line `https://jira.cubrid.org/browse/CBRD-28496`.

**F-7 (P3, commit hygiene). The "Revise" commit has no body.**
- Commit `b3035a7040` has only a headline. `shell/AGENTS.md:46` asks for the why and what in each message.
- Squash-merge makes this cosmetic.
- Nit: the `*.dump` glob in `abort_tc` (line 37) is dead, since `abort_tc` runs only before `diagdb` (`writing-rules.md:64`).

Not a separate finding: `heartbeat stop` ends with a fixed `HB_STOP_WAITING_TIME_IN_SECS` sleep (`util_service.c:4754`). `abort_tc` calls `deletedb` right after `heartbeat stop` without waiting for the server to stop. This is the same as cbrd_28322, so it is cleared.

## Unresolved questions
- **Q-1.** The description (line 10) says the rc 254 stop happens "on the row of the partition `dba.cp__p__p1`". The checks accept `p[01]`. I could not verify the hash target without running. This is documentation only.
- **Q-2.** `ha_port_id` is left at the install default (59901). On a shared VM daily host, two users running HA TCs at once could collide. cbrd_28322 does the same, and the rulebook's port rule (`writing-rules.md:76`) names only server and broker ports.
- **Q-3.** Other record types share the fixed dumper but are not exercised. These are `RVREPL_DATA_UPDATE_START`/`END` (multi-row UPDATE), `RVREPL_OOS_INSERT`, `RVREPL_DUMMY_OOS_RECORD`, `RVREPL_OOS_REUSE`, composite-PK keys, and a `_db_serial` write-back with a prior value. The layout is identical for all of them, and `repl_key_unpack_log` is shared. Whether the issue's acceptance criteria require coverage of these is for the maintainer to decide (`test-perspectives.md:7`).
- **Q-4.** I could not confirm release-versus-debug rc or core behavior of the old engine, since runs were out of scope. The brief states rc 254 on debug.

## cubrid-tc-rules-check (full output)

Command (run from the TC checkout, head SHA passed as `--branch`):
```
cubrid-tc-rules-check --repo /home/vimkim/gh/cb/CBRD-28496-pr-5492 --branch b3035a7040468529e338498b22819596c76827cd --base 3b7d9d2075b008e37e34a3e0684921d0307afdeb
```
Output:
```
cubrid-tc-rules-check b3035a7040468529e338498b22819596c76827cd (b3035a7040) vs 3b7d9d2075b008e37e34a3e0684921d0307afdeb (merge-base 3b7d9d2075)
skipped: shell/_06_issues/_26_2h/cbrd_28496/cases/cbrd_28496.sh: rules not implemented for this suite
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 1 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```
Exit status: 0. The tool does not check shell TCs, so the shell rulebook was applied manually above.

## Side effect to report
Running `git fetch` in `/home/vimkim/gh/ctp/cubrid-testtools` to locate `wait_until` updated that repository's remote-tracking refs (`origin/*`) only. That repo is not the reviewed checkout, and no worktree or branch content changed. Nothing in the TC checkout was modified, and no database, HA or CI run was started. `cubrid-tcc` and `gh pr view` were read-only queries.

## Coverage status
**Complete** for the requested items 1 through 5. Not independently verified: the before/after run results (taken from the brief, with CI PASS evidence for the after case), and the `cp__p__p1` hash target (Q-1).
