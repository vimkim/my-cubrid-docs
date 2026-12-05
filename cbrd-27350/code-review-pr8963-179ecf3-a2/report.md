# Code review (attempt 2): CUBRID/cubrid#8963 (CBRD-27350), a dedicated OOS row in `cubrid spacedb -p`

- **PR:** https://github.com/CUBRID/cubrid/pull/8963 (draft, author vimkim, base `develop`)
- **Reviewed snapshot:** base `a76b0c0f689b3148eb70d63901817872bfbdd3ce`, merge base `a76b0c0f689b3148eb70d63901817872bfbdd3ce`, head `179ecf35a19b2ee9cdfc90eee8f3d83e6928879b`. This is the same engine snapshot as [attempt 1](../code-review-pr8963-179ecf3/report.md).
- **Comparison:** `git diff a76b0c0f689b3148eb70d63901817872bfbdd3ce 179ecf35a19b2ee9cdfc90eee8f3d83e6928879b` (5 files, +255/−5, unchanged)
- **Linked TC PRs:**
  - CUBRID/cubrid-testcases-private-ex#5470: `tc/pr-8963` @ `ac00b0c2324bbeae64a2ed2c18d885f77b125393`. Attempt 1 reviewed `fc37d6c55a`; the branch has since gained 2 commits.
  - CUBRID/cubrid-testcases#4741: `tc/pr-8963` @ `df5252a0370d5380dd72eb720b2c7b25da3e86ae`, with no changes.
- **Review date:** 2026-12-05 (Asia/Seoul). Self-review gate of `cubrid-pr-flow`, attempt 2.

## Goal and result

Attempt 1 found no engine defect. It found three blocking findings, all on the TC side:

- **F1:** `cbrd_20644` failed 4 of its 15 verdicts on the PR head.
- **F2:** `cbrd_27350.sh` put command substitutions directly into `[ ]`.
- **F3:** TC PR #5470 lacked the evidence that the rulebook requires.

The engine head has not moved, so attempt 2 is a delta review of the TC fixes. It checks that each finding is fixed, that the fix does not weaken the checks, and that the changed TCs follow the shell rulebook.

All three findings are fixed:

- `cbrd_20644`: **15/15 OK** on the PR head, by a local native run at TC `ac00b0c23`.
- `cbrd_27350`: still **15/15 OK**, with no command substitution left inside `[ ]`.
- TC PR #5470: it now has a rulebook-conforming title and a body with all the evidence the rulebook requires.

No new defect was found.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. 0 blocking findings. The attempt 1 P3 findings M1 and M2 and the style notes still apply to the unchanged engine head. They are not blocking.
- **Follow-up review required:** no. A new engine head or new `tc/pr-8963` commits would need a delta review, which `cubrid-pr-flow` starts when the head moves.
- **Approval:** not submitted. The PR author is the authenticated account (vimkim), so the standing review-approval authorization does not apply.

## Resolution of the attempt 1 findings

### F1 [P2], `cbrd_20644` breaks on the PR head: **resolved**

- **Fix:** commit `74893e380`, `Revise testcase for cbrd_20644: check the new OOS row of spacedb -p apart from the other rows`.
- **Change:** `analyze_result` now moves the row that matches `^OOS ` to `file3.txt`, as it already moves the TEMP row to `file2.txt`. It then checks `$1==1 && $2>0 && $5>0` on that row: `file_count` is 1, and `used_size` and `total_size` are above 0. The other rows keep the rule that every value is above 0. The TC still has 15 verdicts, as the rule "Keep every verdict" requires.
- **Why the check is sound:**
  - The row label is at column 0 in the captured output, as in `OOS                          1               2.0 G   0.0 M   20.0 M   2.0 G` ([attempt 1 replay](../code-review-pr8963-179ecf3/evidence/replay-cbrd20644-sa.txt)). So `^OOS ` matches only that row.
  - After the TC strips the letters, the fields are `1 2.0 0.0 20.0 2.0`. `$5` is `total_size`. The only column it no longer checks is `file_table_size` (`$3`), which is 2 pages and prints as `0.0 M`. The description block states this premise.
  - `insert.sql` creates one table, `t1 (c1 int, c2 varchar(8000))`, so `file_count == 1` is the exact expected count, not a range.
  - The OOS check is in addition to the other checks, not in place of them. HEAP, INDEX and SYSTEM keep the strict rule.
