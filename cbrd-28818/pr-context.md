# PR Draft Context: CBRD-28818

- **Status**: awaiting review. No source push, PR, or JIRA write has been made.
- **Operation**: `create` (Draft PR)
- **Target repository / base**: `CUBRID/cubrid` / `develop` (source parent `ef1c2b9b92`; `origin/develop` is 3 commits ahead and merges without conflict)
- **Source repository / branch**: `vimkim/cubrid` (`vk`) / `CBRD-28818`
- **SOURCE_COMMIT**: `112f6f410146090abe7cd467de52004ca6587db9`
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

- GCC 11.5 and 14.2 RelWithDebInfo, `UNIT_TESTS=ON`: full build, 0 errors and warnings.
- GCC 8.5: 321 objects compiled, no link or full build.
- Debug ctest 100/101. `test_oos_vacuum_server` fails at line 361 (-1 against -1396), CBRD-29089 / #9389.
- Release unit tests without OOS, slotted page and page buffer: no failure; `test_resource_tracker` skipped. OOS tests were not run in Release.
- `cubrid-static-check`: 0 new findings.
- PoC #9266 (`f53b24da48`): conflicts in 10 files with the base alone and in 26 files with this branch.
