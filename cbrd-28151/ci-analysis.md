# CI analysis of PR #9455 at `97fa6a6920` (warning report)

**This snapshot supports no regression conclusion and no root-cause conclusion.** The evidence for `test_sql` could not be validated, and no CI run exists for the merge base.

- PR: [CUBRID/cubrid#9455](https://github.com/CUBRID/cubrid/pull/9455), [CBRD-28151](https://jira.cubrid.org/browse/CBRD-28151), target `develop`
- Run: [51296321986](https://github.com/CUBRID/cubrid/actions/runs/51296321986), attempt 1 (cubrid-ci-watch request 348)
- Analysis date: 2026-12-23 (Asia/Seoul)

## Result

- `test_shell` is the only red suite. It has 2 failures in 4,022 testcases, both in shard 00.
- Each failure shows the symptom of an open JIRA issue: [CBRD-28420](https://jira.cubrid.org/browse/CBRD-28420) for `apis_1125` case 19 and [CBRD-28871](https://jira.cubrid.org/browse/CBRD-28871) for `check_option` case 62.
- Each testcase also passed and failed on one other Engine build, with the same symptom in the failed run. This is historical context. It does not replace the missing baseline.
- `test_sql` is green in GitHub Actions, but the collector rejected its evidence because of a CTP reporting defect.
- Classification: `incomplete_evidence`. Automatic rerun: no.

## Suite states

| Suite | GitHub status | Collection | Planned | Passed | Failed | Skipped |
| --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | validated | 975 | 975 | 0 | 0 |
| `test_shell` | FAILURE | validated | 4,022 | 3,990 | 2 | 30 |
| `test_sql` | SUCCESS | `collection_failed`, no validated summary | unknown | unknown | unknown | unknown |
| `test_sql_by_cci` | SUCCESS | validated | 18,302 | 18,302 | 0 | 0 |

`test_sql_by_cci` was included because the PR head reports that status. Both builds (debug and release) succeeded.

## Identity

| Item | Revision |
| --- | --- |
| PR head | `97fa6a692017fd8d42154fa250a530e42b6fce4b` |
| Tested merge | `e4feae093cb725557cd6a9cb53418a848d5f65e2` |
| Tested base, also the target tip and the merge base | `5d86d4e3a3b9eae79ed458eca6377064eff3c9bb` |
| Private testcases (shell) | `171573ac84`, a merge of `9f99f6911a` (`tc/pr-9455`) and `4fc0e32a8e` |
| Public testcases (medium, SQL) | `da3abfe414`, a merge of `7de2b6c097` (`tc/pr-9455`) and `bebd9d6213` |
| cubrid-testtools | `6c35bb21a7` |

The shell testcase merge is not in the local repository. Both of its parents hold the same blobs for `check_option.sh` (`8dfce6074d`) and for the `apis_1125` directory (`8a1bc8876d`), so the source that was read is exact.

## Acquisition ledger

The observation `20261223T105729.161228752Z-2183420-0` finished at 2026-12-23 19:57:42 KST with outcome `incomplete`. Collector: `cubrid-ci 0.2.0 (86a083ee9cb2)`. The collection exited 4 and `verify` exited 3. The report gate returned `warning`.

| Suite | Shards retained | Failed | Not attempted |
| --- | --- | --- | --- |
| `test_medium` | 1 of 1 | 0 | 0 |
| `test_shell` | 50 of 50 | 0 | 0 |
| `test_sql` | 10 of 10 | 0 | 0 |
| `test_sql_by_cci` | 10 of 10 | 0 | 0 |

Binary budget: 0 of 536,870,912 bytes used. No binary was collected or excluded.

### Diagnostic for `test_sql`

The collector reported an `integrity` error: in shard 01, the JUnit file omits 18 testcases that `summary_info` reports (3,561 passed against 3,543 passed; 0 failed in both). All 18 are nested under `sql/_05_plcsql/_01_testspec/_05_bug_fix/`.

This is the symptom of [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693). Its fix, [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793), was merged at 19:55:07 KST, after this run ended. The tested `6c35bb21a7` is one commit behind that merge.

## Validated shell failures

| Testcase | Observed signature | Baseline | PR relation |
| --- | --- | --- | --- |
| `shell/_06_issues/_26_2h/apis_1125/cases/apis_1125.sh` | Case 19 of 45 is NOK. Both JDBC connections to `localhost.` return `-21013 Cannot connect to a broker`. | `uncomparable` | `unknown` |
| `shell/_39_fig_cake/cbrd_25282/check_option/cases/check_option.sh` | Case 62 of 63 is NOK. Only the last check fails: neither DDL `.rc` file is newer than `dd.rc`. | `uncomparable` | `unknown` |

The relation stays `unknown` because the gate allows no attribution. These facts are observed:

- In case 62, `unloaddb` and both `ALTER TABLE` commands exited 0, both classes unloaded 1,000,000 rows, and there was no hang. The NOK message lists a hang, an error, or missing rows, but the trace shows none of them.
- The PR changes only `src/transaction/log_applier.c`, `src/transaction/applier/log_applier_stat_store.{cpp,hpp}` and `unit_tests/log_applier/`. This is `applylogdb` code. Neither failed case runs `applylogdb`.

## Baseline

`collect-base` found no CI status or check run on `5d86d4e3a3`, so all four suites are `not_observed` and the baseline is `unavailable`. The tested base is the same commit, so it adds no second comparison. Both failures are `uncomparable`; the shared, additional and baseline-only counts are 0.

## Testcase history

Source: `cubrid-tcc 0.3.0`, `history <case> --suite test_shell`, after a sync of this run. Chronicle reports the history as fresh but incomplete for part of 2026-12-11 to 2026-12-23.

| Testcase | Indexed failures / passes | 2026-12-23 failures / passes |
| --- | --- | --- |
| `apis_1125.sh` | 368 / 2,927 | 9 / 72 |
| `check_option.sh` | 172 / 3,527 | 40 / 45 |

The totals count every failure of the testcase, not only these signatures. The dates are UTC.

Engine `1c747f1c79` (PR #7566) gave both results from one debug build, with these retained executions:

| Testcase | Passed | Failed, same symptom |
| --- | --- | --- |
| `apis_1125.sh` | run 51243714337, shard 38 (473504) | run 51275285284, shard 49 (479206) |
| `check_option.sh` | run 51243714337, shard 01 (473467) | run 51275285284, shard 01 (479158) |

The index does not record the testcase revision of these runs, so a testcase change between them is not excluded.

`check_option.sh` failed more often on 2026-12-22 (22 of 122) and 2026-12-23 (40 of 85) than on 2026-12-14 (1 of 120). The cause of the increase is unknown.

## Known-issue and duplicate checks

- `cubrid-tcr check --record` returned `no_match` for both failures because no approved rule exists. It matched and recorded the signatures `apis-1125-19-trailing-dot-host` and `check-option-62-fetchers-ddl`. Both testcases are already linked to their issues.
- `cubrid-jira-dup candidate-find --json` ranked CBRD-28871 and CBRD-28420 first. There is no new bug candidate.
- `cubrid-tc-health` (cached snapshot) labels both failures `flaky` and unrelated to the PR. This label did not change the report gate.

Two rules are proposed and not saved. They need approval from the user:

| Rule | Signature | Issue | Not covered |
| --- | --- | --- | --- |
| `check-option-62-fetchers-ddl-flaky` | `check-option-62-fetchers-ddl` | CBRD-28871 | A hang, a nonzero exit or missing rows in case 62; any other case |
| `apis-1125-19-trailing-dot-host-flaky` | `apis-1125-19-trailing-dot-host` | CBRD-28420 | Any other case; an error other than `-21013` on `localhost.` |

The `check_option` signature matches only the NOK message, which is the same for a hang or missing rows. Tighten it to the `-nt` check before the rule is approved.

## Unknowns

- Whether `test_sql` has a failure that its reports do not show. GitHub reports SUCCESS, and the rejected shard reports 0 failures in both sources.
- Whether either shell failure occurs on `5d86d4e3a3` without the PR.
- Why `check_option` case 62 fails more often since 2026-12-22.

## Next actions

1. Do not rerun shell on this head only to turn it green. `/run rerun 51296321986` would not repair the `test_sql` evidence.
2. For validated `test_sql` evidence, use a run that includes cubrid-testtools#793. The next full CI run on a new head includes it.
3. Fix `check_option` case 62 under CBRD-28871. It failed in almost half of the runs indexed on 2026-12-23.
4. If the PR must merge before the two testcases are fixed, use `/cubrid-pr-merge 9455` after review. It has its own check for PR-unrelated failures.

## Evidence files

Root: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9455/97fa6a692017fd8d42154fa250a530e42b6fce4b/` on the analysis host. These files are not in Git.

- `observations/20261223T105729.161228752Z-2183420-0/result.json`: acquisition ledger
- `providers/github-actions/runs/51296321986/attempts/1/<suite>/summary.json`: validated summaries of medium, shell and CCI
- `.../test_shell/failures/*/message.txt`: SHA-256 `894477b2f33f` (`apis_1125`) and `b8b8facfa356` (`check_option`)
- `.../test_sql/raw/`: raw `test_sql` responses, not validated
