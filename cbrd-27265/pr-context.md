# CBRD-27265 PR context

- Ticket: CBRD-27265. Operation: create a draft PR (completed: https://github.com/CUBRID/cubrid/pull/9650).
- PR: #9650 (draft, base `develop`, head `vimkim:CBRD-27265`, commit `9c97f342b2ecfd6247869ea123b32d70d3783280`).
- Source: vimkim/cubrid, branch CBRD-27265, commit 9c97f342b2ecfd6247869ea123b32d70d3783280.
- Target: CUBRID/cubrid, base develop (`a352115ccd24962720842bb8bbd7b80952689364`).
- Title: [CBRD-27265] Fix CUBRID_DEBUG build errors and TDE dealloc log VPID
- Docs: branch `cbrd-27265` into `main`, files `cbrd-27265/pr-body.md`, `cbrd-27265/pr-context.md`, `cbrd-27265/README.md`.
- Operations: push `CBRD-27265` to `vk`, create draft PR assigned to `vimkim`, transition `CBRD-27265` `Confirmed -> Analysis` (`Start Analysis`) if offered, then start `cubrid-pr-flow`.
- Authorization: standing autonomous execution authorization (2026-12-23).

## Evidence (2026-12-30)

- Pre-fix syntax check (`-DCUBRID_DEBUG -fsyntax-only`, GCC 11.5.0): `SERVER_MODE` failed with 13 errors, `SA_MODE` failed with 11 errors. Post-fix `-DCUBRID_DEBUG -fsyntax-only` and `-DCUBRID_DEBUG -O2 -Wall -fsyntax-only`: exit 0 in both modes with 0 errors and 0 warnings.
- `test_page_buffer` (Debug): pre-fix stack-poisoned run failed (`VPID = 0|7` instead of `7|12345`); post-fix `ctest --no-tests=error -R test_page_buffer` passed (`3 test cases`, `21 assertions`).
- `test_page_buffer` (Release `RelWithDebInfo`, `-Werror`, building `cubrid`, `cubridsa`, `test_page_buffer`): `ctest --no-tests=error -R test_page_buffer` passed (`0.02 sec`).
- `test_page_buffer` (`-DCUBRID_DEBUG` on `page_buffer.c` and `test_page_buffer.cpp`): passed (`4 test cases`, `30 assertions`), verifying guard/watermark non-overlap and `pgbuf_dump_if_any_fixed ()` on uninitialized pool.
- Static analysis (`cubrid-static-check` on `a352115ccd..9c97f342b2`): 0 new cppcheck, 0 clang-tidy, 0 duplicated code, 0 function complexity flags.
- Review feedback follow-up (2026-12-30, commit `9c97f342b2`): addressed F1, F3, F6, F7, PR wording, and Greptile `$CUBRID` fallback; re-verified `test_page_buffer` with and without `$CUBRID` (Debug 3/3, `-DCUBRID_DEBUG` 4/4).
- Code style (`codestyle.sh`): 0 diff on `src/storage/page_buffer.{c,h}` and `unit_tests/page_buffer/*.cpp`.
