# CBRD-28428 release/11.4 backport PR context

- Ticket: CBRD-28428 (`Develop`) — https://jira.cubrid.org/browse/CBRD-28428. JIRA transitions are on hold by the user's instruction.
- Source: `vimkim/cubrid` branch `CBRD-28428-11.4`, `SOURCE_COMMIT` `bf58ffd14c68936ab63258ce0f81b2feaa839ee0` (base `4740732056` on `origin/release/11.4`)
- Push routing: `vk`; the branch does not exist there at preparation time
- Target: `CUBRID/cubrid`, base `release/11.4`. Operation: `create` (`--draft --assignee vimkim`)
- Proposed title: `[CBRD-28428] [Backport-11.4.8] Report an interrupted stand-alone VACUUM as an error (#9456)`
- Docs: task branch `cbrd-28428-backport-11.4`, integration branch `main`, `cbrd-28428/pr-body-11.4.md`, `cbrd-28428/pr-context-11.4.md`
- Develop PR: https://github.com/CUBRID/cubrid/pull/9456, merged as `e72c343e67`
- Testcase repositories: no change.
- Authorization: the user approved the push and the Draft PR on 2026-12-28, on the condition that the material checks pass. No merge.

## Verification evidence

- Release, gdb injection, one database per case, one run per case. First referenced log page before -> after the interrupted `VACUUM`: first block check 372 -> 372, third block check 341 -> 403, before the heap vacuum 341 -> 372, `xvacuum` entry 372 -> 372. A later `vacuumdb -S` finished the rest and `checkdb -S` returned 0 in every case.
- The same cases on the unmodified base: `Execute OK` with work left (first and third block check), `Execute OK` with all work done (before the heap vacuum), SIGSEGV in `vacuum_data_page::is_empty` (`xvacuum` entry).
- Unit test: passes with the change (debug, release). The base stops with the same SIGSEGV (release). With only the error report removed it fails with 0 instead of `ER_INTERRUPTED` (release).
- Builds: GCC 11, manager server excluded (`WITH_CMSERVER=OFF`). The release build used `-Wno-error`. The medium and SQL suites were not run locally.
- Static analysis of the change: 0 new findings. `xvacuum` 150 -> 156 lines.

## Publication result

- Draft PR: https://github.com/CUBRID/cubrid/pull/9600 (created 2026-12-28, title and body as proposed, head `bf58ffd14c`).
- No JIRA transition was run.

## CI result and review request (2026-12-28)

- Head `4d84b0210d98b49cfa649dcc88fa3d4926f0bd8b`: adds one blank comment line to two license headers after `bf58ffd14c`, which failed the `license` check. No code change.
- Pass: `license`, `code-style`, `pr-style`, `cppcheck`, `memory-monitor-check`, CircleCI `build`.
- Fail: `test_medium` 3/970 (job 158579), `test_sql` 92/16143 (job 158581), `test_plcsql` 2/1260 (job 158580). CI was not rerun.
- 96 of the 97 failures differ from the answer only in number formatting (every diff line compared after parsing the numbers, relative tolerance 2e-5): all medium and SQL failures and `_01_general_serial`. The failed tests and messages match those of #9092, which changes only the CI configuration. #9092 attributes the medium and SQL failures to cubrid-testtools#820.
- The other failure, `cbrd-27633/05`, is a PL/CSQL syntax error (`-889`). Its cause is an inference: the author of cubrid-testcases#4155 states that this case fails until #8479 is merged. It was not checked with #8479 applied, and it is missing from the stored results of #9092.
- Correction: #9092 attributes both PL/CSQL failures to CBRD-27584. That does not hold for `_01_general_serial`, which is a number format difference.
- Authorization: on 2026-12-28 the user approved adding the CI failure causes to the PR body (with `cbrd-27633/05` marked as an inference), the ready transition, and the review request to `hornetmj`. No CI rerun and no merge.
