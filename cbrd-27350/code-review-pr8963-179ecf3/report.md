# Code review — CUBRID/cubrid#8963 (CBRD-27350): a dedicated OOS row in `cubrid spacedb -p`

- **PR:** https://github.com/CUBRID/cubrid/pull/8963 (draft, author vimkim, base `develop`)
- **Reviewed snapshot:** base `a76b0c0f689b3148eb70d63901817872bfbdd3ce`, merge base `a76b0c0f689b3148eb70d63901817872bfbdd3ce`, head `179ecf35a19b2ee9cdfc90eee8f3d83e6928879b`
- **Comparison:** `git diff a76b0c0f689b3148eb70d63901817872bfbdd3ce 179ecf35a19b2ee9cdfc90eee8f3d83e6928879b` (5 files, +255/−5)
- **Linked TC PRs:** CUBRID/cubrid-testcases-private-ex#5470 (`tc/pr-8963` @ `fc37d6c55af2b8ed96d5375a2f11378fd030e5cd`, 5 files); CUBRID/cubrid-testcases#4741 (`tc/pr-8963` @ `df5252a0370d5380dd72eb720b2c7b25da3e86ae`, no changes)
- **Review date:** 2026-12-04 (Asia/Seoul). Self-review gate of `cubrid-pr-flow`, attempt 1.

## Goal and result

The goal is to verify that `spacedb -p` now reports `FILE_OOS` space in its own `OOS` row without breaking the totals, the client/server reply, or any consumer of the output.

The engine change is correct. The new unit test passes, and no engine defect was found. The change does break one existing CI shell testcase that the TC branch does not update: `shell/_06_issues/_17_1h/cbrd_20644`. It fails 4 of its 15 verdicts on the PR head, as a local run reproduced. The new TC `cbrd_27350` also has two shell-rulebook breaches. Under this review's policy, every confirmed rulebook breach blocks.

## Verdict and follow-up

- **Verdict:** `changes-required`. 3 blocking findings (all P2) and 2 P3 findings. All blocking changes are in the testcase repository. The engine source needs no change.
- **Follow-up review required:** no further review of this snapshot is required, because no material risk remains unverified. The fix commits on `tc/pr-8963` (and any new engine head) need a delta review. `cubrid-pr-flow` starts that review when the head moves. See [handoff.md](handoff.md).

## Confirmed findings

### F1 [P2] `cbrd_20644` fails on the PR head; the TC branch does not update it

- **Location:** `CUBRID/cubrid-testcases-private-ex`, `shell/_06_issues/_17_1h/cbrd_20644/cases/cbrd_20644.sh`, `analyze_result` lines 58-69. The TC is unchanged on `tc/pr-8963`. The new row comes from `src/executables/util_cs.c:1003` and `src/storage/file_manager.c:12551-12554` (`FILE_OOS` -> `SPACEDB_OOS_FILE`).
- **Trigger:**
  - The TC sets `enable_string_compression=no` and inserts about 262K rows of `rpad('a', 8000, ' ')`.
  - With the automatic OOS inline target (about 4 KB on a 16 KB page, `heap_file.c:14729`), every value goes to one OOS file of about 131K pages.
  - The file table of that OOS file is only 2 pages. In the default size unit, `spacedb -p` prints 2 pages as `file_table_size 0.0 M`.
  - `analyze_result` strips the labels and requires every value of every non-TEMP row to be `> 0`. The new OOS row's `0.0` is reported as `nok`.
  - Before this PR, OOS pages were folded into `HEAP`, whose file table includes every system heap file, so every value stayed above 0.
