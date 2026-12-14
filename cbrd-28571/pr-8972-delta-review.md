# CUBRID/cubrid#8972 delta review (CBRD-28571)

Goal: re-review what changed after vimkim's APPROVE at `eace3b77`, on the author's re-request. Most consequential result: the author's commit `5e3b371e` only rewords two comments. The new wording is correct and resolves the prior note M-1. No defect was confirmed.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/8972 |
| Base | `e0cedd82439bd5b3306e6258112fc742dbe5fd8c` (develop) |
| Head | `5e3b371e0e5475bcf53f4fb717bfc3332ba272dd` |
| Merge base | `e0cedd82439bd5b3306e6258112fc742dbe5fd8c` |
| Previously reviewed head | `eace3b777d9dfd91b2ffefdfc121841878eb6740` (APPROVED); [prior report](pr-8972-review.md) |
| Delta | `5e3b371e` (`src/storage/page_buffer.c` +4/-2, comments only) plus develop merge `f64545ee51` |
| Date | 2026-12-14 |

## Verdict

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no.

## What changed since the approved head

The coordinator diffed the two patches after removing `@@` and `index` lines. Only two comment bodies differ, in the `exit:` cleanup loops of `pgbuf_ordered_fix_release` and `pgbuf_ordered_callback_release`:

- Old: "keep er_status of this function as the error of the thread"
- New: "log only and leave the error of the thread as it is, to stay consistent with er_status returned by this function"

## Safety facts

| # | Fact | Evidence |
|---|---|---|
| D1 | The PR's code hunks are token-identical to the approved ones. | Level 3; coordinator replay of the normalised patch diff |
| D2 | The new wording is true. `pgbuf_log_bcb_trylock_error` wraps `er_set_with_oserror` in `er_stack_push`/`er_stack_pop`, so it logs without replacing the thread error. `er_status` is computed before both loops. | Level 3 |
| D3 | The develop commits that touch `page_buffer.c` (CBRD-27194, 27262, 28171, 28240, 28265) change no function the PR depends on: `pgbuf_search_hash_chain`, its 8 four-argument callers, the trylock helpers, the FI hook. | Level 3 |
| D4 | CBRD-27549 adds statement-failure bookkeeping in `error_manager.c`, but only outside `SERVER_MODE`. It does not interact with the push/pop logging. The fault-injection code `1100000` remains unique. | Level 3 |

No execution was possible because local builds were not allowed. The reviewer observed that CI reports `build (debug)` and `build (release)` SUCCESS at this head. At the time of review, `test_shell`, `test_sql` and `test_sql_by_cci` were pending. `TC Merge Gate` waits for the paired TC PR `cubrid-testcases-private-ex#5479` to land.

## Confirmed findings

None.

## Non-blocking notes

- **P3-A (merge redundancy):** `page_buffer.c` at head includes `fault_injection.h` twice, at line 39 (develop, CBRD-28265) and line 72 (this PR). The include guard makes this harmless. The PR's line could be dropped.

## Coverage and budget

One reviewer did this review: a combined systems/concurrency role (Claude Sonnet), about 42 tool calls over roughly 3.7 minutes. Its report is in [pr-8972-delta-review-reviewer.md](pr-8972-delta-review-reviewer.md). The coordinator replayed the normalised diff and the include lines. The budget was bounded with no hard cap.
