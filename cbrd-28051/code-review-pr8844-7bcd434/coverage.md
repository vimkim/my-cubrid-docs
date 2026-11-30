# Coverage: PR #8844 attempt 3 (head 7bcd434255, a merge of develop 26c69b7c69)

| Path or invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| Conflict resolution in `src/base/error_code.h` and `msg/{en_US,ko_KR}.utf8/cubrid.msg` | R1 merge (sonnet), coordinator | Level 2: `git show --cc` and a catalog-continuity script. Level 5: gdb shows `error=-1426`, and csql prints the catalog-1426 text. | Correct | None |
| `schema_manager.c`, `execute_schema.c`, `test_oos_sql_bigone.cpp`, `test_oos_workspace.cpp` | R1, coordinator | `git diff 37dd43c4cc 7bcd434255` is empty for these files. The attempt-2 replays were rerun with identical results. | Unchanged; F-D1 still open | Fix F-D1 |
| `unit_tests/oos/CMakeLists.txt`, `test_oos_sql_storage.cpp` (PR hunks merged next to develop's additions) | R1, coordinator | Level 2: the diff against the base holds only the PR's hunks. Full ctest passed 77/78; the one failure is unrelated and flaky. | Correct | None |
| Interaction with `oos_trigger_threshold` (CBRD-28062) | R1, coordinator | Level 3 path argument (S7-S10). Level 5 differential replay at T = 0 and T = 16236. | Same decision at every T | None |
| Interaction with deferred OOS reclaim (CBRD-28377) | R1 | Level 3 (S13) | -1425 cannot reach the ALTER | Optional probe P-C |
| CBRD-28379 latch and CBRD-28404 log writer | R1 | Level 2 (S15) | Not relevant to the PR | None |
| Hardcoded error numbers (repo, PR body, TC PR #4582) | R1 | Level 2 (S3-S4) | None found | Private TC PR #5283 file list not confirmed |
| Size primitives (`heap_is_big_length`, max record length, header size) | R1 | Level 2 (S16), plus the boundary replays | Unchanged | None |
| Recovery and HA | Not reassigned | The PR's code is unchanged since attempt 2 and the merge adds no PR log record, so the attempt-2 conclusions stand. | Not affected | None |