- **Expected:** all 15 verdicts OK, as on develop. `cubrid-tcc status cbrd_20644`: 984 PASS and 0 FAIL in 903 CI runs from 2026-11-20 to 2026-12-04, including the run for PR #8933, whose squash commit `a76b0c0` is this PR's base.
- **Actual:** `cbrd_20644-2`, `-5`, `-12` and `-15` are NOK. They are the `file.result` checks of the four default-unit spacedb calls (`-p`, `-s -p`, `-S -p`, `-S -s -p`). In each, the 13th value is `nok`: the third column, `file_table_size`, of the third row, OOS. The two `--size-unit=PAGE` calls pass.
- **Reproduction (coordinator):**
  1. Native focused run (`cubrid-test-shell-run` contract, `testkit` shell with containment) against the debug_gcc install built from the pinned head (`cubrid_rel`: `11.5.0.3239-179ecf3`) and testcase head `fc37d6c55`.
     - Result: `runner_exit=0`, `verify_exit=1`, "XML result contains a failure or error entry", 4 NOK of 15.
     - Evidence: [evidence/shell-cbrd20644-verify.txt](evidence/shell-cbrd20644-verify.txt) and [evidence/cbrd20644-nok-excerpt.txt](evidence/cbrd20644-nok-excerpt.txt).
  2. SA-mode replay of the same data steps on a disposable install copy ([evidence/replay-cbrd20644-sa.sh](evidence/replay-cbrd20644-sa.sh)), to capture the rows:

     ```
     data_type           file_count           used_size          file_table_size     reserved_size       total_size
     INDEX                       38               5.0 M                    0.6 M            36.4 M           42.0 M
     HEAP                        38              14.8 M                    0.6 M            35.6 M           51.0 M
     OOS                          1               2.0 G                    0.0 M            20.0 M            2.0 G
     SYSTEM                       8               0.5 M                    0.1 M             7.3 M            8.0 M
     TEMP                         0               0.0 M                    0.0 M             0.0 M            0.0 M
     -                           85               2.0 G                    1.3 M            99.3 M            2.1 G
     ```

     With `--size-unit=PAGE` the same OOS row is `1  131073  2  1277  132352`. Evidence: [evidence/replay-cbrd20644-sa.txt](evidence/replay-cbrd20644-sa.txt).
- **Attribution:** the PR introduced this. Develop passes the same TC (CI history above), and the only difference is the new row.
- **Impact:** `test_shell` of this PR's gha-ci will fail on `cbrd_20644`, and the TC Merge Gate cannot pass with this TC branch. The engine output itself is correct: 2 pages really are 0.03 M.
- **Needed action:**
  - Update `cbrd_20644` on `tc/pr-8963` and commit it as `Revise testcase for cbrd_20644: …`.
  - One option: check the OOS row separately. Move it out of `file.txt` as the TC already does for `TEMP`, and assert only the columns that must be positive, `file_count` and `used`.
  - Another option: keep it in the `> 0` loop only for the `--size-unit=PAGE` calls.
  - Say in the TC PR which lines changed and why.
- **Independent challenge:** both reviewers named this TC as the risk. R2 (sonnet) predicted the exact mechanism from source (the `file_table` column printing `0.0 M`). The coordinator's run confirmed it. Evidence level 5.

### F2 [P2, rulebook] `cbrd_27350.sh` puts command substitutions straight into `[ ]`

- **Location:** `shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh` at `tc/pr-8963` (`fc37d6c55`). There are six substitutions:
  - line 148: `[ "$(row_col before.log OOS 1)" = "0" ]`
  - line 170: `[ "$(row_labels unit_$unit.log)" = "$rows_order" ]`
  - line 188: `"$(row_col deleted.log OOS 1)"` and `"$(row_col deleted.log OOS 2)"`
  - line 201: `"$(row_col reinserted.log OOS 1)"` and `"$(row_col reinserted.log OOS 2)"`
  - Copy: [evidence/cbrd_27350.sh](evidence/cbrd_27350.sh).
- **Rule:** `shell/rules/writing-rules.md`, Script: "Put a command substitution into a variable before you test it with `[ ]`, and quote the variable with a default value inside the test."
- **Impact:** low. The substitutions are quoted and compared with `=`, so an empty result is false and cannot cause `too many arguments`. This is a confirmed breach of the rule's letter, and this review's policy treats every confirmed rulebook breach as blocking.
- **Needed action:** assign each substitution to a variable, for example `before_files=$(row_col before.log OOS 1)`, then test `[ "${before_files:-}" = "0" ]`.

### F3 [P2, rulebook] TC PR #5470 lacks the evidence the shell rulebook requires

- **Location:** the body of CUBRID/cubrid-testcases-private-ex#5470, which is still the bot default ("This is a draft PR for testing TC changes."). The engine PR body says both TCs passed on a debug build only.
- **Rules (`shell/AGENTS.md`, "Before the PR" and "The PR"; `shell/rules/test-perspectives.md`):**
  - "Run the TC on a release build and on a debug build" (for example `release: OK 2/2, debug: OK 2/2`). There is no release-build result for `cbrd_27350` or `issue_11161_volume`.
  - "When you change an answer file, write in the PR which lines changed and why." The four `issue_11161_volume` answers gained an `OOS 0 0 0 0 0` row. The reason is only in the engine PR body, not in the TC PR.
  - "Cover every scenario and acceptance criterion of the issue, and write in the TC PR why you leave any of them out." The CBRD-27350 criterion "`SHOW HEAP OOS` schema and `diagdb -d2` owner output unchanged" has no TC, and the TC PR gives no reason.
  - Reminder, not yet a breach: replace the default title `Draft: TC changes for PR …` before the TC PR merges.
