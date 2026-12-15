# PR Draft Context: CBRD-26659 OOS Non-HA 33 Shell TCs (CI-Carrier)

- **Ticket**: `CBRD-26659` (`Closed`, Sub-task) — https://jira.cubrid.org/browse/CBRD-26659
- **Workflow**: TC-only CI-carrier Draft Engine PR (`develop`-targeted)
- **Date**: 2026-12-15 (Asia/Seoul)

## Source and Target

### 1. CI-Carrier Draft Engine PR (`CUBRID/cubrid`)
- **PR**: [#9238](https://github.com/CUBRID/cubrid/pull/9238) (`OPEN`, `Draft`, assigned to `vimkim`)
- **Target repository**: `CUBRID/cubrid`
- **Base branch**: `develop` (`0290589d4d0585e32a51ac0d24b8b3241b8bf58f`)
- **Source repository / branch**: `vimkim/cubrid` (`vk`) / `CBRD-26659-oos-shell-tc` (pushed to `vk` + `CUBRID/cubrid#9238`)
- **`SOURCE_COMMIT`**: `bfefdccb8fa6210b6965c9db6afbfeb4bc3928b5` (rebased empty commit `[CBRD-26659] Add CI-carrier commit for OOS shell testcases`; initial local commit was `c0db5e8af0969f573528cd9b58f0c0a817981a4c`)
- **Title**: `[CBRD-26659] Add CI-carrier draft PR for OOS shell testcases`
- **Body file**: `cbrd-26659/pr-body-oos-shell-carrier.md` (`sha256sum` file: `fad7d98ded15167e8795db9e79e59914c120f953c86e89fd23fcdb35ad6869c2`, uploaded decoded body: `1623bfe66aad049269fda07ecbe8a0da43273f89cf3cddd6615626246e308610`)

### 2. Linked TC PRs (`tc/pr-9238`)
- **Private-ex TC PR (`CUBRID/cubrid-testcases-private-ex`)**: [#5831](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5831) (`OPEN`, Ready for review, reviewer requested: `hornetmj`)
  - **Base branch**: `develop` (`afa38aac7`)
  - **`tc/pr-9238` pushed SHA**: `750fe24ccf12efe5679798c58f634d0e302106f0` (cherry-picked from staged `2b7f5c1e3d7e6807425d55964c5e05fdf2378ca6`, 66 files, 33 TCs)
  - **Worktrees**: `/home/vimkim/gh/cubrid-testcases-private-ex/tc-pr-9238` (pushed `tc/pr-9238`), `/home/vimkim/gh/cubrid-testcases-private-ex/CBRD-26659-oos-shell-tc` (staging branch)
  - **Excluded duplicates (5)**: `cbrd_26659_utility_cs`, `cbrd_26659_utility_sa`, `cbrd_26659_utility_sa_physical`, `cbrd_26659_crash_committed`, `cbrd_26659_crash_undo`
  - **Title**: `[CBRD-26659] Add 33 OOS non-HA shell testcases to shell/_40_guava`
  - **Body file**: `cbrd-26659/pr-body-oos-shell-tc.md` (`sha256sum` file: `0164737def3c8e03511f90a4baf9d90dd1499bbf6695a0063de7d07f25cd8546`, uploaded decoded body: `431020a04575cb6483de812c6cb940f7f1393cdd3c720f840d703601ea0bc25e`)
- **Public TC PR (`CUBRID/cubrid-testcases`)**: [#5088](https://github.com/CUBRID/cubrid-testcases/pull/5088) (`OPEN`, `Draft`, unchanged — leave as Draft, closed automatically when `#9238` closes)
  - **`tc/pr-9238` synced SHA**: `ecf82716c7b8c69e2c94f4e45b7253ad354b1e70` (merged `origin/develop` `cf148b2db8`, 0 changed files)

## Docs Landing

- **Docs task branch**: `docs/cbrd-26659-oos-shell-tc`
- **Docs integration branch**: `main` (`origin/main`)
- **Paths**:
  - `cbrd-26659/pr-body-oos-shell-carrier.md`
  - `cbrd-26659/pr-body-oos-shell-tc.md`
  - `cbrd-26659/pr-context-oos-shell-carrier.md`
  - `cbrd-26659/oos38-local-measurement.md`
  - `cbrd-26659/README.md`

## Local Verification Summary

- `bash -n` on all added `.sh` scripts: PASS
- Stale reference check (`oos_crash|pr8128-transfer|shell_heavy`): 0 matches
- `optdebug_gcc` (`bb02efa`, 180s limit): 38/38 PASS (13.312s–49.813s); staged `shell/_40_guava/` check on `cbrd_26659_tde_wal` and `cbrd_26659_gap_compact_cs_sc`: PASS
- `release_gcc` (`bb02efa`): `cbrd_26659_tde_wal`, `cbrd_26659_alt_indexed`, `cbrd_26659_fk_key_single_default`, `cbrd_26659_record_layout`: PASS

## CI Execution, Teams Request, and Final Handoff

- **Baseline check (`cubrid-pr-tc-base-check --pr 9238`)**: PASS (`aligned-latest`, Public `aligned-latest`, Private `aligned-latest`)
- **Rules check (`cubrid-tc-rules-check`)**: PASS (`0 error(s), 0 warning(s)`)
- **Triggered operation**: `/run shell` at `2026-12-15T07:06:44Z`
- **Receipt**: https://github.com/CUBRID/cubrid/pull/9238#issuecomment-7726741936
- **Actions run**: https://github.com/CUBRID/cubrid/actions/runs/49485067617/attempts/1 (run ID `49485067617`, attempt `1`) — **COMPLETED `SUCCESS` at `2026-12-15 19:08:49 KST`** (`build (debug)`, `build (release)`, `test_shell` all `SUCCESS`; `failed_jobs: []`)
- **`cubrid-ci-watch` request ID**: `#248` (`closed (success)`)
- **Teams review request** (`cubrid-teams-dev2-vimkim-bot --transport graph`, `dhkim@cubrid.com`):
  - **Thread**: `Team 2nd` -> `3. PR 공지` -> `12/14(월) ~ 12/18(금) 리뷰 대상` (`parentMessageId: 1796371276508`)
  - **Reply URL**: https://teams.cloud.microsoft/l/message/19%3Ac0d936c34e634e3a90eb6e6c43a35fb6%40thread.skype/1797330529026?groupId=cb868053-a165-439a-afe7-3205a18b8212&tenantId=5164a237-c257-4417-8e1c-ec219eeff7b4&parentMessageId=1796371276508
  - **Mention & due**: `@[민준(paul.min)]`, due `2026-12-17`
  - **Receipt**: `/home/vimkim/.local/share/vimkim-bot/personal/reply-receipts/60553d07cb5dd7bc40bc49e55def87ebac447be493ec2aceed32d15053ac377d.json`
- **Next after `hornetmj` approves `#5831`**:
  1. Squash-merge **only** `CUBRID/cubrid-testcases-private-ex#5831` first (`cubrid-pr-approval-check --repo CUBRID/cubrid-testcases-private-ex --pr 5831 --exclude vimkim`).
  2. Close `CUBRID/cubrid#9238` **without merging** (triggers `TC Branch Finalize` to close `cubrid-testcases#5088` and delete `tc/pr-9238`). Never close `#9238` before `#5831` is merged!
  3. Clean up `/home/vimkim/gh/cubrid-testcases-private-ex/tc-pr-9238`, `/home/vimkim/gh/cubrid-testcases-private-ex/CBRD-26659-oos-shell-tc`, and `/home/vimkim/tk/oos*`.
