# CI analysis: PR #9305 at `dbb0e0042f` (warning report)

**This snapshot does not support a conclusion about test regressions or root causes.** The CI run did not build or test the PR head. Its `merge` job stopped because the PR branch conflicts with `develop`.

## Summary

- **Result:** gha-ci run [50002424560](https://github.com/CUBRID/cubrid/actions/runs/50002424560) (attempt 1, `issue_comment` trigger) failed in the `merge` job, at the step "Merge the base branch into the engine, the testcases and CTP". The log says `merging develop a121b47 conflicts in cubrid`. The build jobs, `plan`, and all test shards were skipped. Every `gha-ci:` status for the head shows `conflict with develop a121b47 in cubrid. /run medium shell sql sql_by_cci head tests the branches as they are`.
- **Classification:** `pr_defect` (branch state, not a code defect). The workflow script says "a conflict is the PR's to fix". The PR branch must take in current `develop` and resolve the conflict.
- **Conflicting file:** one file only, `unit_tests/AGENTS.md`. A local `git merge-tree --write-tree` of head and `develop` `a121b471cc` exits `1` and names only this file. The other files that both sides changed (`cs/`, `cubrid/`, `sa/CMakeLists.txt`, `src/executables/util_cs.c`, `unit_tests/CMakeLists.txt`) merge automatically. GitHub also reports `mergeability: CONFLICTING`.
- **Rerun:** not eligible. A `/run rerun` or a failed-job rerun merges the same `develop` tip again and hits the same conflict. There is no test record to carry forward.
- **Next action:** rebase `CBRD-29094` onto current `develop` (or merge `develop` into it). Resolve the one table row in `unit_tests/AGENTS.md` so that it lists both `alloc_error/` and `histogram/`. Then push and post `/run` for full CI.

## CI snapshot

Status was fetched at 2026-12-17T07:46Z (analysis date 2026-12-17, Asia/Seoul). The PR is open, Draft, and `REVIEW_REQUIRED`.

| Check | State | Run | Description |
|---|---|---|---|
| gha-ci: build (debug) | FAILURE | 50002424560 | conflict with develop a121b47 in cubrid |
| gha-ci: build (release) | FAILURE | 50002424560 | conflict with develop a121b47 in cubrid |
| gha-ci: test_medium | FAILURE | 50002424560 | conflict with develop a121b47 in cubrid |
| gha-ci: test_sql | FAILURE | 50002424560 | conflict with develop a121b47 in cubrid |
| gha-ci: test_shell | FAILURE | 50002424560 | conflict with develop a121b47 in cubrid |
| gha-ci: test_sql_by_cci | FAILURE | 50002424560 | conflict with develop a121b47 in cubrid |
| continuous-integration/appveyor/pr | FAILURE | (AppVeyor) | Not analyzed; outside the gha-ci scope of this skill. |

Job results for run 50002424560:

| Job | Result | Failed step |
|---|---|---|
| gate | success | |
| merge | **failure** | Merge the base branch into the engine, the testcases and CTP |
| build status | success | |
| build (debug/release) | skipped | |
| plan | skipped | |
| shell/sql/medium/sql_by_cci shards | skipped | |
| shell/sql/medium/sql_by_cci `/ collect` | failure | Check the run directory (no run directory exists because no shard ran) |
| status jobs (per suite) | success | |

## Evidence scope

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#9305](https://github.com/CUBRID/cubrid/pull/9305), `[CBRD-29094] Catch allocation failures in file tracker and backup paths` |
| Pinned head | `dbb0e0042f0ea5aab62fc6467effde50cc0575dc` (commits `bace2190b6`, `dbb0e0042f` on top of the merge base) |
| Develop tip merged by CI (`GATE_E`) | `a121b471cc39812e3fa97768223e949a0306d9d5` |
| Requested suites | `test_medium`, `test_sql`, `test_shell`, `test_sql_by_cci` (the head reports a `test_sql_by_cci` status) |
| Collector | `cubrid-ci 0.2.0 (2e30adb921cc, release)` |
| Collection | started 2026-12-17T07:46:28Z, exit `3` (unavailable) |
| Verification | `cubrid-ci verify` exit `3`: identity `established`, observation `incomplete`, manifest `validated`, requested summaries `none` |
| Report mode | `report_mode.py`: `warning`, regression conclusions not allowed, comparison scope `none` |
| Evidence directory | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9305/dbb0e0042f0ea5aab62fc6467effde50cc0575dc/observations/20261217T074631.774239907Z-3923034-0` |
| Testcase revisions | None. The merge job stopped before a build pinned the testcases. The log shows that `cubrid-testcases` resolved to `a4ca714aa3` and `cubrid-testcases-private-ex` to `918bf363ba` (pin for `a121b47`) before the engine merge failed. |

### Acquisition ledger

| Suite | State | Summary | Diagnostic |
|---|---|---|---|
| test_medium | collection_failed | absent | stage `plan_metadata`: `GET .../runs/50002424560/medium/plan/split.meta returned 404`, 0 bytes |
| test_sql | collection_failed | absent | stage `plan_metadata`: `GET .../runs/50002424560/sql/plan/split.meta returned 404`, 0 bytes |
| test_shell | collection_failed | absent | stage `plan_metadata`: `GET .../runs/50002424560/shell/plan/split.meta returned 404`, 0 bytes |
| test_sql_by_cci | collection_failed | absent | stage `plan_metadata`: `GET .../runs/50002424560/sql_by_cci/plan/split.meta returned 404`, 0 bytes |

The 404s agree with the job table: the `plan` job was skipped, so no split plan exists. No shard was retained. The binary budget was not used (0 of 536870912 bytes).

## Failure inventory

| Scope | Result | Observed signature | Baseline class | Category | PR relation | Confidence |
|---|---|---|---|---|---|---|
| `merge` job (all suites) | job-level failure | `merging develop a121b47 conflicts in cubrid` | uncomparable | merge conflict | direct | high |

Testcase failures: 0 observed, because no testcase ran. Head/shared/additional/uncomparable/base-only testcase counts: 0/0/0/0/0.

## Cause: merge conflict with `develop` in `unit_tests/AGENTS.md`

**Observed.**

- The merge job log ends with `##[error]merging develop a121b47 conflicts in cubrid`. The CTP and testcase checkouts completed before the error.
- In the local `CUBRID/cubrid` checkout `/home/vimkim/gh/cb/develop` (contains both commits; read only), `git merge-tree --write-tree --name-only --no-messages dbb0e0042f a121b471cc` exits `1` and lists only `unit_tests/AGENTS.md`.
- The merge base of head and `a121b471cc` is `dd8965df30` (develop tip at 2026-12-17 15:00 KST). This is also the target SHA that `cubrid-ci collect-base` resolved. `dd8965df30..a121b471cc` has 9 commits. Only `1d194dc695` [CBRD-29028] (#9268) changes `unit_tests/AGENTS.md`.
- Both sides edit the same table row (line 11, the Catch2 directory list):
  - PR head adds `` `alloc_error/`, `` at the start of the list (new unit test `unit_tests/alloc_error/`).
  - `develop` `1d194dc695` adds `` `histogram/`, `` after `` `double_write_buffer/` ``.

**Inference.** This is a one-line documentation conflict. The correct resolution keeps both entries in alphabetical order: `` `alloc_error/`, `bestspace_map/`, ..., `double_write_buffer/`, `histogram/`, `json_builder/`, ... ``. Both sides also add a unit-test subdirectory to `unit_tests/CMakeLists.txt`. Git merges that file automatically, but the merged file should be checked so that both `alloc_error` and `histogram` are still registered.

**Unknowns.** Whether the merged head builds and passes the test suites. Only a new build and test run can answer this. The AppVeyor failure was not analyzed.

**Falsifier.** If a `/run` on a branch that contains `a121b471cc` (or a later `develop`) still fails in `merge` with a conflict, the conflict comes from another source. If `git merge-tree` against the new `develop` tip is clean before the push, the conflict is gone.

**Next action.** Rebase `CBRD-29094` onto `origin/develop` (or merge it in). Resolve `unit_tests/AGENTS.md` as above and check `unit_tests/CMakeLists.txt`. Build and run `test_alloc_error` locally. Push, then post `/run` for full CI. The CI status also offers `/run medium shell sql sql_by_cci head`, which tests the branch without the merge. That run does not show merge readiness. Use it only for an early signal.

## Baseline comparison

`cubrid-ci collect-base` resolved target `develop` `dd8965df30b1c7d60528878510e04172bbb462bd` as the exact merge base (observed 2026-12-17T07:47:49Z). Collection exit `3`. Verification gives baseline `unavailable`: all four suites are `not_observed` on the merge base. There is no head testcase evidence, so no comparison was possible. Note that the CI run merges the newer `develop` tip `a121b471cc`, not this merge base. The baseline observation directory is `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/dd8965df30b1c7d60528878510e04172bbb462bd/observations/20261217T074959.360466075Z-4041494-0`.

## Known-issue and history checks

| Check | Result |
|---|---|
| `cubrid-tcr check --job "merge" --engine dbb0e0042f` | `no_match` |
| `cubrid-tcr check --job "build (release)"` | `no_match` |
| `cubrid-tcr check --job "<suite> / collect"` for medium, shell, sql | `no_match` |
| `cubrid-tcr check --job "sql_by_cci / collect"` | `known_job`, rule `sql-by-cci-every-branch-20270108` (no tracking issue). The rule covers noisy `sql_by_cci` testcase failures. It does not describe a merge conflict, so it does not explain this failure. |
| `cubrid-tcc sync-data --run 50002424560` | 1 run read, 0 observations, 0 failures (no testcase ran). |
| `cubrid-tcc failures --pr 9305` / `--run 50002424560` | 0 retained failures. The only earlier indexed run for the PR, 49990166799, was cancelled and recorded no failures. |
| `cubrid-tc-health pr 9305 --no-fallback` (cached snapshot, generated 2026-12-17T07:36:17Z) | `total_failures: 0`, no blocking cases. The snapshot is older than run 50002424560 and does not cover it. |
| `cubrid-jira-dup candidate-find` | Not run. The only failure is caused directly by the PR branch, so there is no non-PR failure candidate. |

The per-testcase history check (`cubrid-tcc`) does not apply because no testcase ran or failed.

## TCR records

No `cubrid-tcr` writes. A merge conflict is specific to this branch state and is not a recurring testcase signature. No rule is proposed.

## Actions

1. **(P1)** Rebase `CBRD-29094` onto current `develop` and resolve `unit_tests/AGENTS.md` (keep both `alloc_error/` and `histogram/`). Check that `unit_tests/CMakeLists.txt` registers both subdirectories.
2. **(P1)** Build, run `test_alloc_error`, push, and post `/run` for full gha-ci.
3. **(P2)** Run `cubrid-ci-analyze` again on the new head after CI finishes.

## Evidence files

- Status, collection, verification, baseline, `cubrid-tcr`, `cubrid-tcc`, and `cubrid-tc-health` JSON, and the merge job log: `~/.local/state/cubrid-pr-flow/runs/ci-analyze-9305-req278/` (disposable).
- Retained collector observations: the head and baseline evidence directories above.
- Machine-readable summary: `~/.local/state/cubrid-pr-flow/runs/pr-9305-dbb0e0042f-req-278-analysis-summary.json`.
