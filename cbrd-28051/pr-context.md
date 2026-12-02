# CBRD-28051 PR draft context

- Ticket: CBRD-28051 (parent CBRD-26978, work-tracker #1136 / #1129)
- Source commit: 42671ec18852ac708933aa45e42dc3b9de26497b (pushed to vk/CBRD-28051, verified)
- Source repository/branch: vimkim/cubrid `CBRD-28051` (remote `vk`), base `CUBRID/cubrid` `develop` (origin/develop 7bfcaf7c8c)
- Observed remote head: branch absent on `vk` before this task; pushed 42671ec1885 by this task
- Target: CUBRID/cubrid, operation: create (draft), assignee vimkim
- Proposed title: `[CBRD-28051] Reject tables whose fixed-length part exceeds a page`
- Docs task branch: `cbrd-28051` → integration `main`; body `cbrd-28051/pr-body.md`, context `cbrd-28051/pr-context.md`
- Operations: push `CBRD-28051` to `vk`; create draft PR on CUBRID/cubrid develop; push TC changes to `tc/pr-<N>` in cubrid-testcases; post `/run all` once.
- Authorization: Herdr Commander kickoff (2026-11-30) relaying vimkim's approval: "사용자가 이 일괄 작업에서 draft PR 생성을 이미 승인했으므로 추가 확인 없이 생성한다" and CI `run all` via cubrid-ci-trigger. No ready-for-review, no reviewers, no JIRA writes.
- Evidence: my-cubrid-jira `CBRD-28051/evidence/` (local, untracked logs)

## Publication record (2026-11-30)

- Source push: `vk/CBRD-28051` = 42671ec18852ac708933aa45e42dc3b9de26497b (verified with ls-remote)
- Draft PR created: https://github.com/CUBRID/cubrid/pull/8844 (draft, base develop, assignee vimkim); remote body equals `pr-body.md` (body sha256 4c3051da1f90817fd9a84a6ecfe86d2a539b8f1a61bba598ba289558d9a00376 before upload)
- TC: `CUBRID/cubrid-testcases` `tc/pr-8844` = dacaf34cd364ece2bb333c21426777c8b4ea3578 (TC PR #4582, left draft, no reviewers); `cubrid-testcases-private-ex` `tc/pr-8844` unchanged (TC PR #5283)
- CI: `/run all` at 2026-11-30T10:38:45Z, receipt https://github.com/CUBRID/cubrid/pull/8844#issuecomment-7275884192, gha-ci run 46401960174 attempt 1, cubrid-ci-watch request #151

## Revision 2 (pr-flow minor_and_greptile, attempt 1)

- Source commit: `37dd43c4ccdee3ad0658592b482cffb3eccedf1b` (on top of `42671ec188`). TC branch `tc/pr-8844` at `c90b50552`.
- Trigger: pr-flow minor feedback (review report `cbrd-28051/code-review-pr8844-42671ec/report.md`) relayed by the Commander with user approval.
- Operation: body update of PR #8844 only (no title change, Draft kept). Live body matched `pr-body.md` before the update.
- Body changes: self-reference and DROP-superclass coverage, once-per-class scan, workspace test and ctest filter, corrected HA note, release-note candidates, scope note for short inline values and stubs, check-only scan cost.

## Revision 3 (develop sync)

- Source commit: `7bcd43425574f35798c8288a666f85b19d6f6932` (merge of `origin/develop` into `37dd43c4cc`, non-force). Public `tc/pr-8844` at `ebe2fa565`, private `tc/pr-8844` at `02fbbe0d3` (merge of develop, no content change).
- Reason: pr-flow held `/run all` because private `tc/pr-8844` lacked develop's CBRD-28062 answers, which pair with engine #8632 on develop. Develop also took -1425 (`ER_VACUUM_OOS_RECLAIM_DEFERRED`), so the new code is now -1426 and `ER_LAST_ERROR` is -1427.
- Operation: body update only (no title change, Draft kept).

## Revision 4 (pr-flow minor_and_greptile, attempt 3)

- Source commit: `fe04a2e1a40196a048a062b4a98bcfada99a3d64`. Fix: free `template_` when the subclass check rejects DROP (F-D1, Greptile PRRT_kwDOAxqu7869kt5X).
- Body: one Remarks line on the DROP rejection message. No new engine gtest: the SQL TCs cover self-reference, DROP of a superclass and the FORCE_INLINE ADD COLUMN cases.

## Revision 5 (second develop sync)

- Source commit: `0b5698b5d8879a8e337459a10ea0557e98e01232` (non-force merge of `origin/develop`). Develop took -1426 and -1427, so the new code is -1428 and `ER_LAST_ERROR` -1429. Public `tc/pr-8844` `4fbb39bb6`, private `tc/pr-8844` `6167d3f4c`.
- TC: -1428 answers; `cbrd_26659_oos_bigone` adapted (CREATE rejected, DROP IF EXISTS); private `cbrd_20145_1/histogram.answer` gains the `HEAP_GET_MAXSLOTTED_RECLENGTH` row.
- Develop's `test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` do not compile against the new `heap_alloc_new_pages` signature (CBRD-27761). Local build used an uncommitted patch that passes NULL; not part of this PR.