- **Needed action:**
  - Run both TCs, and the fixed `cbrd_20644`, on a release build.
  - Write the release and debug verdict counts, the answer-file line change and its reason, and the uncovered criterion with its reason into the TC PR body.
  - Set a rulebook title.

## P3 findings (not blocking)

- **M1 [P3] CUBRID Manager will not show OOS space.** The pinned `cubridmanager` (`f171973`, `server/src/cm_cmd_exec.cpp:1034-1043`) keeps only file rows starting with INDEX, HEAP, SYSTEM or TEMP, and has a 4-entry array. It drops the new OOS row safely (bounds check at `:1756`), so nothing overflows. But OOS pages that used to be inside HEAP now disappear from CM's view. The follow-up is in cubrid-manager-server: accept `OOS` and raise `FILES_DESCRIPTION_NUM_LINES`. Source: pinned cubridmanager `f171973` `server/src/cm_cmd_exec.cpp` (read-only fetch, see [reviewer-systems/report.md](reviewer-systems/report.md) S8).
- **M2 [P3, informational] The spacedb reply has no version or length check.**
  - `or_unpack_spacedb` (`object_representation.c:6292-6303`) does not compare against `data_reply_size`, and `netcl_spacedb` only asserts in debug builds (`network_interface_cl.c:11548`).
  - Two 11.5.0 development builds from opposite sides of this PR would misparse each other's reply: an over-read, or rows shifted by one.
  - No released version contains OOS. `rel_get_net_compatible` rejects a different major or minor version (`release_string.c:564-573`), and `origin` has no `release/11.5`. No action is needed beyond the compatibility note already in the PR body.
- **Style notes (not defects):**
  - `test_oos_spacedb.cpp:94-100` hard-codes enum values that the `static_assert` and the header already define.
  - `PackUnpackKeepsEveryFileCategory` would also pass with 5 categories, so it guards against pack and unpack falling out of step, not anything OOS-specific.
  - No automated engine test covers the text of the new row. `cbrd_27350` covers it.

## Safety facts and effects outside the diff

| Effect | Safety fact | Owner | Source | Level |
|---|---|---|---|---|
| OOS pages counted once | `FILE_OOS` is created only with `is_temp=false` (`oos_file.cpp:1156-1157`). It is reached only through the file tracker (`file_manager.c:3822-3830`) and never through `file_Tempcache.spacedb_temp` (3833-3839). `FILE_TYPE_IS_NEVER_TEMP(FILE_OOS)` (167-171). | R1, R2 | source | 3 |
| `-` row still sums all rows | `for (i = 0; i < SPACEDB_TOTAL_FILE; i++)` (`file_manager.c:8108`) now covers OOS. | R1, R2 | source + unit test + replay output | 5 |
| Producer, wire and printer agree | Every array and loop uses `SPACEDB_FILE_COUNT` (`network_interface_sr.cpp:11923`, `util_cs.c:994`, `object_representation.c:6168,6213,6294`). The labels are tied to the enum by `static_assert` (`util_cs.c:1006`). | R1 | source + `PackUnpackKeepsEveryFileCategory` + `cbrd_27350` check 13 (`-S` equals `-C`) | 5 |
| `static_assert` compiles and passes the style CI | `util_cs.c` is compiled as C++ in `sa/` and `cs/` (`sa/CMakeLists.txt:684,735`, `cs/CMakeLists.txt:523,564`). The pinned-version GNU indent and astyle produce empty diffs. CI `code-style` passed. | R1 | executed formatter + build | 4 |
| No persisted enum | `SPACEDB_FILE_TYPE` is not written to disk, the log or replication. | R1 | source grep | 2 |
| Mixed-version client/server | Limited to unreleased 11.5 development builds (M2). | R1, R2 | source + git | 2 |
| Other output consumers | Read by row label (`cbrd_25180`, `cbrd_26678`, `bug_bts_15260`, `bug_bts_15930`, `cbrd_27071_*`, `cbrd_28021_shard_put`), from the end of the output (`bug_bts_16672_1`), or not parsed. Only `cbrd_20644` (F1) and the exact-text `issue_11161_volume` answers (updated) depend on the row set. | R1, R2 | source; `issue_11161_volume` run 7/7 OK | 3-5 |

Concurrency, recovery and HA do not apply. `spacedb` is a read-only report. The change adds no log record, latch, lock, replicated item or on-disk field: `file_tracker_item_spacedb` only reads file headers under a read latch, as before.

## Coverage and verification

Full table: [coverage.md](coverage.md).

