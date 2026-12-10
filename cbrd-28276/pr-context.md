# CBRD-28276 PR-1 draft context

Companion record for [pr-body.md](pr-body.md). Not uploaded.

## Identity

- Ticket: [CBRD-28276](https://jira.cubrid.org/browse/CBRD-28276) (`Confirmed` when the draft was written, 2026-12-10)
- Scope: PR-1 of the approved stage-1 plan, items 1 and 2A (per-block back-off of interrupted vacuum log blocks, and fewer repeated "is interrupted" error lines). Items 2B, 3, 4, 5 are out of scope by the user's decisions of 2026-12-10.
- Source repository and branch: `vimkim/cubrid`, branch `CBRD-28276`
- Base: `CUBRID/cubrid` `develop` (merge base `6d83da97f7`)
- `SOURCE_COMMIT`: `16a127e3137e04e61a7b1aa09a99450ff0488610`
- Commits: `ced823562d` (engine change and pure-logic test), `16a127e313` (server-level tests)
- Observed remote head before publication: branch `CBRD-28276` absent on `vk` (`git ls-remote` empty, 2026-12-10); no PR for head `CBRD-28276`.

## Proposal

- Target repository: `CUBRID/cubrid`; operation: `create`
- Proposed title: `[CBRD-28276] Back off reruns of interrupted vacuum log blocks`
- Operations:
  1. Push `CBRD-28276` (`SOURCE_COMMIT`) to `vk` (`github.com/vimkim/cubrid`), new branch, no force.
  2. `gh pr create --repo CUBRID/cubrid --draft --base develop --head vimkim:CBRD-28276 --assignee vimkim --title ... --body-file cbrd-28276/pr-body.md`
  3. Forward-only JIRA transition `Confirmed` -> `Analysis` (`Start Analysis`) when offered.
  4. `cubrid-pr-flow start --pr <N> --ticket CBRD-28276 --json`.
- Docs integration: authorized by the user's Tier 1 workflow for `my-cubrid-docs`.

## Authorization

The user's stage-2 instruction of 2026-12-10 (Korean, quoted):

> 의미 있는 단위로 로컬 커밋한 뒤, `cubrid-pr-create` 2단계 규칙에 따라 PR 본문을 작성·검증하고 `--draft` PR을 생성하세요(직접 `gh pr ready`나 리뷰어 요청 금지; 생성 직후 `CBRD-28276` 이 `Confirmed` 이고 `Start Analysis` 전이가 가능하면 `Analysis` 로 정방향 전이). 그다음 `cubrid-pr-flow start --pr <N> --ticket CBRD-28276 --json` 을 호출해 ...

This standing instruction names the draft PR creation, the JIRA transition and the `cubrid-pr-flow` hand-off. The source push to the personal fork is a prerequisite of the draft PR it names. No reviewer request, no `gh pr ready`.

## Design summary

- `src/query/vacuum_retry_schedule.hpp` (new, header-only): per-block `{runs, wait, next_run, running}` in a `std::map`, master thread only. Wait 1 s, doubled per further interrupted run, capped at 300 s (constant, user decision b). `on_interrupted` is `noexcept`; on `std::bad_alloc` it falls back to one untracked earliest block with a 1 s wait (the old behavior).
- `src/query/vacuum.c`: `vacuum_job_cursor` replaces `m_retry_blockid`/`m_next_retry_time` with the schedule; `force_data_update (true)` rewinds to the earliest due block; `is_cursor_entry_available` skips interrupted blocks that are not due; `start_job_on_current_entry` marks the block running; `vacuum_data_mark_finished` records interrupted/vacuumed blocks; `forget_before` drops blocks that vacuum data no longer holds.
- Logging: the server-mode worker line moves to `VACUUM_ER_LOG_WORKER | VACUUM_ER_LOG_JOBS`; the master logs "Processing log block N is interrupted (interrupted runs in a row: K). It runs again in T ms at the earliest, and the log from page P is kept until the block is vacuumed." at the error level only when the wait grows (10 lines for a lasting failure), otherwise at the jobs level; "Processing log block N is complete (interrupted runs before: K)." when a block that failed finishes. SA mode keeps its worker error line (SA vacuum does not retry).
- No vacuum data, log record or disk format change; no new lock; no system parameter.

## Verification evidence

Raw evidence (logs, gdb scripts, exit codes) is kept in the local confirmed-issue-flow evidence directory of this ticket (`evidence/stage2/`), outside this repository.

- Build: debug preset with unit tests, build and install exit 0; installed `11.5.0.3368-16a127e`.
- `ctest` (all 94 configured tests): 100 % passed, 414 s.
- Focused new tests before the fix (engine change reverted, tests kept): `LastingFailureWaitsTwiceAsLongAfterEachRun` fails (10 runs in 10 s, gaps ~1015 ms); `ShortFailure...` fails on the new completion line only; `OosServerVacuumRestart` fails in step 1 because it waits for the new master log line (restart behavior itself is unchanged by design).
- After the fix: gaps 1017, 2012, 4016 ms (and 1017, 2014, 4020 ms in the full run); short failure reclaimed 1101 ms after release.
- `cubrid-static-check origin/develop HEAD`: 0 new cppcheck, clang-tidy, CPD findings; no complexity flag (largest: `vacuum_finished_block_vacuum` CCN 16 -> 17).
- Native testkit focused shell runs (testcase revision `c0aed2ec3e`, private-ex origin/develop): `cbrd_27781`, `cbrd_27966`, `cbrd_27966_1`, `cbrd_27780`: each total=1 success=1, verify exit 0.
- gdb fault injection before/after (default `er_log_vacuum`): item 1, two blocks, 60 s: 43 -> 6 runs each, error lines 172 -> 24; item 2, 75 s: 21 -> 6 runs, 300 ta B-tree calls per run unchanged (item 2B). Blocks complete after the injection ends; tb `Oos_num_recs` 0.
- Code style: `.github/workflows/codestyle.sh` left all changed files unchanged.

## Execution record

2026-12-10, under the standing instruction above:

1. Material checker passed; uploaded body SHA-256 `f51af83c469e19900de7290d8172eb400a322327bc02aa1c4c07b5b7fa45cc12`.
2. Source push: `vk` `CBRD-28276` created at `16a127e3137e04e61a7b1aa09a99450ff0488610` (verified with `git ls-remote`).
3. Draft PR created: [CUBRID/cubrid#9124](https://github.com/CUBRID/cubrid/pull/9124), base `develop`, assignee `vimkim`, Draft. The GitHub body equals the uploaded file.
4. JIRA: `Confirmed` -> `Analysis` (`Start Analysis`, transition id 21).
5. `cubrid-pr-flow start --pr 9124 --ticket CBRD-28276 --json`: Greptile requested, `/run` CI started (watch request 228, `ci_state` running). The self-review launch failed 3 times (`review_state` exhausted, backend herdr): "Only a Space Lead, Commander, or external orchestrator may target workspace tabs." The session that started the flow is a Herdr Tab Lead and may not create tabs; the review needs a restart from the Space Lead, the Commander or an external orchestrator.
