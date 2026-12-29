# PR context: follow-up of CBRD-28818

- Ticket: CBRD-28818. Follow-up of PR #9436, merged as `ba3bd0ef6c4df2fe232b1dfd0241ae7eae6b5657`.
- Source commit: `2df52a77b1ff5cac5dc71ac9266f813080fcca69`, branch `CBRD-28818-pessimizing-move` of `vimkim/cubrid`. The remote branch did not exist at preparation.
- Base: `develop` at `ba3bd0ef6c`.
- Operation: create a draft PR in `CUBRID/cubrid`, assignee `vimkim`, after a source push to the fork.
- Title: `[CBRD-28818] Fix GCC 14 release build failure in pl_executor.cpp`
- Body: [pr-body-pessimizing-move.md](pr-body-pessimizing-move.md)
- Authorization: the user asked for this draft PR on 2026-12-29 ("후속 draft pr 너가 만들어줘."). The JIRA issue is already in Handover, so there is no transition.

## Verification

- Cause: `src/sp/pl_executor.cpp:1148`, added by #7566 (`a9ef05ae13`, CBRD-26072). GCC 14.2 Release stops with `-Werror=pessimizing-move`. GCC 11.5 does not report it.
- The Release builds with GCC 11.5 and 14.2 (`RelWithDebInfo`, `UNIT_TESTS=ON`, bison 3.0.5) ran at `90a62138ae`, whose tree is the same as the tree of the source commit. They were incremental builds over a full build of the preceding merge. All targets linked, with 0 GCC warnings.
- `test_json_builder` (13,191 assertions) and `test_eval_prop` (380 assertions) passed in both builds.
- Not run: GCC 8.5, Debug, full `ctest`, SQL, medium and shell.

## Publication

- [PR #9617](https://github.com/CUBRID/cubrid/pull/9617), created as a draft on 2026-12-29 at the source commit. The live body equals the saved body.