| Check | Command / identity | Result |
|---|---|---|
| Build | `direnv exec . just configure-build-and-install` (debug_gcc) at `179ecf35a1`. It stopped on **pre-existing** unit-test compile errors (below). Then every target except the two broken tests was built through `cubrid-build-coordinator target <t>`, and installed. | Engine and `test_oos_spacedb` built. Install `11.5.0.3239-179ecf3`. `pl_unittest` failed for an environmental reason (junixsocket native library). Evidence: [evidence/build-excerpt.txt](evidence/build-excerpt.txt) (raw logs kept in the local run directory) |
| Unit test | `ctest --test-dir build_preset_debug_gcc --no-tests=error -V -R '^test_oos_spacedb$'` under `installation-use` | PASS: 3/3 gtest cases (`OosCategorySitsBetweenHeapAndSystem`, `PackUnpackKeepsEveryFileCategory`, `OosFileIsCountedUnderOosNotHeap`). The first two attempts failed before any test ran, because `CUBRID_DATABASES` was empty at configure time; that was fixed by reconfiguring after `cub-workenv init`. [evidence/ctest-test_oos_spacedb-verbose.txt](evidence/ctest-test_oos_spacedb-verbose.txt) |
| New TC | native focused shell run of `_40_guava/cbrd_27350` (TC `fc37d6c55`) | PASS 15/15 (debug), [evidence/shell-cbrd27350-verify.txt](evidence/shell-cbrd27350-verify.txt) |
| Updated answers | native focused shell run of `_29_features_920/issue_11161_volume` | PASS 7/7 (debug), [evidence/shell-issue11161-verify.txt](evidence/shell-issue11161-verify.txt) |
| Existing consumer | native focused shell run of `_06_issues/_17_1h/cbrd_20644` | **FAIL 4/15 NOK** (F1) |
| TC format checker | `cubrid-tc-rules-check --repo <checkout> --pr 8963 --base origin/develop --fetch` on both TC repos | exit 0 for both. cubrid-testcases: 0 files checked. private-ex: 0 errors, 1 warning (no `sql/rules/writing-rules.md` in that repo), 5 shell files skipped ("rules not implemented for this suite"). See below. |
| Code-style formatters | GNU indent 2.2.11 and astyle as in CI (R1) | No diff |
| PR CI at review time | `gh pr checks 8963` | build (debug/release) and test_medium passed. test_shell, test_sql and test_sql_by_cci were still running. `Check TC PRs` fails, as expected while the TC PRs are open. |

### `cubrid-tc-rules-check` output

