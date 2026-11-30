# CBRD-28268 PR context

- Ticket: CBRD-28268 (parent CBRD-26978), work-tracker #1138
- SOURCE_COMMIT: fbfea07d6c00227fa1d9d78ddbf675567862e697
- Source: github.com/vimkim/cubrid, branch `CBRD-28268` (remote `vk`); remote head before publication: branch absent
- Base: `develop` (worktree based on origin/develop 26c69b7c69, contains PR #8632)
- Target: CUBRID/cubrid, operation `create`, draft, assignee `vimkim`
- Proposed title: `[CBRD-28268] Check OOS threshold before createdb -r removes the old DB`
- Docs: task branch `cbrd-28268-pr-body` → `main`; body `cbrd-28268/pr-body.md`, context `cbrd-28268/pr-context.md`
- Operations: push `CBRD-28268` to vimkim/cubrid; `gh pr create --draft --base develop --head vimkim:CBRD-28268 --assignee vimkim`; then `cubrid-pr-flow start --pr <N> --ticket CBRD-28268 --json`.

## Authorization

Herdr Commander kickoff for Space w2V7, 2026-11-30: "사용자가 이 일괄 작업에서 draft PR 생성을 이미 승인했으므로 추가 확인 없이 생성한다" (batch approval of OOS TODO 1 sub-issues by vimkim, 2026-11-30). Plan approval was also given in the kickoff.

## Static evidence

`cubrid-static-check origin/develop HEAD`: cppcheck 0, clang-tidy (bugprone) 0, duplicated code (CPD 100+ tokens) 0. Lizard: `xboot_initialize_server` CCN 88 → 89 (+1, one early check); no flagged functions. Disposition: no defects.

## Reviewer decisions (defaults taken)

- F4 (allowed range in the error message): not included; would need a new error code. Keep `ER_PRM_BAD_VALUE`.
- Plain `createdb` (no -r) now also fails before creating volumes with the same error code.

## Execution record
- 2026-11-30: pushed `CBRD-28268` to vimkim/cubrid at fbfea07d6c (branch was absent before).
- 2026-11-30: created draft PR https://github.com/CUBRID/cubrid/pull/8849 (base develop, assignee vimkim). Uploaded body sha256 af7ac930ebee39a2…; GitHub body matches the file (only jq's trailing newline differs).
- 2026-11-30: `cubrid-pr-flow start --pr 8849 --ticket CBRD-28268 --json` → started; review in Herdr w2V8, `/run all` receipt issuecomment-7278951044, watch request 153.
- 2026-11-30: review fix (pr-flow blocking, F-01 / Greptile PRRT_kwDOAxqu7869g67S). New SOURCE_COMMIT 4d404dfcdfcb5c23f53857d1ce69ccf23317ce40: `boot_remove_all_volumes ()` reloads parameters with the database base name. Pushed to vimkim/cubrid (from fbfea07d6c). PR body updated (Implementation + Remarks); GitHub body matches the file. Greptile thread replied (discussion_r4739722676) and resolved. `cubrid-pr-flow start` → review attempt 2 in w2V8, `/run` receipt issuecomment-7279670852, watch request 154; superseded 1 earlier run.
- Minor findings not changed: lob directory mkdir before the check (pre-existing order, same as ER_BO_DATABASE_EXISTS); extra ER_DTSR_BAD_PAGESIZE warning only for direct db_init () callers with a non-power-of-2 page size (createdb normalizes first). Test gaps partly closed: [@db] override both ways and plain createdb rejection; 8K and lower bounds remain in `startup` mode coverage (4K/16K lower bounds there; 8K not added).
- 2026-11-30: review fix attempt 2 (F-02, copydb -r regression from 4d404dfcdf). New SOURCE_COMMIT 2bf8410e4f926b71293fc3af9af70ceccf0a95a3: `boot_remove_all_volumes ()` reverted to `sysprm_load_and_init (NULL, ...)` as on develop; `xboot_initialize_server ()` reloads with the new database name right after the removal. Added `test_oos_trigger_threshold_copy`. Pushed to vimkim/cubrid; PR body updated (GitHub body matches the file); follow-up reply on the resolved Greptile thread (discussion_r4740030560). `cubrid-pr-flow start` → already_active on 2bf8410e4f.
- 2026-11-30: review fix attempt 3 (F-03, parameters reloaded at the old page sizes). New SOURCE_COMMIT cedfa7b46ff3b5a54686eaebdf009b8da0e9c57e: `boot_load_new_db_parameters ()` sets the new page sizes and loads `[common]`+`[@db]`; createdb -r calls it before and after `boot_remove_all_volumes ()`. replace test: 4K→16K with `[@db] index_scan_oid_buffer_size=256K` succeeds, 16K→4K fails and keeps the 16K DB. Pushed; PR body updated (matches file).
- 2026-11-30: minor round (attempt 4, no Greptile threads). New SOURCE_COMMIT e6205569f3c10af1199401d7faf664a17622fd2b (test-only): plain createdb rejection one past each bound on 4K (987/3949), 8K (2011/8045), 16K (4059/16237). Threshold ctests 4/4 pass. Declined: (1) lob mkdir before the check — pre-existing order shared with ER_BO_DATABASE_EXISTS; (3) extra ER_DTSR_BAD_PAGESIZE warning — warning only, direct db_init () callers with a non-power-of-2 size, and the existing db_set_page_size () call on that path already repeats it. 8K acceptance at 2012/8044 not exercised by a createdb (formula shared with 4K/16K, which are). PR body unchanged. pr-flow already_active on e6205569f3.
