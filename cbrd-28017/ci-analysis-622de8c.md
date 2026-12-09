# CI analysis — PR #8837 (CBRD-28017) at 622de8c12c

## Result (2026-12-09)

- **CI verdict:** `test_shell` failed with 2 failures. All other gha-ci contexts passed: `build (release)`, `build (debug)`, `test_sql`, `test_medium`, `test_sql_by_cci`.
- **PR relation of the 2 failures:** `unlikely`. Both testcases fail with the same signatures as on the previous head `632bb59a78` (run 46894622520) and on other PRs. `cubrid-tc-health` reports 0 `likely_new`.
- **Merge state:** not merged. `cubrid-tc-health` reports `force_merge_eligible: true`, but `pr-final-merge-handoff force-merge-plan --pr 8837` reports `ready: false`. The blocker is: "approval predates non-develop-merge commit(s) 622de8c12c; automated force-merge requires approval after the last code change". Both approvals (hornetmj 2026-12-04, H2SU 2026-12-08) are on `632bb59a78`.
- **Next action:** A reviewer must approve again on `622de8c12c`. The personal policy forbids an automatic re-request of review from a reviewer who already approved. Only `vimkim` can tell a reviewer to approve again, or tell the agent to re-request review. After a new approval, run `/cubrid-pr-merge 8837`.

## Scope

- **Head:** `622de8c12c20116a65fb66bce896582ad2675ec8`. This commit passes `hdr_vpid` to `oos_stats_find_page_in_bestspace()` (H2SU review opinion 2).
- **Run:** `/run all` ([comment](https://github.com/CUBRID/cubrid/pull/8837#issuecomment-7543343454), 2026-12-09T07:09:45Z), run [48249652322](https://github.com/CUBRID/cubrid/actions/runs/48249652322) attempt 1, cubrid-ci-watch request 224. Required outcome `failure` at 2026-12-09T13:22:41Z.
- **Testcase baseline:** `tc/pr-8837` was not synced with the current `develop` before this run (`cubrid-pr-tc-base-check` reported stale). The 2 failing testcase paths are not changed by this PR.
- **Collection:** `cubrid-ci collect --suite test_shell` exit 0. `cubrid-ci verify` exit 0: observation `complete`, manifest `validated`, summaries `validated`. Other suites passed and were not collected.
- **Evidence directory:** `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8837/622de8c12c20116a65fb66bce896582ad2675ec8/providers/github-actions/runs/48249652322/attempts/1/test_shell/`
- **Merge-base comparison:** not run for this head. The classification uses the 2026-12-08 exact merge-base analysis in [ci-analysis-632bb59.md](ci-analysis-632bb59.md) and the `cubrid-tc-health` cached snapshot.

## `test_shell` counts

| planned | run | passed | failures | errors | skipped |
|---|---|---|---|---|---|
| 3767 | 3737 | 3735 | 2 | 0 | 30 |

## Failure inventory

| Testcase | Shard | Observed signature | tc-health class | PR relation | Confidence |
|---|---|---|---|---|---|
| `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` | 36 | gdb: `Function "qo_plan_cmp" not defined`, cases 1–20 NOK; case 11 SIGSEGV in `qo_plan_cmp` called from gdb | `known_blocker` (CBRD-28579) | unlikely | high |
| `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | 34 | `NOK S2: in none of 5 rounds did the busy sessions attach uneven` (10 10 10 10) ×5 | `flaky` (tracked as CBRD-28580) | unlikely | high |

- **Falsifier:** if either testcase passes on `develop` at the same testcase revision with the same CI image, or fails with a different signature, re-analyze it.
- The PR changes only `src/storage/oos_file.cpp`, `src/storage/oos_file.hpp`, and `unit_tests/oos/test_oos_growth_sweep.cpp`. Neither testcase uses OOS. `cbrd_27139` depends on gdb symbol resolution of the optimizer, and `cbrd_28270` depends on connection-worker thread scheduling.

## Gates

- `cubrid-tcc sync-data --run 48249652322`, then `cubrid-tc-health refresh --wait`: done.
- `cubrid-tc-health pr 8837 --no-fallback --json`: `force_merge_eligible: true`, recommended `FORCE_MERGE`, counts `known_blocker 1`, `flaky 1`, `likely_new 0`.
- `pr-final-merge-handoff force-merge-plan --pr 8837 --json`: `ready: false`, `review_ready: false`. Blocker: approvals predate `622de8c12c`. No unaddressed review comments remain. TC PRs CUBRID/cubrid-testcases#4575 and CUBRID/cubrid-testcases-private-ex#5276 have no enlisted reviewers (TC merge gate, separate from regression results).

## Related changes on this head

- H2SU review opinion 1 (PR body rationale) and opinion 2 (`hdr_vpid`) are applied. Replies: [issuecomment-7542934367](https://github.com/CUBRID/cubrid/pull/8837#issuecomment-7542934367) (another writer, 06:49Z), [issuecomment-7543339502](https://github.com/CUBRID/cubrid/pull/8837#issuecomment-7543339502) (correction).
- Local `ctest -R oos` on `622de8c12c` (debug_gcc): 73 passed. 7 tests in `test_oos_vacuum_server` and `test_oos_real_vacuum_server` did not run because of a develop-wide compile break (`heap_alloc_new_pages` signature).
