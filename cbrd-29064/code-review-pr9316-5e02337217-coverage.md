# Coverage: CUBRID/cubrid#9316 at `5e023372172ad843ea4a7000163016299db77c26`

Merge base `3d41155f12ea968a2e2ff547ff21ad1d1be7dd56`; previous reviewed head `eb36534dfa129da8ea0d4c9de1a11661dbe5f4b1` ([code-review-pr9316-eb36534dfa-coverage.md](code-review-pr9316-eb36534dfa-coverage.md)). Changed paths: 1 (`src/query/execute_schema.c`, +115/-23 full; +28/-3 incremental). Linked TC PR: `CUBRID/cubrid-testcases#5182` @ `0cec18899020a7f6a0101d50f9beb75243bea10c` (unchanged).

| Path / hunk | Invariant | Owner | Evidence at `5e02337217` | Result | Remaining action |
|---|---|---|---|---|---|
| `execute_schema.c` L363, L12421–12429, L15449–15459 (`drop_changed_attribute_histogram`) | Tolerate `ER_LC_UNKNOWN_CLASSNAME` with `er_clear()` without corrupting outer savepoint or skipping `AU_RESTORE` / cache eviction | coordinator | Source L3 (`execute_schema.c:5039-5047`, `schema_manager.c:15867-15905`); build (`11.5.0.3553-5e02337`); `cubrid-static-check` (0 new, CCN 2) | **m2 fixed** | none |
| Prior `execute_schema.c` hunks (`do_alter`, `do_alter_clause_change_attribute` L12410–12445, `is_att_change_histogram_neutral`) | Case-only `CHANGE` drop, session cache eviction, surviving-column reload, `ALTER`-only auth, rollback | Carried from `eb36534dfa` + coordinator replay | L5 probes `p_f1`, `p_m1_skew`, `p_au2` on `5e02337217` | Cleared | none |
| TC `sql/_36_guava/cbrd_29064/{cases,answers}/cbrd_29064.{sql,answer}` @ `0cec188990` | Rulebook, labels, bug path | Carried from `eb36534dfa` + coordinator replay | `tc_adapted.sql` replay matches all 15 non-empty listings + Case 9/12 | Cleared | none |
| Private TC PR #5928 | — | — | 0 changed files | Not reviewed | — |
