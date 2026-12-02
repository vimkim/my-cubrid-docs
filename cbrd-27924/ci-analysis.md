# CI analysis: PR #8845 at `57c6925c23` (cubrid-ci-watch request 181)

> **Warning report.** The collection observation is `incomplete`: the
> `test_sql` suite has no validated summary (collector integrity check, see
> below). `report_mode.py` permits only `warning` mode. This snapshot does
> **not** support a regression or root-cause conclusion. The two `test_shell`
> failures below come from a validated suite summary and are listed as
> validated evidence with their history, not as attributed causes.

## Result

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8845](https://github.com/CUBRID/cubrid/pull/8845) — [CBRD-27924] Apply OOS placement to rows that compactdb -S rewrites |
| Pinned head | `57c6925c23650f72e720fca51b006c962d781fc1` |
| Run | [46894480396](https://github.com/CUBRID/cubrid/actions/runs/46894480396) attempt 1 |
| Report mode | `warning` (`regression_conclusions_allowed: false`, `comparison_scope: none`) |
| Red regression suite | `test_shell`: 2 failures, both on testcases added to TC `develop` on 2026-12-02 |
| Red non-regression check | `TC Merge Gate / Check TC PRs` (isolation gate, deferred) |
| Baseline | `unavailable` — merge-base develop run was still running |
| Summary classification | `incomplete_evidence` |
| Auto rerun | not recommended (see [Actions](#actions)) |

Observed facts that a later full analysis can use:

- Both failing shell testcases fail on many other develop-based PRs on
  2026-12-02 with the same observed signature. Their TC blobs in
  `tc/pr-8845` equal the TC `develop` blobs.
- PR #8845 changes only `compactdb`, `heap_file.c`, and client/server
  interface files. It does not change `query_planner.c` or connection-worker
  code.
- No `cubrid-tcr` known-issue rule and no active JIRA issue covers either
  failure.

## CI snapshot

Status snapshot: `cubrid-ci status 8845` at 2026-12-02T17:30Z (UTC).

| Suite / check | Commit status | Collection state | Summary | Counts (tests / passed / failures / errors / skipped) |
| --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | completed | validated | 975 / 975 / 0 / 0 / 0 |
| `test_sql` | SUCCESS | `collection_failed` | absent | not validated |
| `test_shell` | FAILURE | completed | validated | 3768 / 3736 / 2 / 0 / 30 (run 3738, unrun 0) |
| `test_sql_by_cci` | SUCCESS | completed | validated | 18009 / 18009 / 0 / 0 / 0 |
| `TC Merge Gate / Check TC PRs` | FAILURE | not collected (not a suite) | — | run [46894380831](https://github.com/CUBRID/cubrid/actions/runs/46894380831): "TC changes are not on TC develop yet" |

All four suites come from run 46894480396 attempt 1. `test_sql_by_cci` was
included because the head reports a `gha-ci: test_sql_by_cci` status.

## Evidence scope

| Item | Value |
| --- | --- |
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`; `verify` available |
| Collection start | 2026-12-02T17:30:41Z; `collected_at` 2026-12-02T17:30:59Z |
| Collect exit / verify exit | `4` (integrity) / `3` (incomplete) |
| Assessment | identity `established`, observation `incomplete`, manifest `validated`, requested_summaries `partial`, result_matches_observation `true`, requested_suites_reconciled `true` |
| Evidence directory | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8845/57c6925c23650f72e720fca51b006c962d781fc1` |
| Observation | `observations/20261202T173044.077303749Z-1679927-0` |
| Engine build | debug, namespace `pr`, run 46894480396 attempt 1 (per shard) |
| Shell testcases | `CUBRID/cubrid-testcases-private-ex` `ea043bd2534051aa8bd6287133e39f8920b7baf7` (`tc/pr-8845`) |
| Medium / SQL-by-CCI testcases | `CUBRID/cubrid-testcases` `2329d9635fb337675fb552334509ae2f6f92bdea` |
| Binary budget | 0 of 536870912 bytes consumed; no binaries |

### Acquisition ledger

| Suite | Shards | Shard state |
| --- | --- | --- |
| `test_medium` | 1 | all `retained` |
| `test_shell` | 50 | all `retained` |
| `test_sql` | 10 | all `retained` (raw only; no validated summary) |
| `test_sql_by_cci` | 10 | all `retained` |

### Structured diagnostic: `test_sql`

```text
suite: test_sql  kind: integrity  diagnostic: identity_or_integrity
result identity mismatch: shard 01 JUnit omits 19 testcases that summary_info
reports (summary_info 3562/0/0, JUnit 3543/0/0 passed/failed/skipped)
```

The 19 omitted cases are all under
`sql/_05_plcsql/_01_testspec/_05_bug_fix/` (`cbrd-27500`, `cbrd-27556`,
`cbrd-27584`, `cbrd-27633`, `cbrd-27634`, `cbrd-27742`, `cbrd-27927`).
The commit status of `test_sql` is SUCCESS, but this snapshot does not
validate a `test_sql` verdict.

Context (observation, not attribution): the same "shard 01 JUnit omits 17–19
testcases" diagnostic appears in about 60 earlier retained `cubrid-ci`
observations for other PRs and develop commits since 2026-11-10. It recurs
independently of this PR.

## Validated failure inventory (`test_shell`)

| # | Testcase | Shard | Result | Observed signature | `cubrid-tcr` verdict | Baseline class | PR relation | Confidence |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` | 41 | failure | gdb: `Function "qo_plan_cmp" not defined`, breakpoint pending, no `CASE` line in all cases; `PROBE ERROR Couldn't write extended state status: Bad address` | `no_match` (signature `cbrd27139-gdb-qo-plan-cmp-undefined`) | `uncomparable` (baseline unavailable) | not assessed (warning mode) | — |
| 2 | `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | 15 | failure | `NOK S2: in none of 5 rounds did the busy sessions attach uneven: (10 10 10 10) (10 10 11 9) (10 10 10 10) (10 10 10 10) (10 10 10 10)`; S1 checks 1–9 OK | `no_match` (signature `cbrd28270-s2-precondition-never-uneven`) | `uncomparable` (baseline unavailable) | not assessed (warning mode) | — |

Reconciliation: head failures 2 = shared 0 + additional 0 + uncomparable 2;
base-only 0 (no validated baseline). Errors 0.

### Testcase source (exact revision)

Read with `git show ea043bd25:<path>` from
`~/gh/cubrid-testcases-private-ex/develop` (no checkout change).

- `cbrd_27139.sh` sets a gdb breakpoint on `qo_plan_cmp` and calls it
  through gdb python probes. Added by TC commit `3850df5d3`
  ([CBRD-27139], #5205, 2026-12-02 13:10 KST). Blob `42180f53`, equal to the
  local `origin/develop` blob.
- `cbrd_28270.sh` S2 starts the server up to 5 rounds and needs one round with
  uneven busy-session attachment as its precondition. Added by TC commit
  `0c6a7c045` ([CBRD-28270], #5150, 2026-12-02 21:11 KST). Blob `ac385c03`,
  equal to the local `origin/develop` blob.

Limitation: the local `origin/develop` tip was `0c6a7c045`
(2026-12-02 21:11 KST) at analysis time; a later TC fix is not excluded.

## Baseline comparison

| Item | Value |
| --- | --- |
| Target | `develop` tip `fc874e82ad819596628c9503d260dfd7b7b0756a` |
| Merge base | `fc874e82ad819596628c9503d260dfd7b7b0756a` (equals target tip) |
| Observed at | 2026-12-02T17:31:22Z |
| Discovery | exact-commit statuses and check runs, all pages; no repository-wide scan |
| Selected run | [46915165735](https://github.com/CUBRID/cubrid/actions/runs/46915165735) |
| Suite states | all four `running`, no validated summary |
| `collect-base` exit / `verify` exit | `3` / `3` |
| Baseline verdict | `unavailable` |
| Observation | `commits/fc874e82…/observations/20261202T173244.243774711Z-1706362-0` |

No comparison is possible from this snapshot. Every head failure is
`uncomparable`.

## Testcase history (Chronicle)

`cubrid-tcc 0.3.0`. Run 46894480396 `test_shell` synced once
(`sync-data --run 46894480396 --suite test_shell --revisit-limit 0`:
50 snapshots, 3692 observations, 3 partial snapshots, 2 unavailable files).
Queries: `cubrid-tcc history <path> --suite test_shell --json`.

| Testcase | Result | Selected occurrence | History |
| --- | --- | --- | --- |
| `cbrd_27139.sh` | `SEEN_BEFORE` | id 208708, run 46894480396 shard 41, engine `57c6925c23`, TC `ea043bd253` | 60 FAIL / 0 PASS, first 2026-12-02T05:05Z (PR 8803), across about 40 PRs with different engine and TC SHAs |
| `cbrd_28270.sh` | `SEEN_BEFORE` | id 208682, run 46894480396 shard 15, engine `57c6925c23`, TC `ea043bd253` | 9 FAIL / 4 PASS. The 4 PASS are on PR 8740 heads (2026-11-26 to 2026-12-01, TC `5a799307ea`/`61fda58b8a`). All 9 FAIL are on develop-based PRs after 2026-12-02T15:32Z (PRs 8895, 8868, 8754, 8838, 8896, 8848, 8837, 8845) |

Assessment:

- `cbrd_27139`: no passing occurrence exists. Flakiness is not established;
  the history shows a consistent failure on every indexed run.
- `cbrd_28270`: every run after the TC reached develop-based PRs failed.
  Flakiness is not established.
- Symptom match is based on `cubrid-tcr` signature records and earlier
  analysis notes (#29–#43); retained bytes of the other occurrences were not
  re-read in this analysis.
- Gap: `cubrid-tcr` reports `sync_hint` for the window
  2026-11-19T06:08Z – 2026-11-25T01:56Z (`--missing`). It predates both TCs
  and does not affect these histories. Not run inline.

## JIRA duplicate check

`cubrid-jira-dup candidate-find --json` (2026-12-02T17:4xZ):

| Failure | Top candidates | Active issue for this CI failure? |
| --- | --- | --- |
| `cbrd_27139` gdb `qo_plan_cmp` undefined | CBRD-27146 (Develop, qo_plan_cmp 2nd redesign), CBRD-27130 (Resolved), CBRD-27139 (Tested), CBRD-27910 (Open) | No |
| `cbrd_28270` S2 precondition | CBRD-28288 (Resolved), CBRD-28270 (Resolved), CBRD-26406 (Closed) | No |

## Actions

1. **Do not auto-rerun.** No `cubrid-tcr` known rule covers either failure,
   neither has verified flaky history, and `cbrd_27139` failed 60/60
   indexed runs. A `/run rerun 46894480396` would most likely repeat both
   failures.
2. Wait for develop run 46915165735 at `fc874e82` to finish, then repeat
   this analysis to get an exact baseline comparison.
3. Owner of the TC/CI side: open or link a JIRA issue for each develop-wide
   failure (`cbrd_27139` gdb symbol, `cbrd_28270` S2 precondition), then a
   `cubrid-tcr` known-issue rule can be approved (proposed below).
4. `test_sql` collection integrity: the recurring shard-01 JUnit omission
   needs a collector or CI-artifact fix; it is not a test verdict.
5. `Check TC PRs`: isolation gate. Deferred to the final merge handoff; do
   not close or merge TC PRs now.

### `cubrid-tcr` writes in this analysis

- `check --ci-attempt <test_shell dir> --record`: recorded both occurrences
  (`cbrd27139-gdb-qo-plan-cmp-undefined`, `cbrd28270-s2-precondition-never-uneven`;
  `record.result: added`).
- `note` #46 on `cbrd_27139.sh` and #47 on `cbrd_28270.sh` (run 46894480396).

### Proposed rules (not approved; user decision)

```bash
cubrid-tcr rule add --id cbrd27139-gdb-qo-plan-cmp-undefined \
  --signature cbrd27139-gdb-qo-plan-cmp-undefined --issue <CBRD-issue-to-open> \
  --not-covered "any cbrd_27139 output that has CASE lines or a server crash"
cubrid-tcr rule add --id cbrd28270-s2-precondition-never-uneven \
  --signature cbrd28270-s2-precondition-never-uneven --issue <CBRD-issue-to-open> \
  --not-covered "any S1 NOK, any S2 NOK after the precondition holds, or a crash"
```

Run each without `--yes` first and show the output. An issue key (or `--expires`) is needed before approval.

## Evidence files

- Head observation: `observations/20261202T173044.077303749Z-1679927-0/{request.json,result.json}` under the evidence directory.
- `test_shell` summary: `providers/github-actions/runs/46894480396/attempts/1/test_shell/summary.json`
- Failure files: `…/test_shell/failures/shell_06_issues_26_2h_cbrd_27139_cases_cbrd_27139_sh-a09e056b7e/{message.txt,diff.txt,metadata.json}` and `…/shell_40_guava_cbrd_28270_cases_cbrd_28270_sh-48a72d8e6e/{message.txt,diff.txt,metadata.json}`
- Baseline observation: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/fc874e82ad819596628c9503d260dfd7b7b0756a/observations/20261202T173244.243774711Z-1706362-0`
- Machine summary: `~/.local/state/cubrid-pr-flow/runs/pr-8845-57c6925c23-req-181-analysis-summary.json`

## Update 2026-12-03 (WT#1175 supervision): `test_shell` evidence validated

| Field | Value |
|---|---|
| Collector | `cubrid-ci 0.2.0 (fd05d75dc8ab, release)` |
| Head collection | `test_shell` only, run 46894480396 attempt 1; `cubrid-ci collect` exit 0, `cubrid-ci verify` exit 0, `report_mode` = `full` |
| Counts | planned 3768, run 3738, passed 3736, failures 2, errors 0, skipped 30 |
| Other suites (status snapshot) | `build (debug)`, `build (release)`, `test_medium`, `test_sql`, `test_sql_by_cci`: SUCCESS. `Check TC PRs`: FAILURE (TC Merge Gate; the TC PRs stay open until the final merge handoff) |
| Baseline | `collect-base` exit 3: merge-base develop run 46915165735 at `fc874e82` is still `running`; baseline `unavailable`, comparison `uncomparable` |

The validated failure inventory is the same two cases as above: `cbrd_27139` (gdb cannot resolve `qo_plan_cmp`) and `cbrd_28270` (S2 precondition: busy sessions never attach unevenly).

- Observed: both signatures fail on every develop-based PR in Chronicle (`cbrd_27139` 60 FAIL / 0 PASS since 2026-12-02T05:05Z; `cbrd_28270` 9 FAIL / 0 PASS after the #8740 merge). The PR changes compactdb and heap code only; it changes neither `query_planner.c` nor the connection workers. Neither testcase has a fix on engine or TC develop at this check.
- Inference: PR relation `unlikely` for both (confidence high from history, not from an exact baseline). Falsifier: the develop run 46915165735 at `fc874e82` passes either case.
- Decision: hold PR #8845 as `blocked_on_develop_tc`. No rerun, because a rerun repeats both failures. `cubrid-tcr` notes were added to both testcases (actor `claude-cbrd-27924`). No JIRA issue and no `cubrid-tcr` rule were added; those need user approval.
- Next: when develop fixes either testcase (or develop run 46915165735 shows the cases pass), sync `tc/pr-8845` or rerun as `cubrid-ci-trigger` selects.
