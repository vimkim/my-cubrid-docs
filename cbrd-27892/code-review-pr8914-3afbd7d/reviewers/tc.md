# TC review: CUBRID/cubrid-testcases-private-ex#5397 (TC for engine PR CUBRID/cubrid#8914, CBRD-27892)

Verdict recommendation: APPROVE the TC content. I found no P0, P1 or P2 issue. I found six P3 items. One of them, the stale PR title, must be fixed before the merge handoff. Nothing was run: no TC run, no build, no file written. I only ran the rules checker, `bash -n`, `shellcheck`, `git diff --check` and read-only inspection of code.

## 1. Identity check

- TC worktree `/home/vimkim/gh/cb/CBRD-27892-pr-5397`: `git rev-parse HEAD` = `bf4c057d2fc083fe83527f8b6ee124a556330430`. `git status` is clean.
- The merge-base of HEAD and `05b671881fd165791ab747b415bc8a94c08591c7` is `05b671881fd165791ab747b415bc8a94c08591c7`.
- `git diff --stat <base> <head>` shows one file: `shell/_06_issues/_26_2h/cbrd_27892/cases/cbrd_27892.sh`, 228 insertions.
- That diff is byte-identical to `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8914-3afbd7dbb4/tc5397/diff.patch`.
- The file is mode 100755, ASCII, LF line endings, and ends with a newline.
- `gh pr view 5397`: title `[CBRD-27892] Draft: TC changes for PR CUBRID/cubrid#8914`, isDraft false, no reviews, no status checks.
- The TC file was added in commit 9803164f99 (2026-12-07). The later commits e8f605dfe4 and bf4c057d2f are develop merges and leave the file untouched.
- Engine worktree `/home/vimkim/gh/cb/CBRD-27892`: HEAD is 3afbd7dbb4caca8eb44755a009ca82c2d128ca32, as pinned.

## 2. Rules checker (exact commands, exit status, output)

The brief's path `scripts/cubrid-tc-rules-check` does not exist inside the TC worktree. `ls scripts` there failed with "No such file or directory". The checker is the installed `cubrid-tc-rules-check`. It is a symlink `~/.local/bin/cubrid-tc-rules-check` -> `~/my-cubrid/bin/cubrid-tc-rules-check`. The source is `/home/vimkim/gh/my-cubrid-skills/cubrid-common/scripts/cubrid-tc-rules-check`.

Command A:
```
cd /home/vimkim/gh/cb/CBRD-27892-pr-5397 && cubrid-tc-rules-check --help
```
exit=0. The usage line shows `--repo REPO (--branch BRANCH | --pr PR) [--base BASE] [--fetch] [--strict] [--waive PATH:REASON] [--json]`. The description is "Check the SQL TCs that a testcase branch adds or changes against sql/rules/writing-rules.md".

