# Coverage: PR #8964 at ee54fcb6538a4cdaa8b0b05b381007ad930e66e2

| Path or invariant | Owner | Invariant checked | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| Commits `9124c045a9`, `4368a55b39`, `d1356339bb` (unchanged SHAs, base `7c02f03bcb` unchanged) | rounds 1-3 | Same objects as reviewed | PR commit list; build; OOS ctests 16 of 16 | carried over | S-1 to S-4 (round 3) |
| `ee54fcb653` `vacuum.c` `vacuum_heap_record`: `n_vacuumed = 0` after an OOS removal | coordinator | Only debug assertions read `n_vacuumed`; nothing is lost from logging or status; the guard at 1916 stays strict for runs that are not interrupted reruns | `grep` of `src/`; source trace of `vacuum_heap_page`, `vacuum_heap_commit_oos_sysop`, `vacuum_heap_page_log_and_reset` | correct; release builds are unchanged | N-1 (nit, optional) |
| R-2 (the 1916 guard after the OOS re-fix) | coordinator | The new test reproduces it without the fix and passes with it | `ctest-new-without-fix.log` (assertion), `ctest-new-repeat6.log` (6 of 6) | fixed (confirmed by replay) | none |
| `ee54fcb653` new test and ctest entry | coordinator | Emulates worker B; waits before EXPECTs; no page removal; fixture and environment | source; 6 runs | correct | none |
| Concurrency across workers (A reruns, B runs the delete's block) | coordinator | Both orders and the removal case end cleanly | source trace; test emulation | no defect | a natural two-worker run was not executed |
| Full ctest, static check | coordinator | No regression | `coordinator/ctest-full.log`, `static-check.md` | see report | none |
| HA, performance | coordinator | A debug counter and tests only | source | not applicable | none |
| TC PRs #4742, #5471 | coordinator | Rulebooks; `cubrid-tc-rules-check` | exit 0 for both; 0 changed files | no breach; no TC needed | keep open until `/cubrid-pr-merge` |
| Independent challenge | — | — | — | not run: no second reviewer this round | — |
