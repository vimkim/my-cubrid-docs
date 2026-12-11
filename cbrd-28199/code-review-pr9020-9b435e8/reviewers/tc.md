# TC REVIEW: CUBRID/cubrid-testcases-private-ex#5543 (tc/pr-9020), engine pair CUBRID/cubrid#9020 (CBRD-28199)

<!-- Saved verbatim by the coordinator from the in-process subagent's final report (model: sonnet, effort xhigh). -->

Mode: read-only. No servers or databases started. Worktree /home/vimkim/gh/cb/CBRD-28199-pr-5543 is clean (git status --short: 0 entries). Scratch files are only under the session scratchpad (javac output, a synthetic csql sample, a downloaded CI shard log).

RESULT: no P1 or P2 defects found. 3 P3 findings and a few nits. The TC reaches the bug path on the paths the brief claims. Coverage: complete for the static and source review. I did not run the TC (the coordinator will).

## 1. PINNED IDENTITY (re-verified after the host restart)
- HEAD = 7109d164d01d877769cd52c550f335347ce2215b (matches).
- git merge-base HEAD 0b75fa1eb639eb0d1a38d1a33f51884ec39de7e6 = 0b75fa1eb639eb0d1a38d1a33f51884ec39de7e6 (matches).
- `git diff 0b75fa1eb6 7109d164d0` = 2 files added, +319/-0: shell/_06_issues/_26_2h/cbrd_28199/cases/XaProbe.java (92) and cases/cbrd_28199.sh (227). Nothing else.
- gh-pr-info: PR 5543, OPEN, head tc/pr-9020, base develop, headRefOid = 7109d164d0.
- Engine worktree /home/vimkim/gh/cb/CBRD-28199 is at 9b435e8933974c874f24b163752711a3b8e26d27 (matches).
- CI run 47987195746: `gh run view` reports headSha 7cd16b3706, a develop commit, because the workflow was triggered from the default branch. The shell shard 27 log shows the provenance lines "CUBRID 11.5.0 (11.5.0.3268-9b435e8) ... optdebug" and "cubrid-testcases-private-ex @ ... 7109d164d01d877769cd52c550f335347ce2215b". So the run did test the pinned engine and TC revisions.
- The run as a whole is "failure". Failed jobs: sql shard 03, sql_by_cci shard 03, shell shard 27 (1 of 77 cases failed), and the three collect jobs. The shard 27 log has 0 mentions of cbrd_28199, so that failure is not this TC.
- I did not find which shard ran cbrd_28199. Its PASS is your supplied fact, not something I verified.

## 2. RULES CHECKER
Command (head SHA, explicit base):
  cubrid-tc-rules-check --repo /home/vimkim/gh/cb/CBRD-28199-pr-5543 --branch 7109d164d01d877769cd52c550f335347ce2215b --base 0b75fa1eb639eb0d1a38d1a33f51884ec39de7e6
Exit code: 0
Output:
  cubrid-tc-rules-check 7109d164d01d877769cd52c550f335347ce2215b (7109d164d0) vs 0b75fa1eb639eb0d1a38d1a33f51884ec39de7e6 (merge-base 0b75fa1eb6)
  skipped: shell/_06_issues/_26_2h/cbrd_28199/cases/XaProbe.java: rules not implemented for this suite
  skipped: shell/_06_issues/_26_2h/cbrd_28199/cases/cbrd_28199.sh: rules not implemented for this suite
  sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
  PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 2 skipped
  Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
Meaning: the checker covers SQL TCs only. Both files were skipped, so this run proves nothing about the shell TC. I reviewed it by hand against shell/AGENTS.md, shell/rules/writing-rules.md and shell/rules/test-perspectives.md.
Second run, same head SHA with the default base (origin/develop):
  cubrid-tc-rules-check: no merge-base between origin/develop and 7109d164d01d877769cd52c550f335347ce2215b
  exit=2
This is a local ref problem: origin/develop in this worktree shares no ancestry with HEAD, which looks like a shallow or odd fetch. Always pass --base <SHA> here.
Other static checks:
- `bash -n` passes.
- shellcheck at warning level reports only SC2154 for $init_path.
- Both files are ASCII, with no tabs and no trailing whitespace.
- I compiled XaProbe.java with javac 27 against the develop debug cubrid_jdbc.jar plus commonforjdbc.jar, output into the scratchpad only: rc 0.

