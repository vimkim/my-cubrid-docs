# PR Review Manifest — CUBRID/cubrid#8868

- **Repository**: `CUBRID/cubrid`
- **PR**: `https://github.com/CUBRID/cubrid/pull/8868` — `[CBRD-28429] Let the page batch's aggregate, projection and hash GROUP BY read a cached scan's page copy`
- **Linked TC PR**: `https://github.com/CUBRID/cubrid-testcases/pull/4613` (`tc/pr-8868` @ `39781b2dab3732c28626f5b5bcdc1b473f20cdf1`)
- **Comparison mode**: PR merge-base vs head (`git diff 7249e2e4b4f41bb097d56529e5eadab95ef66cdd 2b54dce630a3395a93572742789cc599c36be2ca`)
- **Base SHA (`develop`)**: `7249e2e4b4f41bb097d56529e5eadab95ef66cdd`
- **Merge-base SHA**: `7249e2e4b4f41bb097d56529e5eadab95ef66cdd`
- **Head SHA**: `2b54dce630a3395a93572742789cc599c36be2ca`
- **Snapshot time**: `2026-12-02T19:02:00+09:00` (remote recheck `2026-12-02T20:54:52+09:00`: unchanged)
- **Budget mode**: Bounded (default). No hard spending cap was enforced by the harness; overshoot was possible.
  - **Envelope**: 5 specialist reviewers + coordinator verification/replay reserve.
  - **Telemetry**: Per-agent usage telemetry unavailable (`unknown`).
- **Planned & executed specialist seats**:
  1. `heap-copy-lifecycle` (`pro` / `gemini-4-neon-high`)
  2. `heap-concurrency-vacuum` (`pro` / `gemini-4-neon-high`)
  3. `heap-scan-contract` (`pro` / `gemini-4-neon-high`)
  4. `query-expr-boundary` (`pro` / `gemini-4-neon-high`)
  5. `build-repro-tc-ci` (`inherit` / `gemini-4-neon-high`)
- **Shared challenges**:
  - **Challenge A** (`heap-copy-lifecycle` + `heap-concurrency-vacuum`): Page unfix after chunk 1 (`heap_page_collect_let_go`), multi-chunk reads, `S_DOESNT_FIT` / `EXPR_BATCH_FALLBACK`, `scan_batch_next_page` re-fix, parallel workers, and concurrent DML/vacuum safety.
  - **Challenge B** (`heap-scan-contract` + `query-expr-boundary`): `batch->page_watcher == NULL` on a cached scan and expression/consumer safety (overwrite `local_cache_handle`, early termination `LIMIT`/`ROWNUM`/`EXISTS`, error state, `SCAN_BATCH_KEEP` re-open).
