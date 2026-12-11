# Reviewer report: `tc` specialist for CUBRID/cubrid-testcases-private-ex#5481 (engine PR CUBRID/cubrid#8974, CBRD-28600)

**Verdict.** I found no P2. I could not run the TC (as instructed), so every claim about how it behaves at runtime comes from source reading or CI evidence, not from my own run. By source reading, the TC meets the rulebook and exercises the bug path. The head side is confirmed by CI: it passed on optdebug. The base-NOK side rests on the author's and Jira's reports, plus my source trace. I have six P3 and a few nit findings. Most are low cost to fix, and TC-1 to TC-3 are the ones worth acting on.

## 1. Pinned identity (verified)

- Worktree: `/home/vimkim/gh/cb/CBRD-28600-pr-5481`, HEAD is `d162bbda8693928579637fd11d72a232320d613f`, and the status was clean.
- Merge-base `57e5665dbe5ce3f5588c89c25493c22f243e3173` exists as a commit (`[CBRD-28482] ... (#5240)`).
- `git diff --stat` between the two SHAs shows exactly one new file, `shell/_06_issues/_26_2h/cbrd_28600/cases/cbrd_28600.sh`, with 102 insertions.
- The PR (via `gh pr view`) is base `develop`, head `tc/pr-8974`, `headRefOid` equal to the pinned head, state OPEN, `isDraft: false`. It has two commits: the bot init commit and the author commit.
- Engine tree `/home/vimkim/gh/cb/CBRD-28600` is at `8a56c87175`. Its diff against `8af5558c64` is the 4-line change in `catalog_class.c` that removes the assert. On base that assert is at line 3371.
- **Environment quirk:** this "TC worktree" belongs to the engine repo's git database (`--git-common-dir` is `/home/vimkim/gh/cb/cubrid/.git`). Its `origin` is `https://github.com/CUBRID/CUBRID`, so `origin/develop` is the engine's develop, not the TC repo's.

## 2. Rulebooks read

I read all four files with the Read tool: `AGENTS.md`, `shell/AGENTS.md`, `shell/rules/test-perspectives.md` and `shell/rules/writing-rules.md`. I also read the neighbors `cbrd_28103.sh` and `cbrd_27965.sh` and skimmed the `cbrd_26915` header.

## 3. Rule checker

**Run A**, exactly as specified (`--base origin/develop`):
```
cubrid-tc-rules-check: no merge-base between origin/develop and d162bbda8693928579637fd11d72a232320d613f
EXIT=2
```
`--json` printed `{"schema_version": 1, "result": "ERROR", "error": "no merge-base between origin/develop and d162bbda..."}` with exit 2. The cause is the `origin` quirk above, not a problem in the PR. This is a second tooling issue, separate from failure-tracker #84. The `--branch <SHA>` form itself worked.

**Run B**, with the pinned merge-base SHA as `--base`:
```
cubrid-tc-rules-check d162bbda8693928579637fd11d72a232320d613f (d162bbda86) vs 57e5665dbe5ce3f5588c89c25493c22f243e3173 (merge-base 57e5665dbe)
skipped: shell/_06_issues/_26_2h/cbrd_28600/cases/cbrd_28600.sh: rules not implemented for this suite
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 1 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
EXIT=0
```
The `--json` run gave `result: PASS`, `checked_files: 0`, `skipped_files: 1`, exit 0. So the checker gives no signal on this TC. The review below is manual.

Other static checks: `bash -n` passes. `shellcheck` reports only info and warning items (unquoted `$db` and `$2`, `cd` without `|| exit`) that the neighbor TCs share. The file has no CR and no trailing whitespace. Its mode is 100755 while both neighbors are 100644, which is harmless.

## 4. Per-rule findings

| Rule | Result |
|---|---|
| Path `_06_issues/_26_2h/cbrd_28600/cases/cbrd_28600.sh` | OK. `cubrid-jira search CBRD-28600` shows Type = Correct Error, and today is 2026-12-11, so `_26_2h` is right. |
| Line 1 shebang, DESCRIPTION block on line 2, quoted delimiter, issue key, test text | OK. The block matches what the script does (6 verdicts). |
| `. $init_path/init.sh`, `init test`, no Windows code, no version checks | OK |
| `cubrid_createdb` with `--db-volume-size=20M --log-volume-size=20M`, SA only, no server, no conf edits, no `/tmp` | OK |
| Heredocs `<<'EOF'` quoted, `< /dev/null` on compactdb/checkdb/deletedb, no background processes | OK |
| Every path reaches `write_ok` or `write_nok` | OK |
| Abort path ends with `write_nok`, cleanup, `finish`, `exit 1`; no `exit` at the normal end | OK |
| Leftover removal before createdb, then deletedb, `rm -f`, `finish` | OK. The `cd ..` runs before any abort or cleanup, so `rm -rf $db` runs in `cases/`. |
| Setup success checked | OK. csql stops at the first error and exits nonzero (`csql_execute_statements` goes to `error` and returns 1), so the `rc` check on the setup script is meaningful. |
| Answer file | Not needed. All verdicts use an exit code or a one-line grep, and there is no `compare_result_between_files`. The rule says to use grep for a line or two of result. |
| `[ ${cnt:-0} -eq 1 ]` unquoted, three places | Violates the letter of the quoting rule (nit TC-6). No effect, because `grep -c` prints one integer. |
| Verdict label and failure info | The compactdb NOKs carry the exit code and any assert line. The others pass the log file. This is mostly OK, but see TC-7. |
| Single scenario, one TC, no split needed | OK |

