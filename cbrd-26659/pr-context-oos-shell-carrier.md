# PR Draft Context: CBRD-26659 OOS Non-HA 33 Shell TCs (CI-Carrier)

- **Ticket**: `CBRD-26659` (`Closed`, Sub-task) — https://jira.cubrid.org/browse/CBRD-26659
- **Workflow**: TC-only CI-carrier Draft Engine PR (`develop`-targeted)
- **Date**: 2026-12-15 (Asia/Seoul)

## Source and Target

### 1. CI-Carrier Draft Engine PR (`CUBRID/cubrid`)
- **Operation**: `create` (Draft PR, assigned to `vimkim`)
- **Target repository**: `CUBRID/cubrid`
- **Base branch**: `develop` (synced at `bb02efa3e015dc965b0eba4b97036189a2c15a22`)
- **Source repository / branch**: `vimkim/cubrid` (`vk`) / `CBRD-26659-oos-shell-tc` (remote branch not pushed yet)
- **`SOURCE_COMMIT`**: `c0db5e8af0969f573528cd9b58f0c0a817981a4c` (empty commit `[CBRD-26659] Add CI-carrier commit for OOS shell testcases`)
- **Proposed title**: `[CBRD-26659] Add CI-carrier draft PR for OOS shell testcases`
- **Body file**: `cbrd-26659/pr-body-oos-shell-carrier.md`

### 2. Linked TC PR (`CUBRID/cubrid-testcases-private-ex`)
- **Operation**: Push staged commit onto auto-created `origin/tc/pr-<N>` after `TC Branch Sync`, update title/body, mark Ready, request reviewer (`hornetmj`)
- **Target repository**: `CUBRID/cubrid-testcases-private-ex`
- **Base branch**: `develop` (`871c8a7c2`)
- **Local staged branch / commit**: `CBRD-26659-oos-shell-tc` at `2b7f5c1e3d7e6807425d55964c5e05fdf2378ca6` (`Add shell testcase for OOS non-HA coverage under shell/_40_guava (CBRD-26659)`, 66 files, 33 TCs)
- **Excluded duplicates (5)**: `cbrd_26659_utility_cs`, `cbrd_26659_utility_sa`, `cbrd_26659_utility_sa_physical`, `cbrd_26659_crash_committed`, `cbrd_26659_crash_undo`
- **Proposed title**: `[CBRD-26659] Add 33 OOS non-HA shell testcases to shell/_40_guava`
- **Body file**: `cbrd-26659/pr-body-oos-shell-tc.md`

## Docs Landing

- **Docs task branch**: `docs/cbrd-26659-oos-shell-tc`
- **Docs integration branch**: `main` (`origin/main`)
- **Paths**:
  - `cbrd-26659/pr-body-oos-shell-carrier.md`
  - `cbrd-26659/pr-body-oos-shell-tc.md`
  - `cbrd-26659/pr-context-oos-shell-carrier.md`
  - `cbrd-26659/README.md`

## Local Verification Summary

- `bash -n` on all added `.sh` scripts: PASS
- Stale reference check (`oos_crash|pr8128-transfer|shell_heavy`): 0 matches
- `optdebug_gcc` (`bb02efa`, 180s limit): 38/38 PASS (13.312s–49.813s); staged `shell/_40_guava/` check on `cbrd_26659_tde_wal` and `cbrd_26659_gap_compact_cs_sc`: PASS
- `release_gcc` (`bb02efa`): `cbrd_26659_tde_wal`, `cbrd_26659_alt_indexed`, `cbrd_26659_fk_key_single_default`, `cbrd_26659_record_layout`: PASS

## Pending External Operations (Awaiting Explicit User Confirmation)

1. Push `CBRD-26659-oos-shell-tc` (`c0db5e8af0969f573528cd9b58f0c0a817981a4c`) to `vk`.
2. Create Draft CI-carrier PR in `CUBRID/cubrid` targeting `develop` (assigned to `vimkim`).
3. Wait for `TC Branch Sync`, apply `2b7f5c1e3` onto `origin/tc/pr-<N>` in `CUBRID/cubrid-testcases-private-ex`, push `origin tc/pr-<N>`, and update the TC PR title/body.
4. Post `/run shell` (or user-specified `/run` scope) on the carrier PR via `cubrid-ci-trigger` and monitor via `cubrid-ci-watch`.
