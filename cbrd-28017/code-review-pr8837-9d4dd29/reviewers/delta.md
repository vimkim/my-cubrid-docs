# Reviewer report: delta reviewer, combined Systems + Concurrency + Storage/Recovery (opus)

Saved by the coordinator from the subagent's final text. Usage: about 88.0k subagent tokens, 22 tool uses, about 177 s.

I found no new defects in the delta from 9316071c5f to 9d4dd29372. It closes M2 and M3 without regressions, and the one production change behaves correctly. Coverage is complete: everything was traced from source, nothing was built or run.

**Pinned identity:** `git rev-parse HEAD` in `/home/vimkim/gh/cb/CBRD-28017-pr-8837-a2` returned `9d4dd29372b6a82b43d0546e68a2d2a298ae9e0c` and the tree was clean. Base 7bfcaf7c8c, previous head 9316071c5f. `git diff 9316071c5f 9d4dd29372 --stat` shows 3 files: `oos_file.cpp` +30/−5, `oos_file.hpp` +4/−3, `test_oos_growth_sweep.cpp` +31/−4. I did not touch `build_preset_debug_gcc`.

**Files inspected:**
- `src/storage/oos_file.cpp`: lines 173–225, 3179–3374, 860–1010, 2245–2262, 2622–2640, 4829–5124
- `src/storage/oos_file.hpp`: lines 302–359
- `src/storage/file_manager.c`: 5771–5802
- `src/base/error_manager.h`: 187–199, 258–271
- `src/base/error_manager.c`: 1470–1592
- `src/storage/page_buffer.c`: 2330–2340, 7235–7265, 7980–8000, 13295–13325
- `src/storage/heap_file.c`: 24079
- `src/transaction/lock_manager.c`: 9015–9036, 11476
- `msg/*/cubrid.msg`
- `unit_tests/oos/test_oos_growth_sweep.cpp`: 1–140, 750–835
- `.github/workflows/codestyle.sh`
- the prior report (M2, M3)

## Safety facts

Evidence level 3 means traced from source; 4 means a file or command check.

