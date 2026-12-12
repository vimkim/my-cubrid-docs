The TC and the CI evidence give no reason to block #9103 or #5657. The new TC ran and passed in the CI run on the exact PR head, and every failing suite fails the same way on develop at the merge-base. Two things are open: one unrun shell shard, and the TC's claimed before-fix result does not reconcile with its own description.

# Reviewer report: TC + CI evidence for CUBRID/cubrid#9103 and CUBRID/cubrid-testcases-private-ex#5657

I reviewed only. I did not post, push, rerun CI, start servers or create databases. All raw output is under `<run>/reviewer-tc-ci/` (called `$E` below).

## 1. Pinned identities (verified)

- **Engine worktree:** `/home/vimkim/gh/cb/CBRD-28304`, HEAD is `01722a217c5c1566ffe5d3b76c603362090a7f1d`.
  - `git merge-base 01722a217c 7ee2c5f87b` returns `7ee2c5f87b558abecb5881f6192640bdbadf8ccc`.
  - `gh-pr-info` reports PR #9103, OPEN, base `develop`, head `CBRD-28304-restore-u-newvol`, headRefOid `01722a217c…`. It is a merge commit of develop `7ee2c5f87b` into the PR branch.
- **TC worktree:** `/home/vimkim/gh/cb/CBRD-28304-pr-5657`, HEAD is `3043eff084023c5cee5b5924ed0f1ae970dd3635`, and the status is clean.
  - The merge-base with `ff95c088506b…` is `ff95c088506b9e9a7b11d7cbbb20bf7a06e3a172`.
  - `git diff --stat` shows one file changed, `shell/_06_issues/_26_2h/cbrd_28304/cases/cbrd_28304.sh`, +147.
  - Commits since base: `7ad75aa4aa` (bot init), `372c690ae4` (Add shell testcase…), `2dfde61a4d` (Revise testcase…), `3043eff084` (merge of develop `ff95c088506b`).
- **TC PR #5657:** OPEN, not draft, MERGEABLE, headRefOid `3043eff084…`. The paired public PR CUBRID/cubrid-testcases#4914 is an open Draft whose branch has zero file changes against its develop base (`$E/tc-public-compare.json`).
- **Jira CBRD-28304:** Type "Correct Error", planned version guava. The placement `_06_issues/_26_2h/cbrd_28304/cases/cbrd_28304.sh` is therefore correct (`$E/jira-CBRD-28304.md`).

## 2. Rules checker

I used the exact command from the task. The path exists at `/home/vimkim/my-cubrid/bin/cubrid-tc-rules-check`.

```
cubrid-tc-rules-check 3043eff084023c5cee5b5924ed0f1ae970dd3635 (3043eff084) vs ff95c088506b9e9a7b11d7cbbb20bf7a06e3a172 (merge-base ff95c08850)
skipped: shell/_06_issues/_26_2h/cbrd_28304/cases/cbrd_28304.sh: rules not implemented for this suite
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 1 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

- **`--json`:** exit 0, `result: PASS`, `checked_files: 0`, `skipped_files: 1`. Saved as `$E/rules-check.txt` and `$E/rules-check.json`.
- **Meaning:** the checker does not check shell TCs at all, so "PASS" says nothing about this file. The "rulebook-missing" warning is about the sql rulebook and is irrelevant here.
- **Author's `tc-shell-rule-check 0`:** that tool is not on PATH and was not found anywhere on the host. That claim is unverifiable by me.
- **Other static checks:** `bash -n` returns 0.
  - `shellcheck` returns style and info items only. Its SC1087 "errors" on `"/^$db[[:space:]]/…"` are false positives, because in bash that is `$db` followed by a literal bracket expression.
  - The one substantive hit is SC2164: `cd $vol_a` at line 89 and `cd $cur_path` at line 91 have no `|| abort`.

## 3. Rulebook read

I read `AGENTS.md`, `shell/AGENTS.md`, `shell/rules/test-perspectives.md` and `shell/rules/writing-rules.md` with the Read tool. Rules the TC meets:

- **Script form:**
  - Line 1 is `#!/bin/bash`.
  - A quoted `:<<'DESCRIPTION'` block names CBRD-28304 and states the expected before and after results.
  - It sources `init.sh` and calls `init test`.
  - Both heredocs have quoted delimiters.
  - It is Linux-only.
