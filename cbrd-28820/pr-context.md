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

## Round 2, 2026-12-17

The user approved: rebase onto `develop`, fault injection code 800001 -> 800002, the fixes for T-1, T-2, E-1, E-2, T-3 and the Greptile thread, TC push, engine force-push, Greptile reply, and a restart of review and CI.

1. Engine branch rebased onto `5c72a93aee` and force-pushed with a lease: `93de184f0a` -> `8eadfd059f0d94a074ff3c5fcae9440c639ed7bd`. Code 800001 was taken on `develop` by #9131.
2. `tc/pr-9275` of cubrid-testcases-private-ex: fixes in `e62a2e8d9a`, then a merge of `develop` up to `d8220f4d7a` (`a7cc80b6c8`).
3. `tc/pr-9275` of cubrid-testcases: merge of `develop` up to `b9936eb400` (`8fbbc4bd63`), still no changed file. CI refused to start while the TC branches were older than the engine base.
4. Replied to the Greptile thread and started review attempt 2 and [`/run all`](https://github.com/CUBRID/cubrid/pull/9275#issuecomment-7798189789).

Local checks at the new head:

| Check | Result |
| --- | --- |
| `test_oos_real_vacuum_intent_fail`, debug | 30 of 30 passed |
| Forward page released early (CBRD-27858 reverted) | 5 of 5 failed, as required |
| 300 ms between chunk deletes (E-1) | 5 of 5 passed |
| 1.5 s stall of the test thread (E-2) | 5 of 5 failed with "the home page stayed busy" |
| OOS ctests, debug | 96 of 99 passed |
| Shell TC | debug 4 of 4, release 2 of 2; 17 of 17 verdicts OK |
| Static check | 0 new findings |

The 3 failed ctests: `test_oos_vacuum_server` fails on `develop` too. `test_oos_concurrent_insert_2` hit its 60 s timeout under host load, and `_3` then found the server still running. Both passed 5 of 5 reruns.

`pr-body.md` and `tc-pr-body.md` are corrected here (code 800002, scenarios, 17 verdicts, #8493 merged) but not uploaded. GitHub still shows the first versions until the user confirms.

## Round 3, 2026-12-17

The user approved: fix the second Greptile finding together with the review attempt 2 findings, push with `--force-with-lease`, and restart review and CI. The user asked to see the PR body drafts before any upload. The drafts are not uploaded.

1. Review attempt 2 ended with no blocking finding.
2. Engine: `8eadfd059f` -> `bbc320accdddf805af7932fe3006f99b17ef228f`. When the rerun of vacuum keeps the home page busy, the unit test skips the check of the home record instead of failing (E-2r and Greptile).
3. `tc/pr-9275` of cubrid-testcases-private-ex: `c62093b34b`. Verdict 9 also checks that the OOS file grew from 3 to 4 pages (C-2).
4. Replied to the Greptile thread; review attempt 3 and [`/run all`](https://github.com/CUBRID/cubrid/pull/9275#issuecomment-7798870712) started.

Local checks: the unit test passed 30 of 30 runs with no skipped check, and 5 of 5 with a 1.5 s stall of the test thread. The shell TC passed with 17 of 17 verdicts on debug (1 run) and release (2 runs).

## PR bodies uploaded, 2026-12-17

Review attempt 3 had no blocking finding. Its two minor findings (D-1, D-2) were the outdated PR bodies. After seeing the drafts, the user asked to resolve these findings. `pr-body.md` and `tc-pr-body.md` are now the live bodies of CUBRID/cubrid#9275 and CUBRID/cubrid-testcases-private-ex#5884. No code changed, so the head stays `bbc320accd` and the running CI was not restarted.

## Ready for review, 2026-12-17

`/run all` on `bbc320accd` ended with known failures only (`cbrd_27923`, `check_option` verdict 62, and the 57 `test_sql_by_cci` cases that also fail on other PRs). The user then asked to open both PRs for human review and to request `hornetmj` on the engine PR, now and for later engine PRs. Both PRs are Open. Requested reviewers: `beyondykk9` (added automatically when the PR opened) and `hornetmj` on the engine PR, `hornetmj` on the TC PR.
