# Review Handoff — CUBRID/cubrid#8868 (`CBRD-28429`)

## 1. Reason for Handoff
- Review of `CUBRID/cubrid#8868` at pinned snapshot `7249e2e4b4f41bb097d56529e5eadab95ef66cdd..2b54dce630a3395a93572742789cc599c36be2ca` finished with verdict **`changes-required`** (`Follow-up review required: yes`) due to confirmed `P2` finding **`[QEB-1]`** and pending `gha-ci: test_shell`.

## 2. Pinned Identity & Document Paths
- **Repository / PR**: `https://github.com/CUBRID/cubrid/pull/8868` (`CUBRID/cubrid#8868`)
- **Comparison**: `git diff 7249e2e4b4f41bb097d56529e5eadab95ef66cdd 2b54dce630a3395a93572742789cc599c36be2ca`
- **Base SHA**: `7249e2e4b4f41bb097d56529e5eadab95ef66cdd`
- **Head SHA**: `2b54dce630a3395a93572742789cc599c36be2ca`
- **Review documents**:
  - [report.md](report.md)
  - [coverage.md](coverage.md)
  - [manifest.md](manifest.md)

## 3. Unresolved Items Requiring Follow-Up
1. **`[QEB-1]` (`P2`, Confirmed)**: `T_INDEX_CARDINALITY` on `page_is_copy` acquires `SCH_S_LOCK` (`catalog_get_cardinality_by_name`, `src/storage/system_catalog.c:5670`) on chunk rows past `LIMIT` / `ROWNUM` / `EXISTS`.
   - **Next check after author fix**: Re-pin the updated PR head, inspect delta changes in `expr_compile.c` / `expr_batch.c` / `query_executor.c`, rebuild `debug` (`UNIT_TESTS=OFF`) + `release`, re-run the two-session `SCH_M_LOCK` contention probe from [report.md](report.md#qeb-1-p2-speculative-batch-filter-evaluation-of-index_cardinality-on-page_is_copy-acquires-sch_s_lock-and-blocks-on-rows-past-limit--rownum--exists) (expect `0` `SCH_S_LOCK` on `dba.t2_qeb1` and immediate return), and verify non-`LIMIT` `INDEX_CARDINALITY` aggregates still run as intended if scoped.
2. **Pending CI**: Recheck `gh pr checks 8868 -R CUBRID/cubrid` for `gha-ci: test_shell`.

## 4. Resumable Request
Resume with `cubrid-code-review` against [manifest.md](manifest.md) to revalidate `[QEB-1]` on the updated PR head and inspect any new delta hunks beyond `2b54dce630a3395a93572742789cc599c36be2ca`.
