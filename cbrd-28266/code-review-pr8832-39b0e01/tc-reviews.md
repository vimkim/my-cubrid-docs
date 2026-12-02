# TC PR reviews for CUBRID/cubrid#8832

Reviewed 2026-12-02 against the engine PR head `39b0e012260cef64b3e1503d1bee940c648edc26`. Engine review: [report.md](report.md).

## TC review — CUBRID/cubrid-testcases#4568 @ 576d5254846917bfc10048877a50f6c8b56e5719 (tc/pr-8832 → develop)

- Engine PR: CUBRID/cubrid#8832 @ 39b0e012260cef64b3e1503d1bee940c648edc26
- **Not a placeholder.** It adds `sql/_13_issues/_26_2h/cases/cbrd_28266.sql` and its answer (+126/-0).
- **Verdict: no defects. Recommend APPROVE.** The existing review state is lht1199 APPROVED; hornetmj and greptile COMMENTED.

### Checks

- The csql run at the engine head build (scratch DB) gives the expected sequence for every case: Case 1 (3 refusals), 2, 3, Case 4 (5 refusals), Case 5 (OK ×3), Case 6 (2 refusals), Case 7 plus cleanup (OK ×6). Evidence: `evidence/tc4568-sequence.txt` (local) and `tc4568-csql.log`.
- The counts are correct. `call_stack_dump_error_codes` has 41 entries (grep of `system_parameter.c`), so 24×41+40 = 1024 and 25×41 = 1025.
- The cleanup resets the four touched parameters to `default`. It deliberately leaves `lock_timeout` alone (CTP starts with 10 sec), and the answer includes the cleanup OK lines.
- The directory `_26_2h` exists on develop.
- Not run here: the CTP-formatted comparison and the base-side NOK run. The author's table reports NOK at base b4b3da59 and OK at 39b0e012.

### Notes

- Every refusal in this TC comes from the client-side check. The server re-check is not covered by CI, as the engine PR's Remarks state.


## TC review — CUBRID/cubrid-testcases-private-ex#5270 @ 1bdfa67c9645e5eac42f1a9e799f050da124d2b6 (tc/pr-8832 → develop)

- Engine PR: CUBRID/cubrid#8832 @ 39b0e012260cef64b3e1503d1bee940c648edc26
- **Not a placeholder.** It revises the answer `shell/_06_issues/_24_2h/cbrd_24407/cases/lock_timeout.answer` (+7/-2) because `lock_timeout=2147483647777777777s` is now refused.
- **Verdict: no defects. Recommend APPROVE.** The existing review state is lht1199 APPROVED.

### Checks

- At the engine head build, I ran `csql -u dba -i lock_timeout.txt rvdb`, the same command the case uses at `cbrd_24407.sh:75`.
  - The output matches the new answer exactly once the `Execute OK (… sec)` timing lines, which `format_csql_output` strips, are removed. The filtered diff exits 0.
  - Evidence: `evidence/tc5270-diff-filtered.txt` (local) and `tc5270-lock_timeout.log`.
- The author verified the PR at engine f74ad79b5aba. The later head 39b0e012 adds an INT64 range check only for time parameters without a different unit, plus an INT_MIN check for negative values. `lock_timeout` is a PRM_DIFFER_UNIT parameter, and none of its values in `lock_timeout.txt` is below INT_MIN, so the answer still holds. My run above confirms it.
- `isolation_level.txt` and `.answer` are unchanged, and no parameter in them is affected.

