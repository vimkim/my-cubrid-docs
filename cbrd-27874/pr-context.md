# CBRD-27874 PR draft context

- Ticket: CBRD-27874 (parent CBRD-26978), work-tracker #1130
- SOURCE_COMMIT: 43ad462780e7167754ea6423d7a667c81904727c
- Source: vimkim/cubrid branch `CBRD-27874` (remote `vk`); remote head before push: absent
- Target: CUBRID/cubrid, base `develop`; operation: create (draft), assignee vimkim
- Proposed title: `[CBRD-27874] Check VOT bounds in OOS key sizing and replica OID fixup`
- Body: `cbrd-27874/pr-body.md`; context: `cbrd-27874/pr-context.md`; plan: `cbrd-27874/plan.md`
- Docs task branch `cbrd-27874` -> integration branch `main`
- Operations: push `CBRD-27874` to vk; `gh pr create --draft --base develop --head vimkim:CBRD-27874 --assignee vimkim`; then `/run all` via cubrid-ci-trigger.
- Authorization: Herdr Commander kickoff, 2026-11-30 — "사용자가 이 일괄 작업에서 draft PR 생성을 이미 승인했으므로 추가 확인 없이 생성한다" and step 5 "CI(run all)를 트리거" (user approved the OOS TODO 1 batch on 2026-11-30).

## Verification (local, debug_gcc)

- Build/install: exit 0.
- `ctest --no-tests=error -R oos`: 73/73 passed (test_oos_server 18.55 s) including the two new tests.
- Formatting: CI `codestyle.sh` (indent/astyle) produced no diff.
- `cubrid-static-check 7bfcaf7c8c..43ad462780`: 0 new cppcheck/clang-tidy findings, 0 new clones, no complexity flag; cppcheck incomplete (base heap_file.c timed out at 180 s, exit 3).

## Reviewer decisions (defaults taken)

- No new error code: replica fixup uses ER_HA_GENERIC_ERROR with a new message; size estimate keeps "return 0".
- Replica fixup now accepts 4-byte VOT offsets through the shared reader instead of assert_release + ER_FAILED.
- int key-size accumulation overflow (JIRA comment) left out of scope.
