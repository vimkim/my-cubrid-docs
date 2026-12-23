# Code review: CUBRID/cubrid#9454 (CBRD-28573)

No confirmed defect. The change does what the issue asks for: `pgbuf_ordered_fix ()` and `pgbuf_ordered_callback ()` now release a held page's dealloc protection only on the BCB they registered it on. On the old code the new tests show both reported failures: the lost protection of another request and the debug abort. On the PR they pass.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#9454](https://github.com/CUBRID/cubrid/pull/9454) |
| Issue | [CBRD-28573](https://jira.cubrid.org/browse/CBRD-28573) |
| Head | `5ce4900990dc6c85b46cb2a4c7a86aa7690814fd` |
| Base and merge base | `5d86d4e3a3b9eae79ed458eca6377064eff3c9bb` |
| Comparison | `git diff 5d86d4e3a3b9eae79ed458eca6377064eff3c9bb 5ce4900990dc6c85b46cb2a4c7a86aa7690814fd` (5 files, +536/-134) |
| Testcase PRs | [cubrid-testcases#5358](https://github.com/CUBRID/cubrid-testcases/pull/5358) and [cubrid-testcases-private-ex#6118](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6118), both without changes |
| Review date | 2026-12-23 (Asia/Seoul) |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`.
- **Counts:** P0 0, P1 0, P2 0, P3 0. Blocking 0. Three non-blocking suggestions are below.
- **Follow-up review required:** no. No material risk is left open in the reviewed scope.

## What the change relies on

| Fact that makes the change safe | Evidence |
| --- | --- |
| No protection leaks. The release is skipped only when the registered BCB no longer has the page, and every place that takes a page out of a BCB resets the count | Source: resets at [8800-8801](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/storage/page_buffer.c#L8800-L8801), [9316](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/storage/page_buffer.c#L9316) and [9927](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/storage/page_buffer.c#L9927), all under the BCB mutex. `copy_bcb`, which copies the count, has no caller |
| No protection of another request is released, except in the documented case where the same page is loaded again into the same BCB | Source: pointer comparison at [14103](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/storage/page_buffer.c#L14103) and [14569](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/storage/page_buffer.c#L14569); page check under the mutex in [`pgbuf_bcb_release_kept_avoid_dealloc`](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/storage/page_buffer.c#L17775-L17784). Run: see the comparison below |
| Each registration is released at most once on every path, including the sort, an interrupt, a missing page and a partial refix | Source: the pointer is NULL before a slot is counted ([13641](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/storage/page_buffer.c#L13641), [13966](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/storage/page_buffer.c#L13966), [14367](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/storage/page_buffer.c#L14367)), and it is cleared after the refix or used once at exit |
| The comparison after a refix needs no mutex | Source: the page is fixed at that point, so its BCB cannot be victimized, and the decrement is an atomic compare-and-swap |
| The exit path cannot deadlock on the BCB mutex | Source: no caller holds a hash or BCB mutex there. The new path takes one mutex where the old one took the hash mutex and then the BCB |

**Effects outside the diff.** Three places read the protection before they remove a heap page: [`vacuum.c:2075`](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/query/vacuum.c#L2075), [`heap_file.c:4639`](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/storage/heap_file.c#L4639) and [`heap_file.c:25842`](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/storage/heap_file.c#L25842). They now see protections that the old code could take away, so they can only refuse a removal more often, and only while another request really holds one. The count is in memory only. WAL, recovery, replication and the disk format do not change, so the HA role does not apply.

**Accepted limit.** If a BCB is victimized and then loaded again with the same page, a release can still take another request's protection. The issue analysis of 2026-12-05 chose this design (option A) and accepts the case, as #8820 did. The code comment states it.

## Old code, PR and mutant compared

I ran each of the 9 new cases in its own process on a debug build. Each library had its own fresh database. The old library is the PR build with `page_buffer.c` from the base. The mutant is the PR with the release after a successful refix disabled in both functions, which simulates a leak.

| Case | Old code | PR | Mutant |
| --- | --- | --- | --- |
| `CallbackKeepsProtectionOfOtherRequest` | Fails: protection released | Pass | Fails |
| `OrderedFixKeepsProtectionOfOtherRequest` | Fails: protection released | Pass | Fails |
| `InterruptedCallbackKeepsProtectionOfOtherRequest` | Fails: protection released | Pass | Fails |
| `InterruptedOrderedFixKeepsProtectionOfOtherRequest` | Fails: protection released | Pass | Fails |
| `InterruptedCallbackAcceptsEvictedPage` | Aborts at `page_buffer.c:14627` | Pass | Pass |
| `InterruptedOrderedFixAcceptsEvictedPage` | Aborts at `page_buffer.c:14229` | Pass | Pass |
| `OwnProtectionIsReleasedOnRefix` | Pass | Pass | Fails |
| `OwnProtectionIsReleasedByInterruptedCallback` | Pass | Pass | Pass |
| `OwnProtectionIsReleasedByInterruptedOrderedFix` | Pass | Pass | Pass |

The mutant does not touch the exit path, so the interrupted cases without another request pass there as expected.

## Checks

| Check | Result |
| --- | --- |
| New test binary, repeated on three databases in parallel for 50 seconds | 181 runs, 0 failures |
| `test_pgbuf_conditional_latch_server`, whose helper class moved to a header | 74 runs, 0 failures |
| `page_buffer.c` for the server and standalone libraries with `-O2 -DNDEBUG -Wall -Werror -Wno-unused` (GCC 11.5) | No warning |
| CI run [51292164885](https://github.com/CUBRID/cubrid/actions/runs/51292164885), release and debug builds | Success. Its test jobs had not finished at review time |
| `cubrid-static-check` | 0 new findings (below) |
| `cubrid-tc-rules-check` on both testcase PRs | PASS, 0 testcase files (below) |

### Static analysis

`cubrid-static-check 5d86d4e3a3 5ce4900990` exited 0 and compared against the pinned merge base.

| Check | New findings |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (bugprone-*) | 0 |
| Duplicated code (PMD CPD, 100+ tokens) | 0 |
| Function complexity (lizard) | 0. `pgbuf_ordered_fix` went from 139 to 137, `pgbuf_fix_internal` from 85 to 84, `pgbuf_ordered_callback` from 49 to 48 |

The tool analyzes files under `src/` only, so it did not cover the unit test files.

### Testcase rules

Neither testcase PR changes a file, so there was no label, answer file or placement to judge.

```text
cubrid-testcases:            origin/tc/pr-9454 (7fdca6f7ca) vs origin/develop (merge-base bebd9d6213)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
cubrid-testcases-private-ex: origin/tc/pr-9454 (9aa00b8605) vs origin/develop (merge-base 4fc0e32a8e)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

## Non-blocking suggestions

These come from reading the source. None affects the server.

1. **`S-1`: some failing runs of the new test would hang or read an unset pointer.** In [`evict ()`](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/unit_tests/oos/test_pgbuf_ordered_refix_server.cpp#L193-L200) an `ASSERT_*` that fails after the fix returns with the page still write-latched, so the thread under test waits for it. [`let_go_future.wait ()`](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/unit_tests/oos/test_pgbuf_ordered_refix_server.cpp#L90) never returns if `pgbuf_ordered_callback ()` fails before the callback. If `SetUp ()` stops early, `TearDown ()` reads [`m_watcher`](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/unit_tests/oos/test_pgbuf_ordered_refix_server.cpp#L254) uninitialized. The 60-second `ctest` limit ends a hang, but the later cases are lost. Scope guards and `m_watcher = {}` would give a clean failure.
2. **`S-2`: the two `AcceptsEvictedPage` cases do not check that the page left the buffer.** It did leave in this review, because the old code aborted there. A check with `OLD_PAGE_IF_IN_BUFFER` after `evict ()` would keep the cases meaningful if `pgbuf_invalidate ()` changes.
3. **`S-3`: the issue still lists checks that the PR does not report.** The analysis of 2026-12-05 planned a gdb shell testcase `cbrd_28573`, a before-and-after run of three shell testcases (`cbrd_27120`, `cbrd_27062`, `cbrd_27263`) and a 10-minute debug load. The PR uses a unit test instead and explains why. No CI workflow runs the unit tests ([docs/build.md](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/docs/build.md)), so they protect against a regression only when someone runs them. A short note in the issue on what replaced the plan would close the gap.

## Existing problems, not caused by this PR

Both were found by reading the source and were not reproduced.

- [`page_buffer.c:14114-14140`](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/storage/page_buffer.c#L14114-L14140): if a held page has two or more watchers and an interrupt arrives between its repeated fixes, `pgbuf_ordered_fix ()` reaches `assert_release (false)`. `pgbuf_ordered_callback ()` handles the same case without it.
- [`page_buffer.c:13937-13967`](https://github.com/CUBRID/cubrid/blob/5ce4900990dc6c85b46cb2a4c7a86aa7690814fd/src/storage/page_buffer.c#L13937-L13967): with exactly 64 held pages let go, the requested page would be written past the end of the 64-entry array. No caller that holds so many pages was found.

## Coverage and limits

| Path | Reviewer | Result |
| --- | --- | --- |
| `src/storage/page_buffer.c` | Storage, concurrency and systems (opus); release rule also checked independently by the second reviewer (sonnet) | Complete. Both reviewers reached the same answer |
| Readers in `vacuum.c` and `heap_file.c`; recovery and HA effects | Recovery, HA and vacuum (sonnet) | Complete by source |
| `unit_tests/oos/` (4 files) | Tests (sonnet), runs by the coordinator | Complete |

- The new tests were run on debug builds only. The release build was compiled but the tests were not run on it here; the PR author reports 9 of 9 on release.
- `pgbuf_invalidate ()` stands in for real victimization in the tests. No run under natural buffer pressure with vacuum was made.
- The shell testcases named in the issue were not run here. They belong to the `test_shell` job of the CI run above.
- The author's full `ctest` result (107 of 108) was not repeated.
- **Budget:** bounded default without a hard cap. Two reviewers, no retries. Token use was not measured.
