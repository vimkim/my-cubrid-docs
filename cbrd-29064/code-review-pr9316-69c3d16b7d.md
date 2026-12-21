# Code review: CUBRID/cubrid#9316 (CBRD-29064) at `69c3d16b7d`

Review goal: check that `ALTER TABLE ... MODIFY/CHANGE COLUMN` now keeps a column's histogram only when the column's name, domain and stored values stay the same, and still drops it in every other case. Also review the linked TC PR CUBRID/cubrid-testcases#5182.

This review is at head `69c3d16b7d`, a merge of develop `3d41155f12` into the head `d0af3700dd` reviewed in [code-review-pr9316.md](code-review-pr9316.md). The PR's own patch is byte-identical to that review's patch (same sha256). This report re-verifies every finding on fresh builds of the new head and the new merge base, and reviews the develop changes under the patch (see [Delta from the previous review](#delta-from-the-previous-review)).

**Most consequential result:** the findings of the previous review still hold at this head, and the develop merge adds none. A `CHANGE COLUMN` whose new name differs from the old name only in letter case, and that also changes the type, keeps the old histogram. Example: `CHANGE c1 C1 bigint`, or `CHANGE e E enum('blue','green','red')`. After the ENUM reorder, the optimizer estimates `sel 0.9` for `e = 'blue'`. The true selectivity is 0.1, and the base estimates the default `0.5` because it dropped the histogram (**F1**, P2, replayed at this head). The TC also has a rulebook gap: Case 9 does not name the parameter default that its result depends on (**TC-1**; TC PR #5182 is unchanged at `ca2feecf49`).

## Verdict and follow-up

- **Verdict:** `changes-required`. There are 2 blocking findings, F1 (P2, engine) and TC-1 (P2, TC rulebook breach; blocking under this review's policy), and 2 non-blocking P3 items (m1, m2).
- **Follow-up review required:** yes. A fix for F1 and TC-1 needs a delta review.
- **Formal GitHub review:** none submitted. The authenticated account (`vimkim`) is the PR author, and GitHub forbids self-review `APPROVE`/`REQUEST_CHANGES`.

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid, PR #9316 (draft), ticket CBRD-29064 (Sub-task of CBRD-26978, planned version `guava`) |
| Reviewed head | `69c3d16b7dbb36dc090ec607c7fffbe204ecd265` (merge of develop `3d41155f12` into `d0af3700dd`) |
| Base (`develop`) | `3d41155f12ea968a2e2ff547ff21ad1d1be7dd56` |
| Merge base | `3d41155f12ea968a2e2ff547ff21ad1d1be7dd56` |
| Comparison | `git diff 3d41155f12ea968a2e2ff547ff21ad1d1be7dd56 69c3d16b7dbb36dc090ec607c7fffbe204ecd265` (1 file, `src/query/execute_schema.c`, +75/-25; patch sha256 `1ffa4a89c2d9e3be0679aedb41d11551bfe9d9fc44f3a98b0cd419e8c20f9eee`, identical to the patch reviewed at `d0af3700dd`) |
| TC PR | CUBRID/cubrid-testcases#5182, `tc/pr-9316` @ `ca2feecf494ef1d12e907574d1701ec224e19899`, base `develop` (2 files; unchanged since the previous review) |
| Private TC PR | CUBRID/cubrid-testcases-private-ex#5928, 0 changed files, so it was not reviewed |
| Snapshot time | 2026-12-21 |

## What the change does

- `do_alter()` no longer drops histograms for `PT_CHANGE_ATTR` (MODIFY/CHANGE) before the clause runs. DROP COLUMN and RENAME COLUMN keep that early drop.
- `do_alter_clause_change_attribute()` now holds the only MODIFY/CHANGE drop, placed after `check_change_attribute()`. It skips the drop when the new `is_att_change_histogram_neutral()` returns true. That requires all of these:
  - only INVISIBLE, OOS STORAGE policy, COMMENT, DEFAULT or ON UPDATE changed;
  - no row rewrite;
  - no class/shared namespace switch.
- The drop runs under `AU_SAVE_AND_DISABLE`, and any drop error now fails the ALTER.
- The drop names: the new name from `attr_def_list`, then the old name from `attr_old_name`, but [only when the two differ under `intl_identifier_casecmp`](https://github.com/CUBRID/cubrid/blob/69c3d16b7dbb36dc090ec607c7fffbe204ecd265/src/query/execute_schema.c#L12411-L12425).

## Confirmed findings

### F1 (P2): `CHANGE c C <new type>` keeps the stale histogram of `c`

- **Location:** [`src/query/execute_schema.c:12411-12425`](https://github.com/CUBRID/cubrid/blob/69c3d16b7dbb36dc090ec607c7fffbe204ecd265/src/query/execute_schema.c#L12411-L12425), in `do_alter_clause_change_attribute()`. The trigger is the old-name dedup `intl_identifier_casecmp (hist_old_name, hist_new_name) != 0`.
- **Preconditions:**
  - A column has a histogram.
  - `ALTER TABLE ... CHANGE COLUMN <old> <new> <def>` names `<new>` with the same letters as `<old>` in a different case.
  - The clause is not neutral, for example because the type changes.
- **How the defect happens:**
  1. `_db_histogram.key_attr` holds the stored attribute name, which is lowercase.
  2. The lookup in `sm_drop_histogram()` uses the name exactly as the user typed it (`info.name.original`).
  3. P_NAME counts as unchanged under a case-insensitive comparison, so the column keeps its stored name `c1`.
  4. The head drops `"C1"`, which finds no row and returns `NO_ERROR`. It then skips `"c1"` because the dedup treats it as equal to `"C1"`.
  5. The base `do_alter()` pre-drop ([base L2179-2201](https://github.com/CUBRID/cubrid/blob/3d41155f12ea968a2e2ff547ff21ad1d1be7dd56/src/query/execute_schema.c#L2179-L2201)) always dropped `attr_old_name` with no dedup, so it removed the `c1` row.
- **Violated invariant:** the PR's own rule, stated in its comment at L12403-12407: a histogram collected under the old definition "would be ... decoded with stale semantics (an ENUM's member indices, a different key kind), so drop it."
- **Reproduction:** `csql -S` on the debug builds of the head and the merge base, each with a fresh DB. Probes are in `coordinator/probe/p4.sql` and `p6.sql`.

  ```sql
  create table t_c (c1 int, c2 int);
  insert into t_c select rownum, rownum from db_class x, db_class y limit 200;
  update statistics on t_c;
  alter table t_c change column c1 C1 bigint;
  select class_name, attr_name from db_histogram where class_name = 't_c' order by 1, 2;
  -- head: c1, c2 (c1 is now BIGINT, histogram built for INTEGER kept)   base: c2 only

  create table t_e (e enum('red','green','blue'), pad int);
  insert into t_e select case when mod(rownum, 10) = 0 then 'blue' else 'red' end, rownum
    from db_class x, db_class y limit 1000;   -- 100 blue, 900 red
  update statistics on t_e;
  alter table t_e change column e E enum('blue','green','red');
  ;plan detail
  select /*+ recompile */ count(*) from t_e where e = 'blue';
  -- head: histogram row 'e' kept; term [dba.t_e].e='blue' (sel 0.9), card 900; the query returns 100
  -- base: histogram row 'e' dropped; (sel 0.5), card 500
  -- after a fresh UPDATE STATISTICS on either build: (sel 0.1), card 100
  ```

  Expected: the histogram of the changed column is dropped, as at base. Actual on head: it is kept, and the optimizer reads the old ENUM member indices under the new order, which turns 10% into 90%. Query results stay correct, and no crash or assertion fired on the debug build. Coordinator replay: run on both builds, recorded in `p4.{head,base}.out` and `p6.{head,base}.out`.
- **Introduced by this PR:** yes. The base drops the row and the head keeps it, with the same DB setup and SQL.
- **Impact:** wrong cardinality estimates after a type or ENUM change, which lasts until the next `UPDATE STATISTICS`. It can invert selectivity, as in the ENUM case above, and lead to a bad plan. Results are not affected. The trigger is narrow: a CHANGE that differs only in case.
- **Fix direction:** look up histograms by the stored, lowercased attribute name. Downcase both names with the identifier-lowering helper used for attribute names (for example `sm_downcase_name`), or take the name from the resolved attribute, before calling `sm_drop_histogram()`. Then compare the downcased names before skipping the old name. A smaller fix restores the base behavior: always drop `hist_old_name` when it is present, or skip it only when it is byte-identical. Downcasing also fixes the pre-existing P-1 below. Add a TC case such as `alter table t change column c_case C_CASE bigint;` followed by the `db_histogram` listing.
- **Evidence level:** 5 (reproduced in the running database at head and at base).

### TC-1 (P2, rulebook breach): Case 9 does not state that its result depends on `alter_table_change_type_strict`

- **Location:** `sql/_36_guava/cbrd_29064/cases/cbrd_29064.sql`, lines 106-110 (CUBRID/cubrid-testcases#5182 @ `ca2feecf49`).
- **The rule:** [writing-rules.md](https://github.com/CUBRID/cubrid-testcases/blob/develop/sql/rules/writing-rules.md#header-and-labels) says "Write in a comment each premise that the statements do not show, such as ... a CTP setting or a server parameter default that a result depends on."
- **Why Case 9 breaks it:**
  - Case 9 expects `alter table t_29064 modify column c_nulls int not null;` to fail with `Error:-1063` and keep the histogram. That holds only under the default `alter_table_change_type_strict=yes` (`src/base/system_parameter.c:2156-2161`).
  - With `alter_table_change_type_strict=no`, the same ALTER succeeds, fills the NULLs with 0, and drops the histogram. Probe `coordinator/probe/p3.sql` shows this on the head build.
  - The only comment above the statement names the data premise (`c_nulls holds NULL in every fifth row`), not the parameter.
- **Runtime risk:** low. CTP resets `alter_table_change_type_strict=default` before each file (`CTP/sql/configuration/test_config/*.xml`), even though many older TCs end with `=no` (for example `sql/_13_issues/_11_1h/cases/bug_bts_4832.sql`).
- **Fix:** add one `--` line, for example `-- the refusal depends on alter_table_change_type_strict=yes, its default, which CTP resets before each file`. Alternatively, set the parameter explicitly before Case 9 and restore it with `=default` at the end.
- **Severity:** P2 only because this review's policy makes a confirmed rulebook breach blocking. On its own it is a one-line comment fix.

## Non-blocking findings (P3)

- **m1. The stale histogram stays cached in the ALTER's own session when NOT NULL fills NULLs (P3, reproduced).**
  - With `alter_table_change_type_strict=no`, NOT NULL added over NULL rows runs `do_run_update_query_for_class()` (L12364). That happens before the drop, which now sits after the update.
  - The update compiles a query on the class and reloads the old histogram into the class cache, and the catalog-row drop does not evict it. So later plans in the same session still use the dropped histogram.
  - Example (`p7.sql`): after `modify c bigint not null`, the head estimates `c=3` with `sel 0.899` from the dropped histogram, while the base estimates `sel 0.5`.
  - I could not produce a mis-decoded estimate here: an ENUM cannot take a hard default, and the int-to-varchar case gave `0.000999` against `0.001`.
  - Scope: the ALTER's session only, with a non-default parameter.
  - Fix direction: drop before the update query, or invalidate the class's cached histogram after `sm_drop_histogram()`.
- **m2. A narrow race could fail a legitimate ALTER with `ER_LC_UNKNOWN_CLASSNAME` (P3, source only).**
  - The new strict error policy does not tolerate `ER_LC_UNKNOWN_CLASSNAME` from `sm_drop_histogram()`. That error occurs if the histogram row disappears between its lock-free existence check and the X-lock lookup (`schema_template.c:2053-2100`).
  - The sibling caller at `execute_schema.c:5040` tolerates it.
  - It is practically unreachable, because the ALTER already holds the class X lock. Mirroring the L5040 handling would make the new comment's claim (that "any error is a failed drop") exact.

## Pre-existing defects (not attributed to this PR)

- **P-1. MODIFY/RENAME/DROP COLUMN with an uppercase name leave a stale or orphaned histogram.**
  - Drops look up `info.name.original` as typed, while `key_attr` is lowercase.
  - Reproduced on **both** the base and the head (`p4.sql`):
    - `alter table t_u modify COL1 bigint` keeps the `col1` histogram;
    - `rename column COL2 as c2r` keeps the `col2` row;
    - `drop column COL3` keeps the `col3` row.
  - This shares F1's root cause. The downcasing fix proposed for F1 would cover the MODIFY/CHANGE path; the RENAME/DROP pre-drops in `do_alter()` need the same treatment, and a separate issue fits that.
- **P-2. Histograms built by `UPDATE STATISTICS ON <partition>` stay after the parent's type change.**
  - A MODIFY on a partitioned parent drops only the parent's histogram, so a histogram built on a partition class (`tq__p__p0`) stays after a type change on the parent.
  - Reproduced on the head (`p2.sql`). From source, the base drops only `entity_name->db_object` as well (base L2131/L2157).

## Safety facts and effects outside the diff

Owners `semantics` (opus) and `txn` (sonnet) are the reviewers of the previous review at `d0af3700dd`. The patch is identical, and the coordinator replayed their runtime evidence at this head. `delta-ha` rechecked the HA row.

| Behavior | Fact that makes it safe | Owner | Evidence |
|---|---|---|---|
| Neutral list never hides a value/domain change | Every `P_*` property is computed before the check (`check_change_attribute` fails on `NOT_CHECKED`, L16767-16773); `P_TYPE` is UNCHANGED only on `tp_domain_match(TP_EXACT_MATCH)`, which compares collation, ENUM elements/order, precision/scale, set element domains; NOT NULL gained -> `P_NOT_NULL` GAINED; DEFAULT on an existing attribute changes only `default_value`, not `original_value` | semantics | L3 source; L5 probes: collation change drops, ENUM reorder via MODIFY drops, `p2` DEFAULT change keeps rows (`count(*) where d=5` = 2) and histogram |
| `SM_ATTR_CHG_NOT_NEEDED` early exit cannot skip a needed drop | It requires every property unchanged, which implies neutral (L12062, L16806-16813) | semantics, txn | L3 |
| Drop rolls back with a failed ALTER | Drop sits between `UNIQUE_SAVEPOINT_CHANGE_ATTR` (L12098) and its rollback at `exit:`; `do_alter` holds `UNIQUE_SAVEPOINT_MULTIPLE_ALTER` (L2081, L2330-2335) | txn | L2 source; L5 TC Case 12 (rollback) and two-clause probe (`p4`: second clause fails, both histograms kept, head = base) |
| Authorization | Clause reaches the drop only after `dbt_edit_class` -> `au_fetch_class(AU_ALTER)` (L12038); `AU_SAVE_AND_DISABLE`/`AU_RESTORE` paired with no exit between (L12416-12426) | txn | L2; L5 TC Case 13 in SA mode |
| Subclass histograms | A class with subclasses accepts only DEFAULT/COMMENT/ON UPDATE/visibility/OOS changes (L15331-15344), all neutral | txn | L2; L5 probe `p1` (type change on a superclass refused, neutral change keeps both) |
| Class MOP and key stable across row rewrite | `update_class` keeps `template_->op` (schema_manager.c:13482) | txn | L3 |
| Partitioned table | Histogram is stored on the parent and sampled across partitions; neutral MODIFY keeps it, type/rename drops it | semantics | L5 probe `p1` |
| HA (rechecked after develop's CBRD-27508 writeset parallel apply) | ALTER and UPDATE STATISTICS still replicate as statement text: DDL sets `suppress_replication`, `do_alter` runs inside that window, the workspace is flushed (`execute_statement.c:4160`) before the flag is cleared (`4163`), and only then `do_replicate_statement` runs (`4168`). Row logging and writeset key collection both return early under the flag (`replication.c:428-436`; `writeset.cpp:222`), so the `_db_histogram` deletes are never row-replicated or keyed. `_db_histogram` also has no replication-candidate key (UNIQUE without NOT NULL, `schema_system_catalog_install.cpp:1382`; `locator_sr.c:12417-12420`). The statement is a commit-order barrier (`replication.c:849`). `alter_table_change_type_strict` is an HA-context parameter (`system_parameter.c:2159-2160`), so the slave reaches the same neutral/non-neutral decision. | delta-ha (sonnet) | L3 source; coordinator spot-checked `execute_statement.c:4155-4168` and `replication.c:426-436`; not executed in HA |
| Error policy | For non-neutral clauses head is no stricter than base's `do_alter` pre-drop, which already failed the ALTER on any error; neutral clauses do no histogram I/O | txn | L3 (m2 is the one exception) |

Risks cleared by evidence: no MODIFY path keeps a stale histogram except F1's case-only CHANGE. The probes covered type, precision, collation, ENUM members, rename, NOT NULL, multi-clause, rollback, partition parent and superclass.

Unproven safety facts: HA replay was not executed. The source argument is complete (level 3) at the new head, and no HA-specific risk is material. A cheap end-to-end check, if wanted: an HA pair with the writeset trace on, a MODIFY on a column with a histogram, and confirming one statement record and no `_db_histogram` data record.

## Linked TC review (CUBRID/cubrid-testcases#5182)

Rulebook read: `sql/AGENTS.md`, `sql/rules/test-perspectives.md`, `sql/rules/writing-rules.md`.

Checker output:

```text
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/tc-pr-9316 --pr 9316 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9316 (ca2feecf49) vs origin/develop (merge-base fdb2eccda0)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

Checks the checker cannot make:

| Check | Result |
|---|---|
| Placement | `sql/_36_guava/cbrd_29064/`. The issue is a Sub-task (not Correct Error) with planned version `guava` and no fix version, so this is correct. |
| File split | One file, one setup. Correct. |
| Labels and Coverage lines match their queries and the answer file | Yes for all 13 cases. Case 2-5 keep all 19 histograms. Case 4 shows `is_invisible` YES then NO. Case 6 drops `c_type`, `c_prec` and `c_enum`. Case 7 drops `c_mix`. Case 8 drops `c_old` and adds no `c_new`. Case 9 drops `c_notnull`, prints `Error:-1063` and keeps `c_nulls`. Case 10 keeps `c_multi_keep` and drops `c_multi_drop`. Case 11 drops `c_drop`. Case 12 shows an empty set inside the transaction and `c_rollback` back after rollback. Case 13 drops `a`, keeps `b`, and shows `a` as BIGINT with the comment on `b`. |
| Bug path | Exercised. Running the TC under `csql -S` on the merge-base build differs from the answer file in Case 2 to Case 12 (`coordinator/probe/tc.base.compare.txt`). On the head build all 15 histogram listings match the answer file (`tc.head.compare.txt`). The PR body reports the same with CTP. |
| Scenarios of the issue | All three JIRA repro statements are covered: STORAGE (Case 2), restated definition (Case 3) and INVISIBLE (Case 4). |
| Premises in comments | **TC-1**: Case 9 depends on the `alter_table_change_type_strict` default, and no comment says so. The other premises are stated: the Case 2 policy carries into Case 5, and `c_nulls` holds NULLs. |
| Known wrong results | None. |
| Cleanup | Tables and user are dropped. `autocommit` and `holdcas` are restored. `create user` has no prior drop, as the rule requires. |
| Gap tied to F1 | No case for a CHANGE that differs only in case. Add one with the F1 fix. |

## Delta from the previous review

The previous review covered `d0af3700dd` against merge base `5c72a93aee`. Between the two merge bases, develop gained 10 commits in 158 files. The PR's patch and `execute_schema.c` are unchanged (`git diff d0af3700dd 69c3d16b7d -- src/query/execute_schema.c` is empty). The develop changes that sit near the PR's path:

| Develop change | Why it could matter | Result |
|---|---|---|
| CBRD-27508: HA writeset dependency generation and parallel apply (`replication.c`, `locator_sr.c`, `log_manager.c`, `log_applier*.c`, `writeset/*`, new `_db_ha_apply_*` catalogs) | The previous review cleared HA on the premise that ALTER replicates as statement text and `_db_histogram` rows are not row-replicated. | **Premise still holds** (source, level 3). DDL is still statement-replicated and runs as a commit-order barrier. The histogram deletes run under `suppress_replication`, which now also gates writeset key collection. The new catalogs are unrelated to `_db_histogram`. See the HA row in [Safety facts](#safety-facts-and-effects-outside-the-diff). |
| CBRD-29028: histogram header v2 grows to 56 B (`nonmcv_ndv_raw`), join selectivity uses `nonmcv_distinct_for_join()` | Could change what a stale histogram does to estimates, or reject old blobs | No effect on the drop path. The reader adds no domain check, so a kept stale histogram is still decoded under the new domain. F1's ENUM probe gives the same numbers as before: head `sel 0.9`, base `sel 0.5`, after `UPDATE STATISTICS` `sel 0.1`. |
| Other develop commits (parser, XASL, broker, loaddb, query executor) | None touch `execute_schema.c`, `execute_statement.c`, `schema_manager.c`, `schema_template.c`, `transaction_cl.c` or `object_representation_sr.c` | Not on the PR's path. |

Every probe and the TC were replayed on fresh databases built by the new head and the new merge base. After removing timings and DB names, every output equals the previous run's output, except one row count in `p2` (95 rows instead of 92). That count comes from a `db_class` cross join, and develop added catalog classes.

## Coverage and verification

See [code-review-pr9316-69c3d16b7d-coverage.md](code-review-pr9316-69c3d16b7d-coverage.md) for the per-path table.

Checks run, all against the pinned revisions with `debug_gcc` builds:

| Check | Command / artifact | Result |
|---|---|---|
| Build the head | `just configure-build-and-install` in the review worktree at `69c3d16b7d` (`cubrid_rel`: `11.5.0.3551-69c3d16`) | passed |
| Build the merge base | detached worktree `CBRD-29064-review-base` @ `3d41155f12`, `just configure-build-and-install` (`cubrid_rel`: `11.5.0.3549-3d41155`) | passed |
| Static check | `cubrid-static-check 3d41155f12 69c3d16b7d` | 0 new cppcheck, clang-tidy or clone findings. CCN of `do_alter_clause_change_attribute` 97 to 91. `do_alter` 57 to 56. New function CCN 13. |
| TC rules checker | shown in [Linked TC review](#linked-tc-review-cubridcubrid-testcases5182) | PASS (0 errors, 0 warnings) |
| TC on head and base | `csql -S -i tc.sql` (the TC at `ca2feecf49`, CTP control lines adapted to csql) | head: all 15 histogram listings match the answer. base: 14 listings, differing in Cases 2-12. Case 9 prints the expected `-1063` error on both. |
| Engine probes | `p1` to `p9` on head and base, fresh DBs `rvhead`/`rvbase` (`p4` on separate DBs) | F1 reproduced again (`p4`, `p6`); m1 reproduced again (`p7`); P-1 the same on both builds (`p4`); P-2 on head (`p2`); all outputs equal the previous run |
| HA delta | reviewer `delta-ha` (sonnet), source only, with a coordinator spot check | No HA difference attributable to the PR |
| Existing CI | gha-ci run [50010844967](https://github.com/CUBRID/cubrid/actions/runs/50010844967) on this head, analyzed in [ci-analysis.md](ci-analysis.md) | `test_medium` passed. `test_shell` and `test_sql_by_cci` failures match known failures unrelated to this PR. `test_sql` collection failed (CUBRIDQA-1693), so its success is not verified. CI does not cover F1, because the TC has no case-only CHANGE. |
| Not run | CS-mode server, JDBC/CCI warning visibility, HA pair, concurrency race m2, CTP itself | These do not decide the blocking result. HA and concurrency are covered by source argument. |

Candidates raised by `delta-ha`:

- Row replication or writeset capture of `_db_histogram` deletes: **disproven** (source).
- Histogram content differs between master and slave because statistics rebuild from sampling: pre-existing and by design; informational, not counted.
- A failed statement on the slave is skipped for non-retryable errors: pre-existing applier policy; the PR adds no slave-only failure mode; not counted.
- `ER_LC_UNKNOWN_CLASSNAME` now fails the ALTER: the same root cause as **m2**, merged. The reviewer also confirmed that the base's own post-change drop swallowed this error, which the coordinator checked at `3d41155f12:src/query/execute_schema.c:12411-12429`.

Not part of this snapshot: local unpushed commits that appear to address F1 and TC-1 exist in the author's worktrees (engine `eb36534dfa`, TC `0cec188990`). They were not reviewed, and they need their own delta review once pushed.

## Budget accounting

- **Mode:** bounded (default). No user budget was given and no hard cap was enforced, so overshoot was possible.
- **Agents:** 1 in-process reviewer, no retries.
  - sonnet (delta-ha): 198,052 subagent tokens (harness report), 90 tool uses, about 7.7 min. Its target was about 120k tokens; it overshot.
- **Coordinator:** usage unknown (not measured). It covered the rebuilds, replay of all probes and the TC, the static check, the TC review, adjudication and publication.
- **Other roles:** not relaunched. The patch is unchanged, and develop did not change the ALTER, savepoint, authorization or drop code that the previous reviewers covered.
