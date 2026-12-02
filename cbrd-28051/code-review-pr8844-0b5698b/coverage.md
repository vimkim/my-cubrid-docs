# Coverage: PR #8844 attempt 4 (head 0b5698b5d8879a8e337459a10ea0557e98e01232)

| Path or invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `src/base/error_code.h`, `msg/{en_US,ko_KR}.utf8/cubrid.msg` (the only manual merge resolution) | Coordinator | `git merge-tree` against the actual head; a catalog-continuity awk script; csql prints catalog message 1428 at runtime (level 5) | Correct: -1428, `ER_LAST_ERROR` -1429 | None |
| `src/object/schema_manager.c` (`sm_min_record_size`, `check_min_record_size*`, `update_class`, `sm_delete_class_mop`) | Coordinator | Patch content identical to the previous round; `fc1_fc2`, `drop_unwind` and `drop_unwind2` replays identical (level 5) | No regression | None |
| `src/query/execute_schema.c` (`ADD COLUMN` FORCE_INLINE check) | Coordinator | Patch content identical; threshold differential at T=0 and T=16236 identical (level 5) | No regression | D-1 scope decision |
| `unit_tests/oos/{CMakeLists.txt, sql/test_oos_sql_bigone.cpp, sql/test_oos_sql_storage.cpp, test_oos_workspace.cpp}` | Coordinator | `ctest -R "oos_sql_\|oos_workspace"` 33/33 | Passed | None |
| Interaction of the develop merge with the size primitives (`heap_Maxslotted_reclength`, `spage_max_record_size*`, `heap_attrinfo_*`, OOS threshold) | Coordinator | Source diff of `26c69b7c69..fc874e82ad` (level 2); boundary and threshold replays (level 5) | Pure refactor, same values | None |
| DDL clauses that widen the fixed part without rewriting rows: `ADD SUPERCLASS`, `INHERIT`, `DROP SUPERCLASS`, `DROP TABLE` of a superclass | Coordinator (prompted by human review comment 4770581375) | `addsuper`, `inherit_resolution` and `dropsuper_resolution` replays (level 5): the DDL is accepted and the row's next UPDATE fails with -1397 | Pre-existing gap, not attributable to the PR | Decision D-1 |
| TC PRs `cubrid-testcases#4582` and `cubrid-testcases-private-ex#5283` | Coordinator | `gh pr diff`: -1428 everywhere, no -1426 left | Consistent | None |
| `checkdb` after all replays | Coordinator | `cubrid checkdb -S revdb5`, exit 0 | Passed | None |

## Not applicable or not run

- **Concurrency, recovery and HA:** the PR's own code did not change this round, and the attempt-1 and attempt-2 analyses still apply. HA statement replication was analyzed from source only in the earlier rounds.
- **Not run:** the full ctest suite (`develop` tip `fc874e82ad` does not compile `test_oos_vacuum_server` or `test_oos_real_vacuum_server`), client/server mode, the testcase SQL suite, and page sizes other than 16K.
- **Missing independent challenge:** no second seat; there were no reviewer agents this round.
