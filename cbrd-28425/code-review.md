# Code Review Report — CUBRID/cubrid#9648 (CBRD-28425)

**Question:** is the removal of `wait_for_graph.c/.h`, `CSECT_WFG` and `catalog_destroy ()` really a dead-code cleanup with no change in server behavior?

**Result:** almost. The removed code was never compiled and nothing refers to it. But removing `CSECT_WFG = 0` moves `CSECT_LOG` from index 1 to index 0, and four unchanged `cs_index > 0` checks in `critical_section.c` skip index 0. The server therefore no longer writes the "A thread is waiting in LOG" warning (error -980).

| | |
|---|---|
| PR | [CUBRID/cubrid#9648](https://github.com/CUBRID/cubrid/pull/9648) (Draft) |
| Head | `33bd87bace54230f40458a06023f4d6a6715674b` |
| Merge base | `7f1767eed26263371890d4f2281150834dc70d08` |
| Base branch tip (GitHub) | `8894d7e99acc1c4d2e444b47541c682110f5b1f0` |
| Files | 11 (+49 / -2730), listed in [coverage](code-review-coverage.md) |

Reviewed on 2026-12-30 (Asia/Seoul). Comparison: `git diff 7f1767eed26263371890d4f2281150834dc70d08 33bd87bace54230f40458a06023f4d6a6715674b`, patch SHA-256 `0f23adc998d7ef2f599dad27d6035db77d1bf522a02a6c2a6ca6b3f46f7e1a2d`.

## Verdict and follow-up

- **Verdict:** `changes-required`. P0: 0, P1: 0, P2: 1, P3: 0.
- **Follow-up review required:** `no`. No material risk is left unverified at this head. The commit that fixes R-1 is a new head and needs its own review.

## R-1 (P2): long waits for the LOG critical section are no longer reported

**Changed hunk:** [`src/thread/critical_section.h:59`](https://github.com/CUBRID/cubrid/blob/33bd87bace54230f40458a06023f4d6a6715674b/src/thread/critical_section.h#L59), `CSECT_LOG = 0`.

**Unchanged code that depends on it:** `src/thread/critical_section.c` lines [650](https://github.com/CUBRID/cubrid/blob/33bd87bace54230f40458a06023f4d6a6715674b/src/thread/critical_section.c#L650) (enter as writer), [870](https://github.com/CUBRID/cubrid/blob/33bd87bace54230f40458a06023f4d6a6715674b/src/thread/critical_section.c#L870) (enter as reader), [1130](https://github.com/CUBRID/cubrid/blob/33bd87bace54230f40458a06023f4d6a6715674b/src/thread/critical_section.c#L1130) (demote) and [1338](https://github.com/CUBRID/cubrid/blob/33bd87bace54230f40458a06023f4d6a6715674b/src/thread/critical_section.c#L1338) (promote):

```c
if (MONITOR_WAITING_THREAD (tv_diff))
  {
    if (csect->cs_index > 0)
      {
        er_set (ER_WARNING_SEVERITY, ARG_FILE_LINE, ER_MNT_WAITING_THREAD, 3, csect_name (csect), ...);
      }
```

At the merge base the check skipped only `WFG`, which no compiled code entered, and `-1`, which marks a section outside the static array. At the head it skips `LOG`.

**When it happens:** in `cub_server`, debug or release (`cubrid/CMakeLists.txt:770` always defines `EnableThreadMonitoring`), when all of these hold:

- `monitor_waiting_thread` is above 0. The default is 0.
- `error_log_warning=yes`, so that warnings reach the error log. The default is no.
- A thread waits for `LOG` longer than the threshold.

**Impact:** an administrator who turns on this monitor sees no log waits and can conclude that the log is not the bottleneck. The [manual text for this message](https://github.com/CUBRID/cubrid-manual/blob/develop/en/admin/error_log_system.rst) says it covers entering a critical section. Locking, data and recovery are not affected. The PR body describes the change as having no behavior change, so this loss is unintended.

### Reproduction

Debug builds of both revisions ran the same workload: 16 concurrent `csql` clients, each with 400 autocommit inserts. The servers ran with `CUBRID_MONITOR_WAITING_THREAD=1`, `CUBRID_ERROR_LOG_WARNING=yes` and `CUBRID_ERROR_LOG_LEVEL=warning`. A preloaded library added 8 ms to each `fsync ()` and `fdatasync ()` to model a slow disk, so that LOG waits pass 1 ms. No CUBRID code was changed.

| | Base, run 1 | Head, run 1 | Base, run 2 | Head, run 2 |
|---|---|---|---|---|
| Longest LOG wait, from `SHOW CRITICAL SECTIONS` (ms) | 11.654 | 29.756 | 12.115 | 12.210 |
| `waiting in LOG` warnings | 12 | **0** | 23 | **0** |
| `waiting in fileio_synchronize` warnings (control) | 819 | 819 | 1633 | 1637 |

**Expected** at the head, as at the base:

```text
WARNING *** file ../src/thread/critical_section.c, line 868  CODE = -980
A thread is waiting in LOG more than 1 msec(6 msec).
```

**Actual** at the head: no such line, although `SHOW CRITICAL SECTIONS` shows LOG waits far above the threshold. The control rows show that the monitor itself was on.

The base warnings came from the writer path (1 per run) and the reader path (11 and 22). The runs did not trigger the demote and promote paths. They contain the same check, so that part rests on source reading.

An earlier run is excluded. Its parameters were not applied (`paramdump` showed `monitor_waiting_thread=0`), so it proved nothing for either build.

### Suggested fix

Change the four checks to `cs_index >= 0`. That restores the LOG warning and still skips `-1`. This fix was not built or tested in this review.

## What was checked and found safe

| Fact | Evidence |
|---|---|
| `wait_for_graph.c/.h` was never compiled. One `#if defined(ENABLE_UNUSED_FUNCTION)` covers each file, and nothing defines the macro. | Source |
| `lock_manager.c` loses only code under `#if 0` and two struct fields that only that code used. | Source, both builds |
| `log_tran_table.c` keeps its error path: `error_code`, `area` and the `error:` label are still used. | Source, builds |
| `catalog_destroy ()` has no definition and no caller. | Source, link |
| `csect_Names[]` and the enum match entry by entry (17 each). The new `static_assert` checks the count only. | Source, build, `SHOW` output |
| No other code compares a critical section index with a number. | Search of `src`, two independent reviews |
| The index never leaves the server process except as a value in `SHOW CRITICAL SECTIONS`. Log records, disk data, the network protocol and HA replication do not carry it. | Source |
| No testcase compares the `WFG` row or an index. `bug_bts_14037.answer` contains both, but its script does not compare that file. | Source of the testcases |

## Notes that do not block

- `src/query/query_manager.c:146` and `:3845-3846` still describe temporary files as holders in the "WFG", the graph this PR deletes.
- The `SHOW CRITICAL SECTIONS` sample in the manual (`show.rst`, English and Korean) still has a `WFG` row. The sample was already out of date. This belongs in the manual repository.

## Static analysis

`cubrid-static-check 8894d7e99acc1c4d2e444b47541c682110f5b1f0 33bd87bace54230f40458a06023f4d6a6715674b`, exit 0. It compared against merge base `7f1767eed2`. All 5 changed files under `src/` were analyzed.

| Check | New |
|---|---|
| cppcheck (high-signal rules) | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code (PMD CPD) | 0 |
| Function complexity (lizard) | 0. `logtb_expand_trantable` 28 → 26, `logtb_undefine_trantable` 11 → 10 |

These tools compare changed code, so they cannot see R-1, which is in unchanged lines.

## Testcase PRs

Both linked TC PRs are empty (0 changed files): [cubrid-testcases#5586](https://github.com/CUBRID/cubrid-testcases/pull/5586) and [cubrid-testcases-private-ex#6385](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6385). There is no label, answer or placement to judge.

```text
cubrid-tc-rules-check origin/tc/pr-9648 (37736dbe41) vs origin/develop (merge-base ed935a3a5a)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
cubrid-tc-rules-check origin/tc/pr-9648 (82727f9852) vs origin/develop (merge-base 5df40b2a3a)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

No existing testcase uses `monitor_waiting_thread` or error -980, so CI does not detect R-1.

## Checks that ran and limits

- Debug builds and installs of the head and the merge base: passed.
- `ctest --no-tests=error -R test_resource_tracker` at the head, debug: 1/1 passed. The new `test_csect_names ()` checks names, not the four checks in R-1. A release build skips this test program.
- GitHub CI at the head: debug and release builds passed. `test_sql`, `test_medium`, `test_shell` and `test_sql_by_cci` were still running when checked, so this report makes no claim about them.
- Not run here: a release server, `bug_bts_14037`, and a server on the current base tip `8894d7e99a`.

## Review process

Two specialist reviewers read the source independently: systems and concurrency (Opus), and storage, recovery, HA and compatibility (Sonnet). Both were asked which code depends on a critical section index. Both found R-1 without seeing each other's answer, and the coordinator found it separately and ran the reproduction. No candidate was dropped.

Budget mode was bounded: a target of about 40 tool calls per reviewer, with no hard cap. They used 28 and 32, with about 149,000 and 128,000 reported tokens. Coordinator usage was not measured.
