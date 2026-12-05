# CBRD-28022 PR #8964 code review, round 4 (ee54fcb653)

- PR: https://github.com/CUBRID/cubrid/pull/8964 (vimkim, `CBRD-28022` → `develop`)
- Head: `ee54fcb6538a4cdaa8b0b05b381007ad930e66e2`
- Base and merge base: `7c02f03bcbb62165edde8970b5f4dce16ea41f6a`
- Previous round: `d1356339bbcad489d7ed6866eacbc8dcc0c23f67` ([code-review-r3.md](code-review-r3.md))
- Comparison: `git diff 7c02f03bcbb62165edde8970b5f4dce16ea41f6a ee54fcb6538a4cdaa8b0b05b381007ad930e66e2`. That is 11 files, +1070/-34. The patch SHA-256 is `08044a74…5a82`.
- Incremental: `git diff d1356339bb ee54fcb653`. That is 3 files, +164/-7. The SHA-256 is `717d4f27…58d8`.
- Gate: cubrid-pr-flow review attempt 2

## Verdict

**No confirmed findings** (`no-confirmed-findings`). Blocking count: 0. No follow-up review is required.

The new commit fixes R-2, the risk that round 3 carried over. R-2 was a debug assertion at `vacuum.c:1916` that could fire after the OOS reclaim re-fixed the home page. I replayed it in both directions:

- **Pinned head:** the new ctest passes 6 of 6 runs.
- **Same head with `vacuum.c` from `d1356339bb`:** the new ctest stops at `vacuum.c:1916`.

The engine change affects only a counter that debug assertions read, so release builds behave the same. Rounds 1-3 left non-blocking items. The new commit does not touch them, and they stay open as minor findings. This round adds one optional nit.

## Status of earlier findings

| ID | Round | Status at ee54fcb653 | Evidence |
|---|---|---|---|
| R-2 (unverified risk, debug only): the safe guard at `vacuum.c:1916` fires after the OOS re-fix when another worker set the page to NONE | r2, r3 | **Fixed.** I confirmed it by replay. | `coordinator/ctest-new-without-fix.log` shows the assertion on the reverted build. `coordinator/ctest-new-repeat6.log` shows 6 of 6 passes on the pinned head. |
| S-1 (P3): `OosRealVacuumReclaimHoldReusable` can still poison `unittestdb` on some failure paths | r3 | Unchanged. The test is not touched. | `incremental.diff` |
| S-2 (nit): the 50 s `wait_child` cap and the 60 s ctest TIMEOUT | r3 | Unchanged | — |
| S-3 (nit): the comment at `vacuum.c:2700` says "undoes"; "loses" is accurate | r3 | Unchanged | — |
| S-4 (nit): the wait comment in the Reusable test | r3 | Unchanged | — |

The rebase is unchanged. The base is still `7c02f03bcb`, and the first three commits keep their SHAs. Earlier rounds' coverage of those commits therefore carries over.

## Incremental review

### `vacuum_heap_record`: reset `n_vacuumed` after a removal with OOS values

```c
if (has_oos)
  helper->n_vacuumed = 0;   /* the home page was released and fixed again */
else
  helper->n_vacuumed++;
```

**Readers.** `helper.n_vacuumed` is read only by two debug assertions in `vacuum_heap_page`:

- `vacuum.c:1916`: `status != NONE || (was_interrupted && n_vacuumed == 0)`;
- `vacuum.c:1934`: `n_vacuumed <= 1`.

Nothing else reads it. A search of `src/` finds no other use, and no logging or perf macro uses it. Release builds are therefore unchanged. WAL, page status transitions, and page removal do not depend on it.

**Count semantics.** `has_oos` covers OOS-bearing REC_HOME and REC_RELOCATION. Both paths call `vacuum_heap_commit_oos_sysop`, which:

- releases the home page, and the forward page if there is one, once `LOG_SYSOP_START_POSTPONE` is appended;
- fixes the home page again.

So "records vacuumed since the last fix of the home page" is the right meaning for the assertion. Records that are dropped from the count lose nothing:

- **Bulk slots from earlier records:** `vacuum_heap_page_log_and_reset` logs them before `log_sysop_start`, at `vacuum.c:2634-2639`.
- **The OOS record itself:** it is logged inside the committed sysop.

**Concurrent interleaving that motivates it.** Worker A reruns an interrupted block whose threshold covers the delete, so A removes the row. A then releases the page for the reclaim. Worker B runs the delete's own block and does not find the record, because the slot is already vacuumed (default branch). B sees ONCE with `!was_interrupted` and sets NONE. When A fixes the page again, it sees NONE with `was_interrupted`:

- it takes the "already finished" branch;
- it leaves the status unchanged;
- if the page is now empty, it may try `heap_remove_page_on_vacuum`. The pre-PR code takes the same branch when a crash rerun finds a page already set to NONE.

If B removed the page instead, round 2's `pgbuf_fix_if_not_deallocated` path covers it: A's fix returns NULL, then `goto end`.

**Assertion strength.** For a worker that is not rerunning an interrupted block, the assertion at 1916 is unchanged: NONE still trips it, whatever the count. It is relaxed only for an interrupted rerun after an OOS removal. That is exactly the case where another worker can legitimately change the status while the page is released. See N-1 for the residual narrowing.

