# CBRD-28036 PR draft context

- Ticket: [CBRD-28036](https://jira.cubrid.org/browse/CBRD-28036) — [OOS] growth lock 대기에 인터럽트 확인을 넣어 질의 취소와 서버 종료에 응답하게 한다
- Source repository/branch: `vimkim/cubrid:CBRD-28036`
- SOURCE_COMMIT: `9e26fa7f27950b569a692274cec58ea34ac42a7f` (one commit over `develop` `64f49d2054`)
- Observed remote head before publication: branch absent on `vk` (new PR)
- Target: `CUBRID/cubrid`, base `develop`; operation `create` (Draft)
- Proposed title: `[CBRD-28036] Check interrupts while waiting for OOS growth lock`
- Body: `cbrd-28036/pr-body.md`; no separate explanation document

## Authorization

The Herdr Commander kickoff for this Space (2026-12-04) states: "User authorized (2026-12-04): implement, verify locally, push branch to vk, open Draft PR to CUBRID/cubrid:develop, and run cubrid-pr-flow start --pr <N> --ticket <TICKET> --json". This covers the operations below. Reviewers and Ready-for-review stay with `cubrid-pr-flow`.

## Operations

1. `git push vk CBRD-28036` (new branch)
2. `gh pr create --draft --repo CUBRID/cubrid --base develop --head vimkim:CBRD-28036` with the body file and title above; assign `vimkim`
3. `cubrid-pr-flow start --pr <N> --ticket CBRD-28036 --json`

## Design decision

ANALYSIS candidates in the JIRA issue: (1) periodic timed wait plus interrupt check, (2) per-file condition variable. Chose (1) only. (2) reduces wake-ups from other files' releases but does not by itself make the wait interruptible, and its benefit is unmeasured; not needed for the responsiveness acceptance criteria.

## Local verification (2026-12-04, debug_gcc, SA-mode gtest)

- Negative control: `test_oos_growth_sweep` built against the original `oos_file.cpp` (`LD_LIBRARY_PATH` forced to build-tree `libcubridsa`): `InterruptStopsAGrowerWaitingForTheGrowthLock` fails, "the waiter did not respond to the interrupt while the growth lock was held".
- After fix: `test_oos_growth_sweep` 19/19 pass, 5 consecutive runs; interrupt case completes in ~100-107 ms (one wait period).
- `ctest -R '^test_oos' -E vacuum_server`: 72/78 pass; 6 Not Run are `test_oos_real_vacuum_*` whose binary does not compile on develop (pre-existing, `heap_alloc_new_pages` signature from `9506a1b8e2`; fixed by open PR #8895 / CBRD-28605). Not applied locally.
- Code style: `.github/workflows/codestyle.sh` no diff on both files (lefthook pre-commit passed).
- `cubrid-static-check 64f49d2054 9e26fa7f27`: cppcheck 0, clang-tidy 0, CPD 0, lizard 0 flags. An earlier revision (`275c1c4f34`) flagged `oos_reclaim_claim_growth` CCN 7 -> 13; the wait and the unlocked interrupt check were extracted into `oos_reclaim_wait_growth_locked ()` and `oos_reclaim_is_interrupted_unlocked ()` (now CCN 9). Tests rerun on `9e26fa7f27`: same results as below.
- cppcheck: not run locally (local 2.22 vs CI-pinned 2.13); left to CI `check.yml`.
- Not measured: real-server cancel/shutdown latency end to end; SERVER_MODE path covered only by code review (same `logtb_is_interrupted` semantics as `pgbuf_fix`).

## Results

- 2026-12-04: docs landed on `my-cubrid-docs` main (`1477893c39`) before the PR write; body SHA-256 `c4a97571dfc084861783823e344bc4eea2557240fde6cd68c7a4d5062f5a9139`.
- 2026-12-04: `git push -u vk CBRD-28036` -> remote head `9e26fa7f27950b569a692274cec58ea34ac42a7f` (= SOURCE_COMMIT).
- 2026-12-04: Draft PR created: [CUBRID/cubrid#8958](https://github.com/CUBRID/cubrid/pull/8958), base `develop`, assignee `vimkim`, title as proposed; uploaded body equals `pr-body.md`.
- 2026-12-04: `cubrid-pr-flow start --pr 8958 --ticket CBRD-28036 --json` -> `status: started`; review sub-tab `w2YM:t2`, Greptile requested, `/run all` receipt <https://github.com/CUBRID/cubrid/pull/8958#issuecomment-7411063841>, watch request 197.
