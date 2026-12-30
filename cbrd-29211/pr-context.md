# CBRD-29211 PR context

- Ticket: CBRD-29211. Operation: create a draft PR.
- Source: vimkim/cubrid, branch CBRD-29211, commit 51895fa33f775a6afd90a8bb3065075467810554. No remote branch before the push.
- Target: CUBRID/cubrid, base develop (merge base 5d86d4e3a3).
- Title: [CBRD-29211] Clear the bytes of a heap record that no column writes
- Docs: branch cbrd-29211-pr into main, files cbrd-29211/pr-body.md, pr-context.md, README.md.
- Operations: push the source branch to the personal fork, create the draft PR assigned to vimkim, JIRA already in Analysis (no transition).
- Authorization: the user's request of 2026-12-23 gives standing approval for the push, the draft PR and the hand-off.
- 2026-12-30 update: clarified DOC-1 scope in `pr-body.md` for Open PR #9461 (head `51895fa33f`, no source push) per user instruction after self-review (`attempt=7`, `passed_with_minors`).

## Evidence (2026-12-23)

- Natural reproduction, optdebug, 8 databases x 30 csql -S processes: 443 of 5056 partial records had 24 bytes before the change, 0 of 5056 after it. The extra range lay in the bound-bit word (row bytes 68..71) in all 443.
- cbrd_28802.sh, fixed optdebug engine: 20 of 20 checks OK.
- test_oos_sql_record_padding: fails without the change and passes with it, in debug and in release.
- Full debug ctest: 5 of 108 failed. test_oos_vacuum_server (CBRD-29089) and test_oos_concurrent_insert_1..3 (60 s limit, then "already running") also fail without the change. test_oos_real_vacuum_latch_timeout_backoff measured 949 ms against a limit of 950 ms and passed when run again.
- Static analysis of the change: no new cppcheck, clang-tidy or duplication finding; complexity of the changed function 12 to 13.
- Local GCC 11.5 release build: -Werror stops on object_domain.c (return-local-addr) and test_oos_sql_visible_version.cpp (sign-compare), both untouched here. The first was demoted in the local cache only; the second was not built.
- Not measured: the cost of the memset per row.
- Check 17 of cbrd_28802.sh (core in vacuum_data::set_last_blockid): 36 rounds of killing csql -S and booting again did not reproduce it.
