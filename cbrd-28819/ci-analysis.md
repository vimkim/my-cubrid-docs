# CI analysis: PR #9222 at `a2b8179de8` (warning report)

**No regression or root-cause conclusion about tests is supported by this snapshot.** The CI run did not build or test the PR head. Its `merge` job stopped because the PR branch conflicts with `develop`.

## Summary

- **Result:** gha-ci run [49993849945](https://github.com/CUBRID/cubrid/actions/runs/49993849945) (attempt 1) failed in the `merge` job, at the step "Merge the base branch into the engine, the testcases and CTP". The log says `merging develop 1d194dc conflicts in cubrid`. The build jobs and all test shards were skipped. Every `gha-ci:` status for the head shows `conflict with develop 1d194dc in cubrid`.
- **Classification:** `pr_defect` (branch state, not a code defect). The workflow text says "a conflict is the PR's to fix". The PR branch must take in current `develop` and resolve the conflict.
- **Conflicting files** (local `git merge-tree` check of head against `develop` `1d194dc695`): `src/query/vacuum.c` (4 hunks), `src/query/vacuum.h` (1 hunk), `src/storage/heap_file.c` (1 hunk), and `unit_tests/oos/CMakeLists.txt` (2 hunks). GitHub also reports `mergeability: CONFLICTING`.
- **Rerun:** not eligible. A `/run rerun` or a failed-job rerun merges the same `develop` tip again and hits the same conflict. No test record exists to carry forward.
- **Next action:** merge or rebase current `develop` into `CBRD-28819`, resolve the four files, and check the merged vacuum rerun logic against `450e05e2e4` ([CBRD-28276], #9124). Then push and run full CI (`/run`).

## CI snapshot

Status was fetched at 2026-12-17T06:43:34Z. The PR is open, Draft, and `REVIEW_REQUIRED`.

| Check | State | Run | Description |
|---|---|---|---|
| gha-ci: build (debug) | FAILURE | 49993849945 | conflict with develop 1d194dc in cubrid |
| gha-ci: build (release) | FAILURE | 49993849945 | conflict with develop 1d194dc in cubrid |
| gha-ci: test_medium | FAILURE | 49993849945 | conflict with develop 1d194dc in cubrid |
| gha-ci: test_sql | FAILURE | 49993849945 | conflict with develop 1d194dc in cubrid |
| gha-ci: test_shell | FAILURE | 49993849945 | conflict with develop 1d194dc in cubrid |
| gha-ci: test_sql_by_cci | FAILURE | 49993849945 | conflict with develop 1d194dc in cubrid |

Job results for run 49993849945:

| Job | Result | Failed step |
|---|---|---|
| gate | success | |
| merge | **failure** | Merge the base branch into the engine, the testcases and CTP |
| build (debug/release) | skipped | |
| plan | skipped | |
| shell/sql/medium/sql_by_cci shards | skipped | |
| shell/sql/medium/sql_by_cci `/ collect` | failure | Check the run directory (no run directory because no shard ran) |
| status jobs | success | |

## Evidence scope

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid#9222](https://github.com/CUBRID/cubrid/pull/9222), `[CBRD-28819] Retry only OOS-deferred heaps in interrupted vacuum log blocks` |
| Pinned head | `a2b8179de87c59a7eaa8df9285384fa0e32c4d62` |
| Develop tip merged by CI (`GATE_E`) | `1d194dc6959bb063e48f2844a459ee3a829f226a` |
| Requested suites | `test_medium`, `test_sql`, `test_shell`, `test_sql_by_cci` (the head reports a `test_sql_by_cci` status) |
| Collector | `cubrid-ci 0.2.0 (2e30adb921cc, release)` |
| Collection | 2026-12-17T06:43:47Z, exit `3` (unavailable) |
| Verification | `cubrid-ci verify` exit `3`: identity `established`, observation `incomplete`, manifest `validated`, requested summaries `none` |
| Report mode | `report_mode.py`: `warning`, regression conclusions not allowed, comparison scope `none` |
| Evidence directory | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9222/a2b8179de87c59a7eaa8df9285384fa0e32c4d62/observations/20261217T064344.300412201Z-361238-0` |
| Testcase revisions | None. The merge job stopped before it pinned testcases for a build. |

### Acquisition ledger

| Suite | State | Summary | Diagnostic |
|---|---|---|---|
| test_medium | collection_failed | absent | `GET .../runs/49993849945/medium/plan/split.meta returned 404` |
| test_sql | collection_failed | absent | `GET .../runs/49993849945/sql/plan/split.meta returned 404` |
| test_shell | collection_failed | absent | `GET .../runs/49993849945/shell/plan/split.meta returned 404` |
| test_sql_by_cci | collection_failed | absent | `GET .../runs/49993849945/sql_by_cci/plan/split.meta returned 404` |

The 404s agree with the job table: the `plan` job was skipped, so no split plan exists. No shard was retained and no binary budget was spent.

## Failure inventory

| Scope | Result | Observed signature | Baseline class | Category | PR relation | Confidence |
|---|---|---|---|---|---|---|
| `merge` job (all suites) | job-level failure | `merging develop 1d194dc conflicts in cubrid` | uncomparable | merge conflict | direct | high |

Testcase failures: 0 observed, because no testcase ran. Head/shared/additional/uncomparable/base-only testcase counts: 0/0/0/0/0.

## Cause: merge conflict with `develop`

**Observed.**

- The merge job log ends with `##[error]merging develop 1d194dc conflicts in cubrid`. The testcase repositories and CTP checkouts completed before the error.
- `git merge-tree --write-tree a2b8179de8 1d194dc695` in a local `CUBRID/cubrid` checkout exits `1`. It reports content conflicts in the four files above. `unit_tests/oos/test_oos_real_vacuum_server.cpp` merges automatically.
- The merge base of head and `1d194dc695` is `42aec94673`, which is also the `develop` tip that `cubrid-ci collect-base` resolved. `42aec94673..1d194dc695` has 95 commits. These commits change the conflicting files:
  - `src/query/vacuum.c`: `450e05e2e4` [CBRD-28276] Back off reruns of interrupted vacuum log blocks (#9124), `d694291e08` [CBRD-28731], `9a89dff14a` [CBRD-28703], `87b76b8344` [CBRD-28118], `71fa3bcf84` [CBRD-28281], `c1d6e687bf` [CBRD-26929], `32e3db5b8f` [CBRD-28100].
  - `src/query/vacuum.h`: `9a89dff14a`, `87b76b8344`, `c1d6e687bf`.
  - `src/storage/heap_file.c`: `ac6dd56b81` [CBRD-27924], `be34c5da54`, `dab700812d`, `c1d6e687bf`, `4845dc00ca`, `cbb068804f`, `b6b1a0b827`, `979762acbc`, `2e49476bb7`.
  - `unit_tests/oos/CMakeLists.txt`: `71fa3bcf84`, `450e05e2e4`, `979762acbc`.

**Inference.** The PR branch was last synchronized with `develop` at `42aec94673` (merge commit `87d7563995`). Later `develop` changes edit the same regions. `450e05e2e4` (#9124) changes the rerun of interrupted vacuum log blocks, which is the same mechanism this PR narrows. This makes it the most likely source of the `vacuum.c` and `unit_tests/oos/CMakeLists.txt` hunks. This inference is not verified hunk by hunk.

**Unknowns.** Whether the resolved code compiles and passes tests. Whether the #9124 back-off and this PR's per-block VFID filter combine correctly. Only a new build and test run can answer this.

**Falsifier.** A `/run` on a branch that contains `1d194dc695` (or a later `develop`) and that still fails in `merge` with a conflict would show that the conflict comes from a different source. A clean `git merge-tree` result against the new `develop` tip would show that the conflict is gone.

**Next action.** Merge or rebase `origin/develop` into `CBRD-28819`. Resolve `vacuum.c`, `vacuum.h`, `heap_file.c`, and `unit_tests/oos/CMakeLists.txt`. Build and run the OOS vacuum unit tests locally. Push, then post `/run` for full CI. The CI status also offers `/run medium shell sql sql_by_cci head`, which tests the branches without the merge. That run does not show merge readiness, so use it only for an early signal.

## Baseline comparison

`cubrid-ci collect-base` resolved target `develop` `42aec946738449b72535292a5a1ce6c4aed3ed21` as the exact merge base (observed 2026-12-17T06:44:00Z). Collection exit `3`; verification gives baseline `unavailable` (all four suites `not_observed` on the merge base). No head testcase evidence exists, so no comparison was possible. Note that the CI run merges the newer `develop` tip `1d194dc695`, not this merge base.

## Known-issue and history checks

| Check | Result |
|---|---|
| `cubrid-tcr check --job "merge" --engine a2b8179de8` | `no_match` |
| `cubrid-tcr check --job "<suite> / collect"` for shell, sql, medium | `no_match` |
| `cubrid-tcr check --job "sql_by_cci / collect"` | `known_job`, rule `sql-by-cci-every-branch-20270108` (no tracking issue). This rule covers noisy `sql_by_cci` testcase failures. It does not describe a merge conflict, so it does not explain this failure. |
| `cubrid-tcc failures --pr 9222` | 4 retained failures, all from the earlier run 49732841975 (engine `df70fda64d`, an older head). There are no observations for this head. This is context only. |
| `cubrid-tc-health pr 9222 --no-fallback` (cached snapshot, 2026-12-17T02:05:24Z) | Covers the earlier run 49732841975 only: `all_pr_unrelated: true`, no blocking cases. It does not cover run 49993849945. |
| `cubrid-jira-dup candidate-find` | Not run. The only failure is directly caused by the PR branch, so there is no non-PR failure candidate. |

Testcase history (`cubrid-tcc`) per failed testcase is not applicable: no testcase failed or ran.

## TCR records

No `cubrid-tcr` writes. A merge conflict is specific to this branch state and is not a recurring testcase signature. No rule is proposed.

## Actions

1. **(P1)** Merge or rebase current `develop` into `CBRD-28819` and resolve the four conflicting files. Check the vacuum rerun logic against `450e05e2e4` (#9124).
2. **(P1)** Build, run the OOS vacuum unit tests, push, and post `/run` for full gha-ci.
3. **(P2)** Run `cubrid-ci-analyze` again on the new head after CI finishes.

## Evidence files

- Status, collection, verification, and baseline JSON: `/tmp/ci-9222-req274/{status,result,verify,base-result,base-verify}.json` (disposable).
- Merge job log (failed steps): `/tmp/ci-9222-req274/merge-failed.log` (disposable).
- Retained collector observation: the evidence directory above.
