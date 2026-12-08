# Testcase review: CUBRID/cubrid-testcases#4789 (paired with engine PR #9004)

Reviewer: in-process subagent (sonnet). Saved by the coordinator; condensed only by unescaping HTML entities. Coordinator spot checks (direct reading of the TC diff): P2-2 header text at `.sql:11-13`, P3-2 cross-partition UPDATE at `.sql` line with `set p = 20`, P3-4 `new file mode 100755` on the answer — all confirmed.

Verdict: no P1/blocking. Two P2 observations, several P3 nits. Answer-file statement-by-statement match and md5 values verified by direct reading and computation; pre-fix detection of each case not verified by any run (no servers), relies on code reading + author's HA evidence.

## Revisions and files read
- TC PR head `0d7fd88601e7b036bce6d332db4e77b7c8d70465`: two new files, `sql/_36_guava/cbrd_27801/cases/cbrd_27801.sql` (109 lines) and `answers/cbrd_27801.answer` (198 lines).
- TC repo: local develop checkout is stale (`3b2e7828`, 2026-10-07); read `origin/develop` = `5ccd48f0f411d84bf40f724c0eadb3484bb3323d` (2026-12-08) via `git show`/`git ls-tree`. Sibling TC lives at `sql/_36_guava/cbrd_26659/cases/cbrd_26659_oos_fk_actions.sql`.
- Rulebook: root `AGENTS.md`, `sql/AGENTS.md`, `sql/rules/writing-rules.md`, `sql/rules/test-perspectives.md` (origin/develop); `cubrid-common/SKILL.md`, `references/testcase-lifecycle.md`.
- Engine: `/home/vimkim/gh/cb/CBRD-27801` at `ef6582603305...`: `locator_sr.c`, `heap_file.c`, `replication.c`, `object_representation_sr.c`, `class_object.c`, OOS unit tests.
- CTP ha_repl converter: `/home/vimkim/gh/ctp/develop` @ `3c2e99197967` (cubrid-testtools `7ae1c231` identical); JIRA CBRD-27801 issue + comment.
- `cubrid-tc-rules-check` on a scratch reconstruction (diff.patch on origin/develop): `PASS: 0 error(s), 0 warning(s)` (format only; reconstruction, not PR branch).
- Side effect: `cubrid-jira search` wrote its issue cache under `~/.local/share/cubrid-jira/issues/`.

## Check 1 — rulebook conformance (verified)
- Placement: CBRD-27801 is a Sub-task with Planned Version `guava` → `sql/_36_guava/cbrd_27801/cases|answers/` correct.
- Naming/encoding: same basename, non-empty answer, ASCII/LF/no BOM; no stray files.
- Header: one `/** */` block with contiguous `Coverage:`; 11 `evaluate 'Case N: …'` labels match Coverage and answer; no `;`/`'`/`?` in header; no control words.
- Cleanup: 5 `drop table if exists` at start (`.sql:31-35`), 5 `drop table` at end (`.sql:105-109`), children before parents.
- Determinism: all multi-row SELECTs `ORDER BY` a unique key; no OIDs/page IDs/timestamps/sizes. `has_oos` = `mod(t_flags,16) >= 8` isolates `OR_RECORD_FLAG_HAS_OOS` 0x08 and masks vacuum-timing bits (sibling idiom). `SELECT_RECORD_INFO` used only before the first UPDATE/DELETE of each table (`.sql:44,70,81,97`) with `t_insid is not null and t_delid is null`.
- Build mode/page size: `heap_oos_auto_inline_target_size` = 4060 at 16 KB (`unit_tests/oos/sql/test_oos_sql_boundary.cpp:405`); supported pages 4–16 KB (`storage_common.h:91-93`) so 5000/5107 B go OOS everywhere; `oos_trigger_threshold` default 0.
- `.answer_cci`: not needed in judgment (no floats/numerics), but no `run_cci` evidence (P3-8).

## Check 2 — answer vs SQL (verified)
- 59 statements ↔ 59 answer blocks, types match one-to-one.
- md5 computed independently for all six values (`ab*5000` → `9c2674c4…f184`, `cd*5000` → `6c29ca4f…bb2`, `ef*5000` → `09b0e096…fbe3`, key rows `f05f6d4d…16a4`/`df966252…63d6`, d4/e5/f6 key → `b9f34621…c3` = JIRA comment).
- Row values by reasoning: Case 4 → (1,1),(2,1),(3,9) tag `c` payload `ef`; Case 5 matches only (1,1); Case 9 row 2 ends in p1 with p=20; Case 11 parent p=2, child pid `null`.

## Check 3 — coverage vs the fix
Fixed block: `heap_recdes_contains_oos (new_recdes)` section of `locator_update_index` (`locator_sr.c:11473+`). OOS repl items are written only there and on INSERT (`locator_sr.c:10654`, `is_insert`).

