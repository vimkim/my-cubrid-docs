# Review Manifest: CUBRID/cubrid#8849 (CBRD-28268) — Attempt 4

- **Repository:** `CUBRID/cubrid`
- **PR:** `#8849` — `[CBRD-28268] Check OOS threshold before createdb -r removes the old DB`
- **PR URL:** https://github.com/CUBRID/cubrid/pull/8849
- **Ticket:** `CBRD-28268` (https://jira.cubrid.org/browse/CBRD-28268)
- **Request:** Self-review gate (`cubrid-code-review`, attempt 4) at pinned head `cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e`.
- **Prior Attempts:**
  - Attempt 1 (`fbfea07d6c00227fa1d9d78ddbf675567862e697`): https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-fbfea07/report.md (`changes-required`, `F-01` P2)
  - Attempt 2 (`4d404dfcdfcb5c23f53857d1ce69ccf23317ce40`): https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-4d404dfcdf/report.md (`changes-required`, `F-01` resolved, `F-02` P2 regression in `copydb -r`)
  - Attempt 3 (`2bf8410e4f926b71293fc3af9af70ceccf0a95a3`): https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28268/code-review-pr8849-2bf8410e4f/report.md (`changes-required`, `F-01`/`F-02` resolved, `F-03` P2 cross-page-size `createdb -r` `sysprm` reload ordering defect)
- **Comparison Mode:** Merge-base to head (`git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e`) + incremental delta (`git diff 2bf8410e4f926b71293fc3af9af70ceccf0a95a3 cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e`)
- **Base / Merge-base SHA (`origin/develop`):** `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
- **Prior Head SHA (Attempt 3):** `2bf8410e4f926b71293fc3af9af70ceccf0a95a3`
- **Head SHA (Attempt 4):** `cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e`
- **Patch Hashes (`sha256`):**
  - `diff.patch`: `43ec5a5e158c168fb4be7ca7878d5a6f6ffef1982efdd4499bd4e56116ed5cb5`
  - `delta.patch`: `867c913ae612bbcd6aeae2a71da3852df2354bc8fbd5b5e6272e6e03dc78517c`
- **Snapshot Time:** `2026-11-30T23:17:37+09:00` (`Asia/Seoul`)
- **Incremental Delta (`2bf8410e4f..cedfa7b46f`, 2 files, `+57/-8`):**
  - `src/transaction/boot_sr.c` (`+37/-4`)
  - `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` (`+20/-4`)

## Budget and Resource Allocation
- **Budget Mode:** `bounded` (default; no hard cap enforced by harness; overshoot possible; token telemetry unavailable).
- **Total Envelope:** 2 focused specialist delta reviewers (`systems-boot` on `pro`, `storage-oos-recovery` on `inherit`) + coordinator incremental `debug_gcc` build/install, `cubrid-static-check`, `codestyle.sh`, `test_oos_trigger_threshold.sh` (all 4 modes), coordinator replay probes (`F-03` 4K->16K & 16K->4K, `F-01`, `F-02`, `deletedb`), adjudication, publication, and `verdict.json`.
- **Model Selection & Diversity:** In-process Gemini `research` subagents (`pro` and `inherit`); reduced cross-vendor diversity (no Claude arm) recorded as a limitation.