**Header, naming and cleanup details.** The TC has a header and cleanup at the same quality as its two neighbors.

**csql output format (cleared).** I read line-mode output from `csql_result.c:881-889`. It prints `<%05d>`, one space, then the column name left-justified, then `: ` and the value, with no trailing whitespace. For `as r` the line is `<00001> r: '1:null'`, and for the counts it is `<00001> r: 4`. Both grep patterns match exactly one line. csql does not echo the statement text, so there is no false match from the query. String values are quoted, as the neighbors' `sql_column` expectations show. Anchoring would be tidier, but nothing here can false-match (nit TC-6).

**`write_ok` and `write_nok` (cleared).** The local CTP copy (`/home/vimkim/CTP/shell/init_path/init.sh`) returns 0 from both, so the `A && write_ok || write_nok` idiom cannot fire both. Its `write_nok <file>` form copies the file into `.result`. The CTP `cubrid` wrapper only intercepts `deletedb`, `server` and `checkdb`. For `checkdb` it preserves the exit code and the output.

## 5. Bug-path adequacy

**Evidence: level 3 (source path argument), plus level 5 from CI on head. The base-NOK side is author/Jira-reported and not reproduced by me.**

The path I traced from the engine tree at `8a56c87175`:

1. `drop table p` leaves `_db_domain.class_of` (the domain row of `b.o`) pointing at the deleted `p` class row. `sm_delete_class_mop` does no cleanup of other classes' domains, and `tp_domain_filter_list` only filters in memory.
2. SA `compactdb -S` is implemented in `src/executables/compactdb.c`. Pass 1 calls `process_class` for every class except the root, including system classes (line ~248). `process_value` nulls a reference whose target is gone. `disk_update_instance` then rewrites the `_db_domain` row through `desc_obj_to_disk`.
3. `object_disk_size` (`load_object.c:222-280`) starts at 1-byte offsets and grows only when the size exceeds 127. A `_db_domain` row is about 16 bytes of header, 32 fixed bytes (`object_of`, `data_type`, `prec`, `scale`, `code_set`, `collation_id`, `class_of`) and 3 variable columns that are NULL or empty here. That totals roughly 55 to 70 bytes, so it gets 1-byte offsets. This is the catalog row in question. The catalog's own writer always uses 4-byte offsets.
4. After the instances of a class are processed with no failed objects, `process_class` calls `catalog_drop_old_representations` and then `sm_destroy_representations(class_)`. That calls `au_fetch_class_force(..., AU_FETCH_UPDATE)`, which calls `locator_update_instance` and `ws_dirty`, so the class is dirty.
5. The pass-1 `db_commit_transaction()` flushes the dirty class `b` through `locator_update_force` on the root-class path, which calls `catcls_update_catalog_classes`. Then `catcls_update_instance` reads the old `_db_class`, `_db_attribute` and `_db_domain` rows with `catcls_get_or_value_from_record`, which reaches `catcls_get_or_value_from_buffer`. On base that function asserts `offset_size == 4 || 2` at line 3371, so a 1-byte row aborts.
6. The Jira reporter's gdb backtrace matches this chain exactly. It shows `locator_all_flush` to `xlocator_force` to `locator_update_force` to `catcls_update_catalog_classes("dba.b")` to `_db_attribute` to `_db_domain` to the assert, with `offset_size = 1`.

**The setup in the TC is the Jira repro verbatim.** The extra checks mean the later steps also read the rewritten row. The ALTER, DROP and second compactdb steps matter on head: they re-read a committed 1-byte row. On base the first compactdb aborts and the transaction is recovered away, so the rewritten row is rolled back. That is why the author's table shows only the two compactdb verdicts NOK on base. The DROP step goes through `catcls_delete_instance`, which reads the same function.

