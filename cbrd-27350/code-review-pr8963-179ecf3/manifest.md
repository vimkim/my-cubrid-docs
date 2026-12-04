# Review manifest — CUBRID/cubrid#8963 (CBRD-27350)

- Request: cubrid-pr-flow self-review attempt 1, `cubrid-code-review` on pinned head; publish report to my-cubrid-docs/main, Korean PR comment, verdict.json, `cubrid-pr-flow review-complete`.
- Repository: CUBRID/cubrid, PR https://github.com/CUBRID/cubrid/pull/8963 (author vimkim, draft, base `develop`).
- Comparison: PR merge-base vs head. `git diff a76b0c0f689b3148eb70d63901817872bfbdd3ce 179ecf35a19b2ee9cdfc90eee8f3d83e6928879b`
  - base (develop at snapshot) a76b0c0f689b3148eb70d63901817872bfbdd3ce
  - merge base a76b0c0f689b3148eb70d63901817872bfbdd3ce
  - head 179ecf35a19b2ee9cdfc90eee8f3d83e6928879b
- Snapshot time: 2026-12-04 (KST evening).
- Changed paths (5): src/executables/util_cs.c, src/storage/file_manager.c, src/storage/storage_common.h, unit_tests/oos/CMakeLists.txt, unit_tests/oos/test_oos_spacedb.cpp (A). No renames, deletions, binaries or submodule changes.
- Linked TC PRs: CUBRID/cubrid-testcases#4741 (tc/pr-8963 @ df5252a037, 0 changed files); CUBRID/cubrid-testcases-private-ex#5470 (tc/pr-8963 @ fc37d6c55a, 5 files).
- Policies: AGENTS.md (worktree), src/AGENTS.md, unit_tests/oos/AGENTS.md, /home/vimkim/my-cubrid/CUBRID.md, private-ex AGENTS.md + shell/AGENTS.md + shell/rules/{writing-rules,test-perspectives}.md (origin/develop).
- Spec: CBRD-27350 JIRA (Sub-task, planned guava, parent CBRD-28508) acceptance criteria.
- Budget mode: bounded (no user absolute budget). No hard cap enforced; targets only. Envelope: 2 reviewers (~40-45 tool calls / ~25 min each) + coordinator reservation for build, ctest, focused shell replay, adjudication, publication. Telemetry: none available per agent.
- Planned agents:
  - R1 systems+compat — Claude Code subagent, model opus; report returned as text, saved by coordinator to reviewer-systems/report.md.
  - R2 storage+consumers — Claude Code subagent, model sonnet; report saved by coordinator to reviewer-storage/report.md.
  - Shared challenge question (R1+R2): which consumers depend on SPACEDB_FILE_TYPE order/count or the `spacedb -p` row layout, and does any break?
  - Concurrency / Recovery / HA: not applicable — spacedb is a read-only report; the change adds no log record, latch, lock, or replicated state (file_tracker_item_spacedb only reads file headers under read latch, unchanged).
- Verification resources (coordinator-owned): debug_gcc build/install of the review worktree; ctest test_oos_spacedb; focused native shell runs.