## 3. HELPER SEMANTICS (CTP /home/vimkim/gh/ctp/develop/CTP, develop 3c2e99197967)
| helper | location | assumption in the TC | matches |
|---|---|---|---|
| init test | shell/init_path/init.sh:753-880 | sets CLASSPATH `$CUBRID/jdbc/cubrid_jdbc.jar:$init_path/commonforjdbc.jar:.` (:821); puts the CTP `cubrid` wrapper first on PATH (:828); `rm -rf $CUBRID/log/*` (:787); `cubrid service stop; pkill cub` (:824-825); writes the broker1 port into shell_config.xml (:843); result file is `<$0 minus .sh>.result` (:857-872) | yes |
| write_ok / write_nok | init.sh:644 / :662 | `write_nok <existing file>` cats the file into .result; a non-file argument is echoed. Both do `echo ... $1` unquoted, so only word splitting applies. | yes |
| wait_until | init.sh:134-148 | `[-i interval] max_seconds cmd...`; runs `until "$@"`; returns 1 on timeout; locals are `_wu_` prefixed, so the nested use (`wait_until 60 server_up` calls run_bounded, which calls wait_until) is safe. A pid local to run_bounded is visible to `eval` (dynamic scope). | yes |
| xkill_pid | init.sh:1221 | `kill -9 $@` (exact PID) | yes |
| change_db_parameter | init.sh:935 and change_parameter :911 | backs up cubrid.conf to cubrid.conf.org on first use, deletes `^key *=` lines, appends `key=value` at the end of `$CUBRID/conf/cubrid.conf`. The default conf ends in [common], so the three params land there. Reverted by `finish` (:1744) via delete_ini (:978) and restore_all_conf (:1123). | yes |
| cubrid_createdb | init.sh:1674 | adds the charset argument; `(cd $db && cubrid_createdb $db --db-volume-size=20M --log-volume-size=20M)` is valid | yes |
| get_broker_port_from_shell_config | init.sh:70 | one `<port>` line, filled by init from broker1 (default 33000) | yes |
| cubrid wrapper | init_path/cubrid:36 and following | `cubrid deletedb` runs do_check_more_errors (core files and FATAL ERROR become NOK in .result). `cubrid server ...` goes through a stdout/stderr tee, and the pid that run_bounded holds is the wrapper's, not cub_server's. | yes, with a note (see N6) |
| CTP verdict | Test.java:310 (`sh <name>`, plus `ulimit -c unlimited` at :291); RunShellMain.java:402/418 | judged only by `indexOf("NOK")` in .result, or an empty .result. No answer file is needed. No write_ok text contains the substring "NOK". | yes |

## 4. CANDIDATE FINDINGS
No P1 or P2.

F1  P3 (comment and design mismatch)
- Location: cbrd_28199.sh:184-190 against XaProbe.java:59-62 and the script header (the sentence "the server is killed while the XA connection stays open").
- Failure: the script runs `cubrid broker stop` (line 186) before `xkill_pid $pid` (line 187). Stopping the broker ends the CAS, which closes the server-side connection of the prepared branch. So the XA connection does not "stay open" at the kill. The XaProbe comment says a closed connection would let some builds abort the prepared branch.
- Preconditions: only matters on a build that aborts a prepared branch on disconnect.
- Evidence: boot_sr.c:3607-3622 in the engine worktree. With CCI_XA, a prepared (LOG_ISTRAN_2PC_PREPARE) transaction is deliberately not aborted on disconnect; it is promoted to a loose end. build.sh defaults to -DSUPPORT_XA=true, so CCI_XA is on. Without CCI_XA the #else branch aborts it. The TC passed 10 of 10 locally and in CI optdebug, so the branch does survive.
- No false PASS is possible. If the branch were gone, case5's `(2PC1) == 1` check (line 215) calls abort and reports NOK. Cases 2-4 would only pass trivially before that.
- Fix: kill the server first and stop the broker afterwards, as cbrd_28166's kill_server does. Or correct the two comments.

F2  P3 (robustness and coupling)
- Location: cbrd_28199.sh:119-129 (sa_run), 135, 194, 204.
- Failure mode: cases 2-4 also require the SA read of the in-doubt-updated row 1001 to return the old value `R|caseN|1|`. That ties them to SA-mode visibility of an in-doubt row, which is CBRD-27079 and CBRD-28166 behavior and not this fix.
- Preconditions: a future engine change to that visibility, or a backport of this TC to a branch without the CBRD-28166 fix. That fix, ea2a214587, is in the engine head. Per the cbrd_28166 header, without it a release build skips the row, and a debug build asserts on an index scan.
- Evidence: the query uses `id + 0 = 1001`. No comment says why, so a reader may simplify it to `id = 1001`, which takes the index-lookup path that CBRD-28166 broke.
- Failure shape: csql ends rc 0 but `got` differs, so the NOK is misleading about the cause.
- Suggested fix: make the sanity read a row or aggregate the branch does not touch, for example id 1002 (v = 2) or COUNT(*) = 600. Keep reading the in-doubt row only in case5. If the in-doubt row read is kept, comment why `id + 0` is there.