- **Other changes in the same commit:** each one follows the rule that a changed TC is brought in line with the New TC section.
  - A quoted `:<<'DESCRIPTION'` block on line 2 names CBRD-20644 and CBRD-27350. It accounts for the 15 verdicts: 6 calls times (db, file), plus 3 volume verdicts for the calls without `-s`.
  - `[ $unit == 'PAGE' ]` becomes `[ "$unit" = "PAGE" ]`.
  - `cubrid service stop` becomes `cubrid server stop $db`, so the TC stops only the server it started (`cubrid server start $db`).
  - The cleanup is `cubrid deletedb`, `rm -rf $db`, `rm -f` of the work files, then `finish`.
- **Verification:** a native focused run (debug, engine `179ecf35a1`, TC `ac00b0c23`, clean tree) gave **15/15 OK**: [evidence/shell-cbrd20644-verify.txt](evidence/shell-cbrd20644-verify.txt) and [evidence/shell-cbrd20644-identity.txt](evidence/shell-cbrd20644-identity.txt). In attempt 1, the same engine with TC `fc37d6c55` gave 4/15 NOK.
- **Bounded weakness (not a finding):** on a build without the OOS row, such as develop, `file3.txt` is empty and the OOS check adds no line. This keeps `cbrd_20644` passing on develop while the TC and engine PRs merge. The new TC `cbrd_27350` checks 1 and 4 still catch a missing OOS row.

### F2 [P2, rulebook], command substitutions in `[ ]` in `cbrd_27350.sh`: **resolved**

- **Fix:** commit `ac00b0c23`, `Revise testcase for cbrd_27350: test variables, not command substitutions, in [ ]`.
- **Change:** checks 4, 8-12, 14 and 15 now store each substitution in a variable (`before_files`, `unit_rows`, `oos_files`, `oos_used`) and test `"${var:-}"`.
  - `check_eq` and checks 14 and 15 also need a non-empty actual value (`[ -n "${2:-}" ]`, `[ -n "${oos_used:-}" ]`). So two empty values, such as a missing OOS row compared with an empty `SHOW HEAP OOS` field, no longer pass as equal. This makes the checks stricter.
- **Verification:**
  - `grep -n '\[ [^]]*\$(' cbrd_27350.sh cbrd_20644.sh` finds nothing.
  - A native focused run gave **15/15 OK** ([evidence/shell-cbrd27350-verify.txt](evidence/shell-cbrd27350-verify.txt)).
- **Commit history:** the original `Add shell testcase …` commit was not amended, because that would need a force-push. Separate commits for new and revised TCs and the `Add`/`Revise` prefixes are kept.

### F3 [P2, rulebook], the evidence in TC PR #5470: **resolved**

- **Title:** `[CBRD-27350] Add a TC for the OOS row of spacedb -p and revise cbrd_20644 and issue_11161_volume`. It starts with the issue key and no longer holds `Draft: TC changes for PR`.
- **Body:** the Jira link is on the first line. The body also gives:
  - **Results on release and debug builds:** engine `179ecf35a1` and TC `ac00b0c23` gave `cbrd_27350` 15/15, `cbrd_20644` 15/15 and `issue_11161_volume` 7/7 on each build. It also gives the earlier 4/15 NOK of `cbrd_20644`.
  - **The new-feature rule:** with no OOS row on develop, `cbrd_27350` runs only on the build with the change.
  - **The answer-file change:** `issue_11161_volume` `test4`/`test5` (+ `_windows`) gain one line, `OOS 0 0 0 0 0`, after HEAP, because its `char(500)` rows stay inline. This is the line-level explanation that the rulebook asks for.
  - **The A/C a shell TC cannot cover, and why:**
    - The cross-build `HEAP = HEAP + OOS` comparison was checked in the engine PR.
    - The pack/unpack round trip is covered by `test_oos_spacedb`.
    - `SHOW HEAP OOS` and `diagdb -d2` are already compared with answers by `cbrd_26659_utility`.
