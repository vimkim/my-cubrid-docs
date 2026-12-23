# CBRD-28849 PR #9439 code review (e1eb2585c9)

- PR: https://github.com/CUBRID/cubrid/pull/9439 (vimkim, `CBRD-28849` → `develop`, draft)
- Head: `e1eb2585c9f91a54a2b9c06591b1b0a4722b6359`
- Base and merge base: `f197186658fa3183070c1b6a51b5fe70bae74c9a`
- Comparison: `git diff f197186658fa3183070c1b6a51b5fe70bae74c9a e1eb2585c9f91a54a2b9c06591b1b0a4722b6359`. 8 files, +170/-14. Patch SHA-256 `9ce896f8e7143d42950953ebf68eb665eee62d0ad58cbfcc2d66b355446f8e3e`.
- Previous review: [code-review.md](code-review.md) at `f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f`. This review covers the changes since then and what they touch. The earlier report still holds for the rest of the patch, which did not change.
- Shell TC: [cubrid-testcases-private-ex#6103](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6103) at `634a6f0e714a90194b571a0920a8e52a6a63cb2e`, 2 new files.
- SQL TC: [cubrid-testcases#5340](https://github.com/CUBRID/cubrid-testcases/pull/5340), no changed file.
- Date: 2026-12-23. Gate: cubrid-pr-flow review attempt 3.
- Coverage: [code-review-e1eb2585c9-coverage.md](code-review-e1eb2585c9-coverage.md)

## Verdict

**No blocking findings** (`no-confirmed-findings`). Blocking count: 0. Follow-up review required: no.

The three blocking items of the previous review are fixed, and so is SC-3. Two P3 items remain. Neither has to be fixed before the merge.

| ID | Priority | State |
| --- | --- | --- |
| SC-1, the link stays in the page buffer | P2 | **Fixed.** The run that made restart fail on the previous head now restarts with all rows. |
| T-1, command substitutions in `[ ]` | P3 | **Fixed** |
| T-2, no reason for scenarios left out | P3 | **Fixed.** The server rollback is now tested, and the PR body gives the reasons for the rest. |
| SC-3, a failed synchronization reported as "insufficient space" | P3 | **Fixed** |
| [SC-5](#sc-5), a failed write of the link counts as a logic error during automatic extension | P3 | New, not blocking |
| [T-3](#t-3), title of one TC commit | P3 | New, not blocking |

## Check of the fixes

### SC-1

[`pgbuf_flush_and_wait`](https://github.com/CUBRID/cubrid/blob/e1eb2585c9f91a54a2b9c06591b1b0a4722b6359/src/storage/page_buffer.c#L4227-L4262) flushes until the page is neither dirty nor being flushed. [`disk_set_link`](https://github.com/CUBRID/cubrid/blob/e1eb2585c9f91a54a2b9c06591b1b0a4722b6359/src/storage/disk_manager.c#L1185-L1191) and [`pgbuf_rv_flush_page`](https://github.com/CUBRID/cubrid/blob/e1eb2585c9f91a54a2b9c06591b1b0a4722b6359/src/storage/page_buffer.c#L16423-L16429) use it. Its text is identical to the function of the same name in [#8961](https://github.com/CUBRID/cubrid/pull/8961) at `6af0168145`.

I repeated the run of the previous review: hold the checkpoint's write of the old `d_x001` header while `addvoldb -C` runs, end the server right after `boot_Db_parm` is synchronized, and restart from the last synchronized contents only.

| Build | DWB | Header write | Restart |
| --- | --- | --- | --- |
| Previous head `f1da81f7c4`, debug (previous review) | off | held, 2 runs | Refused: `Inconsistent 1 permanent volumes were found when 3 were expected` |
| This head, debug | off | held, 2 runs | 155000 rows |
| This head, debug | off | not held | 155000 rows |
| This head, release | off | held | 155000 rows |

The event log shows the second write that was missing before:

```text
457 HELD-header-write-without-link d_x001 9859.93
586 released-header-write d_x001 9868.93
587 header-write-with-link d_x001 9868.93
595 before-fopen-w d_vinf 9869.10
605 STOP-after-the-sync-of-boot_Db_parm d 9869.39
```

With DWB on, the same hold also gave a second header write, with the link, before `_vinf` was written. The server did not stop at the planned point in that run, so it shows the order only, not a restart after a power loss.

Two reviewers checked the function from the source, independently, and agree:

| Question | Answer |
| --- | --- |
| Does the following `dwb_synchronize` always make the current contents durable? | Yes, for volumes with permanent data, as long as the synchronization itself does not fail. The loop also covers a flush by another thread that fails: the page becomes dirty again and the loop writes it. |
| Can it wait forever? | No path found. The caller holds the write latch, so no other thread can start a new flush of this page. A flush that already runs needs neither that latch nor the locks of the volume extension. |
| Can an interrupt break it? | Only in `addvoldb`, before `boot_Db_parm` changes. The addition is then rolled back. |

### SC-3

With EIO on the second or the fifth synchronization of the new volume, `addvoldb -S` now prints `An I/O error occurred while synchronizing state of volume`. The volume is removed and the database stays usable. An old `ER_IO_SYNC` cannot hide a real out-of-space error, because the failure paths set their own error first.

### T-1 and T-2

The testcase puts the values in variables and gives each a default. It has two new checks for the rollback at a server start. The body of the TC PR gives the reasons for `delvoldb` (not in develop, belongs to #8544), for the case of SC-1, and for a real power failure.

## Findings

### SC-5

**A failed write of the link counts as a logic error during automatic volume extension.**

- **Location:** [`disk_reserve_sectors`](https://github.com/CUBRID/cubrid/blob/e1eb2585c9f91a54a2b9c06591b1b0a4722b6359/src/storage/disk_manager.c#L5094-L5106) and the error that [`pgbuf_flush_and_wait`](https://github.com/CUBRID/cubrid/blob/e1eb2585c9f91a54a2b9c06591b1b0a4722b6359/src/storage/page_buffer.c#L4245-L4256) returns.
- **When it happens:** the server adds a volume by itself, the double write buffer (DWB) is off, and the write of the previous volume's header fails (EIO).
- **Why:** [`pgbuf_bcb_flush_with_wal`](https://github.com/CUBRID/cubrid/blob/e1eb2585c9f91a54a2b9c06591b1b0a4722b6359/src/storage/page_buffer.c#L12096) turns the I/O error into `ER_FAILED`. This PR makes `disk_set_link` return it. The list of expected errors in `disk_reserve_sectors` has `ER_IO_WRITE` and `ER_IO_SYNC`, but not `ER_FAILED`.
- **Impact:** small in a release build. The volume and the statement are rolled back, the user sees the right message, and a retry works.

I made the first write of the header with the link fail once, during an `INSERT` that needs a new volume:

| Build | Statement | Server | Afterwards |
| --- | --- | --- | --- |
| This head, release | `An I/O error occurred while writing page 0 of volume` | Runs on. Logs `INTERNAL ERROR: Assertion 'false' failed` and runs a disk check that is not needed. | Retry works, `checkdb` is clean |
| This head, debug | Aborted | **Stops** at the assertion in `disk_manager.c:5106` | Restart and `checkdb` are clean |
| Without the fix (`a87e82f1bf`), debug | Same I/O error | Runs on, no assertion | Retry works, `checkdb` is clean |

- **Fix:** return `er_errid ()` instead of `ER_FAILED` where `disk_set_link` gets the error, and add `ER_IO_WRITE_OUT_OF_SPACE` to the list. Keep `pgbuf_flush_and_wait` itself as it is in #8961, or change both.
- **Priority:** one reviewer proposed P2, the other P3. I chose P3 because it needs a failing disk, and the release build recovers with the right message.

If the write keeps failing, the rollback cannot write the header either. A release build then prints `Media recovery may be needed on volume "(null)"`, and a debug build stops at the assertion in [`log_rollback_record`](https://github.com/CUBRID/cubrid/blob/e1eb2585c9f91a54a2b9c06591b1b0a4722b6359/src/transaction/log_manager.c#L8393). That handling is older than this PR. The database restarted cleanly with all rows in each of these runs too.

### T-3

**One TC commit does not start with a word of the rulebook.** `634a6f0e71` is `Check the rollback of a volume addition in the server (cbrd_28849)`. The [rule](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/634a6f0e714a90194b571a0920a8e52a6a63cb2e/shell/AGENTS.md) asks for `Add testcase for …` here.

This is a breach of the rulebook, but I do not count it as blocking. The checker reports it as a warning and says not to rewrite pushed history, so no allowed change can fix it. The squash commit takes its title from the PR, and that title is right.

## Merging with #8961

- #9439 merges cleanly with develop `e72c343e67`.
- With #8961 there is one conflict, in `pgbuf_rv_flush_page`. The PR body says so. `pgbuf_flush_and_wait` becomes one function by itself.
- When resolving it, keep both parts: the synchronization of temporary-purpose volumes from #8961, and the `dwb_synchronize` of this PR after it.
- Until #8961 is merged, a previous volume added with `-p temp` still loses its link with DWB on (RH-1 of the previous review). It is older than this PR, and the PR body names it.

## Testcase review

| Build | Result of `cbrd_28849` |
| --- | --- |
| This head, debug | 10 of 10 OK |
| This head, release | 6 of 6 OK (the rollback checks need fault injection) |
| Without the fix, `a87e82f1bf`, debug | 6 of 10 NOK: both rollbacks with DWB on; `addvoldb -S`, `addvoldb -C`, and both rollbacks with DWB off |

- The failing checks are the ones the description names, so the TC reaches the bug.
- The description matches the script, including which checks a release build leaves out.
- The TC records the order of writes, not their contents, so it cannot see SC-1. Its PR says so.
- Placement, cleanup, and the premises in the comments follow the rulebook. Known wrong results: none.

### TC rule check

`cubrid-tc-rules-check --repo <checkout> --pr 9439 --base origin/develop --fetch`, exit 0 for both repositories.

```text
cubrid-testcases
cubrid-tc-rules-check origin/tc/pr-9439 (fa89db7a20) vs origin/develop (merge-base 206c8264b5)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.

cubrid-testcases-private-ex
cubrid-tc-rules-check origin/tc/pr-9439 (634a6f0e71) vs origin/develop (merge-base 663d35b5f1)
commit 634a6f0e71 [warning] rule=shell/AGENTS.md#the-pr commit-subject: 'Check the rollback of a volume addition in the server (cbrd_28849)' does not start with `Add|Stabilize|Revise|Extend|Refactor|Fix testcase for`; use that form for the next commit (do not rewrite pushed history)
PASS: 0 error(s), 1 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

## Static check

`cubrid-static-check f197186658fa3183070c1b6a51b5fe70bae74c9a e1eb2585c9f91a54a2b9c06591b1b0a4722b6359`, exit 1 (one item), all files analyzed.

| Check | New |
| --- | --- |
| cppcheck | 0 |
| clang-tidy (bugprone) | 0 |
| Duplicated code | 0 |
| Complexity | 1: `fileio_format`, CCN 27 → 34, length 159 → 189 |

I do not count the complexity item as a defect. It was 33 at the previous head. The one new branch keeps the synchronization error (SC-3).

## Limits

- No real power failure was tested. Lost-power states were built from the last synchronized contents.
- The crash-point matrix of the previous review was not repeated. It ran before `pgbuf_flush_and_wait` was added. In stand-alone mode no other thread flushes, so the new function writes the page once, as before.
- A held header write during a rollback was not run. The function and the latch are the same as in the addition.
- Restore and performance were not tested.
- The release build needed `-Wno-error=return-local-addr` on this host, because of an older warning in `src/object/object_domain.c`. This PR does not touch that file.
- CI for this head was still running when I wrote this. The regression suites are left to it.
- This PR includes the commit of #9287, which was reviewed [separately](../cbrd-28873/code-review.md). Merge #9287 first.
