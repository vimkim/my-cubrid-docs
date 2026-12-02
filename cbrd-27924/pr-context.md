# CBRD-27924 PR draft context

- Ticket: CBRD-27924 (sub-task of CBRD-26978; follow-up of CBRD-26659)
- SOURCE_COMMIT: `e6cea5272c7e6d8d93b0dbd68c46bd37056f2537`
- Source: `vimkim/cubrid` branch `CBRD-27924` (remote head observed = SOURCE_COMMIT, pushed 2026-11-30 under the batch push authorization)
- Base: `CUBRID/cubrid` `develop` (branch point `7bfcaf7c8c`)
- Target: `CUBRID/cubrid`, operation `create`, no existing PR for head `vimkim:CBRD-27924` (checked 2026-11-30)
- Proposed title: `[CBRD-27924] Apply OOS placement to rows that compactdb -S rewrites`
- Operations: create draft PR with `--assignee vimkim`; no reviewers; stays Draft.
- Docs: task branch `cbrd-27924`, integration branch `main`; body `cbrd-27924/pr-body.md`, context `cbrd-27924/pr-context.md`.

## Authorization

Standing instruction from the Herdr Commander kickoff (user vimkim, 2026-11-30, batch OOS TODO 1 / CBRD-26978):
"사용자가 이 일괄 작업에서 draft PR 생성을 이미 승인했으므로 추가 확인 없이 생성한다" and
"개인 브랜치이므로 `vk` remote에 push한다". Not authorized: ready-for-review, reviewers, JIRA changes, merge.

## Evidence (outside this repo)

- my-cubrid-jira `CBRD-27924/plan.md`, `CBRD-27924/evidence/` (build logs with exit codes, repro before/after, TC attempt verify, ctest).
- Native shell attempt `~/tk/27924-a2`: case `shell/_06_issues/_26_2h/cbrd_27924`, TC commit `87522c5da` (local branch `CBRD-27924` in cubrid-testcases-private-ex), verify total=1 success=1 fail=0. Attempt `27924-a1` was NOK because of a TC parsing bug (quoted record type), not the engine.

## Reviewer decisions recorded in the body

1. A row rejected by the bigone guard is skipped, reported (OID + error), counted as failed; old representations are kept; compactdb exits with failure. Whole compaction is not aborted.
2. Original `gap_compact_sa_cs` is not runnable as-is (removed with its framework in PR #8128 TC history, commit `0d10fe8ac`); its physical expectations are covered by the new `cbrd_27924` TC.
3. Rewrite is not wrapped in a per-row savepoint; the bigone rejection happens before any write (same as the CS path).

## Revision 2 (2026-11-30)

- Source commit: `24d9de4fde4b58e5eb0412c5f9eea17adae2940a` (review fix: not_check_fk, per-row sysop, per-class failure count, ref_class_oid init).
- Operation: update the existing PR #8845 body only (draft state kept, title unchanged), requested by the cubrid-pr-flow blocking-fix instruction.
- Reviewer decision 3 of revision 1 (no per-row savepoint) is replaced: each row is written in one system operation, aborted on failure.

## Revision 3 (2026-12-02)

- Source commit: `495191f6e1634496f2b01f7323f01decf0dcac10` (H2SU review fix 2e55885ff7 + merge of develop, which brings CBRD-28103 #8748).
- Operation: update the existing PR #8845 body only (ready-for-review state unchanged, title unchanged), approved by the user on 2026-12-02 together with the review replies.