F3  P3 (PR hygiene before merge, shell/AGENTS.md "The PR")
- PR 5543 currently has isDraft false and reviewDecision APPROVED, but:
  - Title is `[CBRD-28199] Draft: TC changes for PR CUBRID/cubrid#9020`. The rulebook says to replace it before merge with a title that holds no `Draft: TC changes for PR`.
  - Body first line is "TC for CUBRID/cubrid#9020 (CBRD-28199)." with no Jira link. The rule wants the Jira link on the first line.
  - The only TC commit, 7109d164d0, has no body saying why the change is needed. Pushed tc/pr-<N> history must not be rewritten, so only the title and body can be fixed.
- Fix: edit the PR title and body, using the Jira URL form your flow uses. The squash message should come from /cubrid-pr-merge.

## 5. NON-BLOCKING SUGGESTIONS / NITS
- N1  XaProbe.java has unused code. The `find` mode (:22-24, 64-78) and the multi-statement split (`a[6].split(";")`, :49-53, usage line :19) are never used by cbrd_28199.sh. The file is a near copy of cbrd_28166's XaProbe. Rule: "Remove unused code".
- N2  The broker start plus the `wait_until 60 eval 'cubrid broker status -b ... grep -qw broker1'` pair is repeated 3 times (lines 158-159, 174-175, 211-212). Rule: a multi-step sequence used more than once goes into a function.
- N3  Lines 168 and 220 test a command substitution directly inside `[ ]`. It is quoted, so it is safe, but the rule prefers a variable first. Line 141 uses `-gt 0` for Num_data_page_fetches with no inline reason; the header explains it.
- N4  Line 181: if the JVM dies at start, wait_until polls the full 120 s before abort. Slow failure only. Optionally also stop when the JVM is gone: `eval 'grep -q ^PREPARED$ a_prepare.log || ! kill -0 $jvm'`.
- N5  vacuum_disable=yes is a hidden parameter and the TC never confirms it took effect. cbrd_28166 verifies its parameters with paramdump, but paramdump may not list hidden parameters, so I did not check that. It is honored at SA boot: boot_sr.c:2447 and :5838 skip vacuum_initialize. If it were ignored, a debug build would show a misleading rc 134 in cases 2-4 (the CBRD-28198 assert). The header already says to drop it once CBRD-28198 is fixed.
- N6  If run_bounded hits its limit, xkill_pid kills the CTP `cubrid` wrapper (the pid it holds), not the real child. Timeout path only. cbrd_28166 has the same pattern.
- N7  cbrd_28199.sh is committed as mode 100755. Its siblings cbrd_27079 and cbrd_28166 are 100644, and 3784 of 4165 cases scripts are 100644. Harmless, since CTP runs `sh`.
- N8  Coverage: only one in-doubt branch, so the SA client index is 2. The 2-branch run (index 3) in the brief was a one-off script outside the TC. The fix is general (`tran_index > 0 -> 1`), so this is optional.
- N9  The SA client index being >= 2 is inferred, not asserted. The proof of the bug path is the base-build crash (brief: NOK 3 / OK 2 on debug and release) plus case5 showing exactly one (2PC1).

## 6. CLEARED RISKS (with evidence)
- Reproduction. The branch is truly left in doubt:
  - XaProbe prints EXEC 1, PREPARE_RC=0 and PREPARED, and the script requires all three (lines 181-183).
  - After the kill, the in-doubt transaction survives every SA exit. log_manager.c ~1960-2015 leaves loose-end transactions un-aborted (anyloose_ends) and runs logpb_checkpoint instead of the clean-shutdown mark, so is_shutdown stays false. Each csql -S in cases 2-4 therefore reruns recovery, and the in-doubt transaction is re-allocated at index 1 (logtb_rv_find_allocate_tran_index, log_tran_table.c:1113). The SA client then gets index 2 (hint_free_index first-fit scan).
  - Case5 requires `(2PC1)` count == 1 after the server-mode restart and a found Xid plus DECIDED=ROLLBACK. If the branch had not stayed in doubt through cases 2-4, case5 would NOK. No false PASS path.
  - The 28166 TC that derived this one uses the same `(2PC1)` count and Xid-recover approach, with 2 branches.
