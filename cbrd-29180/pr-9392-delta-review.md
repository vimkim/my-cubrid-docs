# Delta review — CUBRID/cubrid#9392 (CBRD-29180) at `377a1f4e43`

- **Pull request:** [#9392](https://github.com/CUBRID/cubrid/pull/9392), author `beyondykk9`
- **Goal:** check the fixes for `F-05` and `F-06` of the [re-review](pr-9392-re-review.md) at `e301e8202f`.
- **Snapshot:** base and merge base `ef1c2b9b929a1b4e5d061a81673d555c2d30ff8a`, head `377a1f4e439756a49d4631f035a34fdfb4a3711d`
- **Delta:** [`15418cadad`](https://github.com/CUBRID/cubrid/commit/15418cadad) changes `src/storage/file_io.c`. The head adds only a merge of `develop`, which does not change that file.
- **Date:** 2026-12-22 (Asia/Seoul)

## Verdict

- **Verdict:** `no-confirmed-findings`. `F-05` and `F-06` are resolved.
- **Follow-up review required:** `no`.

## F-05: `num_loops` on the new retry paths — resolved

The three new retry paths now set `num_loops = 0` when `dowait` is true, as the `dowait` loop does. A lockby file that goes missing again gets one more lock attempt.

The schedule from the re-review (lock held for 9 s) still fails on the new head. That schedule favored base: a lockby file that stays missing ends the wait on base too, only at a different time. The same schedule with other hold times shows this. The lockby file is missing, then empty from 1 s to 4.5 s, then missing. One run per cell.

| Lock held for | base | `e301e8202f` | `377a1f4e43` |
|---|---|---|---|
| 7 s | mounted | failed at 7.6 s | **mounted** |
| 8 s | mounted | failed at 7.6 s | failed at 10.6 s |
| 9 s | mounted | failed at 7.6 s | failed at 10.6 s (4 of 4 runs) |
| 10 s | failed at 12.1 s | failed at 7.6 s | failed at 10.6 s |
| 11 s | failed at 12.3 s | failed at 7.6 s | failed at 10.6 s |

- `e301e8202f` did not try the lock again after the lockby file went missing. The new head does.
- The last lock attempt is at about 9 s on base and 7.6 s on the new head, because base sleeps 3 s in the `dowait` loop where the new path polls every 100 ms. This leaves a difference only when a lockby file stays missing for seconds while the lock is held. A holder normally writes it right after it takes the lock.

## F-06: `/proc` not visible — resolved

When `/proc/<pid>/status` cannot be opened, the process counts as ended only if `kill (pid, 0)` fails with `ESRCH`.

- Live holder, empty `/proc`: rejected after 0.06 s (60.3 s on `e301e8202f`).
- Exiting holder, empty `/proc`: rejected at once. Without `/proc` the exiting state cannot be seen, so this is the behavior of base.

## Regression checks

`debug_gcc` build of the head, `stored_procedure=no`.

| Check | Result |
|---|---|
| F-01, waiter A paused in GDB with the lock and before the lockby write | B rejected with A's pid, A mounted |
| F-02, holder ends at the entry of `fileio_is_exiting_process ()` | Returned `true`, mount succeeded |
| Exiting holder / live holder | Mounted after 1.9 s / rejected after 0.08 s |
| Exiting holder and 16 concurrent `csql -S`, 30 rounds | Exactly one mount in every round |
| `cubrid-static-check` on the delta, GNU `indent` | No new results, no difference |

## Limits

- The PR's `test_shell`, `test_sql`, `test_medium` and `test_sql_by_cci` jobs were still running at review time.
- Not run: release build, HA, other platforms, and the shell TC of this issue on this head (part of the running `test_shell`).
- One coordinator, no other reviewer for this small delta. Token usage was not measured.
