# Manifest — cubrid-code-review run pr-8977-5484-748a332fd2

- Request: Batch 6 Unit 17, first full review (engine + TC), via cubrid-review-intake / cubrid-code-review. Reviewer account: vimkim. Snapshot time: 2026-12-12 (session date).
- Engine: CUBRID/cubrid#8977 (author hornetmj), comparison mode PR: base develop `328cd2326ea6ebd7346990561507fe9dcb908f73` (= merge-base), head `748a332fd2ad31766159fc52755394bee5e47eac`.
  Command: `git diff 328cd2326ea6ebd7346990561507fe9dcb908f73 748a332fd2ad31766159fc52755394bee5e47eac` — 9 files, +77/-53, no renames/deletions/binary/submodules. Output sha256 9f443c3090eb0fcbc7ee948de3414c42050de5d35d1ab264c3feba882e021ae4; equals staged diff.patch apart from index abbreviation length.
- TC: CUBRID/cubrid-testcases-private-ex#5484 (author app/cubrid-tc-sync-bot, content commit 80c3ca0411 by the engine author), merge-base `8d58f66aa6b881f59cc542cec6a99da34e52938a`, head `13641eaef58188f46f6748b9742856fbec3068db`; 3 added files.
- Policies: /home/vimkim/my-cubrid/CUBRID.md, worktree AGENTS.md, cubrid-common workflow policy + cubrid-vimkim.md, TC rulebook (AGENTS.md, shell/AGENTS.md, shell/rules/*). Spec: JIRA CBRD-27922 (PR description used; JIRA not fetched).
- Constraint from requester: no local compilation (cmake/ninja/make). Consequence: no runtime probe; cubrid-static-check unavailable (needs compile DB) — recorded gap.
- Budget: bounded mode, no hard cap enforced; per-reviewer target ~60 tool calls; total envelope 3 reviewers + coordinator (~30% reserved for adjudication/publication). Telemetry: none available per agent.
- Agents (Claude Code in-process general-purpose subagents, effort xhigh per ~/.claude/rules/pstack-models.md; reports returned as text, saved verbatim by coordinator):
  - reviewer-client (opus): Systems+Concurrency on client workspace / trigger context. Report: reviewer-client/report.md.
  - reviewer-server (sonnet): Recovery+HA+server CDC/flashback. Report: reviewer-server/report.md.
  - reviewer-tc (sonnet): TC PR rulebook + validity. Report: reviewer-tc/report.md.
  - Storage/performance: not applicable — no page, I/O, or buffer code changes; ws_dirty adds an O(1) branch (coordinator check).
  - Shared challenge Q1 (misclassification user<->trigger): reviewer-client (opus) and reviewer-server (sonnet).
- Verification resources: existing CI only (gha-ci run 48081081870 at exact heads).
