# CBRD-28017 PR draft context

- Ticket: CBRD-28017 (parent CBRD-26978); work-tracker #1131
- SOURCE_COMMIT: 9316071c5f5542cdf93fa517376aa26d1d28f99e
- Source repository/branch: github.com/vimkim/cubrid `CBRD-28017` (remote `vk`)
- Base: `develop` (source base 7bfcaf7c8c)
- Observed remote head before publication: branch absent on `vk`; no PR for head `CBRD-28017`
- Target repository: CUBRID/cubrid
- Operation: create (draft), assignee `vimkim`
- Proposed title: `[CBRD-28017] Fix OOS best-page search ignoring header access errors`
- Docs task branch: `cbrd-28017` → integration branch `main`
- Body: `cbrd-28017/pr-body.md`; context: `cbrd-28017/pr-context.md`; no separate explanation

## Authorization (standing instruction)

Herdr Commander kickoff for Space CBRD-28017, 2026-11-30 (the user's batch approval of OOS TODO 1 sub-issues):
"사용자가 이 일괄 작업에서 draft PR 생성을 이미 승인했으므로 추가 확인 없이 생성한다" and
"개인 브랜치이므로 `vk` remote에 push한다", "`cubrid-ci-trigger` skill로 CI(run all)를 트리거".
Excluded by the same instruction: ready-for-review, reviewer requests, JIRA transitions/comments, merges.

## Proposed operations

1. Push `CBRD-28017` to `vk` (github.com/vimkim/cubrid); verify remote head == SOURCE_COMMIT.
2. `gh pr create --repo CUBRID/cubrid --draft --base develop --head vimkim:CBRD-28017 --assignee vimkim --title <title> --body-file cbrd-28017/pr-body.md`.
3. Docs integration into `main` (Tier 1, authorized by the user's Git workflow).

## Reviewer decisions recorded in the body

1. Propagate every header-access error (interrupt, latch timeout, I/O), not only `ER_INTERRUPTED`.
2. Header without stats record → existing `ER_HEAP_OOS_CORRUPTED_RECORD` (no new error code).
3. Three `assert (false)` removals (memsafety-8, handed over from CBRD-28277) included here.

## Evidence (local, my-cubrid-jira/CBRD-28017/evidence)

- `ctest-step1-red.log`: new tests on unfixed code — INSERT returned 0 for injected -4 (exit 8).
- `ctest-step2-green-headerfix.log`: three HeaderFix tests pass after the fix (exit 0).
- `ctest-oos-all.log`: full OOS ctest set, debug_gcc — 73/73 passed (exit 0).

## Execution record

- 2026-11-30: pushed `CBRD-28017` to vk; remote head 9316071c5f5542cdf93fa517376aa26d1d28f99e (verified).
- 2026-11-30: created draft PR https://github.com/CUBRID/cubrid/pull/8837 (base develop, assignee vimkim); published body matches `pr-body.md` (sha256 e58748c5…).
- 2026-11-30: TC Branch Sync created `tc/pr-8837` (public TC PR CUBRID/cubrid-testcases#4575); `cubrid-pr-tc-base-check` PASS for both repositories.
- 2026-11-30T10:13:53Z: posted `/run all` (https://github.com/CUBRID/cubrid/pull/8837#issuecomment-7275308097); picked up by gha-ci run 46398041134 attempt 1; cubrid-ci-watch request #145.
- No TC changes required (unit tests only); TC PRs stay open until the final merge handoff.

## Revision 2 (2026-12-02)

- Source commit: `9d4dd29372b6a82b43d0546e68a2d2a298ae9e0c` (adds re-fix tests and the M2 error set on top of `9316071c5f`).
- Authorization: user reply on 2026-12-02 via Commander, "A안(권장)대로 진행해 주세요. ... 로컬 검증 후 commit/push, cubrid-pr-flow start 실행, Greptile 스레드 답글·resolve, PR 본문 M1 문장 보완까지 모두 승인합니다."
- Body changes: M1 sentence (`lock_timeout = 0` → `ER_LK_PAGE_TIMEOUT`), M2 sentence, the re-fix test description, and the mutation result in the Test Plan. The previous body is in git history.
- Operation: body update only on PR #8837 (no title change, draft kept).
- Local evidence: `ctest-step3-mutation-red.log` (exit 8, re-fix latch timeout test returns 0 instead of -836), `ctest-step3-green-headerfix.log` (exit 0, 5/5), `ctest-step3-oos-all.log` (exit 0, 73/73).
