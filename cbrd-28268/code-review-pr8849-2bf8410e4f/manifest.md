# Review Manifest: CUBRID/cubrid#8849 (CBRD-28268) — Attempt 3

- **Repository:** `CUBRID/cubrid`
- **PR:** `#8849` — `[CBRD-28268] Check OOS threshold before createdb -r removes the old DB`
- **PR URL:** https://github.com/CUBRID/cubrid/pull/8849
- **Ticket:** `CBRD-28268` (https://jira.cubrid.org/browse/CBRD-28268)
- **Request:** Self-review gate (`cubrid-code-review`, attempt 3) at pinned head `2bf8410e4f926b71293fc3af9af70ceccf0a95a3`.
- **Prior Attempts:**
  - Attempt 1 (`fbfea07d6c00227fa1d9d78ddbf675567862e697`): https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-fbfea07/report.md (`changes-required`, `F-01` P2)
  - Attempt 2 (`4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`): https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-4d404dfcdf/report.md (`changes-required`, `F-01` resolved, `F-02` P2 regression in `copydb -r`)
- **Comparison Mode:** Merge-base to head (`git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e 2bf8410e4f926b71293fc3af9af70ceccf0a95a3`) + incremental delta (`git diff 4d404dfcdfcb5c23f53857d1ce69ccf23317ce40 2bf8410e4f926b71293fc3af9af70ceccf0a95a3`)
- **Base / Merge-base SHA (`origin/develop`):** `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
- **Prior Head SHA (Attempt 2):** `4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`
- **Head SHA (Attempt 3):** `2bf8410e4f926b71293fc3af9af70ceccf0a95a3`
- **Snapshot Time:** `2026-11-30T22:45:57+09:00` (`Asia/Seoul`)
- **Incremental Delta (`4d404dfcdf..2bf8410e4f`, 3 files, `+18/-2` in engine + test additions):**
  - `src/transaction/boot_sr.c`
  - `unit_tests/oos/CMakeLists.txt`
  - `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`

## Budget and Resource Allocation
- **Budget Mode:** `bounded` (default; no hard cap enforced by harness; overshoot possible; token telemetry unavailable).
- **Total Envelope:** 2 focused specialist delta reviewers (`systems-boot` on `pro`, `storage-oos-recovery` on `inherit`) + coordinator incremental `debug_gcc` build/install, `cubrid-static-check`, `codestyle.sh`, `test_oos_trigger_threshold.sh` (all 4 modes), coordinator replay probes (`F-01`, `F-02`, `deletedb`, cross-page-size `createdb -r`), adjudication, publication, and `verdict.json`.
- **Model Selection & Diversity:** In-process Gemini `research` subagents (`pro` and `inherit`); reduced cross-vendor diversity (no Claude arm) recorded as a limitation.
