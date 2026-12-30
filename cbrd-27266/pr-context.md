# CBRD-27266 PR Context

- Ticket: https://jira.cubrid.org/browse/CBRD-27266
- Operation: `create`
- Target repository: `CUBRID/cubrid`
- Base branch: `develop`
- Source repository / branch: `vimkim/cubrid` / `CBRD-27266`
- Source commit (`SOURCE_COMMIT`): `cff0c1244cd6ab98cc3744e471c366929b11fe96`
- Observed remote head before create: none (`vk/CBRD-27266` not yet pushed)
- Proposed title: `[CBRD-27266] Clarify page buffer logical flush, physical I/O, and victim stats`
- Assignee: `vimkim`
- Review / authorization basis: `cubrid-vimkim.md` standing Draft PR authorization + user Stage 2 approval confirming Option A for both design choices:
  1. Keep DWB memory hit reads (`dwb_read_page` success) counted in `Num_data_page_ioreads` as page-buffer misses (excluding only read/TDE decrypt failures).
  2. Keep `SHOW PAGE BUFFER STATUS` `Free_pages`/`Clean_pages` overlap (`Clean_pages + Dirty_pages == Pool_size`) for backward compatibility, with comments + post-merge `cubrid-manual` update.
- Linked TC repository / branch: `CUBRID/cubrid-testcases-private-ex` / `CBRD-27266` (`cf9cf481c0f3e7f2b44532290741c2bce5eafe5c`, `shell/_40_guava/cbrd_27266/cases/cbrd_27266.sh`) -> to be rebased onto `origin/tc/pr-<N>` after `Create TC Branch (cubrid-testcases-private-ex)` finishes. (`CUBRID/cubrid-testcases` omitted per 3-tier waterfall; do not touch `CUBRID/cubrid-testcases` `tc/pr-<N>`.)
- Docs task branch / integration branch: `cbrd-27266-pr-docs` -> `main`
- Repo-relative docs paths:
  - `cbrd-27266/pr-body.md`
  - `cbrd-27266/pr-context.md`
  - `cbrd-27266/README.md`

## Static Check (`cubrid-static-check`)

Base `6e5c5aea89`..`cff0c1244c` (3 changed C/C++ files under `src/`):

| Check | New | Wall Time | Disposition |
| --- | --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 28 s | Clean |
| clang-tidy (`bugprone-*`) | 0 | 7 s | Clean |
| Duplicated code (PMD CPD, 100+ tokens) | 0 | 9 s | Clean |
| Function complexity (`lizard`) | 0 | 1 s | Clean |

## Verification Summary (before PR create)

- `.github/workflows/codestyle.sh`: 0 diffs (`cff0c1244c`).
- `debug_gcc_unit` `ctest --no-tests=error -R "^(test_pgbuf_stats|test_pgbuf_oldest_unflush_lsa_server|test_pgbuf_conditional_latch_server)"`: 7/7 Passed (`8.59 sec`).
- CTP `shell` suite (`release_gcc` and `debug_gcc_unit`): `shell/_40_guava/cbrd_27266`, `shell/_06_issues/_20_2h/cbrd_22803`, `shell/_06_issues/_17_1h/cbrd_20145_2` all `total=1, success=1, fail=0`.
- `cubrid-tc-rules-check --strict` on `cubrid-testcases-private-ex` commit `cf9cf481c0f3e7f2b44532290741c2bce5eafe5c`: PASS (0 errors, 0 warnings).

## Planned Operations

1. Push `CBRD-27266` (`cff0c1244cd6ab98cc3744e471c366929b11fe96`) to `vk` (`github.com/vimkim/cubrid`).
2. Create `--draft --base develop --head vimkim:CBRD-27266 --assignee vimkim` PR in `CUBRID/cubrid`.
3. Forward-only JIRA transition `Confirmed -> Analysis` (`Start Analysis`) if offered.
4. Wait for `Create TC Branch (cubrid-testcases-private-ex)` completion + open `tc/pr-<N>` PR, rebase & push `cf9cf481c0f3e7f2b44532290741c2bce5eafe5c` to `origin/tc/pr-<N>`, update TC PR title/body, request `hornetmj`, verify `cubrid-tc-rules-check --pr <N> --fetch`.
5. Run `cubrid-pr-flow start --pr <N> --ticket CBRD-27266 --json`.
6. Follow-up after engine PR merge: update `cubrid-manual` docs for `SHOW PAGE BUFFER STATUS` and `cubrid statdump`.
