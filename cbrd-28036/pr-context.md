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

## Option A cleanup (2026-12-05)

Authorization: user approval relayed 2026-12-05 ("Option A — P3 + Greptile 스레드 정리 진행"): fix valid code/test minors without scope creep, verify locally, commit and push to `vk`, reply to every Greptile thread (never resolve), post `@greptileai review this` once, then rerun `cubrid-pr-flow start`.

Inputs: the five minors in [code-review.md](code-review.md) (verdict at `9e26fa7f27`) and Greptile thread `4799619163` (P2, unit test accepts a multi-second response).

| Item | Disposition |
| --- | --- |
| Greptile P2: no upper bound on the interrupt response | Fixed. `InterruptStopsAGrowerWaitingForTheGrowthLock` measures `raise_interrupt ()` to waiter exit with `steady_clock` and fails at 1 s or more (10x the 100 ms period). |
| CF-1: waiter count dips to 0 between timed waits; double-read asserts could flake | Fixed in the tests. `wait_for_growth_waiter ()` returns the count its spin loop saw, and `ConcurrentGrowerWaitsForActiveSweep` asserts on its own loop value. The engine counter is unchanged. |
| CF-2: `er_set_with_oserror ()` reports a stale `errno` after a failed `pthread_cond_timedwait ()` | Fixed. `oos_reclaim_wait_growth_locked ()` stores the wait's return code in `errno` before it returns `ER_CSS_PTHREAD_COND_TIMEDWAIT`. |
| CF-3: a 100 ms wake-up can recreate an entry that `oos_reclaim_forget_file ()` erased | Not changed. Only `oos_remove_file ()` (heap destroy) erases entries, and that excludes concurrent DML on the class. Before this PR a waiter also recreated the entry after the release broadcast. Hardening is out of scope. |
| CF-4: `CLOCK_REALTIME` deadline | Not changed (informational). A backward clock step only delays the interrupt check; the release broadcast still wakes the waiter. Same as `pgbuf_make_latch_timeout ()`. |
| Pre-existing C1 (`oos_find_best_page ()` first header fix drops `ER_INTERRUPTED`) and C2 (`oos_file_alloc_new ()` `assert (false)` on `file_alloc ()` failure) | Not changed: not introduced by this PR and outside its scope. Candidates for a separate JIRA issue (no JIRA change made). |

Source commit: `7471135ac9a88167e7e0691befe3495dea90a78a` (one commit over `9e26fa7f27`), pushed to `vk/CBRD-28036`; PR head verified.

Verification (debug_gcc, scratch install `~/.cub/install/CBRD-28036/debug_gcc`):

