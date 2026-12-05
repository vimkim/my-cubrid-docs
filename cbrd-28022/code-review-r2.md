# Code review, round 2: PR #8964 (CBRD-28022), release vacuum heap pages before the OOS reclaim

Goal: re-review [CUBRID/cubrid#8964](https://github.com/CUBRID/cubrid/pull/8964) at its new head for the `cubrid-pr-flow` review gate (attempt 2). The scope is the incremental commit `1bcdb2b57b`, which answers the five minor items of [round 1](code-review.md) (head `13caf84f89`). It is checked against the whole PR for regressions.

**Result: changes required.** The new test case `OosRealVacuumReclaimHoldReusable.HomePageRemovedWhileTheReclaimRunsEndsTheJobCleanly` fails at its last assertion in every run (T-1, P2):
- 6 of 6 reviewer runs failed, plus 1 of 1 coordinator replay.
- Every step up to that point works. Vacuum releases the home page, the test removes the page, the job sees it gone, and the block completes. The failure is the test's final predicate: `vacuum_is_mvccid_vacuumed (delete_mvccid)` cannot become true until a later log block is vacuumed, so it never passes here.
- When the case fails, it leaves the shared `unittestdb` in a state that makes 21 later ctest entries abort (T-2, P3).

The engine change in `1bcdb2b57b` is correct for the case it targets:
- The re-fix now tolerates a deallocated home page (R-1 fixed).
- A red check shows the new case aborts on the round-1 re-fix and gets past it with the fix.
- The new crash-recovery test passes 7 of 7.

One related robustness risk remains source-only (R-2). The same rerun-plus-delete-block schedule can also end with the other job setting the page's vacuum status to NONE without removing the page. The debug safe guard at `vacuum.c:1916` would then fire. Release builds are unaffected. Like R-1 in round 1, R-2 is listed as a non-blocking item.

| Item | Value |
|---|---|
| Verdict | `changes-required` |
| Follow-up review required | yes, but only the delta review of the T-1 fix, which the next gate round does. No unresolved material risk remains (`follow_up_required: false` in `verdict.json`). |
| Repository | CUBRID/cubrid, PR #8964 (Draft), base `develop` |
| Base / merge base | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` (same commit; `develop` has since moved to `7c02f03bcb`) |
| Head | `1bcdb2b57b7618ba3b487a96792a020e6ef63858` (commits `13caf84f89`, `1bcdb2b57b`) |
| Previous reviewed head | `13caf84f897153a8956efa6995de523ec6f6955f` ([round-1 report](code-review.md)) |
| Incremental | `git diff 13caf84f897153a8956efa6995de523ec6f6955f 1bcdb2b57b7618ba3b487a96792a020e6ef63858`: 7 files, +429/-27, sha256 `f670d2c74175a3c71d8295697d795422475dc2f262be8bce5f5668d9c5d0565a` |
| Full comparison | `git diff a76b0c0f689b3148eb70d63901817872bfbdd3ce 1bcdb2b57b7618ba3b487a96792a020e6ef63858`: 11 files, +874/-30, sha256 `0bd574e793ebee93ef41ae7eda2e4ef98d5d05f86f207ffc70c2db122980a5dd` |
| TC PRs | [CUBRID/cubrid-testcases#4742](https://github.com/CUBRID/cubrid-testcases/pull/4742) (`4ddc5cb713`, 0 files), [CUBRID/cubrid-testcases-private-ex#5471](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5471) (`5059ebbe85`, 0 files) |
| Review date | 2026-12-05 (Asia/Seoul) |
| Coverage | [code-review-r2-coverage.md](code-review-r2-coverage.md) |

## What changed since round 1

| Round-1 item | Change in `1bcdb2b57b` | Status |
|---|---|---|
| R-1: plain `OLD_PAGE` re-fix after the reclaim | [`vacuum_heap_commit_oos_sysop`](https://github.com/CUBRID/cubrid/blob/1bcdb2b57b7618ba3b487a96792a020e6ef63858/src/query/vacuum.c#L2863-L2896) re-fixes with `pgbuf_fix_if_not_deallocated`, unfixes a page that is no longer `PAGE_HEAP`, and returns `NO_ERROR` with `home_page == NULL`. [`vacuum_heap_page`](https://github.com/CUBRID/cubrid/blob/1bcdb2b57b7618ba3b487a96792a020e6ef63858/src/query/vacuum.c#L1893-L1897) ends the job when the page is gone. | Fixed for the deallocated outcome (red check below). R-2 covers the not-deallocated outcome of the same schedule. |
| RCV-1: comment overclaimed that START_POSTPONE is final | `log_sysop_commit_and_release` parameter text, the `log_sysop_do_postpone` comment, and the `LOG_SYSOP_RELEASE_FUNC` comment now say a crash before the record is durable still undoes the sysop, and that only page latches may be released. | Fixed where edited. Three summary comments still use the old wording (RCV-2). |
| SS-3: no slot reuse during the hold, no crash test | New ctest `test_oos_server_vacuum_crash_recovery` (`OosServerVacuumCrashRecovery`) and the new Reusable case. | Crash test valid and passing. Reusable case fails (T-1). |
| Nit: stale SA-mode checkpoint comment | Rewritten. | Fixed |
| Nit: `vacuum_oos.hpp` includes `log_manager.h` | The include is removed and the function-pointer type is spelled out. | Fixed: the type is identical, and every includer compiles in debug and in release `-Werror`. |

## Confirmed findings

### T-1 [P2] The new Reusable test case fails at its final predicate

- **Location:** [`unit_tests/oos/test_oos_real_vacuum_server.cpp:2611`](https://github.com/CUBRID/cubrid/blob/1bcdb2b57b7618ba3b487a96792a020e6ef63858/unit_tests/oos/test_oos_real_vacuum_server.cpp#L2611), ctest `test_oos_real_vacuum_reclaim_hold`.
- **Failure:**
  ```
  test_oos_real_vacuum_server.cpp:2611: Failure
  Value of: wait_for_vacuum ([delete_mvccid] { return vacuum_is_mvccid_vacuumed (delete_mvccid); }, 30)
    Actual: false
  Expected: true
  vacuum did not finish the job of the deleted row
  ```
  The ctest entry then ends with `SIGTRAP***Exception` after about 32 s (`break_on_failure`). The two older cases in the same entry pass, but the entry is red.
- **Why:**
  - `vacuum_is_mvccid_vacuumed (id)` is `id < vacuum_Data.oldest_unvacuumed_mvccid`.
  - After the delete's block is vacuumed, the oldest remaining vacuum-data entry is the next block. Its `oldest_visible_mvccid` equals the delete MVCCID. A gdb capture at the failure shows `delete_mvccid=7` and `oldest_unvacuumed_mvccid=7`, with the worker idle.
  - The engine had finished the job. The vacuum log shows `Heap page 0|5314 was deallocated while its OOS reclaim ran.`, `Processing log block 45 is complete`, and `Consumed from finished job queue 45`.
  - The predicate waits on a value that moves only when a later block is vacuumed.
- **Evidence:**
  - The systems reviewer saw 6 of 6 failures at load averages from 9 to about 40, with gdb and vacuum-log captures.
  - Coordinator replay at load average 5.4 failed the same way. Command: `run_ctest.sh … -R '^test_oos_real_vacuum_reclaim_hold$' -V --output-on-failure`; result `67% tests passed, 1 tests failed out of 3`, exit 8.
  - The install and the test binary were checked to be built from the pinned head: clean tree, and binaries newer than the restored sources.
- **Counter-experiment:** replacing only that assertion with a non-asserting 3 s wait makes all three cases pass (Reusable in 3347 ms). The rest of the case is sound.
- **Attribution:** introduced by `1bcdb2b57b` (new test). Engine behavior is correct.
- **Fix direction:** wait for something that becomes true when the job ends:
  - the first vacuum-data block id moving past the delete's block;
  - the finished-job queue consuming that block;
  - or an explicit log-block boundary followed by a later vacuumed block before checking `vacuum_is_mvccid_vacuumed`.

  Then run the entry several times under load.

### T-2 [P3] A failure of the Reusable case breaks the later OOS ctest entries in the same run

- **Location:** the same case. It trips the pre-existing assertion [`vacuum.c:1746`](https://github.com/CUBRID/cubrid/blob/1bcdb2b57b7618ba3b487a96792a020e6ef63858/src/query/vacuum.c#L1746) (`assert (n_heap_objects == 1)`) on the next boot.
- **Failure:**
  - The test thread removes the home page itself with `heap_remove_page_on_vacuum`, while the page's status is UNKNOWN, which no vacuum worker would do.
  - On failure the process dies before vacuum data records the delete's block as done.
  - The next process on the shared `unittestdb` reruns that block as interrupted with two objects on the removed page, and aborts.
  - Full `ctest` had 25 of 84 failures. Without `reclaim_hold` it had 3 of 83, all environmental, explained below.
- **Evidence:**
  - Systems reviewer: `ctest_full.log`, `ctest_full_excl_hold.log` and `gdb_reusable.log`.
  - Coordinator replay `-R '^(test_oos_real_vacuum_reclaim_hold|test_oos_sql_crud)$' -j1`: `test_oos_sql_crud` aborts with `vacuum.c:1746: … Assertion 'n_heap_objects == 1' failed`, exit 8.
  - With T-1's predicate relaxed, the same DB runs `test_oos_sql_crud` and `test_oos_update_reuse_write` cleanly afterwards.
- **Attribution:** caused by the new test's removal that bypasses the page-status protocol, combined with its failure. The assertion is not introduced.
- **Fix direction:** give the case its own database or fixture, or finish vacuum of the block before any expectation can stop the process.

## Non-blocking items

- **R-2 (unverified, source-only, debug assertion).** This is the other outcome of R-1's schedule.
  - Setup: A reruns an interrupted block. Interruption comes from a crash, a runtime OOS deferral (`vacuum_is_oos_deferral`, `vacuum.c:4231`) or OOM. A removes OOS row r on page P and releases P at START_POSTPONE.
  - During A's reclaim, C, the job of r's delete block, runs on P. C finds the slot empty and sets P's status from ONCE to NONE, but keeps P: P holds other rows, the heap does not reuse slots, or the removal backs off.
  - A re-fixes P and reaches the safe guard [`vacuum.c:1916`](https://github.com/CUBRID/cubrid/blob/1bcdb2b57b7618ba3b487a96792a020e6ef63858/src/query/vacuum.c#L1916) `assert (status != NONE || (was_interrupted && n_vacuumed == 0))` with `n_vacuumed == 1`, so a debug server aborts.
  - Variants that reach the same path: P re-fixed while C's dealloc postpone is still pending (`NOT_IN_HEAP`, still `PAGE_HEAP`), or P reallocated as a heap page during the window.
  - Before the PR, A held P from the removal through the status check, so this could not happen.
  - Release: the NONE/interrupted branch runs, and in the in-flight variant tries a redundant `heap_remove_page_on_vacuum`. That gives up when its ordered refix fails, so there is no data loss or chain corruption.
  - Evidence: level 3 source schedule from the recovery/concurrency reviewer (opus), independently flagged as a reallocation variant by the systems reviewer (sonnet, F-3). The coordinator checked the guard, `n_vacuumed`, and the runtime interruption sources. No reproduction was attempted.
  - Fix direction:
    - In `vacuum_heap_commit_oos_sysop`, treat a re-fixed page that is `heap_page_is_not_in_heap` as gone.
    - Relax the safe guard after an OOS re-fix (for example `NONE ⇒ was_interrupted`) with a comment.
    - Widen the commit-message claim to cover both outcomes.
- **RCV-2 (comments).** Three comments still say the sysop is final, or can no longer be rolled back, at `LOG_SYSOP_START_POSTPONE`, without "once it is durable":
  - [`log_manager.c:4220-4222`](https://github.com/CUBRID/cubrid/blob/1bcdb2b57b7618ba3b487a96792a020e6ef63858/src/transaction/log_manager.c#L4220-L4222), which contradicts the corrected paragraph below it;
  - [`vacuum.c:2690`](https://github.com/CUBRID/cubrid/blob/1bcdb2b57b7618ba3b487a96792a020e6ef63858/src/query/vacuum.c#L2690);
  - [`vacuum.c:2856-2858`](https://github.com/CUBRID/cubrid/blob/1bcdb2b57b7618ba3b487a96792a020e6ef63858/src/query/vacuum.c#L2856-L2858).
- **T-3 (test scope).** The Reusable case covers less than the commit message and code comment describe:
  - Its worker is a first-run job (`was_interrupted=false` in the red-check backtrace). The test thread removes the page out of protocol (status UNKNOWN). The case shows that the guard works, not that the described state occurs, and it cannot detect R-2.
  - It discriminates only on debug builds. Under round-1 code, release builds logged an error and still finished the block.
  - Its conditional write-latch attempt on the home page can fail spuriously, for example while a flusher holds a read latch.
  - In the crash test, the child's unconditional header fix has no timeout in the parent's `wait_child`, so a regression would hang until the ctest TIMEOUT (60 s) instead of failing fast.

## Safety facts and effects outside the diff

| Effect | Safety fact | Owner, evidence | Level |
|---|---|---|---|
| Re-fix of a deallocated home page | `pgbuf_fix_if_not_deallocated` returns `NO_ERROR` with `*page == NULL` for an unreserved sector or `PAGE_UNKNOWN`, clears the `ER_PB_BAD_PAGEID` warning, and does not assert. Other failures return an error with `*page == NULL`. | Both reviewers, `page_buffer.c:16518-16582`, `:2609-2620` | 2 |
| `goto end` with `home_page == NULL` loses no logged state | Before an OOS sysop, `vacuum_heap_page_log_and_reset (…, false, false)` logs and resets pending bulk slots. The OOS paths never add to `n_bulk_vacuumed`, so skipping the final log-and-reset drops nothing. The emptied-OOS-page reclaim still runs, because `error_code == NO_ERROR`. | Both reviewers, `vacuum.c:2630-2633`, `:2812`, `:2018-2033` | 2, plus 4 for the block completing in the vacuum log |
| Red check | With the round-1 `pgbuf_fix (OLD_PAGE)` restored, the Reusable case aborts at `page_buffer.c:2604` (`assert (false)`). Backtrace: `vacuum_heap_commit_oos_sysop` (`vacuum.c:2875`) ← `vacuum_heap_record` ← `vacuum_heap_page (n_heap_objects=2, was_interrupted=false)`. | Systems, `ctest_hold_RED.log`, `gdb_red.log` | 4 |
| Page reused as a file-table page | Unfixed and treated as gone. The worker holds no latch at the re-fix, so the WRITE wait cannot deadlock. | Both reviewers | 2-3 |
| Restart after a crash with durable START_POSTPONE and a committed INSERT that reused the freed slot | Restart finishes the postpone, keeps the committed row and leaves the OOS chains unreadable. The INSERT commit flushes the log through its commit record (`async_commit` defaults to off), so START_POSTPONE is durable before `_Exit`. | Recovery (validity), systems (7 of 7 passes) | 4 |
| Crash with START_POSTPONE appended but not durable | Restart undoes the sysop. Any reuse of the slot is logged after START_POSTPONE, so WAL keeps it off the disk until the record is durable. | Round-1 source argument and TLA+ abstraction; not re-executed | 3 |
| HA | Not applicable. The incremental changes comments, one fix variant and tests; log records and their order are unchanged. | Coordinator | 2 |
| Performance | One `pgbuf_fix` became `pgbuf_fix_if_not_deallocated`, which adds a sector-reservation check per OOS row removal. No new I/O. Not measured. | Coordinator | 2 |

## Coverage and verification

Shared challenge Q1: is every continuation after `vacuum_heap_commit_oos_sysop` returns `NO_ERROR` correct when the home page was (a) deallocated, (b) reallocated as a heap page, or (c) reused as a file-table page? It was given to the recovery/concurrency reviewer (opus) and the systems reviewer (sonnet), who answered independently:
- Both reviewers found (a) and (c) correct.
- On (b), both found that the re-fix accepts any `PAGE_HEAP` page.
  - Opus traced the concrete not-deallocated schedule (R-2) and said it was reachable.
  - Sonnet found no protocol-conformant interleaving for the reallocation variant.
- R-2 keeps the reachable schedule as an unverified item.

| Check | Revision and configuration | Result | Artifact |
|---|---|---|---|
| `direnv exec . just configure-build-and-install` | head, `debug_gcc` | exit 0, no compiler warnings | systems `build1.log` |
| ctest `^test_oos_real_vacuum_reclaim_hold$ -V` | head | **fail** at `:2611`, 6 of 6 (systems), 1 of 1 (coordinator replay) | `ctest_hold_*.log`, `coordinator/replay-hold-1.log` |
| ctest `^test_oos_server_vacuum_crash_recovery$` (incl. `--repeat until-fail:5`) | head | pass, 7 of 7 across runs | `ctest_crash_*.log` |
| ctest `oos.*vacuum` | head | 13 of 14 pass; only `reclaim_hold` fails | `ctest_vacuum_all.log` |
| Full ctest | head | 25 of 84 fail (cascade from T-2) | `ctest_full.log` |
| Full ctest `-E reclaim_hold` | head | 80 of 83 pass; the 3 `test_oos_concurrent_insert_*` time out because a `cub_master` from the same user's CBRD-27791 worktree holds port 1523 (`Address already in use`) | `ctest_full_excl_hold.log` |
| Cascade replay `reclaim_hold` + `test_oos_sql_crud`, `-j1` | head | `test_oos_sql_crud` aborts at `vacuum.c:1746` | `coordinator/replay-cascade.log` |
| Red check: round-1 re-fix restored | head + temporary edit, reverted and rebuilt | Reusable case aborts at `page_buffer.c:2604` | `ctest_hold_RED.log`, `gdb_red.log` |
| Release compile `release_gcc_unit` (`-O2 -DNDEBUG -Werror`), SA and SERVER objects plus 4 test objects | head | exit 0, no warnings | `rel_compile.log` |
| `codestyle.sh` (GNU indent 2.2.11, astyle 3.1) on copies | head | 0 diff lines | `style/` |
| `cubrid-static-check a76b0c0f68 1bcdb2b57b` | full PR | 0 new cppcheck, clang-tidy or CPD findings; no complexity flag (`vacuum_heap_page` CCN 48 → 49) | `coordinator/static-check.md` |
| `cubrid-tc-rules-check` | see the TC section | exit 0 for both repositories | `coordinator/tc-rules-check.txt` |

Not run:
- the R-2 schedule;
- a crash before START_POSTPONE becomes durable (round-1 source and model argument only);
- the TLA+ model (the incremental does not move the release point, and R-2 concerns page-status logic outside the model);
- release-build test runs;
- the three port-bound concurrent-insert tests with port 1523 free.

## Linked TC PRs

I read the rulebooks first:
- `cubrid-testcases` `origin/develop` `c0e3b6aa9`: `AGENTS.md`, `sql/AGENTS.md`, `sql/rules/test-perspectives.md`, `sql/rules/writing-rules.md`.
- `cubrid-testcases-private-ex`: `shell/AGENTS.md` and `shell/rules/*.md`.

Checker output:

```
$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 8964 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8964 (4ddc5cb713) vs origin/develop (merge-base 8cb80a6046)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases-private-ex/develop --pr 8964 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8964 (5059ebbe85) vs origin/develop (merge-base c639862082)
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

Judgment:
- Both TC PRs change no file, so there is no label, Coverage line, placement or answer file to judge.
- The private-ex warning only says that repository has no SQL rulebook, which is expected for a shell testcase repository. It is not a breach.
- No SQL or shell testcase is needed. The bug path needs a vacuum worker held inside the reclaim postpone, and only the engine ctest hooks can do that.
- The rulebooks say to close an unchanged Draft TC PR. The user's personal CUBRID policy overrides that: both stay open until `/cubrid-pr-merge`.

## Dropped and merged candidates

- **Recovery/concurrency (opus):** 3 candidates.
  - F1 became R-2.
  - F2 became RCV-2.
  - F3 merged into T-3.
- **Systems (sonnet):** 4 candidates.
  - F-1 became T-1, lowered from the proposed P1 to P2: the broken deliverable is a unit test, and engine behavior is correct.
  - F-2 became T-2, lowered from P2 to P3: it only shows up when the case fails.
  - F-3 merged into R-2, as the same root cause.
  - F-4 merged into T-3.
- **Rejected:**
  - skipped log-and-reset dropping slots, and the emptied-OOS reclaim being skipped (both disproven by source);
  - an assert in `pgbuf_fix_if_not_deallocated` (disproven by source);
  - a leak or double unfix on error;
  - deadlock on the re-fix;
  - the crash test passing through a vacuum rerun instead of restart recovery.

## Budget

- **Mode:** bounded. There was no absolute user budget and no hard cap, so overshoot was possible.
- **Agents:** 2.
  - Recovery/concurrency (opus): about 35 minutes, about 174k tokens reported, target 40 minutes, met.
  - Systems (sonnet): about 42 minutes, about 339k tokens reported, target 60 minutes, met.
- **Coordinator:** two replays, the static check, the TC checks and publication. Usage not measured.
- **Per-agent account usage:** unavailable.
