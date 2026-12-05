# Code review: PR #8964 (CBRD-28022) at d1356339bb, after the round-2 fixes

Goal: an evidence-backed self-review of [CUBRID/cubrid#8964](https://github.com/CUBRID/cubrid/pull/8964) at head `d1356339bb` for the `cubrid-pr-flow` review gate (attempt 1 for this head). The PR was rebased onto `develop` `7c02f03bcb`.
- The two earlier commits are byte-identical to those reviewed in [round 1](code-review.md) and [round 2](code-review-r2.md): `git range-diff` shows `13caf84f89 = 9124c045a9` and `1bcdb2b57b = 4368a55b39`.
- The new commit `d1356339bb` answers round 2's findings: the T-1 wait, the T-2 ordering, the T-3 latch and child-wait timeouts, and the RCV-2 comments.

**Result: no confirmed findings.**
- **T-1:** the blocking finding of round 2 is fixed.
  - `OosRealVacuumReclaimHoldReusable` now closes one more log block before it waits for `vacuum_is_mvccid_vacuumed (delete_mvccid)`.
  - The ctest entry passes 11 of 11 runs at load averages up to 67.
  - The source argument for why the predicate now becomes true holds (level 2).
- **Rebase:** the rebased PR builds.
  - The OOS vacuum and crash-recovery tests pass.
  - Full ctest: 81 of 84 pass; only the 3 `test_oos_concurrent_insert_*` time out, because `cub_master` pid 1074661 (the same user's CBRD-27791 worktree) holds port 1523 and `start.err` of this run shows `Address already in use`. That is environmental, the same as rounds 1 and 2.
- **Left over:** three P3 or nit items in test code and one comment word, plus round 2's source-only R-2 risk, which this commit does not change. None of them blocks.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | no |
| Repository | CUBRID/cubrid, PR #8964 (Draft), base `develop` |
| Base / merge base | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` (same commit) |
| Head | `d1356339bbcad489d7ed6866eacbc8dcc0c23f67` (commits `9124c045a9`, `4368a55b39`, `d1356339bb`) |
| Comparison | `git diff 7c02f03bcbb62165edde8970b5f4dce16ea41f6a d1356339bbcad489d7ed6866eacbc8dcc0c23f67`: 11 files, +910/-31, sha256 `68ce91747351920b4e80c3f4786efb85fb73f64610e91c3ddeb9517ac5584b5b` |
| New commit | `git show d1356339bb`: 4 files, +53/-18. Engine files change comments only; the code changes are in two unit tests. |
| TC PRs | [CUBRID/cubrid-testcases#4742](https://github.com/CUBRID/cubrid-testcases/pull/4742) (`b3e5202127`, 0 files), [CUBRID/cubrid-testcases-private-ex#5471](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5471) (`079d538b38`, 0 files) |
| Review date | 2026-12-05 (Asia/Seoul) |
| Coverage | [code-review-r3-coverage.md](code-review-r3-coverage.md) |

## Round-2 items

| Item | Change in `d1356339bb` | Status |
|---|---|---|
| T-1 [P2]: the Reusable case's final wait never became true | Before that wait, `close_log_block_containing (filler_hfid, …, current_log_blockid ())` moves the log past one more block of filler rows. | **Fixed.** 11 of 11 runs pass (1 verbose + 10 `--repeat until-fail:10`), at load averages 43-67. Why it works: the next block's `oldest_visible_mvccid` exceeds `delete_mvccid`, because the global oldest visible MVCCID only grows and was already above `delete_mvccid` when the delete's block was dispatched (`vacuum.c:3519-3530`, `mvcc_table.cpp:671`). |
| T-2 [P3]: a failure left the shared `unittestdb` broken | Every wait now runs before any expectation can stop the process. | **Mostly fixed.** The failure observed in round 2 can no longer happen this way. Rarer paths remain (S-1). |
| T-3: a spurious failure of the conditional latch; crash-test child wait without a timeout | The latch is retried for 2 s. `wait_child` polls with `WNOHANG` and kills the child after 50 s. | Fixed. The 50 s cap does not always end the case before the 60 s ctest timeout (S-2, nit). |
| RCV-2: comments said the sysop is final at START_POSTPONE | `log_manager.c:4219-4222`, `vacuum.c:2690-2692` and `vacuum.c:2856-2860` now separate "no abort follows" from "restart still rolls it back until the record is durable". | Fixed. One word remains (S-3). |
| R-2 (unverified, source only): the debug safe guard at `vacuum.c:1916` after the OOS re-fix | Not changed by this commit. | Still open, non-blocking. See the [round-2 report](code-review-r2.md#non-blocking-items). |

## Findings

No confirmed P0-P3 defect. Non-blocking items:

- **S-1 (P3, source only): the T-2 test isolation is improved but not closed.**
  - Once the test has removed the home page (`removed == true`), the process can still stop before the vacuum of the delete's block is recorded durably as done:
    - an `ASSERT_*` inside the second `close_log_block_containing` fails ([`test_oos_real_vacuum_server.cpp:282-290`](https://github.com/CUBRID/cubrid/blob/d1356339bbcad489d7ed6866eacbc8dcc0c23f67/unit_tests/oos/test_oos_real_vacuum_server.cpp#L282-L290));
    - the `job_ended` wait times out;
    - ctest's 60 s TIMEOUT expires during the waits (up to about 50 s of waits in this case, inside one entry that runs three cases);
    - an EXPECT fails after `job_ended` but before a log flush covers the block's `RVVAC_DATA_FINISHED_BLOCKS` record (that record is appended, not flushed; `vacuum.c:5245-5249`).
  - Each path leads to the same `vacuum.c:1746` cascade on the next process.
  - Fix direction:
    - flush or commit (`flush_log_through_last_record ()`) after the waits and before the EXPECTs;
    - use non-fatal checks in that helper path;
    - or, better, give the case its own database.
- **S-2 (nit):** in `test_oos_server_crash_recovery.cpp`, the two children of a case run in sequence under one 60 s ctest TIMEOUT. The first child can take about 40 s, so a hung second child can hit the ctest timeout before `wait_child`'s 50 s cap reports `-2`. Only `OosServerVacuumCrashRecovery`'s second message names `-2`.
- **S-3 (nit):** [`vacuum.c:2690-2692`](https://github.com/CUBRID/cubrid/blob/d1356339bbcad489d7ed6866eacbc8dcc0c23f67/src/query/vacuum.c#L2690-L2692) says a restart undo "undoes" every later change to the slot. Those changes are lost, not undone: neither their log nor their page reached the disk. Lines 2856-2860 already say "loses".
- **S-4 (nit):** the test comment "let vacuum take that block too" is imprecise. The wait needs the closed block vacuumed while a newer block is still in vacuum data.

## Safety facts and effects outside the diff

| Effect | Safety fact | Evidence | Level |
|---|---|---|---|
| Rebased engine commits | Byte-identical patches (`git range-diff`). The round-1 and round-2 conclusions carry over: the release at START_POSTPONE is safe; the deallocated re-fix is tolerated. | range-diff; build; `oos.*vacuum` 14 of 14 | 4 |
| The T-1 wait becomes true | `oldest_unvacuumed_mvccid` rises to the first remaining entry's `oldest_visible_mvccid` (`vacuum.c:8712-8732`). After the extra block, that entry's value exceeds `delete_mvccid`. The test thread holds no MVCCID or snapshot during the wait. | Source reviewer; 11 of 11 passes | 2 + 4 |
| Residual race in the T-1 wait | The wait could stay false only if the next block were vacuumed in the same interval as the closed one and the last raised value were not above `delete_mvccid`. Not observed in 11 runs. | Source reviewer | 2 (rate unproven) |
| Latch retry | A conditional `pgbuf_fix` returns NULL without fixing the page. `er_clear` is called and the loop is bounded, so nothing leaks. | Source reviewer | 2 |
| `wait_child` | `WNOHANG` polling, then `SIGKILL` and a blocking reap: no zombie and no PID reuse. A first-child `-2` stops the case before the second fork. | Source reviewer | 2 |
| Comments | Consistent with `log_sysop_do_postpone` (`log_manager.c:8677-8685`) and restart behavior, apart from the S-3 wording. | Source reviewer, coordinator | 2 |
| HA, performance | Not affected: the new commit changes tests and comments only. | Coordinator | 2 |

## Coverage and verification

| Check | Revision and configuration | Result | Artifact |
|---|---|---|---|
| `direnv exec . just configure-build-and-install`, then reconfigure with `CUBRID_DATABASES`, `PATH` and `LD_LIBRARY_PATH` exported | head, `debug_gcc` | exit 0 | `coordinator/build.log`, `reconfigure.log` |
| ctest `^test_oos_real_vacuum_reclaim_hold$ -V` | head, load average 67 | 3 of 3 cases OK (Reusable 372 ms) | `coordinator/ctest-hold-v.log` |
| Same, `--repeat until-fail:10` | head | 10 of 10 passed | `coordinator/ctest-hold-repeat10.log` |
| ctest `crash_recovery` (all 3 crash tests), `--repeat until-fail:3` | head | 100% passed | `coordinator/ctest-crash.log` |
| ctest `oos.*vacuum` | head | 14 of 14 passed | `coordinator/ctest-oos-vacuum.log` |
| Full ctest `-j1 --timeout 300` | head | 81 of 84 pass; only the 3 `test_oos_concurrent_insert_*` time out, because `cub_master` pid 1074661 (the same user's CBRD-27791 worktree) holds port 1523 and `start.err` of this run shows `Address already in use`. That is environmental, the same as rounds 1 and 2 | `coordinator/ctest-full.log` |
| `cubrid-static-check 7c02f03bcb d1356339bb` | full PR | 0 new cppcheck, clang-tidy or CPD findings; no complexity flag (`vacuum_heap_page` CCN 48 → 49) | `coordinator/static-check.md` |
| `cubrid-tc-rules-check` | see below | exit 0 for both repositories | `coordinator/tc-rules-check.txt` |

Reviewers:
- One read-only source reviewer (opus) covered recovery, concurrency and systems for the new commit. It took about 15 minutes.
- The coordinator ran every build and test.
- No independent second reviewer took a shared question this round. The only engine change is comments, and the rebased engine commits are unchanged from the two-reviewer rounds.

Not run:
- the R-2 schedule;
- the S-1 failure paths (they need an injected failure);
- release-build test runs;
- a TLA+ rerun (the release point is unchanged).

## Linked TC PRs

I read the rulebooks first:
- `cubrid-testcases` `AGENTS.md`, `sql/AGENTS.md`, `sql/rules/test-perspectives.md`, `sql/rules/writing-rules.md`;
- `cubrid-testcases-private-ex` `shell/AGENTS.md`, `shell/rules/test-perspectives.md`, `shell/rules/writing-rules.md`.

```
$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 8964 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8964 (b3e5202127) vs origin/develop (merge-base c0e3b6aa90)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases-private-ex/develop --pr 8964 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8964 (079d538b38) vs origin/develop (merge-base 57e5665dbe)
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

Judgment:
- Both TC PRs change no file. Their branches only moved with `develop`.
- There is no label, Coverage line, placement or answer file to judge.
- The private-ex warning only says a shell repository has no SQL rulebook. It is not a breach.
- No testcase is needed: the bug path needs a vacuum worker held inside the reclaim postpone, which only the engine ctest hooks can do.
- The rulebooks say to close an unchanged Draft TC PR, but the user's CUBRID policy overrides that: both stay open until `/cubrid-pr-merge`.

## Dropped and merged candidates

- **Source reviewer (opus):** 4 candidates, recorded as S-1 to S-4, all non-blocking.
- **Coordinator:** T-1 is confirmed fixed by execution, not by source alone.
- **Rejected:**
  - a latch leak in the retry loop;
  - a zombie or orphaned child after `SIGKILL`;
  - the test thread blocking vacuum or holding back the oldest visible MVCCID;
  - an engine behavior change (comments only).

## Budget

- **Mode:** bounded. No hard cap was enforced, so overshoot was possible.
- **Gate deadline:** the `cubrid-pr-flow` review timeout is 2400 s. The gate started this review at 14:02:45 KST, so the whole review was planned to finish under 35 minutes.
- **Agents:** 1 source reviewer (opus), about 6.5 minutes, about 133k tokens reported, target 15 minutes, met.
- **Coordinator:** the build, about 15 minutes of ctest, the static check, the TC checks and publication. Usage not measured.
