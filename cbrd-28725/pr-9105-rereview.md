# Re-review: CUBRID/cubrid#9105 and its testcases (CBRD-28725)

Review goal: check what changed in [CUBRID/cubrid#9105](https://github.com/CUBRID/cubrid/pull/9105) (engine), [cubrid-testcases#4916](https://github.com/CUBRID/cubrid-testcases/pull/4916) (SQL testcase) and [cubrid-testcases-private-ex#5660](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5660) (shell testcase) since the [first review](pr-9105-review.md) of 2026-12-16. Review date: 2026-12-17 (Asia/Seoul).

**Result: all three PRs can be approved. The author fixed every blocking finding of the first review. The two CI failures at the current head are not caused by these PRs.**

- **Engine:** the new commit changes one line, and it has the same effect as before. It fixes the `cppcheck` failure (`C1`). The merge of `develop` had no conflict.
- **Both testcases now use `BFILE`.** On this host, each one fails without the fix and passes with it. This confirms the author's results.
- **CI ([run 49774903391](https://github.com/CUBRID/cubrid/actions/runs/49774903391)):** `test_shell` has one failure, `cbrd_27923.sh`. It failed in 97 PRs in the last 14 days. All 57 `test_sql_by_cci` failures also occur in three other PRs. Both new testcases passed in this run.

This report covers only the changes since the first review. For the rest of the PRs, see the [first report](pr-9105-review.md). The formal reviews apply to the whole PRs at the heads below.

## Verdict and follow-up

| Item | Engine #9105 | SQL TC #4916 | Shell TC #5660 |
|---|---|---|---|
| Verdict | `no-confirmed-findings` | `no-confirmed-findings` | `no-confirmed-findings` |
| Blocking (`P0`-`P2`) | 0 | 0 | 0 |
| Non-blocking (`P3`) | 1 (`C2`, unchanged) | 1 (`T3`, partly addressed) | 0 |
| Follow-up review required | no | no | no |
| Formal GitHub review | `APPROVE` | `APPROVE` | `APPROVE` |

## Pinned identity

| PR | Merge base | Earlier reviewed head | Reviewed head |
|---|---|---|---|
| CUBRID/cubrid#9105 | `075eb7beb7b5dcd783d8fe1c84b5d7bac547896b` | `ef1e9f30256bcf9999ea48ef6b6ca3e3dfe647a8` | `9fe3cad85dda6cbc569d48f18562159f1219710b` |
| CUBRID/cubrid-testcases#4916 | `8903286adfe89de5854eaf986c3efeb8b4f4f127` | `e5f399ade9a1032d6fac94cf81d6154a17c1bef6` | `2e206d412c43c4604efb03b6b0c21dd571edb646` |
| CUBRID/cubrid-testcases-private-ex#5660 | `07b78895946c453b87ed6b28fece68a572a6dda1` | `eab4f4c3960c9e47d87a0b132eed13e84a478ff7` | `2e432741c4864451d011e33236fed39b56726375` |

- Engine patch: `git diff 075eb7beb7b5 9fe3cad85dda`, 6 files, `+132 / -10`, SHA-256 `8e0437008bd7708fa3b8ea16a2a2346d4c6f618d4195bfd7874a3e227b6027d9`.
- New engine commits: [`d00399cc1b`](https://github.com/CUBRID/cubrid/commit/d00399cc1b8fed47588a5a188ceca53c9d3e5548) merges `develop` `075eb7beb7`, and [`9fe3cad85d`](https://github.com/CUBRID/cubrid/commit/9fe3cad85dda6cbc569d48f18562159f1219710b) changes one line.
- New testcase commits: `d019aa527` (#4916) and `04517f011` (#5660), each followed by a merge of testcase `develop`.

## Engine delta

**`9fe3cad85d`.** In [`tx_lob_locator_separate_sysop`](https://github.com/CUBRID/cubrid/blob/9fe3cad85dda6cbc569d48f18562159f1219710b/src/transaction/transaction_transient.cpp#L518), the commit replaces `LOG_FIND_TDES (LOG_FIND_THREAD_TRAN_INDEX (thread_p))` with `LOG_FIND_CURRENT_TDES (thread_p)`. [`LOG_FIND_CURRENT_TDES`](https://github.com/CUBRID/cubrid/blob/9fe3cad85dda6cbc569d48f18562159f1219710b/src/transaction/log_impl.h#L1440-L1444) is an inline function that returns exactly that expression, so the behavior does not change. 76 other places in `src/` use it. The required `cppcheck` check now passes at this head ([run 49773392857](https://github.com/CUBRID/cubrid/actions/runs/49773392857)). This resolves `C1`.

**`d00399cc1b` (merge of `develop`).** `git merge-tree --write-tree ef1e9f30 075eb7beb7` gives tree `cb52d7ad75`, which is the tree of the merge commit. So the author made no manual changes in the merge. The first review built and tested this same combination ("develop + fix") with both testcases. Apart from `9fe3cad85d`, the PR diff against its new merge base is the same as the reviewed diff.

**`develop` since then.** At the time of this review, `develop` is at `a121b471cc`. Of the files that the PR changes, it changed only `transaction_sr.c`: [#9225](https://github.com/CUBRID/cubrid/pull/9225) added a new function at the end of the file, far from the PR's hunk in `xtran_server_start_topop`. The PR head merges with `a121b471cc` without a conflict.

## Earlier findings

| ID | First review | Now |
|---|---|---|
| `C1` (`P3`, engine) | `cppcheck` failed on the new function | Fixed by `9fe3cad85d`; `cppcheck` passes |
| `C2` (`P3`, engine) | Memory grows when one transaction deletes and re-inserts the same LOB many times | Unchanged. It is not blocking, and no change was requested |
| `T1` (`P2`, shell TC) | Failed on current `develop` with and without the fix, because `BLOB` is now an internal type | Fixed: the testcase uses `BFILE` |
| `T2` (`P2`, SQL TC) | Passed on current `develop` without the fix | Fixed: the testcase uses `BFILE` |
| `T3` (`P3`, SQL TC) | Case 4 answer depends on `ha_mode=yes`; Case 8 cannot see a leaked file | A comment now explains Case 4. Case 8 is unchanged; the shell testcase counts files, so this is optional |
| `S1` | A rollback can lose a LOB that the undone statement moved | Outside these PRs; now tracked as [CBRD-29071](https://jira.cubrid.org/browse/CBRD-29071) |

## Testcase delta

Apart from comments and the `evaluate` labels (with their matching answer lines), both testcases are identical to the `BFILE` versions that the first review ran. The statements are the ones the first review proposed. `LobRebind28725.java` still binds the value with `getBlob` and `setBlob`. This works for a `BFILE` column, as the runs below show. `cubrid-tc-rules-check` reports 0 errors for both heads. Its warnings are only about the format of commit subjects.

### Runs on this host

Both testcases were run at their exact PR heads, with native `cubrid-testkit` under containment, on two `debug_gcc` builds: the PR merge base `075eb7beb7` (develop, no fix) and the PR head `9fe3cad85d`.

| Testcase | Without the fix (`075eb7beb7`) | With the fix (`9fe3cad85d`) |
|---|---|---|
| SQL `cbrd_28725.sql` | Fails: 10 queries return `Error:-1020` (external file not found) instead of the rows | Passes: result equals the answer file |
| Shell `cbrd_28725.sh` | Fails: cases 1 and 8 each leave one LOB file that should be deleted; the other 7 cases pass | Passes: all 9 cases |

This matches the author's report: SQL `NOK`, shell `NOK (case 1, 8)` without the fix, and `OK` with it.

The first attempt of these runs used a JDBC driver that was older than `BFILE`. All shell cases then failed with `Type conversion error` when they read the column, on both builds. That was a fault in the test environment, not in the PR. All results above come from a second attempt with the driver built from `cubrid-jdbc` `dd28a5862c`, which is the submodule commit of both the base and the head.

## CI at the current head

`gha-ci` [run 49774903391](https://github.com/CUBRID/cubrid/actions/runs/49774903391) tested engine `e9abca3eee` (the PR head `9fe3cad85d` merged with `develop` `5ec2446b1c`). Its shards checked out the testcase PR heads `2e206d412c` and `2e432741c4`. `build (debug)`, `build (release)`, `test_medium` and `test_sql` passed. `Check TC PRs` passed.

**`test_shell`: one failure, not caused by this PR.** The only failed case is `shell/_06_issues/_26_2h/cbrd_27923/cases/cbrd_27923.sh` (shard 47). It is a CDC test for [CBRD-27923](https://jira.cubrid.org/browse/CBRD-27923) (`CREATE TABLE ... AS SELECT`). It tests no LOB and no rollback. `cubrid-tc-health` classifies it as a strict flaky test: in the last 14 days it failed 143 times and passed 4 times, in 97 PRs. For this PR, `cubrid-tc-health pr 9105 --head 9fe3cad85dda` reports 1 failure, 0 likely new, and says the PR is eligible for force-merge. `cbrd_28725.sh` passed in this run (shard 21).

**`test_sql_by_cci`: 57 failures, not caused by this PR.** The failures are in shards 03 (2 cases), 06 (54) and 08 (1). They are the same 57 cases as at the earlier head. CI runs of three other PRs on newer `develop` have exactly the same 57 failures: [#9191](https://github.com/CUBRID/cubrid/actions/runs/50000544670), [#9294](https://github.com/CUBRID/cubrid/actions/runs/49988064273) and [#8842](https://github.com/CUBRID/cubrid/actions/runs/49981963083). The list does not include `cbrd_28725.sql`. Most of the failures are character-set and string-function cases (`issue_16066_BINARY_charset`, `i18n`, `euckr`). This suite is not a required check.

`cubrid-ci collect` could not read this run's stored evidence (`split.meta is missing tc_sha`). The failed-case lists above come from the GitHub job logs.

## Coverage and limits

| Scope | Result |
|---|---|
| `9fe3cad85d` | Same behavior; resolves `C1` |
| Merge `d00399cc1b` | Automatic merge, identical to the combination tested in the first review |
| Testcase changes | Statements equal the tested `BFILE` versions; both fail without the fix and pass with it |
| CI failures of run 49774903391 | Not caused by these PRs |

- One coordinator did this re-review without reviewer agents. The engine delta is one line with the same expansion, plus a merge that is identical to an already-tested tree.
- **Not run:** an HA setup, OWFS storage, a release build, and the randomized LOB test of the first review on the new head. The engine code is unchanged in behavior since that test.
- Budget: no hard cap was enforced. Usage was not measured.
