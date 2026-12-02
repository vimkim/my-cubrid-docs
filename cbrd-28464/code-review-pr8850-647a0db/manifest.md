# Review manifest — CUBRID/cubrid#8850

- Repository: CUBRID/cubrid, PR https://github.com/CUBRID/cubrid/pull/8850 (author hornetmj)
- Request: Herdr Commander kickoff (tracker 1165): review PR 8850 + TC PR cubrid-testcases-private-ex#5289; draft only, no publication, no GitHub post.
- Comparison: merge-base..head = `git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e 647a0db69ea0202d9bfd8110df5202081cffa589`
  - base (develop at PR base) = merge base = 26c69b7c6962fc56f69a7273a6b2fb225e1a030e (verified via `git merge-base HEAD origin/develop` and `gh pr view --json baseRefOid`)
  - head = 647a0db69ea0202d9bfd8110df5202081cffa589 (worktree /home/vimkim/gh/cb/CBRD-28464, clean, at head; cubrid-role=review)
  - patch sha256 b6938f2f488a2171c0aac7f81cc0e558b4a76203b636287ab9fe0a6825d885e5 ([evidence/engine.patch](evidence/engine.patch))
- Snapshot time: 2026-12-02 ~20:05 KST
- Changed paths (4): src/communication/network_sr.c (+6/-2), src/connection/connection_support.cpp (+1), src/connection/server_support.c (+6/-1), src/transaction/log_manager.c (+12). No renames/binaries/submodules.
- Policy: /home/vimkim/my-cubrid/CUBRID.md, worktree AGENTS.md, AGENTS.override.md. Spec: JIRA CBRD-28464 (via PR body); no separate design spec.
- Budget mode: bounded (no user absolute budget). No hard cap enforced. Envelope: 2 reviewers (~40 tool calls / ~25 min target each) + coordinator reservation for replay/adjudication and TC review.
- Telemetry: none available (account ai3, quota rule: stop on rate-limit).
- Models: pstack `interrogate reviewers: opus, sonnet` → concurrency=opus, systems-cdc=sonnet (effort xhigh not set: not explicitly requested by user).
- Agents (Claude Code in-process; coordinator writes reports verbatim):
  - reviewer-concurrency (opus): connection close/lifetime, working_task_count, net_server_active_workers, css_server_task::execute reorder. Report: reviewers/concurrency.md
  - reviewer-systems-cdc (sonnet): cdc_make_loginfo change, error propagation, C/C++ correctness, assert, SA/CS variants. Report: reviewers/systems-cdc.md
  - Shared challenge question (both): see coverage.md SQ1.
- Roles not applicable: Recovery (no log records/WAL/undo-redo touched; cdc_make_loginfo only reads log), Storage I/O (no page/disk path), HA (no replication protocol; CDC is log extraction API — covered under systems-cdc for client-visible behavior). Performance: close-delay/fd retention covered by concurrency reviewer.
- Runtime verification: coordinator-owned; no shared DB/service mutated by reviewers.
