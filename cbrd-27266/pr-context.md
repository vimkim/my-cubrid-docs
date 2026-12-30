# CBRD-27266 PR Context

- Ticket: https://jira.cubrid.org/browse/CBRD-27266
- Operation: `create`
- Target repository: `CUBRID/cubrid`
- Base branch: `develop`
- Source repository / branch: `vimkim/cubrid` / `CBRD-27266`
- Initial Draft PR commit: `cff0c1244cd6ab98cc3744e471c366929b11fe96` (superseded after `tc_base_mismatch` rebase)
- Current source commit (`SOURCE_COMMIT`): `3ccc8131302a486464eb90d77eb0a116f695c7d2` (rebased onto `origin/develop` `8b2422b25c0a`, pushed with `--force-with-lease` to `vk/CBRD-27266`)
- Proposed title: `[CBRD-27266] Clarify page buffer logical flush, physical I/O, and victim stats`
- Assignee: `vimkim`
- Review / authorization basis: `cubrid-vimkim.md` standing Draft PR authorization + user Stage 2 approval confirming Option A for both design choices:
  1. Keep DWB memory hit reads (`dwb_read_page` success) counted in `Num_data_page_ioreads` as page-buffer misses (excluding only read/TDE decrypt failures).
  2. Keep `SHOW PAGE BUFFER STATUS` `Free_pages`/`Clean_pages` overlap (`Clean_pages + Dirty_pages == Pool_size`) for backward compatibility, with comments + post-merge `cubrid-manual` update.
- Docs task branch / integration branch: `cbrd-27266-pr-exec` -> `main` (initial draft landed on `main` at `f6bb28ff1e3a`)
- Repo-relative docs paths:
  - `cbrd-27266/pr-body.md`
  - `cbrd-27266/pr-context.md`
  - `cbrd-27266/README.md`

## Static Check (`cubrid-static-check`)

Base `6e5c5aea89`..`cff0c1244c` (3 changed C/C++ files under `src/`, unchanged diff shape across rebase to `3ccc8131302a`):

| Check | New | Wall Time | Disposition |
| --- | --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 28 s | Clean |
| clang-tidy (`bugprone-*`) | 0 | 7 s | Clean |
| Duplicated code (PMD CPD, 100+ tokens) | 0 | 9 s | Clean |
| Function complexity (`lizard`) | 0 | 1 s | Clean |

## Verification Summary

- `.github/workflows/codestyle.sh`: 0 diffs.
- `debug_gcc_unit` `ctest --no-tests=error -R "^(test_pgbuf_stats|test_pgbuf_oldest_unflush_lsa_server|test_pgbuf_conditional_latch_server)"` on `3ccc8131302a`: 7/7 Passed (`8.58 sec`).
- CTP `shell` suite:
  - Pre-rebase `release_gcc` & `debug_gcc_unit`: `shell/_40_guava/cbrd_27266`, `shell/_06_issues/_20_2h/cbrd_22803`, `shell/_06_issues/_17_1h/cbrd_20145_2` all `total=1, success=1, fail=0`.
  - Post-rebase `debug_gcc_unit` (`3ccc8131302a`, after Round 2 TC fixes `bc366bd01237`): `shell/_40_guava/cbrd_27266` `28/28` OK (`total=1, success=1, fail=0`).
  - Post-rebase `release_gcc` (`3ccc8131302a`, after Round 2 TC fixes `bc366bd01237`): `shell/_40_guava/cbrd_27266` `28/28` OK (`total=1, success=1, fail=0`).
- `cubrid-tc-rules-check --strict` and `--pr 9655 --fetch --json` on `CUBRID/cubrid-testcases-private-ex` (`bc366bd0123795f573790a7f072ada458a09b76b`): PASS (`error=0`, `warning=0`).
- `cubrid-pr-tc-base-check --pr 9655` on `3ccc8131302a`: PASS (`aligned-latest`, Public & Private PASS).

## Executed Operations & Live State

1. Engine Draft PR: https://github.com/CUBRID/cubrid/pull/9655 (`isDraft: true`, `headRefOid: 3ccc8131302a486464eb90d77eb0a116f695c7d2`, `assignees: ["vimkim"]`, `reviewRequests: []`, body SHA-256 `39c7af611f6e38041a5f1c59bb32a407df72edea5e3784bfc526ba8c40393fe2`).
2. Linked TC PR (`CUBRID/cubrid-testcases-private-ex`): https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6394 (`tc/pr-9655` at `bc366bd0123795f573790a7f072ada458a09b76b`, title `[CBRD-27266] Add testcase for page buffer statistics semantics`, reviewer `hornetmj` requested; Round 1 findings T-1..T-3/M-1..M-3/M-6 and Round 2 findings T-4/T-5/M-7..M-10 addressed). Public `CUBRID/cubrid-testcases#5593` left untouched per 3-tier waterfall.
3. JIRA transition: `CBRD-27266` transitioned `Confirmed -> Analysis` (`Start Analysis`, transition id `21`).
4. Orchestration: Round 1 (`code-review.md`) and Round 2 (`code-review-2.md`) found zero engine defects and zero Greptile threads, flagging TC PR #6394 issues (`T-4` `cub_admin statdump` direct execution, `T-5` accurate unit-test/inspection scope in PR body, `M-7..M-10`). After pushing `bc366bd01237` and updating PR #6394, `cubrid-pr-flow start --pr 9655 --ticket CBRD-27266 --reset-review-attempts --json` re-triggered self-review (`review_state: running`, workspace `t12x`) while keeping active CI run `52722932420` (`ci_state: running`, `watch_bound: true`). Workflow state: `PR_GATE`.
5. Post-merge follow-up: update `cubrid-manual` (`ko/sql/query/show.rst` for `SHOW PAGE BUFFER STATUS` `Free_pages`/`Clean_pages` overlap, `Page_size`, deprecated columns; `en`/`ko` `admin/admin_utils.rst` for `statdump` `Num_data_page_writes` vs `Num_data_page_iowrites` and removing `Num_data_page_writes` from the `extended_statistics_activation` flag 16 list per M-4; plus note `M-5` if `cbrd_20145_2` ever hits an idle-server background flush on `Num_data_page_writes = 0`). Also ensure JIRA `Fix Version/s` is set to `guava` at merge so `_40_guava/` TC placement aligns with the Fix Version rule.
