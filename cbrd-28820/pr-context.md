# CBRD-28820 draft context

Companion record for [pr-body.md](pr-body.md). Not uploaded.

## Identity

- Ticket: [CBRD-28820](https://jira.cubrid.org/browse/CBRD-28820) (`Confirmed` when the draft was written, 2026-12-16)
- Source repository and branch: `vimkim/cubrid`, branch `CBRD-28820`
- Base: `CUBRID/cubrid` `develop` (merge base `075eb7beb7`)
- `SOURCE_COMMIT`: `93de184f0ab5a18923eb21a873f91ffe1854a242`
- Observed remote head before publication: branch `CBRD-28820` absent on `vimkim/cubrid`; no PR for the ticket (2026-12-16)
- TC: `CUBRID/cubrid-testcases-private-ex`, local branch `CBRD-28820`, commit `8a5876188e8cd883951fe5b5782fdd84318d663a`, `shell/_40_guava/cbrd_28820/cases/cbrd_28820.sh`

## Proposal

- Target repository: `CUBRID/cubrid`; operation: `create` (draft)
- Proposed title: `[CBRD-28820] Test vacuum abort on failed OOS reclaim intent`
- Operations, each after the user's confirmation:
  1. Push `CBRD-28820` (`SOURCE_COMMIT`) to `vimkim/cubrid`, new branch, no force.
  2. Create the draft PR with base `develop`, head `vimkim:CBRD-28820`, assignee `vimkim`, body `cbrd-28820/pr-body.md`.
  3. Wait for `TC Branch Sync`, then put the TC commit on `tc/pr-<N>` of `cubrid-testcases-private-ex` and push without force. Set the title `[CBRD-28820] Add a shell TC for OOS records after a failed or rolled back UPDATE` and the body `cbrd-28820/tc-pr-body.md` on that TC PR, and keep it in draft, assigned to `hornetmj`.
  4. JIRA transition `Confirmed` -> `Analysis` (`Start Analysis`).
  5. Start the review and CI flow of the draft PR.
- Docs integration: authorized by the user's Tier 1 workflow for `my-cubrid-docs`.

## Authorization

- 2026-12-16, the user approved stage 2 of the plan with three decisions: add the fault injection and hook, leave the two `OosRealVacuumUpdateNotify` tests to #8493, and cover path 1 in standalone mode in the shell TC.
- The plan asks for the user's confirmation of this PR draft before any push, PR, or JIRA write. The user gave that confirmation on 2026-12-16 for all four listed operations (engine draft PR, TC push with the TC PR kept in draft and `hornetmj` assigned, JIRA `Analysis`, review and CI flow).

## Verification evidence

Raw logs are in the local evidence directory of the ticket, outside this repository.

- `test_oos_real_vacuum_intent_fail`: 30 of 30 runs passed (debug), and once more after the rebase. Release: skipped.
- Negative control (forward page released right after its log record, in `vacuum_heap_record`): the test fails. With gtest's break on failure off, the INSERT takes slot 1, the forward slot, and the abort stops at `slotted_page.c:2200`.
- All 98 configured OOS ctests before the rebase: 96 passed. `test_oos_vacuum_server` and `test_oos_real_vacuum_latch_timeout_backoff` failed. On develop `450e05e2e4` without this change, the first failed 3 of 3 runs and the second 1 of 3.
- The real-vacuum ctests after the rebase: all passed except `test_oos_real_vacuum_latch_timeout_backoff`.
- Shell TC: debug 2 of 2 and release 3 of 3 runs passed, 13 verdicts each. The testcase rule check reports 0 errors and 0 warnings.
- Static analysis of the change: 0 new cppcheck, clang-tidy, and duplicate-code findings. `vacuum_heap_oos_log_reclaim_intent` CCN 12 -> 15, not flagged.

## Execution record

2026-12-16, under the confirmation above:

1. Pushed `CBRD-28820` to `vimkim/cubrid` at `93de184f0ab5a18923eb21a873f91ffe1854a242`.
2. Created the draft PR [CUBRID/cubrid#9275](https://github.com/CUBRID/cubrid/pull/9275). Its body equals `pr-body.md` (SHA-256 `1dd07e0b1fd072c940fd382c409abba5e4a8e433f10a920a67a95039b444f60e`).
3. Cherry-picked the TC commit onto `tc/pr-9275` as `b0d56fb2b3ad4c3ce3e1df1640fcdf580b21bbaf` and pushed without force. [CUBRID/cubrid-testcases-private-ex#5884](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5884) has the new title and body, is still a draft, and has `hornetmj` as requested reviewer.
4. [CUBRID/cubrid-testcases#5132](https://github.com/CUBRID/cubrid-testcases/pull/5132) has no TC change and stays as created.
5. JIRA: `Confirmed` -> `Analysis`.
6. Review and CI flow started: self-review, Greptile request, and CI run.
