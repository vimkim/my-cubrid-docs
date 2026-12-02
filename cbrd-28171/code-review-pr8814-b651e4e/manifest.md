# Review manifest — CUBRID/cubrid#8814 (+ TC CUBRID/cubrid-testcases-private-ex#5243)

- Request: Herdr Commander kickoff (tracker 1165): review engine PR #8814 and companion TC PR #5243; draft only (no my-cubrid-docs push, no GitHub post).
- Comparison mode: PR. Engine: merge-base c56cddb105524f5a43b87e65094d74082a9e9cd7 .. head b651e4eda737f245f7928f866eeceddad9af3f0c
  (PR base ref develop, live baseRefOid b57d4f7bfc5a89220ba9602bc3d9216e87b25a9b at 2026-12-02T10:49Z; merge base = head^).
  Command: `git diff c56cddb105524f5a43b87e65094d74082a9e9cd7 b651e4eda737f245f7928f866eeceddad9af3f0c`
  Patch: evidence/engine.patch sha256 b24da823d2bcc95c872e98bb25a96d6a15579734476bf9fbda372414fdf59d83 (review-flow diff.patch sha256 adcdd408…, same hunks, different index-line format).
- TC: CUBRID/cubrid-testcases-private-ex tc/pr-8814 head 19931aedf61310d61db233a9b9e0d4b02f9804df (fetched into develop worktree FETCH_HEAD, checkout untouched).
- Snapshot time: 2026-12-02T10:47Z (prepare), rechecked 10:49Z.
- Changed paths: src/storage/page_buffer.c (+7/-0); shell/_06_issues/_26_2h/cbrd_28171/cases/cbrd_28171.sh (+148, new). No renames/binaries/submodules.
- Policy: /home/vimkim/my-cubrid/CUBRID.md, AGENTS.md, src/AGENTS.md; contract: ~/.claude/skills/cubrid-code-review/references/*.md
- Spec: CBRD-28171 (JIRA, via PR description); no separate spec.
- Budget: bounded (no absolute budget given). Account ai3 only, in-process subagents only. No hard cap enforced; targets via tool-call counts.
  Envelope: 2 reviewers (~40 + ~35 tool calls) + coordinator verification reserve (~30 tool calls). Proportional to a 7-line debug-only diff.
- Agents:
  | Seat | Model | Scope | Report path | Writer |
  |---|---|---|---|---|
  | reviewer-engine (Systems+Concurrency+Storage) | opus | page_buffer.c promote failure paths, tracker accounting, block_bcb failure semantics | reviewers/engine-systems-concurrency.md | coordinator (verbatim) |
  | reviewer-tc | sonnet | TC #5243 effectiveness, answers, conventions | reviewers/tc-5243.md | coordinator (verbatim) |
  | coordinator | opus (this session) | shared question B independent check, CI evidence, adjudication | report.md | coordinator |
- Not applicable: Recovery (no log records/WAL/undo touched; added lines are debug bookkeeping only), HA (no replication/log stream change). Both reasons: diff touches only `#if !defined(NDEBUG)` tracker calls.
- Verification resources: no local build/run (CI at exact head built release+debug and ran test_shell incl. cbrd_28171 PASS — evidence/tcc-history-cbrd_28171.txt).