- **Environment and cleanup:**
  - It uses `cubrid_createdb` with 20M volumes.
  - It puts work directories in `cases/`.
  - It has no sleeps, no fixed ports and no permission-dependent checks.
  - Commands that can prompt get `< /dev/null`.
  - The cleanup order is stop, deletedb, remove files, `finish`, and `cleanup` also runs at the start.
- **Verdicts:**
  - The abort path ends with `write_nok`, cleanup, `finish` and `exit 1`.
  - There is no `exit` at the normal end.
  - Every verdict carries a message.
  - Counts use `-eq` after being put into a variable, and the spacedb grep is anchored.
- **Runtime:** it took 18.9 s in the CI debug run.

## 4. TC findings

| ID | Priority | Location | Rule cited | Finding and evidence |
|---|---|---|---|---|
| T-1 | P2 | description block `cbrd_28304.sh:21-24`, plus checks at lines 114-143 | `shell/AGENTS.md`: "For a bug fix, run the TC on a develop build without the engine fix and on a build with it, and write both results in the TC PR. A TC that passes without the fix does not take the bug path." | **The claimed before-fix result does not reconcile with the TC and the Jira reproduction table.** The block predicts that 5 of 6 checks fail before the fix: [1-2], [1-3], [1-4], [2-1], [2-2]. Both PR bodies claim "debug NOK 3, OK 3". The Jira table shows pre-fix keepA gives restoredb rc=0, so [1-1] passes before the fix. Pre-fix rmA on debug is rc=254 and a half-restored database with 1000 rows, so [2-1] and [2-2] fail. Pre-fix keepA opens A's x001 and gives "Unable to mount" once A is gone, so [1-3] and [1-4] fail. That is at least 4 NOK and at most 2 OK, not 3 and 3. No raw pre-fix `.result` is attached, and no run of the TC on a no-fix build exists in CI (`$E/tcc-history-cbrd_28304.txt` shows 1 execution, on the fixed head). Level 2, source and Jira only, and **unproven**. Needed: the raw pre-fix `cbrd_28304-N : OK/NOK` lines, or a runtime replay on a no-fix build. |
| T-1a | P3 (part of T-1) | `:119` | `shell/AGENTS.md`: "A TC that passes without the fix does not take the bug path." | [1-2] compares only bytes (`cmp -s x001.orig vol_a/x001`). Before the fix the redo reformats x001 and replays the logged pages, so the bytes may come out identical. The author's own note says the engine rewrote it (mtime changed) but never says the content differed. The strong discriminators for scenario 1 are [1-3] and [1-4]. Suggestion: also compare `stat -c '%i %Y %s'` taken before and after. |
| T-2 | P3 | TC PR body and whole script | `test-perspectives.md`: "Cover every scenario and acceptance criterion of the issue, and write in the TC PR why you leave any of them out." Also: "Add scenarios with invalid inputs and boundary values next to the valid ones." | The two Jira acceptance criteria (rmA and keepA) are covered. The PR adds behaviours the TC does not run, and the TC PR says nothing about the omissions: two `addvoldb` calls (x001 and x002, author-run only), a volume added with `-F` in a third directory (the Jira ANALYSIS question), a no-`addvoldb` or no-`-u` control, restoring into a root directory (commit 1b124b45ba), the `-124` name-collision stop, header-name overflow, and the `fileio_format` failure stop (gdb-only). The release build is also author-run only, because CI shell shards run `BUILD_MODE=debug`. |
| T-3 | P3 (merge prep) | TC PR #5657 title, currently "[CBRD-28304] Draft: TC changes for PR CUBRID/cubrid#9103" | `shell/AGENTS.md`: "Before the Draft TC PR … merges, replace its default title with one that follows the rule above and holds no `Draft: TC changes for PR`." | The title still contains the default text. It needs a proper title before the final merge handoff. |
| T-4 | P3 | `:108`, `:110`, `:146`, `:42-46` | `writing-rules.md`: "Remove the files the TC created with `rm -f` after its last check." Also: "Keep each TC atomic, so that it affects neither the TC before it nor the TC after it." | The 20 MB `x001.orig` is removed only at line 146, after `cleanup`. Neither `cleanup()` nor `abort()` removes it. The abort at line 110 ("databases.txt was not changed") runs `cleanup; finish; exit 1` and leaves it in `cases/`. The normal path is clean. |
| T-5 | P3 | `:58`, `:68` | `test-perspectives.md`: "Compare string and binary values themselves, not their length or row count." | The post-restore data check is only `count(*) = 31000`. Suggestions: add `sum(id)` and a distinct-value count or sample rows. Optionally add `cubrid checkdb $db`, which would validate the volume chain and headers the PR rewrites. |
| T-6 | P4 | commits `372c690ae4`, `2dfde61a4d` | `shell/AGENTS.md`: "…write in each message why the change is needed and what it changes." | Both messages are subject-only with an empty body. The prefixes "Add shell testcase for" and "Revise testcase for" are correct. |
| T-7 | P4 | `:90`, `:89`, `:91` | `test-perspectives.md`: "Check that each setup step succeeded before the main check." | The `cubrid_createdb` result is not checked and has no `< /dev/null`. Failure is caught only indirectly by the server-start check at line 92, so the message would blame the server start, not createdb. `cd $vol_a` has no `|| abort` (SC2164). |
| T-8 | P4 | `:93`, `:99` | `writing-rules.md`: "Remove unused code, unused files, and repeated steps before the PR." | `< /dev/null <<'EOF'` on `csql` is dead code, because the last redirection (the heredoc) wins. |
| T-9 | P4 (info) | `:31`, `:36`, `:44`, `:109-110` | `writing-rules.md`: "Leave the CUBRID install … in place." Related: "Bad TCs" cbrd_24404, which edits a shared conf with `sed -i`. | The TC edits the shared `$CUBRID_DATABASES/databases.txt` with `sed -i` and no backup. It restores by deleting its own entry, via `cubrid deletedb` plus the belt-and-braces `sed` at line 44. The rulebook's backup rule names only the three conf files, so this is not a violation. It builds `vol_a` and `vol_b` from `pwd`, which is the logical path, while the engine records the physical path. If a VM-daily checkout path goes through a symlink, `sed` would not match. Line 110 then aborts with a false NOK, so it fails closed, never open. 38 other shell TCs rely on `$CUBRID_DATABASES`. |

