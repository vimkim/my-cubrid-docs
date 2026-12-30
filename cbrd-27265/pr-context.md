# CBRD-27265 PR context

- Ticket: CBRD-27265. Operation: create a draft PR (completed: https://github.com/CUBRID/cubrid/pull/9650).
- PR: #9650 (draft, base `develop`, head `vimkim:CBRD-27265`, commit `536445590e2bd34713914779f1ed7f75df6b12b3`).
- Source: vimkim/cubrid, branch CBRD-27265, commit 536445590e2bd34713914779f1ed7f75df6b12b3. No remote branch on `vk` before push.
- Target: CUBRID/cubrid, base develop (merge base 6e5c5aea8958a15684e18f8be7287d4b37829e6f).
- Title: [CBRD-27265] Fix CUBRID_DEBUG build errors and TDE dealloc log VPID
- Docs: branch `cbrd-27265` into `main`, files `cbrd-27265/pr-body.md`, `cbrd-27265/pr-context.md`, `cbrd-27265/README.md`.
- Operations: push `CBRD-27265` to `vk`, create draft PR assigned to `vimkim`, transition `CBRD-27265` `Confirmed -> Analysis` (`Start Analysis`) if offered, then start `cubrid-pr-flow`.
- Authorization: standing autonomous execution authorization (2026-12-23).

## Evidence (2026-12-30)

- Pre-fix syntax check (`-DCUBRID_DEBUG -fsyntax-only`, GCC 11.5.0): `SERVER_MODE` failed with 13 errors, `SA_MODE` failed with 11 errors. Post-fix `-DCUBRID_DEBUG -fsyntax-only` and `-DCUBRID_DEBUG -O2 -Wall -fsyntax-only`: exit 0 in both modes with 0 errors and 0 warnings.
- `test_page_buffer` (Debug): pre-fix stack-poisoned run failed (`VPID = 0|7` instead of `7|12345`); post-fix `ctest --no-tests=error -R test_page_buffer` passed (`3 test cases`, `21 assertions`).
- `test_page_buffer` (Release `RelWithDebInfo`, `-Werror`, building `cubrid`, `cubridsa`, `test_page_buffer`): `ctest --no-tests=error -R test_page_buffer` passed (`0.02 sec`).
- `test_page_buffer` (`-DCUBRID_DEBUG` on `page_buffer.c` and `test_page_buffer.cpp`): passed (`4 test cases`, `30 assertions`), verifying guard/watermark non-overlap and `pgbuf_dump_if_any_fixed ()` on uninitialized pool.
- Static analysis (`cubrid-static-check` on `6e5c5aea89..536445590e`): 0 new cppcheck, 0 clang-tidy, 0 duplicated code, 0 function complexity flags.
- Code style (`codestyle.sh`): 0 diff on `src/storage/page_buffer.{c,h}` and `unit_tests/page_buffer/*.cpp`.
