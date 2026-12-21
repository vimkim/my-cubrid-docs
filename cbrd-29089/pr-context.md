# PR Draft Context: CBRD-29089

- **Ticket**: `CBRD-29089` (Sub-task under `CBRD-26978`; regression from `CBRD-26929`, #8884)
- **Operation**: `create` (Draft PR)
- **Target repository / base**: `CUBRID/cubrid` / `develop` (source parent `d9306a74fe` was the `develop` tip on 2026-12-22)
- **Source repository / branch**: `vimkim/cubrid` (`vk`) / `CBRD-29089`
- **SOURCE_COMMIT**: `1457402e77cca3ad9e41fb12c3a960bcf86434b6`
- **Observed remote head before push**: branch `CBRD-29089` absent on `vk`; no PR for the ticket
- **Proposed title**: `[CBRD-29089] Set an error when an OOS stub is malformed`
- **Docs branch / integration branch**: `docs/CBRD-29089-pr` -> `main`
- **Repo-relative paths**: `cbrd-29089/README.md`, `cbrd-29089/pr-body.md`, `cbrd-29089/pr-context.md`
- **Authorization**: `"음 진행해줄래? develop 에 해당 이슈를 해결하고 싶어"` (2026-12-22, KST), in reply to the report that Stage 2 awaited approval. The approved Stage 1 plan ends with "커밋 → PR 생성 → CI는 cubrid-pr-flow로 넘긴다". The user did not review this body text separately.
- **TC repositories**: no changes (every item of the verification matrix is assigned to `unit_tests`).
- **Operations**: land these docs; push `CBRD-29089` to `vk`; create a Draft PR assigned to `vimkim`; run `cubrid-pr-flow start`.

## Local verification (GCC 11.5)

- `debug_gcc_unit`, engine at `d9306a74fe` with the new tests: the three new tests fail. `EagerCleanupReturnsMalformedStubError` aborts at `heap_oos.cpp:1562` (`Assertion er_errid () != NO_ERROR`). `test_oos_vacuum_server` ends with SIGTRAP (gtest break-on-failure).
- `debug_gcc_unit` at `SOURCE_COMMIT`: `ctest -R oos -j 8` 99/99 passed (329.67 s). `test_oos_vacuum_server` 19/19, `test_oos_reference_errors` 12/12.
- `release_gcc_unit` at `SOURCE_COMMIT`: `cub_server`, `cubridsa` and `test_oos_reference_errors` build with no diagnostic in the changed files. The gtest result is 10/11. `GrowthFailureDiscardsPartialOutput` also fails with the `heap_file.c` of `d9306a74fe`: it fails the second allocation, and a release build makes only one.
- The full `release_gcc_unit` build does not complete on `develop` with local GCC 11.5, in files this change does not touch:
  - `src/object/object_domain.c`: `-Werror=return-local-addr`. Exempted in the local build directory only.
  - `unit_tests/oos/sql/test_oos_sql_visible_version.cpp:566`: `-Werror=sign-compare`. Not worked around; the needed targets were built instead.
- `cubrid-static-check d9306a74fe..1457402e77`: 0 new cppcheck, clang-tidy and CPD findings; no complexity flag (`heap_recdes_get_oos_slots` length +3).

## Published result (2026-12-22 KST)

- **Source push**: `vk/CBRD-29089` = `1457402e77cca3ad9e41fb12c3a960bcf86434b6`.
- **PR**: [CUBRID/cubrid#9389](https://github.com/CUBRID/cubrid/pull/9389), Draft, base `develop`, assignee `vimkim`. The body matches `pr-body.md`.
- **Review and CI**: self-review attempt 1 started, Greptile requested, `/run all` posted ([receipt](https://github.com/CUBRID/cubrid/pull/9389#issuecomment-7928101935), CI request 308).
- **JIRA**: `Confirmed -> Analysis`.