### Bug-path and flakiness assessment

**Bug path.**
- Setup is abort-guarded: server start, backupdb, addvoldb, `x001` exists in `vol_a` before the move, and `databases.txt` points to `vol_b`.
- The backup precedes `addvoldb`, so x001 is only in the log.
- The assert at `log_recovery.c:7080` that the author cites pre-fix proves the log carries page redo for volume 1.
- The TC checks the restored result by a data query, as `test-perspectives.md` asks.

**Determinism.**
- No sleeps, no timestamps and no mtime or size comparisons.
- Paths come from `pwd`, and the `x001` naming is asserted in setup.
- The row count is exact (1000 + 30000).
- The TC needs no ports and no root.

**Footprint.** Roughly 200 MB of temporary data, from the volumes, the backup, the saved logs, the `x001.orig` copy and the restored directory. That is acceptable on tmpfs and disk, and it ran in CI.

**Checks that would fail before the fix, by source and Jira only (level 2):**
- Strong: [1-3], [1-4], [2-2], and [2-1] on debug.
- Non-discriminating before the fix: [1-1].
- [2-1] on release is also non-discriminating, since Jira shows rc=0 there.
- [1-2] is uncertain (T-1a).

## 5. CI evidence for the engine head

**What run 48518628277 tested.**
- **Trigger:** `event=issue_comment` (a `/run` comment). The `headSha dd84074ab8` is the workflow-definition ref (a develop commit), not the tested code.
- **Gate log:** `resolved: event=issue_comment sha=01722a217c5c1566ffe5d3b76c603362090a7f1d pr=9103 suites=["medium","shell","sql","sql_by_cci"]`.
- **Build logs:** `[checkout] cubrid @ 01722a217c5c1566ffe5d3b76c603362090a7f1d` in both `build (release)` and `build (debug)`, which succeeded. The medium, shell and sql shards run the debug build, and the sql_by_cci shards run release.
- **Plan log:** `[checkout] cubrid-testcases-private-ex @ tc/pr-9103 -> 3043eff084023c5cee5b5924ed0f1ae970dd3635` (exactly the reviewed TC SHA). The public repo used `tc/pr-9103 @ 2dc638a0f567`, an empty merge of develop `f62f7693aa`. `cubrid-tcc failures --run` independently reports `engine_sha=01722a217c5c…`, `testcase_sha=3043eff084…`, `testcase_branch=tc/pr-9103`, `build_mode=debug` for shell.
- **Re-runs:** only attempt 1 exists, so no failed shard was ever re-run.

