# Handoff: PR #8844 review after attempt 4

1. **Goal and stop reason:** the `cubrid-pr-flow` review of CUBRID/cubrid#8844 (CBRD-28051) stopped at `needs-decision`. No defect is attributable to the change. A human design-change request (hornetmj, review comment 4770581375) is open. It was reproduced at the pinned head and extended to four DDL clauses (D-1).
2. **Identity:** https://github.com/CUBRID/cubrid/pull/8844. PR comparison: `git diff fc874e82ad819596628c9503d260dfd7b7b0756a 0b5698b5d8879a8e337459a10ea0557e98e01232`. Base and merge base are `fc874e82ad819596628c9503d260dfd7b7b0756a`; head is `0b5698b5d8879a8e337459a10ea0557e98e01232`.
3. **Locations:** report.md, coverage.md, manifest.md and replay/ in this directory. Local run directory: `~/.local/state/cubrid-code-review/runs/pr-8844-0b5698b5d8-a4/`.
4. **Open item:** D-1. Choose option A, B or C (see report.md). Evidence level 5: replays `addsuper`, `inherit_resolution` and `dropsuper_resolution`.
5. **Inspected scope:** all 9 PR files and the develop-merge interactions with the size primitives. **Remaining:** the code for the chosen option, if any.
6. **Next commands** (in the review worktree, `debug_gcc`): `just build-and-install-wait`. If `develop` still has the `heap_alloc_new_pages` test break, use `ninja -k 0` then `cmake --install`; set `JAVA_HOME=/usr/lib/jvm/java-17-openjdk` if the Gradle PL build fails under JDK 27. Then rerun `replay/*.sql` on a fresh database and `ctest -R "oos_sql_|oos_workspace"`.
7. **Budget:** bounded, no telemetry. A delta review needs a new allocation.
8. **Proposed assignment:** a delta review of the D-1 fix. For each covered clause, the DDL must be rejected with -1397 and the row must still update. A clause that fits must still be accepted. The savepoint rollback must leave the schema unchanged (`db_attribute`, `db_class`). `DROP TABLE` of a superclass must not scan subclasses whose minimum record size did not grow.
9. **Finish when:** the author records the D-1 decision on the PR and the reviewer accepts it. For option A or B, also when the delta review of the new head finds no defect.

Resume with: `cubrid-code-review` on manifest `manifest.md`, PR #8844 at the new head after the D-1 change, unresolved ID D-1.
