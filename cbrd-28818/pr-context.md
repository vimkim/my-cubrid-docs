# PR Draft Context: CBRD-28818

- **Status**: awaiting review. No source push, PR, or JIRA write has been made.
- **Operation**: `create` (Draft PR)
- **Target repository / base**: `CUBRID/cubrid` / `develop` (source parent `ef1c2b9b92`; `origin/develop` is 3 commits ahead and merges without conflict)
- **Source repository / branch**: `vimkim/cubrid` (`vk`) / `CBRD-28818`
- **SOURCE_COMMIT**: `bbbf6e8d8ef67396fcb621c7b5ff65a14b898b70`
- **Observed remote head**: branch absent on `vk`; no PR
- **Proposed title**: `[CBRD-28818] Fix release build failures with GCC 8, 11 and 14`
- **Docs branch / integration branch**: `docs/CBRD-28818-pr` -> `main`
- **Paths**: `cbrd-28818/pr-body.md`, `cbrd-28818/pr-context.md`
- **TC repositories**: no changes

## Proposed operations (need confirmation)

1. Push `CBRD-28818` to `vk`.
2. Create the Draft PR, assigned to `vimkim`.
3. JIRA `Confirmed` -> `Analysis`.
4. Hand off to `cubrid-pr-flow start` (self-review, Greptile, CI).

Separate decision: revise the JIRA title, scope and acceptance criteria, which name only two files.

## Verification

- GCC 11.5 and 14.2 RelWithDebInfo, `UNIT_TESTS=ON`: clean full build with the bundled libraries, 1977 steps, 0 errors. The engine and the unit tests give no compiler warning. An earlier GCC 14.2 build used a oneTBB built with GCC 11.5 and hid the CBRD-25839 failure.
- GCC 8.5: 321 objects compiled, no link or full build.
- Debug ctest 100/101. `test_oos_vacuum_server` fails at line 361 (-1 against -1396), CBRD-29089 / #9389.
- Release (GCC 11.5) unit tests: no failure outside OOS. OOS, slotted page and page buffer: 96 of 100 passed, 2 skipped, 2 failed (`test_oos_vacuum_server`; `GrowthFailureDiscardsPartialOutput`, which also fails with the original test source).
- The tests ran before the `TBB_STRICT` commit, which changes only the warning policy of the TBB build.
- `cubrid-static-check`: 0 new findings.
- PoC #9266 (`f53b24da48`): conflicts in 10 files with the base alone and in 26 files with this branch.
