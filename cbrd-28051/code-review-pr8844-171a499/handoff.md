# Handoff: PR #8844 review after attempt 5

1. **Goal and stop reason:** the `cubrid-pr-flow` review of CUBRID/cubrid#8844 (CBRD-28051) stopped at `changes-required` because of F-E1 (P2). `ALTER … ADD <column> INHERIT x OF <wider superclass>` bypasses the FORCE_INLINE row check that commit `171a4991d1` added for inheritance DDL.
2. **Identity:** https://github.com/CUBRID/cubrid/pull/8844. Comparison: `git diff fc874e82ad819596628c9503d260dfd7b7b0756a 171a4991d1b545c5a80eea324c19f763251ed2cc`. Base and merge base `fc874e82ad81…`, head `171a4991d1b5…`.
3. **Locations:** report.md, coverage.md, manifest.md and replay/ in this directory. Local run directory: `~/.local/state/cubrid-code-review/runs/pr-8844-171a4991d1-a5/`.
4. **Open items:**
   - F-E1, P2, confirmed (replay/a5_paths.sql, case 5).
   - R-1, low, source only: a possible lock-upgrade deadlock between concurrent DDLs on one hierarchy.
5. **Remaining scope:** the F-E1 fix in `do_alter_may_widen_instance_attributes` and its rejection savepoint in `do_alter_one_clause_with_template`.
6. **Next commands:** `ninja -k 0` with `JAVA_HOME=/usr/lib/jvm/java-17-openjdk`, then `cmake --install build_preset_debug_gcc`. Rerun `replay/*.sql` on a fresh database, then `ctest -R "oos_sql_|oos_workspace"` and `checkdb`.
7. **Budget:** bounded, no telemetry. A delta review needs a new allocation.
8. **Proposed assignment:** after the fix, `ADD … INHERIT` must be rejected with -1397, and the column it adds must not remain; check `db_attribute` for `z`. The row must still update. Every replay in this directory must give the same output.
9. **Finish when:** a delta review of the new head confirms F-E1 is fixed with no regression.

Resume with: `cubrid-code-review`, manifest `manifest.md`, PR #8844 at the head that fixes F-E1, unresolved IDs F-E1 and R-1.