**Baseline run.** `cubrid-ci collect-base` found gha-ci run 48580344472 on the merge-base commit `7ee2c5f87b` itself. All four suites FAILED there too. Its shell TC revision is `ff95c088506b`, the TC PR's base, so for shell the only difference is the new TC. Raw data is in `$E/ci-data-base/` and `$E/tcc-failures-base-run.json`. The comparison is in `$E/attribution-pr-vs-base.txt`.

### Attribution table

| Test | Suite | Classification | Evidence |
|---|---|---|---|
| `shell/_06_issues/_26_2h/cbrd_28304/cases/cbrd_28304.sh` (**new TC**) | shell, shard 43 | **PASSED** on debug, 6 of 6 verdicts OK, 18.85 s | `$E/runlogs/31_shell _ shard shell 43.txt:1089 [OK]`. `$E/evidence-fail/shard43-feedback.log:347-353` lists `cbrd_28304-1…6 : OK` for [1-1], [1-2], [1-3], [1-4], [2-1], [2-2]. `$E/evidence-fail/shard43.xml` shows no `<failure>`. TCC history: PASS, engine `01722a217c5c`, TC `3043eff08402`. |
| 78 shell TCs of **shard 28** (list in `$E/evidence-plan/shard28.list`) | shell | **NOT RUN, CI infrastructure failure** (not a test result) | Shard 28 died in 40 s: `Failed to create token for "CUBRID/cubrid-testcases-private-ex" … no healthy upstream` (HTTP 503 from the GitHub API) in `create-github-app-token`, then "no CTP result file: the tests did not run" (`$E/runlogs/56_shell _ shard shell 28.txt:548-583,776`). This is why `test_shell` is `job_level_failure` and `cubrid-ci collect` could not collect it. All 77 of those TCs that also ran in the baseline passed there. TCs in the unrun shard that touch the affected area: `_06_issues/_20_2h/cbrd_23642` (`backupdb` then `restoredb -d … -u`), `_01_utility/_15_backupdb/itrack_10001`, `_05_addition/bug_xdbms_sus604` (backupdb), `_38_fig/cbrd_24583` (addvoldb usage), `_06_issues/_14_2h/bug_bts_15260` and `_17_1h/cbrd_20644` (spacedb), `_26_2h/cbrd_28196` and `_14_2h/bug_bts_14018` (checkdb). **These are the coverage gap for this PR.** |
| `shell/_06_issues/_26_2h/cbrd_28399` | shell, shard 42 | Already failing on develop; unrelated | Also NOK in baseline run 48580344472 (shard 21). Verdicts 4, 7, 10 and 13 are NOK ("a request of 12400 bytes expected", malloc failsize shim). tc-health: `untriaged_repeated`, 243 fail / 227 pass over 122 PRs in 14 days. TCC history shows 259 earlier failures over 219 engine commits. The TC was revised on develop by TC PR #5758 (CBRD-28312, merged 2026-12-11), after this run. |
| `shell/_06_issues/_14_2h/bug_bts_14288` | shell, shard 45 | Flaky; unrelated | A `tranlist` and killtran output race (diff of "Tran index" lines). It passed in the baseline run. TCC shows FAIL on develop commit `84b3d7c497` (TC `ff95c088506b`, run 48580350764), on other PRs (#8845, #8323) and on 2026-10-22. tc-health: `lax_flaky`, 5 failures in 1804 runs. No backup, restore or volume involvement. |
| `medium/_02_xtests/cases/6670.sql`, `num_minmax.sql`, `test_to_number_QA.sql` | medium, shard 00 | Already failing on develop; unrelated | The identical 3 TCs fail in baseline run 48580344472 (`$E/attribution-pr-vs-base.txt`). Float and numeric precision diffs, for example `1.11111111E12` versus `1.1111111E12`. tc-health: `flaky`, 131 failures in 14 days across 72 PRs. |
| 157 distinct sql TCs (149 flaky, 6 lax_flaky, 2 `untriaged_repeated`: `sql/_13_issues/_26_2h/cases/cbrd_28643.sql` and `cbrd_28680.sql`) | sql, shards 01-09 | Already failing on develop; unrelated | The PR-run failing set equals the baseline set exactly (157 of 157, 0 PR-only, 0 base-only). Both runs show the same `test_sql` "result identity mismatch: shard 01 JUnit omits 19 testcases" collection warning (`$E/cubrid-ci-collect.json`). Details in `$E/tc-health-pr-9103.txt`. |
| 2006 sql_by_cci failures out of 18038 | sql_by_cci, all 10 shards | Already failing on develop; unrelated | The PR run has 2006 failures and the baseline has 2006, with an identical name set (0 PR-only, 0 base-only), from both `summary.json` files. Example diff: bit and varbit results `true` versus the expected `10`. |
| `shell/_06_issues/_26_2h/cbrd_27287` | shell | Baseline-only failure, flaky | It failed in the baseline run but passed in the PR run. It is not a PR failure. |
| **Check TC PRs** | PR check | **Expected while TC PRs are open** (TC Merge Gate) | `##[error]TC Merge Gate FAILED — TC changes are not on TC develop yet` (`$E/logs/check-tc-prs-job.log:557`, run 48707321971). TC PR #5657 is OPEN and mergeable, and the public draft #4914 is OPEN and empty. Per the user's policy these stay open until the final `/cubrid-pr-merge` handoff. |

**tc-health verdicts (informational).**
- `cubrid-tc-health pr 9103 --head 01722a217c…` reports `head_matched: true`, `all_pr_unrelated: true`, `force_merge_eligible: true` and `blocking_cases: []`. The 162 failures split as 152 flaky, 7 lax_flaky, 3 untriaged_repeated, 0 likely_new, 0 known_blocker and 0 rebase-fixable.
- `cubrid-tcr unblock --pr 9103` lists everything as "UNCLASSIFIED (needs analysis)", because no TCR rules or signatures exist for these. That is a registry gap, not new evidence.

## 6. Unresolved questions

1. T-1 is the main open question: which of the 6 verdicts are NOK before the fix. I need the pre-fix `.result` from the author, or a no-fix runtime replay by the coordinator.
2. I did not independently run the TC pre-fix or post-fix (runtime is the coordinator's). The post-fix pass rests on the CI log (level 5, debug only). Release is author-claimed only.
3. Shard 28 never ran, so `cbrd_23642` (`restoredb -u -d`) has no evidence on this head. Its baseline pass is on the pre-PR engine. A shard-28 rerun would close this gap; I did not rerun CI.
4. Whether `spacedb` output differs between debug and release. The author reports release OK 6 (unverified here).
5. The TC branch is 33 commits behind TC develop now (`compare … behind_by 33`). That is normal drift and needs no action unless either branch is re-merged, in which case the rulebook says merge into both.

## 7. Coverage and budget

- **Coverage:** complete for the assigned scope: pinned identities, the four rulebook files, the checker in both modes, the TC read line by line against the rules, the CI revision provenance, failure attribution for all four suites, the same-commit baseline comparison, TC PR state and Jira. Partial for runtime. No servers or databases were created, so no pre-fix or post-fix replay was done.
- **Budget:** completed within roughly the bounded target. No checkpoint was needed.
- **Evidence directory:** about 668 MB, dominated by `ci-data-base/` (409 MB), `ci-data/` (110 MB) and the unzipped run logs in `runlogs/` and `baseline-runlogs/`. These can be deleted after the coordinator copies what it needs.
- **Key files in `$E`:**
  - `rules-check.txt`, `rules-check.json`
  - `shellcheck.txt`, `bash-n.txt`
  - `gha-run-48518628277.json`
  - `cubrid-ci-status.txt`
  - `cubrid-ci-collect.json`, `cubrid-ci-collect-base.json`
  - `tc-health-pr-9103.txt`, `tc-health-pr-9103.json`
  - `tcc-failures-run.json`, `tcc-failures-base-run.json`
  - `attribution-pr-vs-base.txt`
  - `shell-tcs-not-run-in-pr-run.json`
  - `evidence-plan/shard28.list`
  - `evidence-fail/shard43-feedback.log`
  - `tcc-history-cbrd_28304.txt`, `tcc-history-bug_bts_14288.txt`
  - `logs/check-tc-prs-job.log`
  - `jira-CBRD-28304.md`