# CI analysis — PR #8837 (CBRD-28017) at 632bb59a78 (warning report)

> **WARNING: This is a bounded warning report. The snapshot does not support a regression conclusion or a root-cause conclusion.**
> The `cubrid-ci verify` result for the head observation is `incomplete`. The collector could not validate `test_sql`, because its JUnit and `summary_info` do not agree (19 PL/CSQL cases are missing from the JUnit). `report_mode.py` permits `warning` only (`regression_conclusions_allowed: false`, `comparison_scope: none`). The exact merge-base baseline is `unavailable`, because the merge-base CI run is still running.

Analysis date: 2026-12-03 02:20 KST. Requested by cubrid-ci-watch request 182 for cubrid-pr-flow.

## Result

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#8837](https://github.com/CUBRID/cubrid/pull/8837) — `[CBRD-28017] Fix OOS best-page search ignoring header access errors` (draft) |
| Pinned head | `632bb59a78ebe8faad1fb128734c3df4a7d4c94a` |
| CI run | [46894622520](https://github.com/CUBRID/cubrid/actions/runs/46894622520) attempt 1 |
| Red checks at head | `gha-ci: test_shell` (2 failures, 1 error), `github-actions: Check TC PRs` (TC merge gate) |
| Green checks at head | `gha-ci: build (debug)`, `build (release)`, `test_medium`, `test_sql`, `test_sql_by_cci`, code-style, cppcheck, license, memory-monitor-check, pr-style (GitHub status) |
| Analysis classification | `incomplete_evidence` |
| Rerun recommendation | Automatic rerun is not permitted. A rerun is not useful: `cbrd_27139` fails on every develop-based PR (see [Actions](#actions)) |
| Observation time | 2026-12-02T17:16:33Z (head), 2026-12-02T17:17:50Z (baseline) |

**Observed result (not a conclusion):** The three `test_shell` failures do not appear to come from this PR. Two of them (`cbrd_27139`, `cbrd_28270`) fail with the same signature on many other develop-based PRs that do not change the same code. The third (`bug_bts_6428`) is a harness `Timeout` error after both testcase checks passed. The PR changes only `src/storage/oos_file.{cpp,hpp}` and an OOS unit test.

**Next action:** Do not rerun for this PR. Open JIRA issues for the develop-wide `cbrd_27139` and `cbrd_28270` failures, then approve `cubrid-tcr` known-issue rules for them (proposals below). After merge-base run [46915165735](https://github.com/CUBRID/cubrid/actions/runs/46915165735) completes, run `cubrid-ci collect-base` again to compare.

## Suite states (head)

| Suite | GitHub status | Collector state | Summary | Planned | Run | Passed | Failures | Errors | Skipped |
|---|---|---|---|---|---|---|---|---|---|
| `test_medium` | SUCCESS | completed | validated | 975 | 975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | `collection_failed` (integrity) | absent | — | — | — | — | — | — |
| `test_shell` | FAILURE | completed | validated | 3767 | 3737 | 3734 | 2 | 1 | 30 |
| `test_sql_by_cci` | SUCCESS | completed | validated | 18009 | 18009 | 18009 | 0 | 0 | 0 |

`test_sql_by_cci` is included because the pinned head reports a `gha-ci: test_sql_by_cci` status. `test_shell` counts reconcile: 3734 + 2 + 1 + 30 = 3767.

## Evidence scope

- Collector: `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`; `cubrid-ci verify` is available. Collect exit `4`, verify exit `3`.
- Verify assessment: `identity: established`, `observation: incomplete`, `manifest: validated`, `requested_summaries: partial`, `result_matches_observation: true`, `requested_suites_reconciled: true`. Report mode: `warning`.
- Evidence directory: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8837/632bb59a78ebe8faad1fb128734c3df4a7d4c94a/`
- Observation: `observations/20261202T171626.421570926Z-971301-0`
- Engine build: `632bb59a78` in every shard (debug for medium/shell, release for sql_by_cci). Build provenance matches the pinned head.
- Testcase revisions: `cubrid-testcases` `970837a44450` (branch `tc/pr-8837`, medium and sql_by_cci); `cubrid-testcases-private-ex` `c6092102c7d9` (branch `tc/pr-8837`, shell). The local private-ex repository has the commit, so the testcase source was read at the tested revision.
- Binary budget: 536870912 bytes configured, 0 consumed.

### Structured diagnostics

| Scope | Kind | Diagnostic |
|---|---|---|
| `test_sql` | integrity (`identity_or_integrity`) | `result identity mismatch: shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)`. All omitted cases are `sql/_05_plcsql/_01_testspec/_05_bug_fix/...` (cbrd-27500, -27556, -27584, -27633, -27634, -27742, -27927). |

Observation: The same "JUnit omits 19 testcases" error is in 14 local observations since 2026-12-01: PRs 8493, 8837 (both heads), 8838, 8844, 8848, 8889, 8895, 8896 and develop commits `7bfcaf7c8c81`, `26c69b7c6962`, `95d0fdc4ccc8`. It is a recurring CI-reporting/collector limit. It is not specific to this PR. GitHub reports `test_sql` SUCCESS and `summary_info` reports 0 failures. But the collector did not validate the suite, so this report makes no verdict claim for `test_sql`.

## Validated failure inventory (`test_shell`)

| Testcase | Shard | Result | Observed signature | Baseline | tcr verdict | PR relation | Confidence |
|---|---|---|---|---|---|---|---|
| `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` | 41 | failure | gdb: `Function "qo_plan_cmp" not defined`, no `CASE` line, all cases NOK | `uncomparable` (baseline unavailable) | `no_match` (signature `cbrd27139-gdb-qo-plan-cmp-undefined` recorded) | unlikely | high |
| `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | 15 | failure | case 10 (S2 precondition): in 5 rounds the busy sessions never attached unevenly, all `(10 10 10 10)` | `uncomparable` (baseline unavailable) | `no_match` (signature `cbrd28270-s2-precondition-never-uneven` recorded) | unlikely | medium-high |
| `shell/_06_issues/_12_2h/bug_bts_6428/cases/bug_bts_6428.sh` | 18 | error | JUnit `<error type="Timeout">`, an empty-name ` : NOK timeout` line, while both testcase checks are OK (28 s) | `uncomparable` (baseline unavailable) | `no_match` (no signature; first occurrence) | unlikely | medium |

Head failures/errors: 3. Shared with base: 0. Additional on head: 0. Uncomparable: 3. Base-only: not assessed (baseline unavailable).

## Failure details

PR scope (from `git diff --stat fc874e82..632bb59a` in the `cubrid-ci` Git cache): `src/storage/oos_file.cpp` (+97/−33), `src/storage/oos_file.hpp` (+4), `unit_tests/oos/test_oos_growth_sweep.cpp` (+82/−2). The change returns header-page access errors from the OOS best-page search. It does not change the optimizer, the connection workers, or the CTP harness.

### 1. `cbrd_27139.sh` — gdb cannot resolve `qo_plan_cmp`

- **Observed:** gdb prints `Function "qo_plan_cmp" not defined. Breakpoint 1 (qo_plan_cmp) pending.` and `PROBE ERROR Couldn't write extended state status: Bad address`. The query finishes (`count(*) 5000`), but the breakpoint never fires, so the testcase prints no `CASE` line. All cases are NOK.
- **Observed:** Chronicle has 59 FAIL / 0 PASS from 2026-12-02T05:05Z through this run. The failures are on about 30 develop-based PRs with unrelated changes (for example PR 8895 changes only unit tests).
- **Observed:** `qo_plan_cmp` is a `static` function in `src/optimizer/query_planner.c` (declaration line 434, definition line 9124). It is the same at merge base `fc874e82` and at head `632bb59a`.
- **Inference:** The CI optdebug build inlines `qo_plan_cmp` or does not keep a breakable symbol for it, or the gdb environment on the runner is defective. The testcase or CI environment needs a fix. This PR is not the cause.
- **Unknown:** Whether the symbol is in the CI binary's debug info.
- **Falsifier:** The testcase passes on develop run 46915165735 at `fc874e82`, or it passes on another PR with the same TC revision.
- **Next action:** Open a JIRA issue (TC/CI environment). Then approve a known-issue rule (proposal below).

### 2. `cbrd_28270.sh` — S2 precondition never uneven

- **Observed:** Cases 1–9 (scenario S1) are OK. Case 10 is NOK: `S2: in none of 5 rounds did the busy sessions attach uneven: (10 10 10 10) x5`.
- **Observed:** Chronicle has 4 PASS on PR 8740 heads (before #8740 merged into develop), then 8 FAIL records / 0 PASS in 7 runs on 7 develop-based PRs (8895, 8868, 8754, 8838, 8896, 8848, 8837) from 2026-12-02T15:32Z. Earlier `cubrid-tcr` notes record that the TC blob is identical in those runs.
- **Inference:** After #8740 merged (develop `fc874e82`), connection placement on develop no longer produces the uneven spread that the S2 precondition expects, or the precondition is too strict. This PR does not touch connection workers.
- **Unknown:** Whether develop itself fails it; merge-base run 46915165735 had not finished.
- **Falsifier:** The testcase passes on the merge-base run, or it passes on other develop-based PRs with the same TC revision.
- **Next action:** Open a JIRA issue against the CBRD-28270 work (TC precondition or develop behavior). Then approve a known-issue rule.

### 3. `bug_bts_6428.sh` — harness timeout after a passing testcase

- **Observed:** The JUnit entry is `<error message="timeout" type="Timeout">` with `time="29.245"`. The result list has an empty-name ` : NOK timeout` line, then `bug_bts_6428-1 : OK` and `bug_bts_6428-2 : OK`. The console shows the full script: `createdb`, 3× `csql -i create.sql`, no `ERROR` in `result.log`, no core, `server stop`, `deletedb`, `finish`, `TEST STOP` at 01:38:18 KST.
- **Observed:** The testcase source at `c6092102c7d9` makes a 256-partition hash table and inserts 100000 rows of about 620 bytes each. The records are too small to use OOS.
- **Observed:** Chronicle has 1 FAIL / 1689 PASS; this run is the first failure. `cubrid-tcc history` returns `UNKNOWN_HISTORY` with coverage gaps.
- **Inference:** The CTP harness marked a timeout that is not visible in the retained console. The testcase checks passed. This PR is unlikely to be the cause.
- **Unknown:** Which harness step timed out.
- **Falsifier:** The same timeout occurs again on this head while it does not occur on other PRs at the same TC revision.
- **Next action:** None for the PR. If the failure occurs again, add a `cubrid-tcr` signature.

## Baseline comparison

| Item | Value |
|---|---|
| Target | `develop` at `09a34bf50ca317cba348ee11144a18094b6ddddf` |
| Exact merge base | `fc874e82ad819596628c9503d260dfd7b7b0756a` |
| Discovery | `exact_commit_links` — all paginated exact-commit statuses and check runs; no repository-wide workflow scan |
| Selected run | [46915165735](https://github.com/CUBRID/cubrid/actions/runs/46915165735) |
| Baseline verdict | `unavailable` — all four suites `running` with no validated summary (collect-base exit `3`, verify exit `3`). `test_medium` reported SUCCESS at 15:38Z, but its summary was not collected. |
| Observation | `commits/fc874e82ad81.../observations/20261202T171800.300627649Z-981608-0` |

The baseline gives no comparison. A missing baseline is not a baseline pass and is not evidence of a PR regression.

## Testcase history

- `cubrid-tcc 0.3.0`: `sync-data --run 46894622520 --suite test_shell --revisit-limit 0` succeeded (3692 observations, 4 partial snapshots, 2 unavailable files).
- Query: `cubrid-tcc history <case> --suite test_shell --json`. The current occurrences match run 46894622520, engine `632bb59a78`, TC `c6092102c7`, at shards 41, 15, and 18.
  - `cbrd_27139`: `SEEN_BEFORE`. The first failure is run 46808679457 (PR 8803, engine `ac988a784c`, TC `bbb159ed3f`, 2026-12-02T05:05Z). No passes.
  - `cbrd_28270`: `SEEN_BEFORE`. Passes on PR 8740 runs 45750857554, 46396889650, 46579405633. Failures from run 46882227666 (PR 8895, engine `59128a630c`, 2026-12-02T15:32Z) to this run.
  - `bug_bts_6428`: `UNKNOWN_HISTORY` (reasons include `not_indexed`, `discovery_incomplete`). Many earlier passes; no earlier failure.
- Gap: `cubrid-tcr` reports a `sync_hint` for `--missing --since 2026-11-19T06:08:07Z --until 2026-11-25T01:56:09Z --suite shell`. This sync was not run.
- Flakiness: not verified for any of the three. `cbrd_27139` and `cbrd_28270` fail consistently, so they are not flaky.

## Duplicate JIRA check

`cubrid-jira-dup candidate-find --json -k 8` for each failure:

| Testcase | Nearest candidates | Match |
|---|---|---|
| `cbrd_27139` | CBRD-27146 (qo_plan_cmp redesign, Develop), CBRD-27130 (qo_plan_cmp tie handling, Resolved) | No issue for the gdb/TC failure |
| `cbrd_28270` | CBRD-28288 (connection worker gets no new connections, Resolved), CBRD-28270 (connection placement score, Resolved), CBRD-28347 (Open) | No issue for the S2 precondition failure |
| `bug_bts_6428` | CBRD-28296 (bug_bts_13242 lock-dump flake), others unrelated | No match |

`cbrd_27139` and `cbrd_28270` are new-bug candidates (develop-wide, no active issue).

## TC merge gate (separate from regression results)

`github-actions: Check TC PRs` (run [46894539768](https://github.com/CUBRID/cubrid/actions/runs/46894539768)) failed with `TC changes are not on TC develop yet`. This is the TC merge gate for `tc/pr-8837`. It is not related to isolation and not a regression result. Finish it in the final merge handoff (`/cubrid-pr-merge 8837`).

## Actions

1. **Rerun decision:** The automatic-rerun guardrail is not satisfied. No failure matches a `cubrid-tcr` `known` rule; flaky history is not verified; no shard is dead; the evidence is incomplete; and there are new-bug candidates. Do not use a manual `/run rerun 46894622520` (suite `shell`): `cbrd_27139` fails on every develop-based PR and `cbrd_28270` fails in all 7 develop-based runs since #8740, so a rerun will repeat the red result.
2. Open a JIRA issue for `cbrd_27139` (gdb cannot resolve `qo_plan_cmp` in the CI build) and for `cbrd_28270` (S2 precondition after #8740). Then approve the rule proposals below.
3. After merge-base run 46915165735 completes, run `cubrid-ci collect-base` again to confirm `also_observed_on_base` for the two develop-wide failures.
4. `test_sql` collection gap: report the recurring JUnit omission to the `cubrid-ci` owner. It is not a PR action.

### cubrid-tcr writes

- `check --ci-attempt <test_shell dir> --record`: recorded this run's occurrences against `cbrd27139-gdb-qo-plan-cmp-undefined` and `cbrd28270-s2-precondition-never-uneven`. `bug_bts_6428`: `no_single_match`, no candidates; no signature was added because it occurred one time only.
- Notes: #42 (`cbrd_27139`), #43 (`cbrd_28270`), #44 (`bug_bts_6428`), each with `--ref run:46894622520`.
- No links were added (no related issue is confirmed).

### Proposed rules (not approved; user decision)

- `cubrid-tcr rule add` for `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` matching signature `cbrd27139-gdb-qo-plan-cmp-undefined`, after a JIRA issue exists.
- `cubrid-tcr rule add` for `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` matching signature `cbrd28270-s2-precondition-never-uneven`, after a JIRA issue exists.

## Evidence files

- Head status/result/verify/assessment: `/mnt/nvme/data-5/tmp/claude-1000/ci-analysis-8837-req182/{status,result,verify,assessment}.json` (temporary)
- Baseline result/verify: `/mnt/nvme/data-5/tmp/claude-1000/ci-analysis-8837-req182/{base-result,base-verify}.json` (temporary)
- Failures: `.../runs/46894622520/attempts/1/test_shell/failures/{shell_06_issues_26_2h_cbrd_27139_cases_cbrd_27139_sh-a09e056b7e,shell_40_guava_cbrd_28270_cases_cbrd_28270_sh-48a72d8e6e,shell_06_issues_12_2h_bug_bts_6428_cases_bug_bts_6428_sh-f47e2a60d6}/`
- Raw JUnit for shard 18: `.../test_shell/raw/shards/18/linux_shell_64bit_optdebug.xml`
- tcr check: `tcr-shell.json`; tcc history: `hist-*.json`; jira-dup: `dup-*.json` (same temporary directory)

## Addendum (2026-12-03, CBRD-28017 Space, Commander request)

- **Classification for the overnight CI goal:** `blocked_on_develop_tc`. No PR defect was found. The red `test_shell` result comes from the two develop-wide testcases `cbrd_27139` and `cbrd_28270`, plus one `bug_bts_6428` harness timeout. A rerun is not useful until `develop` fixes `cbrd_27139` and `cbrd_28270`.
- **Extra evidence:** PR #8896 (head `8fbb3ce3c5`) changes 0 engine files: it is a CI carrier for a TC-only fix on `develop`. It fails both `cbrd_27139` and `cbrd_28270` with the same TC branch content as `develop`. This makes an engine-change cause in other PRs very unlikely.
- **Independent re-collection:** an independent `cubrid-ci collect`/`verify` of the same head gave the same assessment (incomplete only for `test_sql`) and the same three `test_shell` failures. A second `collect-base` at 2026-12-02T17:27:18Z still found all merge-base suites running.
- **tcr write from this Space:** one more `cubrid-tcr note` on `bug_bts_6428`, with the same content as note #44. It duplicates #44.
- No JIRA issue or tcr rule was created, as the Commander instructed.