- `just build-and-install`: exit 1 only on the known develop break (`test_oos_vacuum_server.cpp`, `test_oos_real_vacuum_server.cpp`: `heap_alloc_new_pages` arguments; fix in #8895). `cmake --build -- -k 0` fails on those 2 objects only; `cmake --install` exit 0.
- `ctest -R '^test_oos_growth_sweep$'`: 19/19 pass in 5 consecutive runs; interrupt case 101 ms.
- `ctest -R '^test_oos' -E vacuum_server`: 72/78 pass; 6 Not Run are `test_oos_real_vacuum_*` (same compile break).
- Negative control for the new bound: with `OOS_RECLAIM_GROWTH_WAIT_MSECS` temporarily set to 3000 (build-tree `libcubridsa`, not committed), the test fails with "the waiter took 3000 ms to respond to the interrupt". Restored to 100 and rebuilt; the test passes again.
- Code style: no diff (lefthook). `cubrid-static-check 64f49d2054 HEAD`: cppcheck 0, clang-tidy 0, CPD 0, lizard 0 flags.

GitHub writes:

- Reply on the Greptile thread: <https://github.com/CUBRID/cubrid/pull/8958#discussion_r4808865319> (thread left unresolved).
- `@greptileai review this`: <https://github.com/CUBRID/cubrid/pull/8958#issuecomment-7431324347>.
- `cubrid-pr-flow start --pr 8958 --ticket CBRD-28036 --json` for head `7471135ac9` (2026-12-05T03:51Z): `ok: false`, `status: tc_wait_timeout`. It superseded the `9e26fa7f27` run, started self-review attempt 2 (sub-tab `w2YM:t2`), and requested Greptile, but it held `/run all`. `cubrid-pr-tc-base-check --pr 8958`: FAIL for both TC repositories. `tc/pr-8958` was initialized on 2026-12-04 from an older develop: cubrid-testcases `62e0fb922f` lacks 3 develop commits (tip `c0e3b6aa90`), and cubrid-testcases-private-ex `60600fb0f8` lacks 2 (tip `57e5665dbe`). TC Branch Sync does not refresh the branch on an engine push. The engine head also lags develop (merge base `64f49d2054`).
- Blocked on a user decision: `cubrid-ci-trigger` forbids merging develop into `tc/pr-8958` alone while the engine head lags develop. Its remedy is to rebase the engine PR onto develop (force-push to `vk/CBRD-28036`) together with both `tc/pr-8958` branches, then `/run all`. The Option A approval does not cover these pushes. Triggering with the stale TC base also needs explicit approval.

## Option A cleanup, round 2 (2026-12-05)

Input: the `cubrid-pr-flow` minor prompt for head `7471135ac9` (attempt 2, [code-review-r2.md](code-review-r2.md), summary comment <https://github.com/CUBRID/cubrid/pull/8958#issuecomment-7431449006>). It listed six minors and no Greptile threads. GitHub showed the one earlier Greptile thread as resolved by Greptile after the re-review.

| Item | Disposition |
| --- | --- |
| R2-1: `errno` set inside `oos_reclaim_wait_growth_locked ()` must survive the caller's unlock | Fixed. The function returns the wait's error code through an `os_error` out parameter, and `oos_reclaim_claim_growth ()` sets `errno` just before `er_set_with_oserror ()`. |
| R2-2: a failing `ASSERT` leaves the waiter blocked, so the `std::async` future destructor waits until the 30 s ctest `TIMEOUT` | False positive. Not changed. `main ()` sets `GTEST_FLAG (break_on_failure) = true` after `InitGoogleTest` (as in 14 OOS test files), so the first failure ends the process with SIGTRAP before any destructor runs. Evidence: with `OOS_RECLAIM_GROWTH_WAIT_MSECS` temporarily 60000 (build-tree `libcubridsa`, verified by `ldd`), `InterruptStopsAGrowerWaitingForTheGrowthLock` failed with "the waiter did not respond to the interrupt..." and ctest reported `SIGTRAP***Exception: 5.13 sec`, not a timeout. A scope guard was tried and removed as dead code. |
| R2-3: `ConcurrentGrowerWaitsForActiveSweep` used a 1 s waiter-start deadline while the helper uses 5 s | Fixed. `wait_for_growth_waiter ()` is a template on the future type, and the test calls it, so the duplicated spin loop is gone. |
| CF-3, CF-4, pre-existing C1/C2 (carried) | Not changed. Same reasons as in round 1 above. |

Source commit: `d4d22c8ead73ddc7f92379e7c1fa8bb39c8638fe`, pushed to `vk/CBRD-28036`. The PR head matches, and the PR stays Draft.

Verification (debug_gcc, scratch install):

- `direnv exec . just build-and-install`: exit 1 only on the known develop break (`test_oos_vacuum_server.cpp`, `test_oos_real_vacuum_server.cpp`; fix in #8895). `cmake --build -- -k 0` fails on those 2 objects only; `cmake --install` exit 0.
- `direnv exec . just ctest`: 75/82 pass; the 7 Not Run are `test_oos_vacuum_server` and `test_oos_real_vacuum_*` (same compile break).
- `ctest -R '^test_oos_growth_sweep$'` on the final tree: 19/19 in 5 consecutive runs; interrupt case 103-126 ms.
- `cubrid-static-check 64f49d2054 HEAD`: cppcheck 0, clang-tidy 0, CPD 0, lizard 0 flags (`oos_reclaim_claim_growth` CCN 9).
- Code style: no diff (lefthook).

Flow: no Greptile reply was needed, and no separate re-review comment was posted. The `cubrid-pr-flow` daemon detected `d4d22c8ead` by itself (run 70: review `running`, CI `pending`), so `start` was not called again. `cubrid-pr-tc-base-check --pr 8958` still fails (both `tc/pr-8958` branches are behind TC develop), so the `/run all` hold from round 1 is expected to recur. The decision recorded in round 1 is still open.

## Rebase onto develop and TC baseline sync (2026-12-05)

Authorization (user, 2026-12-05): "1. 추천안대로 진행해 주세요. (엔진 브랜치 리베이스 푸시 시에는 --force-with-lease를 사용하고, 양쪽 tc/pr-8958 브랜치도 develop에 맞춘 뒤 /run all을 실행해 주세요.)"

- Before the TC pushes: `pr-final-merge-handoff plan --pr 8958 --json` showed no gha-ci run for the engine head (`d4d22c8ead`; required checks missing), so no run became stale. The covering run is the `/run all` after this sync.
- TC branches: `origin/develop` was merged into `tc/pr-8958` without force. Both init commits are empty, and each merged tree equals develop, so the TC PRs stay at 0 changed files.
  - cubrid-testcases: `62e0fb922f` -> `44023b4d28` (parents `62e0fb922f`, `c0e3b6aa90`). `cubrid-tc-rules-check`: PASS, 0 TC files.
  - cubrid-testcases-private-ex: `60600fb0f8` -> `9cc35df060` (parents `60600fb0f8`, `57e5665dbe`).
  - `cubrid-pr-tc-base-check --pr 8958`: PASS for both repositories.
- Engine: rebased onto `origin/develop` `7c02f03bcb` (4 new develop commits: CBRD-28289, CBRD-28520, CBRD-28482, CBRD-28177). The rebase had no conflicts. Pushed with `git push --force-with-lease=CBRD-28036:d4d22c8ead... vk CBRD-28036`: `d4d22c8ead` -> `07b141210bf374bbe5df98f7f17701f0728b22d7`. The PR head matches, the PR is MERGEABLE, and it stays Draft.
  - Commits: `085266542e` (fix), `8f4d9f6d4f` (round 1), `07b141210b` (round 2).
- Verification on the rebased tree (debug_gcc, scratch install): `just build-and-install` and `cmake --build -- -k 0` fail only on the known `test_oos_vacuum_server.cpp` / `test_oos_real_vacuum_server.cpp` break (#8895 is not on develop yet); `cmake --install` exit 0. `test_oos_growth_sweep` 19/19 in 3 runs. `just ctest`: 75/82, and the 7 Not Run are the same two binaries. `cubrid-static-check origin/develop HEAD`: 0 new in all four checks.
- CI: `cubrid-pr-flow start --pr 8958 --ticket CBRD-28036 --json` for `07b141210b` returned `status: started`. It started self-review attempt 3 (sub-tab `w2YM:t2`), requested Greptile (<https://github.com/CUBRID/cubrid/pull/8958#issuecomment-7431817560>), and posted `/run all` (<https://github.com/CUBRID/cubrid/pull/8958#issuecomment-7431819634>), with the watch registered as request 205. The gha-ci run is [47478533501](https://github.com/CUBRID/cubrid/actions/runs/47478533501) (queued at 2026-12-05T04:25Z).