**Head side, confirmed.** `cubrid-tcc evidence --execution 251355` returned the optdebug result XML from run 47455359057, engine `8a56c8717501`. The case `cbrd_28600.sh` ran in `linux_shell_64bit_optdebug.xml` with no failure element, in 10.4 s. `gha-ci.yml` confirms the shell suite uses `build_mode: debug` with `-m optdebug`, so assertions are on in CI. It passed twice (snapshots 251355 and 252172).

**Why `v1 bit varying` is there.** It comes from the Jira repro. Jira states that without it the failure does not reproduce, and it lists the cause as an open ANALYSIS item. I did not find the reason in source. The TC copies it faithfully but does not say it is required (see TC-4).

## 6. Candidate findings

**TC-1 — P3: no verdict proves the bug path was reached.**
- Location: `cbrd_28600.sh` lines 47 and 75-76 (`check_compactdb`, first call).
- Failure: the compactdb verdicts check only the exit code, so the TC passes whenever compactdb does not abort. It cannot tell whether the `_db_domain` row was rewritten at all.
- Why it matters: the dependence on `v1` is unexplained in Jira, so the TC could silently stop covering the bug if the setup stopped producing the dangling row. That would be a quiet regression of the TC.
- Rule: `test-perspectives.md` "Put evidence that the TC reached the bug path into a verdict".
- Fix direction: run the first compactdb with `-v`. The SA `process_class` prints `Class _db_domain`, then `Updating object.` once for each updated object (`compactdb.c`, messages 14 and 17). Add a verdict that the `Class _db_domain` section of the first run's log contains `Updating object.` (for example with `awk '/^Class /{c=$2} /^Updating object/{n[c]++} END{exit !n["_db_domain"]}'`). Jira notes the release build's `-v` output shows this once.
- Evidence level: 2. Not executed by me.
- Coordinator replay: run the setup, then `cubrid compactdb -S -v db28600` on head, and check the output.

**TC-2 — P3: the Jira "third compactdb" acceptance criterion is not covered or explained.**
- Location: the sequence at lines 75-99.
- Failure: the Jira comment lists, among the post-fix checks, `checkdb`, `select k, o from b`, the `db_attribute` count after ALTER, "a third compactdb", and DROP TABLE b. The TC runs two compactdb calls and no third one after ALTER. The TC PR body carries no note on the omission.
- Rule: `test-perspectives.md` "Cover every scenario and acceptance criterion... write in the TC PR why you leave any out".
- Fix direction: add `check_compactdb "compactdb 3" third` after the ALTER and before the DROP (one line, about two seconds), or record the omission in the PR.
- Evidence level: 2.

**TC-3 — P3 (unverified): no client-server mode scenario.**
- Rule: `test-perspectives.md` "feature works in client-server and standalone mode, run the scenario in both".
- Source argument: `compactdb -C -d` (`compactdb_cl.c`) calls `sm_destroy_representations` for classes marked `COMPACTDB_REPR_DELETED` and then commits. That should flush `b` the same way. The server-side rewrite in `compactdb_sr.c` goes through `locator_attribute_info_force`. That path uses `heap_attrinfo_get_record_header_size`, which also picks 1-byte offsets for small rows. So CS mode with `-d` may reach the same assert, inside `cub_server`. CS mode without `-d` would not flush the class.
- Status: unproven. I did not run anything.
- Cheapest decisive check, on a base debug or optdebug build with the same setup: `cubrid server start db28600; cubrid compactdb -C -v -d db28600 < /dev/null; echo rc=$?; cubrid server stop db28600`. If it asserts on base and passes on head, a CS scenario is warranted. If it passes on base, there is no CS finding.

**TC-4 — nit: the DESCRIPTION does not say which setup elements are essential.**
- Location: lines 12-14 and 66-68.
- Failure: `v1 bit varying` is needed per Jira, and `dont_reuse_oid` is part of the Jira repro, but the DESCRIPTION is silent on both. The "remove unused code" rule invites a future cleanup to drop `v1`.
- Fix direction: add one sentence to the DESCRIPTION, for example "BIT VARYING column and DROP are both required for the failure (CBRD-28600); do not simplify".
- Evidence level: 2.

**TC-5 — nit: `v1` is never read back.**
- Location: lines 69 and 82.
- Failure: compactdb rewrites `b`'s row (`o` becomes NULL) with `desc_obj_to_disk`. The row has a variable-length column, but nothing reads its value afterward, so a rewrite that corrupted `v1` would pass.
- Rule: "Check the result of a utility with a query on the data after it ran"; "Compare string and binary values themselves".
- Fix direction: also select `v1` in the check.
- Evidence level: 2.

