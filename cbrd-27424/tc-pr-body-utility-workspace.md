# Draft: TC PR body for the cbrd_26659_utility workspace checks (CBRD-27424)

Status: published 2026-12-10 as the body of CUBRID/cubrid-testcases-private-ex#5704 (Korean version: `tc-pr-body.md`; carrier PR CUBRID/cubrid#9139 body: `tc-carrier-pr-body.md`). Originally a local draft. Created 2026-12-10 (Asia/Seoul) for the guava OOS TC coverage work
([CBRD-28817](https://jira.cubrid.org/browse/CBRD-28817)). The text between the two rules below is
the proposed body of the `CUBRID/cubrid-testcases-private-ex` TC PR.

Identities used by the body:

- TC commit `3a23fd60bcedb84581b682d04cc99cb1820ac7cf` on local branch `CBRD-27424-tc`, based on
  private-ex `origin/develop` `d7c93697c`.
- Engine with the fix: CUBRID `develop` `dd84074ab8` (the fix came in through squash `68a9c7766`,
  `[CBRD-26357]` #7990, which carried PR #7925 and PR #7927 of `feature/oos-merge`).
- Engine without the fix: local commit `b602668f00` on `dd84074ab8`, marked `LOCAL ONLY (never push)`.
  It disables the copy-area/workspace branch of `locator_finalize_oos_record ()` in `SA_MODE` only.

Publication path: a TC-only change to `develop` goes through a CI-carrier draft engine PR and its
`tc/pr-<N>` branch (cubrid-common testcase lifecycle). The PR title, the carrier PR number and the
reviewer are filled in at that time. Nothing here is pushed or posted yet.

---

https://jira.cubrid.org/browse/CBRD-27424

Title: `[CBRD-27424] Check OOS of csql workspace writes in cbrd_26659_utility`

## Why

QA found that the existing TC `shell/_40_guava/cbrd_26659/cbrd_26659_utility` covers only part of
CBRD-27424. CBRD-27424 sends two standalone writes through the OOS placement rule:

1. `cubrid loaddb -S`. The TC already covered this (checks 29-40).
2. CSQL writes that the client workspace flushes: `INSERT ... VALUES` with
   `insert_execution_mode=0`, and an `UPDATE` that a row trigger sends through the workspace. No
   TC covered this.

Before the fix, `csql -S` stored these values inline. The values matched, but no row had HAS_OOS
and the table had no OOS file. Checking only the values therefore passes without the fix.

## What changes

One commit, `Revise testcase for cbrd_26659_utility: check OOS of client workspace writes (CBRD-27424)`:

- `cbrd_26659_utility.sh`: new checks 41-48, after the existing flow. In CS mode (`u_ws_c`, server
  running) and then in SA mode (`u_ws_s`, `csql -S`, server stopped), the TC:
  - runs `SET SYSTEM PARAMETERS 'insert_execution_mode=0'` and checks that `;get` prints
    `insert_execution_mode=0` and that the 3 INSERTs succeed (41, 45);
  - compares values (length and MD5), HAS_OOS of each row and the OOS chunk count with
    `cbrd_26659_utility_ws_insert.answer`: 5 chunks (42, 46);
  - creates a `BEFORE UPDATE` row trigger, grows the small row to 5107 bytes, and checks that the
    trigger fired once (43, 47);
  - compares with `cbrd_26659_utility_ws_update.answer`: that row now has HAS_OOS, 6 chunks (44, 48).
- Two new answer files. The table name in the `SHOW HEAP OOS` output is masked to `u_ws_?`, so both
  modes share one answer file.
- Checks 1-40 and their answer files are unchanged.

The SQL stays in heredocs, as in the rest of this flow TC.

## Verification

All runs used native cubrid-testkit focused runs (contained slot, `shell_ci.conf`, one case), CTP
`3c2e99197`, with TC commit `3a23fd60b`.

| Engine | Build | Result | Run time |
| --- | --- | --- | --- |
| develop `dd84074ab8` (with the fix) | debug | 48/48 OK | 84 s |
| develop `dd84074ab8` (with the fix) | release | 48/48 OK | 66 s |
| `dd84074ab8` + local revert of the SA workspace OOS preparation | debug | 38 OK, 10 NOK | 84 s |

On the build without the fix, these checks fail:

- 30-33: `loaddb -S` (the existing checks: answer mismatch and no OOS file in `diagdb -d 2`);
- 36-39: `loaddb -S --no-logging` (the existing checks, same reason);
- 46 and 48: the new SA workspace checks (HAS_OOS 0 and no OOS file after INSERT and after UPDATE).

All CS checks, including the new 41-44, stay OK on that build. This is expected, because the local
revert changes only `SA_MODE`. Checks 45 and 47 stay OK because they only show that the parameter
took effect and that the trigger fired.

Shell TC rules: `cubrid-tc-rules-check` does not check shell TCs yet (3 files skipped, 0 errors).
The change was reviewed by hand against `shell/rules/writing-rules.md`: the SQL is in heredocs,
command substitutions are stored in variables before `[ ]`, and each `write_nok` gets the log file.

---