| ID | Fact | Evidence |
|---|---|---|
| S1 | `file_get_sticky_first_page` has exactly two error returns. (a) `pgbuf_fix` returns NULL, then `ASSERT_ERROR_AND_SET` (debug assert, release `ER_FAILED`). (b) NULL sticky VPID, then `assert_release(false)` and `return ER_FAILED`. | 3, file_manager.c:5780-5797 |
| S2 | In release, `assert_release` sets `ER_FAILED_ASSERTION` at notification severity, and `er_set` clears notifications. So path (b) returns with an empty error area, which matches the new comment. | 3, error_manager.h:189-190, error_manager.c:1584-1587 |
| S3 | `pgbuf_fix` returns NULL without setting an error only when the wait is `LK_FORCE_ZERO_WAIT`: the rejection at page_buffer.c:7243-7264 sets an error only for `LK_ZERO_WAIT`, and 13302-13313 does the same. Interrupts, latch timeouts, bad page IDs and I/O errors all set an error. | 3, page_buffer.c:2336, 7243-7264, 13302-13313 |
| S4 | Thread-level `LK_FORCE_ZERO_WAIT` overrides are narrowly scoped. None of them encloses an OOS insert or `oos_find_best_page`. | 3, heap_file.c:24079-24082 (around one `pgbuf_ordered_fix`), lock_manager.c:9030-9033 (around `lock_object`), lock_manager.c:11476 (lock-table dump) |
| S5 | Message 1398 takes no arguments in both locales: en_US line 1519 "Internal error: out-of-row storage record metadata is inconsistent or corrupted.", ko_KR line 1518. Only those two locales exist. The call passes 0 args, and the same code is already used for a missing stats record (oos_file.cpp:3226-3228). | 4 |
| S6 | Removing `ASSERT_ERROR()` loses no debug check. Both callee paths that leave no error already assert inside the callee in debug (`ASSERT_ERROR_AND_SET`'s `assert(false)`, and `assert_release` becomes `assert`). | 3 |
| S7 | Callers convert the nullptr with `ASSERT_ERROR_AND_SET(err)`. Because of the M2 fix, a NULL sticky page in release now returns `ER_HEAP_OOS_CORRUPTED_RECORD` with a message instead of `ER_FAILED` with none. | 3, oos_file.cpp:2255-2260, 2627-2632 |
| S8 | The only change outside `CUBRID_UNIT_TEST_ENABLED` is the M2 hunk. The new static atomic is at line 204, inside the guard at 173–222. The hook code is inside the `#if` in `oos_find_best_page_fix_header`. The setter definition is at 5006, inside 4829–5124. The header declaration is at hpp:338, inside 302–359. | 4 |
| S9 | The default argument appears only in the declaration (hpp:338 `int fixes_to_skip = 0`). The definition at cpp:5006 has none, which is correct C++. The only callers are test lines 776 and 782. There are no bridge redeclarations and no other one-argument callers (grep of all .c/.cpp/.h/.hpp). | 4 |
| S10 | `oos_find_best_page_fix_header` is called from only two places: the first fix (3266) and the re-fix after the sync scan (3328). The sync scan and `oos_get_stats_by_vfid` fix the header directly, not through the hook. | 4, grep |
| S11 | The skip/arm logic is correct. When disarmed (`NO_ERROR`), the load short-circuits and nothing is touched. When armed with skip > 0, the hook decrements and the fix succeeds. When armed with skip 0, it exchanges to `NO_ERROR` and injects the error, so it fires once. The setter stores skip before error and the reader loads error before skip. The relaxed ordering does not matter because the tests are single-threaded. | 3, oos_file.cpp:3197-3220, 5006-5013 |
| S12 | The test does force the sync branch. `simulate_hint_loss(…, true)` deletes the hash hints, nulls `best[]`, and sets `num_pages = 1` and `num_other_high_best = 1`. That gives ratio 1.0 ≥ `OOS_BESTSPACE_SYNC_THRESHOLD` (0.1, line 138). The first fix uses up skip=1, the search misses, and the re-fix gets the injected error. | 3 |
| S13 | The test checks itself. If the sync branch were not taken, the first fix would succeed with no second fix, the insert would allocate a page and succeed, and both `EXPECT_EQ(insert_error, …)` and `count_user_pages == 2` would fail. | 3 |
| S14 | The forced header estimates are written unlogged (`log_skip_logging` plus `set_dirty`), so the abort does not undo them. The sync scan writes only into `tmp_hdr` (oos_file.cpp:3320-3322; sync lines 866+ write to the `oos_hdr` argument). The forced 1/1 ratio therefore survives until the retry. | 3 |
| S15 | The retry is deterministic. The first fix and a miss lead to a sync scan and a successful re-fix (hook disarmed). Then comes a second miss and a second sync and re-fix, `try_find` reaches 2, and the page is allocated, giving 3 pages. The existing user page has about 50 bytes free, so no sync result can fit a page-filling record. | 3 |
| S16 | Nothing leaks between tests. The hook is disarmed right after the insert and before any `EXPECT`/`ASSERT`, which covers the case where an armed skip is never consumed. Each test creates its own file and removes it with `remove_file_and_commit`, so the forced estimates cannot reach later tests. | 3–4 |
| S17 | Line length is fine. The longest new line (cpp:3207) is 119 columns after tab expansion, within astyle's `--max-code-length=120`. | 4 |

Command outputs not already in the table: `git status --short` printed nothing, and `grep -rn oos_test_fail_next_find_best_page_header_fix` returned only hpp:338, cpp:5006 and test lines 776 and 782.

## Answers to your questions

1. **M2 fix.** The only other way to get an error with an empty error area is a `pgbuf_fix` rejected under `LK_FORCE_ZERO_WAIT` (S3). No such override encloses this path (S4), and debug builds would already assert there (S6). The "corrupted record" text can therefore appear only for a real lost header or a page-buffer invariant break, not for an interrupt or a latch timeout. One edge remains: if a stale earlier error is left in the error area, the new check skips `er_set` and that stale code is what the caller sees. This was already true before the PR and is not a regression. The message takes no arguments and is appropriate (S5), and no useful debug check was lost (S6).
2. **Test hook.** The logic is correct (S11), disarming with `NO_ERROR` is a no-op, the default argument is placed correctly (S9), and the hook has no effect on builds without unit tests (S8).
3. **New `HeaderRefix*` tests.** They do force the sync branch and check themselves (S12, S13). The header change persists across the abort, but the retry stays deterministic and still ends with 3 pages (S14, S15), and nothing leaks to later tests (S16).
4. **Production path.** The M2 `er_set` is the only production change (S8). Its only effect is a more informative error on a path that cannot occur in a normal build (S7).

## Candidate findings

None proposed as P0–P3.

**Optional note N1 (not a finding).** `HeaderRefix*` passes on `insert_error == injected_error`, which a failure of the first fix would satisfy just as well. If the skip counter were ever broken so the first fix failed, these tests would quietly duplicate the `HeaderFix*` tests. The skip logic is trivial and checked from source (S11), so the risk is small. A cheap guard would be to read back the skip counter, or to note that the forced 1/1 ratio, not the skip, is what proves the sync branch ran. Not proposed as P3.

## Rejected hypotheses

- **Misleading "corrupted record" from a zero-wait latch:** unreachable on this path (S3, S4).
- **"Corrupted record" masking an interrupt:** interrupts always set `ER_INTERRUPTED` first, so the `er_errid() == NO_ERROR` guard skips the `er_set`.
- **Default argument mismatch or a stale one-argument declaration:** neither exists (S9).
- **Hook leaking into later tests:** disarmed before any assertion, and each file is removed (S16).
- **Unlogged header change breaking the retry or later tests:** the retry is deterministic and the change is confined to a file that gets removed (S14–S16).
- **Re-fix never reached:** ratio 1.0 forces the sync branch (S12).
- **Hidden production changes:** none (S8).
- **Over-length line:** no (S17).

## Unresolved questions

None blocking. The new tests have not been run; that evidence would come from the build running in the background, which I did not touch.

**Coverage:** complete for questions 1–4, using about 19 tool calls.