```
cubrid-tc-rules-check origin/tc/pr-8963 (df5252a037) vs origin/develop (merge-base 8cb80a6046)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

cubrid-tc-rules-check origin/tc/pr-8963 (fc37d6c55a) vs origin/develop (merge-base c639862082)
skipped: shell/_29_features_920/issue_11161_volume/cases/test4.answer: rules not implemented for this suite
skipped: shell/_29_features_920/issue_11161_volume/cases/test4_windows.answer: rules not implemented for this suite
skipped: shell/_29_features_920/issue_11161_volume/cases/test5.answer: rules not implemented for this suite
skipped: shell/_29_features_920/issue_11161_volume/cases/test5_windows.answer: rules not implemented for this suite
skipped: shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh: rules not implemented for this suite
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 5 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

The checker raised no error. It does not check shell TCs, so the manual rulebook review below covers them.

### Manual TC review against the shell rulebook (`AGENTS.md`, `shell/AGENTS.md`, `shell/rules/*.md` at private-ex `origin/develop`)

- **Placement: correct.** CBRD-27350 is a Sub-task, not Correct Error. It has no Fix Version and the Planned Version `guava`, so it goes under `shell/_40_guava/cbrd_27350/cases/cbrd_27350.sh`, and the directory name matches the script.
- **Shape: correct.** It is one flow TC: SQL in heredocs runs between server stop and SA-mode steps, there are no `.sql` files, and it is Linux-only.
- **Description block and premises: correct.**
  - Line 1 is `#!/bin/bash`. Line 2 opens a quoted `:<<'DESCRIPTION'` block that names the issue and lists the 15 verdicts.
  - The 15 verdicts in the block match the 15 `write_ok`/`write_nok` paths: 1-7, 8-12 from the unit loop, then 13-15.
  - Checks 1-3 (row order, a zero OOS row on a new DB, the sum) match the acceptance criteria.
  - Checks 4 and 5 put the bug path into a verdict. A build that counts OOS under HEAP fails 4-7, because it has no OOS row and HEAP grows.
  - Check 6 ties the row to `SHOW HEAP OOS` `Oos_num_user_pages`.
  - Checks 8-12 cover every `--size-unit`. Check 13 compares `-S` with `-C`. Checks 14 and 15 cover delete, reclaim and reinsert in SA mode.
  - The premise comments match what the run shows (15/15 OK).
- **Script rules: met.**
  - `init test` and `. $init_path/init.sh` are present.
  - The heredocs are quoted except the one that must expand `$2` and `$val`.
  - `set -x` is plain ASCII.
  - Abort paths end with `write_nok`, cleanup, `finish`, `exit 1`, and there is no `exit` at the normal end.
  - The DB is created with `--db-volume-size=20M --log-volume-size=20M`, and a leftover directory is removed first.
  - Cleanup order is server stop (before the SA steps), `cubrid deletedb`, `rm -f`, `finish`.
  - The TC uses no fixed `sleep`, no `/tmp` and no absolute paths, and every `write_nok` carries a log or message.
- **Breaches:** F2 (command substitutions in `[ ]`) and F3 (TC PR evidence).
- **Commit messages: correct.** `Add shell testcase for …` and `Revise testcase for …` are separate commits.
- **Answer-file change:** the `issue_11161_volume` answers gain only an `OOS 0 0 0 0 0` line, which is right because its `char(500)` rows stay inline. That TC passes 7/7. The Windows answers were changed the same way, which is harmless.
- **Sibling TC missed:** `cbrd_20644` (F1).

### Coverage limits

- **Not run:**
  - A release build, for both the unit test and the shell TCs.
  - CS-mode `spacedb` against an older server, which is the unreleased M2 scenario.
  - The PR's own gha-ci `test_shell`, `test_sql` and `test_sql_by_cci`, which were still running.
- **`cubrid-testcases-private`:** covered after publication by R2's addendum. A full `git grep` of `origin/develop` `b34c97215c` found one `spacedb -p` caller, `longcase/.../issue_9576`, whose output is not parsed. No consumer breaks. See [reviewer-storage/report.md](reviewer-storage/report.md).
- **cubridmanager:** the submodule is not checked out. Its pinned `f171973` sources were read through a read-only GitHub fetch (R1).
- **CUBRID manual:** the `spacedb -p` example was not checked. The PR body declares it out of scope and handled in the manual repository.

### Pre-existing problems (not attributed to this PR)

- **OOS unit tests do not compile on develop.** `unit_tests/oos/test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp:1048,1096,1431` call `heap_alloc_new_pages` with 5 arguments. Develop commit `f4c1a82107` (CBRD-27761, #8251, 2026-12-02) added a sixth, `cubstorage::bestspace *`. The PR does not touch these files or `heap_file.{h,c}`, so a full `UNIT_TEST_OOS` build of develop `a76b0c0` fails the same way (level 3, source). Recommend a separate CBRD issue.
- **`pl_unittest` fails locally** with `UnsatisfiedLinkError: junixsocket-native`. This is environmental.

## Dropped and disproven candidates

- **R1:** 0 dropped. C1 was merged into F1; C2 became M2.
- **R2:** 0 dropped. C1 was confirmed as F1. C2 duplicated R1's C2 and became M2. R2 rated C1 P1; it was lowered to P2 because the defect is a CI testcase breakage with no product data or availability impact.
- **Disproven (source and run):**
  - double-counting of OOS pages through the temp cache;
  - a `TOTAL` that leaves out OOS;
  - an array overflow from the larger count;
  - a CMS array overflow;
  - a `cbrd_26678` HEAP delta change (its rows never reach OOS);
  - a `cbrd_25180` `grep -w TEMP` mismatch;
  - a need for message-catalog changes;
  - a `static_assert` style or CI failure.

## Budget accounting

- **Mode:** bounded. No hard cap was enforced, and per-agent usage cannot be attributed.
- **Agents:** 2 reviewers (R1 opus, about 45 tool calls; R2 sonnet, about 61 tool calls, which exceeds its target of about 45 because of `git grep` timeouts), no retries.
- **Coordinator:** the build (the first attempt failed on pre-existing errors; the second built per target), 3 ctest attempts, 3 focused shell runs (`cbrd_20644` took about 213 s) and 1 SA replay.
- **Measured usage:** subagent token totals reported by the harness: R1 about 120K, R2 about 179K. Coordinator usage is unknown.
- **Envelope:** met, except R2's overshoot.

## Artifacts

[manifest.md](manifest.md), [coverage.md](coverage.md), [handoff.md](handoff.md), [reviewer-systems/report.md](reviewer-systems/report.md), [reviewer-storage/report.md](reviewer-storage/report.md), and `evidence/`.
