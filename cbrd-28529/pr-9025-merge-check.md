# CUBRID/cubrid#9025 check of the develop merge (CBRD-28529)

Goal: check the only change after vimkim's APPROVE at `b34cba04`, the develop merge that resolves the conflict with #8821.

**Result:** no confirmed defect. The conflict is resolved correctly, and nothing else in the PR's patch changed. Debug and release builds compile `page_buffer.c` without warnings. The PR's testcase passes on the merged code.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/9025 (author hornetmj) |
| Base = merge base | `075eb7beb7b5dcd783d8fe1c84b5d7bac547896b` (develop) |
| Head | `3533a31362a9d4b762437a682965a8c7a958ffd1` |
| Previously reviewed head | `b34cba0438cef8815ef4155a861666d22ba943dd` (APPROVED), merge base `bb02efa3e015dc965b0eba4b97036189a2c15a22` |
| Delta | One merge commit, `3533a31362`, by joonmin83 |
| Testcase | CUBRID/cubrid-testcases-private-ex#5549 at `cbbe77b4f3e515ef0cd7073ae262ef1799ff9cb2` |
| Date | 2026-12-16 |

The approval applies to the whole PR at this head. The [first review](pr-9025-review.md) and the [delta review](pr-9025-delta-review.md) cover everything the merge did not change.

## Verdict

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no.

## What was checked

| # | Fact | Evidence |
|---|---|---|
| M1 | The merge has one conflict, in the end-of-round debug log of `pgbuf_flush_victim_candidates ()`. The resolution keeps develop's `%llu` formats and casts, and adds `num_failed_candidates = %d` with its argument last. The variable is an `int`, so the format matches. | `git show --remerge-diff 3533a31362`; [`page_buffer.c:4743-4756`](https://github.com/CUBRID/cubrid/blob/3533a31362a9d4b762437a682965a8c7a958ffd1/src/storage/page_buffer.c#L4743-L4756) |
| M2 | Outside that statement, the PR's added and removed lines are the same before and after the merge. | Compared `git diff bb02efa3e0 b34cba0438` with `git diff 075eb7beb7 3533a31362` |
| M3 | In the victim flush and neighbor flush, develop changed only that log statement (#8821). The failure path this PR relies on (`error_locked`, from #8786) is as reviewed before. | Read develop's whole `page_buffer.c` diff, `bb02efa3e0..075eb7beb7` |
| M4 | The other develop changes in `page_buffer.c` are outside the flush path: read-ahead lookup and read counters (#9217), and a page type check in the ordered fix (#9001). | Same diff |
| M5 | In the double write buffer, develop changed log formats and the error returned when the DWB volume cannot be created (#8984). In `log_page_buffer.c` it changed only formats and casts in log messages. Neither changes how a page flush succeeds or fails. | Read both diffs |
| M6 | #8847 stops the threads that wake the page flush daemon before that daemon is destroyed at shutdown. It does not touch the flush loop. | Commit `4b9ca812b0`, `boot_sr.c` and `log_manager.c` |

## Builds and tests

All of these ran locally at head `3533a31362`, with GCC 11.5.

| Check | Result |
|---|---|
| Full debug build | Succeeds. `page_buffer.c` compiles without warnings for the server and for standalone mode. `-Wall -Wextra -Wformat` are on. |
| Full release build | Succeeds, also without warnings in `page_buffer.c`. `-Werror` is on, so a format mismatch in this statement would have failed the build. |
| Testcase `cbrd_28529`, unmodified, debug build | PASS, 3 of 3 checks. The case is the same file as in both earlier reviews. |
| Same testcase with `log_pgbuf_victim_flush=yes` | PASS. This makes the server run the resolved statement. |

The last run logged 117 flush rounds. 103 of them report `num_failed_candidates = 1`, and gdb injected 103 write failures. The other 14 report 0. Rounds with a failed page still flushed others, for example 52 pages in one round. The `%llu` counters print plausible values.

## Limits

- The engine CI suites had not run at this head at review time. Only the style, license and cppcheck checks had, and they pass. `Check TC PRs` fails because the testcase PRs are still open, which is expected before the merge.
- Not tested here: TDE and DWB-slot failures during a flush. As before, those paths rest on source reading.
- The release build was compiled but not run.

The coordinator did this check alone, because the code delta is one log statement.
