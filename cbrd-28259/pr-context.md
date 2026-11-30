# CBRD-28259 PR draft context

- Ticket: CBRD-28259
- SOURCE_COMMIT: 1200a78d99c76a1b2e68048578357675b6b7d8cb
- Source: github.com/vimkim/cubrid branch CBRD-28259 (observed remote head: 1200a78d99c76a1b2e68048578357675b6b7d8cb, pushed 2026-11-30 by this session)
- Base: CUBRID/cubrid develop (merge base 7bfcaf7c8c)
- Target repository: CUBRID/cubrid
- Operation: create (no existing PR for head vimkim:CBRD-28259 at preparation)
- Proposed title: [CBRD-28259] Load partitions with batch inserts in server-side loaddb
- Docs: task branch cbrd-28259, integration branch main; body cbrd-28259/pr-body.md, context cbrd-28259/pr-context.md
- Operations: create draft PR (base develop, head vimkim:CBRD-28259, assignee vimkim, body from cbrd-28259/pr-body.md). Docs integration is authorized by Tier 1.
- Authorization: standing instruction from the Herdr Commander kickoff for this batch, 2026-11-30: "사용자가 이 일괄 작업에서 draft PR 생성을 이미 승인했으므로 추가 확인 없이 생성한다."
- Not authorized: ready for review, reviewer requests, JIRA changes.

## Evidence (local, not published)

- Plan and evidence: my-cubrid-jira CBRD-28259/plan.md, CBRD-28259/evidence/
  - build-debug.log (EXIT=0), func-debug-patch.log (OVERALL: PASS, 13 checks), ctest-debug.log (74/74, EXIT=0)
- Performance (release, develop vs patch): pending; to be appended to the PR body.

## Publication record

- 2026-11-30: created draft PR https://github.com/CUBRID/cubrid/pull/8839 (head 1200a78d99c76a1b2e68048578357675b6b7d8cb, base develop, assignee vimkim). Uploaded body sha256 8332588d96abbc822e8cd9e573a7a1117eb9b5be707df0e55e0ca92a6af0f4e5; live body matches the file.
- 2026-11-30: body update with release performance results (kickoff: "측정을 이어서 PR 본문에 추가"). Live body before update matched sha256 8332588d…; new body sha256 fc2bf78c9fd56465731920d1ca6b0e24a299e32f6066b74a3aa69eb52168dcc7. Evidence: my-cubrid-jira CBRD-28259/evidence/perf-release-*.
