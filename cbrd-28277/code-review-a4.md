# Code review: CUBRID PR #8843 (CBRD-28277), minor-cleanup verification

**Goal.** This is the Option-A minor-cleanup verification round for [CUBRID/cubrid#8843](https://github.com/CUBRID/cubrid/pull/8843). The previous clean review was [code-review-a3.md](code-review-a3.md) at `d41a5420e0`. This round checks the cleanup commits `d41a5420e0..48b99c2cdc` for new P0/P1/P2 regressions and does not reopen style questions.

**Result.** The review found **no confirmed defect and no regression**. The cleanup fixes three of the four minor items carried from attempt 2:
- **M-1 fixed:** the corrupted-slot branch now has a test that exercises it.
- **M-2 fixed:** `oos_chunk_exists` now reports `ER_HEAP_OOS_CORRUPTED_RECORD`.
- **M-3 fixed:** the comments now describe the delete-pass case correctly.
- **M-4 still open:** the `ER_REPL_ERROR` branch is untested.

At this head the Debug build passed, the static check found nothing new, and `ctest -R oos` passed 76/76, including the new test.

| Item | Value |
|---|---|
| Repository / PR | CUBRID/cubrid #8843 (draft, author vimkim, head `vimkim/cubrid:CBRD-28277` → `develop`) |
| Comparison | `git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e 48b99c2cdc45b4db34548a5b39a91c9b25e0dcd5` |
| Incremental comparison | `git diff d41a5420e06d5d90dff3b6ba624777889535d5e0 48b99c2cdc45b4db34548a5b39a91c9b25e0dcd5`: commits `35afe737cf` and `48b99c2cdc`, 2 files, +69/−10 |
| base SHA | `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` |
| head SHA | `48b99c2cdc45b4db34548a5b39a91c9b25e0dcd5` |
| merge-base SHA | `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` (same as base) |
| Patch SHA-256 | full `5a7d3e9b045d46afb9f31784dd49691130aca1f6f20f0cbeb25274c738d3f130`; incremental `bac98089e4ea921a35bc63084eada51d8f575d8aa7d64fd8bd8dfe8ad3bdc85a` |
| Snapshot date | 2026-12-01 (KST) |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** **no**.

## Status of the carried minor items

| Item | Status at `48b99c2cdc` | Evidence |
|---|---|---|
| M-1: no test for the corrupted-slot branch | **Fixed.** New test `UnreadableOccupiedSlotIsReportedAsACorruptedChain`. It sets an occupied head slot's `offset_to_record` to 1, which points inside the page header and is unlogged and restored afterwards. It then checks that `oos_chunk_exists` and `oos_delete` both return `ER_HEAP_OOS_CORRUPTED_RECORD`, that the outcome stays `UNKNOWN`, and that the chain reads back intact after the restore. | The test passed (level 4). The reviewer showed it would fail on the previous `oos_chunk_exists` (level 3). |
| M-2: `oos_chunk_exists` returned `ER_SP_UNKNOWN_SLOTID` for the same corruption | **Fixed** (`oos_file.cpp:3818-3824`). | Level 3 plus the test. |
| M-3: comment overstated "rejected before anything is modified" | **Fixed** (`oos_file.cpp:3784-3786`, `:3857-3860`, `:4142-4143`). The comments now separate rejection by the read-only walk from a corrupted slot first found by the tail-first delete pass. | The reviewer confirmed the text against `oos_collect_chain_prefix` and the delete loop (level 3). |
| M-4: `ER_REPL_ERROR` branch untested | Still open. The branch can only be reached in a release build. | Not in this round's scope. |

## Confirmed findings

None.

## Minor findings (non-blocking)

1. **M-4 (carried):** the `ER_REPL_ERROR` branch in `repl_log_insert_internal` has no test.
2. **M-5 (P3, test strength):** in the new test, `outcome` starts as `OOS_DELETE_OUTCOME_UNKNOWN`, which is also the expected value. `EXPECT_EQ (outcome, OOS_DELETE_OUTCOME_UNKNOWN)` therefore cannot catch an outcome the code never wrote. Starting it at another value, such as `OOS_DELETE_RECLAIMED`, would make the check meaningful. The test also does not assert `exists == false` after the failed probe.

## Safety facts for the incremental change

| # | Behavior changed | Fact that makes it safe | Evidence |
|---|---|---|---|
| H1 | `oos_chunk_exists` returns `ER_HEAP_OOS_CORRUPTED_RECORD` instead of `er_errid()`/`ER_FAILED` when `spage_get_record` fails | With PEEK, `spage_get_record` can only return `S_SUCCESS` or `S_DOESNT_EXIST`. The second needs an occupied slot that is unreadable, because `oos_is_slot_empty` has already returned on empty and out-of-range slots. So no other failure kind is lost. A real `pgbuf_fix` error still keeps its own code. The page is unfixed on every path before the error is set. Only tests call the function. Every test caller expects `NO_ERROR` or treats any error as "present" (`test_oos_real_vacuum_server.cpp:2187`), and none expects the old code. | R1 level 3, plus a passing ctest |
| H2 | The test modifies a page in the buffer without logging it | The tests link `cubridsa`. The page-flush daemons exist only in `SERVER_MODE`, and the code in the window writes no log records, so no checkpoint can run. Only plain statements sit between the corruption and the restore, so no gtest `ASSERT` can skip the restore. A setting of 1 does not trip the new `oos_is_slot_empty` assert, which rejects only 0, and `spage_is_unknown_slot` only calls `er_log_debug` in debug builds. One residual remains: a synchronous victim flush of this page during the window, which is negligible for a test. | R1 level 3, plus the test passing in a Debug build (level 4) |
| H3 | Comment-only changes | Text checked against the code. | R1 level 3 |

## Coverage and verification

See [code-review-a4-coverage.md](code-review-a4-coverage.md).

All checks ran at `48b99c2cdc` in `/home/vimkim/gh/cb/CBRD-28277-pr-8843` (clean, preset `debug_gcc`, Debug):

| Check | Command | Result |
|---|---|---|
| Static check | `cubrid-static-check 26c69b7c69… 48b99c2cdc…` | exit 0. No new cppcheck, clang-tidy, clone or complexity findings. `oos_chunk_exists` complexity went from CCN 6 to 5. |
| Build | `just build` | passed |
| Install | `cubrid service stop`, then `just install` | passed; this head's `libcubrid.so` was installed |
| OOS suite | `ctest -R oos --output-on-failure` | **76/76 passed**, with no timeouts (load average about 13) |
| Eager diagnostics, verbose | `ctest -R '^test_oos_eager_diagnostics$' -V` | 13/13, including `UnreadableOccupiedSlotIsReportedAsACorruptedChain` |

Not run:
- a release build, which would also cover the release-only `assert_release` path of the new test;
- a run of the new test at `d41a5420e0` to show it fails there (shown by source argument instead);
- HA fault injection, which does not apply because the change touches no log, replication or on-disk format.

## Unverified risks and dropped candidates

- No material unverified risk.
- R1 disproved 3 hypotheses:
  - `oos_chunk_exists` now misreports an empty slot;
  - the test's page edit becomes persistent through a background flush;
  - offset 1 trips a debug assert.
- R1 kept 2 P3 items. P3-b became M-5. P3-a is folded in here: the delete-pass-only corruption path has no test, and that path needs corruption between two latch windows.

## Budget accounting

- **Mode:** bounded. No hard cap was enforced.
- **Agents:** 1 reviewer, R1 on sonnet. The harness reported about 135k tokens and 28 tool calls against a target of about 15, so the reviewer went over its target. There were no retries or nested agents.
- **Coordinator usage:** not measured. Account telemetry is unavailable.