Command B (SHA passed as `--branch`, so failure-tracker #84 did not occur):
```
cubrid-tc-rules-check --repo /home/vimkim/gh/cb/CBRD-27892-pr-5397 --branch bf4c057d2fc083fe83527f8b6ee124a556330430 --base 05b671881fd165791ab747b415bc8a94c08591c7
```
exit=0. Full output:
```
cubrid-tc-rules-check bf4c057d2fc083fe83527f8b6ee124a556330430 (bf4c057d2f) vs 05b671881fd165791ab747b415bc8a94c08591c7 (merge-base 05b671881f)
skipped: shell/_06_issues/_26_2h/cbrd_27892/cases/cbrd_27892.sh: rules not implemented for this suite
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 1 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

Command C is the same as B plus `--json`. It exited 0 with `"result": "PASS"`, `counts {error 0, warning 1, waived 0, checked_files 0, skipped_files 1}`, and `files[0].checked=false, skipped_reason="rules not implemented for this suite"`.

The PASS means nothing for this TC. The checker covers SQL TCs only and skipped the one shell file. The one warning is the missing `sql/rules/writing-rules.md` in this shell-only repo, which is irrelevant. So I checked rulebook conformance by hand against `AGENTS.md`, `shell/AGENTS.md`, `shell/rules/writing-rules.md` and `shell/rules/test-perspectives.md`.

Other static checks:
- `bash -n`: exit 0.
- `git diff --check <base> <head>`: exit 0.
- `shellcheck -s bash -S warning` gave two warnings, both harmless. SC2154: `init_path` is set by CTP. SC2164: `cd $db` at line 82 has no `|| exit`.

## 3. Structure vs rulebook and sibling TCs

Compared against `shell/_40_guava/cbrd_26659/cbrd_26659_cs/cases/cbrd_26659_cs.sh`, `shell/_06_issues/_26_2h/cbrd_28628/cases/cbrd_28628.sh`, and the CTP `init.sh` and `cubrid` wrapper (`/home/vimkim/gh/ctp/cubrid-testtools/CTP/shell/init_path`).

Conforming:
- **Placement and files.** The path is `_06_issues/_26_2h/cbrd_27892/cases/cbrd_27892.sh`, with directory and script names matching. The rulebook puts Correct Error issues under `_06_issues/_<yy>_<h>/`. I took the Correct Error type from the PR body and did not check Jira. A single `.sh` is correct: no answer files are needed because it verdicts by comparing strings and counts in the script. `cbrd_28628` has the same layout.
- **Script form.** Line 1 is `#!/bin/bash`. A description block with a quoted delimiter sits on lines 2-35 and names the issue. `. $init_path/init.sh` and `init test` follow on lines 37-38. There is no Windows code. Both heredocs use `<<'Q'` (lines 87 and 177).
- **Flow-TC SQL placement.** SQL lives in heredocs written to `dml.sql` and `read.sql`, as the rulebook asks for a flow TC.
- **Services and database.** Only `cubrid server start/stop` is used, never `service start`. The database is created with `--db-volume-size=20M --log-volume-size=20M` inside `./$db`. Cleanup order is server stop, `cubrid deletedb` via the CTP wrapper (so core and FATAL ERROR detection stay active), `rm -rf $db`, `rm -f logs`, `finish`. This is the same pattern as `cbrd_26659_cs`.
- **Verdicts and abort paths.** Every `check` calls `write_ok` or `write_nok` with a message. `abort` does `write_nok`, cleanup, `finish`, `exit 1`. All abort sites call it: createdb (line 83), server starts (lines 85 and 197), the csql error greps (lines 175 and 223). There is no `exit` at the normal end.
- **No environment hazards.** The TC uses no fixed port, `/tmp`, absolute path, `sleep`, `wait_until`, background process, `pkill`, `kill` or `change_db_parameter`. It relies on no permissions, root or locale. `$CUBRID_DATABASES` is not used directly. The LOB directory is `$db/lob`, which is the default path for a DB created in `./$db`, the same assumption as `cbrd_26659_cs`.
- **Count robustness.** `find $db/lob -type f | wc -l` counts regular files only, so directories, `ces_*` and hidden entries do not distort it. Nothing in `read.sql` writes LOBs, and boot and shutdown remove top-level `ces*`. I found no CTP function named `check`, `value`, `abort`, `lob_files` or `do_cleanup`.

## 4. Semantics: does each check detect the bug?

Bug mechanism, from the engine diff and PR body: a LOB written through the client template path (trigger, view, ODKU, partition) stays in a top-level `ces_*` directory, and the server deletes it at shutdown and boot.

The TC restarts the server (lines 196-197) and then reads values and counts files. It never compares directory names, so it does not depend on the #8971 naming format.

I recounted the checks. 21 `check` calls exist (lines 200-220 give 20, line 225 gives the 21st). The comment at line 219 sums to 18 files: t1 + v1 + p2 + w0 1 + o1 + c2 + y1 + r1 + u1 + q2 + m1 + s1 + n__p__p0 3.

Which checks fail on base, by code reasoning matched against the PR's reported base result (17 NOK / 4 OK; I did not run it):
- 17 checks need the client-path or partition-directory fix: 1, 2, 3a, 3b, 4, 5, 6, 8-row, 11a, 11b, 11m, 12, 13a, 13b, 13c, the "End no error after restart" check, and the 18-file count.
- 4 are controls that pass on base:
  - 8-log: the value is captured in `ylog` as a bit string during the transaction.
  - 9: the committed row's LOB was written by a server INSERT, so it sits in the column directory.
  - 10: server UPDATE on a non-partitioned table.
  - the after-DROP count of 0.
- This matches the PR's own base measurements exactly, including the earlier 17-check version (13 NOK / 4 OK). That match is also why I rejected the hypothesis that a failing select aborts the later selects (see section 6).

None of the 21 checks is vacuous:
- `value()` (line 77) anchors on `^ *'tag' +<digits> `. The csql header line (`'t'  id  blob_to_bit(b)`) cannot match, `'y'` cannot match `'ylog'`, and a missing row gives an empty string, which never equals a non-empty expectation.
- The error and drop greps abort the TC rather than swallowing errors.
- The case 11 hash check is real: ids 1 and 2 both hash to bucket 1 of 2, and ids 3 and 4 to bucket 0. I computed this from `mht_get_shiftmult32` (`src/base/memory_hash.c:2694`). It matches the comment on lines 25-26 of the TC. I did not verify in code that COALESCE removes bucket 1.
- Case 12 and the range part of case 11 are real detectors. The row moves p0 to p1 before `DROP PARTITION p0`, with commits in between for ordering.
- Case 13 has three distinct row shapes, and the promoted table name `n__p__p0` is set by `do_promote_partition_by_name` (`src/query/execute_schema.c:8300`, `PARTITIONED_SUB_CLASS_TAG`).
- Case 7: lines 115-119 run INSERT, UPDATE, UPDATE, UPDATE, DELETE in one transaction. The `create table ylog` DDL on line 120 comes after them and commits implicitly. The case is asserted only through the global count of 18.

Determinism:
- LOB files of replaced or deleted values are deleted in the statement and commit path (`locator_delete_lob_force`, `qexec_*delete_lob_info`, `heap_attrinfo_delete_lob`). `vacuum.c` does not delete LOBs, so the count at line 220 does not wait on vacuum.
- There is no timing dependence anywhere.
- The author reports the TC passing in CI (shell shard 48) and the engine PR body reports it absent from the current-head failure list. The file is unchanged since 2026-12-07.

## 5. Findings (all P3, none P2 or higher)

**F1 (P3, fix before merge). The TC PR title is still the bot default.**
- Evidence: `gh pr view 5397` returns `[CBRD-27892] Draft: TC changes for PR CUBRID/cubrid#8914`.
- Rule: `shell/AGENTS.md:36` says to replace the default title with one that holds no `Draft: TC changes for PR`, because the squash merge keeps the PR title as the commit title on develop.
- The Jira URL is on the first body line, so that part conforms.
- Suggested title: `[CBRD-27892] Add a TC for LOBs written through a client template ...`.

**F2 (P3). Files created by the TC are left behind.**
- `dml.sql` (line 87) and `read.sql` (line 177) are never removed. `do_cleanup` (line 47) removes only `*.log *.out csql.err`.
- Rule: writing-rules, Cleanup: "Remove the files the TC created with `rm -f` after its last check".
- Fix: add `dml.sql read.sql` to line 47.

**F3 (P3). Dead query and an unasserted claim in case 7.**
- Line 184, `select 'x', count(*), 0 from x;`, is never read. No `check` uses tag `x`, so writing-rules "Remove unused code" applies.
- The comment at line 219 says "x has no row and no file", but nothing asserts "no row". A surviving x row would be caught only indirectly, as a 19th file.
- Cheap fix: `check "7 no row left in x" "0" "$(value read.log x)"`. That expects the 'x' output line to start with `0` (not run).

**F4 (P3). No verdict proves the bug path or the restart.**
- test-perspectives, "Evidence in a verdict".
- The TC would pass vacuously on any build if the trigger, view or ODKU paths stopped using the client template, because only the post-restart value is checked.
- It would also pass if `cubrid server stop` failed silently and `cubrid server start` returned 0 on a still-running server. `server_stop.log` and `server_stop2.log` (lines 196 and 224) are never inspected. Neither case is likely today.
- Optional improvement: check the stop log, or check pre-restart that the locator of a trigger-updated BLOB is outside a top-level `ces_*`. The latter couples the TC to the path layout, which is a trade-off.

**F5 (P3, coverage gaps against the engine PR text).** The engine PR claims the fix covers "REPLACE, MERGE, UPDATE OBJECT, C API db_put" as the same save point, but also says only six paths were measured. Not covered by the TC:
- REPLACE and MERGE with a LOB, and UPDATE OBJECT / `db_put`. This is the PR's own measured scope, so it is not a TC defect.
- REORGANIZE PARTITION and REMOVE PARTITIONING. The engine PR's manual DDL run included REORGANIZE, but the TC has only COALESCE, DROP PARTITION and PROMOTE.
- A rolled-back trigger-path INSERT, which would show as a leaked file in the count.
- PROMOTE followed by ROLLBACK, and savepoint partial rollback. The PR checked these manually (repro-promote); the TC has none.
- Trigger-path assignment from an existing stored LOB (`set b = other.b`). All TC assignments use `bit_to_blob(X'..')` literals. The engine's "copy" branch in `heap_relocate_workspace_lobs` is therefore not obviously exercised.
- Standalone (SA) mode. test-perspectives says to run a feature in both modes when both exist. The PR checked SA with a manual repro; the TC is CS only.
- Kill -9 after flush. The PR checked it manually.
- The engine's own listed risk (REPEATABLE READ conflict after PROMOTE) is not testable in this single-session TC.

**F6 (P3). The TC PR body evidence is partial.**
- `shell/AGENTS.md:28` asks for release and debug results. The body gives only a local debug table.
- The CI line cites engine head 159bf109cc06, but the current engine head is 3afbd7dbb4. The engine PR body does hold the current CI result.
- The base-versus-fix table does satisfy `shell/AGENTS.md:30`.

## 6. Rejected hypotheses

- **Expected count 18 is wrong.** Recounted at 18 (section 4).
- **Hash-partition claim in the TC comment is wrong.** Rejected by computing the hash; ids 1 and 2 share bucket 1 (section 4).
- **A failing select aborts the rest of `read.sql`, so every check would fail by cascade and attribution would be useless.**
  - From the code, csql stops at the first statement error in `-i` mode unless `-e` is given (`src/executables/csql.c`, around lines 2400-2420).
  - The PR's own base numbers (17 NOK / 4 OK, where the four OK are ylog, r, u and the after-DROP count) show later selects do run after the missing-LOB error. I did not find the mechanism in code.
  - Attribution therefore looks per-table.
- **Hidden files or `ces_*` directories skew the count.** `find -type f` is used, boot removes `ces*`, and `read.sql` creates no LOB copies. I did not check what `blob_to_bit` does in the server; this rests on CI passing.
- **Vacuum or asynchronous deletion makes the count timing-dependent.** The deletion is synchronous (section 4).
- **DDL implicit commit splits case 7's transaction.** It does not; the DDL on line 120 comes after the DML.
- **Cleanup misses a path, or the orphan-process rules are violated.** All aborts call `abort`, and there are no background processes.
- **`cubrid_createdb $db --db-volume-size=...` argument order violates the rulebook.** The order differs from the rulebook example but is identical to `cbrd_26659_cs`, and `cubrid_createdb` passes `$*` through. This is not a defect.
- **`write_nok` called with a file or a string mishandled.** `abort` passes log files (copied into the result file before `do_cleanup` deletes them), and `check` passes messages.
- **Function names collide with CTP helpers.** `grep` of `init.sh`, `shell_utils.sh` and `ha_common.sh` found none.
- **The `.result` file is removed by `rm -f *.log`.** The result file is named `cbrd_27892.result`, so the glob does not match it (`do_check_more_errors` shows this naming).

## 7. Unresolved or unverified

- Jira type "Correct Error" for CBRD-27892 (taken from the PR body).
- That COALESCE PARTITION 1 removes bucket 1.
- Base-build NOK counts: taken from the PR, not run.
- Release-build behavior.
- Any Jira or engine claim beyond reading the code.

Files read, all read-only:
- `/home/vimkim/gh/cb/CBRD-27892-pr-5397/shell/_06_issues/_26_2h/cbrd_27892/cases/cbrd_27892.sh`
- `/home/vimkim/gh/cb/CBRD-27892-pr-5397/AGENTS.md`
- `/home/vimkim/gh/cb/CBRD-27892-pr-5397/shell/AGENTS.md`
- `/home/vimkim/gh/cb/CBRD-27892-pr-5397/shell/rules/writing-rules.md`
- `/home/vimkim/gh/cb/CBRD-27892-pr-5397/shell/rules/test-perspectives.md`
- `/home/vimkim/gh/cb/CBRD-27892/src/storage/heap_file.c` (`heap_relocate_workspace_lobs`)
- `/home/vimkim/gh/cb/CBRD-27892/src/base/memory_hash.c`
- `/home/vimkim/gh/cb/CBRD-27892/src/executables/csql.c`
- `/home/vimkim/gh/cb/CBRD-27892/src/query/execute_schema.c`
- `/home/vimkim/gh/ctp/cubrid-testtools/CTP/shell/init_path/init.sh`
- `/home/vimkim/gh/ctp/cubrid-testtools/CTP/shell/init_path/cubrid`
- `/home/vimkim/gh/ctp/cubrid-testtools/CTP/shell/init_path/shell_utils.sh`
- `/home/vimkim/gh/my-cubrid-skills/cubrid-common/references/testcase-lifecycle.md`
- `/home/vimkim/gh/my-cubrid-skills/cubrid-common/references/squash-message.md`
