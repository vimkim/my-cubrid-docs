# CI analysis: PR #8844 (CBRD-28051), run 46946208832 — warning report

> **Warning: this snapshot does not support a regression or root-cause conclusion.** `cubrid-ci verify` exited 3 (`observation: incomplete`, `requested_summaries: partial`). `report_mode.py` allows only `warning`. The cause is `test_sql`. Its GitHub status is SUCCESS, but the collector rejected its evidence with an integrity error. The failing suite, `test_shell`, has a validated summary. Its facts are below as observations only.

**Result:** `test_shell` has 2 failures in a validated summary: `cbrd_27139` and `cbrd_28270`. Both have the same signature in the validated `test_shell` result of the exact merge base, develop `fc874e82`. The testcase directories are byte-identical on both sides. Each failure has an open JIRA tracking issue, CBRD-28579 and CBRD-28580. No `cubrid-tcr` `known` rule covers them (verdict `no_match`). Chronicle shows `cbrd_27139` with 89 FAIL and 0 PASS, so a rerun will repeat it. **Do not rerun automatically.** Two rules are proposed below and need approval.

**Next action:** Approve or reject the two proposed `cubrid-tcr` rules, or wait for the CBRD-28579 and CBRD-28580 fixes on develop. Then rebase or rerun.

## Scope

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#8844](https://github.com/CUBRID/cubrid/pull/8844), base `develop` |
| Pinned head | `492c57463761a38f95fed392c5645e379675d479` |
| Run | [46946208832](https://github.com/CUBRID/cubrid/actions/runs/46946208832) attempt 1 |
| Suites requested | `test_medium`, `test_sql`, `test_shell`, `test_sql_by_cci` (the head reports `gha-ci: test_sql_by_cci`) |
| Collected | 2026-12-02T23:35:53Z, observation `20261202T233546.601951628Z-3327564-0` |
| Collector | cubrid-ci 0.2.0 (fd05d75dc8ab, release); `collect` exit 4, `verify` exit 3 |
| Report mode | `warning`; head identity `established`, manifest `validated` |
| Evidence dir | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8844/492c57463761a38f95fed392c5645e379675d479` |
| TC revision (shell) | private-ex `6167d3f4c3db46d640d6c972e6dcf5379805bf86` (`tc/pr-8844`), engine build `492c574637` debug |
| Request | cubrid-ci-watch request 187 |

## Suite states

| Suite | CI status | Collection | Verdict | Counts |
|---|---|---|---|---|
| test_medium | SUCCESS | completed, validated | pass | 975 planned, 975 passed |
| test_sql | SUCCESS | **collection_failed** (integrity) | unknown | — |
| test_shell | FAILURE | completed, validated | fail | 3767 planned, 3737 run, 3735 passed, 2 failures, 0 errors, 30 skipped |
| test_sql_by_cci | SUCCESS | completed, validated | pass | 18013 planned, 18013 passed |

The `test_sql` diagnostic is `kind: integrity`, `diagnostic: identity_or_integrity`: "shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0)". The 19 omitted cases are all under `sql/_05_plcsql/_01_testspec/_05_bug_fix/`. The baseline shows the same error (see below). Earlier analyses saw it too, for example `cbrd-28379/ci-analysis.md` and `CBRD-28062/ci-analysis-7544aced71.md`. A recollection of this run will not clear it. This analysis did not bypass the error. Other checks: `github-actions: Check TC PRs` is FAILURE. It is a TC gate and not a regression suite. It is outside this analysis.

## Failure inventory (validated `test_shell` evidence)

| # | Testcase | Shard | Observed signature | Baseline | `cubrid-tcr` | PR relation | Confidence |
|---|---|---|---|---|---|---|---|
| 1 | `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` | 42 | Every case NOK: "no CASE line in the gdb output … Function \"qo_plan_cmp\" not defined. Breakpoint 1 (qo_plan_cmp) pending." | `also_observed_on_base` (shard 40) | `no_match`; signature `cbrd27139-gdb-qo-plan-cmp-undefined`; links CBRD-28579 (tracks, Open) | unlikely | high (bounded by warning mode) |
| 2 | `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | 15 | Step 10 NOK: "S2: in none of 5 rounds did the busy sessions attach uneven: (10 10 10 10) ×5" | `also_observed_on_base` (shard 15, spreads include one `(9 11 10 10)`) | `no_match`; signature `cbrd28270-s2-precondition-never-uneven`; links CBRD-28580 (tracks, Open) | unlikely | high (bounded by warning mode) |

Reconciliation: head failures 2 = 2 shared with the baseline + 0 additional + 0 uncomparable. Baseline-only failures in `test_shell`: 0.

Observations behind the `unlikely` relation:

- PR files: `schema_manager.c/.h`, `execute_schema.c`, `error_code.h`, the message catalogs, and OOS unit tests. The PR does not change `query_planner.c` (which defines `qo_plan_cmp`). It does not change connection-worker placement.
- Both testcase directories have equal trees at the head TC SHA and the baseline TC SHA. The `cbrd_27139` tree is `df086b3e…` and the `cbrd_28270` tree is `ca04b669…`.
- Falsifier: a develop build at `fc874e82` or later that passes either testcase while this head still fails it.

## Baseline comparison

| Item | Value |
|---|---|
| Target / merge base | `develop` tip `fc874e82ad819596628c9503d260dfd7b7b0756a` = exact merge base |
| Baseline run | [46915165735](https://github.com/CUBRID/cubrid/actions/runs/46915165735) attempt 1, exact-commit status links |
| Baseline state | `partial_exact` (`collect-base` exit 4, `verify` exit 3) |
| Validated suites | `test_medium` (pass), `test_shell` (fail, 2 failures), `test_sql_by_cci` (pass) |
| Not validated | `test_sql`: same shard 01 JUnit omission of 19 plcsql cases |
| Baseline TC (shell) | private-ex `0c6a7c045466055d4fd4e0bc3c2024b95f32fd41` (`develop`), build `fc874e82` debug |

The `test_shell` failure set is the same on head and baseline: the same two testcases with the same signatures.

## Testcase history (`cubrid-tcc 0.3.0`)

I ran `cubrid-tcc sync-data --run 46946208832 --suite test_shell --revisit-limit 0`. Result: 3691 observations, 3 partial snapshots, 5 unavailable files. Then I ran `cubrid-tcc history <case> --suite test_shell`.

- `cbrd_27139`: `SEEN_BEFORE`, 89 FAIL and 0 PASS. The first failure was on 2026-12-02T05:05Z. The failures occur on develop and on many PR heads (8547, 8837, 8838, 8845, 8848, 8889, …). The selected occurrence is run 46946208832, shard 42, engine `492c574637`, TC `6167d3f4`. History gives no flakiness evidence: the failure is deterministic.
- `cbrd_28270`: `SEEN_BEFORE`, 18 FAIL and 6 PASS. Four passes are on PR 8740 heads from before it merged. One pass is a same-engine rerun: engine `1c52144043`, TC `bd924ea2`, PR 8883, run 46911657086 FAIL and then run 46941393818 PASS. One pass is on PR 8897. Since 2026-12-02T15:32Z, develop-based runs fail on most attempts. The evidence shows partial flakiness but does not establish a "verified flaky" state.
- Gap: `sync_hint` reports unindexed shell runs from 2026-11-19 to 2026-11-25. This analysis did not sync that window.

## JIRA duplicate check (`cubrid-jira-dup candidate-find --json`)

- `cbrd_27139`: the top candidate is CBRD-28579 (Open, the tracking issue). The other candidates are CBRD-27146 (Develop, qo_plan_cmp redesign) and CBRD-27139 (Closed, the original fix).
- `cbrd_28270`: the top candidate is CBRD-28580 (Open, the tracking issue). The other candidates are CBRD-28288 (Resolved) and CBRD-28270 (Closed).
- There are no new-bug candidates. An active issue tracks each failure.

## `cubrid-tcr` writes and proposals

- `check --ci-attempt … --record`: both failures were recorded against existing signatures (`record.result: added`).
- Notes were added for both testcases. Each note records run 46946208832, the baseline match, and the tracking issue.
- **Proposed rules** (dry run only, nothing written; these need user approval):
  - `cbrd-28579-gdb-qo-plan-cmp-undefined`: signature `cbrd27139-gdb-qo-plan-cmp-undefined`, issue CBRD-28579.
  - `cbrd-28580-s2-precondition-never-uneven`: signature `cbrd28270-s2-precondition-never-uneven`, issue CBRD-28580.

## Rerun recommendation

Not eligible for an automatic rerun. No `known` rule covers either failure. `cbrd_27139` is deterministic (0 PASS in 89 runs), so a `/run rerun` will fail again. Rerun or rebase after the CBRD-28579 and CBRD-28580 fixes reach develop, or after the proposed rules are approved and the gate accepts known failures.

## Unknowns

- `test_sql` testcase verdicts are not validated. The only `test_sql` evidence is the GitHub SUCCESS status.
- This analysis did not examine the root cause of either shell failure. Both are outside PR scope and are tracked in JIRA.
