# Code review: CUBRID/cubrid#9316 (CBRD-29064) at `eb36534dfa`

Review goal: verify the incremental delta [`69c3d16b7d..eb36534dfa`](https://github.com/CUBRID/cubrid/compare/69c3d16b7dbb36dc090ec607c7fffbe204ecd265..eb36534dfa129da8ea0d4c9de1a11661dbe5f4b1) of `CUBRID/cubrid#9316` (`CBRD-29064`) and the revised linked TC PR `CUBRID/cubrid-testcases#5182` (`0cec188990`), confirming whether prior blocking defects (**F1**, **TC-1**) and minor finding **m1** are fixed without regressions.

**Most consequential result:** Both prior blocking findings (**F1** and **TC-1**) and the session-cache finding (**m1**) are fixed and verified at head `eb36534dfa` and TC `0cec188990`, with no new defects introduced relative to the merge base `3d41155f12`. A case-only `CHANGE COLUMN` that changes the type (`CHANGE c1 C1 bigint`, `CHANGE e E enum('blue','green','red')`) now drops the old lowercase histogram (`c1` / `e`) and estimates the default `sel 0.5` (`card 500`) instead of mis-decoding stale buckets (`sel 0.9`). Freeing `hist_class->histogram` after the drop evicts any cached stale histogram in the `ALTER`'s own session (`p_m1_skew`, `p_au2`) while allowing surviving columns' histograms to reload cleanly (`sel 0.9`). One non-blocking `P3` item (**m2**, source-only race) and two pre-existing defects shared with `develop` (**P-1** uppercase-written column names, **P-2** partition-level histograms) remain outside this PR's blame.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. Zero blocking defects remain (`P0=0`, `P1=0`, `P2=0`); 1 non-blocking `P3` item (**m2**) remains.
- **Follow-up review required:** `no`. All planned delta coverage is complete, no material unverified risk blocks merge, and both the engine and TC snapshots match the remotes at finalization.
- **Formal GitHub review:** none submitted. The authenticated account (`vimkim`) is the PR author, and GitHub forbids self-review `APPROVE`/`REQUEST_CHANGES`.

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid, PR #9316 (draft), ticket CBRD-29064 (Sub-task of CBRD-26978, planned version `guava`) |
| Reviewed head | `eb36534dfa129da8ea0d4c9de1a11661dbe5f4b1` |
| Previous reviewed head | `69c3d16b7dbb36dc090ec607c7fffbe204ecd265` ([code-review-pr9316-69c3d16b7d.md](code-review-pr9316-69c3d16b7d.md)) |
| Base (`develop`) | `3d41155f12ea968a2e2ff547ff21ad1d1be7dd56` |
| Merge base | `3d41155f12ea968a2e2ff547ff21ad1d1be7dd56` |
| Full comparison | `git diff 3d41155f12ea968a2e2ff547ff21ad1d1be7dd56 eb36534dfa129da8ea0d4c9de1a11661dbe5f4b1` (1 file, `src/query/execute_schema.c`, +90/-23; patch sha256 `1f07be6194e0079f19d6028d1abb8107cedc313d29e7d5d669c0efed3bb27b79`) |
| Incremental delta | `git diff 69c3d16b7dbb36dc090ec607c7fffbe204ecd265 eb36534dfa129da8ea0d4c9de1a11661dbe5f4b1` (1 file, `src/query/execute_schema.c`, +18/-1; delta sha256 `fbcbed0290b03d51d75e7751ee092c3d9ee29f7358dd87ae524369b5ce9e3254`) |
| TC PR | CUBRID/cubrid-testcases#5182, `tc/pr-9316` @ `0cec18899020a7f6a0101d50f9beb75243bea10c`, base `develop` (`fdb2eccda0a56bada8444c72296477e5753e051a`, 2 files) |
| Private TC PR | CUBRID/cubrid-testcases-private-ex#5928, 0 changed files, not reviewed |
| Snapshot time | 2026-12-21T16:17:00+09:00 |

## Resolution of prior round findings

| Prior ID | Severity | Status at `eb36534dfa` / `0cec188990` | Verification evidence |
|---|---|---|---|
| **F1** | P2 (blocking) | **Fixed** | `do_alter_clause_change_attribute()` ([`src/query/execute_schema.c:12421-12427`](https://github.com/CUBRID/cubrid/blob/eb36534dfa129da8ea0d4c9de1a11661dbe5f4b1/src/query/execute_schema.c#L12421-L12427)) now compares `strcmp (hist_old_name, hist_new_name) != 0` instead of `intl_identifier_casecmp`, so `CHANGE c1 C1 bigint` and `CHANGE e E enum(...)` also call `sm_drop_histogram(class_obj, hist_old_name)`. Replay (`p_f1`): `c1` and `e` histograms are dropped, and `select /*+ recompile */ count(*) from t_e where e = 'blue'` estimates `sel 0.5` / `card 500` on both head and base (instead of stale `sel 0.9` at `69c3d16b7d`). Neutral `CHANGE c_keep C_KEEP int comment 'neutral'` keeps the histogram on head. |
| **TC-1** | P2 (rulebook) | **Fixed** | TC commit `0cec188990` adds `-- c_nulls holds NULL in every fifth row, and alter_table_change_type_strict is yes by default, so NOT NULL is refused on c_nulls instead of filling its NULL values with a default` above Case 9 (`sql/_36_guava/cbrd_29064/cases/cbrd_29064.sql:111-112`) and adds `alter table t_29064 change column c_case C_CASE bigint;` to Case 8 (`line 106`). `cubrid-tc-rules-check` passes (0 errors, 0 warnings), and head replay matches all 15 `db_histogram` listings in `cbrd_29064.answer`. |
| **m1** | P3 (minor) | **Fixed** | After `AU_RESTORE (au_save)`, when `error == NO_ERROR && class_obj->object != NULL`, [`execute_schema.c:12433-12443`](https://github.com/CUBRID/cubrid/blob/eb36534dfa129da8ea0d4c9de1a11661dbe5f4b1/src/query/execute_schema.c#L12433-L12443) calls `au_fetch_class_force (class_obj, &hist_class, AU_FETCH_READ)` and frees `hist_class->histogram` (`stats_free_histogram_and_init`, setting it to `NULL`). Replay (`p_m1_skew`, `p_au2`): under `alter_table_change_type_strict=no`, `MODIFY c bigint not null` drops `c`'s cached histogram in the same session (`sel 0.5` on `t_m1s`, `sel 1` on `t_au2` even when pre-warmed — whereas `base` retained stale `sel 0.9` on pre-warmed `t_au2`), while surviving `c_other` / `b` histograms reload cleanly (`sel 0.9` / `0.143`) and post-`ROLLBACK` queries reload `c_other` (`sel 0.9`). |
| **m2** | P3 (minor, source) | **Unchanged (non-blocking)** | `sm_drop_histogram()` returning `ER_LC_UNKNOWN_CLASSNAME` still fails the `ALTER` rather than being tolerated as at [`execute_schema.c:5040`](https://github.com/CUBRID/cubrid/blob/eb36534dfa129da8ea0d4c9de1a11661dbe5f4b1/src/query/execute_schema.c#L5040). Practically unreachable because `ALTER` already holds the class `SCH_M` lock (`DB_FETCH_WRITE`). |

## Confirmed findings

None at this snapshot.

## Non-blocking findings (P3)

- **m2. A narrow race could fail a legitimate ALTER with `ER_LC_UNKNOWN_CLASSNAME` (P3, source only, unchanged from `69c3d16b7d`).**
  - [`src/query/execute_schema.c:12419-12427`](https://github.com/CUBRID/cubrid/blob/eb36534dfa129da8ea0d4c9de1a11661dbe5f4b1/src/query/execute_schema.c#L12419-L12427) does not tolerate `ER_LC_UNKNOWN_CLASSNAME` if the `_db_histogram` row vanishes between `smt_check_histogram_exist()` and `smt_check_histogram_exist_and_delete()` (`schema_template.c:2053-2100`), unlike the sibling caller at `execute_schema.c:5040`. Practically unreachable because `do_alter_clause_change_attribute()` holds `DB_FETCH_WRITE` (`SCH_M`) on the class.

## Pre-existing defects (not attributed to this PR)

- **P-1. `MODIFY` / `CHANGE` / `RENAME` / `DROP COLUMN` with an uppercase-written existing column name leave a stale or orphaned histogram (`P-1` from prior round, re-examined on `eb36534dfa`).**
  - The incremental specialist (`DELTA-F1`) flagged that `do_alter_clause_change_attribute()` still passes user-written `info.name.original` without downcasing (`sm_downcase_name()`), so `ALTER TABLE t MODIFY C1 bigint`, `CHANGE C1 C1 bigint`, `CHANGE C1 c1_new bigint`, `CHANGE "C3" "C3" bigint`, and non-ASCII uppercase names miss the lowercase `_db_histogram.key_attr` row.
  - Coordinator replay (`p_f1`, `p_case_ext`) proved **exact parity between head (`eb36534dfa`) and merge base (`3d41155f12`)** on all of those cases: `base` `do_alter()` (`3d41155f12:execute_schema.c:2136-2220`) also passed `info.name.original` verbatim without downcasing and kept `'t_ce1'.'c1'`, `'t_ce1'.'c3'`, `'t_up'.'c_up'`, and `'t_up'.'c_up2'` identically. Meanwhile, `CHANGE c1 "C1" bigint` drops `'c1'` on both head and base.
  - Thus this remains pre-existing (`P-1`), not introduced or exposed by PR #9316. A separate follow-up issue to downcase `attr_name` via `sm_downcase_name()` inside `sm_drop_histogram()` (covering `MODIFY`, `CHANGE`, `RENAME`, and `DROP` uniformly) fits cleanly.
- **P-2. Histograms built by `UPDATE STATISTICS ON <partition>` stay after a parent type change (pre-existing, unchanged).**

## Safety facts and effects outside the diff

The incremental delta (`69c3d16b7d..eb36534dfa`) changes two places in `do_alter_clause_change_attribute()` (`src/query/execute_schema.c:12421-12443`), reviewed by the delta specialist (`reviewer-delta`) and replayed by the coordinator. All previously cleared safety facts (neutrality check, savepoint rollback, authorization, subclass/partition parent behavior, class MOP stability, HA statement replication under CBRD-27508) remain valid at `eb36534dfa`.

| Behavior | Fact that makes it safe | Owner | Evidence |
|---|---|---|---|
| Two `sm_drop_histogram()` calls when `strcmp(hist_old_name, hist_new_name) != 0` cannot double-drop error | `sm_drop_histogram()` (`schema_manager.c:15878-15883`) runs `smt_check_histogram_exist()` first and returns `NO_ERROR` when the row is absent (or already deleted in the same transaction's catalog snapshot) | reviewer-delta, coordinator | L3 source; L5 `p_f1` (`CHANGE c1 C1`, `CHANGE C1 c1`, `CHANGE e E`) and `p_case_ext` (`CHANGE c1 "C1"`) |
| `hist_class->histogram` free pairing and no dangling pointers | All allocations use `db_ws_alloc` (`stats_get_histogram` `histogram_cl.cpp:3830-3967`, `do_cache_empty_histogram` `execute_schema.c:4095-4128`); `stats_free_histogram_and_init()` (`histogram_cl.cpp:4015-4047`) frees all sub-allocations cleanly; `qo_copy_histogram_value()` copies into parser memory; `do_run_update_query_for_class()` closes its session before returning | reviewer-delta | L3 source |
| `au_fetch_class_force(class_obj, &hist_class, AU_FETCH_READ)` never leaves `hist_class == NULL` on `NO_ERROR`, and needs no `SELECT` | `fetch_class()` (`authenticate_access_class.cpp:380, 506-517, 683-688`) sets `*return_class = NULL`, converts `class_ == NULL` into `ER_FAILED`, and checks no privilege; `class_obj->object != NULL` guarantees workspace residency | reviewer-delta, coordinator | L3 source; L5 `p_au2` (pre-warmed class cache, `ALTER`-only user without `SELECT`, both with and without `strict=no`+`UPDATE` grant) |
| Keeping `hist_class->stats` while setting `hist_class->histogram = NULL` reloads cleanly without breaking `class_stats_time_stamp` | `sm_get_class_with_statistics()` (`schema_manager.c:4171-4192`) unconditionally calls `stats_get_histogram()` when `class_->histogram == NULL`; `stats_get_histogram()` (`histogram_cl.cpp:3837, 3901-3905`) stamps `STATS_CLASS_TIME_STAMP(class_->stats)` and `from_catalog = (n_entries <= 0)`; `CLASS_STATS.attr_stats[]` indexes by `attr_id` | reviewer-delta, coordinator | L3 source; L5 `p_m1_skew`, `p_au2` (surviving columns `c_other` / `b` reload `sel 0.9` / `0.143`, and post-`ROLLBACK` reloads `sel 0.9`) |

Cleared hypotheses:
- **Double-drop error on `strcmp != 0`**: disproven by `smt_check_histogram_exist()` uncommitted-delete visibility and `p_f1` / `p_case_ext` execution.
- **`hist_class->stats` vs `DROP HISTOGRAM` divergence**: cleared; `DROP HISTOGRAM` (`execute_schema.c:5209-5244`) shares its helper with `CREATE`/`UPDATE` histogram which refreshes server `CLASS_STATS`, whereas `ALTER` does not mutate `CLASS_STATS`.

## Linked TC review (CUBRID/cubrid-testcases#5182)

Rulebook read: `sql/AGENTS.md`, `sql/rules/test-perspectives.md`, `sql/rules/writing-rules.md`.

Checker output (`cubrid-tc-rules-check`):

```text
$ cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/tc-pr-9316 --pr 9316 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-9316 (0cec188990) vs origin/develop (merge-base fdb2eccda0)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

Manual rulebook verification (beyond what the checker covers):

| Check | Result |
|---|---|
| Placement | `sql/_36_guava/cbrd_29064/`. Issue is a Sub-task (not Correct Error) with planned version `guava` and no fix version. Correct. |
| File split | One file, one setup. Correct. |
| Labels and Coverage lines match queries and answer file | Yes for all 13 cases, including revised Case 8 (`c_case`, 14 remaining rows after dropping `c_old` and `c_case`, and `c_case` present in Cases 1–7 and Case 5 `SHOW CREATE TABLE`). |
| Bug path | Exercised. Running the TC under `csql -S` on `eb36534dfa` matches all 15 non-empty `db_histogram` listings, Case 4 `is_invisible`, Case 5 `SHOW CREATE TABLE`, Case 9 `Error:-1063`, Case 12 pre-rollback empty set + post-rollback restore, and Case 13 non-DBA `ALTER` without `SELECT`. Running on merge base `3d41155f12` differs across Cases 2–13. |
| Premises in comments | Fixed (`TC-1` resolved): Case 9 now explicitly states `-- c_nulls holds NULL in every fifth row, and alter_table_change_type_strict is yes by default, so NOT NULL is refused on c_nulls instead of filling its NULL values with a default`. All other premises (Case 2 storage policy carried into Case 5, Case 13 privileges) are stated. |
| Known wrong results | None. |
| Cleanup | Tables and user are dropped (`drop table t_29064, t_29064_au; drop user u_29064;`). `autocommit` and `holdcas` are restored. `create user` has no prior `drop user`. |

## Coverage and verification

See [code-review-pr9316-eb36534dfa-coverage.md](code-review-pr9316-eb36534dfa-coverage.md) for the per-path table.

Checks run against the pinned revisions (`debug_gcc` builds):

| Check | Command / artifact | Result |
|---|---|---|
| Build head | `just build-and-install` in `/home/vimkim/gh/cb/CBRD-29064-pr-9316` (`cubrid_rel`: `11.5.0.3552-eb36534`) | passed |
| Base build | `/home/vimkim/.cub/install/CBRD-29064-review-base/debug_gcc` (`cubrid_rel`: `11.5.0.3549-3d41155`) | passed (pre-built from `3d41155f12`) |
| Static check | `cubrid-static-check 3d41155f12ea968a2e2ff547ff21ad1d1be7dd56 eb36534dfa129da8ea0d4c9de1a11661dbe5f4b1` | passed: 0 new cppcheck, clang-tidy, or PMD CPD findings; `do_alter_clause_change_attribute` CCN 97→95, len 484→493; `do_alter` CCN 57→56; new helper CCN 13 |
| TC rules checker | `cubrid-tc-rules-check --repo /home/vimkim/gh/cubrid-testcases/tc-pr-9316 --pr 9316 --base origin/develop --fetch` | PASS (0 errors, 0 warnings, 1 file checked) |
| Probe `p_f1` & `p_case_ext` | `csql -S` on fresh DBs (`rv_head`/`rv_base`, `rv3_head`/`rv3_base`) | F1 fixed (`CHANGE c1 C1 bigint`, `CHANGE e E enum(...)` drop and match base `sel 0.5`); neutral `CHANGE c_keep C_KEEP` keeps on head; uppercase old-name `P-1` parity confirmed (`head == base`) |
| Probe `p_m1` & `p_m1_skew` | `csql -S` with `alter_table_change_type_strict=no` and rollback | m1 fixed (`c=3` gets `sel 0.5`, matching base); surviving `c_other=7` reloads `sel 0.9` before and after `ROLLBACK` |
| Probe `p_au` & `p_au2` | `csql -S` with pre-warmed histogram cache and non-DBA `ALTER`-only user (plus `ALTER`+`UPDATE` without `SELECT` under `strict=no`) | passed on head (`sel 1` on `a=3`, `sel 0.143` on `b=2`); note `base` retained stale `sel 0.9` on pre-warmed `strict=no` `p_au2` while `head` evicted it |
| TC replay (`tc_adapted.sql`) | `csql -S -i tc_adapted.sql` (TC `0cec188990` with `;autocommit` for `csql -S`) | head matches all 15 `db_histogram` listings and Cases 4, 5, 9, 12, 13; base differs in Cases 2–13 |
| Not run | Full CTP suite (`sql_by_cci`, server/CS mode), HA pair, `ER_LC_UNKNOWN_CLASSNAME` race | Covered by source analysis or prior CI scope; HA and concurrency cleared by source argument |

## Budget accounting

- **Mode:** bounded (default). No hard cap was enforced; overshoot was possible.
- **Agents:** 1 read-only specialist reviewer (`reviewer-delta`, `Gemini Neon (High)`), no retries: completed within ~22 tool calls (under the ~25-call target; exact token count unavailable in harness).
- **Coordinator:** usage unknown (not measured). Covered incremental build, 6 `csql -S` runtime probes + TC replay across head and base, static check, TC rules check, adjudication, and publication.