- Case3 hits perfmon_start_watch. `;.hist on` runs csql.c:1562 histo_start, then perf_monitor.c:677 perfmon_start_stats, then perfmon_server_start_stats (SA branch, network_interface_cl.c:8896), then perfmon_start_watch. `;.hist off` hits perfmon_stop_watch too.
- Cases 2 and 4 hit the exit path. Every csql -S exit runs xboot_unregister_client, which calls perfmon_stop_watch (boot_sr.c:3631) and the tran_stats memset (:3633). Without the fix the first asserts on debug (rc 134) and the memset overruns on release (rc 139). This matches the brief's base results. Case4 is basically the same exit path as case2; the SET TRACE ON branch itself is not shown to be exercised, which the brief admits.
- Case1 is a valid control: no in-doubt, so the client gets index 1. The `Num_data_page_fetches > 0` check also catches the rejected alternative fix that silently drops SA stats.
- Verdict counts are deterministic. Each case writes exactly one write_ok or write_nok (sa_run NOK, or the caller's OK). Every abort does write_nok, then cleanup, then finish, then exit 1. A passing run gives exactly 5 OK lines.
- Parsing is robust. rows() cannot match the column header, because the header has `'` right after `R|<tag>|`. I ran rows() and fetches() offline on synthetic csql-style output: rows=R|case3|1|, fetches=37, and empty input gives an empty string and a NOK. The stats line format `%-29s = %10llu` is at perf_monitor.c:1687.
- `write_ok`/`write_nok` messages: no `NOK` substring in any OK text; no glob characters.
- Quoting: the unquoted heredoc in sa_hist needs $1; the others are quoted.
- Timing and flake:
  - Every wait is bounded (wait_until or run_bounded) with whole-second limits. -i 0.2 is the documented form.
  - Rough total is minutes, well under the CI pod's 1200 s limit.
  - auto_restart_server=no is set before the first `cubrid server start`, and init stopped and pkilled the master, so the master is fresh.
  - The kill-confirmation waits (process gone, master no longer lists the server) are the same pattern as cbrd_28166.
- server_pid (pgrep -x cub_server, /proc exe compared to `$CUBRID/bin/cub_server`, cmdline contains the db name) kills only its own process. xkill_pid takes the exact PID.
- JDBC: CLASSPATH from init includes the build's jdbc jar and `.`, so `javac -d . XaProbe.java` and `java XaProbe` work with no -cp (the rulebook requires exactly that). Siblings cbrd_27079, cbrd_28166 and cbrd_25645 do the same.
- Cleanup order on all paths: kill_jvms, broker stop, server stop, `cubrid deletedb` (CTP wrapper, stdin from /dev/null), rm of its own files, then finish. finish restores cubrid.conf from .org, which reverts the three parameters. In case5 the branch is rolled back before deletedb, so the final deletedb has no in-doubt transaction. cbrd_28199.sh creates its files only in cases/.
- No committed .sql lives in cases/, so `rm -f *.sql` is safe.
- Placement `shell/_06_issues/_26_2h/cbrd_28199/cases/cbrd_28199.sh` matches the rulebook for a Correct Error issue written on 2026-12-11. Name and directory are identical, as required. Siblings cbrd_27079 and cbrd_28166 sit in the same directory.
- Answer file: none needed, because the TC uses only write_ok and write_nok. CTP judges only .result.
- vacuum_disable=yes does not hide anything about CBRD-28199's own code path. Vacuum is skipped at SA boot, which is what avoids the CBRD-28198 assert. "yes" is a valid boolean string (system_parameter.c:6019). The other TCs use `=1`.
- communication_histogram=yes is a client parameter (PRM_FOR_CLIENT) read from [common]. It is needed for `;.hist`, and case1 proves it took effect.
- Conventions versus cbrd_27079 and cbrd_28166: same run_bounded, abort, start_server, rows, (2PC1) and Xid-recover idioms. 28199 uses change_db_parameter for auto_restart_server like 28166, and `localhost` where 27079 uses 127.0.0.1.
- ulimit -c unlimited is set by CTP, so crashes on a base build leave cores in cwd. They are caught by deletedb and are only extra NOK lines. rc is the real verdict.

## 7. UNRESOLVED QUESTIONS (cheapest check)
- Is CBRD-28199's Jira type "Correct Error"? That decides `_06_issues/_26_2h` versus a code-name directory. I did not query Jira. Cheapest check: a cubrid-jira lookup of the type. The bug-style title, and siblings in the same directory, point to Correct Error.
- Which CI shard ran cbrd_28199? Cheapest check: grep the shell shard logs of run 47987195746 for "cbrd_28199". I know only the run-wide provenance, not the case's shard.
- Do hidden parameters appear in `cubrid paramdump`? This only matters if you want the optional N5 check.

## 8. COVERAGE STATUS: complete for the static and source review; not run.
Everything on your list is covered: rules checker, helper semantics (CTP), bug-path analysis, parser checks, cleanup and flake review, JDBC classpath, directory placement, and comparison with cbrd_27079 and cbrd_28166. The one gap is that I did not run the TC, per your instruction.
Files:
- /home/vimkim/gh/cb/CBRD-28199-pr-5543/shell/_06_issues/_26_2h/cbrd_28199/cases/cbrd_28199.sh
- /home/vimkim/gh/cb/CBRD-28199-pr-5543/shell/_06_issues/_26_2h/cbrd_28199/cases/XaProbe.java
