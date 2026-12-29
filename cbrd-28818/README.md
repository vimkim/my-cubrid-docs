# CBRD-28818

Release build failures (`-Werror`) with GCC 8.5, 11.5 and 14.2: PR #9436 (merged) and a follow-up PR for `pl_executor.cpp`.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [ci-analysis-pr9617.md](ci-analysis-pr9617.md) | CI analysis of PR #9617 at `2df52a77b1`, run 52461343481: one shell failure (`cbrd_28634.sh`), unrelated to the PR and without a JIRA issue | 2026-12-29 | 2026-12-29 | Record the failure history, the new bug candidate and the rerun decision |
| [code-review-pr9617-2df52a77b1.md](code-review-pr9617-2df52a77b1.md) | Code review of PR #9617 at `2df52a77b1`: no defect found | 2026-12-29 | 2026-12-29 | Review the GCC 14 Release `-Wpessimizing-move` fix in `pl_executor.cpp` and record build, static-check, and TC results |
| [pr-body-pessimizing-move.md](pr-body-pessimizing-move.md) | Body of the follow-up PR for the GCC 14.2 failure in `pl_executor.cpp` | 2026-12-29 | 2026-12-29 | Create the follow-up draft PR |
| [pr-context-pessimizing-move.md](pr-context-pessimizing-move.md) | Source identity, verification and publication result of the follow-up PR | 2026-12-29 | 2026-12-29 | Audit and resume PR publication |
| [pr-body.md](pr-body.md) | Published body of PR #9436 | 2026-12-22 | 2026-12-28 | Human review before publication |
| [pr-context.md](pr-context.md) | Source identity, verification, publication and CI results | 2026-12-22 | 2026-12-28 | Audit and resume PR publication |
| [code-review-pr9436-bcb1396bef.md](code-review-pr9436-bcb1396bef.md) | Code review of PR #9436 at `bcb1396bef`: no defect found | 2026-12-28 | 2026-12-28 | Review the fourth `develop` merge and the `test_json_builder` fix, and record the builds, tests and coverage limits |
| [code-review-pr9436-d246195406.md](code-review-pr9436-d246195406.md) | Code review of PR #9436 at `d246195406`: no defect found, new conflict with `develop` | 2026-12-28 | 2026-12-28 | Review the third `develop` merge and the `ux_internal_lob_read ()` fix, and record the builds, tests and coverage limits |
| [code-review-pr9436-ef224cfd4d.md](code-review-pr9436-ef224cfd4d.md) | Code review of PR #9436 at `ef224cfd4d`: no defect found | 2026-12-23 | 2026-12-23 | Review the second `develop` merge and the `eval_prop` fix, and record the builds, tests and coverage limits |
| [code-review-pr9436-f7e87e51d0.md](code-review-pr9436-f7e87e51d0.md) | Code review of PR #9436 at `f7e87e51d0`: no blocking defect, one P3 about bison 3.7.4 | 2026-12-23 | 2026-12-23 | Review the `develop` merge and the fix of F-01, and record the builds, tests and coverage limits |
| [code-review-pr9436-ba41e7c96a.md](code-review-pr9436-ba41e7c96a.md) | Code review of PR #9436 at `ba41e7c96a`: no blocking defect, one P3 | 2026-12-23 | 2026-12-23 | Record the findings, the GCC 8, 11 and 14 builds, test results and coverage limits |
| [ci-analysis-ef224cfd4d.md](ci-analysis-ef224cfd4d.md) | CI analysis of PR #9436 at `ef224cfd4d`, run 51331244530: one shell failure, unrelated to the PR, in 28 of the 30 counted runs that include #8688 | 2026-12-23 | 2026-12-24 | Record why the failure is not a random flake and why a rerun is not recommended |
| [ci-analysis-f7e87e51d0.md](ci-analysis-f7e87e51d0.md) | CI analysis of PR #9436 at `f7e87e51d0`, run 51294795185: two shell failures that look unrelated to the PR, `test_sql` unvalidated | 2026-12-23 | 2026-12-23 | Record the failures, the broker port conflict that has no JIRA issue, and the rerun decision |
| [ci-analysis.md](ci-analysis.md) | CI analysis of PR #9436 at `ba41e7c96a`, run 51249035995: three failures that match outdated testcases, `test_sql` unvalidated | 2026-12-23 | 2026-12-23 | Record the failures, the merged testcase fixes and why a new `/run` is needed instead of a rerun |