**TC-6 — nit: grep and test style.**
- Location: lines 83-84, 90-91, 98-99.
- Failure: the patterns are not anchored to the `<NNNNN>` prefix, and `[ ${cnt:-0} -eq 1 ]` is unquoted. I found no false-match path, so no behavior depends on either.
- Fix direction: `grep -c '^<[0-9]*> r: ...'` and `[ "${cnt:-0}" -eq 1 ]`.

**TC-7 — P3 (low): the compactdb failure message loses the cause when there is no assert line.**
- Location: line 51.
- Failure: if compactdb fails for a reason other than the assert (for example `Only N out of M objects processed`, rc=1, which the engine's SA path can return), the NOK message ends with an empty `grep` result. `rm -f *.log` in cleanup then removes the log.
- Rule: "Pass `write_nok` the log file or a message that shows why".
- Fix direction: follow the neighbors, which use `$(tr '\n' ' ' < compactdb_$2.log)`, or call `write_nok compactdb_$2.log` when no assert line is found.
- Evidence level: 2.

**TC-8 — P3 (process, merge-time): TC PR title, body and commit message.**
- Title: the PR title is still the bot default, `[CBRD-28600] Draft: TC changes for PR CUBRID/cubrid#8974`. `shell/AGENTS.md` requires replacing it before merge with a title that has no `Draft: TC changes for PR`.
- Body: the PR body is the bot template. The rule asks for release/debug results and the base-versus-fix results in the TC PR. They are only in the engine PR body, which reports base debug and optdebug NOK, head debug 6 OK, head optdebug 6 OK five times in a row, and release 6 OK on both.
- Commit message: the message has an empty body and says `Add a shell testcase for ...` where the rule says `Add shell testcase for ...`. This matches recent merged titles, so I treat it as a nit.

**TC-9 — tooling, not a PR defect.** The checker cannot run with `--base origin/develop` in this worktree (see section 3), and it skips shell TCs, so its PASS means nothing for this PR. I suggest recording that the TC worktree's `origin` points at the engine repo.

## 7. Cleared risks (with limits)

- **Bug-path reach and head pass:** covered in section 5. I did not run the TC.
- **Dangling-reference read on head giving rc=1 (S_ERROR instead of S_DOESNT_EXIST):** the engine's SA `process_value` treats S_ERROR as "keep the reference" and counts a failed object, which would make compactdb return 1. CI and the author's runs show rc=0 on head. My static view is that no page allocation happens between the drop and the compactdb read. Residual flake risk is low.
- **Second compactdb as an independent check:** on head it re-reads a committed 1-byte row, so it adds real coverage. On base it only repeats the first, since the first run's changes are rolled back.
- **Root versus normal user:** no permission-dependent check in the TC.
- **Locale:** `cubrid_createdb` appends `$CUBRID_CHARSET`. The greps match ASCII data lines only.
- **`rm -rf $db` safety:** `db=db28600` is a literal assigned before the functions, never reassigned.
- **State left behind on failure:** `abort_test` and `do_cleanup` run `deletedb`, `rm -rf`, `rm -f *.log csql.err csql.access` and `finish`. The CTP `deletedb` wrapper reports any core or FATAL left by the base-side abort.

## 8. Open questions

1. Why the BIT VARYING column is needed (Jira ANALYSIS item 3). This is for the engine reviewer and the author. It bears on how robust the TC's reach is (TC-1, TC-4).
2. Whether the CS mode (`-C -d`) hits the same assert (TC-3).
3. An independent check of the base-NOK claim. See the command below.

## 9. Runtime commands for the coordinator

- **Base-versus-head TC run:** use the `cubrid-test-shell-run` skill on `shell/_06_issues/_26_2h/cbrd_28600` on a debug or optdebug build of base `8af5558c64` and of head `8a56c87175`. Expected on base: `cbrd_28600-1` and `-2` NOK, with `catalog_class.c:3371` in the message and rc 254, and four OK. Expected on head: 6 OK. Release builds give 6 OK on both and cannot separate the two.
- **TC-1 probe:** on a head debug build, with the setup done, run `cubrid compactdb -S -v db28600` and look for `Class _db_domain` followed by `Updating object.`.
- **TC-3 probe:** see the command under TC-3.

## 10. Coverage and budget

- **Coverage:** complete for the static review of the TC against all four rulebooks, the neighbor TCs, the CTP semantics and the engine bug path. Runtime is unexecuted by instruction. CI evidence was fetched read-only, with `gh pr view`, `cubrid-jira search` and `cubrid-tcc`. The Jira search cached its result under `/home/vimkim/.local/share/cubrid-jira/`.
- **Budget:** about 30 minutes of effort, no agents spawned. I created no TC files, databases or processes, and I did not modify the TC. My only scratch artifact is the fetched CI XML at `/mnt/nvme/data-5/tmp/claude-1000/s/653927027533/scratchpad/ev/optdebug.xml`.