- **Verification of the cited claims:**
  - `cbrd_26659_utility` does compare `show heap oos of …` (lines 110-127) and `diagdb -d 2` OOS ownership (description checks 14-17 and 20-22) with its answers. The CI analysis of run 47334819845 records it as PASS on this engine head.
  - The release results are the author's own runs ([review-fixes.md](../review-fixes.md)). The coordinator did not repeat them; see Coverage limits.

## Findings of attempt 2

None. The delta was checked against every *New TC* and *Changing an existing TC* rule that applies. The following candidates were considered and disproven:

- **`cubrid deletedb $db` without `< /dev/null`** (rule "Give `/dev/null` as stdin to each command that can ask for confirmation, such as … `deletedb`"):
  - `deletedb` in `util_sa.c:866` has no confirmation prompt, unlike `upgradedb_confirm`.
  - The rulebook's own cleanup examples use `cubrid deletedb $db` without a redirect.
  - The lines are pre-existing (`cbrd_20644.sh:126,153`).
  - Disposition: not a breach.
- **Unquoted `[ $temporary_temp -eq 0 ]`, `[ $check_vlume -eq 1 ]`, `[ -s $result_tmp ]` in `cbrd_20644`:** the rule covers command substitutions. These are internal variables set to constants or fixed file names in the same function. Not a breach.
- **The default database size of `cbrd_20644`:** the TC inserts about 2 GB, so it tests a large size, which is the allowed exception.

## Attempt 1 findings that remain (not blocking)

