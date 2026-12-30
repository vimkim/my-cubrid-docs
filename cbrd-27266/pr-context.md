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
  - Post-rebase `debug_gcc_unit` (`3ccc8131302a`): `shell/_40_guava/cbrd_27266` `total=1, success=1, fail=0`.
- `cubrid-tc-rules-check --pr 9655 --fetch --json` on `CUBRID/cubrid-testcases-private-ex` (`2a73bc6931170446bcaf4d67f1147be45d6ee38a`): PASS (`error=0`, `warning=0`).
- `cubrid-pr-tc-base-check --pr 9655` on `3ccc8131302a`: PASS (`aligned-latest`, Public & Private PASS).

## Executed Operations & Live State

1. Engine Draft PR: https://github.com/CUBRID/cubrid/pull/9655 (`isDraft: true`, `headRefOid: 3ccc8131302a486464eb90d77eb0a116f695c7d2`, `assignees: ["vimkim"]`, `reviewRequests: []`, body SHA-256 `39c7af611f6e38041a5f1c59bb32a407df72edea5e3784bfc526ba8c40393fe2`).
2. Linked TC PR (`CUBRID/cubrid-testcases-private-ex`): https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6394 (`tc/pr-9655` at `2a73bc6931170446bcaf4d67f1147be45d6ee38a`, title `[CBRD-27266] Add shell testcase for page buffer statistics semantics`, reviewer `hornetmj` requested). Public `CUBRID/cubrid-testcases#5593` left untouched per 3-tier waterfall.
3. JIRA transition: `CBRD-27266` transitioned `Confirmed -> Analysis` (`Start Analysis`, transition id `21`).
4. Orchestration: `cubrid-pr-flow start --pr 9655 --ticket CBRD-27266 --json` succeeded (`status: started`, `review_attempt: 2` on workspace `t12x`, `greptile_state: requested`, CI receipt https://github.com/CUBRID/cubrid/pull/9655#issuecomment-8216692780, `cubrid-ci-watch` `request_id: 410`). Workflow state: `PR_GATE`.
5. Post-merge follow-up: update `cubrid-manual` (`ko/sql/query/show.rst` for `SHOW PAGE BUFFER STATUS` `Free_pages`/`Clean_pages` overlap, `Page_size`, deprecated columns; `ko/admin/admin_utils.rst` for `statdump` `Num_data_page_writes` vs `Num_data_page_iowrites`) after PR #9655 merges.
