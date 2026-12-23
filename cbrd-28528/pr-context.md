# PR Draft Context: CBRD-28528

- **Status**: published on 2026-12-23 as Draft PR [#9457](https://github.com/CUBRID/cubrid/pull/9457). The user's work order of 2026-12-23 authorizes the `vk` push, the Draft PR, forward JIRA transitions and the start of the review and CI flow without another confirmation.
- **Operation**: `create` (Draft PR, assigned to `vimkim`)
- **Target repository / base**: `CUBRID/cubrid` / `develop`
- **Source repository / branch**: `vimkim/cubrid` (`vk`) / `CBRD-28528`
- **SOURCE_COMMIT**: `d5101f57278ebd4307d8514bd8b6c1bf9e5e692f`, on `develop` `5d86d4e3a3`
- **Observed remote head**: branch absent on `vk` before publication; now `SOURCE_COMMIT`
- **Title**: `[CBRD-28528] Keep the older unflushed LSA when a page flush fails`
- **Docs branch / integration branch**: `cbrd-28528-pr-body` -> `main`
- **JIRA**: already `Analysis`, no transition needed
- **TC repositories**: no changes. The test needs a fixed order of two threads and a write error.

## Verification

GCC 11.5. The rows marked (a) ran at `883d0f1fdf` on `637375a93c`, before a rebase that changed only context (`git range-diff` shows `=`).

| Check | Without the fix | With the fix |
| --- | --- | --- |
| `test_pgbuf_oldest_unflush_lsa_server` | `FailedFlushBetweenCheckAndStoreOfNewLsa` fails, the other 2 cases pass | all pass; 20 repeats (a), 3 repeats after the rebase |
| Issue reproduction, release, restart after a crash (a) | the change at L1 is lost, 3 of 3 | kept, 3 of 3 |
| Same runs, BCB LSA before the checkpoint and its redo start, read in 2 runs (a) | both L2 | both L1 |
| Full debug ctest (a) | not run | 107 of 108 pass |
| `cubrid-static-check` | | 0 new findings; `pgbuf_set_lsa` CCN 11 to 12 |

- The failed ctest is `test_oos_vacuum_server` (`test_oos_vacuum_server.cpp:361`, -1 instead of -1396). It fails the same way in a build without the `pgbuf_set_lsa` change. CBRD-29089 / #9389.
- `page_buffer.c` compiles with the release `-Werror`. The full release build stops at `object_domain.c` (`return-local-addr`, not changed here, CBRD-28818). The build for the reproduction kept only that warning from being an error.
- The reproduction is the script attached to the issue, with three changes: the breakpoint offset, the volume of the heap (now volume 0) and the time at which the LSA is read.

Related open PRs: #9341 (CBRD-28527) and #9342 (CBRD-28526). Neither changes `pgbuf_set_lsa`.

## Handoff (2026-12-23)

- The testcase branches `tc/pr-9457` of both testcase repositories contain the latest `develop`. They have no changes from this work.
- Greptile was requested and answered "safe to merge". `/run all` was posted once: [comment](https://github.com/CUBRID/cubrid/pull/9457#issuecomment-7986873409).
- The self-review did not start at first: the host was at its limit of 50 live agents.

## Minor review findings (2026-12-23)

New head: `7e231bacf0ef5e06233100c902aa7c6a787953a6`, a normal push on `d5101f5727`. Only the new unit test changed.

| Finding of [code-review-pr-9457.md](code-review-pr-9457.md) | Result |
| --- | --- |
| `MINOR-1`: unlocked read of `oldest_unflush_lsa` | Not changed. The read was there before this PR, and the review confirms that durability holds. `LOG_LSA_ATOMIC` is a possible follow-up; no issue is filed. |
| `MINOR-2`: unchecked descriptors and label | Fixed. The released `fcntl` lock is left as is: the test runs alone. |
| `MINOR-3`: the volume became writable before the join | Fixed: `read_only_volume` is declared before the join. |

Greptile left no inline threads.

- Without the `pgbuf_set_lsa` change, `FailedFlushBetweenCheckAndStoreOfNewLsa` still fails. A forced assertion failure in `FailedFlushAfterStoreOfNewLsa` ends the case without a hang, and the next case passes.
- With the change: both `test_pgbuf_*` tests pass 20 repeats. Full debug ctest: 107 of 108 pass; `test_oos_vacuum_server` fails at the same line as before (CBRD-29089 / #9389).
