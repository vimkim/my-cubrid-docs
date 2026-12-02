# Coverage: PR #8844 attempt 5 (head 171a4991d1b545c5a80eea324c19f763251ed2cc)

| Path or invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `schema_manager.{c,h}`: `sm_min_record_size` exported | Coordinator | Source (level 2); build without warnings | Correct | None |
| `execute_schema.c` `do_alter_may_widen_instance_attributes`: clause coverage | Coordinator | Grammar trace (`csql_grammar.y:6039-6068`); replays of every widening clause (level 5) | F-E1: `ADD … INHERIT` is not covered | Fix F-E1 |
| `execute_schema.c` ALTER savepoint and rollback (`UNIQUE_SAVEPOINT_CHANGE_INHERITANCE`) | Coordinator | `a5_txn` (level 5); source trace of the order of `dbt_finish_class` calls | Correct for the covered clauses; the F-E1 fix must roll back to the ADD savepoint | Part of F-E1 |
| `execute_schema.c` `do_drop` save, check and skip of dropped classes | Coordinator | `a5_drop` cases 6-10 (level 5) | Correct | None |
| `do_save_min_record_sizes` and `do_check_force_inline_rows_of_widened_classes`: memory and errors | Coordinator | Source (level 2) | Correct | None |
| Locking of the subclass read-fetch before the DDL | Coordinator | Source only | R-1, low | Optional two-session probe |
| Earlier behavior (CREATE/ALTER size check, DROP unwind, threshold) | Coordinator | Replays identical to attempt 4 (level 5) | No regression | None |
| Engine tests | Coordinator | `ctest -R "oos_sql_\|oos_workspace"` 33/33 | Passed | None |
| Storage | Coordinator | `checkdb` exit 0 | Passed | None |

## Not applicable or not run

- **Recovery and HA:** no new log records or server paths. A rejected DDL is rolled back to a savepoint before commit, so nothing is replicated.
- **Not run:** the TC SQL suite, client/server mode, page sizes other than 16K, and the R-1 concurrent-DDL probe.
