# PR #8956 self-review suggestions: disposition (Option A)

- **Ticket:** [CBRD-28614](https://jira.cubrid.org/browse/CBRD-28614). **PR:** [CUBRID/cubrid#8956](https://github.com/CUBRID/cubrid/pull/8956).
- **Input:** the self-review at head `10af6e1583` ([report](code-review-pr8956-10af6e1/report.md)) found no confirmed defects and made three non-blocking suggestions, S1–S3.
- **Authorization:** the user's Option A relay of 2026-12-05: apply the worthwhile P3 or cleanup items without widening the scope, verify locally, commit, push to `vk`, and restart `cubrid-pr-flow`.
- **Result:** commit `00c42a5ecab3772fd4c895dc7b6ebebe25507d27` on `vimkim/cubrid:CBRD-28614`. It is the PR head after the push.

## Disposition

| ID | Suggestion | Disposition |
|---|---|---|
| S1 | A mismatch between `attr_info`'s class and the row's class is not asserted. | **Applied.** A debug `assert` in `locator_update_force ()`, before `locator_move_record ()`, checks that `!pending->reuses_stubs_of (real_class_oid)`. The move branch is the only route where a kept stub could name another OOS file's chain: on the non-move partition path the destination is the row's own class (`heap_get_class_oid`). |
| S2 | Comments say the recorded class's OOS file holds the chains. This is wrong for ODKU, which records the root. | **Applied.** The comments in `heap_pending_record.hpp`, `heap_attrinfo_transform_to_disk_internal`, `locator_attribute_info_force`, and the `heap_oos_finalize_record` copy branch now say that the class recorded is `attr_info`'s class, that a stub is kept only for that destination, and that the root that ODKU records owns no OOS file. |
| S3a | Test: reuse, then a move, then vacuum reclaims the source chain once. | **Applied.** `VacuumReclaimsTheSourceChainsOfARowThatReusedThemAndMoved` (reclaim filter) uses table `t_reuse_part_move_vacuum`. |
| S3b | Test: rollback of a moving UPDATE whose `pending` reuses stubs. | **Applied.** `RollbackOfAMoveAfterReuseKeepsTheSourceChains` (rollback filter) uses table `t_reuse_part_move_abort`. |
| S3c | Test: ODKU on a partitioned table whose old row holds OOS columns. | **Not applied (out of scope).** The unit harness has no SQL ODKU path. The self-review replayed it at runtime (SQL probes 2 and 3), and ODKU reuse is the PR's documented follow-up. |
| S3d | Test: the replica applies a reuse marker into a partition row. | **Not applied (out of scope).** It needs an HA test environment. The apply path is unchanged and class-agnostic (R-HA-1, level 3). The master-side items are unit-tested. |

## Local verification (build `debug_gcc`)

The build ran with the test-only fix of [#8895](https://github.com/CUBRID/cubrid/pull/8895) applied locally and uncommitted, because develop does not compile two OOS vacuum unit tests. The patch was reverted before the push.

| Check | Result |
|---|---|
| `ctest -R 'oos_setup_update_reuse\|test_oos_update_reuse'` | 6/6 passed. 25 gtests passed: the 23 earlier gtests and the 2 new ones. |
| Full `ctest` | 82/82 passed (435 s). |
| Focused SQL testkit `sql/_01_object/_09_partition/_004_manipulation` | 867/867 passed. `verify` passed. |
| `.github/workflows/codestyle.sh` on the changed sources | No diff. |
| Static check `10af6e1583..00c42a5eca` | 0 new findings. `locator_update_force` CCN went from 113 to 114 because of the assert; this is under the flag threshold. |

The first run of the new rollback test failed because of a test-side defect: `update_partition_key ()` replaces its `OID&` argument with the moved row's OID. The test now keeps the source OID separately and checks that the moved OID equals the OID that the update reported.

## Handoff after the push (blocked)

`cubrid-pr-flow start --pr 8956 --ticket CBRD-28614 --json` at head `00c42a5eca` returned `status: tc_wait_timeout`:

- Self-review attempt 2 started in sub-tab `w2YK:t2`, and a Greptile review was requested. Verdict file: `pr-8956-00c42a5eca-a2-verdict.json`.
- `/run all` was **held**. `cubrid-pr-tc-base-check --pr 8956` exits 1: both `tc/pr-8956` branches lack the latest testcase `develop`.

| Repository | `develop` | `tc/pr-8956` | TC-only / base-only |
|---|---|---|---|
| `CUBRID/cubrid-testcases` | `c0e3b6aa90` | `5a6c379552` (initialized 2026-12-04) | 1 / 3 (CBRD-28520, CBRD-28482, CBRD-28177) |
| `CUBRID/cubrid-testcases-private-ex` | `57e5665dbe` | `3952e9b14c` | 1 / 2 (CBRD-28520, CBRD-28482) |

- TC Branch Sync ran only for the `opened` event (head `10af6e1583`). It did not run for the push of `00c42a5eca`.
- Engine `develop` is 4 commits past the PR's merge base `64f49d2054`. The new testcase commits match engine changes in those commits.
- The `cubrid-ci-trigger` policy says that trigger authorization does not authorize a rebase or a push of testcase branches, and that the engine PR should be rebased onto `develop` together with `tc/pr-<N>`. The engine rebase needs a force push to `vimkim/cubrid:CBRD-28614`. This authorization does not cover these operations, so they need the user's decision.

## Resolution: rebase and TC sync (user-approved 2026-12-05)

The user approved the recommended path: rebase onto the latest `origin/develop` with `--force-with-lease` (bare `--force` was not allowed), merge testcase `develop` into both `tc/pr-8956` branches, and rerun `cubrid-pr-flow start`.

- **Before the sync:** `pr-final-merge-handoff plan --pr 8956 --json` recorded `review_ready: false`. No gha-ci run existed for the head, so no pinned evidence went stale.
- **Engine:** the branch was rebased onto `7c02f03bcb` with no conflicts. `git range-diff` shows both patches unchanged (`10af6e1583` → `eabedede75`, `00c42a5eca` → `d9ceb9b22c`). The push used `git push --force-with-lease=CBRD-28614:00c42a5eca… vk CBRD-28614`. The PR head is now `d9ceb9b22c` and the PR is `MERGEABLE`.
- **Local check of the rebased head (`debug_gcc`, with the test-only patch from #8895 applied locally and then reverted):** build passed. `ctest -R 'oos_setup_update_reuse|test_oos_update_reuse'` passed 6/6, with 25/25 gtests.
- **TC branches:** both received a `--no-ff` merge of `origin/develop`, pushed as a fast-forward with no force. The merged trees equal `develop` (0 files differ), so both TC PRs keep `changed_files: 0`.
  - `CUBRID/cubrid-testcases` `tc/pr-8956`: `5a6c37955` → `67fc1561a`
  - `CUBRID/cubrid-testcases-private-ex` `tc/pr-8956`: `3952e9b14` → `793b9ca27`
- **Baseline:** `cubrid-pr-tc-base-check --pr 8956` now exits 0 (Public PASS, Private PASS).
- **`cubrid-pr-flow start` result:** `status: started`, head `d9ceb9b22c`.
  - Self-review attempt 3 runs in sub-tab `w2YK:t2`.
  - A Greptile review was requested.
  - `/run all` was posted ([receipt](https://github.com/CUBRID/cubrid/pull/8956#issuecomment-7431884846)) and its CI watch is registered as request 206.
