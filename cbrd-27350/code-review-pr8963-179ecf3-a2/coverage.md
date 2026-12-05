# Coverage, attempt 2: CUBRID/cubrid#8963 @ 179ecf35a19b2ee9cdfc90eee8f3d83e6928879b (TC `tc/pr-8963` @ ac00b0c23)

| Path / invariant | Primary | Evidence | Result | Remaining action |
| --- | --- | --- | --- | --- |
| Engine diff (5 files, unchanged since attempt 1) | attempt 1 R1 (opus) + R2 (sonnet) | [attempt 1 coverage](../code-review-pr8963-179ecf3/coverage.md); head and base SHAs rechecked | Safe; M1 and M2 (P3) stand | none |
| `cbrd_20644.sh` `analyze_result` (F1 fix, `74893e380`) | coordinator | Diff read in full; field mapping checked against the attempt 1 SA replay rows; native run | **15/15 OK** | none |
| `cbrd_20644.sh` description, quoting, server stop, cleanup | coordinator | Rulebook New TC and Changing-TC sections | Conforms | none |
| `cbrd_27350.sh` `[ ]` tests and `check_eq` (F2 fix, `ac00b0c23`) | coordinator | grep for `$(` inside `[ ]`; native run | **15/15 OK**, no substitution in `[ ]` | none |
| `issue_11161_volume` answers (unchanged since attempt 1) | coordinator | native run | **7/7 OK** | none |
| TC PR #5470 title and body (F3 fix) | coordinator | `gh pr view 5470`; `cbrd_26659_utility` claim checked in source; CI analysis | Conforms | none |
| cubrid-testcases `tc/pr-8963` (#4741) | coordinator | checker: 0 files | No change needed | Keep the PR open until `/cubrid-pr-merge` |
| PR CI | coordinator | run 47334819845 analysis; rerun 47475220588 | See report | none |
| Release build of TCs | author | review-fixes.md (author's run) | Reported OK, not repeated by the coordinator | none (limit recorded) |
| Concurrency, recovery, HA | n/a | Read-only report; TC-only delta | Not applicable | none |
