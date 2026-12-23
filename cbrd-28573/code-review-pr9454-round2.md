# Code review, round 2: CUBRID/cubrid#9454 (CBRD-28573)

No confirmed defect. The new commit fixes both test suggestions of [round 1](code-review-pr9454.md) and does not touch the engine. With failures injected on purpose, the old test hung in 7 cases and the new test hangs in none.

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#9454](https://github.com/CUBRID/cubrid/pull/9454) |
| Issue | [CBRD-28573](https://jira.cubrid.org/browse/CBRD-28573) |
| Head | `c48dc6c21ad0966232385f486c41487c27b8296e` |
| Base and merge base | `5d86d4e3a3b9eae79ed458eca6377064eff3c9bb` |
| Previous reviewed head | `5ce4900990dc6c85b46cb2a4c7a86aa7690814fd` |
| Reviewed increment | `git diff 5ce4900990dc6c85b46cb2a4c7a86aa7690814fd c48dc6c21ad0966232385f486c41487c27b8296e`: [`test_pgbuf_ordered_refix_server.cpp`](https://github.com/CUBRID/cubrid/blob/c48dc6c21ad0966232385f486c41487c27b8296e/unit_tests/oos/test_pgbuf_ordered_refix_server.cpp) only, +25/-4 |
| Testcase PRs | [cubrid-testcases#5358](https://github.com/CUBRID/cubrid-testcases/pull/5358) and [cubrid-testcases-private-ex#6118](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6118), both without changes |
| Review date | 2026-12-23 (Asia/Seoul) |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`.
- **Counts:** P0 0, P1 0, P2 0, P3 0. Blocking 0. No new suggestion.
- **Follow-up review required:** no. The engine source is the same as in round 1, so its findings and limits on `page_buffer.c` still hold.

## State of the round 1 suggestions

| Suggestion | State | Evidence |
| --- | --- | --- |
| `S-1`: a failing run can hang or read an unset pointer | Fixed | [`start ()`](https://github.com/CUBRID/cubrid/blob/c48dc6c21ad0966232385f486c41487c27b8296e/unit_tests/oos/test_pgbuf_ordered_refix_server.cpp#L87-L92) and [`let_go_by_ordered_fix ()`](https://github.com/CUBRID/cubrid/blob/c48dc6c21ad0966232385f486c41487c27b8296e/unit_tests/oos/test_pgbuf_ordered_refix_server.cpp#L196-L200) release what the other thread waits for, [`evict ()`](https://github.com/CUBRID/cubrid/blob/c48dc6c21ad0966232385f486c41487c27b8296e/unit_tests/oos/test_pgbuf_ordered_refix_server.cpp#L210-L212) no longer returns with the latch held, and [`m_watcher`](https://github.com/CUBRID/cubrid/blob/c48dc6c21ad0966232385f486c41487c27b8296e/unit_tests/oos/test_pgbuf_ordered_refix_server.cpp#L275) is initialized. See the injected failures below. The early stop of `SetUp ()` was checked by source only |
| `S-2`: the evicted cases do not check that the page left the buffer | Fixed | [`evict ()`](https://github.com/CUBRID/cubrid/blob/c48dc6c21ad0966232385f486c41487c27b8296e/unit_tests/oos/test_pgbuf_ordered_refix_server.cpp#L213-L220) looks the page up with `OLD_PAGE_IF_IN_BUFFER`. This lookup returns before it takes a BCB, so the order of free BCBs that the "moved" cases need does not change |
| `S-3`: the issue lists planned checks that the PR replaced | Open, outside the PR | It needs a note in the issue, not a code change. The author has drafted the comment and it is not posted yet |

## Runs

Each case ran in its own process with a 10-second limit, and each group had its own fresh database. A normal case takes about 1 second. The injected failures are changes to `page_buffer.c` in a scratch build only.

| Engine | Test | Passed | Failed with a message | Aborted | Hung |
| --- | --- | --- | --- | --- | --- |
| PR, debug | New | 9 | 0 | 0 | 0 |
| PR, release | New | 9 | 0 | 0 | 0 |
| `page_buffer.c` of the base, debug | New | 3 | 4 | 2 | 0 |
| Release after a successful refix disabled | New | 4 | 5 | 0 | 0 |
| `pgbuf_ordered_callback ()` fails at once | Old | 2 | 5 | 0 | 2 |
| `pgbuf_ordered_callback ()` fails at once | New | 2 | 7 | 0 | 0 |
| `pgbuf_ordered_fix ()` fails before it lets a page go | Old | 4 | 0 | 0 | 5 |
| `pgbuf_ordered_fix ()` fails before it lets a page go | New | 4 | 5 | 0 | 0 |
| `pgbuf_invalidate ()` returns success but keeps the page | Old | 5 | 4 | 0 | 0 |
| `pgbuf_invalidate ()` returns success but keeps the page | New | 3 | 6 | 0 | 0 |

- The new test still finds the original defect: on the base code the same 4 cases fail and the same 2 abort as in round 1.
- In the last pair, the two `AcceptsEvictedPage` cases passed wrongly before and fail now.
- The new test binary was also repeated for 40 seconds per build: 28 debug runs and 39 release runs, 0 failures. The release run closes a limit of round 1.

**One side effect, no action needed.** When `pgbuf_ordered_fix ()` returns an error, the helper now releases the held page itself. The check `EXPECT_EQ (m_watcher.pgptr, nullptr)` in the interrupted ordered fix cases therefore always holds. The checks that matter, the error code and the protection left on the page, are not affected.

## Static analysis and testcase rules

- `cubrid-static-check` from the merge base to this head exited 0: cppcheck 0, clang-tidy 0, duplicated code 0, complexity 0. It analyzes `src/` only, so it does not cover the changed test file.
- `cubrid-tc-rules-check` passed on both testcase PRs with 0 errors, 0 warnings and 0 testcase files.

## Limits

- One coordinator did this round without separate reviewers, because the increment is one test file. No token use was measured.
- CI had not run its build and test jobs on this head at review time. The run on the previous head was cancelled.
- Real buffer pressure together with vacuum, and the shell testcases named in the issue, were not run here, as in round 1.
