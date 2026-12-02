# Code Review Delta Report — CUBRID/cubrid#8868 (`CBRD-28429`)

## 1. Review Goal & Executive Summary

This delta review re-verifies [CUBRID/cubrid#8868](https://github.com/CUBRID/cubrid/pull/8868) (`[CBRD-28429] Let the page batch's aggregate, projection and hash GROUP BY read a cached scan's page copy`) at its updated head after the `[QEB-1]` fix commit and `develop` merge, completing the Dev2 `heap`-owner review and follow-up validation from the [prior review report](../code-review-pr8868-2b54dce/report.md).

- **Review Date**: 2026-12-02 (Asia/Seoul)
- **Pinned Snapshot**:
  - Repository: [CUBRID/cubrid](https://github.com/CUBRID/cubrid) ([PR #8868](https://github.com/CUBRID/cubrid/pull/8868), `OPEN`, targeting `develop`)
  - Base / Merge-base (`develop`): [`fc874e82ad819596628c9503d260dfd7b7b0756a`](https://github.com/CUBRID/cubrid/commit/fc874e82ad819596628c9503d260dfd7b7b0756a)
  - Head: [`bcb153670b898425a66e42205f089f94ed426cad`](https://github.com/CUBRID/cubrid/commit/bcb153670b898425a66e42205f089f94ed426cad)
  - Delta since prior reviewed head (`2b54dce630`):
    - Fix commit: [`74ef49ad0cc5a3e425aa6e244ffd39317176472f`](https://github.com/CUBRID/cubrid/commit/74ef49ad0cc5a3e425aa6e244ffd39317176472f) (`[CBRD-28429] Decline INDEX_CARDINALITY on a page copy too, which locks the class it reads for rows the row path may not reach`)
    - Merge commit: `bcb153670b898425a66e42205f089f94ed426cad` (clean merge of `develop` `fc874e82ad819596628c9503d260dfd7b7b0756a`)
  - Linked TC PR: [CUBRID/cubrid-testcases#4613](https://github.com/CUBRID/cubrid-testcases/pull/4613) (`tc/pr-8868` @ [`39781b2dab3732c28626f5b5bcdc1b473f20cdf1`](https://github.com/CUBRID/cubrid-testcases/commit/39781b2dab3732c28626f5b5bcdc1b473f20cdf1))
  - Comparison command: `git diff fc874e82ad819596628c9503d260dfd7b7b0756a bcb153670b898425a66e42205f089f94ed426cad` (10 files, `+216 / -81`)

### Verdict & Follow-up
- **Verdict**: `no-confirmed-findings` (confirmed findings: `0`)
- **Follow-up review required**: `no`
- **Resolution Summary**:
  - **`[QEB-1]` Resolved**: Commit `74ef49ad0` declines `T_INDEX_CARDINALITY` on `page_is_copy` (`EXPR_RUNS_LINKED_QUERY`), eliminating speculative `SCH_S_LOCK` acquisition and DDL lock blocking on rows past `LIMIT` / `ROWNUM` / `EXISTS`, while keeping lock-free `ESTIMATED_TABLE_ROWS` batched.
  - **Heap / Storage Layer (`src/storage/heap_file.{h,c}`)**: Unchanged since `2b54dce630`; all 4 intermediate `develop` commits touching the PR file set (`7249e2e4b4..fc874e82ad`) are in query-layer files and are completely orthogonal to this PR.
  - **Approval Scope Note**: Formal code-review approval covers code inspection and local verification at `fc874e82ad..bcb153670b` only; CI completion (`test_shell`, `test_sql`, `test_sql_by_cci`) and TC Merge Gate (`Check TC PRs`) remain separate pre-merge checks.

---

## 2. Delta Analysis & `[QEB-1]` Resolution Verification

### 2.1 Code Changes in `74ef49ad0`
- [`src/query/expr_compile.c:3955-3959`](https://github.com/CUBRID/cubrid/blob/bcb153670b898425a66e42205f089f94ed426cad/src/query/expr_compile.c#L3955-L3959): Added `expr_arith_takes_lock(OPERATOR_TYPE opcode)` returning `opcode == T_INDEX_CARDINALITY`.
- [`src/query/expr_compile.c:4012`](https://github.com/CUBRID/cubrid/blob/bcb153670b898425a66e42205f089f94ed426cad/src/query/expr_compile.c#L4012): Included `|| (what->kind == EXPR_RUNS_LINKED_QUERY && expr_arith_takes_lock (arith->opcode))` inside `expr_regu_runs()`, ensuring `T_INDEX_CARDINALITY` is rejected by `EXPR_RUNS_LINKED_QUERY` while lock-free `T_ESTIMATED_*` and `F_CLASS_OF` remain allowed on cached page copies.
- [`src/query/expr_batch.c:2255`](https://github.com/CUBRID/cubrid/blob/bcb153670b898425a66e42205f089f94ed426cad/src/query/expr_batch.c#L2255): Updated the `eb_build_filter()` decline reason to `"a filter term runs a subquery or takes a lock on rows the row path may not reach"`.
- Merge note: Because `qexec_batch_scan()` (`eb_build_scan()`) and `eb_build_filter()` both check `EXPR_RUNS_LINKED_QUERY`, a `WHERE ... INDEX_CARDINALITY(...)` filter term also declines chunk batching even without `LIMIT`, falling back safely to row-mode evaluation with identical query results (`cbrd_28429.sql` passes).

### 2.2 `develop` Delta Interference Check (`7249e2e4b4..fc874e82ad`)
Checked `git log --oneline 7249e2e4b4..fc874e82ad` across all 10 PR-touched files:
1. `f08c159c31` (`[CBRD-28552]`) — index skip scan key-range memory release (`scan_manager.c`)
2. `d03407be7f` (`[CBRD-28555]`) — per-row partition pruning context cleanup (`query_executor.c`, `scan_manager.c`)
3. `46be2767f2` (`[CBRD-27351]`) — shared view materialization (`query_executor.c`)
4. `9ed79ff45c` (`[CBRD-28268]`) — OOS threshold check in `createdb -r`

All 4 commits are orthogonal to PR #8868's page-copy batch paths, and merge `bcb153670b` resolved cleanly with zero conflict markers or semantic regressions. `src/storage/heap_file.{h,c}` had zero `develop` churn and zero diff between `2b54dce630` and `bcb153670b`.

### 2.3 Live `[QEB-1]` + `ESTIMATED_TABLE_ROWS` Re-Verification (`debug_gcc_nounit` on `bcb153670b`)
Re-ran the exact reproduction harness from the prior review against the newly built `debug_gcc_nounit` binaries (`;autocommit off`):
- **Early-stop `INDEX_CARDINALITY` (`LIMIT 1`, `ROWNUM <= 1`, `EXISTS`) & literal `'dba.t2_qeb1'`**:
  - Every query printed `readrows: 1, rows: 1` and declined batching with `(batch: no (a filter term runs a subquery or takes a lock on rows the row path may not reach))`.
  - `cubrid lockdb` during the open Session 1 transaction showed only `IS_LOCK` on `dba.t_qeb1` and **zero** `SCH_S_LOCK` on `dba.t2_qeb1`.
- **`SCH_M_LOCK` DDL Contention**:
  - Session 2 held an uncommitted `ALTER TABLE t2_qeb1 ADD COLUMN col_blk_fix INT;` (`SCH_M_LOCK` on `dba.t2_qeb1`).
  - Session 1 executed both column-dependent and literal `'dba.t2_qeb1'` `LIMIT 1` queries while Session 2 still held `SCH_M_LOCK` and completed in **`0.028s` wall time** (`0.001400 sec` + `0.000396 sec`, no blocking vs `3.024240 sec` on `2b54dce630`).
- **Lock-free `ESTIMATED_TABLE_ROWS` control**:
  - `SELECT count(*) FROM t_qeb1 WHERE id > 0 AND estimated_table_rows('dba.t1_qeb1') >= 0;` returned `2` with `SCAN (table: dba.t_qeb1), (heap time: 0, fetch: 4, ioread: 0, readrows: 2, rows: 2) (batch pages: 1 (row path: 0))`.

---

## 3. Coverage & Verification Summary (`bcb153670b`)

See [coverage.md](coverage.md) for the updated delta coverage table and [the prior report](../code-review-pr8868-2b54dce/report.md) for full `src/storage/heap_file.{h,c}`, vacuum, and adversarial replay proofs.

### Executed Checks
| Check | Revision / Preset | Outcome |
|---|---|---|
| `debug_gcc_nounit` build & install (asserts ON) | `bcb153670b` / `debug_gcc_nounit` | **PASS** (`rc=0`, 0 warnings in PR-touched files) |
| `release_gcc` build | `bcb153670b` / `release_gcc` | **PASS** (`rc=0`, 0 warnings in PR-touched files) |
| `cubrid-static-check` (`debug_gcc_nounit/compile_commands.json`) | `fc874e82ad..bcb153670b` | **0 new** cppcheck (48 s) / clang-tidy `bugprone-*` (9 s) / PMD CPD (19 s); **2 lizard flags** (`heap_page_collect_visible` CCN `64 -> 70 (+6)` length `209 -> 234`, `expr_scan_pred_node_raw_info` CCN `48 -> 54 (+6)` length `115 -> 126`) |
| Live `[QEB-1]` + `ESTIMATED_TABLE_ROWS` re-verification (`testdb2`) | `bcb153670b` / `debug_gcc_nounit` | **PASS** (`LIMIT`/`ROWNUM`/`EXISTS` read 1 row, 0 `SCH_S_LOCK`, `0.028s` under `SCH_M_LOCK`; `ESTIMATED_TABLE_ROWS` batched) |
| Native `cubrid-testkit` SQL (`cbrd_28429`, `cbrd_27567`) | `11.5.0.3204-bcb1536` (`debug_gcc_nounit`, TC PR `#4613`) | **PASS** (`cbrd_28429`: `total=1, success=1, fail=0`; `cbrd_27567`: `total=1, success=1, fail=0`) |
| GitHub Actions (`gha-ci` / `github-checks` / `TC Merge Gate`) as of `2026-12-02T22:17 KST` | `bcb153670b` | `code-style`, `cppcheck`, `license`, `memory-monitor-check`, `pr-style`, `build (debug)`, `build (release)`, `test_medium` **PASS**; `test_shell`, `test_sql`, `test_sql_by_cci` **pending**; `Re-check stale verdicts` skipped; `Check TC PRs` **fail** (expected pre-TC-merge) |

### Skipped Checks
- `ctest`: skipped in this delta run (`UNIT_TESTS=OFF` in `debug_gcc_nounit` and `release_gcc`).

---

## 4. Non-Blocking Notes (Carried Forward from Prior Review)

1. **Minor / Non-blocking PR Notes**:
   - **`[HCV-01-delta]` (`P3` / Edge consistency)**: Under `TRAN_READ_COMMITTED` when `TYPE_SP` in `outptr_list` invalidates the snapshot mid-scan (`S1 -> S2`, pre-existing `CBRD-27041`), `qexec_batch_scan_chain()` (`src/query/query_executor.c:18254-18281`) omits `VPID_SET_NULL(&local_cache_vpid)` on `S_DOESNT_FIT` / `EXPR_BATCH_FALLBACK` (unlike `scan_batch_iter_next()` and `px_scan_task.cpp`). Harmless under a fixed snapshot; if Page-1 fallback ever hits right after `S1 -> S2`, it would mix `C1` `REC_HOME` rows with live `P` exception rows.
   - **`[HCV-02]` (`P3` / Defense-in-depth)**: On fallback after `heap_page_collect_let_go()`, `scan_batch_iter_next()` (`scan_manager.c:10591`) re-fixes `batch_vpid` with `OLD_PAGE_PREVENT_DEALLOC`, whereas `px_scan_task.cpp:1011` clears `local_cache_vpid` and lets `heap_next_1page()` (`heap_file.c:8496`) re-fix with `OLD_PAGE`. Safe per the `n_rows > 0` vacuum non-deallocation invariant, though asymmetric.
   - **Code style nit (`scan_manager.c:6148`)**: Checks `read_mode != HEAP_SCAN_READ_LOCAL_CACHE` directly instead of `!HEAP_SCAN_IS_LOCAL_CACHE_READ(&hsidp->scan_cache)` (equivalent today).
   - **TC coverage gaps in `cubrid-testcases#4613`**: `cbrd_28429.sql` does not yet add explicit tests for `LIMIT`/`ROWNUM`/`EXISTS` + `INDEX_CARDINALITY` lock contention, failing linked subquery past `LIMIT`, incompressible `REC_RELOCATION` / OOS fallback, or `PARALLEL(4)` on `>= 256` pages without `test_mode`.
2. **Pre-existing Defects (Separate from PR #8868)**:
   - **`[HCV-03]` (`src/query/query_executor.c:16745`)**: `qexec_init_next_partition()` passes `spec->s_id.cached_scan` instead of `spec->cached_scan` after `S_PARALLEL_HEAP_SCAN`.
   - **`[DEV-OOS-UT]` (`unit_tests/oos/test_oos_real_vacuum_server.cpp`)**: `heap_alloc_new_pages` signature mismatch on `develop`.

---

## 5. Budget Accounting

- **Delta Scope**: Coordinator delta inspection, build/install verification, `cubrid-static-check`, live `[QEB-1]` + `ESTIMATED_TABLE_ROWS` replay, and native `cubrid-testkit` SQL verification; zero subagents spawned on this delta turn (inheriting all 5 specialist proofs from [`2b54dce630`](../code-review-pr8868-2b54dce/report.md) across unchanged heap/scan files).
- **Telemetry**: Token usage telemetry unavailable (`unknown`).