These come from the unchanged engine head. Details are in [attempt 1](../code-review-pr8963-179ecf3/report.md#p3-findings-not-blocking).

- **M1 [P3]:** CUBRID Manager (`cubridmanager` `f171973`) keeps only the INDEX, HEAP, SYSTEM and TEMP rows. It drops the OOS row safely, but OOS space disappears from CM. The follow-up belongs in cubrid-manager-server.
- **M2 [P3]:** the spacedb reply has no version or length check. 11.5 development builds from either side of this PR misparse each other. No released version is affected.
- **Style:** `test_oos_spacedb.cpp` hard-codes enum values. The pack/unpack round-trip test is not specific to OOS.

## Coverage and verification

Full table: [coverage.md](coverage.md).

| Check | Command / identity | Result |
|---|---|---|
| Engine head | `gh pr view 8963`: head `179ecf35a1`, base `a76b0c0f68`, both unchanged since attempt 1 | Engine conclusions of attempt 1 (R1 opus, R2 sonnet, ctest 3/3) carry over |
| TC delta | `git diff fc37d6c55 ac00b0c23` in private-ex: 2 files, +36/−9 | Reviewed in full (above) |
| `cbrd_27350` | native focused run, debug install `11.5.0.3239-179ecf3`, TC `ac00b0c23` | **PASS 15/15**, [evidence/shell-cbrd27350-verify.txt](evidence/shell-cbrd27350-verify.txt) |
| `cbrd_20644` | same | **PASS 15/15** (was 4/15 NOK), [evidence/shell-cbrd20644-verify.txt](evidence/shell-cbrd20644-verify.txt) |
| `issue_11161_volume` | same | **PASS 7/7**, [evidence/shell-issue11161-verify.txt](evidence/shell-issue11161-verify.txt) |
| TC format checker | `cubrid-tc-rules-check --repo <checkout> --pr 8963 --base origin/develop --fetch` on both TC repos | exit 0 for both; output below |
| PR CI | Run [47334819845](https://github.com/CUBRID/cubrid/actions/runs/47334819845) (TC `fc37d6c55`). The [CI analysis](../ci-analysis.md) has the details. Rerun [47475220588](https://github.com/CUBRID/cubrid/actions/runs/47475220588) (TC `ac00b0c23`, `/run rerun 47334819845`): its status is in the next column. | 47334819845: `cbrd_20644` NOK (= F1, now fixed). `tran_info` (CBRD-28598, flaky), `cbrd_28270` S1 and `cbrd_28239.sql` (develop answer drift) are unrelated to this PR. Rerun result: still running when the review was published. Shards `shell 00`, `sql 00` and `sql_by_cci 00` were `in_progress`, and `medium` passed. `cubrid-pr-flow` tracks the result through request 203, separately from this verdict. |

### `cubrid-tc-rules-check` output

```
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/develop --pr 8963 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8963 (df5252a037) vs origin/develop (merge-base 8cb80a6046)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases-private-ex/develop --pr 8963 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8963 (ac00b0c232) vs origin/develop (merge-base c639862082)
skipped: shell/_06_issues/_17_1h/cbrd_20644/cases/cbrd_20644.sh: rules not implemented for this suite
skipped: shell/_29_features_920/issue_11161_volume/cases/test4.answer: rules not implemented for this suite
skipped: shell/_29_features_920/issue_11161_volume/cases/test4_windows.answer: rules not implemented for this suite
skipped: shell/_29_features_920/issue_11161_volume/cases/test5.answer: rules not implemented for this suite
skipped: shell/_29_features_920/issue_11161_volume/cases/test5_windows.answer: rules not implemented for this suite
skipped: shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh: rules not implemented for this suite
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 6 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

The checker found no errors. It does not check shell TCs, so the manual review above covers the changed shell files.

### Manual TC review against the shell rulebook (private-ex `shell/AGENTS.md`, `shell/rules/{writing-rules,test-perspectives}.md`)

- **Labels and premises:**
  - The `cbrd_20644` description block matches what its code checks and what the run shows (15 verdicts).
  - The `cbrd_27350` block is unchanged, and its 15 verdicts still match its 15 `write_ok`/`write_nok` paths.
- **Bug path:**
  - `cbrd_27350` checks 4-7 fail on a build that counts OOS under HEAP, as attempt 1 found.
  - The `cbrd_20644` change keeps the TC's own purpose, CBRD-20644: every row of `spacedb -p` has values after about 2 GB of data. It adds the new OOS row with the right expected values.
- **Placement and file split:** unchanged and correct: `_40_guava/cbrd_27350` for the Sub-task with planned version `guava`, and `cbrd_20644` stays in place.
- **SQL place:** `cbrd_20644` keeps its `insert.sql`, as the rule "keep the SQL in the place it has" requires.
- **Commits:** `Revise testcase for …` messages say why and what. The new TC and the revised TCs are in separate commits.
- **Known wrong results:** none. No answer file holds the output of another bug.
- **Sibling TCs:** attempt 1 and the R2 addendum found no other parser of the row set in private-ex, cubrid-testcases or cubrid-testcases-private.

### Coverage limits

- **Release build:** the coordinator did not run the TCs on a release build. The author reports `release: OK 15/15, 15/15, 7/7` ([review-fixes.md](../review-fixes.md)).
- **CI rerun:** run 47475220588 was not finished when the review was published, so the CI verdict on TC `ac00b0c23` is not part of this review. The local runs above cover the three affected TCs.
- **Engine:** not re-reviewed, because it is unchanged. Attempt 1's limits for the engine still apply: no release-build ctest, and no mixed-version CS run (M2).

## Budget accounting

- **Mode:** bounded, coordinator only. No new specialist agents, because the engine diff is unchanged and the delta is 2 TC files.
- **Work:** 3 focused native shell runs (serial), 2 checker runs, manual rulebook review, and a CI status check.
- **Measured usage:** not available.

## Artifacts

[manifest.md](manifest.md), [coverage.md](coverage.md), and `evidence/` (run scripts, verify and identity files, checker output). The attempt 1 report, reviewer reports and evidence are in [../code-review-pr8963-179ecf3/](../code-review-pr8963-179ecf3/).