| Case | Statement | Reaches fixed block | Notes |
|---|---|---|---|
| 1, 6, 8, 10 | INSERT only | no | positive controls (`has_oos = 1`) |
| 2 | update tag | yes | issue repro; TC PR HA evidence shows slave stopping here pre-fix |
| 3 | update OOS column | yes | |
| 4a, 4b | multi-row update; then k=9 | yes | |
| 5 | MERGE | yes | `qexec_execute_merge` → `qexec_execute_update` |
| 7 | update OOS key column | yes | JIRA procedure A |
| 9a | in-partition update | yes | |
| 9b | cross-partition move | no | P3-2 |
| 11 | FK action child update | yes | relies on index install order (below) |

Case 11 relies on `or_install_btids` order (FK, PK, UNIQUE, …): child index 0 = FK(pid), index 1 = PK(id,k) so the RK is visited last and the old code took the empty-key path. Holds.

Single-node suite passing before/after conflicts with `sql/AGENTS.md` and `test-perspectives.md` (HA sync belongs to ha_shell) but is acceptable: ha_repl (CTP converts all `sql/**/*.sql`, compares master/slave) is the real detector and how the bug was found (qahome ha_repl statid 6271); no existing sql TC has composite-PK OOS UPDATE (all `cbrd_26659` OOS TCs use single-column PKs); the PR discloses it.

## Check 4 — flakiness / ha_repl comparison (verified by reading CTP)
- ha_repl drops SELECTs without INCR/DECR (`SQLFileReader.shouldBeDeleted`) and after each DML runs `$HC_CHECK_FOR_DML` (`Test.getCheckSQLForDML`): all non-system tables with a PK, `count(*)` + `table.* … order by 1..N+1 limit 1000` asc/desc on both nodes; after non-DML, 23 catalog dumps.
- Therefore `SELECT_RECORD_INFO`/md5/`has_oos` never run on the slave; slave heap layout cannot diff. All five tables have a PK, so table comparison works. No `t_cpk*` name clash.

## Findings
### P2
- **P2-1** Detectable only by QA ha_repl, not PR CI (verified for single-node; HA shell TC feasibility speculative). JIRA triage item 5 asked about re-enabling `cbrd_26659_ha_composite_key.sh.disabled` (private-ex commit `479035a45`); not found on private-ex origin/develop `28ed2237`. Team decision; non-blocking.
- **P2-2** Header/PR misstate how ha_repl compares (verified): `.sql:11-13` says the printed rows are compared with the slave, but SELECTs are dropped; the comparison is the converter's post-DML dump of PK tables. Reword and note that the comparison relies on each table keeping its PK.

### P3
1. **P3-1** Pre-fix HA evidence for Cases 3–11 is thin: the slave stops at Case 2, so later cases' NOK comes only from the engine PR's separate scenario runs.
2. **P3-2** Case 9's cross-partition UPDATE (`set p = 20`) does not run the fixed code: `locator_update_force` → `locator_move_record` (`locator_sr.c:7952`, `7275-7330`) = insert + delete-for-moving. Pre-fix failure in Case 9 comes from the in-partition UPDATE. Add a comment.
3. **P3-3** Header over-claims "Every UPDATE path" (`.sql:8`): `INSERT … ON DUPLICATE KEY UPDATE` reaches the same `locator_attribute_info_force(LC_FLUSH_UPDATE)` (`qexec_execute_duplicate_key_update`) and is not covered (reachability by reading only). Optional Case 12 or soften wording.
4. **P3-4** Answer file committed `new file mode 100755` (`.sql` is 644; sibling answers all 644). `git update-index --chmod=-x`.
5. **P3-5** PR housekeeping per `sql/AGENTS.md`: title still bot default "Draft: TC changes for PR …"; body lists engine PR before JIRA (rule: JIRA first); no build SHAs for before/after runs; commit messages unknown (should be `Add sql testcase for …`).
6. **P3-6** Case 10 label wording ("with a child of the key (id, k) …") reads awkwardly.
7. **P3-7** Optional negative controls from the engine PR table (single-column PK, composite PK without OOS, composite PK + trailing single-column secondary index) are absent; the trailing-index case is the branch whose behavior the fix changed.
8. **P3-8** No `run_cci` evidence; `.answer_cci` omission justified only by analogy (speculative).
9. **P3-9** Case 8 uses `from t_cpk_part__p__p0` vs sibling's `partition (p1)` style (consistency nit).

## Coverage status
Covered: plain UPDATE (inline / OOS column), multi-row, key UPDATE (inline / OOS key), MERGE, FK ON UPDATE SET NULL composite-PK child, in-partition UPDATE. Covered but not on fixed path: cross-partition move. Not covered: ODKU; negative controls. Out of scope: DELETE/REPLACE. Evidence gap: per-case pre-fix detection not shown within this file.