### New test `OosRealVacuumHeaderHeldReclaimHold.InterruptedRerunFindsThePageFinishedAfterTheReclaim`

The test sets up the scenario in three steps:

1. A held heap header makes the first run of the delete's block fail its OOS file lookup, which turns the block into an interrupted block.
2. The rerun holds in the reclaim, using the `OosRealVacuumReclaimHold` hook, which is now public.
3. The test thread does what worker B does: ONCE becomes NONE, unlogged. That is acceptable because this case never crashes.

The printed trace in every run was `page status 1 before the other worker, 0 after the job`. The waits run before the EXPECTs, so the order follows round 3's pattern. The case does not remove pages, so the cascade behind S-1 does not apply to it.

The ctest entry reuses `OOS_HEADER_HELD_ENV` and the `OOS_DB` fixture with RUN_SERIAL. Like its sibling latch_timeout tests, it takes `CUBRID`, `CUBRID_DATABASES` and `PATH` from the calling environment. That is not a new pattern.

## New minor finding

- **N-1 (nit, optional):** the reset also suppresses the safe guard in one case: an interrupted rerun that removes an OOS row from a page whose status was *already* NONE before the release. That state is inconsistent, and the pre-PR assertion would have caught it with `n_vacuumed == 1`. One way to keep that check is to read the page vacuum status before `vacuum_heap_commit_oos_sysop`. The counter would then be reset only when the status after the re-fix differs; otherwise it would be incremented. This is debug-only and not required.

## Verification

| Check | Result | Log (run dir) |
|---|---|---|
| Debug build (`debug_gcc`) at ee54fcb653, install | EXIT 0 | `coordinator/build.log`, `reconfigure.log` |
| `test_oos_real_vacuum_latch_timeout_reclaim_hold` ×6 (load average 67-119) | 6/6 pass | `coordinator/ctest-new-repeat6.log` |
| Same test with `vacuum.c` from d1356339bb (temporary, then restored and rebuilt) | Aborts at `vacuum.c:1916` assertion | `coordinator/build-revert.log`, `ctest-new-without-fix.log`, `build-restore.log` |
| `oos.*vacuum|oos_server_crash|oos_server_vacuum_crash` | 16/16 pass | `coordinator/ctest-oos-vacuum.log` |
| Full ctest | 82/85. The 3 `test_oos_concurrent_insert_*` timeouts are environmental: `start.err` shows `Address already in use`, because `cub_master` pid 1074661 from another worktree holds port 1523, as in rounds 2-3 | `coordinator/ctest-full.log` |
| `cubrid-static-check 7c02f03bcb ee54fcb653` | 0 new cppcheck, clang-tidy, or duplicated-code findings; no flagged complexity growth (`vacuum_heap_record` CCN 17 → 21, `vacuum_heap_page` 48 → 49 over the whole PR) | `coordinator/static-check.md` |

The ctest wrapper (`coordinator/run_ctest.sh`) mirrors `just core::ctest`, adds a `-R` filter, and exports `CUBRID_DATABASES`, `PATH` and `LD_LIBRARY_PATH` as in earlier rounds. Without the exports, the test DB fixture or the server boot fails (`ER_CFG_NO_FILE`). That failure comes from the environment, not from the PR.

## Testcase PRs

| Repository | PR | Head | Changed files | Checker |
|---|---|---|---|---|
| CUBRID/cubrid-testcases | #4742 (Draft) | b3e5202127 | 0 | exit 0, PASS 0 errors / 0 warnings |
| CUBRID/cubrid-testcases-private-ex | #5471 (Draft) | 079d538b38 | 0 | exit 0, PASS 0 errors / 1 warning (`rulebook-missing`: base has no `sql/rules/writing-rules.md`) |

The checker output is attached below. Neither TC PR changes any file, so there is nothing for the rulebooks to judge: no labels, Coverage lines, placement, or answers. The engine change is covered by unit and ctest tests in `unit_tests/oos`. A SQL or shell TC cannot set up the vacuum-worker interleaving deterministically. Following the user's policy, both TC PRs stay open until `/cubrid-pr-merge`.

```
## cubrid-testcases (PR #4742)
cubrid-tc-rules-check origin/tc/pr-8964 (b3e5202127) vs origin/develop (merge-base c0e3b6aa90)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
## cubrid-testcases-private-ex (PR #5471)
cubrid-tc-rules-check origin/tc/pr-8964 (079d538b38) vs origin/develop (merge-base 57e5665dbe)
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

## Coverage and limits

- **Reviewers:** the coordinator reviewed this round alone. The incremental is one engine hunk on a debug-only counter plus one test, so no specialist agents were launched. That means no independent second opinion this round. Earlier rounds' multi-reviewer coverage applies to the unchanged commits.
- **Not run:**
  - release-build tests;
  - the S-1 failure paths;
  - a natural two-worker interleaving with no test emulation. The test thread stands in for worker B.
- **Unreviewed:** the N-1 scenario. It is source-only and was not executed.
- **Budget:** about 30 minutes within the gate's 40-minute window. No hard cap was enforced besides the wall clock.

## Follow-up

None is required. S-1 to S-4 and N-1 are optional cleanups.
