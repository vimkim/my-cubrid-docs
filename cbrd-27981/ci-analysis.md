# CI analysis (warning report): CUBRID/cubrid#8954 at 2096884a17

> **Warning:** `cubrid-ci verify` did not validate `test_sql` (`collection_failed`, integrity error), so `report_mode.py` permits only a `warning` report (`regression_conclusions_allowed: false`). The exact merge-base baseline is `unavailable` (all merge-base suites were still running). This snapshot does not support a regression or root-cause conclusion. Rows marked *raw* come from unvalidated retained files.

**Result:** Two testcases fail. The PR changes only OOS file code (`src/storage/oos_file.cpp`, `oos_file.hpp`, and a unit test). Neither failure points to that code. Both failures also occur on many unrelated develop PRs.

- `test_shell` (validated): `cbrd_24642.sh` step 2 gets a different `expect` log for a wrong-password csql login. CBRD-28590 (`[TC][flaky]`, Open) tracks this flaky case. Chronicle shows 40 failures and 1773 passes since 2026-10-29, on 30+ unrelated PRs. The retained symptom is the same in earlier failures.
- `test_sql_by_cci` (validated) and `test_sql` (*raw*): `cbrd_28239.sql` gets a different `show trace` plan shape. The testcase was added to cubrid-testcases `develop` on 2026-12-04 (#4673). Since then it failed 37 times and passed 2 times, on about 30 PRs. No JIRA issue exists yet. This is a new-bug candidate (testcase answer vs develop engine). The same candidate was reported for PR #8903 (watch #192).

**Next action:** Triage `cbrd_28239.sql`: file a `[TC][seems-broken]` issue, then fix the answer or the engine. Approve or reject the proposed `cubrid-tcr` rules below. Run CI again after the `cbrd_28239` fix is in `develop` and the TC branch. Automatic rerun is not recommended: `cbrd_28239` has no known rule and no flaky history (it almost always fails), and the `test_sql` evidence is not validated.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8954](https://github.com/CUBRID/cubrid/pull/8954) draft, `[CBRD-27981] Check the link stamp of every OOS continuation chunk`, head `2096884a17d572f13416b03a29e95679e0172c0d`, base `develop` |
| Changed files | `src/storage/oos_file.cpp`, `src/storage/oos_file.hpp`, `unit_tests/oos/test_oos_identity_stamp.cpp` |
| Run | [47329459929](https://github.com/CUBRID/cubrid/actions/runs/47329459929) attempt 1; cubrid-ci-watch request 194 |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`; `collect` exit 4, `verify` exit 3; observation `incomplete`, manifest `validated`, requested summaries `partial`; collected 2026-12-04T18:07:44Z |
| Observation | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8954/2096884a17d572f13416b03a29e95679e0172c0d/observations/20261204T180737.953709368Z-113309-0` |
| Testcases | `tc/pr-8954`: cubrid-testcases `8d94c16d64` (sql, sql_by_cci), cubrid-testcases-private-ex `9feec96802` (shell); both objects exist locally |
| Builds | debug `2096884a17` (shell, sql); release `2096884a17` (sql_by_cci) |
| Baseline | target `develop` `a76b0c0f68`, merge base `64f49d2054` (observed 2026-12-04T18:08:10Z); `collect-base` exit 3, `verify` exit 3, all four suites `running` in run [47364558117](https://github.com/CUBRID/cubrid/actions/runs/47364558117): `baseline: unavailable` |

## Suites

| Suite | CI | Evidence | Counts |
| --- | --- | --- | --- |
| build (debug, release) | SUCCESS | - | - |
| `test_medium` | SUCCESS | validated | 975 planned, 975 passed |
| `test_shell` | FAILURE | validated | 3792 tests, 3761 passed, 1 failure, 0 errors, 30 skipped |
| `test_sql` | FAILURE | **collection_failed** | *raw* `collect/failed.list`: 1 case (shard 03); job `shard sql 03` failure, shards 00–02 and 04–09 success; `sql / collect` failure |
| `test_sql_by_cci` (opt-in; the PR reports it) | FAILURE | validated | 17995 tests, 17994 passed, 1 failure |
| `github-actions: Check TC PRs` | FAILURE | not analyzed | TC merge gate: `TC changes are not on TC develop yet`. This is separate from the regression suites. Finalize it at the merge handoff. |

Acquisition ledger: all requested shards are `retained` (medium 1, shell 50, sql 10, sql_by_cci 10). The `test_sql` failure is in validation, not in acquisition. Binary budget: 0 of 512 MiB used, no artifacts.

`test_sql` diagnostic (`identity_or_integrity`): *shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0)*. All 19 are PL/CSQL cases under `sql/_05_plcsql/_01_testspec/_05_bug_fix/` (`cbrd-27500`, `27556`, `27584`, `27633`, `27634`, `27742`, `27927`). In the retained `raw/shards/01/summary_info`, the header says `total:3543`, but 3562 per-case lines say `ok` (for example `cbrd-27742/cases/cbrd_27742.sql:ok`), and `plan.tsv` plans 3562 cases for shard 01. Job `shard sql 01` succeeded. The same mismatch appeared for PRs #8903, #8844, #8845 and on their merge bases. It is a CI result-recording problem, not a failure of this PR. The 19 cases have no validated verdict.

## Failure inventory

| Suite | Testcase | Result | Signature | Baseline | Category | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` (shard 48) | `shell/_06_issues/_23_1h/cbrd_24642/cases/cbrd_24642.sh` | failure | `cbrd_24642-2 : NOK` / `diff test_login.log test_login2.answer failed` (actual log has an extra trailing line after `ERROR: Invalid username or password.`) | uncomparable | known flaky (CBRD-28590) | unlikely | high |
| `test_sql_by_cci` (shard 03) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure | 3× `show trace`: answer `SCAN (temp) > HASHJOIN > BUILD/PROBE`; actual `SCAN (table: dba.t_hv_pk) > SCAN (hash_probe: #?) > SUBQUERY (uncorrelated) > HASH BUILD #?` | uncomparable (develop has no baseline for this suite) | new-bug candidate (answer drift) | unlikely | high |
| `test_sql` (shard 03, *raw*) | `sql/_13_issues/_26_2h/cases/cbrd_28239.sql` | failure (*raw* JUnit, `failures="1"`, 3× `SCAN (hash_probe`) | same diff as the CCI row | uncomparable | new-bug candidate | unlikely | high |

Reconciliation: validated head failures 2 (shell 1, sql_by_cci 1) and errors 0; *raw* test_sql 1. Shared with base 0, additional on head 0, uncomparable 2 (+1 raw), base-only 0, because there is no baseline.

## Analysis by cause

### A. `cbrd_24642.sh`: wrong-password login `expect` log differs (known flaky)

- **Observed:** Step `cbrd_24642-1` is OK. Step `cbrd_24642-2` compares `test_login.log` with `test_login2.answer`. Both show `spawn csql -S -u test --skip-title cbrd_24642`, `Enter Password :`, and `ERROR: Invalid username or password.`. The actual log has one more empty line at the end. The case took 10 s.
- **Observed (history):** `cubrid-tcc 0.3.0` `history ... --suite test_shell` returns `SEEN_BEFORE` with 40 FAIL and 1773 PASS (2026-10-29 to 2026-12-04). This run is execution 246703 (run 47329459929, shard 48, engine `2096884a17`, testcase `9feec96802`). Recent failures are on PRs 8323, 8910, 8878, 8688, 8883, 8846, 8790, 8677 and others, on `develop` and `feature/oos-merge`. Retained JUnit of executions 235165 (PR 8323), 230931 (PR 8910), 222969 (PR 8878), and 216795 (PR 8688) shows the same `cbrd_24642-2` diff.
- **Observed (registry):** `cubrid-tcr` `no_match` (no rule). A `tracks` link to CBRD-28590 exists (`[TC][flaky] cbrd_24642.sh: 잘못된 비밀번호 로그인의 expect 로그에서 오류 문장 끝의 마침표나 줄바꿈이 빠진다`, Open). `cubrid-jira-dup candidate-find` ranks CBRD-28590 first. `cubrid-tc-health pr 8954` (cached snapshot, 2026-12-04T18:11Z) classifies it as `flaky`.
- **Inference:** This is the CBRD-28590 flaky failure (expect output timing), not caused by the PR. The PR does not touch csql, login, or authentication.
- **Unknown:** Why the trailing newline is sometimes present.
- **Falsifier:** The case fails repeatedly on this head but passes repeatedly on `develop` `64f49d2054` under the same runner load.
- **Action:** None for this PR. Follow CBRD-28590. Approve or reject the proposed `cubrid-tcr` rule (below).

### B. `cbrd_28239.sql`: `show trace` plan shape differs from the answer (new-bug candidate)

- **Observed:** `test_sql_by_cci` compares with `answers/cbrd_28239.answer` (there is no `.answer_cci`). Each of three `show trace` statements expects a `HASHJOIN` with `BUILD`/`PROBE` under a temp scan. The actual trace has `SCAN (hash_probe: #?)` and `SUBQUERY (uncorrelated) > HASH BUILD #?`. The *raw* `test_sql` shard 03 JUnit has the same `hash_probe` lines. The testcase at `8d94c16d64` was added by cubrid-testcases `2d18e802e` (#4673, CBRD-28239, 2026-12-04 07:13Z). It checks the join method of host-variable queries in the trace.
- **Observed (history):** `cubrid-tcc history ... --suite test_sql` returns `SEEN_BEFORE`, 37 FAIL / 2 PASS, all on 2026-12-04, with different engine SHAs on PRs 8891, 8937, 8938, 8935, 8936, 8903, 8836, 8893, 8927, 8940, 8928, 8939, 8575, 8944, 8943, 8945, 8946, 8948, 8947, 8796, 8913, 8954, 8955, 8956 and others. This run is execution 246648 (shard 03, engine `2096884a17`, testcase `8d94c16d64`).
- **Observed (registry):** `test_sql_by_cci` verdict `known_job` (rule `sql-by-cci-every-branch-20270108`, no tracking issue; its `not_covered` text does not cover this symptom). Signature `trace-hashjoin-vs-hash-probe` and note 92 (2026-12-04, PR #8903 analysis) already describe this drift. `cubrid-jira-dup candidate-find` found no matching issue (closest: CBRD-28112, CBRD-26719, CBRD-28636, all about hash join behavior, not this answer). `cubrid-tc-health` (cached) classifies it as `untriaged_repeated` with no tracking issue.
- **Inference:** The answer from #4673 does not match the trace format of the current develop engine. The PR does not touch the optimizer, hash join, or trace output.
- **Unknown:** Whether the answer or the engine is wrong, and which develop change made the difference (note 92 says merge base `9506a1b8e2` already contains engine PR #8911).
- **Falsifier:** The case passes on `develop` `64f49d2054` with the same testcase revision.
- **Action:** File a `[TC][seems-broken]` JIRA issue under the December CI TC health EPIC (CBRD-28582) and fix the answer or the engine. Approve or reject the proposed rule.

## Baseline comparison

`collect-base` resolved target `develop` `a76b0c0f689b3148eb70d63901817872bfbdd3ce` and merge base `64f49d205457b91858c125c99513f1e372ef15ef` (observed 2026-12-04T18:08:10Z). Discovery used exact-commit statuses and check runs. Run 47364558117 reported PENDING for all four suites (test_medium later SUCCESS), and the collector observed every suite as `running`, without a validated summary. `baseline: unavailable`. No head failure is classified as shared or additional. `test_sql_by_cci` has no develop baseline by design.

## Testcase history scope

`cubrid-tcc 0.3.0`. `sync-data --run 47329459929` for `test_shell` and `test_sql` inserted 0 new snapshots (2–3 partial snapshots, 4 unavailable files; `missing_remaining` 3452). The history window is 2026-10-14 to 2026-12-04T18:00Z, `discovery_complete: false`. `cubrid-tcr` gives the shell sync hint `--missing --since 2026-11-20T18:15:31Z --until 2026-11-25T01:56:09Z`; it was not run. History for `test_sql_by_cci` is not available (no Chronicle suite). History does not establish identical root causes or exempt the PR from CI requirements.

## Registry writes and proposals

Writes done (then `cubrid-tc-health refresh --wait`, completed):

- `cubrid-tcr signature add shell/_06_issues/_23_1h/cbrd_24642/cases/cbrd_24642.sh --suite test_shell --id cbrd24642-login2-expect-diff --text "diff test_login.log test_login2.answer failed"`; the following `check --record` recorded this occurrence against it.
- `cubrid-tcr note` on `cbrd_24642.sh` (`test_shell`): this occurrence, the Chronicle counts, and the retained matching executions.

Proposed rules (not added; need user approval through `cubrid-tcr rule add` without `--yes` first):

- `cbrd_24642.sh` (`test_shell`), signature `cbrd24642-login2-expect-diff`, issue CBRD-28590: `known` flaky.
- `cbrd_28239.sql` (`test_sql`), signature `trace-hashjoin-vs-hash-probe`: `known` after a JIRA issue is filed.

## Actions

1. File a `[TC][seems-broken]` issue for `cbrd_28239.sql` and fix the answer or the engine (owner of cubrid-testcases #4673 / CBRD-28239).
2. Decide on the two proposed `cubrid-tcr` rules.
3. Run CI again after the `cbrd_28239` fix reaches `develop` and `tc/pr-8954`, or analyze again after the merge-base run 47364558117 completes to get a baseline.
4. The `test_sql` shard 01 JUnit/summary_info mismatch (19 PL/CSQL cases) repeats on many PRs. It needs a CI infrastructure fix; it does not block this PR's evidence for other cases.

## Evidence files

- Head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8954/2096884a17d572f13416b03a29e95679e0172c0d/providers/github-actions/runs/47329459929/attempts/1/` (`test_shell/summary.json`, `test_shell/failures/shell_06_issues_23_1h_cbrd_24642_cases_cbrd_24642_sh-2c13a5466c/`, `test_sql_by_cci/summary.json`, `test_sql_by_cci/failures/sql_13_issues_26_2h_cases_cbrd_28239_sql-0336b20995/`, `test_sql/raw/collect/failed.list`, `test_sql/raw/shards/01/summary_info`, `test_sql/raw/shards/03/linux_sql_64bit_optdebug.xml`)
- Baseline observation: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/64f49d205457b91858c125c99513f1e372ef15ef/observations/20261204T180919.162651655Z-125605-0`
- Chronicle executions: 246703 (this shell failure), 235165, 230931, 222969, 216795 (earlier `cbrd_24642` failures), 246648 (this `cbrd_28239` test_sql failure)
