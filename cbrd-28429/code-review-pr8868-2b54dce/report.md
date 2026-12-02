# Code Review Report — CUBRID/cubrid#8868 (`CBRD-28429`)

## 1. Review Goal & Executive Summary

This review evaluates [CUBRID/cubrid#8868](https://github.com/CUBRID/cubrid/pull/8868) (`[CBRD-28429] Let the page batch's aggregate, projection and hash GROUP BY read a cached scan's page copy`) from the **Dev2 `heap` owner perspective**, covering `src/storage/heap_file.{h,c}`, the `scan_manager` / `px_scan` page-copy contract, and the `expr_batch` / `expr_compile` / `query_executor` boundary.

- **Review Date**: 2026-12-02 (Asia/Seoul)
- **Pinned Snapshot**:
  - Repository: [CUBRID/cubrid](https://github.com/CUBRID/cubrid) ([PR #8868](https://github.com/CUBRID/cubrid/pull/8868), `OPEN`, targeting `develop`)
  - Base / Merge-base (`develop`): [`7249e2e4b4f41bb097d56529e5eadab95ef66cdd`](https://github.com/CUBRID/cubrid/commit/7249e2e4b4f41bb097d56529e5eadab95ef66cdd)
  - Head: [`2b54dce630a3395a93572742789cc599c36be2ca`](https://github.com/CUBRID/cubrid/commit/2b54dce630a3395a93572742789cc599c36be2ca)
  - Linked TC PR: [CUBRID/cubrid-testcases#4613](https://github.com/CUBRID/cubrid-testcases/pull/4613) (`tc/pr-8868` @ [`39781b2dab3732c28626f5b5bcdc1b473f20cdf1`](https://github.com/CUBRID/cubrid-testcases/commit/39781b2dab3732c28626f5b5bcdc1b473f20cdf1))
  - Comparison command: `git diff 7249e2e4b4f41bb097d56529e5eadab95ef66cdd 2b54dce630a3395a93572742789cc599c36be2ca` (10 files, `+202 / -81`)
  - Remote recheck (`2026-12-02T20:54 KST`): Base and head SHAs unchanged.

### Verdict & Follow-up
- **Verdict**: `changes-required`
- **Follow-up review required**: `yes` — **`[QEB-1]` (`P2`)** is a coordinator-reproduced regression in the upper query/expression filter layer (`query_executor.c` / `expr_batch.c` / `expr_compile.c`) that requires a fix and revalidation before merge; additionally `gha-ci: test_shell` was still running at publication time.
- **Heap / Storage Layer (Dev2 Ownership) Assessment**: **Clean (`0` defects in `src/storage/heap_file.{h,c}` and the heap-copy/vacuum/latch-release protocol)**.
  - Releasing `scan_cache->page_watcher` in [`heap_page_collect_let_go()`](https://github.com/CUBRID/cubrid/blob/2b54dce630a3395a93572742789cc599c36be2ca/src/storage/heap_file.c#L8745-L8752) only when `n_rows > 0` guarantees at least one snapshot-visible `REC_HOME` record remains on the page, preventing concurrent vacuum from deallocating the page before `scan_batch_next_page()`, `scan_batch_iter_next()`, or `px_scan_task` re-fixes it.
  - Multi-chunk reading from `local_cache_handle`, `HEAP_SCAN_IS_LOCAL_CACHE_READ` OOM `COPY`-mode degradation, mid-page exception handoffs (`REC_RELOCATION`, `OOS`, `MVCC prev_version_lsa`), `PARALLEL(4)` execution, and concurrent DML under `READ COMMITTED` and `REPEATABLE READ` all passed both Level 3 static verification and Level 4–5 live `debug` probes with zero assertion failures or latch leaks.

---

## 2. Confirmed Findings

### `[QEB-1]` [P2] Speculative batch filter evaluation of `INDEX_CARDINALITY()` on `page_is_copy` acquires `SCH_S_LOCK` and blocks on rows past `LIMIT` / `ROWNUM` / `EXISTS`

- **Pinned Location & Symbols**:
  - [`src/query/query_executor.c:17091-17103`](https://github.com/CUBRID/cubrid/blob/2b54dce630a3395a93572742789cc599c36be2ca/src/query/query_executor.c#L17091-L17103) (`qexec_batch_filter_eligible`)
  - [`src/query/expr_batch.c:2247-2255`](https://github.com/CUBRID/cubrid/blob/2b54dce630a3395a93572742789cc599c36be2ca/src/query/expr_batch.c#L2247-L2255) (`eb_build_filter`)
  - [`src/query/expr_compile.c:3999, 4265-4273`](https://github.com/CUBRID/cubrid/blob/2b54dce630a3395a93572742789cc599c36be2ca/src/query/expr_compile.c#L3999) (`expr_regu_runs`, `expr_scan_pred_kid_runs_linked_query`)
  - Locking callee: [`src/storage/system_catalog.c:5670`](https://github.com/CUBRID/cubrid/blob/2b54dce630a3395a93572742789cc599c36be2ca/src/storage/system_catalog.c#L5670) (`catalog_get_cardinality_by_name` -> `lock_object(thread_p, &class_oid, oid_Root_class_oid, SCH_S_LOCK, LK_UNCOND_LOCK)`)
- **Reachable Preconditions**:
  - Any sequential heap `SELECT` with `XASL_NO_FIXED_SCAN` (triggered by `INDEX_CARDINALITY(...)` in `WHERE`), an early-termination boundary (`LIMIT 1`, `ROWNUM <= 1`, or `EXISTS`), and a predicate shape (e.g., `OR` short-circuit or later chunk rows) where row 1 satisfies the predicate without evaluating `INDEX_CARDINALITY`, while a later row on the chunk evaluates `INDEX_CARDINALITY` referencing another table `t2`.
- **Violated Invariant**:
  - Speculative chunk-ahead evaluation of `eb_filter` on `page_is_copy` must not acquire persistent transaction locks or block/hang on rows that the row path never reaches due to `LIMIT` / `ROWNUM` / `EXISTS`.
- **How PR #8868 Introduces It**:
  - `qexec_batch_filter_eligible()` newly allows `XASL_NO_FIXED_SCAN` blocks onto `scan_batch_open_filter()` when `HEAP_SCAN_IS_LOCAL_CACHE_READ` is true, and commit `c18bdd3fd7` split `EXPR_RUNS_LINKED_QUERY` (`expr_compile.c:3999`) to exclude `expr_arith_reads_storage()` (`T_INDEX_CARDINALITY`, `T_ESTIMATED_*`). Unlike lock-free `T_ESTIMATED_*` and `F_CLASS_OF`, `T_INDEX_CARDINALITY` acquires a persistent `SCH_S_LOCK` on the target class (`system_catalog.c:5670`) for every evaluated row in the chunk before returning row 1 to `LIMIT` / `ROWNUM` / `EXISTS`.
- **Coordinator Head-vs-Base Replay Evidence (Level 5 — Reproduced)**:

  **Setup (`debug_gcc_nounit` build)**:
  ```sql
  CREATE TABLE t_qeb1 (id INT, target VARCHAR(32));
  CREATE TABLE t1_qeb1 (a INT);
  CREATE INDEX idx ON t1_qeb1(a);
  CREATE TABLE t2_qeb1 (a INT);
  CREATE INDEX idx ON t2_qeb1(a);
  INSERT INTO t1_qeb1 VALUES (1), (2);
  INSERT INTO t2_qeb1 VALUES (1), (2), (3);
  INSERT INTO t_qeb1 VALUES (1, 'dba.t1_qeb1'), (2, 'dba.t2_qeb1');
  UPDATE STATISTICS ON ALL CLASSES;
  COMMIT;
  ```

  **Queries tested (`;autocommit off`)**:
  ```sql
  SELECT id FROM t_qeb1 WHERE id > 0 AND (id = 1 OR index_cardinality(target, 'idx', 0) >= 0) LIMIT 1;
  SELECT id FROM t_qeb1 WHERE id > 0 AND (id = 1 OR index_cardinality(target, 'idx', 0) >= 0) AND ROWNUM <= 1;
  SELECT 1 FROM dual WHERE EXISTS (SELECT 1 FROM t_qeb1 WHERE id > 0 AND (id = 1 OR index_cardinality(target, 'idx', 0) >= 0));
  ```

  - **PR Base (`7249e2e4b4f41bb097d56529e5eadab95ef66cdd`)**:
    - **No contention**: `readrows: 1, rows: 1`; `cubrid lockdb` shows **zero** `SCH_S_LOCK` on `dba.t2_qeb1`.
    - **Contention** (Session 2 holds uncommitted `ALTER TABLE t2_qeb1 ADD COLUMN col_blk_base INT;` -> `SCH_M_LOCK` on `dba.t2_qeb1`): both column-dependent and literal `'t2_qeb1'` `LIMIT 1` queries return `1` immediately in **`0.03s` total** (`0.001513 sec` + `0.000402 sec`).
  - **PR Head (`2b54dce630a3395a93572742789cc599c36be2ca`)**:
    - **No contention**: `LIMIT 1`, `ROWNUM <= 1`, and `EXISTS` all execute `(batch pages: 1 (row path: 0))` with `readrows: 2, rows: 2`, evaluating `T_INDEX_CARDINALITY` on row 2; `cubrid lockdb` shows `Tran_index = 1, Granted_mode = SCH_S_LOCK, Count = 3` retained on `dba.t2_qeb1` after `LIMIT 1` completes.
    - **Contention** (Session 2 holds `ALTER TABLE t2_qeb1 ADD COLUMN col_blk INT;` for ~3s; Session 1 runs with default `lock_timeout = -1`):
      ```text
      Object type: Class = dba.t2_qeb1.
      Total mode of holders = SCH_M_LOCK, Total mode of waiters = SCH_S_LOCK.
          Tran_index =   1, Granted_mode = SCH_M_LOCK, Count =   6, Nsubgranules =  0
          Tran_index =   2, Blocked_mode = SCH_S_LOCK
                        Wait_for_secs = -1.00
      ```
      Session 1 blocks for the entire duration of Session 2's transaction (**`3.024240 sec`** vs `0.001513 sec` on base). With `lock_timeout=2`, Session 1 stalls `1.10s` before `eb_fallback` clears the error and falls back to row mode (`readrows: 1, rows: 1`).
- **User Impact & Suggested Fix Direction**:
  - **Impact**: `SELECT ... WHERE ... INDEX_CARDINALITY(...) ... LIMIT / ROWNUM / EXISTS` can spuriously hang behind concurrent DDL (`SCH_M_LOCK`), hit lock timeouts, or hold `SCH_S_LOCK` until commit on tables referenced only by unreached rows.
  - **Fix direction**: Do not evaluate `T_INDEX_CARDINALITY` speculatively on rows past early termination. Specifically: disallow `T_INDEX_CARDINALITY` in `EXPR_RUNS_LINKED_QUERY` (`src/query/expr_compile.c:3999`) when used by `scan_batch_open_filter()` (or any block with `instnum_val != NULL || instnum_pred != NULL` / `EXISTS`), while keeping lock-free `T_ESTIMATED_*` and `F_CLASS_OF` exempted and optionally allowing `T_INDEX_CARDINALITY` in non-early-stop `qexec_batch_scan()` blocks (`qexec_batch_eligible()` already excludes `instnum_val` and `instnum_pred`).

---

## 3. Safety Facts & Effects Outside the Diff

1. **Heap Latch Release & Vacuum Non-Deallocation ([`src/storage/heap_file.c:8745-8752`](https://github.com/CUBRID/cubrid/blob/2b54dce630a3395a93572742789cc599c36be2ca/src/storage/heap_file.c#L8745-L8752)) — Cleared (Level 3 + Level 4)**:
   - `heap_page_collect_let_go()` unfixes `scan_cache->page_watcher` *only* when `from_copy && n_rows > 0`. Any SQL scan reaching `heap_page_collect_visible()` holds an active MVCC snapshot (`scan_start_scan` errors if `NULL`; `scan_batch_open_internal` rejects `mvcc_disabled_class`), registering `m_transaction_lowest_visible_mvccids[tran_index]` (`mvcc_table.cpp:275-308`, preserved even across `READ COMMITTED` snapshot rebuilds). Because `n_rows > 0` proves at least one snapshot-visible `REC_HOME` record resides on the page, `mvcc_satisfies_vacuum()` cannot remove it, `spage_number_of_records >= 2`, and `heap_remove_page_on_vacuum()` / `heap_bsmap_free_orphan_internal()` cannot deallocate the page before `scan_batch_next_page()` (`OLD_PAGE_PREVENT_DEALLOC`), `scan_batch_iter_next()`, or `px_scan_task` re-fixes it. Confirmed under concurrent DML (`READ COMMITTED` + `REPEATABLE READ`) and MVCC prev-version fallback probes.
2. **Multi-Chunk `local_cache_handle` Copy Isolation & Exception Fallback ([`src/storage/heap_file.c:8839-9038`](https://github.com/CUBRID/cubrid/blob/2b54dce630a3395a93572742789cc599c36be2ca/src/storage/heap_file.c#L8839-L9038), [`src/query/scan_manager.c:10546-10602`](https://github.com/CUBRID/cubrid/blob/2b54dce630a3395a93572742789cc599c36be2ca/src/query/scan_manager.c#L10546-L10602)) — Cleared (Level 3 + Level 4)**:
   - Chunk 1 (`*slot == 0`) always copies live `vpid` into `local_cache_handle` and sets `local_cache_vpid = *vpid` (even before `S_DOESNT_FIT` `unknown_repid` retry loops). Chunk 2+ (`*slot > 0`) reads exclusively from `local_cache_handle`. `REC_RELOCATION`, `REC_BIGONE`, `TOO_NEW` with `prev_version_lsa`, and `unknown_repid` stop before the exception slot (`S_DOESNT_FIT`), and `OOS` stubs fall back in `eb_prep_chunk` (`expr_batch.c:4310`), handing off to the row path under live page latch without reordering or duplicating rows.
3. **`batch->page_watcher == NULL` & `SCAN_BATCH_KEEP` ([`src/query/expr_batch.h:95`](https://github.com/CUBRID/cubrid/blob/2b54dce630a3395a93572742789cc599c36be2ca/src/query/expr_batch.h#L95), [`src/query/scan_manager.c:9777, 9852, 9906, 9934`](https://github.com/CUBRID/cubrid/blob/2b54dce630a3395a93572742789cc599c36be2ca/src/query/scan_manager.c#L9777)) — Cleared (Level 3 + Level 4)**:
   - Every reader of `batch->page_watcher` (`expr_batch.c:5657`) is NULL-guarded. OOM `COPY`-mode fallback (`local_cache_handle == NULL`) disables `HEAP_SCAN_IS_LOCAL_CACHE_READ`, causing `scan_batch_open_internal` (`9723`) and `qexec_batch_filter_eligible` (`17097`) to decline cleanly, and `keep->page_is_copy` prevents cross-mode plan reuse.
4. **Merge `2b54dce630` & Precomputed Uncorrelated Scalar Subquery Constant Leaves ([`src/query/expr_compile.c:3886-4008, 4485-4496`](https://github.com/CUBRID/cubrid/blob/2b54dce630a3395a93572742789cc599c36be2ca/src/query/expr_compile.c#L4485-L4496), [`src/query/expr_batch.c:4146-4149`](https://github.com/CUBRID/cubrid/blob/2b54dce630a3395a93572742789cc599c36be2ca/src/query/expr_batch.c#L4146-L4149)) — Cleared (Level 3 + Level 4)**:
   - Merge `2b54dce630` preserves all `develop` (`2c48c513d8`) `EXPR_RUNS_WHAT` / `expr_block_runs_before_scans` changes alongside `EXPR_RUNS_LINKED_QUERY`. Re-opened precomputed scalar subqueries (`NULL`, `NUMERIC` precision/scale variations, string/collation) and `px_scan` worker cloning (`px_scan_task.cpp:133-190`) passed both code audit and live probes.
5. **`c18bdd3fd7` Linked-Query Early Termination (`LIMIT`/`ROWNUM`/`EXISTS`) — Cleared (Level 4)**:
   - `EXPR_RUNS_LINKED_QUERY` (`expr_compile.c:4265`) rejects `regu->xasl != NULL`, `TYPE_LIST_ID` (`xasl == NULL`), and `TYPE_SP` on `page_is_copy` (live `LIMIT 1` / `ROWNUM <= 3` / `EXISTS` probes passed without crash or error leakage).

---

## 4. Coverage & Verification Summary

See [coverage.md](coverage.md) for the complete per-file table and Shared Challenges A & B.

### Executed Checks
| Check | Revision / Preset | Outcome |
|---|---|---|
| `release_gcc` build (`-Werror` with preset overrides) | `2b54dce630` / `release_gcc` | **PASS** (`rc=0`, `[1691/1691]`, 0 PR-file warnings) |
| `debug_gcc_nounit` build (asserts ON, matches CI debug) | `2b54dce630` & `7249e2e4b4` / `debug_gcc_nounit` | **PASS** (`rc=0`, `[1691/1691]`, 0 PR-file warnings) |
| `debug_gcc` build (`UNIT_TEST_OOS=ON`) | `2b54dce630` / `debug_gcc` | **FAIL (pre-existing `develop`)** at `unit_tests/oos/test_oos_real_vacuum_server.cpp:{1048,1096,1431}` (`heap_alloc_new_pages` args mismatch; 0 PR errors) |
| `cubrid-static-check` (`debug_gcc_nounit/compile_commands.json`) | `7249e2e4b4..2b54dce630` | **0 new** cppcheck/clang-tidy/CPD; **2 lizard CCN+6** flags (`heap_page_collect_visible` 64->70, `expr_scan_pred_node_raw_info` 48->54) |
| Native `cubrid-testkit` SQL (`cbrd_28429`, `cbrd_27567`) | `2b54dce630` + TC PR `#4613` (`39781b2dab`) / `debug_gcc_nounit` | **PASS** (`total=1, success=1, fail=0` each) |
| Heap adversarial probes (multi-chunk, incompressible `REC_RELOCATION` (`at records off the page: 518`), OOS (`last: a record with out-of-row values`), MVCC prev-version (`at records off the page: 46`), `PARALLEL(4)` on >500 pages, 4-reader + 1-writer concurrent DML, `c18bdd3fd`, re-opened scalar leaves) | `2b54dce630` / `debug_gcc_nounit` | **PASS** (exact baseline parity, 0 assertions/errors) |
| Coordinator `[QEB-1]` replay (Head vs Base) | `2b54dce630` vs `7249e2e4b4` / `debug_gcc_nounit` | **CONFIRMED `P2` regression** (Head holds `SCH_S_LOCK` & blocks 3.02s; Base returns in 0.03s w/o `SCH_S_LOCK`) |
| Coordinator `[HCV-01]` replay (Head vs Base) | `2b54dce630` vs `7249e2e4b4` / `debug_gcc_nounit` | **PRE-EXISTING on base** (`sum(b)=1599` on both `7249e2e4b4` and `2b54dce630`) |
| GitHub Actions (`gha-ci`) as of `2026-12-02T20:54 KST` | `2b54dce630` | `build (debug)`, `build (release)`, `test_medium`, `test_sql`, `test_sql_by_cci`, style/cppcheck **PASS**; `test_shell` **pending**; `Check TC PRs` **fail** (expected pre-TC-merge) |

### Skipped / Pending Checks
- `ctest` skipped (`UNIT_TESTS=OFF` in `release_gcc` and `debug_gcc_nounit`; `UNIT_TEST_OOS=ON` broken at `develop` base).
- `gha-ci: test_shell` still running at publication time.

---

## 5. Unverified Risks, Minor Notes & Dropped / Pre-existing Items

1. **Minor / Non-blocking PR Notes**:
   - **`[HCV-01-delta]` (`P3` / Unverified edge detail)**: Under `TRAN_READ_COMMITTED` when `TYPE_SP` in `outptr_list` invalidates the snapshot mid-scan (`S1 -> S2`), reading `C1` on Page 1 is pre-existing (`CBRD-27041`, confirmed on `7249e2e4b4`). Uniquely in this PR, `qexec_batch_scan_chain()` (`src/query/query_executor.c:18254-18281`) omits `VPID_SET_NULL(&local_cache_vpid)` on `S_DOESNT_FIT` / `EXPR_BATCH_FALLBACK` (unlike `scan_batch_iter_next()` and `px_scan_task.cpp`). Under a fixed snapshot this is harmless and avoids an extra re-copy; under `S1 -> S2` + Page-1 fallback it would mix `C1` `REC_HOME` rows with live `P` exception rows.
   - **`[HCV-02]` (`P3` / Defense-in-depth)**: On fallback after `heap_page_collect_let_go()`, `scan_batch_iter_next()` (`scan_manager.c:10591`) re-fixes `batch_vpid` with `OLD_PAGE_PREVENT_DEALLOC`, whereas `px_scan_task.cpp:1011` clears `local_cache_vpid` and lets `heap_next_1page()` (`heap_file.c:8496`) re-fix with `OLD_PAGE`. Safe per the `n_rows > 0` vacuum non-deallocation invariant (Level 3), but asymmetric.
   - **Code consistency (`scan_manager.c:6148`)**: Checks `read_mode != HEAP_SCAN_READ_LOCAL_CACHE` directly instead of `!HEAP_SCAN_IS_LOCAL_CACHE_READ(&hsidp->scan_cache)` (equivalent today).
   - **TC coverage gaps in `cubrid-testcases#4613`**: `cbrd_28429.sql` does not yet cover `c18bdd3fd` (`LIMIT`/`ROWNUM`/`EXISTS` + failing linked subquery), `INDEX_CARDINALITY` error/lock past `LIMIT`, MVCC previous-version / incompressible `REC_RELOCATION` / OOS fallback (`repeat('z', 4000)` LZ4-compresses inline), or `PARALLEL(4)` on `>= 256` pages without `test_mode`. (Not counted as defects.)
2. **Pre-existing Defects (Separate from PR #8868)**:
   - **`[HCV-03]` (`src/query/query_executor.c:16745`)**: `qexec_init_next_partition()` passes `spec->s_id.cached_scan` (`false` after `S_PARALLEL_HEAP_SCAN` Partition 0) instead of `spec->cached_scan` (`true`) when a non-first partition falls back to serial `S_HEAP_SCAN`.
   - **`[DEV-OOS-UT]` (`unit_tests/oos/test_oos_real_vacuum_server.cpp`)**: `heap_alloc_new_pages` signature mismatch on `develop` `7249e2e4b4`.
3. **Dropped / Rejected Candidates**:
   - **Dropped by `heap-copy-lifecycle`**: `0` raised (5 hypotheses cleared at source level).
   - **Dropped by `heap-scan-contract`**: `0` raised (4 hypotheses cleared at source level).
   - **Reclassified from `heap-concurrency-vacuum`**: `[HCV-01]` core `READ COMMITTED` + `TYPE_SP` stale `C1` vs `S2` (reclassified as pre-existing after coordinator base replay); `[HCV-02]` (`OLD_PAGE` re-fix) downgraded from candidate bug to non-blocking `P3` asymmetry note.

---

## 6. Budget Accounting

- **Budget Mode**: Bounded (default). No hard spending cap was enforced by the harness; overshoot was possible.
- **Agent Allocation**: 5 specialist reviewers (`heap-copy-lifecycle`, `heap-concurrency-vacuum`, `heap-scan-contract`, `query-expr-boundary` on `pro`/`gemini-4-neon-high`; `build-repro-tc-ci` on `inherit`) + Coordinator (planning & Head-vs-Base verification replays). Zero retries, zero nested subagents.
- **Usage Telemetry**: Per-agent token/quota telemetry is unavailable (`unknown`); all 5 reviewer assignments and coordinator replays completed cleanly within their assigned finite slices.
