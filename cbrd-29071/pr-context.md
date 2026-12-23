# PR Draft Context: CBRD-29071

- **Ticket**: `CBRD-29071` (Correct Error)
- **Operation**: `create` (Draft PR)
- **Target repository / base**: `CUBRID/cubrid` / `develop` (source parent `637375a93c`)
- **Source repository / branch**: `vimkim/cubrid` (`vk`) / `CBRD-29071`
- **SOURCE_COMMIT**: `fe9675b5977171ac24a3667ec9f4a44fbcf28c9b`
- **PR**: CUBRID/cubrid#9462 (Draft); TC PR CUBRID/cubrid-testcases#5366
- **PR head**: `c3fda94993`, minor review fixes (a comment, and two unused LOB locator helpers removed) on top of `8ce4faabcf`
- **Merge head**: `8ce4faabcf`, a merge of `develop` `d3d26599d0` into `SOURCE_COMMIT`, because the TC branches started from a later `develop`. The PR diff is unchanged.
- **Observed remote head before the first push**: branch `CBRD-29071` absent on `vk`; no PR for the ticket
- **Proposed title**: `[CBRD-29071] Restore the exact LOB file name on a partial rollback`
- **Docs branch / integration branch**: `cbrd-29071-pr` -> `main`
- **Repo-relative paths**: `cbrd-29071/README.md`, `cbrd-29071/pr-body.md`, `cbrd-29071/pr-context.md`
- **Authorization**: the user's 2026-12-23 task message grants standing approval for the `vk` push, the Draft PR, forward JIRA transitions, the `tc/pr-<N>` push with reviewer `hornetmj`, and `cubrid-pr-flow start`. The user did not review the body text separately.
- **TC repositories**: `cubrid-testcases` only (`sql/_13_issues/_26_2h/cases/cbrd_29071.sql`, local branch `CBRD-29071`). No change in `cubrid-testcases-private-ex`.
- **Operations**: land these docs; push `CBRD-29071` to `vk`; create a Draft PR assigned to `vimkim`; push the TC commit to `tc/pr-<N>`; run `cubrid-pr-flow start`.

## Local verification (GCC 11.5)

- **New SQL TC** (`debug_gcc`, one run each): `637375a93c` NOK, 7 reads print `Error:-1020` across all 6 cases; `SOURCE_COMMIT` OK (1/1). `cubrid-tc-rules-check`: 0 errors, 0 warnings.
- **TC directory** `sql/_13_issues/_26_2h` in one run at `SOURCE_COMMIT`: 358 OK, 5 NOK of 363 (`cbrd_29071` OK). `cbrd_27337`, `cbrd_28321`, `cbrd_28814`, `cbrd_28890`, and `cbrd_29137` print a NUMERIC with an exponent. The local CTP is 22 commits behind `origin/develop` and lacks `BigDecimal.toPlainString()` (CUBRIDQA-1704). With the number format normalized, no line differs from the answers. Not rerun with a current CTP.
- **Local SA scripts** (savepoint, unique violation, trigger, nested savepoints, whole rollback, DELETE after rollback): `debug_gcc` and `release_gcc` both restore the exact file names and leave no extra file. At `637375a93c` the first three fail.
- **Failed move back** (previous directory made read-only, `debug_gcc`): the rollback goes on, the restored row cannot be read, and a DELETE in the same transaction deletes the moved file. A DELETE after a COMMIT leaves the file, as before the change (code review of `8ce4faabcf`).
- **`ctest`** (`debug_gcc_unit`, 107 tests, `-j 8`) at the merge head `8ce4faabcf`: 106 passed. `test_oos_vacuum_server` fails at line 361 (`-1`, expected `-1396`), also at `637375a93c`. PR #9389 (CBRD-29089) covers it.
  - At `SOURCE_COMMIT`, 104 passed: `test_oos_concurrent_insert_2` also timed out and `_3` found its server still running. All three concurrent insert tests passed there in a clean rerun with a longer limit.
- **New SQL TC at the merge head** `8ce4faabcf`: OK (1/1). The TC directory, the release build, and the local SA scripts were not repeated there.
- **Release build**: `release_gcc` stops on `develop` code with local GCC 11.5 (`src/object/object_domain.c`, `-Werror=return-local-addr`). Exempted in the local build directory only; no diagnostic in the changed files.
- **At the PR head** `c3fda94993`: `debug_gcc` build OK; new SQL TC OK (1/1); `ctest` 106 of 107 passed, with the same `test_oos_vacuum_server` failure; `cubrid-static-check` from `d3d26599d0` has 0 new findings.
- **Greptile P1 on OwFS** (8ce4faabcf): not reachable. No build file defines `CUBRID_OWFS` since CBRD-20155, so no code change.
- **`cubrid-static-check 637375a93c..fe9675b597`**: 0 new cppcheck, clang-tidy, and CPD findings; no complexity flag (`tx_lob_locator_clear` CCN 18 -> 19).
- **Merge with PR #9105** (`9fe3cad85d`): no conflict (`git merge-tree`). The merged result was not built.
- **Not run locally**: `sql_by_cci`, `medium`, `shell`. The PR CI covers them.
