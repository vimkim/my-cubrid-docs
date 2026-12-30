# Code Review Report, round 2 — CUBRID/cubrid#9648 (CBRD-28425)

**Question:** does commit `943cdf0e65` fix [R-1 from round 1](code-review.md), and is the whole PR now free of behavior changes other than the intended `SHOW CRITICAL SECTIONS` output?

**Result:** yes to both, within the inspected scope. The server again warns about long waits for the LOG critical section, on all four code paths. No new defect was found.

| | |
|---|---|
| PR | [CUBRID/cubrid#9648](https://github.com/CUBRID/cubrid/pull/9648) (Draft) |
| Head | `943cdf0e652ab101ce7ae9f363789cb9ebdc4510` |
| Previously reviewed head | `33bd87bace54230f40458a06023f4d6a6715674b` |
| Merge base | `7f1767eed26263371890d4f2281150834dc70d08` |
| Base branch tip (GitHub) | `8894d7e99acc1c4d2e444b47541c682110f5b1f0` |

Reviewed on 2026-12-30 (Asia/Seoul).

- Whole PR: `git diff 7f1767eed26263371890d4f2281150834dc70d08 943cdf0e652ab101ce7ae9f363789cb9ebdc4510`, patch SHA-256 `8585c61791501b6003d20869cc1f37602214d1b7ee6c7cc02c876469e1d76b8f`.
- Change since round 1: `git diff 33bd87bace54230f40458a06023f4d6a6715674b 943cdf0e652ab101ce7ae9f363789cb9ebdc4510`, patch SHA-256 `d79fc1a5c86c344df7043daa6f9f3af7b7bc6ab0271047f4953f799d5c48d55d`.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. P0: 0, P1: 0, P2: 0, P3: 0.
- **Follow-up review required:** `no`.

## What changed since round 1

| File | Change |
|---|---|
| `src/thread/critical_section.c` | The four checks at lines [650](https://github.com/CUBRID/cubrid/blob/943cdf0e652ab101ce7ae9f363789cb9ebdc4510/src/thread/critical_section.c#L650), [870](https://github.com/CUBRID/cubrid/blob/943cdf0e652ab101ce7ae9f363789cb9ebdc4510/src/thread/critical_section.c#L870), [1130](https://github.com/CUBRID/cubrid/blob/943cdf0e652ab101ce7ae9f363789cb9ebdc4510/src/thread/critical_section.c#L1130) and [1338](https://github.com/CUBRID/cubrid/blob/943cdf0e652ab101ce7ae9f363789cb9ebdc4510/src/thread/critical_section.c#L1338) now read `cs_index >= 0` |
| `src/query/query_manager.c` | Comments about the deleted graph are gone. No code changed. |

## R-1 is fixed

The condition now gives the same result as the merge base for every critical section:

| Section | Merge base, `cs_index > 0` | Head, `cs_index >= 0` |
|---|---|---|
| `WFG` | index 0, no warning, never entered | removed |
| `LOG` to `ACCESS_STATUS` | 1 to 17, warns | 0 to 16, warns |
| A section outside the static array | -1, no warning | -1, no warning |

`er_set ()` runs at the same point as in the merge base, after the internal mutex is released. `LOG` already took this path there, so the fix adds no new call while LOG is held.

### Live server

This is the round 1 workload: 16 `csql` clients with 400 autocommit inserts each, `monitor_waiting_thread=1`, `error_log_warning=yes`, and 8 ms added to each `fsync ()` and `fdatasync ()`. Debug builds.

| | Merge base (round 1) | `33bd87bace` (round 1) | `943cdf0e65` |
|---|---|---|---|
| `waiting in LOG` warnings, two runs | 12, 23 | 0, 0 | **1, 2** |
| Longest LOG wait, two runs (ms) | 11.654, 12.115 | 29.756, 12.210 | 7.318, 10.361 |
| Total LOG wait, two runs (ms) | 114.029, 101.543 | 125.430, 87.852 | 7.827, 21.428 |

The new head has fewer warnings because these runs had far less LOG waiting in total. The counts depend on thread timing, so only "some" against "none" is meaningful. All three warnings came from the reader path.

### Each code path, run directly

A small program linked to the `libcubrid` built from this head called the production functions. A second thread held the section's internal mutex for 30 ms, so each call waited longer than the 1 ms threshold.

| Section | Writer | Demote | Promote | Reader |
|---|---|---|---|---|
| `LOG` (0) | warned | warned | warned | warned |
| `LOCATOR_CLASSNAME_TABLE` (1) | warned | warned | warned | warned |
| `ACCESS_STATUS` (16) | warned | warned | warned | warned |
| Outside the static array (-1) | no warning, as expected | not callable from outside the file | not callable from outside the file | no warning, as expected |

This closes the round 1 limit that demote and promote were checked in source only. The program was not run against `33bd87bace`; the server runs above provide that comparison.

## Rest of the PR

The other nine files are identical to round 1, so its [coverage](code-review-coverage.md) still applies. They were read again as part of the whole diff.

| Fact | Evidence |
|---|---|
| No other code depends on the number of a critical section | Search of `src`, independent review |
| `csect_Names[]` matches the enum entry by entry | Source; `SHOW CRITICAL SECTIONS` returned 17 rows, from `0 'LOG'` to `16 'ACCESS_STATUS'` |
| No reference to `wait_for_graph`, `CSECT_WFG` or `catalog_destroy` is left | Search of the tree. The remaining "WFG" text describes the lock manager's own graph, or is the unit test's check that the name is gone. |
| Recovery, disk format, network protocol and HA do not carry the index | Source |

## Notes that do not block

- The PR body does not mention the change to `cs_index >= 0` or the `query_manager.c` comments. A reader needs the first one to understand why warning code changed in a cleanup PR.
- The `SHOW CRITICAL SECTIONS` sample in the manual still has a `WFG` row. This belongs in the manual repository.

## Static analysis

`cubrid-static-check 8894d7e99acc1c4d2e444b47541c682110f5b1f0 943cdf0e652ab101ce7ae9f363789cb9ebdc4510`, exit 0. It compared against merge base `7f1767eed2`. All 6 changed files under `src/` were analyzed.

| Check | New |
|---|---|
| cppcheck (high-signal rules) | 0 |
| clang-tidy (`bugprone-*`) | 0 |
| Duplicated code (PMD CPD) | 0 |
| Function complexity (lizard) | 0. No function grew. `logtb_expand_trantable` 28 → 26, `logtb_undefine_trantable` 11 → 10 |

## Testcase PRs

Both linked TC PRs are still empty (0 changed files): [cubrid-testcases#5586](https://github.com/CUBRID/cubrid-testcases/pull/5586) and [cubrid-testcases-private-ex#6385](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6385). There is no label, answer or placement to judge.

```text
cubrid-tc-rules-check origin/tc/pr-9648 (37736dbe41) vs origin/develop (merge-base ed935a3a5a)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
cubrid-tc-rules-check origin/tc/pr-9648 (82727f9852) vs origin/develop (merge-base 5df40b2a3a)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

## Checks that ran and limits

- Debug build and install of the head: passed.
- `ctest --no-tests=error -R test_resource_tracker`, debug: 1/1 passed.
- No regression test covers this warning. The new `test_csect_names ()` checks names only, so CI would not catch R-1 if it came back.
- GitHub CI: style, cppcheck and license checks passed. The debug and release builds and all SQL, medium and shell suites were still pending, so this report makes no claim about them.
- Not run here: a release build, `bug_bts_14037`, and a server on the base tip `8894d7e99a`.

## Coverage and review process

| Path | What had to hold | Result |
|---|---|---|
| `src/thread/critical_section.c`, `critical_section.h` | Warnings and indexes behave as at the merge base | Pass, executed |
| `src/query/query_manager.c` | Comments only, and what remains is true | Pass |
| Nine files unchanged since round 1 | As in the round 1 coverage | Pass |

One specialist reviewer (Sonnet) covered all roles for this small change and found no defect. The coordinator ran the checks. A second independent reviewer was not used in this round. Budget mode was bounded with no hard cap: the target was about 25 tool calls, and the reviewer used 22, with about 117,000 reported tokens. Coordinator usage was not measured.
