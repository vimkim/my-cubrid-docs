# CBRD-28151 PR context

- Ticket: CBRD-28151 (`Analysis`, Minor, Sub-task of CBRD-26482)
- Source: branch `CBRD-28151`, `SOURCE_COMMIT` `f6b5bbd9cf206b2fa5647f5b1da960614d81a4ff`, on `origin/develop` `5d86d4e3a3`. Push routing: `vk` (github.com/vimkim/cubrid). Pushed on 2026-12-23.
- Target: `CUBRID/cubrid`, base `develop`. Operation: created draft PR [#9455](https://github.com/CUBRID/cubrid/pull/9455), assignee `vimkim`.
- Title: `[CBRD-28151] Retry a failed apply info commit in applylogdb`
- Body: `cbrd-28151/pr-body.md`. Docs branch: `cbrd-28151-pr`, integration branch `main`.
- Testcases: none in either testcase repository. Every check needs fault injection, so all are in `unit_tests/log_applier`.
- Authorization: standing Draft PR authorization in `cubrid-vimkim.md` (2026-12-23) and the task request of the same day.

## Verification (local, 2026-12-23)

Final head `f6b5bbd9cf`:

- `debug_gcc` build and install: passed. That preset configures no ctest, so the applier tests ran from a separate tree with `UNIT_TEST_LOG_APPLIER=ON`: 4 of 4 passed.
- `cubrid-static-check origin/develop HEAD`: 0 new cppcheck, clang-tidy, or duplication findings, and no complexity flag.

The same change before the rebase onto `5d86d4e3a3` (`fe90d05d42`; the rebase brought only #9400, broker status):

- `release_gcc` `cubridcs`, `cubridcs_mc` and the applier tests: 4 of 4 passed. `-Wno-error=return-local-addr` was needed for the untouched `src/object/object_domain.c` on GCC 11.5. `log_applier.c` also compiled with the unmodified preset flags.
- `test_log_applier_apply_info` repeated 48 times, 12 at a time: no failure.
- Local workaround: Catch2 v2.11.3 does not compile with this host's glibc (`MINSIGSTKSZ` is not constant). The downloaded header was edited in the build tree only.
- Two-node HA in containers, debug build, `ha_applylogdb_max_commit_interval_in_msecs=1000`. gdb made one `db_commit_transaction ()` called from `la_apply_info_store ()` return -72:

| Build | Row inserted after 5 s idle | `fail_counter` | Idle master-side `commit_counter` per second (one 15 s sample) |
| --- | --- | --- | --- |
| Before (`637375a93c`) | not on the slave after 12 s (36 s in an earlier run) | 0 | 0.70 |
| After, with the thread | on the slave after 2 s | 1 | 0.89 |
| After, thread start made to fail | on the slave after 1 s | 1 | 0.83 |

- After a 20,000-row batch and an idle master, the stored `committed_lsa` reached the last transaction in both "after" setups.

Not run: SQL, medium, and shell suites locally (left to `/run all`).

## Publication record

- 2026-12-23: draft PR #9455 created at head `f6b5bbd9cf`; the published body equals `pr-body.md`. JIRA was already `Analysis`, so no transition ran.
- The empty `tc/pr-9455` testcase PRs are left to the bot.
