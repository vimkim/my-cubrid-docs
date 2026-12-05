# PR #8369 self-review suggestions S1–S3: disposition (2026-12-05)

Source: [code-review-pr8369-1c88c9d/report.md](code-review-pr8369-1c88c9d/report.md), verdict `no-confirmed-findings`,
blocking 0, three non-blocking suggestions. User approval relayed by Commander on 2026-12-05 (Option A: apply P3 cleanup
without widening the scope).

| # | Suggestion | Decision | Why |
|---|---|---|---|
| S1 | `assert (elo_p != NULL)` in `heap_attrvalue_copy_lob` | **Applied**, engine commit `e6775d8697` | One line. It enforces the documented precondition. Both reviewers raised it. No release-build behavior change. |
| S2 | The PR remark "남은 컬럼을 쓰지 않고" is wrong | **Applied** to the PR description ([pr-8369-body_e6775d8.md](pr-8369-body_e6775d8.md)) | Checked in source: on a NULL ELO, `heap_attrinfo_transform_variable_to_disk` returns `S_SUCCESS` for that column only, and the caller loop in `heap_attrinfo_transform_columns_to_disk` continues. The same edit refreshes two stale lines: the OOS ctest count (now 75/82, the 7 Not Run are the pre-existing develop break) and the #8350/#8299 conflict note (both are merged). |
| S3 | No unit test for the inline call site, the helper error paths, or no second LOB file on an `S_DOESNT_FIT` retry | **Not applied** (out of scope) | Optional for a behavior-preserving refactor. The base had no such coverage. New tests would widen the PR. |

Engine head after the cleanup: `e6775d8697`, on top of `6f5d2a175a`, a non-force merge of develop `7c02f03bcb`.
TC branches were synced again with non-force merges of develop: cubrid-testcases `d3452a39aa`, cubrid-testcases-private-ex `f57f893bd2`. Both stay 0 files and open.

## Verification of `e6775d8697` (debug_gcc, UNIT_TEST_OOS=ON)

- Build: all targets build except the 2 pre-existing develop unit-test TUs (`test_oos_vacuum_server`, `test_oos_real_vacuum_server`: `heap_alloc_new_pages` arity since CBRD-27761).
- ctest after a fresh install: 75/82 passed. The 7 Not Run are the cases of those 2 executables.
- `cubrid-static-check origin/develop HEAD`: 0 new cppcheck, clang-tidy, CPD, or lizard findings.
- GNU indent `-l120 -lc120`: no change. The lefthook `codestyle` pre-commit check passed.
- Local note: the OOS ctest leaves a `cub_master` running in the worktree install after every run. It blocks the next `just install`
  (exit 75), so a ctest right after that runs against the old install. Twice it was stopped by verified PID, and the install and ctest were rerun.

## Publication

- Engine: `vk:CBRD-27881-oos-lob-copy` `1c88c9da61` -> `e6775d8697` (fast-forward).
- PR description replaced with [pr-8369-body_e6775d8.md](pr-8369-body_e6775d8.md).
- `cubrid-pr-flow start --pr 8369 --ticket CBRD-27884 --head e6775d8697 --parallel-ci`: self-review attempt 2 (tab w2XN:t2),
  Greptile requested, `/run all` receipt https://github.com/CUBRID/cubrid/pull/8369#issuecomment-7431412331,
  cubrid-ci-watch request 204 bound to gha-ci run 47475654984. `auto_open_pr=true`, `auto_rerun_max_per_head=0`.
  Known PR-unrelated develop failures: `cbrd_28239.sql`, `cbrd_27139.sh`.
