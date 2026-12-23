# CBRD-28851 PR draft context

- Ticket: CBRD-28851 (`Analysis`, Minor) — https://jira.cubrid.org/browse/CBRD-28851
- Source: `CUBRID/cubrid` branch `CBRD-28851`, `SOURCE_COMMIT` `111f5321f8` (on `origin/develop` `286f64cb2345`; earlier heads `7872837c34` -> `edd81fd1c4`)
- Source push routing: `vk` (`github.com/vimkim/cubrid`), branch `CBRD-28851`
- Target: `CUBRID/cubrid`, base `develop`. Operation: `update`
- Engine Draft PR: https://github.com/CUBRID/cubrid/pull/9437 (`#9437`, Draft, assignee `vimkim`)
- Title: `[CBRD-28851] Skip RVDK_CHANGE_CREATION logging in offline volume rename`
- Body: `cbrd-28851/pr-body.md` (no separate explanation document)
- Private Shell TC PR: https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6098 (`#6098`, `tc/pr-9437` at `529174f507`, `shell/_06_issues/_26_2h/cbrd_28851/cases/cbrd_28851.sh`, reviewer `hornetmj` requested)
- Public SQL/Medium TC PR: https://github.com/CUBRID/cubrid-testcases/pull/5333 (`#5333`, `tc/pr-9437`, empty / no changes)

## Execution status

1. Pushed `vk CBRD-28851` and opened Draft PR `#9437` (`https://github.com/CUBRID/cubrid/pull/9437`).
2. Transitioned JIRA `CBRD-28851` `Confirmed` -> `Analysis` (`Start Analysis`, transition id `21`).
3. Waited for `TC Branch Sync` (`51254839984`), cherry-picked `d7a34db722` to `tc/pr-9437` (`cb25b30d0310bb6f5113cbb5451e9af87e501a91`), updated `#6098` title/body, and requested `hornetmj`.
4. Rebased engine branch onto `origin/develop` (`286f64cb2345` -> `edd81fd1c4bb`), re-verified `debug_gcc`, and force-with-lease pushed to `vk CBRD-28851`.
5. Confirmed `cubrid-pr-tc-base-check --pr 9437` (`aligned-latest`) and started `cubrid-pr-flow start --pr 9437 --ticket CBRD-28851` (`request_id: 324`, CI `/run all` receipt `https://github.com/CUBRID/cubrid/pull/9437#issuecomment-7980729420`, self-review `t7r`, Greptile requested, `cubrid-wf` state `PR_GATE`).
6. Addressed round-1 self-review feedback (`TC-01`..`TC-04` in `529174f507` and `E-01`..`E-02` in `111f5321f8`), verified locally, pushed both branches, updated PR #9437 body, and restarted `cubrid-pr-flow`.

Docs integration: Tier 1, authorized; landed with `git-tier1-land`.

## Verification evidence

- Before fix (`ef1c2b9b92`, `debug_gcc`, `cubrid-testkit-run` attempt `261223-9shrwyic`):
  - `cbrd_28851.sh`: Scenarios A–D NOK (`log_manager.c:4765` `Assertion 'false' failed`, `rc=254`), Scenario E NOK (`db28851_a2` unavailable), Scenario F (`-p data` positive control) OK.
- After fix (`7872837c34`, `debug_gcc`):
  - `cbrd_28851.sh`: 6/6 OK (attempt `261223-jme175s1`).
  - `shell/_01_utility/_07_addvoldb/itrack_10005/cases/itrack_10005.sh`: OK (attempt `261223-uiz1vhmm`).
  - `shell/_05_addition/installdb_10001/cases/installdb_10001.sh`: OK (attempt `261223-_bkuegit`).
- After fix (`7872837c34`, release):
  - `release_gcc` (GCC 11.5): `src/transaction/log_page_buffer.c` compiled cleanly; full build stopped on pre-existing `origin/develop` `src/object/object_domain.c:3624` (`-Werror=return-local-addr`).
  - `release_clang19` (`RelWithDebInfo`, `-DNDEBUG -Werror`): build/install succeeded, `cbrd_28851.sh` 6/6 OK (attempt `261223-kezm8h6i`). (Note: `db_class` cross-join in the initial TC version hit a pre-existing Clang 19 O2 crash in `src/query/expr_batch.c:1542` `eb_add_str_leaf`, so the TC was updated to explicit `INSERT ... VALUES` 10 rows and re-verified on both `debug_gcc` and `release_clang19`.)
- After rebase (`edd81fd1c4`, `debug_gcc`):
  - `cbrd_28851.sh`: 6/6 OK (attempt `261223-bsr5k0lx`).
- After review fixes (`111f5321f8` engine, `529174f507` TC, `debug_gcc`):
  - `cbrd_28851.sh`: 6/6 OK (attempt `261223-pj0mpsmg`).
  - `TC-01` unit probe (`check_cores_and_fatal`): returned 1 and removed `core.99999` while recording it in the scenario log.
  - `E-01` probe (`renamedb -i` vol 0 EXDEV failure + moving `z2_lgat` back): `cubrid checkdb -S z1` rc=0 and `SELECT` returned `42` without manually creating `z1_vinf`.
- `cubrid-tc-rules-check` on `tc/pr-9437` (`529174f507` vs `origin/develop`): `PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped`.

## Static check (`cubrid-static-check 286f64cb23 111f5321f8`)

| Check | New |
| --- | --- |
| cppcheck | 0 |
| clang-tidy bugprone | 0 |
| duplicated code | 0 |
| complexity flags | 0 |

`logpb_rename_all_volumes_files` (`src/transaction/log_page_buffer.c:11538`): CCN 48 -> 49 (+1), length 389 -> 401 (+12).
