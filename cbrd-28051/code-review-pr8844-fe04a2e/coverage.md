# Coverage: PR #8844 minor-verification round (head fe04a2e1a4)

| Path or invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `schema_manager.c:13984`, F-D1 fix: free `template_` on subclass-check rejection | Coordinator | Level 2 ownership argument, plus a level 5 gdb trace (freed once, address reused) | Fixed | None |
| `schema_manager.c:14020`, free `template_` on flush failure | Coordinator | Level 2 (same argument). Not exercised. | No double free on that path | Optional fault injection |
| DROP rejection and unwind behaviour unchanged | Coordinator | Level 5: the `fc1_fc2`, `drop_unwind` and `drop_unwind2` replays match attempt 3 byte for byte; `checkdb` exit 0 | Unchanged | None |
| OOS SQL and workspace behaviour | Coordinator | `ctest -R "oos_sql_\|oos_workspace"`: 32/32 | Passed | None |
| All other PR paths (`execute_schema.c`, error codes, catalogs, tests) | — | Unchanged since attempt 3 (`git diff 7bcd434255 fe04a2e1a4` touches only `schema_manager.c`) | Attempt-3 coverage applies | None |
